extends SceneTree
## A direct pot hit on the Glade floor, framed like reference rAC 3807-3835: one
## crop every 4 ticks from contact + 5. Needs a window and --fixed-fps 60:
##   ./play.sh --fixed-fps 60 --script res://tools/knockdown_strip.gd -- --out /tmp/strip.jpg

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const PPM := 88.0
const CROP := Vector2i(420, 320)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/knockdown_strip.jpg"
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--out":
			out = args[i + 1]
	root.size = Vector2i(1280, 720)
	physics_interpolation = false
	seed(3801)
	var arena: Node3D = MATCH.instantiate()
	arena.player_count = 2
	arena.bot_seats.assign([])
	(arena.get_node("Glade/SpawnP1") as Node3D).position.x = -1.6
	(arena.get_node("Glade/SpawnP2") as Node3D).position = Vector3(1.4, 0.2, 0)
	root.add_child(arena)
	arena.get_node("Overlay").visible = false
	var thrower: ActiveRagdollFighter = arena.fighters[0]
	var victim: ActiveRagdollFighter = arena.fighters[1]
	victim.facing = -1
	var camera: Camera3D = arena.camera
	camera.set_physics_process(false)
	for i in 60:
		await RenderingServer.frame_post_draw
	var distance := 360.0 / (PPM * tan(deg_to_rad(camera.fov) * 0.5))
	# Keep the victim's belt at the reference crop position, 0.40 x and 0.50 y.
	var belt := victim.pelvis.global_position
	camera.global_position = Vector3(belt.x, belt.y, 0) + camera.global_basis.orthonormalized().z * distance
	camera.far = maxf(camera.far, distance * 4)
	camera.reset_physics_interpolation()
	var pot: WeaponProp = (load("res://scenes/props/clay_pot.tscn") as PackedScene).instantiate()
	arena.add_child(pot)
	pot.global_position = thrower.hand_position()
	print("[STRIP] pickup ", pot.pickup(thrower))
	for i in 40:
		await RenderingServer.frame_post_draw
	# The direct throw of rAC 3801. The belly push only staggers (rAC 4000).
	print("[STRIP] thrown ", pot.throw_prop(Vector2(1, 0.12)))
	var hit := -1
	var sheet := Image.create(CROP.x * 4, CROP.y * 2, false, Image.FORMAT_RGB8)
	for tick in 150:
		await RenderingServer.frame_post_draw
		if hit < 0 and victim.health < 100:
			hit = tick
			print("[STRIP] hit at ", tick, " velocity ", victim._velocity(), " state ", victim._hit_state)
		if hit < 0 or tick < hit + 5 or (tick - hit - 5) % 4 != 0:
			continue
		var k: int = (tick - hit - 5) / 4
		if k >= 8:
			break
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var corner := Vector2i(640 - int(CROP.x * 0.5), 360 - int(CROP.y * 0.55))
		sheet.blit_rect(shot, Rect2i(corner, CROP), Vector2i(k % 4, k / 4) * CROP)
	print("[STRIP] saved ", sheet.save_jpg(out, 0.9), " hit ", hit)
	quit()
