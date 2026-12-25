extends SceneTree
## The shipping scene enforces the reference stage x mode matrix (GAP-275).
## Boots res://scenes/main.tscn and drives Level Select and Mode Select with
## pad events.
const MAIN := preload("res://scenes/main.tscn")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Router := preload("res://scripts/input/pad_router.gd")

const DOWN := JOY_BUTTON_DPAD_DOWN
const UP := JOY_BUTTON_DPAD_UP
const ACCEPT := JOY_BUTTON_A
const CANCEL := JOY_BUTTON_B
const PAD := 0
# Menu mode indices per menu stage, written out from the reference Level screen.
const ALLOWED := [[0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 3], [0, 1, 2, 3],
		[0, 2, 3], [0, 1], [0, 1, 2, 3], [0, 1, 2]]

var hz := 60
var checks := 0
var failures := 0
var pads: Router


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[STAGE_MODE_UI] FAIL %d Hz %s" % [hz, what])


func _tap(button: JoyButton) -> void:
	pads.simulate_button(PAD, button, true)
	pads.simulate_button(PAD, button, false)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	pads.simulate_connect(PAD, "Xbox Controller")
	await _level_and_mode_select()
	pads.leave(0)
	pads.simulate_disconnect(PAD)
	await process_frame
	print("[STAGE_MODE_UI] %s %d Hz checks=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(1 if failures else 0)


func _to_stage(menu: Menu, stage: int) -> void:
	for _i in posmod(stage - menu.stage_index, Menu.STAGES.size()):
		_tap(DOWN)


func _level_and_mode_select() -> void:
	var main := MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var menu: Menu = main.menu
	_check(menu.visible and menu.page == Menu.Page.LEVEL, "boots on Level Select")
	var launches := 0
	for stage in Menu.STAGES.size():
		var label: String = Menu.STAGES[stage]
		_to_stage(menu, stage)
		_check(menu.stage_index == stage, "carousel reaches " + label)
		var faded: Array = range(4).filter(func(m: int) -> bool:
			return not menu.is_mode_available(stage, m))
		_check(faded == range(4).filter(func(m: int) -> bool: return m not in ALLOWED[stage]),
				"%s fades %s" % [label, faded])
		_tap(ACCEPT)
		_check(menu.page == Menu.Page.MODE, "mode page")
		# A full turn in each direction visits the playable modes only.
		for direction in [DOWN, UP]:
			var seen := {}
			for _i in Menu.MODES.size() * 2:
				_tap(direction)
				seen[menu.mode_index] = true
			var got := seen.keys()
			got.sort()
			_check(got == ALLOWED[stage], "%s offers %s" % [label, got])
		_tap(CANCEL)
		# Each playable pair starts a real match.
		for mode: int in ALLOWED[stage]:
			_tap(ACCEPT)
			for _i in Menu.MODES.size():
				if menu.mode_index == mode:
					break
				_tap(DOWN)
			_tap(ACCEPT)
			_tap(ACCEPT)
			await physics_frame
			await physics_frame
			var arena := main.get_node_or_null("GladeMatch")
			var pair := "%s / %s" % [label, Menu.MODES[mode]]
			_check(arena != null and arena.mode_name == Menu.MODES[mode]
					and arena.stage.scene_file_path == Menu.stage_path(label), pair + " launches")
			if arena:
				launches += 1
				var escape := InputEventKey.new()
				escape.keycode = KEY_ESCAPE
				escape.physical_keycode = KEY_ESCAPE
				escape.pressed = true
				root.push_input(escape)
				escape.pressed = false
				root.push_input(escape)
			await process_frame
			await process_frame
			_check(menu.visible and not main.has_node("GladeMatch"), pair + " returns")
			# Back from Mode to Level.
			if menu.page == Menu.Page.MODE:
				_tap(CANCEL)
	_check(launches == 27, "playable pairs launched: %d" % launches)
	# A mode picked on one stage cannot follow to a stage that fades it.
	for stage in Menu.STAGES.size():
		for mode in Menu.MODES.size():
			if mode in ALLOWED[stage]:
				continue
			_to_stage(menu, 0)
			_tap(ACCEPT)
			for _i in posmod(mode - menu.mode_index, Menu.MODES.size()):
				_tap(DOWN)
			_tap(CANCEL)
			_to_stage(menu, stage)
			_tap(ACCEPT)
			_check(menu.mode_index in ALLOWED[stage], "%s rejects %s" % [Menu.STAGES[stage], Menu.MODES[mode]])
			_tap(CANCEL)
	main.free()
	await process_frame
