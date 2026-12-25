extends SceneTree
## Adversarial UI navigation and focus-loss soak: Title Screen, Mode/Level
## Select, Controller Lobby and Controller Menu, driven through the real
## main.tscn front end. Run with --fixed-fps 60 and 120.
##
## These cards draw their own cursor. They do not use Godot GUI focus. Here,
## "focus is not null" means: exactly one surface is on screen, it is in the
## tree with input enabled, and its cursor is in range.

const MAIN := preload("res://scenes/main.tscn")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const SEED := 111
const SOAK_EVENTS := 2500
const A := JOY_BUTTON_A
const B := JOY_BUTTON_B
const Y := JOY_BUTTON_Y
const UP := JOY_BUTTON_DPAD_UP
const DOWN := JOY_BUTTON_DPAD_DOWN
const START := JOY_BUTTON_START
const R1 := JOY_BUTTON_RIGHT_SHOULDER
const BUTTONS := [A, A, A, B, B, B, UP, UP, DOWN, DOWN, JOY_BUTTON_DPAD_LEFT,
		JOY_BUTTON_DPAD_RIGHT, START, JOY_BUTTON_X, Y, JOY_BUTTON_LEFT_SHOULDER, R1,
		JOY_BUTTON_BACK]
const KEYS := [KEY_ENTER, KEY_ENTER, KEY_ESCAPE, KEY_ESCAPE, KEY_UP, KEY_DOWN, KEY_LEFT,
		KEY_RIGHT, KEY_SPACE, KEY_TAB, KEY_HOME, KEY_R, KEY_Q, KEY_E, KEY_1, KEY_2]
const PAD_NAMES := ["DualSense", "Xbox Controller"]
## Button path from the Press Start card to each surface.
const ROUTES := {
	"press_start": [],
	"title": [A],
	"title_settings": [A, UP, A],
	"level": [A, A],
	"quick": [A, A, R1],
	"mode": [A, A, A],
	"rules": [A, A, A, A],
	"selector": [A, A, A, A, A],
	"options": [A, A, START],
	"card_settings": [A, A, START, UP, A],
	"lobby": [A, A, Y],
	"challenges": [A, DOWN, A],
	"tutorial": [A, DOWN, DOWN, A],
	"editor": [A, DOWN, DOWN, DOWN, A],
}
## Surfaces owned by the four screens under test.
const OWNED := ["press_start", "title", "title_settings", "level", "quick", "mode", "rules",
		"options", "card_settings", "lobby"]

var pads: Front.Router
var host: Node
var front: Front
var rng := RandomNumberGenerator.new()
var scratch := DirAccess.create_temp("dojo-nav-soak-")
var cases := 0
var failures := 0
var events := 0
var matches := 0
var externals := 0
var visited := {}
var noted_page := false
var _last_match := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures < 25:
			printerr("[NAVSOAK] FAIL %s (event %d, on %s)" % [what, events, _surface() if host else "-"])


func _run() -> void:
	var started := Time.get_ticks_msec()
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	print("[NAVSOAK] Physics %d Hz" % Engine.physics_ticks_per_second)
	rng.seed = SEED
	pads = root.get_node("Pads")
	_reset_pads()
	await process_frame
	var baseline := _census()
	_boot()
	await process_frame

	await _tour()
	await _overlay_bursts()
	await _focus_loss()
	await _held_stick_focus_loss()
	await _lobby_launch()
	await _quick_launch()
	await _keyboard_two_host()
	await _soak()
	await _teardown(baseline)

	for name in ROUTES:
		_check(visited.has(name), "surface never visited: " + name)
	# Wall time is not printed on PASS, so both rates give the same log line.
	_check(Time.get_ticks_msec() - started < 20000, "run time %d ms" % (Time.get_ticks_msec() - started))
	if failures == 0:
		print("[NAVSOAK] PASS %d cases, %d events, %d matches, %d sub-scenes" % [
				cases, events, matches, externals])
	else:
		printerr("[NAVSOAK] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


# --- Fixture -----------------------------------------------------------------

func _boot() -> void:
	host = MAIN.instantiate()
	host.editor_save_path = scratch.get_current_dir().path_join("presets.cfg")
	root.add_child(host)
	host.begin_title()
	front = host.front
	var config := scratch.get_current_dir().path_join("input.cfg")
	front.title.quick.settings_path = config
	front.title.settings.settings_path = config
	host.menu.controllers.settings.settings_path = config


func _reset_pads() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 2:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	pads.rumble_intensity = 1.0
	pads.deadzone = 0
	pads.overscan = 2
	pads.match_hints = false
	pads.auto_join = true
	for id in 2:
		pads.simulate_connect(id, PAD_NAMES[id])
		_tap_raw(id, JOY_BUTTON_X) # End the wake-up quarantine.


func _tap_raw(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


## Confirm and Back follow the live swap setting.
func _face(button: JoyButton) -> JoyButton:
	if pads.swap_confirm_back and button in [A, B]:
		return B if button == A else A
	return button


func _tap(button: JoyButton, id := 0) -> void:
	_tap_raw(id, _face(button))
	_after_event()


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event)
	_after_event()


func _stick(id: int, axis: JoyAxis, value: float) -> void:
	pads.simulate_motion(id, axis, value)
	_after_event()


func _wait(seconds: float) -> void:
	var time := 0.0
	while time < seconds - .0001:
		await process_frame
		time += root.get_process_delta_time()
	_invariants()


# --- Observation -------------------------------------------------------------

func _children_of_kind(kind: String) -> Array[Node]:
	var found: Array[Node] = []
	for child in host.get_children():
		if child.is_queued_for_deletion():
			continue
		var path: String = child.get_script().resource_path if child.get_script() else ""
		if (kind == "match" and child.scene_file_path.ends_with("glade_match.tscn")) or (
				kind == "selector" and path.ends_with("select_character.gd")) or (
				kind == "challenges" and path.ends_with("solo_challenges.gd")) or (
				kind == "editor" and path.ends_with("character_editor.gd")):
			found.append(child)
	return found


func _surface() -> String:
	for kind in ["match", "selector", "challenges", "editor"]:
		var found := _children_of_kind(kind)
		if found:
			if kind == "challenges" and found[0].start_mode >= 0:
				return "tutorial"
			return kind
	if front.credits.visible:
		return "credits"
	var title := front.title
	if title.visible:
		if title.settings.visible:
			return "title_settings"
		if title.quick.visible:
			return "quick"
		return "press_start" if title.waiting else "title"
	var menu: Menu = host.menu
	if menu.visible:
		var card: Control = menu.controllers
		if card.visible:
			if card.settings.visible:
				return "card_settings"
			return "lobby" if card.players else "options"
		return ["level", "mode", "rules"][menu.page]
	return "none"


func _after_event() -> void:
	events += 1
	_invariants()


## True after every single event: no soft lock, no stacked or duplicate
## overlay, and every cursor in range.
func _invariants() -> void:
	var name := _surface()
	visited[name] = true
	var title := front.title
	var menu: Menu = host.menu
	var card: Control = menu.controllers
	var overlays := 0
	for kind in ["match", "selector", "challenges", "editor"]:
		overlays += _children_of_kind(kind).size()
	_check(overlays <= 1, "%d overlay scenes" % overlays)
	_check(name != "none", "no active surface")
	_check(int(title.visible) + int(menu.visible) + int(front.credits.visible) + int(overlays > 0) == 1,
			"surfaces stacked: title %s menu %s credits %s overlays %d" % [title.visible, menu.visible,
			front.credits.visible, overlays])
	_check(not (title.settings.visible and title.quick.visible), "title sub-pages stacked")
	_check(title.get_child_count() == 2, "title children %d" % title.get_child_count())
	# AudioBank and the Options card. The card owns a claim layer and settings.
	_check(menu.get_child_count() == 2 and card.get_child_count() == 2, "menu child duplicated")
	_check(_count_titles() == 1, "title duplicated")
	if name in OWNED:
		if title.visible:
			_check(title.can_process() and title.is_processing_unhandled_input(), "title deaf")
		else:
			_check(menu.can_process() and menu.is_processing_unhandled_input()
					and card.is_processing_unhandled_input(), "menu deaf")
	if name == "match":
		var id := _children_of_kind("match")[0].get_instance_id()
		if id != _last_match:
			_last_match = id
			matches += 1
	_check(title.cursor >= 0 and title.cursor < title.CHOICES.size(), "title cursor %d" % title.cursor)
	_check(title.quick.cursor >= 0 and title.quick.cursor < title.quick.LABELS.size(), "quick cursor")
	_check(title.quick.count in [1, 2, 3], "quick bot count")
	_check(title.quick.stage >= -1 and title.quick.stage < Menu.STAGES.size(), "quick stage")
	_check(title.quick.mode >= 0 and title.quick.mode < Menu.MODES.size(), "quick mode")
	for settings in [title.settings, card.settings]:
		# The title screen's panel has one more row, Credits. The pause panel does not.
		_check(settings.cursor >= 0 and settings.cursor < settings.LABELS.size() + int(settings.offer_credits),
				"settings cursor %d" % settings.cursor)
	_check(card.cursor >= 0 and card.cursor < card.CHOICES.size(), "options cursor %d" % card.cursor)
	_check(menu.stage_index >= 0 and menu.stage_index < Menu.STAGES.size(), "stage index")
	_check(menu.mode_index >= 0 and menu.mode_index < Menu.MODES.size()
			and menu.is_mode_available(menu.stage_index, menu.mode_index), "unavailable mode selected")
	_check(menu.page != Menu.Page.SETTINGS or (menu.setting >= 0 and menu.setting < menu._settings_count()),
			"rules row %d" % menu.setting)


func _count_titles() -> int:
	var count := 0
	for child in front.get_children():
		count += int(child.get_script() == Front.Title)
	return count


## Close whatever is open with real input where this test owns the screen. The
## other scenes get their own exit signal. Ends on the Press Start card.
func _escape() -> void:
	for step in 60:
		match _surface():
			"press_start": return
			"match": _children_of_kind("match")[0].finished.emit()
			"challenges", "tutorial":
				externals += 1
				_children_of_kind("challenges")[0].finished.emit()
			"editor":
				externals += 1
				_children_of_kind("editor")[0].back_requested.emit()
			"selector":
				var selector := _children_of_kind("selector")[0]
				if selector._closing:
					# It emits its own signal when the card has slid out.
					await _wait(.1)
				else:
					selector.back_requested.emit()
			"lobby":
				# Each seated player may only leave their own seat.
				_tap(B, step % 2)
				if step % 3 == 2:
					# Escape cannot free keyboard P2; see _keyboard_two_host().
					_key(KEY_2 if 1 in pads.keyboard_seats else KEY_ESCAPE)
			_:
				# Only the menu owner's pad is heard; the keyboard always is.
				if step % 3 == 2:
					_tap(B, step % 2)
				else:
					_key(KEY_ESCAPE)
		# queue_free must finish before the next surface is read.
		await process_frame
		_invariants()
	_check(false, "soft lock: cannot reach Press Start")


## Fresh route with pad 0 as the host.
func _go(name: String) -> void:
	await _escape()
	_reset_pads()
	# When an empty lobby closes, the menu keeps its page (title_screen_flow.gd,
	# _lobby_closed). Routes start at Level, so step back first.
	var menu: Menu = host.menu
	if menu.page != Menu.Page.LEVEL and not noted_page:
		noted_page = true
		print("[NAVSOAK] NOTE Multiplayer reopens on page %d, not Level, after the lobby empties" % menu.page)
	while menu.page != Menu.Page.LEVEL:
		menu.back()
	for button in ROUTES[name]:
		_tap(button)
		await process_frame
	_check(_surface() == name, "route to %s reached %s" % [name, _surface()])


# --- Sections ----------------------------------------------------------------

func _tour() -> void:
	for name in ROUTES:
		await _go(name)
		await _wait(.05)
	await _escape()


## Confirm / Back hammering inside one frame and across frames, from every
## surface. The invariants count overlays after each event.
func _overlay_bursts() -> void:
	for name in ROUTES:
		for pattern in [[A, A], [B, B], [A, B], [START, A, B]]:
			await _go(name)
			for i in 6:
				for button in pattern:
					_tap(button)
				if i % 2:
					await process_frame
		await _go(name)
		for i in 8:
			_key(KEY_ENTER)
			_key(KEY_ENTER)
			_key(KEY_ESCAPE)
	await _escape()


func _state() -> Array:
	var title := front.title
	var menu: Menu = host.menu
	return [_surface(), title.cursor, title.quick.cursor, title.settings.cursor,
			menu.stage_index, menu.mode_index, menu.page, menu.setting,
			menu.controllers.cursor, menu.controllers.settings.cursor]


func _lose_focus() -> void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)


func _regain_focus() -> void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)


## Alt-tab on every owned surface, with a button and a direction still down and
## their releases delivered while unfocused (or never).
func _focus_loss() -> void:
	for name in OWNED:
		await _go(name)
		var before := _state()
		for i in 5:
			_lose_focus()
			_regain_focus()
		await _wait(.1)
		_check(_state() == before, "focus toggle moved %s: %s -> %s" % [name, before, _state()])
		# A held direction must not stay latched after the window comes back.
		pads.simulate_button(0, DOWN, true)
		_after_event()
		_lose_focus()
		_check(pads.get_move(0) == Vector2.ZERO, "stuck direction on " + name)
		before = _state()
		await _wait(.7)
		_check(_state() == before, "moved while unfocused on " + name)
		pads.simulate_button(0, DOWN, false)
		_after_event()
		_regain_focus()
		_check(_state() == before, "release after refocus acted on " + name)
		# A lost release must not make the next press dead.
		pads.simulate_button(0, _face(B), true)
		_after_event()
		_lose_focus()
		_regain_focus()
		pads.simulate_button(0, _face(B), false)
		_after_event()
		await _escape()
		_tap(A)
		_check(_surface() == "title", "input dead after focus loss on " + name)


## The Options card repeats a held stick. Focus loss must end that repeat.
func _held_stick_focus_loss() -> void:
	for name in ["options", "card_settings"]:
		await _go(name)
		var card: Control = host.menu.controllers
		var list: Control = card.settings if name == "card_settings" else card
		var count: int = list.LABELS.size() if name == "card_settings" else list.CHOICES.size()
		var start: int = list.cursor
		_stick(0, JOY_AXIS_LEFT_Y, 1.0)
		_check(list.cursor == posmod(start + 1, count), "stick edge on " + name)
		await _wait(.62)
		_check(list.cursor != posmod(start + 1, count), "stick repeats on " + name)
		_lose_focus()
		var held: int = list.cursor
		await _wait(1.0)
		_check(list.cursor == held, "repeat survived focus loss on " + name)
		_regain_focus()
		await _wait(1.0)
		_check(list.cursor == held, "repeat resumed without a new push on " + name)
		_stick(0, JOY_AXIS_LEFT_Y, 0.0)
		_stick(0, JOY_AXIS_LEFT_Y, 1.0)
		_check(list.cursor == posmod(held + 1, count), "new push dead on " + name)
		_stick(0, JOY_AXIS_LEFT_Y, 0.0)
		# Unplug the host pad mid-repeat: the card stays usable from the keys.
		_stick(0, JOY_AXIS_LEFT_Y, -1.0)
		held = list.cursor
		pads.simulate_disconnect(0)
		await _wait(.8)
		_check(list.cursor == held, "repeat survived unplug on " + name)
		_key(KEY_DOWN)
		_check(list.cursor == posmod(held + 1, count), "keyboard dead after unplug on " + name)
	await _escape()


## Host Confirm mash on the lobby launches one match, not two.
func _lobby_launch() -> void:
	await _go("lobby")
	_tap(A, 1) # Second human.
	_check(Lobby.human_seats() == [0, 1], "two humans seated")
	var before := matches
	for i in 6:
		_tap(A)
	_check(_surface() == "match" and matches == before + 1, "lobby launches exactly one match")
	await process_frame
	_invariants()
	await _escape()


## Same for Quick Match: the second Confirm lands in the arena, not on the card.
func _quick_launch() -> void:
	await _go("quick")
	var before := matches
	for i in 6:
		_tap(A)
	_check(_surface() == "match" and matches == before + 1, "Quick Match launches exactly one match")
	await process_frame
	_invariants()
	await _escape()


## Keyboard P2 can become the lobby host (join with 2, then P1 leaves). The
## lobby reads every key as seat 0, so Escape and Tab do not reach that host
## (controller_menu.gd, _party_input). The 2 key must always free the seat.
func _keyboard_two_host() -> void:
	await _escape()
	_reset_pads()
	for key in [KEY_ENTER, KEY_ENTER, KEY_HOME, KEY_2, KEY_1]:
		_key(key)
		await process_frame
	var card: Control = host.menu.controllers
	_check(_surface() == "lobby" and card.owner_seat == 1 and pads.keyboard_seats == [1],
			"keyboard P2 hosts the lobby")
	_key(KEY_ESCAPE)
	_key(KEY_TAB)
	if _surface() == "lobby" and card.owner_seat == 1:
		print("[NAVSOAK] NOTE keyboard P2 host: Escape and Tab are ignored; 2 leaves")
	if _surface() == "lobby" and 1 in pads.keyboard_seats:
		_key(KEY_2)
		_check(pads.keyboard_seats.is_empty() and card.owner_seat == -1, "2 frees the P2 host seat")
		_key(KEY_ESCAPE)
	_check(_surface() == "press_start", "keyboard P2 host can get out, on " + _surface())


## Seeded random input on the four screens: two pads, keyboard, sticks, focus
## loss and hotplug. A match or sub-scene that opens is closed at once.
func _soak() -> void:
	await _escape()
	_reset_pads()
	var starts := OWNED
	var goal := events + SOAK_EVENTS
	var next_route := 0
	var route := 0
	var focused := true
	while events < goal and failures == 0:
		if events >= next_route:
			_regain_focus()
			focused = true
			# Cycle all ten surfaces so none depends on the dice.
			await _go(starts[route % starts.size()])
			route += 1
			next_route = events + 110
		var roll := rng.randi_range(0, 99)
		var id := 0 if rng.randf() < .8 else 1
		if roll < 56:
			_tap(BUTTONS[rng.randi_range(0, BUTTONS.size() - 1)], id)
		elif roll < 78:
			_key(KEYS[rng.randi_range(0, KEYS.size() - 1)])
		elif roll < 87:
			var axis := JOY_AXIS_LEFT_Y if rng.randf() < .7 else JOY_AXIS_LEFT_X
			_stick(id, axis, [-1.0, -.4, 0.0, 0.0, .4, 1.0][rng.randi_range(0, 5)])
		elif roll < 91:
			focused = not focused
			if focused:
				_regain_focus()
			else:
				_lose_focus()
			_after_event()
		elif roll < 93:
			if pads.seat_device(0) >= 0 or pads.seat_device(1) >= 0 or rng.randf() < .5:
				pads.simulate_disconnect(id)
			pads.simulate_connect(id, PAD_NAMES[id])
			_after_event()
		else:
			await process_frame
			_invariants()
		if rng.randf() < .12:
			await process_frame
			_invariants()
		var name := _surface()
		if name not in OWNED:
			# A match or sub-scene opened. Its own input is out of scope.
			await process_frame
			await _escape()
			next_route = events
	_regain_focus()
	for id in 2:
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, 0.0)
		pads.simulate_motion(id, JOY_AXIS_LEFT_Y, 0.0)
	await _escape()


# --- Teardown ----------------------------------------------------------------

func _census() -> Dictionary:
	var links := {}
	for info in pads.get_signal_list():
		links[info.name] = pads.get_signal_connection_list(info.name).size()
	return {nodes = root.get_children(), links = links,
			orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}


func _collect(node: Node, into: Array) -> void:
	into.append(weakref(node))
	for child in node.get_children(true):
		_collect(child, into)


## Free the front end while the lobby and its overlays are up, then compare
## with the state before boot.
func _teardown(baseline: Dictionary) -> void:
	await _go("lobby")
	_stick(0, JOY_AXIS_LEFT_Y, 1.0)
	var owned := []
	_collect(host, owned)
	_check(owned.size() > 10, "teardown census %d" % owned.size())
	host.free()
	host = null
	front = null
	pads.simulate_motion(0, JOY_AXIS_LEFT_Y, 0.0)
	_check(pads.auto_join, "auto-join restored")
	_reset_pads()
	for i in 4:
		await process_frame
	var alive := 0
	for ref in owned:
		alive += int(ref.get_ref() != null)
	_check(alive == 0, "%d of %d nodes survived teardown" % [alive, owned.size()])
	var after := _census()
	_check(after.nodes == baseline.nodes, "root children changed: %s" % [after.nodes])
	_check(after.orphans <= baseline.orphans, "orphans %d -> %d" % [baseline.orphans, after.orphans])
	for signal_name in baseline.links:
		_check(after.links[signal_name] == baseline.links[signal_name], "Pads.%s connections %d -> %d" % [
				signal_name, baseline.links[signal_name], after.links[signal_name]])
	_check(get_processed_tweens().is_empty(), "tween left running")
	for seat in 4:
		pads.leave(seat)
	for id in 2:
		pads.simulate_disconnect(id)
