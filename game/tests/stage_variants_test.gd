extends SceneTree
## Run headless at 60 or 120 fps. For stills, use a 1080p window with
## --disable-render-loop -- --frames and DOJO_FRAME_DIR outside the project.
const Dressing := preload("res://scripts/match/stage_variants.gd")
const DT := 1.0 / 120
var camera := EntityFrameCamera.new()
var game := MatchManager.new()
var entities := Node3D.new()
var stage_root := Node3D.new()
var checks := 0
var failures := 0
var frames := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[STAGE] FAIL ", label)


func _capture(index: int) -> void:
	var path := OS.get_environment("DOJO_FRAME_DIR")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		_check(false, "use a window and set DOJO_FRAME_DIR")
		return
	DirAccess.make_dir_recursive_absolute(path)
	await process_frame
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	var filename := ["11_lantern_courtyard", "12_windmill", "13_nin_bin_cliff", "14_whale_restaurant"][index] as String
	_check(image != null and image.save_png(path.path_join(filename + ".png")) == OK, "save " + filename)


func _run() -> void:
	frames = "--frames" in OS.get_cmdline_user_args()
	if frames:
		RenderingServer.render_loop_enabled = false
	root.add_child(stage_root)
	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	stage_root.add_child(env)
	root.add_child(entities)
	root.add_child(game)
	root.add_child(camera)
	camera.set_process(false)
	game.configure(entities, camera, null)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var roster := preload("res://scripts/match/club_profile.gd").STAGES
	_check(roster == ["Lantern Courtyard", "Windmill", "Nin Bin Cliff", "Whale Restaurant"], "selector roster")
	for index in 4:
		await _exercise(index)
	# A clean default arena after all three variants must retain its shared shapes.
	var original := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	for shelf in Dressing.SHELVES:
		var shape := original.get_node("Collision/" + shelf + "/CollisionShape3D").shape as BoxShape3D
		_check(is_equal_approx(shape.size.x, 6.4 if shelf == "HighCenterBridge" else 4.5), "default slab intact")
	original.free()
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "orphan count")
	print("[STAGE] checks=", checks, " failures=", failures)
	quit(int(failures > 0))


func _exercise(index: int) -> void:
	var arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	stage_root.add_child(arena)
	var variant := Dressing.new()
	arena.add_child(variant)
	var beam_x := Vector2(-5.8, 5.8)
	variant.set_physics_process(index != 0)
	if index > 0:
		variant.configure(index)
		game.match_started.connect(variant.reset_motion.unbind(1))
		var layout: Array = Dressing.LAYOUTS[index - 1]
		beam_x = layout[3]
		for i in Dressing.SHELVES.size():
			var shelf: String = Dressing.SHELVES[i]
			var body := arena.get_node("Collision/" + shelf) as StaticBody3D
			var mount: Node3D = body if body is AnimatableBody3D else variant
			var mesh := mount.get_node(shelf) as MeshInstance3D
			var slab := body.get_node("CollisionShape3D").shape as BoxShape3D
			var edges := Vector2(body.position.x - slab.size.x / 2, body.position.x + slab.size.x / 2)
			_check(edges.is_equal_approx(layout[i]) and mesh.global_position == body.global_position and mesh.mesh.size == slab.size, "visible shelf aligns with collider")
		for beam in Dressing.BEAMS:
			_check(variant.get_node(beam).position == arena.get_node("Collision/" + beam).position, "visible pivot aligns with grab area")
	var arena_id := arena.get_instance_id()
	var hub: Node3D = variant._rotors[0] if index else arena.get_node("Collision/MainDeck")
	var hub_id := hub.get_instance_id()
	var before := hub.basis
	var count := variant.get_child_count()
	_check(get_nodes_in_group("swing_beam").size() == 2, "two beam zones")
	_check(variant.find_children("*", "CollisionObject3D", true, false).is_empty(), "decoration never blocks play")
	game.start_match("four_way", 4)
	game.set_physics_process(false)
	for i in 4:
		var f: RagdollFighter = game.fighters[i]
		f.is_ai = false
		f.respawn_at(Vector3([-5.8, 5.8, -1.65, 1.65][i], 1.3, 0))
	var offscreen := 0
	var samples := 0
	for tick in 1080:
		await physics_frame
		for i in 2:
			var f: RagdollFighter = game.fighters[i]
			var intent := InputIntent.new()
			intent.jump_pressed = tick in [180, 480, 750]
			if tick == 480:
				intent.move = Vector2(0, -1) # Match controls use Y up.
			intent.grab_held = tick >= 770
			f.apply_intent(intent, DT)
			if tick in [150, 720]:
				_check(f.is_grounded() and absf(f._ground_y) < 0.01 and absf(f.get_focus_position().y - 1.145) < 0.06, "deck %d" % i)
			if tick == 720 and index > 0:
				f.respawn_at(Vector3(beam_x[i], 1.3, 0))
			if tick == 440:
				_check(f.is_grounded() and absf(f._ground_y - 2.6) < 0.01 and absf(f.get_focus_position().y - 3.745) < 0.06, "platform %d" % i)
			if tick == 1040:
				_check(f.state == RagdollFighter.FighterState.SWINGING and is_equal_approx(f._swing_anchor.x, beam_x[i]) and f._get_right_hand_tip().distance_to(f._swing_anchor) < 0.10, "beam %d" % i)
		camera._process(DT)
		var view := camera.get_viewport().get_visible_rect().size
		for f: RagdollFighter in game.fighters:
			var point := f.get_focus_position()
			var head := camera.unproject_position(point + Vector3.UP * 0.8) / view
			var feet := camera.unproject_position(point - Vector3.UP * 1.15) / view
			if not point.is_finite() or absf(point.z) > 0.01 or head.x < 0.06 or head.x > 0.94 or head.y < 0.21 or feet.y > 0.89:
				if offscreen == 0: print("first miss ", point, " tick ", tick)
				offscreen += 1
			samples += 1
		if tick == 436 and frames:
			await _capture(index)
	_check(offscreen == 0, "HUD-safe projection")
	if index:
		_check(not before.is_equal_approx(hub.basis), "moving set piece")
	if index == 2:
		await _drop()
	elif index in [1, 3]:
		await _launch(variant, index)
	if index == 3:
		await _ride(variant)
	var id := game.fighters[0].get_instance_id()
	game.restart_match()
	_check(variant._next_hit.is_empty() and variant._time == 0, "reset hazard clock and contacts")
	game.set_physics_process(true)
	for fighter in game.fighters:
		fighter.is_ai = true
	var invalid := 0
	var combat := []
	for bot in game.fighters:
		bot.damaged.connect(func(_victim, _damage, attacker):
			if attacker in game.fighters:
				combat.append(true)
		)
	for i in 960:
		await physics_frame
		camera._process(DT)
		for f: RagdollFighter in game.fighters:
			for body in f.get_ragdoll_bodies():
				if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or absf(body.global_position.z) > 0.01:
					invalid += 1
	_check(not is_instance_id_valid(id) and get_nodes_in_group("fighters").size() == 4, "rematch removes old fighters")
	_check(not combat.is_empty(), "bots engage")
	_check(invalid == 0 and variant.get_child_count() == count, "bounded rematch")
	print("[STAGE] ", Dressing.NAMES[index], " samples=", samples, " offscreen=", offscreen, " invalid=", invalid)
	await _circuit(index)
	game.return_to_menu()
	arena.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_id_valid(arena_id) and not is_instance_id_valid(hub_id), "remove stage and rotors")
	_check(entities.get_child_count() == 0 and get_nodes_in_group("swing_beam").is_empty(), "remove stage and entities")


func _circuit(index: int) -> void:
	# Same launch policy as solo_drills_test. No teleports between hoops.
	game.set_physics_process(false)
	game.drill_index = preload("res://scripts/match/solo_drills.gd").CIRCUIT
	game.start_match("drill", 2)
	var player: RagdollFighter = game.fighters[0]
	player.is_ai = false
	var ticks := 0
	while ticks < 2400 and player.score < 6:
		await physics_frame
		var delta: Vector3 = game.rules.hoop.position - player.get_focus_position()
		var input := InputIntent.new()
		input.move.x = clampf(delta.x * 2, -1, 1)
		var run_up := 2.95 if game.rules.step == 2 else 3.8
		if player.is_grounded() and absf(delta.x) < run_up and delta.y > 1.3:
			input.jump_pressed = true
		elif player.is_grounded() and absf(delta.x) < 1 and delta.y < -1.5:
			input.move = Vector2(0, -1)
			input.jump_pressed = true
		player.apply_intent(input, DT)
		game.rules.tick(DT)
		ticks += 1
	print("[STAGE] ", Dressing.NAMES[index], " circuit ticks=", ticks, " hoops=", player.score)
	_check(player.score == 6 and game.rules.step == 0, "Sky Circuit lap")


func _drop() -> void:
	var causes: Array[String] = []
	game.set_physics_process(true)
	for i in 2:
		var f: RagdollFighter = game.fighters[i]
		f.ko_occurred.connect(func(_v, _a, cause): causes.append(cause))
		f.respawn_at(Vector3((2 * i - 1) * 9.45, 1.3, 0))
	for tick in 180:
		await physics_frame
	_check(causes == ["ring_out", "ring_out"] and game._respawn_timers.size() == 2, "both cliff drops KO once")
	for tick in 365:
		await physics_frame
	for i in 2:
		var f: RagdollFighter = game.fighters[i]
		_check(f.is_alive and f.is_grounded() and f.health == 100 and absf(f.get_focus_position().x) < 6, "safe cliff respawn")


func _launch(variant: Node3D, index: int) -> void:
	var f: RagdollFighter = game.fighters[0]
	var velocities: Array[Vector3] = []
	f.damaged.connect(func(_v, _amount, _a): velocities.append(f._torso.linear_velocity))
	f.respawn_at(Vector3(0, 1.3, 0))
	var start: Basis = variant._hazard.basis
	for tick in 450:
		await physics_frame
		if not velocities.is_empty():
			break
	_check(not start.is_equal_approx(variant._hazard.basis), "sweep rotates")
	_check(velocities.size() == 1 and velocities[0].length() < 16 and absf(velocities[0].x) >= 10, "bounded stage %d launch" % index)
	var peak := 0.0
	for tick in 60:
		await physics_frame
		for spec in f._joint_specs:
			var a: Vector3 = f._bodies[spec.a].to_global(spec.anchor - f._rest_offsets[spec.a])
			var b: Vector3 = f._bodies[spec.b].to_global(spec.anchor - f._rest_offsets[spec.b])
			peak = maxf(peak, a.distance_to(b))
	_check(peak < 0.025, "launch joint separation %.4f" % peak)
	_check(velocities.size() == 1 and absf(f.get_focus_position().x) > 1, "travels without stacking hits")


func _ride(variant: Node3D) -> void:
	var deck: AnimatableBody3D = variant._balconies[0]
	var f: RagdollFighter = game.fighters[0]
	f.respawn_at(Vector3(-6.25, 3.95, 0))
	var last := deck.position.x
	var low := last
	var high := last
	var stable := true
	for tick in 660:
		await physics_frame
		var x := deck.position.x
		low = minf(low, x)
		high = maxf(high, x)
		if absf(x - last) > 0.02 or not f.get_focus_position().is_finite():
			stable = false
		if tick > 90 and (not f.is_grounded() or absf(f.get_focus_position().y - 3.745) > 0.09):
			stable = false
		last = x
	_check(stable and high - low > 2, "standing through a smooth full balcony swing")
