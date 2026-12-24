extends SceneTree
## Staff on the right stick in the Glade, driven by a simulated DualSense.
## One tile per stick bearing: --out path.jpg
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const BEARINGS := [0, 45, 90, 135, 180, 225]
const TILE := Vector2i(640, 360)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	var out: String = args[at + 1] if at >= 0 else "/tmp/stick_staff.jpg"
	var pads := root.get_node("/root/Pads")
	pads.overscan = 0
	root.size = Vector2i(1280, 720)
	pads.simulate_connect(4, "DualSense Wireless Controller", "guid4")
	pads.join(4, 0)
	var arena := MATCH.instantiate()
	arena.player_count = 2
	root.add_child(arena)
	for tick in 40:
		await physics_frame
	var fighter: ActiveRagdollFighter = arena.fighters[0]
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	arena.add_child(staff)
	if not staff.pickup(fighter):
		printerr("[STAFF] FAIL no grip")
		quit(1)
		return
	var sheet := Image.create_empty(TILE.x * 3, TILE.y * 2, false, Image.FORMAT_RGB8)
	for i in BEARINGS.size():
		var aim := Vector2.from_angle(deg_to_rad(BEARINGS[i]))
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, aim.x)
		pads.simulate_motion(4, JOY_AXIS_RIGHT_Y, -aim.y)
		for tick in 24:
			await physics_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, TILE), Vector2i(i % 3, i / 3) * TILE)
		print("[STAFF] stick %d shaft %.1f" % [BEARINGS[i], rad_to_deg(staff.rotation.z)])
	quit(int(sheet.save_jpg(out, .92) != OK))
