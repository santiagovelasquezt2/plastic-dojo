extends SceneTree
## The hovering meditation from the match, front view, one image per fighter.
## ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##   --script res://tools/render_fighter_lotus.gd -- <outdir> [who,who]
## Pair with reference clip rACw 138.60, where both palms are up and the body is clear.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const TICKS := 78


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	for id: String in args[1].split(",") if args.size() > 1 else PackedStringArray(["p1", "p3", "p4"]):
		seed(42)
		var arena := MATCH.instantiate()
		arena.outfits = arena.outfits.duplicate()
		arena.outfits[0] = load("res://scenes/characters/%s.tscn" % ("master_bao" if id == "bao" else "fighter_" + id))
		root.add_child(arena)
		current_scene = arena
		var fighter: ActiveRagdollFighter = arena.fighters[0]
		for i in 40:
			await physics_frame
		fighter.health = 48
		fighter.chi = 5
		fighter.press(&"meditate", Vector2.ZERO, true)
		for i in TICKS:
			await physics_frame
		var cam := Camera3D.new()
		cam.fov = 24
		arena.add_child(cam)
		cam.make_current()
		arena.process_mode = Node.PROCESS_MODE_DISABLED
		cam.global_position = fighter.pelvis.global_position + Vector3(0, .1, 4.4)
		for i in 4:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("lotus_%s.png" % id))
		arena.free()
	quit()
