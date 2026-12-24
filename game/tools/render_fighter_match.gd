extends SceneTree
## Real match bodies, standing guard, five views per fighter in one process.
## ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##   --script res://tools/render_fighter_match.gd -- <outdir> [who,who]
## Row 1: as played. Row 2: hands hidden, to tell a torn garment from a fist inside it.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const CHARS := {
	"p1": "res://scenes/characters/fighter_p1.tscn", "p2": "res://scenes/characters/fighter_p2.tscn",
	"p3": "res://scenes/characters/fighter_p3.tscn", "p4": "res://scenes/characters/fighter_p4.tscn",
	"bao": "res://scenes/characters/master_bao.tscn",
}
const YAWS := [0, 45, 90, 180, -45]
const CELL := Vector2i(640, 900)

var studio: SubViewport
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("usage (with a renderer): -- <outdir> [who,..]")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	# Only the studio is captured. Skip the full stage in the window.
	root.disable_3d = true
	studio = SubViewport.new()
	studio.size = CELL
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.55, .6, .66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .75, .8)
	env.ambient_light_energy = .7
	cam = Camera3D.new()
	cam.environment = env
	cam.fov = 24
	studio.add_child(cam)
	cam.make_current()
	for id: String in args[1].split(",") if args.size() > 1 else PackedStringArray(CHARS.keys()):
		await _fighter(id, args[0])
	quit()


func _fighter(id: String, out: String) -> void:
	seed(42)
	# The Glade duel costume is applied by node name. Rename to keep the roster outfit.
	var node := (load(CHARS[id]) as PackedScene).instantiate()
	node.name = "Raw"
	var outfit := PackedScene.new()
	outfit.pack(node)
	node.free()
	var arena := MATCH.instantiate()
	arena.outfits = arena.outfits.duplicate()
	arena.outfits[0] = outfit
	root.add_child(arena)
	current_scene = arena
	var fighter: ActiveRagdollFighter = arena.fighters[0]
	arena.fighters[1].hide()
	for stance in arena._stances:
		stance.release()
	# Nothing needs drawing while the body settles into its guard.
	RenderingServer.render_loop_enabled = false
	for i in 90:
		await physics_frame
	RenderingServer.render_loop_enabled = true
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	arena.get_node("Glade").visible = false
	arena.get_node("Overlay").visible = false
	studio.world_3d = arena.get_world_3d()
	var hands := fighter.find_children("Hand?", "Node3D", true, false)
	var centre := fighter.pelvis.global_position + Vector3(0, .02, 0)
	var sheet := Image.create_empty(CELL.x * YAWS.size(), CELL.y * 2, false, Image.FORMAT_RGB8)
	for row in 2:
		for hand: Node3D in hands:
			hand.visible = row == 0
		for i in YAWS.size():
			var angle := deg_to_rad(YAWS[i])
			cam.global_position = centre + Vector3(sin(angle), .08, cos(angle)) * 4.9
			cam.look_at(centre)
			for frame in 3:
				await RenderingServer.frame_post_draw
			var shot := studio.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, row * CELL.y))
	sheet.save_jpg(out.path_join("match_%s.jpg" % id), .92)
	print("[MATCH] ", id, " facing=", fighter.facing)
	arena.free()
