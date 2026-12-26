extends SceneTree
## King of the Hill floor strip and fist at 1920x1080: --out path [--stage name] [--holder N] [--frames N] [--turn prefix]
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var opt := {"--out": OS.get_temp_dir().path_join("koth.png"), "--stage": "village", "--holder": "-1", "--frames": "60"}
	for i in range(0, args.size() - 1, 2):
		opt[args[i]] = args[i + 1]
	var stage_name: String = opt["--stage"]
	if stage_name.contains("/") or stage_name.contains("\\") or stage_name.contains(".."):
		printerr("[KOTH] Invalid stage name: ", stage_name)
		quit(1)
		return
	var stage_path := "res://scenes/stages/%s.tscn" % stage_name
	if not ResourceLoader.exists(stage_path):
		printerr("[KOTH] Unknown stage: ", stage_name)
		quit(1)
		return
	root.get_node("/root/Pads").overscan = 0
	root.size = Vector2i(1920, 1080)
	var arena := MATCH.instantiate()
	arena.player_count = 2
	arena.mode_name = "King of the Hill"
	arena.select_stage(load(stage_path))
	root.add_child(arena)
	for draw in int(opt["--frames"]):
		await RenderingServer.frame_post_draw
	if int(opt["--holder"]) >= 0:
		arena.mode.set_process(false)
		arena.mode.zone.set_holder(int(opt["--holder"]))
		await RenderingServer.frame_post_draw
	var zone: Node3D = arena.mode.zone
	zone.set_physics_process(false)
	# White phase by default: 30 of the 52 frames.
	var phases := [30] if not opt.has("--turn") else [0, 9, 18, 30, 40, 48]
	for phase: int in phases:
		zone._clock = phase / 60.0
		zone._tint()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if opt.has("--turn"):
			root.get_texture().get_image().save_png("%s_%02d.png" % [opt["--turn"], phase])
	if root.get_texture().get_image().save_png(opt["--out"]) != OK:
		quit(1)
		return
	print("[KOTH] ", opt["--out"], " width ", arena.mode.zone.width)
	quit()
