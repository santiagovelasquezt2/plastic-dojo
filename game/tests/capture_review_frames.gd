extends SceneTree

var output_dir := OS.get_environment("DOJO_FRAME_DIR")
var _save_failed := false
var _last_image: Image


func _initialize() -> void:
	if output_dir.is_empty():
		output_dir = "res://tools/review_frames"
	# Let physics and UI advance normally between samples without rasterizing
	# every intervening frame on software renderers.
	RenderingServer.render_loop_enabled = false
	_capture.call_deferred()


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	var main := preload("res://scenes/main.tscn").instantiate() as PlasticDojoMain
	root.add_child(main)
	for i in 8:
		await process_frame
	await _render_sample()
	_save_frame("01_title.png")

	await process_frame
	main.start_game_mode("sandbox", 2)
	var staff := main.match_manager.spawn_prop("staff", Vector3(0, 3, 0)) as RigidBody3D
	var p1 := main.match_manager.fighters[0] as RagdollFighter
	# Check the opening protection before its timer expires.
	await create_timer(0.25).timeout
	for fighter in main.match_manager.fighters:
		for name in ["RespawnAuraVFX", "KnockdownSphereVFX"]:
			var bubble := fighter.get_node_or_null(name) as MeshInstance3D
			if bubble != null and bubble.is_visible_in_tree():
				printerr("[CAPTURE] Unexpected sphere on a standing fighter: ", name)
				quit(1)
				return

	# Allow the actual physics drop to settle before staging the Firefly attack.
	await create_timer(1.2).timeout
	if not is_instance_valid(staff) or absf(staff.global_basis.y.y) > 0.1:
		printerr("[CAPTURE] Staff did not settle horizontally.")
		quit(1)
		return
	await _render_sample()
	_save_frame("02_combat_hud.png")

	await process_frame
	p1.set_chi(4.0)
	var intent := InputIntent.new()
	intent.move = Vector2(1.0, 0.21).normalized()
	intent.punch_held = true
	intent.chi_mod_pressed = true
	intent.chi_mod_held = true
	p1.apply_intent(intent, 1.0 / Engine.physics_ticks_per_second)
	# Use the move's simulation clock so display refresh rate does not pick the pose.
	while p1.chi_system.is_in_firefly() and p1.chi_system.firefly_timer > 0.33:
		await physics_frame
	await _render_sample()
	if not p1.chi_system.is_in_firefly():
		printerr("[CAPTURE] Firefly was not active for the action shot.")
		quit(1)
		return
	print("[CAPTURE] Active Firefly at ", p1.get_focus_position())
	_save_frame("03_chi_action.png")

	await process_frame
	main.open_pause_controls_for_review()
	await process_frame
	await _render_sample()
	_save_frame("04_pause_controls.png")
	await process_frame
	paused = false
	main.pause_overlay.close_overlay()
	main.start_game_mode("four_way", 4)
	if main.match_manager.fighters.size() != 4:
		printerr("[CAPTURE] Expected four fighters")
		quit(1)
		return
	await create_timer(1.0).timeout
	await _render_sample()
	_save_frame("05_four_players.png")
	# Exercise score and ownership layout with crowded markers at one point.
	var panels: Array = main.game_hud._snapshot.panels.duplicate(true)
	for panel in panels:
		panel.fighter = null
		panel.head_pos = Vector3(0, 2, 0)
		panel.is_alive = true
		panel.is_leader = panel.player_id == 0
		panel.score = 999 if panel.is_leader else 100
	main.match_manager.set_physics_process(false)
	main.game_hud.apply_snapshot({"active": true, "panels": panels, "time_remaining": 9})
	main.game_hud.show_status("P4 disconnected. CPU playing until reconnect.")
	await _render_sample()
	_save_frame("06_pileup_layout.png")
	main.queue_free()
	await process_frame
	quit(1 if _save_failed else 0)


func _save_frame(filename: String) -> void:
	var img := _last_image
	var out_path := ProjectSettings.globalize_path(output_dir + "/" + filename)
	if img == null or img.save_png(out_path) != OK:
		printerr("[CAPTURE] Error saving ", out_path)
		_save_failed = true
	else:
		print("[CAPTURE] Saved %s (%dx%d)" % [out_path, img.get_width(), img.get_height()])

func _render_sample() -> void:
	await process_frame
	var started := Time.get_ticks_msec()
	RenderingServer.force_draw()
	_last_image = root.get_texture().get_image()
	print("[CAPTURE] draw + readback ms=", Time.get_ticks_msec() - started)
