extends SceneTree
## Set DOJO_FRAME_DIR to an absolute path outside the project.
var output := OS.get_environment("DOJO_FRAME_DIR")
var main: PlasticDojoMain


func _initialize() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _save(filename: String) -> void:
	await process_frame
	RenderingServer.force_draw()
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(output.path_join(filename + ".png")) != OK:
		quit(1)
		return
	print("[PARTY] ", filename, " ", frame.get_size())


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 6:
		await process_frame
	if not OS.get_cmdline_user_args().has("--locker"):
		await _save("01_title")
		main.title_overlay._open_party_menu()
		for i in 4:
			await process_frame
		await _save("07_party_rules")
		main.title_overlay._toggle_pairs()
		await _save("19_pairing")
		for mode in ["four_way", "beacon", "kiteball", "ricochet"]:
			seed(63)
			main.start_game_mode(mode, 4, mode in ["four_way", "kiteball"])
			await create_timer(0.56).timeout
			await _save("08_deathmatch" if mode == "four_way" else {"beacon":"09_king_of_the_hill", "kiteball":"10_capture_the_fish", "ricochet":"11_dodgeball"}[mode])
			main.show_title_screen()
			await process_frame
	main.title_overlay._open_club()
	main.profile.slots[0] = PackedInt32Array([5, 1, 1, 2, 3, 1, 3, 4, 2])
	for entry in [["locker", "15_locker"], ["drills", "16_drills"], ["stage", "17_stage"], ["home", "18_club"]]:
		main.title_overlay.club.open(entry[0])
		for i in 5:
			await process_frame
		if entry[0] == "locker":
			RenderingServer.force_draw()
			await create_timer(0.7).timeout
			RenderingServer.force_draw()
		await _save(entry[1])
	main.queue_free()
	for i in 4:
		await process_frame
		RenderingServer.force_draw()
	await process_frame
	await process_frame
	quit()
