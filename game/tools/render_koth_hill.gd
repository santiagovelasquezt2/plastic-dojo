extends SceneTree
## King of the Hill floor strip and fist at 1920x1080: --out path [--stage name] [--holder N] [--frames N]
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var opt := {"--out": "/tmp/koth.png", "--stage": "village", "--holder": "-1", "--frames": "60"}
	for i in range(0, args.size() - 1, 2):
		opt[args[i]] = args[i + 1]
	root.get_node("/root/Pads").overscan = 0
	root.size = Vector2i(1920, 1080)
	var arena := MATCH.instantiate()
	arena.player_count = 2
	arena.mode_name = "King of the Hill"
	arena.select_stage(load("res://scenes/stages/%s.tscn" % opt["--stage"]))
	root.add_child(arena)
	for draw in int(opt["--frames"]):
		await RenderingServer.frame_post_draw
	if int(opt["--holder"]) >= 0:
		arena.mode.set_process(false)
		arena.mode.zone.set_holder(int(opt["--holder"]))
		await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(opt["--out"]) != OK:
		quit(1)
		return
	print("[KOTH] ", opt["--out"], " width ", arena.mode.zone.width)
	quit()
