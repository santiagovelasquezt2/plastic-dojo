extends SceneTree
## Glade 2-player match opening at a chosen size: --out path [--frames N]
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/glade_match.png"
	var frames := 40
	var i := 0
	while i < args.size():
		if args[i] == "--out":
			out = args[i + 1]
		elif args[i] == "--frames":
			frames = int(args[i + 1])
		i += 1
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
