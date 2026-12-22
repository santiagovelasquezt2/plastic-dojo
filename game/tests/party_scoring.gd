extends SceneTree
## Godot 4.8 --headless --fixed-fps 60 -s tests/party_scoring.gd
const DT := 1.0 / 120
var game := MatchManager.new()
var arena := Node3D.new()
var checks := 0
var failures := 0
var winner := -2
var rows := []
var a: RagdollFighter
var b: RagdollFighter
var c: RagdollFighter


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[PARTY] FAIL ", label, " scores=", _scores())


func _scores() -> Array:
	return game.fighters.map(func(f): return f.score)


func _stage(mode: String, teams: bool, xs: Array) -> void:
	game.start_match(mode, 4, false, teams)
	# Manually clock only the objective during each fixture. Keep Jolt and
	# the fighters running so grounding, throws and KOs use real contacts.
	game.set_physics_process(false)
	a = game.fighters[0]
	b = game.fighters[1]
	c = game.fighters[2]
	for i in 4:
		var fighter: RagdollFighter = game.fighters[i]
		fighter.is_ai = false
		fighter.respawn_at(Vector3(xs[i], 1.3, 0))
	for i in 180:
		await physics_frame
	_check(_scores() == [0, 0, 0, 0], mode + " clean start")


func _advance(ticks: int) -> void:
	for i in ticks:
		game.rules.tick(DT)


func _beacon() -> void:
	await _stage("beacon", false, [-0.7, 0.7, -6, 6])
	_check(a.is_grounded() and b.is_grounded(), "contested setup")
	_advance(120)
	_check(game.rules.pad_owner == -1 and _scores() == [0, 0, 0, 0], "contested beacon")
	b.respawn_at(Vector3(4, 1.3, 0))
	_advance(59)
	_check(a.score == 0, "no early beacon credit")
	_advance(1)
	_check(_scores() == [1, 0, 0, 0], "one ordinary point per half second")
	var pose := InputIntent.new()
	pose.free_pose_held = true
	a.apply_intent(pose, DT)
	_advance(29)
	_check(a.score == 1, "no early pose credit")
	_advance(1)
	_check(_scores() == [2, 0, 0, 0], "free pose point after quarter second")
	print("[PARTY] beacon contested=0 normal=1 pose=1 ", _scores())
	await _stage("beacon", true, [-0.7, -5, 0.7, 5])
	_advance(60)
	_check(_scores() == [1, 0, 1, 0], "two allies share a single tick")
	_check(game.rules.has_node("Crown0") and game.rules.light.albedo_color == a.player_color, "hill crown matches team")
	b.respawn_at(Vector3(0, 1.3, 0))
	for i in 120:
		await physics_frame
	_advance(120)
	_check(game.rules.pad_owner == -1 and _scores() == [1, 0, 1, 0], "opponent contests pair")


func _grab(f: RagdollFighter, aim: Vector2) -> void:
	var intent := InputIntent.new()
	intent.grab_pressed = true
	intent.move = aim
	f.apply_intent(intent, DT)
	game.rules.tick(DT)
	_check(game.rules.ball.holder == f, "grab ball")
	await physics_frame
	f.apply_intent(null, DT)


func _throw(f: RagdollFighter) -> void:
	var toss := InputIntent.new()
	toss.punch_pressed = true
	toss.move = Vector2.RIGHT
	f.apply_intent(toss, DT)
	_check(game.rules.ball.is_thrown and game.rules.ball.last_thrower == f, "credited throw")
	await physics_frame
	f.apply_intent(null, DT)


func _kiteball() -> void:
	await _stage("kiteball", false, [4, -4, -6, -8])
	var rules = game.rules
	var ball: PartyBall = rules.ball
	for side in [-1, 1]:
		var rim := rules.get_node("BasketRim%d" % side) as MeshInstance3D
		_check(rim.mesh is TorusMesh and rim.rotation == Vector3.ZERO and rim.position.y > 1, "open top rim")
	# Cross both sides of the entire gate in one tick. Sampling only the
	# endpoints misses an in-bounds crossing on a diagonal path.
	ball.global_position = Vector3(8, 1.3, 0)
	_advance(1)
	_check(rules.scores == 0 and not ball.is_queued_for_deletion(), "uncredited crossing ignored")
	ball.global_position = Vector3(4.7, 1.25, 0)
	await _grab(a, Vector2.RIGHT)
	var grip := ball.global_position
	ball.global_position = Vector3(8, 1.3, 0)
	_advance(1)
	_check(rules.scores == 0 and ball.holder == a, "carrying through a hoop is not a goal")
	ball.global_position = grip
	_advance(1)
	await _throw(a)
	for i in 64:
		_advance(1)
		if rules.scores == 1:
			break
		await physics_frame
	_check(rules.basket_rims[1].emission_energy_multiplier > 1 and rules.basket_rims[-1].emission_energy_multiplier < 1, "only scoring basket flashes")
	_check(_scores() == [2, 0, 0, 0] and rules.scores == 1, "physical solo goal")
	await physics_frame
	_advance(90)
	_check(is_instance_valid(rules.ball) and rules.ball.last_thrower == null, "clean re-serve")
	ball = rules.ball
	_check(rules.framing.has(rules) and rules.get_focus_position() == ball.global_position, "follow re-served ball")
	ball.on_thrown(b, Vector3.LEFT)
	ball.global_position = Vector3(-8, 5, 0)
	_advance(1)
	_check(rules.scores == 1, "high miss")
	ball.global_position = Vector3(-6.5, 3, 0)
	_advance(1)
	_check(rules.scores == 1, "inbound crossing ignored")
	ball.global_position = Vector3(-8, -0.4, 0)
	_advance(1)
	_check(_scores() == [2, 2, 0, 0] and rules.scores == 2, "interpolated left goal")
	print("[PARTY] kiteball solo and swept crossing ", _scores())
	await physics_frame
	_advance(90)
	rules.ball.on_thrown(a, Vector3.DOWN)
	rules.previous = Vector3(7, 2, 0)
	rules.ball.global_position = Vector3(7, 1, 0)
	_advance(1)
	_check(_scores() == [4, 2, 0, 0] and rules.scores == 3, "vertical dunk")
	await _relay(0, 3)
	await _relay(125, 2)


func _relay(delay: int, points: int) -> void:
	await _stage("kiteball", true, [2, -4, 4, -7])
	var rules = game.rules
	rules.ball.global_position = Vector3(2.7, 1.25, 0)
	await _grab(a, Vector2.RIGHT)
	await _throw(a)
	for i in 12:
		_advance(1)
		if rules.ball.global_position.distance_to(c.get_focus_position()) < 1.1:
			break
		await physics_frame
	await _grab(c, Vector2.LEFT)
	_check(rules.pass_ready, "teammate caught a pass")
	_advance(delay)
	await _throw(c)
	for i in 64:
		_advance(1)
		if rules.scores > 0:
			break
		await physics_frame
	_check(_scores() == [points, 0, points, 0] and rules.scores == 1, "relay points after %d ticks" % delay)
	print("[PARTY] team relay delay=", delay, " ", _scores())


func _finish(expected: int) -> void:
	winner = -2
	game.time_remaining = DT / 2
	game._physics_process(DT)
	_check(game.state == MatchManager.MatchState.FINISHED and winner == expected, "team result")
	_check(rows.size() == 2 and rows[0].pair and rows[0].rank == 1 and rows[1].rank == (1 if expected == -1 else 2), "team ranking")
	var final := _scores()
	game.award(a, 1)
	_check(_scores() == final, "score frozen after buzzer")
	print("[PARTY] winner=", winner, " scores=", final)


func _ricochet() -> void:
	await _stage("ricochet", true, [-2, 1, -6, 6])
	game.rules.ball.global_position = Vector3(8, 1, 0)
	_check(game.rules.framing.has(game.rules) and game.rules.get_focus_position() == Vector3(8, 1, 0), "track loose ball")
	game.rules.ball.global_position = Vector3(-1.3, 1.2, 0)
	await _grab(a, Vector2.RIGHT)
	await _throw(a)
	for i in 50:
		_advance(1)
		if not b.is_alive:
			break
		await physics_frame
	_check(not b.is_alive and _scores() == [1, 0, 1, 0], "physical ricochet KO")
	game.fighters[3].receive_hit(100, Vector3.ZERO, a)
	_check(not game.fighters[3].is_alive and _scores() == [1, 0, 1, 0], "ordinary KO scores nothing")
	_finish(0)
	await _stage("ricochet", true, [-2, 1, -6, 6])
	var motion := InputIntent.new()
	motion.shake_intensity = 0.62
	game.rules.charge_spare(a, motion)
	_check(a.get_held_weapon() is PartyBall and motion.shake_intensity == 0 and a.chi == 0, "motion creates a spare instead of lightning")
	game.award(c, 1)
	game.award(b, 1)
	_check(_scores() == [1, 1, 1, 1], "paired points tied")
	_finish(-1)


func _custom_teams() -> void:
	game.teams = [1, 1, 0, 0]
	await _stage("four_way", true, [-6, -3, 3, 6])
	b.receive_hit(100, Vector3.ZERO, a, true)
	_check(b.health == 100 and _scores() == [0, 0, 0, 0], "no friendly damage or points")
	game._on_fighter_ko(b, a, "fall")
	_check(_scores() == [0, 0, 0, 0], "no friendly KO credit")
	c.receive_hit(100, Vector3.ZERO, a, true)
	_check(_scores() == [13, 13, 0, 0], "shared damage and KO")
	_finish(1)
	_check(rows[0].name == "Blue  P1 + P2" and rows[1].name == "Red  P3 + P4", "custom ranking labels")
	await _stage("ricochet", true, [-2, -6, 1, 6])
	var rebound: PartyBall = game.rules.ball
	rebound.global_position = Vector3(-1.3, 1, 0)
	rebound.on_thrown(a, Vector3(13, -8, 0))
	var bounced := false
	for tick in 45:
		await physics_frame
		if rebound.global_position.y < 0.45 and rebound.linear_velocity.y > 1:
			bounced = true
		if not c.is_alive:
			break
	_check(bounced and not c.is_alive and _scores() == [1, 1, 0, 0], "floor rebound KO credits thrower's team")
	game.teams = [0, 1, 1, 1]
	await _stage("ricochet", true, [-6, -3, 3, 6])
	var ball: PartyBall = game.rules.ball
	ball.on_thrown(a, Vector3.RIGHT * 14)
	for i in range(1, 4):
		ball._on_body_entered(game.fighters[i]._torso)
		ball._on_body_entered(game.fighters[i]._lower_arm_r)
		_check(a.score == i and ball._kos == i, "one point per KO across body parts")
		if i < 3:
			ball._on_body_entered(root.find_children("*", "StaticBody3D", true, false)[0])
			_check(ball.is_thrown and ball.last_thrower == a, "bounce retains charge")
	_check(ball.is_queued_for_deletion() and _scores() == [3, 0, 0, 0], "third KO spends ball")
	_finish(0)


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(arena)
	root.add_child(game)
	game.configure(arena, null, null)
	game.set_damage_scoring(true)
	game.match_ended.connect(func(id, table):
		winner = id
		rows = table
	)
	await _beacon()
	await _kiteball()
	await _ricochet()
	for index in 3:
		game.pairing = index
		await _stage("four_way", true, [-5, -2, 2, 5])
		var order: Array = MatchManager.PAIR_ORDERS[index]
		var mate: RagdollFighter = game.fighters[order[1]]
		var shot := ChiBall.new()
		arena.add_child(shot)
		var at := mate.get_focus_position()
		shot.launch(a, Vector2.RIGHT, at + Vector3.LEFT)
		_check(mate.bot_controller._find_incoming_chi_ball(mate, at) == null, "bot ignores allied shot")
		shot.queue_free()
		game.award(game.fighters[order[3]], 3)
		_check(game.fighters[order[2]].score == 3 and mate.score == 0, "selected pair shares score")
		_finish(1)
		_check(rows[0].name == "Blue  P%d + P%d" % [order[2] + 1, order[3] + 1], "winning players named")
	await _custom_teams()
	game.return_to_menu()
	await process_frame
	_check(arena.get_child_count() == 0, "clear party entities")
	print("[PARTY] checks=", checks, " failures=", failures)
	quit(int(failures > 0))
