extends SceneTree
## Regression checks for human noodle consumption on pickup (P0) and releasing
## held combat actions when the game window loses focus (P1).

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const NOODLES := preload("res://scenes/props/noodles.tscn")
const NUNCHAKU := preload("res://scenes/props/nunchaku.tscn")

var checks := 0
var failed := 0
var step := 1
var arena: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, data = null) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("[NOODLES_FOCUS] FAIL %d Hz %s %s" % [Engine.physics_ticks_per_second, label, data])


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = 60
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	arena = MATCH.instantiate()
	arena.introduce = false
	root.add_child(arena)
	await _test_noodles()
	await _test_one_grab()
	await _test_focus_loss()
	arena.free()
	print("[NOODLES_FOCUS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failed == 0 else "FAIL", hz, checks, failed])
	quit(1 if failed else 0)


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _cartons() -> Array:
	return get_nodes_in_group(WeaponProp.GROUP).filter(func(prop):
		return prop.kind == &"noodles" and not prop.is_queued_for_deletion())


func _spawn_carton(fighter: Fighter, dx := 0.5) -> WeaponProp:
	var carton: WeaponProp = NOODLES.instantiate()
	carton.position = arena.to_local(fighter.pelvis.global_position + Vector3(dx * fighter.facing, -0.6, 0))
	arena.add_child(carton)
	return carton


func _test_noodles() -> void:
	for health in [45, 95, 100]:
		arena._spawn_pair()
		await _wait(16)
		var player: Fighter = arena.fighters[0]
		player.health = health
		var carton := _spawn_carton(player)
		await _wait(30)
		_check(is_instance_valid(carton) and player.health == health, "no heal before grab", player.health)
		player.press(&"grab", Vector2(player.facing, -1), true)
		var taken := -1
		for i in 40 * step:
			await physics_frame
			if taken < 0 and (player.health != health or is_instance_valid(player.held_prop)):
				taken = i
		_check(taken >= 0, "grab reaches carton", health)
		if health == 100:
			_check(player.held_prop == carton and player.health == 100, "full health keeps carton as throwable")
			_check(_cartons().size() == 1, "carton stays in match at full health")
		else:
			_check(player.health == mini(100, health + 20), "hurt fighter eats noodles on grab", [health, player.health])
			_check(not is_instance_valid(player.held_prop), "hand empty after eating noodles")
			_check(_cartons().is_empty(), "eaten carton removed")
		player.release_action()
		for prop in _cartons():
			prop.free()


func _test_one_grab() -> void:
	for kind in ["carton", "weapon", "fighter"]:
		arena._spawn_pair()
		await _wait(16)
		var player: Fighter = arena.fighters[0]
		var other: Fighter = arena.fighters[1]
		other.spawn_shield = 0.0
		player.health = 40
		var carton := _spawn_carton(player, 0.45)
		var second: WeaponProp
		if kind == "carton":
			second = _spawn_carton(player, 0.95)
		elif kind == "weapon":
			second = NUNCHAKU.instantiate()
			second.position = arena.to_local(player.pelvis.global_position + Vector3(0.95 * player.facing, -0.6, 0))
			arena.add_child(second)
		elif kind == "fighter":
			var shift := (player.pelvis.global_position + Vector3(0.75 * player.facing, 0, 0)) - other.pelvis.global_position
			shift.y = 0.0
			for part: RigidBody3D in other.bodies.values():
				part.global_position += shift
				part.linear_velocity = Vector3.ZERO
				part.reset_physics_interpolation()
		await _wait(20)
		player.press(&"grab", Vector2(player.facing, -1.0 if kind != "fighter" else -0.4), true)
		await _wait(40)
		_check(player.health == 60, "one grab heals once (%s)" % kind, player.health)
		_check(not is_instance_valid(player.held_prop), "one grab holds no second prop (%s)" % kind)
		_check(not is_instance_valid(player.carrying), "one grab carries no rival (%s)" % kind)
		player.release_action()
		for prop in get_nodes_in_group(WeaponProp.GROUP):
			if is_instance_valid(prop) and not prop.is_queued_for_deletion():
				prop.free()


func _test_focus_loss() -> void:
	for move: StringName in [&"guard", &"meditate", &"lightning_ball"]:
		arena._spawn_pair()
		await _wait(16)
		var player: Fighter = arena.fighters[0]
		player.health = 60
		player.chi = 3
		player.press(move, Vector2(player.facing, 0), true)
		await _wait(12)
		_check(player.action == move and player._hold, "held move active before focus loss (%s)" % move, [player.action, player._hold])
		arena.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		await _wait(5)
		_check(not player._hold, "hold released immediately on focus loss (%s)" % move, player._hold)
		await _wait(65)
		_check(player.action != move, "held move finished after focus loss (%s)" % move, player.action)
