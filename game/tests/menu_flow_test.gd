extends SceneTree
## Front-end flow through real input events as DualSense, Xbox pad and keyboard:
## Main Menu round trips, focus, stage / mode / character select, the Challenges
## unlock chain, hotplug in Challenges and mashing. Glyphs, legends,
## lobby claims and match play live in controller_ui / couch_e2e / input_layer.

const MAIN := preload("res://scenes/main.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const Progress := preload("res://scripts/challenges/solo_progress.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")
const Item := Front.Title.Item

const PS := 0
const XBOX := 1
const KB := 2
const NAMES := ["DualSense", "Xbox", "Keyboard"]
const MODELS := ["DualSense Wireless Controller", "Xbox Series X Controller"]
const BUTTONS := {"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
		"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
		"ok": JOY_BUTTON_A, "back": JOY_BUTTON_B, "start": JOY_BUTTON_START,
		"preset": JOY_BUTTON_Y}
const KEYS := {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT,
		"ok": KEY_ENTER, "back": KEY_ESCAPE, "start": KEY_ENTER, "preset": KEY_HOME}

var pads: Node
var host: Node
var title: Front.Title
var menu: Menu
var cases := 0
var failures := 0
var context := ""
var hz := 60
## Pad currently driven. Device IDs change on reconnect.
var dev := PS
var ids := [1, 2, -1]
var scratch := DirAccess.create_temp("dojo-menu-flow-")
var cfg_path := scratch.get_current_dir().path_join("input.cfg")
var save_path := scratch.get_current_dir().path_join("challenges.cfg")
var parts_path := scratch.get_current_dir().path_join("fighters.cfg")


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> bool:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 60:
			printerr("[MENU_FLOW] FAIL %d Hz [%s] %s" % [hz, context, what])
	return ok


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	_clear()
	var before := _user_files()

	for device in [PS, XBOX, KB]:
		await _main_menu(device)
		await _stage_and_mode(device)
		await _select_character(device)
		await _unlock_chain(device)
		await _hold_repeat(device)
		await _mashing(device)
	for device in [PS, XBOX]:
		await _ai_sheet_hotplug(device)
		await _menu_hotplug(device)
		await _run_hotplug(device)
		await _second_seat_owner(device)

	context = "saves"
	_check(_user_files() == before, "user:// saves untouched")
	for file in DirAccess.get_files_at(scratch.get_current_dir()):
		DirAccess.remove_absolute(scratch.get_current_dir().path_join(file))
	_clear()
	await process_frame
	if failures == 0:
		print("[MENU_FLOW] PASS %d Hz, %d cases" % [hz, cases])
	else:
		printerr("[MENU_FLOW] FAIL %d Hz, %d of %d cases" % [hz, failures, cases])
	quit(int(failures > 0))


func _user_files() -> Array:
	var result := []
	for path: String in [Progress.SAVE_PATH, "user://input.cfg", Parts.SAVE_PATH]:
		result.append(FileAccess.get_md5(path) if FileAccess.file_exists(path) else "absent")
	return result


# --- input ------------------------------------------------------------------

func _connect_pad(device: int, id: int) -> void:
	ids[device] = id
	pads.simulate_connect(id, MODELS[device])


func _unplug(device := dev) -> void:
	pads.simulate_disconnect(ids[device])


func _hold(what: String, pressed: bool, device := dev) -> void:
	if device == KB:
		var event := InputEventKey.new()
		event.keycode = KEYS[what]
		event.physical_keycode = KEYS[what]
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	else:
		pads.simulate_button(ids[device], BUTTONS[what], pressed)


func _button(id: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = id
	return event


func _tap(what: String, device := dev) -> void:
	_hold(what, true, device)
	_hold(what, false, device)


func _stick(value: float, axis := JOY_AXIS_LEFT_Y) -> void:
	pads.simulate_motion(ids[dev], axis, value)


func _seconds(time: float) -> void:
	for i in roundi(hz * time):
		await physics_frame


func _frames(count := 2) -> void:
	for i in count:
		await process_frame


# --- screens ----------------------------------------------------------------

func _clear() -> void:
	for key: Key in KEYS.values():
		if Input.is_physical_key_pressed(key):
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			Input.parse_input_event(event)
	Input.flush_buffered_events()
	for seat in 4:
		pads.leave(seat)
	for id in 16:
		pads.simulate_disconnect(id)
	ids = [1, 2, -1]
	pads.swap_confirm_back = false


## Fresh main.tscn on the Press Start card, then join with the device.
func _boot(device: int, tag: String) -> void:
	dev = device
	context = "%s %s" % [tag, NAMES[device]]
	_clear()
	if device != KB:
		_connect_pad(device, device + 1)
	host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	host.editor_save_path = parts_path
	title = host.front.title
	menu = host.menu
	title.settings.settings_path = cfg_path
	await process_frame
	_tap("start")
	_check(not title.waiting and title.cursor == Item.MULTIPLAYER, "join from Press Start")


func _teardown() -> void:
	if is_instance_valid(host):
		host.free()
	host = null
	paused = false
	_clear()
	await process_frame


func _solo() -> Game:
	return host.get_node_or_null("SoloChallenges") as Game


## Exactly one screen owns the player and its focus sits on a real, shown item.
func _focus(tag: String) -> void:
	var shown: Array[String] = []
	var solo := _solo()
	var editor := host.get_node_or_null("CharacterEditor")
	if title.visible:
		shown.append("title")
		_check(title.cursor >= 0 and title.cursor < title.CHOICES.size(), tag + " title cursor %d" % title.cursor)
	if menu.visible:
		shown.append("multiplayer")
		_check(menu.stage_index >= 0 and menu.stage_index < Menu.STAGES.size(), tag + " stage in range")
		_check(menu.is_mode_available(menu.stage_index, menu.mode_index), tag + " mode row is available")
		_check(menu.page != menu.Page.SETTINGS or (menu.setting >= 0 and menu.setting < menu._settings_count()),
				tag + " settings row %d shown" % menu.setting)
	if host.selector:
		shown.append("select")
		for seat in 4:
			_check(host.selector.choices[seat] >= 0 and host.selector.choices[seat] < 10, tag + " costume in range")
		_check(not host.selector.ai_open or (host.selector.cursor >= 0
				and host.selector.cursor < host.selector._rows.size()), tag + " AI row in range")
	if solo and not solo.is_queued_for_deletion():
		shown.append("challenges")
		if solo.menu.visible:
			_check(solo.menu.selection >= 0 and solo.menu.selection < 9, tag + " challenge row %d" % solo.menu.selection)
			_check(solo.arena == null and solo.tutorial == null and not solo.active, tag + " no run behind the menu")
		else:
			_check(solo.arena != null or solo.tutorial != null, tag + " a hidden menu means a run exists")
	if editor and not editor.is_queued_for_deletion():
		shown.append("editor")
	_check(shown.size() == 1, tag + " one active screen, got %s" % [shown])


# --- Main Menu --------------------------------------------------------------

func _main_menu(device: int) -> void:
	await _boot(device, "main")
	var count := Item.OPTIONS + 1
	for i in count:
		_tap("down")
		_check(title.cursor == (i + 1) % count, "down %d wraps" % i)
	for i in count:
		_tap("up")
		_check(title.cursor == posmod(-i - 1, count), "up %d wraps" % i)
	if device != KB:
		# One sweep is one step: ramp, jitter inside the hysteresis, release.
		for value: float in [.2, .4, .54]:
			_stick(value)
		_check(title.cursor == 0, "partial stick does not move")
		for value: float in [.6, 1.0, .45, .9, .36, 1.0, 0.0]:
			_stick(value)
		_check(title.cursor == 1, "one deflection, one step, got %d" % title.cursor)
		for value: float in [-.7, -1.0, 0.0]:
			_stick(value)
		_check(title.cursor == 0, "stick up steps back")
		_stick(-1.0)
		_stick(0.0)
		_check(title.cursor == count - 1, "stick wraps upward")
		_tap("down")
	_tap("left")
	_tap("right")
	_check(title.visible and title.cursor == 0, "left / right leave the list alone")

	for line in count:
		while title.cursor != line:
			_tap("down")
		var tag: String = title.CHOICES[line]
		_tap("ok")
		await _frames()
		_focus(tag + " open")
		match line:
			Item.MULTIPLAYER:
				_check(menu.visible and menu.page == menu.Page.LEVEL, "Multiplayer opens on stage select")
				_tap("back")
			Item.CHALLENGES:
				_check(_solo() != null and _solo().menu.visible and _solo().menu.selection == 0, "Challenges menu")
				_tap("back")
			Item.TUTORIAL:
				var solo := _solo()
				_check(solo != null and solo.tutorial != null, "Tutorial runs straight from the Main Menu")
				_tap("back")
				await _frames()
				# It currently lands on the Challenges menu first. Reference: UNKNOWN.
				if _solo() and _solo().menu.visible:
					_check(_solo().menu.selection == 0, "Tutorial row focused after the lesson")
					_tap("back")
			Item.EDITOR:
				_check(host.get_node_or_null("CharacterEditor") != null, "editor opens")
				_tap("back")
			Item.OPTIONS:
				_check(title.settings.visible, "Options opens")
				_tap("back")
		await _frames()
		_focus(tag + " back")
		_check(title.visible and not title.waiting and title.cursor == line and not paused,
				tag + " returns to the same Main Menu line")
		_check(_solo() == null and host.get_node_or_null("CharacterEditor") == null, tag + " screen freed")

	_tap("back")
	_check(title.waiting and pads.seat_device(0) < 0 and pads.keyboard_seats.is_empty(), "Back to Press Start")
	_tap("start")
	_check(not title.waiting and title.cursor == 0, "rejoin")
	await _teardown()


# --- stage, mode, rules -----------------------------------------------------

func _stage_and_mode(device: int) -> void:
	await _boot(device, "stage/mode")
	_tap("ok")
	var first := menu.stage_index
	for i in Menu.STAGES.size():
		_tap("down")
		_focus("stage down")
	_check(menu.stage_index == first, "stage list wraps downward")
	for i in Menu.STAGES.size():
		_tap("up")
	_check(menu.stage_index == first, "stage list wraps upward")
	_tap("down")
	var stage := menu.stage_index
	_tap("ok")
	for i in Menu.MODES.size() * 2:
		_tap("down" if i < Menu.MODES.size() else "up")
		_focus("mode")
	_tap("down")
	_tap("down")
	var mode := menu.mode_index
	_check(menu.page == menu.Page.MODE and mode != 0, "a non-default mode is picked")
	_tap("back")
	_check(menu.page == menu.Page.LEVEL and menu.stage_index == stage and menu.mode_index == mode,
			"Back to stage keeps stage and mode")
	_tap("ok")
	_check(menu.page == menu.Page.MODE and menu.mode_index == mode, "forward again keeps mode")
	_tap("ok")
	for i in menu._settings_count():
		_tap("down")
	_check(menu.page == menu.Page.SETTINGS and menu.setting == 0, "settings rows wrap")
	_tap("up")
	_check(menu.setting == menu._settings_count() - 1, "settings rows wrap upward")
	_tap("down")
	_tap("back")
	_tap("back")
	_tap("back")
	_check(title.visible and not menu.visible, "three Backs reach the Main Menu")
	_tap("ok")
	_check(menu.page == menu.Page.LEVEL and menu.stage_index == stage and menu.mode_index == mode,
			"re-entering keeps stage and mode")
	_tap("ok")
	_tap("ok")
	_tap("right") # Teams: Yes.
	_tap("down")
	_tap("right") # Next time preset.
	var time := menu.time_index
	_tap("ok")
	await _frames()
	_check(host.selector != null, "rules Accept opens Select Character")
	_tap("back")
	await _seconds(.4)
	_check(host.selector == null and menu.visible and menu.page == menu.Page.SETTINGS,
			"Back from Select Character reopens the rules")
	_check(menu.stage_index == stage and menu.mode_index == mode and menu.team and menu.time_index == time,
			"stage, mode and rules survive Select Character")
	_focus("after select")
	await _teardown()


# --- character select -------------------------------------------------------

func _open_select() -> void:
	_tap("ok") # Multiplayer
	_tap("ok") # stage
	_tap("ok") # mode
	_tap("ok") # rules
	await _frames()


func _select_character(device: int) -> void:
	await _boot(device, "select")
	await _open_select()
	var select = host.selector
	if not _check(select != null, "selector open"):
		await _teardown()
		return
	_check(select.human(0) and select.owner_seat == 0 and not select.locked[0], "host seated, browsing")
	for i in 10:
		_tap("right")
	_check(select.choices[0] == 0, "costumes wrap right")
	_tap("left")
	_check(select.choices[0] == 9, "costumes wrap left")
	_tap("ok")
	_tap("left")
	_check(select.locked[0] and select.choices[0] == 9, "a locked pick cannot change")
	_tap("start")
	_check(host.selector == select and not select.can_start(), "one fighter cannot start")
	_tap("back")
	_check(not select.locked[0] and select.human(0) and host.selector == select, "Back unlocks first")

	# AI sheet: cancel discards, accept applies.
	if device == KB:
		_key_tap(KEY_F)
	else:
		_tap("preset")
	_check(select.ai_open and select.cursor == 0, "AI sheet open")
	_tap("right")
	_tap("back")
	_check(not select.ai_open and select.ai == [-1, -1, -1, -1], "AI cancel discards the draft")
	if device == KB:
		_key_tap(KEY_F)
	else:
		_tap("preset")
	for i in select._rows.size():
		_tap("down")
	_check(select.cursor == 0, "AI rows wrap")
	_tap("up")
	_check(select.cursor == select._rows.size() - 1, "AI rows wrap upward")
	_tap("down")
	_tap("right")
	_focus("AI sheet")
	_tap("ok")
	_check(not select.ai_open and select.ai[1] >= 0, "AI accept applies")
	_tap("ok")
	_check(select.can_start(), "human plus CPU can start")

	if device != KB:
		var other := XBOX if device == PS else PS
		_connect_pad(other, other + 1)
		_tap("ok", other)
		_check(select.human(2) and pads.seat_device(2) == ids[other] and not select.can_start(),
				"guest joins the first free well")
		_tap("ok", other)
		_tap("back", other)
		_check(select.human(2) and not select.locked[2], "guest unlocks")
		_tap("back", other)
		_check(not select.human(2) and host.selector == select, "guest leaves, screen stays")
		_tap("ok", other)
		_check(select.human(2), "guest rejoins")
		_tap("back", other)

	_tap("back") # unlock
	_tap("back") # host leaves the screen
	await _seconds(.4)
	_check(host.selector == null and menu.visible and menu.page == menu.Page.SETTINGS, "host Back closes")
	_focus("after host Back")
	await _teardown()


func _key_tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _ai_sheet_hotplug(device: int) -> void:
	await _boot(device, "AI hotplug")
	await _open_select()
	var select = host.selector
	if not _check(select != null, "selector open"):
		await _teardown()
		return
	var other := XBOX if device == PS else PS
	_connect_pad(other, other + 1)
	_tap("ok", other)

	# The guest is unplugged while the host edits the sheet.
	_tap("preset")
	_unplug(other)
	_check(select.ai_open, "unrelated unplug keeps the sheet")
	_tap("right")
	_tap("ok")
	_check(not select.ai_open and select.ai.count(-1) == 3, "sheet still accepts")
	_connect_pad(other, 9)
	_check(pads.seat_device(1) < 0 and not select.human(1), "a lost pad gives its well back")
	_tap("ok", other)
	var guest: int = pads.event_seat(_button(9))
	_check(guest > 0 and select.human(guest) and not select.locked[guest], "guest rejoins under a new ID")

	# The editor is unplugged with its sheet open.
	var applied: Array = select.ai.duplicate()
	_tap("preset")
	_tap("right")
	_unplug()
	_check(not select.ai_open and select.ai == applied, "losing the editor cancels the draft")
	_check(not select.human(0) and select.owner_seat == guest, "the guest hosts the screen")
	_check(not select.can_start(), "cannot start before anyone is ready")
	_tap("ok", other)
	_check(select.locked[guest], "the other pad still works")
	_connect_pad(device, 11)
	_tap("ok")
	_check(pads.seat_device(0) == 11 and not select.locked[0], "editor rejoins the empty first well")
	_check(not select.can_start(), "cannot start while the editor is choosing")
	_tap("preset")
	_check(select.ai_open, "sheet reopens")
	_tap("back")
	_tap("ok")
	_check(select.locked[0] and select.can_start(), "no softlock after the sheet hotplug")
	_focus("sheet hotplug")
	await _teardown()


# --- Challenges -------------------------------------------------------------

## Open Challenges from the Main Menu and point its saves at the scratch file.
func _open_challenges() -> Game:
	while title.cursor != Item.CHALLENGES:
		_tap("down")
	_tap("ok")
	await _frames()
	var solo := _solo()
	_check(solo != null and solo.menu.visible, "Challenges open")
	if solo:
		solo.save_path = save_path
	return solo


func _unlock_all(solo: Game) -> void:
	for row in 8:
		solo.menu.awards[row] = 1


## Accept on a row shows its objective card, accept again starts it.
func _start_row(solo: Game, row: int, device := dev) -> void:
	_tap("ok", device)
	await _frames()
	if row == 0:
		return
	_check(solo.briefing and not solo.active and not solo.menu.visible and solo.mode == row
			and solo.arena.fighters.size() == 2, "objective card with the host for row %d" % row)
	_tap("ok", device)
	await _frames()
	_check(not solo.briefing, "Ok leaves the objective card")


## Results, Statistics, Retry / Quit to Menu, then Quit.
func _leave_results(solo: Game, device := dev) -> void:
	var hud = solo.arena.hud
	for page: int in [hud.Page.STATISTICS, hud.Page.AGAIN]:
		_tap("ok", device)
		_check(hud.page == page and hud.results and not solo.menu.visible, "results page %d" % page)
	_check(not hud.quit, "Retry has the focus")
	_tap("down", device)
	_check(hud.quit, "Quit to Menu has the focus")
	_tap("ok", device)
	await _frames()


func _running(solo: Game, row: int) -> bool:
	return not solo.menu.visible and solo.mode == row and (
			solo.tutorial != null if row == 0 else solo.arena != null and solo.active)


## Leave a live run the way a player does.
func _quit_run(row: int) -> void:
	if dev == KB or row == 0:
		_tap("back")
	else:
		_tap("start")
		for i in 3:
			_tap("down")
		_tap("ok")


func _finish_run(solo: Game) -> void:
	solo.seconds_left = .05
	for i in hz:
		await physics_frame
		if not solo.active:
			break
	_check(not solo.active and solo.arena != null and solo.arena.hud.results, "results screen")


## Every row: locked until the row above has a medal, launches, Back keeps focus.
func _unlock_chain(device: int) -> void:
	await _boot(device, "unlock")
	var solo := await _open_challenges()
	if not solo:
		await _teardown()
		return
	for row in 9:
		context = "unlock %s row %d" % [NAMES[device], row]
		_check(solo.menu.selection == row and Progress.unlocked(row, solo.menu.awards), "unlocked and focused")
		if row < 8:
			_tap("down")
			_tap("ok")
			await _frames()
			_check(solo.menu.visible and solo.mode == -1 and solo.arena == null and solo.tutorial == null,
					"locked row %d does not launch" % (row + 1))
			_tap("up")
		await _start_row(solo, row)
		if not _check(_running(solo, row), "row launches"):
			break
		_focus("launched")
		_quit_run(row)
		await _frames()
		_check(solo.menu.visible and solo.menu.selection == row and not paused, "Back returns on the same row")
		_focus("after Back")
		if row > 0:
			_tap("ok")
			await _frames()
			_tap("back")
			await _frames()
			_check(solo.menu.visible and solo.arena == null and not solo.briefing, "Back leaves the objective card")
		if row == 8:
			break
		await _start_row(solo, row)
		if row == 0:
			solo.tutorial.completed.emit()
			_tap("back")
		else:
			solo._award(Game.CUTS[row][0])
			await _finish_run(solo)
			await _leave_results(solo)
		await _frames()
		_check(solo.menu.visible and solo.menu.selection == row and solo.menu.awards.get(row, 0) > 0,
				"medal recorded and focus kept")
		_tap("down")
		_check(Progress.unlocked(row + 1, solo.menu.awards), "medal unlocks the next row")
	_check(Progress.read(save_path).awards.size() == 8, "medals reach the scratch save")
	_tap("back")
	await _frames()
	_check(title.visible and title.cursor == Item.CHALLENGES, "Back to the Main Menu")

	# The scratch save restores the same unlocks on a fresh screen.
	var reload := SOLO.instantiate() as Game
	reload.save_path = save_path
	root.add_child(reload)
	for row in 9:
		_check(Progress.unlocked(row, reload.menu.awards), "row %d unlocked after reload" % row)
	reload.free()
	DirAccess.remove_absolute(save_path)
	await _teardown()


func _hold_repeat(device: int) -> void:
	await _boot(device, "repeat")
	var solo := await _open_challenges()
	if not solo:
		await _teardown()
		return
	for source in (["key"] if device == KB else ["dpad", "stick"]):
		for direction in [1, -1]:
			context = "repeat %s %s %+d" % [NAMES[device], source, direction]
			var what := "down" if direction > 0 else "up"
			solo.menu.selection = 0
			if source == "stick":
				_stick(direction)
			else:
				_hold(what, true)
			_check(solo.menu.selection == posmod(direction, 9), "immediate first step")
			# Delay .45 s, then every .11 s. Sample between the edges.
			await _seconds(.38)
			_check(solo.menu.selection == posmod(direction, 9), "no repeat before the delay")
			await _seconds(.125)
			_check(solo.menu.selection == posmod(2 * direction, 9), "first repeat at .45 s")
			await _seconds(.33)
			_check(solo.menu.selection == posmod(5 * direction, 9), "interval, got %d" % solo.menu.selection)
			await _seconds(.66)
			_check(solo.menu.selection == posmod(11 * direction, 9), "wraps while held, got %d" % solo.menu.selection)
			if source == "stick":
				_stick(0.0)
			else:
				_hold(what, false)
			var rest: int = solo.menu.selection
			await _seconds(.7)
			_check(solo.menu.selection == rest, "release stops the repeat")
			_focus("held")

	if device != KB:
		context = "repeat %s sweeps" % NAMES[device]
		solo.menu.selection = 4
		for i in 33:
			var angle := TAU * i / 32.0
			_stick(cos(angle), JOY_AXIS_RIGHT_Y)
			_stick(sin(angle), JOY_AXIS_RIGHT_X)
		_stick(1.0, JOY_AXIS_LEFT_X)
		_stick(-1.0, JOY_AXIS_LEFT_X)
		_stick(0.0, JOY_AXIS_LEFT_X)
		_check(solo.menu.selection == 4, "right stick and left X leave the cursor")
		_stick(1.0)
		_stick(-1.0) # Flick straight through centre.
		_check(solo.menu.selection == 4, "reversal steps back")
		await _seconds(.5)
		_check(solo.menu.selection == 3, "reversal repeats in the new direction")
		_stick(0.0)

		context = "repeat %s stick noise" % NAMES[device]
		solo.menu.selection = 0
		_hold("down", true)
		_stick(.04) # A resting stick jitters while the D-pad is held.
		_stick(0.0)
		await _seconds(.5)
		_check(solo.menu.selection == 2, "D-pad repeat survives stick noise, row %d" % solo.menu.selection)
		_hold("down", false)

	context = "repeat %s accept" % NAMES[device]
	solo.menu.selection = 1
	_hold("down", true)
	_tap("ok") # Locked row.
	await _seconds(.7)
	_check(solo.menu.selection == 2 and solo.menu.visible, "Accept ends the repeat")
	_hold("down", false)
	await _teardown()


# --- hotplug ----------------------------------------------------------------

func _menu_hotplug(device: int) -> void:
	await _boot(device, "menu hotplug")
	var solo := await _open_challenges()
	if not solo:
		await _teardown()
		return
	_hold("down", true)
	_unplug()
	var row: int = solo.menu.selection
	await _seconds(.8)
	_check(solo.menu.selection == row, "unplugging a held D-pad stops the repeat")
	_connect_pad(device, ids[device]) # Same ID.
	_tap("down")
	_check(solo.menu.selection == row + 1, "same ID reconnect navigates")
	_stick(1.0)
	_unplug()
	row = solo.menu.selection
	await _seconds(.8)
	_check(solo.menu.selection == row, "unplugging a held stick stops the repeat")
	_connect_pad(device, 7)
	_tap("down")
	_check(solo.menu.selection == row + 1, "new ID reconnect navigates")
	_focus("reconnected")
	_tap("back")
	await _frames()
	_check(title.visible, "new ID can leave")
	await _teardown()


func _run_hotplug(device: int) -> void:
	await _boot(device, "run hotplug")
	var solo := await _open_challenges()
	if not solo:
		await _teardown()
		return
	_unlock_all(solo)
	_tap("down")
	await _start_row(solo, 1)
	# Losing a pad is silent: no card, no pause, and the seat stays reserved.
	_unplug()
	_check(not paused and not solo.arena.hud.controller.visible and solo.active, "unplug is silent in a run")
	var left := solo.seconds_left
	await _seconds(.2)
	_check(solo.seconds_left < left, "clock runs on")
	_connect_pad(device, 8)
	_check(not paused and pads.seat_device(0) == 8 and _running(solo, 1), "the pad gets its seat back in the run")
	_tap("start")
	_check(paused, "the returned pad can pause")
	_tap("start")
	_check(not paused, "and resume")

	context = "results hotplug " + NAMES[device]
	await _finish_run(solo)
	_unplug()
	_check(not paused and solo.arena.hud.results and not solo.arena.hud.controller.visible, "unplug is silent on results")
	_connect_pad(device, 9)
	_check(pads.seat_device(0) == 9 and solo.arena.hud.results, "still on results")
	await _leave_results(solo)
	_check(solo.menu.visible and solo.menu.selection == 1, "results dismiss after reconnect")
	_tap("down")
	_check(solo.menu.selection == 2, "menu navigates after results hotplug")

	context = "results retry " + NAMES[device]
	_tap("up")
	await _start_row(solo, 1)
	await _finish_run(solo)
	# Retry plays the same row again.
	for i in 3:
		_tap("ok")
	await _frames()
	_check(_running(solo, 1) and not solo.arena.hud.results and solo.score == 0, "Retry starts over")
	_quit_run(1)
	await _teardown()

	# The pad never returns: Escape leaves the run, then a different pad takes over.
	await _boot(device, "dead pad")
	solo = await _open_challenges()
	_unlock_all(solo)
	_tap("down")
	await _start_row(solo, 1)
	_unplug()
	_tap("back", KB)
	await _frames()
	_check(solo.menu.visible and not paused and solo.arena == null, "Escape leaves a run without its pad")
	var other := XBOX if device == PS else PS
	_connect_pad(other, 6)
	_tap("ok", other) # Claims the menu.
	_check(pads.seat_device(0) == 6 and solo.menu.visible, "replacement pad claims the seat")
	var before: int = solo.menu.selection
	_tap("down", other)
	_check(solo.menu.selection == before + 1, "replacement pad navigates")
	_tap("back", other)
	await _frames()
	_check(title.visible, "replacement pad leaves Challenges")
	await _teardown()


## Two pads on Select Character, then P1's drops out: P2 hosts with seat 0 empty.
func _boot_second_seat(device: int, tag: String) -> int:
	await _boot(device, tag)
	var other := XBOX if device == PS else PS
	_connect_pad(other, other + 1)
	await _open_select()
	_tap("ok", other)
	_unplug()
	_check(host.selector != null and host.selector.owner_seat == 1, "P2 hosts Select Character")
	_tap("back", other)
	await _seconds(.4)
	for i in 3:
		_tap("back", other)
	await _frames()
	dev = other
	_check(title.visible and host.front.menu_owner == 1 and pads.seat_device(0) < 0
			and pads.seat_device(1) == ids[other], "P2 hosts the Main Menu")
	return other


func _second_seat_owner(device: int) -> void:
	var other := await _boot_second_seat(device, "P2 hotplug")
	var solo := await _open_challenges()
	if solo:
		_hold("down", true)
		_unplug()
		var row: int = solo.menu.selection
		await _seconds(.8)
		_check(solo.menu.selection == row, "P2 unplug stops the held repeat, %d -> %d" % [row, solo.menu.selection])
		_connect_pad(other, 7)
		_check(pads.seat_device(1) == 7, "P2 reclaims under a new ID")
		row = solo.menu.selection
		_tap("down")
		_check(solo.menu.selection == posmod(row + 1, 9), "P2 navigates after reconnect")
		_tap("back")
		await _frames()
		_check(title.visible, "P2 can leave Challenges after reconnect")
	await _teardown()

	other = await _boot_second_seat(device, "P2 locked row")
	solo = await _open_challenges()
	if solo:
		_tap("down")
		for i in 3:
			_tap("ok") # Locked row, mashed.
			await _frames(1)
		_check(solo.menu.visible, "locked row never launches")
		_tap("back")
		await _frames()
		_check(pads.seat_device(1) == ids[other] and pads.seat_device(0) < 0,
				"locked Accept leaves seats alone, P1=%d P2=%d" % [pads.seat_device(0), pads.seat_device(1)])
	await _teardown()

	other = await _boot_second_seat(device, "P2 tutorial")
	while title.cursor != Item.TUTORIAL:
		_tap("down")
	_tap("ok")
	await _frames()
	_check(_solo() != null and pads.seat_device(0) == ids[other], "the Tutorial borrows seat 0")
	_solo().show_menu()
	await _frames()
	_check(pads.seat_device(1) == ids[other] and pads.seat_device(0) < 0, "seat returned after the Tutorial")
	await _teardown()

	other = await _boot_second_seat(device, "P2 run")
	solo = await _open_challenges()
	if solo:
		_unlock_all(solo)
		for i in 2:
			_tap("down" if i == 0 else "up")
			var row: int = solo.menu.selection
			await _start_row(solo, row)
			_check(_running(solo, row) and pads.seat_device(0) == ids[other], "run borrows seat 0")
			_quit_run(row)
			await _frames()
			_check(solo.menu.visible and pads.seat_device(1) == ids[other] and pads.seat_device(0) < 0,
					"seat returned after row %d" % row)
	await _teardown()


# --- mashing ----------------------------------------------------------------

func _mash(what: Array, count: int, tag: String) -> void:
	for i in count:
		_tap(what[i % what.size()])
		await process_frame
		_focus("%s #%d" % [tag, i])


func _mashing(device: int) -> void:
	await _boot(device, "mash")
	await _mash(["ok"], 14, "accept")
	await _mash(["back"], 3, "back")
	await _seconds(.4)
	await _mash(["back"], 12, "back")
	_check(title.visible and title.waiting and host.selector == null, "Back mash ends on Press Start")
	await _mash(["ok", "back"], 20, "alternate from Press Start")
	await _mash(["ok", "ok", "back"], 30, "two in, one out")
	await _seconds(.4)
	await _mash(["back"], 20, "unwind")
	await _seconds(.4)
	await _mash(["back"], 6, "unwind")
	_check(title.visible and title.waiting and not paused, "no softlock after mashing")

	_tap("start")
	for line in [Item.CHALLENGES, Item.TUTORIAL, Item.EDITOR, Item.OPTIONS]:
		while title.cursor != line:
			_tap("down")
		await _mash(["ok", "back"], 12, "line %d" % line)
		await _mash(["back"], 3, "line %d out" % line)
		if title.waiting:
			_tap("start")
		_check(title.visible and _solo() == null, "line %d unwinds" % line)

	var solo := await _open_challenges()
	if solo:
		_unlock_all(solo)
		_tap("down")
		await _mash(["ok", "ok", "back"], 24, "run")
		if not solo.menu.visible:
			_quit_run(1)
			await _frames()
		if device != KB:
			await _start_row(solo, 1)
			await _mash(["start", "ok"], 24, "pause")
			_check(not paused, "pause mash ends unpaused")
			_quit_run(1)
			await _frames()
		_check(solo.menu.visible and solo.menu.selection == 1 and not paused, "row kept after mashing")
		_check(solo.get_children().filter(func(n): return n.scene_file_path.ends_with("solo_arena.tscn")).is_empty(),
				"no arena left behind")
		_check(pads.pad_count() == (0 if device == KB else 1), "device list intact")
	await _teardown()
