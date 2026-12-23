extends SceneTree
## Couch QA capture of the real main.tscn Multiplayer flow into Select Character.
## Players lobby (PS5 host, Xbox P2, P3 Expert, P4 Master Bao) -> Done -> stage,
## mode, rules -> the 4-well card must keep both CPUs, hide PRESS START while P2
## browses, then show it once both humans are ready.
## xvfb-run -a ./play.sh --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720
##     --script res://tools/render_couch_select_carry.gd -- <output directory>
const MAIN := preload("res://scenes/main.tscn")
const PS5 := ["PS5 Controller", "050000004c050000e60c000000010000"]
const XBOX := ["Xbox Series X Controller", "030000005e040000130b000000010000"]
var pads: Node
var output: String
var scratch := DirAccess.create_temp("dojo-couch-select-")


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
	print("[COUCH] Captured ", label)


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	pads = root.get_node("Pads")
	pads.overscan = 0
	var host := MAIN.instantiate()
	# Never read or write the local user's wardrobe or settings.
	host.editor_save_path = scratch.get_current_dir().path_join("editor.cfg")
	root.add_child(host)
	host.begin_title()
	var cfg := scratch.get_current_dir().path_join("input.cfg")
	host.front.title.settings.settings_path = cfg
	host.front.title.quick.settings_path = cfg
	host.menu.controllers.settings.settings_path = cfg
	await process_frame
	pads.simulate_connect(0, PS5[0], PS5[1], 0, 0, "carry_ps5")
	pads.simulate_connect(1, XBOX[0], XBOX[1], 0, 0, "carry_xbox")
	_tap(0, JOY_BUTTON_START)
	for _i in 2:
		_tap(0, JOY_BUTTON_DPAD_DOWN) # Main menu -> Multiplayer
	_tap(0, JOY_BUTTON_A)
	_tap(0, JOY_BUTTON_Y) # Players
	_tap(1, JOY_BUTTON_A) # Xbox joins P2
	for _i in 2:
		_tap(0, JOY_BUTTON_DPAD_RIGHT) # P3 Expert
	_tap(0, JOY_BUTTON_DPAD_DOWN)
	for _i in 3:
		_tap(0, JOY_BUTTON_DPAD_RIGHT) # P4 Master Bao
	_tap(0, JOY_BUTTON_Y) # Done
	for _i in 3:
		_tap(0, JOY_BUTTON_A) # Glade -> Deathmatch -> Rules -> Select Character
	if host.selector == null:
		push_error("Select Character did not open")
		host.free()
		quit(1)
		return
	_tap(0, JOY_BUTTON_A) # P1 ready, P2 still browsing
	await _capture("01-carried_cpus_p2_browsing")
	_tap(1, JOY_BUTTON_DPAD_RIGHT)
	_tap(1, JOY_BUTTON_A) # P2 ready
	await _capture("02-all_ready_press_start")
	print("[COUCH] ai=", host.selector.ai, " can_start=", host.selector.can_start())
	host.free()
	quit()
