extends SceneTree
## Match openings through the production ArenaCamera, for the reference-vs-ours
## framing sheets in compare/fp1224/camera. Fighters stand still (no input).
## Usage: play.sh --fixed-fps 60 --script res://tools/render_camera_openings.gd -- OUT_DIR stage:players ...

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const TICKS := [1, 150]


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for k in range(1, args.size()):
		var row := args[k].split(":")
		var arena = MATCH.instantiate()
		arena.player_count = int(row[1])
		arena.mode_name = "Deathmatch"
		if row[0] != "glade":
			arena.select_stage(load("res://scenes/stages/%s.tscn" % row[0]))
		root.add_child(arena)
		while arena.sim_tick < TICKS[-1]:
			await RenderingServer.frame_post_draw
			for at: int in TICKS:
				if arena.sim_tick >= at and not arena.has_meta("s%d" % at):
					arena.set_meta("s%d" % at, true)
					var lens: Camera3D = arena.camera
					var size := lens.get_viewport().get_visible_rect().size
					var spots := []
					for f in arena.fighters:
						spots.append((lens.unproject_position(f.pelvis.global_position) / size).snappedf(0.001))
					print("[OPEN] %s %sP tick %d cam=%s H_frac=%.3f belts=%s" % [row[0], row[1], arena.sim_tick,
							lens.global_position, 1.70 / (lens.global_position.z * 0.6306), spots])
					root.get_texture().get_image().save_jpg("%s/ours_%s_%sp_t%d.jpg" % [args[0], row[0], row[1], at], 0.88)
		arena.free()
	quit()
