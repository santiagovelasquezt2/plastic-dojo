extends SceneTree
## Run at --fixed-fps 60 and 120. For 1080p stills, use a window with
## --disable-render-loop and DOJO_FRAME_DIR pointing outside the project.

const Temple := preload("res://scripts/match/stage_lion_temple.gd")
const Glade := preload("res://scripts/match/stage_tree_glade.gd")
const Arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn")
const SHELVES := ["MidLeftPlatform", "MidRightPlatform", "HighCenterBridge"]
const GRIPS := ["SwingBeamLeft", "SwingBeamRight"]
const DT := 1.0 / 120
var game := MatchManager.new()
var camera := EntityFrameCamera.new()
var entities := Node3D.new()
var checks := 0
var failures := 0
var bodies := 0
var invalid := 0
var offscreen := 0
var samples := 0
var hits := 0
var rings := 0
var shoves := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("[EXTRA] FAIL ", label)
		failures += 1


func _run() -> void:
	_check(Engine.physics_ticks_per_second == 120, "120 Hz Jolt simulation")
	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	root.add_child(env)
	root.add_child(entities)
	game.name = "MatchManager"
	root.add_child(game)
	root.add_child(camera)
	camera.set_process(false)
	game.configure(entities, camera, null)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await _exercise(Temple)
	await _exercise(Glade)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "no orphan nodes")
	print("[EXTRA] checks=", checks, " failures=", failures)
	quit(int(failures > 0))


# Audit actual render steps, including the frames between jumps and catches.
func _process(delta: float) -> bool:
	if game.state != MatchManager.MatchState.PLAYING:
		return false
	camera._process(delta)
	# unproject_position uses the cached interpolated camera during idle,
	# one frame behind a respawn. Compare both current transforms instead.
	var view := camera.get_camera_projection() * Projection(camera.global_transform.affine_inverse())
	for f: RagdollFighter in game.fighters:
		if not f.is_alive:
			continue
		var p := f.get_focus_position()
		var head := _project(view, p + Vector3.UP * 0.8)
		var feet := _project(view, p + Vector3.DOWN * 1.15)
		if not head.is_finite() or not feet.is_finite() or head.x < 0.06 or head.x > 0.94 or head.y < 0.21 or feet.y > 0.89:
			if offscreen == 0:
				printerr("[EXTRA] unsafe player ", f.player_id, " at ", p, " head ", head, " feet ", feet)
			offscreen += 1
		samples += 1
	return false


func _project(view: Projection, p: Vector3) -> Vector2:
	var clip := view * Vector4(p.x, p.y, p.z, 1)
	if clip.w <= 0:
		return Vector2.INF
	return Vector2(0.5, 0.5) + Vector2(clip.x, -clip.y) * (0.5 / clip.w)


func _physics_process(_delta: float) -> bool:
	for f: RagdollFighter in game.fighters:
		for body in f.get_ragdoll_bodies():
			bodies += 1
			if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite() or absf(body.global_position.z) > 0.01:
				invalid += 1
	return false


func _exercise(builder: Script) -> void:
	bodies = 0
	invalid = 0
	offscreen = 0
	samples = 0
	rings = 0
	shoves = 0
	var arena := Arena.instantiate()
	root.add_child(arena)
	var original := {}
	for body in arena.get_node("Collision").get_children():
		original[body] = [body.position, body.collision_layer, body.get_node("CollisionShape3D").shape]
	var light := arena.get_node("Lighting/LanternLightLeft") as OmniLight3D
	var color := light.light_color
	var energy := light.light_energy
	var stage: Node3D = builder.new()
	arena.add_child(stage)
	stage.configure(1)
	var stage_id := stage.get_instance_id()
	var tops: Array[float] = []
	var beams: Array[Vector3] = []
	for id in SHELVES:
		var body := arena.get_node("Collision/" + id) as StaticBody3D
		var slab := body.get_node("CollisionShape3D").shape as BoxShape3D
		var mesh := stage.get_node(id) as MeshInstance3D
		_check(body.collision_layer == 2 and mesh.position == body.position and mesh.mesh.size == slab.size, id + " matches one-way shape")
		tops.append(body.position.y + slab.size.y / 2)
	for id in GRIPS:
		var beam := arena.get_node("Collision/" + id) as Area3D
		_check(stage.get_node(id).position == beam.position and beam.is_in_group("grab_zone"), id + " matches grab area")
		beams.append(beam.position)
	_check(get_nodes_in_group("swing_beam").size() == 2, "two live grips")
	game.set_physics_process(false)
	game.start_match("four_way", 4)
	for f: RagdollFighter in game.fighters:
		f.is_ai = false
		_check(f._spawn_origin == builder.SPAWNS[f.player_id], "stage spawn")
		f.ko_occurred.connect(func(_victim, _attacker, cause):
			if cause == "ring_out":
				rings += 1
		)
		f.damaged.connect(func(victim, amount, attacker):
			if attacker == null and amount == 0:
				shoves += 1
				_check(absf(victim._torso.linear_velocity.x) <= 8.01, "bounded gong impulse")
		)
	await _land_and_swing(builder, tops, beams)
	await _edges(arena, builder)
	await _bout()
	_check(samples > 3000 and offscreen == 0, "live head and feet stay inside HUD margins")
	_check(bodies > 100000 and invalid == 0, "finite, planar ragdolls")
	print("[EXTRA] ", builder.TITLE, " samples=", samples, " bodies=", bodies, " invalid=", invalid, " offscreen=", offscreen,
			" ring-outs=", rings, " bot hits=", hits)
	game.return_to_menu()
	stage.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_id_valid(stage_id), "stage removed")
	for body in original:
		_check(original[body] == [body.position, body.collision_layer, body.get_node("CollisionShape3D").shape], "restore " + body.name)
	_check(light.light_color == color and light.light_energy == energy, "restore lighting")
	_check(arena.get_node("ArenaModel" if arena.has_node("ArenaModel") else "FallbackVisuals").visible, "restore original visuals")
	arena.queue_free()
	await process_frame
	await process_frame
	_check(entities.get_child_count() == 0 and get_nodes_in_group("fighters").is_empty() and get_nodes_in_group("grab_zone").is_empty(), "empty arena after teardown")


func _land_and_swing(builder: Script, tops: Array[float], beams: Array[Vector3]) -> void:
	for i in 2:
		game.fighters[i].respawn_at(Vector3(beams[i].x, 1.3, 0))
	var upper: RagdollFighter = game.fighters[2]
	upper.respawn_at(Vector3(0, tops[2] + 2.7, 0))
	var center: RagdollFighter = game.fighters[3]
	center.respawn_at(Vector3(0, 1.3, 0))
	var bounced := false
	var swinging := [0, 0]
	var pumped := [false, false]
	for tick in 1080:
		await physics_frame
		if tick == 180:
			_check(upper.is_grounded() and is_equal_approx(upper._ground_y, tops[2]), "land on high tier")
		if tick < 150 and upper.get_linear_velocity().y > 2.0:
			bounced = true
		for i in 2:
			var f: RagdollFighter = game.fighters[i]
			var intent := InputIntent.new()
			intent.jump_pressed = tick in [140, 400, 580, 780]
			if tick == 400:
				intent.move.y = -1
			intent.grab_held = tick >= 796 and tick < 1050
			if tick > 940 and tick < 1000:
				intent.move.x = 0.75
			f.apply_intent(intent, DT)
			if tick in [130, 565]:
				_check(f.is_grounded() and absf(f._ground_y) < 0.01, "stand on deck before jump and after drop")
			if tick == 380:
				_check(f.is_grounded() and f._on_platform and is_equal_approx(f._ground_y, tops[i]), "jump through and land on " + SHELVES[i])
			if f.state == RagdollFighter.FighterState.SWINGING and f._swing_anchor == beams[i] and f._get_right_hand_tip().distance_to(beams[i]) < 0.12:
				swinging[i] += 1
				if tick > 940 and absf(f._swing_ang_vel) > 0.75:
					pumped[i] = true
			if tick == 1060:
				_check(f.state != RagdollFighter.FighterState.SWINGING, "release " + GRIPS[i])
		if tick == 365:
			await _capture(builder.TITLE)
	_check(swinging[0] > 75 and swinging[1] > 75, "sustained hand contact on both beams " + str(swinging))
	_check(pumped.all(func(value): return value), "stick input pumps both swings")
	if builder == Temple:
		_check(shoves > 0 and center.health == RagdollFighter.MAX_HEALTH, "gong pushes without damage")
	else:
		_check(bounced, "moss rebounds on landing")


func _edges(arena: Node, builder: Script) -> void:
	var deck := arena.get_node("Collision/MainDeck/CollisionShape3D").shape as BoxShape3D
	for i in 2:
		var x := (deck.size.x / 2 + 0.83) * (-1 if i == 0 else 1)
		game.fighters[i].respawn_at(Vector3(x, 1.3, 0))
	game.fighters[2].respawn_at(Vector3(-2, 1.3, 0))
	game.fighters[3].respawn_at(Vector3(2, 1.3, 0))
	game.set_physics_process(true)
	for tick in 480:
		await physics_frame
		if tick == 100:
			_check(rings == 2 and not game.fighters[0].is_alive and not game.fighters[1].is_alive, "both open edges ring out")
	for i in 2:
		_check(game.fighters[i].is_alive and game.fighters[i]._spawn_origin == builder.SPAWNS[i], "recover at stage spawn")


func _bout() -> void:
	var old := game.fighters[0].get_instance_id()
	seed(455)
	game._rng.seed = 93
	camera._rng.seed = 17
	hits = 0
	game.restart_match()
	for f: RagdollFighter in game.fighters:
		f.is_ai = true
		f.damaged.connect(func(_victim, amount, attacker):
			if amount > 0 and attacker in game.fighters:
				hits += 1
		)
	for tick in 1800:
		await physics_frame
	_check(hits > 0, "live bots exchanged hits")
	_check(not is_instance_id_valid(old) and get_nodes_in_group("fighters").size() == 4, "clean rematch")


func _capture(title: String) -> void:
	var path := OS.get_environment("DOJO_FRAME_DIR")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	var file := path.path_join(title.to_snake_case())
	_check(image.save_png(file + ".png") == OK, "save " + title)
	var crop := Rect2i(image.get_size() / 20, image.get_size() * 9 / 10)
	_check(image.get_region(crop).save_png(file + "_crop.png") == OK, "save 5% crop")
