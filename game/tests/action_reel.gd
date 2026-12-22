extends SceneTree
## Feed two fighters at 120 Hz. Set DOJO_FRAME_DIR and --fixed-fps 60 for a muted reel.
## Use -- --sample to draw every sixth video frame. Playback at 10 fps retains duration.
var left := RagdollFighter.new()
var right := RagdollFighter.new()
var camera := EntityFrameCamera.new()
var output := OS.get_environment("DOJO_FRAME_DIR")
var tick := 0
var frame := 0
var started := 0
var sampled := false
var saw_grip := false
var saw_dash := false
var saw_hit := false
var saw_block := false


func _initialize() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Use a display and set DOJO_FRAME_DIR")
		quit(1)
		return
	sampled = "--sample" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(output)
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	root.add_child(world)
	var arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	root.add_child(arena)
	if "--studio" in OS.get_cmdline_user_args():
		# Keep lighting and collisions, isolate silhouettes against the plain deck.
		arena.get_node("ArenaModel").hide()
		arena.get_node("FallbackVisuals").show()
		arena.get_node("Lighting/SunLight").shadow_enabled = false
		root.msaa_3d = Viewport.MSAA_DISABLED
	left.setup(0, MatchManager.PLAYER_COLORS[0], Vector3(-0.875, 1.3, 0))
	right.setup(1, MatchManager.PLAYER_COLORS[1], Vector3(0.875, 1.3, 0))
	root.add_child(left)
	root.add_child(right)
	right.sfx_event.connect(func(event, _pos):
		if event == "block":
			saw_block = true
	)
	root.add_child(camera)
	camera.set_targets([left, right])
	while tick < 1200:
		await physics_frame
		tick += 1
		var a := InputIntent.new()
		var b := InputIntent.new()
		b.block_held = tick >= 430 and tick < 510
		match tick:
			240, 455, 540:
				a.punch_pressed = true
			300:
				left.respawn_at(Vector3(-0.42, 1.3, 0))
				right.respawn_at(Vector3(0.42, 1.3, 0))
			615:
				right.receive_hit(12, Vector3(4, 7, 0), left, true)
				a.jump_pressed = true
			785:
				left.respawn_at(Vector3(-5.8, 1.3, 0))
			900:
				a.jump_pressed = true
			1060:
				left.respawn_at(Vector3(-4, 1.3, 0))
				right.respawn_at(Vector3(5, 1.3, 0))
			1090:
				a.move = Vector2.RIGHT
				a.punch_held = true
				a.chi_mod_pressed = true
				a.chi_mod_held = true
		if tick >= 915 and tick < 1050:
			a.grab_held = true
			a.grab_pressed = tick == 915
			a.move = Vector2(0, 1) if tick < 962 else Vector2.RIGHT
		left.apply_intent(a, 1.0 / 120)
		right.apply_intent(b, 1.0 / 120)
		saw_grip = saw_grip or left.state == RagdollFighter.FighterState.SWINGING
		saw_dash = saw_dash or left.chi_system.is_in_firefly()
		saw_hit = saw_hit or (tick < 615 and right.health < 100)
		if tick >= 216 and tick % (12 if sampled else 2) == 0:
			_capture.call_deferred()
	await process_frame
	await process_frame
	left.queue_free()
	right.queue_free()
	camera.queue_free()
	arena.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	print("[REEL] saved=", frame, " duration_ms=", Time.get_ticks_msec() - started)
	quit(int(not (saw_grip and saw_dash and saw_hit and saw_block)))


func _capture() -> void:
	if not started:
		started = Time.get_ticks_msec()
	RenderingServer.force_draw()
	var img := root.get_texture().get_image()
	if img == null or img.save_png(output.path_join("%04d.png" % frame)) != OK:
		quit(1)
		return
	print("[REEL] frame=", frame, " tick=", tick, " state=", left.state, " opponent=", right.state, " HP=", right.health, " dash=", left.chi_system.is_in_firefly())
	frame += 1
