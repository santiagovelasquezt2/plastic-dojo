extends SceneTree
## Match openings at fixed 60 fps. Render the same 12th draw for comparisons.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const OUT := "res://../compare/matches_4p/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for shot in ["glade_2p", "glade_4p", "village_3p", "hud_4p"]:
		var arena := MATCH.instantiate()
		arena.player_count = 2 if shot == "glade_2p" else (3 if shot == "village_3p" else 4)
		if shot == "village_3p":
			arena.select_stage(load("res://scenes/stages/village.tscn"))
		elif shot == "hud_4p":
			arena.select_stage(load("res://scenes/stages/windmill.tscn"))
			arena.seconds = 104
		root.add_child(arena)
		if shot == "hud_4p":
			# Score and Chi stress frame with the layout from ui_hud [18].
			for i in 4:
				arena.fighters[i].health = [51, 100, 72, 85][i]
				arena.fighters[i].chi = [1, 2, 3, 5][i]
				arena.mode.scores[i] = [3, 1, 0, 2][i]
		for draw in 12:
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame.save_png(OUT + shot + ".png") != OK:
			quit(1)
			return
		print("[4P] ", shot, " ", arena.camera.global_position)
		arena.free()
	quit()
