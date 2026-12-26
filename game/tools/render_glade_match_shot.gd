extends SceneTree
## Glade 2-player match opening at a chosen size: --out path [--frames N] [--overscan N]
## Reference capture frames are raw, so compare renders default to overscan step 0 (the couch
## safe-area default of 2 insets the HUD by 5%, a console feature rather than a HUD error).
## Keep frames under ~140 at 60 fps: the bot pickup spawner makes its first drop at 2.4 s.
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := OS.get_temp_dir().path_join("glade_match.png")
	var frames := 40
	var overscan := 0
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out = args[i + 1]
			i += 2
		elif args[i] == "--frames" and i + 1 < args.size():
			frames = int(args[i + 1])
			i += 2
		elif args[i] == "--overscan" and i + 1 < args.size():
			overscan = int(args[i + 1])
			i += 2
		else:
			i += 1
	root.get_node("/root/Pads").overscan = overscan
	root.size = Vector2i(1280, 720)
	var arena := MATCH.instantiate()
	arena.player_count = 2
	root.add_child(arena)
	for draw in frames:
		await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(out) != OK:
		quit(1)
		return
	print("[GLADE] ", out)
	quit()
