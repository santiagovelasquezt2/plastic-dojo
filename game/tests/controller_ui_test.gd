extends SceneTree
## Use -- --review with a graphical renderer to capture the five review frames.
const MAIN := preload("res://scenes/main.tscn")
const SELECT := preload("res://scenes/ui/select_character.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Glyphs := Prompts.Glyphs
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Settings := preload("res://scripts/ui/controller_settings.gd")
const Overlay := preload("res://scripts/ui/controller_overlay.gd")
const Tutorial := preload("res://scripts/challenges/solo_tutorial.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MODELS := ["DualSense", "Xbox Controller", "USB Pad", "DualShock 4"]
const FAMILIES := [&"playstation", &"xbox", &"generic", &"playstation"]
# Expected glyph tokens and actual captions, independent of the UI definitions.
const EXPECTED := {
	"main": "east Back|south Select",
	"select": "south Select|east Back", "rules": "south Accept|east Cancel",
	"editor": "l1 Previous|r1 Next|south Select|east Back|west Rewards",
	"slots": "east Back|south Select",
	"rewards": "east Exit", "pause": "south Select",
	"controls": "l1 Previous|r1 Next|east Exit", "results": "north Details|south Ok",
	"ok": "south Ok", "lesson": "south Ok|east Back",
}
const CAPS := {"south": "Enter", "east": "Esc", "l1": "Q", "r1": "E", "north": "Home", "west": "R", "start": "Tab"}
var pads: Router
var cases := 0
var failures := 0
var path := OS.get_temp_dir().path_join("controller-ui-%d.cfg" % OS.get_process_id())


class Recorder extends Router:
	var calls := []

	func _start_joy_vibration(id: int, weak: float, strong: float, duration: float) -> void:
		calls.append([id, Vector3(weak, strong, duration)])


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 25:
			printerr("[CTLUI] FAIL ", reason)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _clear() -> void:
	for i in 4:
		pads.leave(i)
		pads.simulate_disconnect(i)
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	pads.rumble_intensity = 1.0
	pads.deadzone = 0


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	# --fixed-fps sets frame cadence. Exercise Jolt and the pulse limiter
	# with a matching physics rate as well.
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	print("[CTLUI] Physics %d Hz" % Engine.physics_ticks_per_second)
	_clear()
	if "--review" in OS.get_cmdline_user_args():
		await _review()
	else:
		_prompts()
		_layout_and_icons()
		_join()
		await _options()
		await _match()
		await _solo()
		await _rumble()
	_clear()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	await process_frame
	if failures == 0:
		print("[CTLUI] PASS %d cases" % cases)
	else:
		printerr("[CTLUI] FAIL %d of %d cases" % [failures, cases])
	quit(1 if failures else 0)


func _prompts() -> void:
	for id in 3:
		pads.simulate_connect(id, MODELS[id])
	for swapped in [false, true]:
		pads.swap_confirm_back = swapped
		for id in [0, 1, 2, 3, 1, 0]:
			var keys: bool = id == 3
			if keys:
				_key(KEY_ENTER)
			else:
				_tap(id, JOY_BUTTON_X)
			var kind: StringName = &"keyboard" if keys else FAMILIES[id]
			_check(pads.prompt_kind == kind, "live device %s" % kind)
			pads.simulate_motion((id + 1) % 3, JOY_AXIS_LEFT_X, .08)
			_check(pads.prompt_kind == kind, "drift rejected")
			for screen in EXPECTED:
				var items := Prompts.row(pads, screen)
				var expected: PackedStringArray = EXPECTED[screen].split("|")
				_check(items.size() == expected.size(), "%s row length" % screen)
				for i in expected.size():
					var parts := expected[i].split(" ", true, 1)
					var token := parts[0]
					var caption := parts[1]
					_check(items[i][1] == caption, "%s %s caption" % [kind, screen])
					if keys:
						var cap: String = CAPS[token]
						_check(Glyphs.label(kind, items[i][0]) == cap, "%s %s key" % [screen, caption])
					else:
						if swapped and token in ["south", "east"]:
							token = "south" if token == "east" else "east"
						_check(items[i][0] == token, "%s %s button" % [kind, screen])
				var width := Glyphs.prompt_row(null, kind, items, Vector2.ZERO, 35).size.x
				_check(width > 0 and width <= 1160, "%s %s footer width %f" % [kind, screen, width])
			var normal := Prompts.controls(pads, false)
			_check(normal.size() == 10 and normal[1][0] == &"west" and normal[3][0] == &"south", "combat invariant")
			for entry in Prompts.controls(pads, true):
				_check(Glyphs.label(kind, entry[0]) != "?", "solo controls %s" % entry[1])
			for lesson in Tutorial.INSTRUCTIONS:
				for entry in lesson:
					if entry is Array:
						var button := Prompts.button(pads, entry[0])
						_check(Glyphs.label(kind, button) != "?", "lesson %s" % entry[0])
						var w := Glyphs.prompt_row(null, kind, [[button, entry[1]]], Vector2.ZERO, 29).size.x
						_check(w < 445, "lesson line width %s %s %d" % [kind, entry[1], w])
			pads.simulate_motion((id + 1) % 3, JOY_AXIS_RIGHT_X, .8)
			_check(pads.prompt_kind == FAMILIES[(id + 1) % 3], "right stick switches glyphs")
	_clear()


func _layout_and_icons() -> void:
	# Only PlayStation controllers have a center touchpad.
	var panel := preload("res://scripts/ui/controller_panel.gd")
	_check(panel.has_touchpad(&"playstation"), "PlayStation keeps touchpad")
	for kind: StringName in [&"xbox", &"switch", &"generic", &"keyboard"]:
		_check(not panel.has_touchpad(kind), "%s has no touchpad" % kind)
	var flat := Settings.PANEL_RECT
	_check(Settings.FOOTER_Y > flat.get_center().y and Settings.FOOTER_Y + Prompts.TV.PROMPT * .5 <= flat.end.y - 16.0,
			"controls footer sits inside the panel")


## Players join on Select Character. Nothing announces it.
func _join() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	pads.auto_join = false
	for swapped in [false, true]:
		for count in range(1, 5):
			pads.swap_confirm_back = swapped
			var yes := JOY_BUTTON_B if swapped else JOY_BUTTON_A
			var no := JOY_BUTTON_A if swapped else JOY_BUTTON_B
			var card = SELECT.instantiate()
			host.add_child(card)
			for i in count:
				pads.simulate_connect(i, MODELS[i])
				_tap(i, JOY_BUTTON_DPAD_UP)
				_check(Lobby.human_seats() == range(i), "navigation does not join")
				_tap(i, yes)
				_check(Lobby.human_seats() == range(i + 1), "join %d" % i)
				_tap(i, yes)
				_check(card.locked[i] and Lobby.human_seats() == range(i + 1), "second press readies")
				_check(pads.seat_kinds[i] == FAMILIES[i] and pads.seat_label(i) == MODELS[i], "roster entry")
			for i in range(count - 1, 0, -1):
				_tap(i, no)
				_tap(i, no)
				_check(Lobby.human_seats() == range(i), "leave %d" % i)
			card.free()
			_clear()
	pads.auto_join = true
	pads.join_keyboard(0)
	pads.join_keyboard(1)
	_check(Lobby.human_seats() == [0, 1] and pads.seat_label(1) == "Keyboard 2", "both keyboards")
	pads.leave(1)
	for i in 3:
		pads.simulate_connect(i, MODELS[i])
		_tap(i, JOY_BUTTON_START)
		_check(pads.seat_device(i + 1) == i, "reserved keyboard")
	_check(pads.seat_kinds == [&"keyboard", &"playstation", &"xbox", &"generic"], "mixed roster")
	host.free()
	_clear()


func _options() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	pads.simulate_connect(0, MODELS[0])
	var settings: Settings = host.front.title.settings
	settings.settings_path = path
	_tap(0, JOY_BUTTON_START)
	_tap(0, JOY_BUTTON_DPAD_UP)
	_tap(0, JOY_BUTTON_A)
	_check(settings.visible and not settings.controls, "Options from the Main Menu")
	_check(Settings.LABELS == ["Adjust Screen", "Credits"], "Options rows")
	_tap(0, JOY_BUTTON_A)
	_check(settings.pattern, "Adjust Screen")
	pads.overscan = 2
	_tap(0, JOY_BUTTON_DPAD_RIGHT)
	_check(pads.overscan == 3, "margin applied")
	pads.overscan = 2
	pads.load_settings(path)
	_check(pads.overscan == 3, "margin saved")
	pads.overscan = 2
	_tap(0, JOY_BUTTON_B)
	# These have no screen. They still load from input.cfg.
	pads.deadzone = 1
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, .27)
	_check(pads.get_move(0).is_zero_approx(), "loose ignores drift")
	pads.deadzone = 2
	_check(pads.get_move(0).x > 0, "tight responds")
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 0)
	pads.swap_confirm_back = true
	pads.rumble_enabled = false
	pads.rumble_intensity = .75
	pads.deadzone = 1
	_check(pads.save_settings(path) == OK, "write input.cfg")
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	pads.rumble_intensity = .5
	pads.deadzone = 0
	pads.load_settings(path)
	_check(pads.swap_confirm_back and not pads.rumble_enabled and pads.rumble_intensity == .75 and pads.deadzone == 1, "round trip")
	for level in range(1, 5):
		for preset in 3:
			pads.deadzone = preset
			pads.rumble_intensity = level * .25
			_check(pads.save_settings(path) == OK, "write input.cfg")
			pads.deadzone = (preset + 1) % 3
			pads.rumble_intensity = 0
			pads.load_settings(path)
			_check(pads.deadzone == preset and pads.rumble_intensity == level * .25, "reload intensity / deadzone")
	pads.swap_confirm_back = false
	settings.open(true)
	_check(settings.visible and settings.controls, "Main Controls")
	_key(KEY_E)
	_check(settings._page == 1, "next page")
	_tap(0, JOY_BUTTON_LEFT_SHOULDER)
	_check(settings._page == 0 and pads.prompt_kind == &"playstation", "previous page and live switch")
	_tap(0, JOY_BUTTON_B)
	_check(not settings.visible, "close Main Controls")
	host._open_scene("res://scenes/ui/character_editor.tscn")
	await process_frame
	var editor := host.get_node_or_null("CharacterEditor")
	_check(editor != null and not host.menu.visible, "open editor")
	if editor:
		_key(KEY_ESCAPE)
		await process_frame
		_check(host.front.title.visible, "return from editor")
	host.free()
	_clear()


func _match() -> void:
	for i in 2:
		pads.simulate_connect(i, MODELS[i])
		pads.join(i)
	var host := MAIN.instantiate()
	root.add_child(host)
	host.bot_difficulty[1] = 3
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	var arena := host.get_node("GladeMatch")
	var overlay: Overlay = arena.hud.controller
	_tap(1, JOY_BUTTON_START)
	_check(paused and overlay.visible, "manual pause")
	# Pause menu has 4 items (Resume, Controls, Moves, End Session).
	# Controls (index 1) opens the Main Controls pages.
	_tap(1, JOY_BUTTON_DPAD_DOWN)
	_tap(1, JOY_BUTTON_A)
	_check(overlay.settings.visible and overlay.settings.controls, "Main Controls while paused")
	_key(KEY_ESCAPE)
	_tap(1, JOY_BUTTON_DPAD_DOWN)
	_tap(1, JOY_BUTTON_A)
	_check(paused and overlay.settings.visible and overlay.settings.controls and overlay.settings._page == 1,
			"Moves opens the second controls page while paused")
	_check([&"l1", "Hold RS for Lightning Ball"] in overlay.settings._moves()
			and [&"l3", "Hold RS to meditate"] in overlay.settings._moves(), "Xbox Chi modifiers")
	_key(KEY_SHIFT)
	_check(Prompts.controls(pads, false)[2] == [&"east", "Block"], "R only blocks on keyboard")
	var moves := overlay.settings._moves()
	for entry in [["Slam", "Y"], ["Hold for Lightning Ball", "Z"], ["Hold to meditate", "X"]]:
		var found := false
		for row in moves:
			if row[1] == entry[0] and Glyphs.label(&"keyboard", row[0]) == entry[1]:
				found = true
		_check(found, "match keyboard shortcut for " + entry[0])
	_tap(1, JOY_BUTTON_B)
	_check(paused and not overlay.settings.visible and overlay.cursor == 2, "Back returns to Moves")
	pads.simulate_disconnect(0)
	pads.simulate_disconnect(1)
	_check(paused and overlay.visible and pads.remembered_kind(0) == &"playstation", "remember lost device")
	for i in [1, 0]:
		pads.simulate_connect(i, MODELS[i])
	_check(paused and overlay.visible and pads.seat_device(0) == 0 and pads.seat_device(1) == 1, "both back, still paused")
	_key(KEY_F1)
	_check(not paused and not overlay.visible, "keyboard resume")
	pads.simulate_disconnect(1)
	_check(not paused and not overlay.visible and pads.disconnected(1), "P2 loss is silent")
	pads.simulate_connect(2, MODELS[1])
	_check(not paused and pads.seat_device(1) == 2, "reconnect under new ID")
	pads.simulate_disconnect(2)
	pads.leave(1)
	arena.bot_seats.append(1)
	_check(overlay.can_join(), "a CPU seat is open")
	await physics_frame
	await physics_frame
	_check(arena._brains.has(1) and arena._brains[1].difficulty == 3, "BotBrain assumed seat at chosen difficulty")
	pads.simulate_connect(1, MODELS[1])
	_tap(1, JOY_BUTTON_A)
	_check(not arena.bot_enabled and pads.seat_device(1) == 1 and not overlay.can_join(), "a new pad takes the CPU seat")
	_key(KEY_F1)
	_key(KEY_UP)
	_key(KEY_ENTER)
	await process_frame
	await process_frame
	_check(not paused and host.menu.visible and not host.has_node("GladeMatch"), "quit to menu")
	_check(host.bot_difficulty[1] == 3, "difficulty preserved")
	_clear()
	host._start_match("Glade", "Deathmatch", false, 180, 1, false)
	arena = host.get_node("GladeMatch")
	arena.fighters[1].health = 0
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
		if arena.hud.result >= 0:
			break
	_key(KEY_HOME)
	_check(arena.hud.controller.details and not arena.is_physics_processing(), "details hold scores")
	_key(KEY_ENTER)
	await process_frame
	await process_frame
	_check(host.menu.visible and not host.has_node("GladeMatch"), "Ok closes results")
	host.free()
	_clear()


func _solo() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	host._open_scene("res://scenes/challenges/solo_challenges.tscn")
	var solo := host.get_node_or_null("SoloChallenges")
	_check(solo != null and not host.menu.visible, "open Challenges")
	if solo:
		pads.simulate_connect(0, MODELS[0])
		_tap(0, JOY_BUTTON_A)
		var arena = solo.tutorial.arena
		_check(arena.frozen and arena.hud.lines == Tutorial.INSTRUCTIONS[0], "tutorial opening")
		_key(KEY_SHIFT)
		_check(pads.prompt_kind == &"keyboard" and arena.frozen, "change device while frozen")
		_tap(0, JOY_BUTTON_A)
		_check(not arena.frozen, "resume with pad")
		pads.simulate_disconnect(0)
		_check(not paused and not arena.hud.controller.visible, "solo disconnect is silent")
		_key(KEY_ESCAPE)
		pads.simulate_connect(1, MODELS[1])
		_tap(1, JOY_BUTTON_A)
		_check(pads.seat_device(0) == 1, "selecting P2 pad owns solo fighter")
		_tap(1, JOY_BUTTON_A)
		_check(not solo.tutorial.arena.frozen, "P2 can dismiss the card")
		_key(KEY_ESCAPE)
		_check(pads.seat_device(1) == 1 and pads.disconnected(0), "seats restored after solo")
		_key(KEY_ESCAPE)
		await process_frame
		_check(host.menu.visible, "return to the menu")
	host.free()
	_clear()


func _rumble() -> void:
	var stub := Recorder.new()
	for i in 2:
		stub.simulate_connect(i + 4, MODELS[i])
		stub.join(i + 4)
	var host := MAIN.instantiate()
	root.add_child(host)
	host.bot_seats.clear()
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	var arena := host.get_node("GladeMatch")
	var adapter = arena.hud.controller.feedback
	adapter.pads = stub
	for i in 2:
		var fighter: Fighter = arena.fighters[i]
		for preset in [&"hit", &"big_hit", &"knockdown", &"grab", &"throw", &"victory"]:
			stub.rumble_intensity = .5
			var before := stub.calls.size()
			match preset:
				&"hit", &"big_hit", &"knockdown":
					fighter._hit_state = Fighter.HitTier.HEAVY_STAGGER if preset == &"big_hit" else Fighter.HitTier.LIGHT
					fighter.impact.emit(preset == &"knockdown")
				&"grab": fighter.combat_cue.emit(&"grab", Vector3.ZERO)
				&"throw": fighter.prop_thrown.emit(Vector3.RIGHT)
				&"victory": arena.mode.round_ended.emit(i + 1)
			_check(stub.calls.size() == before + 1, "pulse %s" % preset)
			if stub.calls.size() > before:
				var call: Array = stub.calls.back()
				var pulse: Vector3 = Router.RUMBLE[preset]
				_check(call[0] == i + 4, "only owning seat")
				_check(call[1].is_equal_approx(pulse * Vector3(.5, .5, 1)), "scaled motors %s" % preset)
			for j in 8:
				if preset == &"victory":
					arena.mode.round_ended.emit(i + 1)
				fighter.impact.emit(false)
				_check(stub.calls.size() == before + 1, "rate limit %s" % preset)
			for tick in ceili(.61 * Engine.physics_ticks_per_second):
				await physics_frame
	var count := stub.calls.size()
	arena.mode.round_ended.emit(0)
	arena.fighters[0].combat_cue.emit(&"hit", Vector3.ZERO)
	_check(stub.calls.size() == count, "weapon cue on attacker does not buzz")
	stub.rumble_enabled = false
	arena.fighters[0].impact.emit(true)
	stub.rumble_enabled = true
	arena.bot_enabled = true
	arena.fighters[1].impact.emit(true)
	_check(stub.calls.size() == count, "silent tie, rumble off, CPU")
	arena._spawn_pair()
	arena.fighters[0].combat_cue.emit(&"grab", Vector3.ZERO)
	_check(stub.calls.size() == count + 1, "feedback rebound on respawn")
	arena.mode.round_ended.emit(1)
	_check(stub.calls.size() == count + 2, "victory interrupts a lesser pulse")
	for tick in floori(.5 * Engine.physics_ticks_per_second):
		await physics_frame
		arena.fighters[0].impact.emit(false)
	_check(stub.calls.size() == count + 2, "victory duration plus quiet time")
	host.free()
	stub.free()


func _capture(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var dir := OS.get_temp_dir().path_join("plastic-dojo-review")
	DirAccess.make_dir_recursive_absolute(dir)
	_check(img != null and img.save_png(dir.path_join("ui_" + label + ".png")) == OK, "capture " + label)


func _review() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "review requires a graphical renderer")
		return
	var host := MAIN.instantiate()
	root.add_child(host)
	for i in 3:
		pads.simulate_connect(i, MODELS[i])
	_tap(0, JOY_BUTTON_RIGHT_SHOULDER)
	await _capture("ps5")
	_tap(1, JOY_BUTTON_RIGHT_SHOULDER)
	await _capture("xbox")
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	await physics_frame
	pads.simulate_disconnect(0)
	await _capture("disconnect_silent")
	host.free()
