extends SceneTree
## Capture with --fixed-fps 60 --resolution 1280x720 -- <output directory>.
## Drive the same router, outfit loader and cameras as the playable card.
const SELECT := preload("res://scenes/ui/select_character.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
var pads: Router
var output: String
var scratch := DirAccess.create_temp("dojo-selection-")


func _initialize() -> void:
	_run.call_deferred()


func _tap(device: int, button: JoyButton) -> void:
	pads.simulate_button(device, button, true)
	pads.simulate_button(device, button, false)


func _capture(label: String) -> void:
	for frame in 28:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if shot.get_size() != Vector2i(1280, 720) or shot.save_png(output.path_join(label + ".png")) != OK:
		push_error("Capture failed for " + label)
		quit(1)
	print("[SELECT] Captured ", label, " ", shot.get_size())


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	var screen := SELECT.instantiate()
	screen.stage_index = 6
	# Assemble the third fighter's afro, bare chest and flares in a scratch
	# editor slot. No reads from or writes to the user's character library.
	screen.save_path = scratch.get_current_dir().path_join("editor.cfg")
	var file := ConfigFile.new()
	file.set_value("custom", "2", [2, 3, 2, 3, 4, 0, 3])
	file.save(screen.save_path)
	pads = root.get_node("Pads")
	pads.overscan = 0
	pads.swap_confirm_back = true
	for i in 4:
		pads.simulate_connect(i, "DualSense Wireless Controller", "review%d" % i)
	root.add_child(screen)
	await process_frame
	_tap(0, JOY_BUTTON_B)
	for i in 2:
		_tap(0, JOY_BUTTON_DPAD_RIGHT)
	await _capture("06-join")
	_tap(0, JOY_BUTTON_DPAD_RIGHT)
	_tap(0, JOY_BUTTON_B)
	_tap(0, JOY_BUTTON_Y)
	await _capture("07-ai")
	_tap(0, JOY_BUTTON_A)
	for i in range(1, 4):
		_tap(i, JOY_BUTTON_B)
	_tap(1, JOY_BUTTON_DPAD_LEFT)
	for i in 5:
		_tap(2, JOY_BUTTON_DPAD_RIGHT)
	_tap(3, JOY_BUTTON_DPAD_RIGHT)
	for i in range(1, 4):
		_tap(i, JOY_BUTTON_B)
	await _capture("08-ready")
	screen.free()
	quit()
