extends SceneTree
## Staff on the right stick, driven by a simulated DualSense along a measured
## bearing track: --track track.json --out dir [--frames 12,24,...]
## The track is one bearing in radians per 60 Hz tick. Prints ours per tick.
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _option(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


func _run() -> void:
	var track: Array = JSON.parse_string(FileAccess.get_file_as_string(_option("--track", "")))
	var out := _option("--out", "/tmp")
	var shots := _option("--frames", "").split(",", false)
	var pads := root.get_node("/root/Pads")
	# The project runs 120 Hz physics. Scripts and tracks are 60 Hz.
	Engine.physics_ticks_per_second = 60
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
	for tick in 40 + track.size():
		var aim := Vector2.from_angle(track[maxi(0, tick - 40)])
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, aim.x)
		pads.simulate_motion(4, JOY_AXIS_RIGHT_Y, -aim.y)
		await physics_frame
		var i := tick - 40
		if i < 0:
			continue
		var centre: Vector3 = staff.get_node("Collision").global_position - fighter.pelvis.global_position
		var hip: Vector2 = arena.camera.unproject_position(fighter.pelvis.global_position)
		var px: float = arena.camera.unproject_position(fighter.pelvis.global_position + Vector3.UP).distance_to(hip)
		print("[TRACK] %d %.4f %.4f %.3f %.3f %.1f %.1f %.1f" % [i, track[i], staff.rotation.z, centre.x, centre.y, hip.x, hip.y, px])
		if str(i) in shots:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/ours_%03d.jpg" % [out, i], .95)
	quit()
