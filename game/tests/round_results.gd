extends SceneTree
## Force score and clock only. Use the real result presentation and teardown.
var probes := 0
var failed := 0
var output := OS.get_environment("DOJO_FRAME_DIR")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" and not output.is_empty():
		RenderingServer.render_loop_enabled = false
		DirAccess.make_dir_recursive_absolute(output)
	else:
		output = ""
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	probes += 1
	if not ok:
		failed += 1
		printerr("[AWARD] FAIL ", message)


func _run() -> void:
	var main: PlasticDojoMain = preload("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var mgr := main.match_manager
	var overlay := main.winner_overlay
	for i in 8:
		mgr.pairing = i % 3
		var mode: String = ["four_way", "beacon", "kiteball", "ricochet"][i % 4]
		main.start_game_mode(mode, 4, i >= 4)
		await create_timer(0.22).timeout
		var draw := i % 4 == 0
		for f: RagdollFighter in mgr.fighters:
			var leading := f.team_id == 1 if mgr.pairs else f.player_id == 2
			f.score = 999 if draw or leading else 100
		mgr.time_remaining = 0.002
		await create_timer(0.18).timeout
		var banner := "Blue wins!" if mgr.pairs else "Player 3 wins!"
		_check(overlay._banner_label.text == ("Draw" if draw else banner), "result for " + mode)
		if mode == "kiteball":
			_check(overlay._proverb.text == "The fish basket would like a rematch.", "fish basket quip")
		_check(overlay._rematch_btn.has_focus(), "focus")
		var safe := Rect2(overlay.size * 0.05, overlay.size * 0.9)
		for item in overlay.find_children("*", "Control", true, false):
			if item is Label or item is Button:
				_check(item.is_visible_in_tree() and safe.encloses(item.get_global_rect()), item.text)
		if not output.is_empty() and i in [0, 6]:
			RenderingServer.force_draw()
			_check(root.get_texture().get_image().save_png(output.path_join("result%d.png" % i)) == OK, "save")
		main.show_title_screen()
		await process_frame
		_check(not main.sfx_manager._players.any(func(player): return player.playing), "round sounds stopped")
		_check(main.entities_root.get_child_count() == 0, "entities removed")
	# Accelerated fixed-fps runs can exit before the real-time mixer consumes
	# the final stop commands. Let several audio buffers pass before teardown.
	var until := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < until:
		await process_frame
	main.queue_free()
	await process_frame
	print("[AWARD] checks=", probes, " failures=", failed)
	quit(int(failed > 0))
