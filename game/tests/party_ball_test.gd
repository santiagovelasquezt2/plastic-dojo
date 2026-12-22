extends SceneTree
## godot --headless --fixed-fps 60 --script tests/party_ball_test.gd

var a := RagdollFighter.new()
var b := RagdollFighter.new()
var failures := 0
var spent_count := 0
var contacts := 0
var self_contacts := 0


class ProceduralBall extends PartyBall:
	func _load_model() -> Node3D:
		return null


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[BALL] FAIL ", label)


func _ball(lethal: bool, procedural := false) -> PartyBall:
	var toy := ProceduralBall.new() if procedural else PartyBall.new()
	toy.lethal = lethal
	toy.position = Vector3(-1.35, 1.2, 0)
	root.add_child(toy)
	toy.spent.connect(func(): spent_count += 1)
	toy.body_entered.connect(func(body):
		if body.has_meta("fighter") and body.get_meta("fighter") == b:
			contacts += 1
		elif body.has_meta("fighter") and body.get_meta("fighter") == a:
			self_contacts += 1
	)
	return toy


func _reset() -> void:
	a.respawn_at(Vector3(-2, 1.3, 0))
	b.respawn_at(Vector3(1, 1.3, 0))
	b.team_id = 1
	a.team_id = 0
	for i in 168:
		await physics_frame
	contacts = 0


func _test_fish(procedural: bool) -> void:
	await _reset()
	var kite := _ball(false, procedural)
	var tail: Vector3
	var hinges: Vector2
	if procedural:
		_check(kite.has_node("FishBody") and kite.has_node("Dorsal") and kite._flukes.size() == 2, "fish body and forked tail")
		tail = kite._flukes[0].position
	else:
		_check(kite._tail != null and kite._fan != null and kite._links.is_empty(), "imported fish replaces beads")
		if not kite._tail or not kite._fan:
			kite.queue_free()
			return
		_check(kite._fan.get_parent() == kite._tail and kite._tail.is_visible_in_tree(), "visible fork on live hinge")
		hinges = Vector2(kite._tail.rotation.z, kite._fan.rotation.z)
	var grab := InputIntent.new()
	grab.grab_pressed = true
	a.apply_intent(grab, 1.0 / 120)
	await physics_frame
	_check(kite.holder == a, "normal grab")
	var toss := InputIntent.new()
	toss.punch_pressed = true
	toss.move = Vector2.RIGHT
	a.apply_intent(toss, 1.0 / 120)
	var travel := Vector2.ZERO
	for i in 32:
		await physics_frame
		if not procedural:
			var pose := Vector2(kite._tail.rotation.z, kite._fan.rotation.z)
			travel = travel.max((pose - hinges).abs())
	_check(contacts > 0 and b.health == 100 and a.health == 100, "Capture the Fish contact is harmless")
	kite.global_position = Vector3(4, 1.35, 0)
	kite.on_thrown(a, Vector3.DOWN * 4)
	var bounced := false
	for i in 34:
		await physics_frame
		if kite.global_position.y < 0.4 and kite.linear_velocity.y > 1.0:
			bounced = true
	_check(bounced and kite.last_thrower == a, "rubber bounce retains credit")
	if procedural:
		_check(kite._flukes[0].position.distance_to(tail) > 0.01, "tail bends in flight")
		_check(kite._tips.size() == 9 and kite._tips.back().is_finite(), "flexible tail")
	else:
		_check(travel.x > 0.3, "sculpted tail bends in flight")
		_check(travel.y > 0.3, "fan bends independently")
	var blast := ChiBall.new()
	root.add_child(blast)
	blast.launch(b, Vector2.RIGHT, kite.global_position + Vector3.LEFT * 0.5)
	blast.detonate()
	await physics_frame
	_check(kite.last_thrower == b and kite.linear_velocity.x > 0, "Chi blast redirects and credits striker")
	print("[BALL] Capture the Fish contacts=", contacts, " bounced=", bounced)
	kite.queue_free()


func _test_baskets() -> void:
	var manager := MatchManager.new()
	manager.current_mode = "kiteball"
	var rules := preload("res://scripts/match/party_rules.gd").new()
	root.add_child(rules)
	rules.begin(manager)
	for side in [-1, 1]:
		var basket := rules.get_node_or_null("FishBasket%d" % side) as Node3D
		var rim := rules.get_node("BasketRim%d" % side) as MeshInstance3D
		_check(basket != null and basket.scene_file_path.ends_with("/fish_basket.glb"), "sculpted side basket")
		if basket:
			_check(basket.is_visible_in_tree() and basket.position.x == side * rules.GOAL, "basket at scoring plane")
			_check(rim.position == basket.position + Vector3.UP * rules.HEIGHT, "dunk flash at basket lip")
			_check(rim.get_active_material(0) == rules.basket_rims[side], "rim uses scoring material")
	rules.free()
	manager.free()


func _run() -> void:
	_test_baskets()
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	for fighter in [a, b]:
		fighter.team_id = int(fighter == b)
		fighter.setup(fighter.team_id, MatchManager.TEAM_COLORS[fighter.team_id], Vector3.ZERO)
		root.add_child(fighter)
		var team := "red" if fighter == a else "blue"
		var head: Node3D = fighter._visual_nodes.head
		var hat := head.get_node_or_null("TeamHat/team_hat_" + team) as MeshInstance3D
		_check(hat != null and hat.is_visible_in_tree(), team + " hat on head socket")
		if hat:
			for i in hat.mesh.get_surface_count():
				_check(hat.get_active_material(i) not in fighter._plastic_materials, team + " hat immune to flash")
	await _test_fish(true)
	await _test_fish(false)
	await _reset()
	var fallback := _ball(true, true)
	_check(fallback._shell != null and fallback._lights.size() == 3, "procedural ball has shell and charges")
	fallback.free()
	var gold := _ball(true)
	var mesh := gold.find_child("dodgeball", true, false) as MeshInstance3D
	_check(mesh != null and mesh.is_visible_in_tree() and gold._lights.size() == 3, "live dodgeball model and charges")
	if mesh:
		var materials := range(mesh.mesh.get_surface_count()).map(func(i): return mesh.get_active_material(i))
		_check(gold._shell in materials and gold._shell.emission_enabled, "glow on imported surface")
	var spare := _ball(true)
	_check(spare._shell != gold._shell, "personal ball has independent glow")
	spare.free()
	gold.global_position = Vector3(7, PartyBall.RADIUS, 0)
	gold.on_thrown(a, Vector3.RIGHT * 0.2)
	for i in 24:
		await physics_frame
	_check(gold.is_thrown, "short pause keeps charge")
	for i in 70:
		await physics_frame
	_check(not gold.is_thrown and gold.can_be_grabbed_by(a), "settled ricochet is safe to retrieve")
	self_contacts = 0
	gold.global_position = Vector3(-0.4, 1.2, 0)
	gold.on_thrown(a, Vector3(-17.5, 2.5, 0))
	for i in 22:
		await physics_frame
	_check(a.health == 100.0 and self_contacts > 0, "own rebound cannot KO the thrower")
	gold.on_dropped(Vector3.ZERO)
	gold.global_position = Vector3(7, 1, 0)
	for mode in ["ally", "guard", "behind", "open"]:
		await _reset()
		if mode == "ally":
			b.team_id = a.team_id
		var intent := InputIntent.new()
		intent.block_held = mode in ["guard", "behind"]
		intent.move = Vector2.LEFT if mode == "guard" else Vector2.RIGHT
		gold.global_position = Vector3(-1.35, 1.2, 0)
		gold.on_picked_up(a, a._lower_arm_r)
		_check(gold._shell.emission == Color("58ffff"), "catch glow")
		gold.on_thrown(a, Vector3(17.5, 2.5, 0))
		_check(gold._shell.emission == Color("ff7214"), "throw glow")
		for i in 30:
			b.apply_intent(intent, 1.0 / 120)
			await physics_frame
			if contacts > 0:
				break
		print("[BALL] mode=", mode, " contacts=", contacts, " hp=", b.health, " spent=", spent_count)
		_check(contacts > 0 and a.health == 100, "actual impact and thrower safety")
		if mode == "guard":
			_check(gold._shell.emission == Color("38caff"), "deflect glow")
			_check(b.health == 100 and gold.last_thrower == b and gold.linear_velocity.x < 0, "guard redirects with new credit")
			for i in 32:
				await physics_frame
			_check(not a.is_alive and gold.last_thrower == b, "deflected ball KOs original thrower")
		elif mode == "ally":
			_check(b.health == 100 and gold.last_thrower == a, "team safety")
		else:
			_check(not b.is_alive, "KO on unguarded hit")
		if is_instance_valid(gold) and not gold.is_queued_for_deletion():
			gold.on_dropped(Vector3.ZERO)
			gold.global_position = Vector3(7, 1, 0)
	await process_frame
	await process_frame
	_check(spent_count == 1 and not is_instance_valid(gold), "retire after three KOs")
	print("[BALL] failures=", failures)
	quit(int(failures > 0))
