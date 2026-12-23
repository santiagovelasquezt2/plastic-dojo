extends SceneTree
## Capture the live replay for comparison. Use 15 fixed draws/sec for eight
## 120 Hz physics steps per draw. Save every fifth draw, without HUD edits.
const MAIN := preload("res://scenes/main.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := OS.get_cmdline_user_args()[-1]
	if not DirAccess.dir_exists_absolute(output):
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=4", "--bots=0,1,2,3",
		"--stage=Windmill", "--difficulty=1,0,1,2", "--seed=29"]))
	var arena := host.get_node("GladeMatch")
	for draw in 121:
		await RenderingServer.frame_post_draw
		if draw % 5:
			continue
		var tick := roundi((arena.seconds - arena.mode.remaining) * Engine.physics_ticks_per_second)
		var states := []
		for f in arena.fighters:
			states.append([f.action, f.health])
		print("[BOT] tick ", tick, " ", states)
		if root.get_texture().get_image().save_png(output.path_join("windmill_%04d.png" % tick)) != OK:
			quit(1)
			return
	quit()
