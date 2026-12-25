extends SceneTree
## The live Glade duel as played, 1280x720, at the frame of reference 5bf 362.5 s.
## ./play.sh --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 \
##   --script res://tools/render_glade_duel.gd -- <outdir>

const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	seed(42)
	var arena := MATCH.instantiate()
	root.add_child(arena)
	current_scene = arena
	for i in 15:
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("glade_live.png"))
	var rig: Node = arena.fighters[1].get_node_or_null("FighterP2")
	print("[DUEL] P2 rig ", rig.scene_file_path if rig else "missing")
	var head := arena.camera.unproject_position(arena.fighters[1].bodies.Head.global_position) as Vector2
	print("[DUEL] P2 head at ", head)
	var hat := rig.find_child("ConicalHat", true, false) as MeshInstance3D
	print("[DUEL] hat ", hat.mesh.surface_get_material(0).resource_name, " tone ",
			hat.material_override.get_shader_parameter("tone"))
	quit()
