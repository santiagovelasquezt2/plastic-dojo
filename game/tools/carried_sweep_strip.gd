extends SceneTree
## A carried sweep on the Glade floor, framed like reference bYC 14221-14227: one crop at ground contact + 0, 4, 8, 12 ticks
## and one of the steady hold at + 60. Needs a window and --fixed-fps 60:
##   ./play.sh --fixed-fps 60 --script res://tools/carried_sweep_strip.gd -- --out /tmp/strip.jpg

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const PPM := 160.0
const CROP := Vector2i(420, 440)
const MOMENTS := [0, 4, 8, 12, 60]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_temp_dir().path_join("carried_sweep_strip.jpg")
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--out":
			out = args[i + 1]
	root.size = Vector2i(1280, 720)
	physics_interpolation = false
	seed(618)
	var arena: Node3D = MATCH.instantiate()
	arena.player_count = 2
	arena.bot_seats.assign([])
	(arena.get_node("Glade/SpawnP1") as Node3D).position.x = -0.43
	(arena.get_node("Glade/SpawnP2") as Node3D).position = Vector3(0.43, 0.2, 0)
	root.add_child(arena)
	arena.get_node("Overlay").visible = false
	var carrier: ActiveRagdollFighter = arena.fighters[0]
	var captive: ActiveRagdollFighter = arena.fighters[1]
	carrier.facing = 1
	captive.facing = -1
	var camera: Camera3D = arena.camera
	camera.set_physics_process(false)
	# Draw only the frames that are saved.
	RenderingServer.render_loop_enabled = false
	for i in 60:
		await process_frame
	carrier.press(&"grab", Vector2.RIGHT)
	for i in 110:
		await process_frame
	print("[STRIP] carrying ", carrier.carrying == captive)
	var distance := 360.0 / (PPM * tan(deg_to_rad(camera.fov) * 0.5))
	var belt := carrier.pelvis.global_position
	camera.global_position = Vector3(belt.x + 0.35, belt.y + 0.35, 0) + camera.global_basis.orthonormalized().z * distance
	camera.reset_physics_interpolation()
	carrier.press(&"kick")
	var hit := -1
	var sheet := Image.create(CROP.x, CROP.y * MOMENTS.size(), false, Image.FORMAT_RGB8)
	for tick in 120:
		await process_frame
		if hit < 0 and carrier._swing_hit and carrier._held_swing >= 0:
			hit = tick
		if hit < 0 or not (tick - hit) in MOMENTS:
			continue
		RenderingServer.force_draw()
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shot, Rect2i(Vector2i(640, 360) - CROP / 2, CROP), Vector2i(0, MOMENTS.find(tick - hit) * CROP.y))
	print("[STRIP] saved ", sheet.save_jpg(out, 0.9), " contact at ", hit)
	quit()
