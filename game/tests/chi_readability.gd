extends SceneTree
## Staged visual occlusion fixture only. No input, damage or latency claims.
var failed := false
var clear_pose: Image
var output := OS.get_environment("DOJO_FRAME_DIR")


func _initialize() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	root.add_child(world)
	var arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	root.add_child(arena)
	arena.get_node("ArenaModel").hide()
	arena.get_node("FallbackVisuals").show()
	arena.get_node("Lighting/SunLight").shadow_enabled = false
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.45, 7.2)
	camera.fov = 36
	root.add_child(camera)
	var actors: Array[RagdollFighter] = []
	for i in 3:
		var actor := RagdollFighter.new()
		actor.setup(i, MatchManager.PLAYER_COLORS[i], Vector3(2.55 * (i - 1), 1.3, 0))
		root.add_child(actor)
		actors.append(actor)
	await create_timer(1.2).timeout
	for f in actors:
		f.process_mode = Node.PROCESS_MODE_DISABLED
	await _capture("00_clear")
	var ball := ChiBall.new()
	root.add_child(ball)
	ball._spawn_explosion_vfx(actors[0].get_focus_position(), 1.25)
	ball.queue_free()
	var charge := actors[1].chi_system._slam_glow
	charge.global_position = actors[1].get_focus_position()
	charge.scale = Vector3.ONE * 1.6
	charge.show()
	charge.reset_physics_interpolation()
	actors[2].chi_system._spawn_slam_shockwave_vfx(actors[2].get_focus_position(), 2.0)
	await create_timer(0.08).timeout
	await _capture("01_impact")
	await create_timer(0.28).timeout
	charge.hide()
	await _capture("02_clear")
	quit(int(failed))


func _capture(label: String) -> void:
	await process_frame
	RenderingServer.force_draw()
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(output.path_join(label + ".png")) != OK:
		quit(1)
		return
	# A clear pose and a charged pose should both preserve the printed face.
	# At 960 x 540, sample 140 x 165 around each upper body.
	if label == "00_clear":
		clear_pose = frame
	var saturation := []
	var changes := []
	for center in [186, 480, 774]:
		var washed := 0
		var changed := 0
		var area := 0
		for y in range(roundi(frame.get_height() * 225.0 / 540), roundi(frame.get_height() * 390.0 / 540)):
			for x in range(roundi(frame.get_width() * (center - 70.0) / 960), roundi(frame.get_width() * (center + 70.0) / 960)):
				var pixel := frame.get_pixel(x, y)
				if minf(pixel.r, minf(pixel.g, pixel.b)) >= 225.0 / 255.0:
					washed += 1
				var delta := pixel - clear_pose.get_pixel(x, y)
				if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) >= 40.0 / 255.0:
					changed += 1
				area += 1
		saturation.append(washed)
		changes.append(changed)
		if (changed > area * 0.01) != (label == "01_impact"):
			printerr("[CHI] FAIL missing or lingering effect at ", center, " in ", label)
			failed = true
		if area == 0 or washed > area * 0.15:
			printerr("[CHI] FAIL flash obscures fighter ", center, " in ", label)
			failed = true
	print("[CHI] ", label, " ", frame.get_size(), " near_white=", saturation, " changed=", changes)
