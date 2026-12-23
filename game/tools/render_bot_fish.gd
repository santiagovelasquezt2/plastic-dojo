extends SceneTree
## Three continuous CPU rounds. Run at 15 fps with 120 Hz physics.
## Keep the live camera, spawns, teams and mode feedback in every frame.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const STAGES := ["village", "windmill", "whale_restaurant"]
const TILE := Vector2i(960, 540)
const GAP := Vector2i(8, 8)
var sheet := Image.create_empty(TILE.x * 3 + GAP.x * 2, TILE.y * 3 + GAP.y * 2, false, Image.FORMAT_RGB8)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 120
	sheet.fill(Color("191919"))
	for row in STAGES.size():
		await physics_frame
		if not await _capture(row):
			printerr("[BOTFISH] FAIL incomplete round ", STAGES[row])
			quit(1)
			return
	var path := ProjectSettings.globalize_path("res://../compare/bot_ai/fish.jpg")
	var result := sheet.save_jpg(path, .96)
	print("[BOTFISH] ", path, " ", error_string(result))
	quit(int(result != OK))


func _capture(row: int) -> bool:
	var arena := MATCH.instantiate()
	arena.select_stage(load("res://scenes/stages/%s.tscn" % STAGES[row]))
	arena.player_count = 3 if row == 2 else 4
	arena.team = row != 2
	arena.mode_name = "Capture the Fish"
	arena.roster_locked = true
	arena.bot_seed = 991 if row == 2 else 29
	arena.bot_seats.assign(range(arena.player_count))
	arena.bot_difficulty.assign([4, 1, 2] if row == 2 else [1, 0, 1, 2])
	# Keep the old scenario alive while the renderer detaches its viewport.
	var _previous_world := root.world_3d
	root.world_3d = World3D.new()
	root.add_child(arena)
	var column := 0
	var mode = arena.mode
	for draw in 120:
		await RenderingServer.frame_post_draw
		if column == 0 and draw < [9, 16, 14][row]:
			continue
		if column == 1:
			if mode.carrier < 0:
				continue
			# At Windmill the pickup tick can still show the loose fish at
			# the carrier's feet. Wait for the hand to lift above the belt.
			if row == 1 and mode.prop.global_position.y < 1.35:
				continue
			if row == 0 and mode.prop.global_position.distance_to(mode.origin) < 1.6:
				continue
			if row == 2 and mode.prop.global_position.x > -.5:
				continue
		if column == 2 and mode.scores.count(0) == arena.player_count:
			continue
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, TILE), Vector2i(column, row) * (TILE + GAP))
		print("[BOTFISH] ", STAGES[row], " draw=", draw, " carrier=", mode.carrier, " ", mode.scores)
		column += 1
		if column == 3:
			break
	arena.free()
	return column == 3
