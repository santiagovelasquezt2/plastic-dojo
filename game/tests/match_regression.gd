extends SceneTree
## godot --headless --fixed-fps 60 --script tests/match_regression.gd

var manager := MatchManager.new()
var entities := Node3D.new()
var camera := EntityFrameCamera.new()
var failed := false
var winner := -2
var standings: Array


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	seed(712)
	root.add_child(load("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(entities)
	root.add_child(camera)
	root.add_child(manager)
	manager.configure(entities, camera, null)
	manager.match_ended.connect(func(id, rows):
		winner = id
		standings = rows
	)
	manager.start_match("sandbox")
	var crate := manager.spawn_prop("weapon_crate", Vector3(0, 9.5, 0))
	var a: RagdollFighter = manager.fighters[0]
	var b: RagdollFighter = manager.fighters[1]
	for i in 160:
		await physics_frame
	_check(not is_instance_valid(crate), "Falling crate did not break on impact")
	_check(get_nodes_in_group("weapons").size() == 1, "Expected one loot item")
	for prop in get_nodes_in_group("weapons"):
		prop.queue_free()
	manager.set_damage_scoring(true)
	a.receive_hit(12.0, Vector3.ZERO, a)
	_check(a.score == 0, "Self damage awarded points")
	b.receive_hit(7.5, Vector3.ZERO, a)
	b.receive_hit(2.5, Vector3.ZERO, a)
	_check(a.score == 1, "Fractional damage lost")
	b.receive_hit(200.0, Vector3.ZERO, a)
	_check(a.score == 13, "Overkill or KO credit incorrect")
	b.ko_occurred.emit(b, a, "duplicate")
	_check(a.score == 13, "KO scored twice")
	for i in 365:
		await physics_frame
	_check(b.is_alive and b.health == 100 and a.score == 13, "Respawn failed")
	manager.set_damage_scoring(false)
	for i in 155:
		await physics_frame
	b.receive_hit(1.0, Vector3.ZERO, a)
	b._torso.global_position = Vector3(-19, -8, 0)
	b.apply_intent(InputIntent.new(), 1.0 / 120)
	_check(not b.is_alive and a.score == 14, "Ring-out lost recent attacker")
	manager.reset_all_fighters()
	for i in 160:
		await physics_frame
	await _test_physical_throw(a, b)
	manager.reset_all_fighters()
	for i in 160:
		await physics_frame
	_test_throwables(a, b)
	manager._finish_match()
	_check(winner == -1 and camera._spotlight_target == null, "Draw selected a winner")
	manager.start_match("deathmatch", 4)
	_check(entities.get_child_count() == 4, "Projectile survived restart")
	manager.fighters[2].score = 3
	manager.fighters[1].score = 3
	manager.fighters[3].score = 1
	manager._finish_match()
	_check(winner == -1 and standings.map(func(row): return row.rank) == [1, 1, 3, 4], "Shared rank failed")
	manager.restart_match()
	manager.fighters[2].score = 1
	manager._finish_match()
	_check(winner == 2 and camera._spotlight_target == manager.fighters[2], "Winner spotlight failed")
	manager.restart_match()
	manager.fighters[2].score = 1
	manager.fighters[2]._trigger_ko(null, "ring_out")
	manager._finish_match()
	_check(winner == 2 and camera._spotlight_target == null, "Spotlit a fallen winner")
	manager.return_to_menu()
	await process_frame
	print("[MATCH] ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _test_physical_throw(a: RagdollFighter, b: RagdollFighter) -> void:
	var staff := manager.spawn_prop("staff", a.get_focus_position() + Vector3.RIGHT * 0.6) as WeaponBase
	var grab := InputIntent.new()
	grab.grab_pressed = true
	a.apply_intent(grab, 1.0 / 120)
	_check(staff.holder == a and a.get_held_weapon() == staff, "Grab ownership failed")
	_check(not staff.can_be_grabbed_by(b), "Other fighter could grab held staff")
	var punch := InputIntent.new()
	punch.punch_pressed = true
	punch.move = Vector2(1, 0.15).normalized()
	a.apply_intent(punch, 1.0 / 120)
	_check(staff.holder == null and staff.last_thrower == a and a.get_held_weapon() == null, "Throw ownership failed")
	_check(not staff.can_be_grabbed_by(a) and staff.can_be_grabbed_by(b), "Regrab lock applied to wrong player")
	for i in 85:
		await physics_frame
	_check(a.health == 100 and b.health < 100 and b._last_attacker == a, "Staff missed or lost credit")
	_check(staff.can_be_grabbed_by(a) and not staff.get_collision_exceptions().has(a._torso), "Throw grace never ended")
	staff.queue_free()


func _test_throwables(a: RagdollFighter, b: RagdollFighter) -> void:
	var ball := ChiBall.new()
	entities.add_child(ball)
	ball.set_level(3)
	ball.launch(a, Vector2.RIGHT, b.get_focus_position())
	b.chi_system.accept_caught_ball(ball)
	_check(ball.owner_fighter == b and b.chi_system.ball_level == 3, "Catch lost charge")
	var punch := InputIntent.new()
	punch.punch_pressed = true
	punch.move = Vector2.LEFT
	b.apply_intent(punch, 1.0 / 120)
	_check(ball.ball_state == ChiBall.BallState.THROWN and ball.linear_velocity.x < 0, "Return throw failed")
	_check(b.state != RagdollFighter.FighterState.ATTACKING, "Throw also triggered punch")
	var star := ShurikenWeapon.new()
	star.is_projectile = true
	entities.add_child(star)
	star.launch_as_projectile(a, Vector2.RIGHT, b.get_focus_position())
	star._on_body_entered(b._torso)
	star._on_body_entered(b._pelvis)
	_check(b.health == 90, "One star hit multiple limbs")
	var box := manager.spawn_prop("noodle_box", b.get_focus_position()) as PickupItem
	box._age = 1
	box.on_picked_up(a, null)
	# Full-health fighters can throw food instead of eating it.
	box.on_thrown(a, Vector3.RIGHT * 12)
	box._on_body_entered(b._torso)
	box._on_body_entered(b._pelvis)
	_check(b.health == 68, "Thrown noodles healed the same impact")
