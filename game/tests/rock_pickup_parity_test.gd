extends SceneTree
## Throwable rock (GAP-284): mesh, pickup/throw, heavy arc, damped bounce, hit
## thresholds, impact budget, kill plane and fighter knockback. Run at 60 and
## 120 Hz. The arc and bounce numbers are checked against one set of constants,
## so both rates must land on the same trajectory.
const Rock := preload("res://scripts/props/rock_pickup.gd")

var hz: int
var checks := 0
var failures := 0
var _keep: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[ROCK] [FAIL] ", hz, " Hz ", label, " ", value)


func _seconds(s: float) -> void:
	for i in roundi(s * hz):
		await physics_frame


func _clear() -> void:
	for node in root.get_children():
		if not _keep.has(node):
			node.free()
	await physics_frame


func _block(at: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	block.collision_layer = layer
	block.collision_mask = 0
	root.add_child(block)
	return block


func _floor() -> StaticBody3D:
	return _block(Vector3.DOWN * .5, Vector3(60, 1, 4))


func _rock(at: Vector3, auto := true) -> Rock:
	var rock := Rock.new()
	rock.position = at
	rock.auto_step = auto
	root.add_child(rock)
	return rock


func _thrown(at: Vector3, velocity: Vector3, auto := true) -> Rock:
	var rock := _rock(at, auto)
	rock.pickup(7)
	rock.throw_rock(velocity)
	return rock


func _mesh_and_material() -> void:
	var mesh := Rock.rock_mesh()
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_check(points.size() == 240, "80 flat facets", points.size())
	var near := INF
	var far := 0.0
	var outward := true
	var flat := true
	for i in range(0, points.size(), 3):
		flat = flat and normals[i].is_equal_approx(normals[i + 1]) and normals[i].is_equal_approx(normals[i + 2])
		var face := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
		outward = outward and face.dot(normals[i]) > 0 and normals[i].dot(points[i]) > 0
		for j in 3:
			near = minf(near, points[i + j].length())
			far = maxf(far, points[i + j].length())
	_check(flat, "facets are flat shaded")
	_check(outward, "facets wind and face outward")
	_check(far / near > 1.25 and far < Rock.RADIUS * 1.35 and near > Rock.RADIUS * .65, "lumpy boulder", [near, far])
	var paint := Rock.rock_material()
	var colour := paint.albedo_color
	_check(colour.r > colour.g and colour.g > colour.b and colour.r - colour.b < .12, "warm grey", colour)
	_check(paint.roughness >= .65 and paint.metallic == 0.0 and paint.rim_enabled, "matte vinyl with edge light")


func _impact_table() -> void:
	var rock := _rock(Vector3.ZERO, false)
	for speed: float in [0.0, 1.0, 2.99]:
		var soft: Dictionary = rock.compute_impact(speed)
		_check(soft.damage == 0 and soft.knockback == 0.0 and soft.stun_duration == 0.0
				and not soft.should_shatter, "soft contact is harmless", [speed, soft])
	var low: Dictionary = rock.compute_impact(4.0)
	var full: Dictionary = rock.compute_impact(Rock.THROW_SPEED)
	_check(full.damage == 20 and low.damage > 0 and low.damage < full.damage, "damage scales", [low, full])
	_check(full.knockback > low.knockback and full.stun_duration > low.stun_duration, "heavy knockback")
	_check(not full.should_shatter and full.bounce_count >= 2, "a normal throw bounces", full)
	_check(rock.compute_impact(Rock.SHATTER_SPEED).should_shatter, "extreme hit shatters")
	_check(rock.compute_impact(-12.5) == full, "speed sign is ignored")
	rock.impacts_left = 1
	_check(rock.compute_impact(12.5).should_shatter, "last budget unit shatters")
	_check(not rock.compute_impact(4.0).should_shatter, "a tap keeps the last unit")
	_check(rock.impacts_left == 1, "query has no side effect")
	await _clear()


func _api() -> void:
	var rock := _rock(Vector3(0, 1, 0), false)
	_check(rock.is_active() and rock.is_available(), "loose rock")
	_check(not rock.throw_rock(Vector3.RIGHT), "cannot throw what is not held")
	_check(rock.pickup(3) and rock.holder_id == 3, "pickup")
	_check(not rock.is_active() and not rock.pickup(4), "held rock is taken")
	_check(rock.throw_rock(Vector3(12, 4, 9)), "throw")
	_check(rock.is_active() and rock.holder_id == -1 and rock.velocity == Vector3(12, 4, 0), "plane locked", rock.velocity)
	_check(not rock.pickup(4), "a live rock cannot be caught")
	rock.velocity = Vector3.RIGHT
	_check(not rock.pickup(3), "thrower regrab lockout")
	for i in hz * 6 / 10:
		rock.kill_y = -100
		rock.step_ballistics(1.0 / hz)
		rock.velocity = Vector3.ZERO
	_check(rock.pickup(3), "thrower can regrab after lockout")
	rock.drop()
	_check(rock.state == Rock.State.LOOSE and rock.velocity == Vector3.ZERO, "drop releases")
	var hand := Node3D.new()
	root.add_child(hand)
	_check(rock.pickup(5, hand), "pickup by a plain node")
	hand.free()
	rock.step_ballistics(1.0 / hz)
	_check(rock.state == Rock.State.LOOSE and rock.holder_id == -1, "freed holder lets go", rock.state)
	await _clear()


## Free flight against the closed form, stepped at this rate.
func _arc() -> void:
	var rock := _thrown(Vector3(0, 2, 0), Vector3(10, 6, 0), false)
	rock.kill_y = -100
	var apex := 2.0
	for i in hz:
		rock.step_ballistics(1.0 / hz)
		apex = maxf(apex, rock.position.y)
	_check(absf(rock.position.x - 10.0) < 1e-3, "1 s range", rock.position)
	_check(absf(rock.position.y - (2.0 + 6.0 - .5 * Rock.GRAVITY)) < 1e-3, "1 s drop", rock.position)
	_check(absf(apex - (2.0 + 36.0 / (2.0 * Rock.GRAVITY))) < 2e-3, "apex", apex)
	_check(Rock.GRAVITY > 21.56 and Rock.THROW_SPEED < 16.75 and Rock.MASS > .65 * 3, "heavier than a pot")
	await _clear()


## A rock set on the floor with side speed rolls, slows and stops on it.
func _roll_out() -> void:
	_floor()
	await physics_frame
	var rock := _rock(Vector3(0, Rock.RADIUS, 0))
	rock.velocity = Vector3(5, 0, 0)
	await _seconds(2)
	var run := 5.0 * 5.0 / (2.0 * Rock.ROLL_DECEL)
	_check(rock.state == Rock.State.RESTING and absf(rock.position.y - Rock.RADIUS) < .02, "roll ends at rest", rock.position)
	_check(absf(rock.position.x - run) < .06, "roll distance", [rock.position.x, run])
	await _clear()


## Drop on a floor: damped rebounds, then rest on the surface, never a shatter.
func _bounce(one_sided: bool) -> void:
	_block(Vector3.DOWN * .5, Vector3(60, 1, 4), 2 if one_sided else 1)
	await physics_frame
	var rock := _rock(Vector3(0, Rock.RADIUS + 1.0, 0))
	var peaks: Array[float] = []
	var lowest := rock.position.y
	var rising := false
	var top := 0.0
	for i in 2 * hz:
		await physics_frame
		lowest = minf(lowest, rock.position.y)
		if rock.velocity.y > 0:
			rising = true
			top = maxf(top, rock.position.y - Rock.RADIUS)
		elif rising:
			peaks.append(top)
			rising = false
			top = 0.0
	var where := "deck" if one_sided else "floor"
	print("[ROCK] %d Hz %s peaks=%s end=%.4f" % [hz, where, peaks, rock.position.y])
	_check(peaks.size() >= 1 and absf(peaks[0] - Rock.RESTITUTION * Rock.RESTITUTION) < .02, where + " first rebound", peaks)
	_check(peaks.size() < 2 or peaks[1] < peaks[0] * .3, where + " damped", peaks)
	_check(lowest > Rock.RADIUS - .03, where + " no tunnelling", lowest)
	_check(rock.state == Rock.State.RESTING and absf(rock.position.y - Rock.RADIUS) < .02, where + " rests", rock.position)
	_check(not rock.is_active() and rock.is_available() and rock.impacts_left == 4, where + " reusable")
	await _clear()


func _deck_from_below() -> void:
	_block(Vector3(0, 1.0, 0), Vector3(60, .02, 4), 2)
	await physics_frame
	var rock := _thrown(Vector3(0, .4, 0), Vector3(0, 10, 0))
	var high := 0.0
	for i in hz / 2:
		await physics_frame
		high = maxf(high, rock.position.y)
	_check(high > 2.0, "rises through a one-way deck", high)
	await _seconds(2)
	_check(absf(rock.position.y - 1.01 - Rock.RADIUS) < .03, "lands on top of it", rock.position.y)
	await _clear()


## A full throw along a floor gives the same end point at both rates.
func _throw_trace() -> void:
	_floor()
	await physics_frame
	var rock := _thrown(Vector3(0, 1.2, 0), Vector3(12, 3, 0))
	rock.impacts_left = 4
	await _seconds(.25)
	var early := rock.position
	await _seconds(3.75)
	print("[ROCK] %d Hz trace t.25=%s end=%s bounces=%d left=%d" % [hz, early, rock.position, rock.bounces, rock.impacts_left])
	_check(early.distance_to(Vector3(3.0, 1.2, 0)) < .02, "quarter second point", early)
	_check(absf(rock.position.x - TRACE_END_X) < .01, "end point parity", rock.position.x)
	_check(rock.state == Rock.State.RESTING and rock.bounces >= 2, "bounce then roll to rest", rock.bounces)
	_check(rock.impacts_left == 3, "one hard landing used", rock.impacts_left)
	await _clear()


func _wall() -> void:
	_floor()
	_block(Vector3(2.5, 2, 0), Vector3(1, 4, 4))
	await physics_frame
	var rock := _thrown(Vector3(0, 1.5, 0), Vector3(12, 2, 0))
	await _seconds(.25)
	_check(rock.velocity.x < 0 and rock.velocity.x > -12 * .4, "damped wall rebound", rock.velocity)
	_check(rock.position.x < 2.0 - Rock.RADIUS + .02, "stays outside the wall", rock.position)
	await _clear()


func _budget_and_kill_plane() -> void:
	_floor()
	await physics_frame
	var rock := _rock(Vector3(0, 1, 0))
	var reasons: Array[StringName] = []
	rock.despawned.connect(func(reason: StringName) -> void: reasons.append(reason))
	rock.impacts_left = 2
	rock.pickup(1)
	rock.throw_rock(Vector3(0, -10, 0))
	await _seconds(1.5)
	_check(rock.impacts_left == 1 and reasons.is_empty(), "survives a hard hit", rock.impacts_left)
	_check(rock.pickup(1), "picked up again")
	rock.throw_rock(Vector3(0, -10, 0))
	await _seconds(.5)
	_check(reasons == [&"shatter"] and not is_instance_valid(rock), "budget spent", reasons)
	await _clear()
	var fall := _rock(Vector3(0, 0, 0))
	reasons.clear()
	fall.despawned.connect(func(reason: StringName) -> void: reasons.append(reason))
	await _seconds(1)
	_check(reasons == [&"kill_plane"] and not is_instance_valid(fall), "kill plane", reasons)
	_check(get_nodes_in_group(Rock.GROUP).is_empty(), "group is clean")
	var side := _thrown(Vector3(0, 5, 0), Vector3(12, 0, 0))
	side.kill_x = 2.0
	await _seconds(.3)
	_check(not is_instance_valid(side), "side kill plane")
	await _clear()


func _fighter(x: float, facing: int) -> ActiveRagdollFighter:
	var f := ActiveRagdollFighter.new()
	f.position.x = x
	f.facing = facing
	root.add_child(f)
	return f


func _hits() -> void:
	_floor()
	var thrower := _fighter(-3, 1)
	var victim := _fighter(1, -1)
	await _seconds(1.5)
	var chest: Vector3 = victim.bodies.Torso.global_position
	var rock := _rock(thrower.bodies.Torso.global_position)
	var impacts: Array[Dictionary] = []
	rock.struck.connect(func(body: Node3D, _p: Vector3, _s: float, impact: Dictionary) -> void:
		if body.get_parent() == victim:
			impacts.append(impact))
	_check(rock.pickup(thrower.get_instance_id()), "fighter pickup")
	await _seconds(.1)
	var hand := thrower.bodies.LowerArmL.to_global(Vector3.DOWN * 21.0 * thrower.PX)
	_check(rock.global_position.distance_to(hand) < .1, "rides the leading hand", [rock.global_position, hand])
	rock.global_position = Vector3(chest.x - 1.2, chest.y, chest.z)
	rock.auto_step = false
	_check(rock.throw_rock(Vector3(12, 2, 0)), "fighter throw")
	rock.global_position = Vector3(chest.x - 1.2, chest.y, chest.z)
	rock.auto_step = true
	var health := victim.health
	var own := thrower.health
	await _seconds(.5)
	_check(impacts.size() == 1, "one hit per victim per throw", impacts)
	_check(health - victim.health == 20 and thrower.health == own, "heavy damage", [health, victim.health])
	_check(victim.knocked_down and victim.pelvis.linear_velocity.x > 0, "knocked away", victim.pelvis.linear_velocity)
	await _clear()


## A slow rolling rock touches a fighter and does no harm.
func _roll_into_fighter() -> void:
	_floor()
	var victim := _fighter(1, -1)
	await _seconds(1.5)
	var health := victim.health
	var rock := _rock(Vector3(.3, Rock.RADIUS, 0))
	rock.velocity = Vector3(2.9, 0, 0)
	var lowest := rock.position.y
	var reached := rock.position.x
	var turned := false
	for i in hz:
		await physics_frame
		lowest = minf(lowest, rock.position.y)
		reached = maxf(reached, rock.position.x)
		turned = turned or rock.velocity.x < 0
	_check(lowest > Rock.RADIUS - .02, "rolls on the floor", lowest)
	_check(reached > .45 and turned, "touches the fighter", [reached, rock.position])
	_check(victim.health == health and not victim.knocked_down, "rolling rock is harmless", victim.health)
	await _clear()


## A thrown rock that is down to a roll does a quarter of the damage.
func _spent_throw_into_fighter() -> void:
	_floor()
	var thrower := _fighter(-4, 1)
	var victim := _fighter(1, -1)
	await _seconds(1.5)
	var health := victim.health
	var rock := _rock(thrower.bodies.Torso.global_position)
	var speeds: Array[float] = []
	rock.struck.connect(func(body: Node3D, _p: Vector3, speed: float, _i: Dictionary) -> void:
		if body.get_parent() == victim:
			speeds.append(speed))
	rock.pickup(thrower.get_instance_id())
	rock.auto_step = false
	rock.throw_rock(Vector3(6, 0, 0))
	rock.global_position = Vector3(-.2, Rock.RADIUS, victim.pelvis.global_position.z)
	rock.auto_step = true
	await _seconds(1)
	var dealt := health - victim.health
	_check(speeds.size() == 1 and speeds[0] >= Rock.MIN_HIT_SPEED, "reaches the victim fast", speeds)
	_check(dealt > 0 and dealt <= roundi(Rock.MAX_DAMAGE * Rock.ROLL_DAMAGE_SCALE), "roll damage", dealt)
	_check(not victim.knocked_down and rock.impacts_left == 4, "no knockdown, no budget use")
	await _clear()


## Shared by both rates.
const TRACE_END_X := 8.045


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[ROCK] [FAIL] requires Jolt at 60 or 120 Hz")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	_keep = root.get_children()
	_mesh_and_material()
	await _impact_table()
	await _api()
	await _arc()
	await _bounce(false)
	await _bounce(true)
	await _roll_out()
	await _deck_from_below()
	await _throw_trace()
	await _wall()
	await _budget_and_kill_plane()
	await _hits()
	await _roll_into_fighter()
	await _spent_throw_into_fighter()
	print("[ROCK] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(1 if failures else 0)
