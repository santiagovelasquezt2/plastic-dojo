extends SceneTree
## Capture the Multiplayer card (Level / Game Mode / Settings) at every cursor
## position with --fixed-fps 60 --resolution 1280x720 -- <output directory>.
## Drives the couch front end (title -> MULTIPLAYER), so the footer is the one players see.
## Writes level_<0-7>.png, mode_<stage>_<0-3>.png, settings_<0-3>.png and back_to_level.png.

const MAIN := preload("res://scenes/main.tscn")
var pads: Node
var menu: Control
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _tap(button: JoyButton) -> void:
	pads.simulate_button(0, button, true)
	pads.simulate_button(0, button, false)


func _wait(frames: int) -> void:
	for f in frames:
		await RenderingServer.frame_post_draw


func _capture(label: String) -> void:
	await _wait(40)
	var shot := root.get_texture().get_image()
	if shot.get_size() != Vector2i(1280, 720) or shot.save_png(output.path_join(label + ".png")) != OK:
		push_error("Capture failed for " + label)
		quit(1)
	print("[LEVEL] ", label, " page=", menu.page, " stage=", menu.stage_index,
			" mode=", menu.mode_index, " setting=", menu.setting)


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	pads = root.get_node("Pads")
	pads.overscan = 0
	pads.swap_confirm_back = true # Reference 03/04: Circle Select, Cross Back.
	pads.simulate_connect(0, "DualSense Wireless Controller", "level-render")
	var host := MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	await _wait(10)
	_tap(JOY_BUTTON_START)
	await _wait(10)
	_tap(JOY_BUTTON_B)
	await _wait(10)
	menu = host.menu
	if not menu.visible:
		push_error("Multiplayer card did not open")
		quit(1)
		return
	while menu.stage_index != 0:
		_tap(JOY_BUTTON_DPAD_UP)
	for i in menu.STAGES.size():
		await _capture("level_%d" % i)
		_tap(JOY_BUTTON_DPAD_DOWN)
	# Windmill offers all four modes (reference 04), City Park only two.
	for stage in [6, 5]:
		while menu.stage_index != stage:
			_tap(JOY_BUTTON_DPAD_DOWN)
		_tap(JOY_BUTTON_B)
		for i in menu.MODES.size():
			if menu.is_mode_available(stage, menu.mode_index):
				await _capture("mode_%d_%d" % [stage, menu.mode_index])
			_tap(JOY_BUTTON_DPAD_DOWN)
		_tap(JOY_BUTTON_A)
	while menu.stage_index != 6:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_B)
	while menu.mode_index != 0:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_B)
	for i in 4:
		await _capture("settings_%d" % i)
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	await _capture("back_to_level")
	host.free()
	quit()
