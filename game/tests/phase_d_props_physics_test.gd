extends SceneTree
## Run with --fixed-fps 60 or 120. Each replay builds fresh Jolt bodies.
## Chords constrain launches, not impact thresholds or input timing.
const STUDY := "../research/physics/object_grab_throw/measurements.json"
const ITEMS := ["clay_pot", "crate", "fish", "staff", "nunchaku", "shuriken"]
const SLIDES := {"crate": "box_drop", "staff": "staff_floor", "fish": "deck"}
const SPINS := {
	"clay_pot": "right", "crate": "box_drop", "staff": "staff_flat",
	"nunchaku": "sticks_drop", "fish": "goal",
}
var data: Dictionary
var hz: int
var assertions := 0
var failures := 0
var arena: Node3D
var viewport: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[PHASE_D_PROPS] FAIL %d Hz %s" % [hz, label])


func _near(actual: float, expected: float, tolerance: float, label: String) -> void:
	_check(absf(actual - expected) <= tolerance, "%s got %.6f expected %.6f ±%.6f" %
			[label, actual, expected, tolerance])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	var path := ProjectSettings.globalize_path("res://").path_join(STUDY)
	var study = JSON.parse_string(FileAccess.get_file_as_string(path))
	if hz not in [60, 120] or not study is Dictionary or study.get("schema") != "observational-1":
		printerr("[PHASE_D_PROPS] requires 60/120 Hz and ", path)
		quit(1)
		return
	data = study
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	var first := await _flights()
	var second := await _flights()
	_compare(first, second, "flight")
	_disarms()
	_fighter_hits()
	await _live_hits()
	await _managed_fish()
	var surfaces := await _surfaces()
	_compare(surfaces, await _surfaces(), "floor")
	var walls := await _walls()
	_compare(walls, await _walls(), "wall")
	var pairs := await _pairs()
	_compare(pairs, await _pairs(), "pair")
	var burst := await _debris()
	_compare(burst, await _debris(), "debris")
	viewport.free()
	_check(assertions >= 1000, "incomplete matrix")
	print("[PHASE_D_PROPS] %s %d Hz assertions=%d failures=%d" %
			["PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(0 if failures == 0 else 1)


func _compare(first: Dictionary, second: Dictionary, label: String) -> void:
	_check(not first.is_empty() and first.keys() == second.keys(), label + " replay coverage")
	for key in first:
		_check(first[key] == second.get(key), label + " exact replay " + str(key))


func _metric(event: String, field: String) -> float:
	return data.events[event].metrics[field].median


func _speed(item: String) -> float:
	var info: Dictionary = data.classes[item]
	if item == "shuriken":
		var speeds: Dictionary = info.observed_launch_speed_mps
		return (speeds.min + speeds.max) / 2.0
	if info.release_metric_prefix == null:
		return info.code_speed_mps
	return info.observed_launch_speed_mps.median


func _gravity(item: String) -> float:
	var fits: Array = data.classes[item].effective_gravity_tracks
	if fits.is_empty() or item == "nunchaku":
		return 20.0
	return _metric(fits[0], "fit_g_mps2")


func _reset() -> void:
	if viewport:
		viewport.free()
	# Start each fixture with an empty contact cache and identical Jolt
	# body ordering, including when the preceding fixture retired shards.
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	arena = Node3D.new()
	viewport.add_child(arena)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _actor(z: float) -> ActiveRagdollFighter:
	var fighter := ActiveRagdollFighter.new()
	fighter.position.z = z
	arena.add_child(fighter)
	return fighter


func _spawn(item: String, point: Vector3) -> WeaponProp:
	var prop: WeaponProp = load("res://scenes/props/%s.tscn" % item).instantiate()
	prop.position = point
	arena.add_child(prop)
	return prop


func _throw(item: String, source: ActiveRagdollFighter, start: Vector3, aim: Vector2) -> WeaponProp:
	var prop := _spawn(item, start)
	_check(prop.pickup(source) and is_instance_valid(prop.grip), item + " pinned")
	_check(not prop.pickup(source) and not prop.available(), item + " exclusive")
	_check(prop.throw_prop(aim) and not source.held_prop and not prop.grip, item + " released")
	# Separate the test lanes after the actual release. Translate all
	# three linked bodies together so their pins introduce no stretch.
	var offset := start - prop.position
	for part in prop._parts:
		part.position += offset
	return prop


func _solid(point: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	body.add_child(collider)
	body.position = point
	body.collision_mask = 0
	arena.add_child(body)
	return body


func _center(prop: WeaponProp, velocity: bool) -> Vector3:
	var sum := Vector3.ZERO
	var mass := 0.0
	for part in prop._parts:
		sum += (part.linear_velocity if velocity else part.position) * part.mass
		mass += part.mass
	return sum / mass


func _flights() -> Dictionary:
	_reset()
	var source := _actor(-6)
	var jobs := []
	var trace := {}
	for item in ITEMS:
		for height in [.8, 3.5]:
			for degrees in [-35, 0, 21, 65]:
				for side in [-1, 1]:
					var id := "%s/%s/%d/%d" % [item, height, degrees, side]
					var aim := Vector2.RIGHT.rotated(deg_to_rad(degrees))
					aim.x *= side
					var prop := _throw(item, source, Vector3(0, height, jobs.size() * 3), aim)
					var velocity := Vector3(aim.x, aim.y, 0) * _speed(item)
					var spin := -43.0 if item == "shuriken" else (-6.8 if item == "clay_pot" else _metric(SPINS[item], "axis_radps"))
					_near(prop.linear_velocity.distance_to(velocity), 0, .04, id + " aimed velocity")
					_near(prop.angular_velocity.z, spin * side, .006, id + " release spin")
					_check(prop.continuous_cd and prop.axis_lock_linear_z, id + " planar CCD")
					_check(prop.collision_layer == (64 if item == "shuriken" else
							32 if item == "fish" else 16), id + " layer")
					jobs.append([id, prop, _center(prop, false), velocity, spin * side])
	for tick in range(1, hz / 5 + 1):
		await physics_frame
		var t := float(tick) / hz
		for job in jobs:
			var prop: WeaponProp = job[1]
			var key := "%s/%d" % [job[0], tick]
			trace[key] = _state(prop)
			if tick % (hz / 20) != 0:
				continue
			var g := _gravity(prop.kind)
			var pos := _center(prop, false)
			var v := _center(prop, true)
			# Jolt advances position using the end-of-step velocity.
			var expected: Vector3 = job[2] + job[3] * t + Vector3.DOWN * .5 * g * t * (t + 1.0 / hz)
			_near(pos.distance_to(expected), 0, .01, key + " arc")
			_near(v.distance_to(job[3] + Vector3.DOWN * g * t), 0, .04, key + " velocity")
			_near(pos.z, job[2].z, .0001, key + " lane")
			if prop.kind == &"nunchaku":
				_check(prop.get_node("FreeHandle").angular_velocity != prop.angular_velocity, key + " articulation")
			else:
				_near(prop.angular_velocity.z, job[4], .006, key + " free spin")
	return trace


func _disarms() -> void:
	_reset()
	var fighter := _actor(-5)
	for event in ["box_drop", "sticks_air", "sticks_drop"]:
		var prefix := "caps" if event == "sticks_drop" else "disarm"
		var v := Vector3(_metric(event, prefix + "_vx_mps"), _metric(event, prefix + "_vy_mps"), 0)
		var prop := _spawn(data.events[event].object, Vector3.ZERO)
		_check(prop.pickup(fighter), event + " pickup")
		for part in prop._parts:
			part.linear_velocity = v
			part.angular_velocity.z = _metric(SPINS[prop.kind], "axis_radps")
		prop.drop()
		_check(prop.available() and not fighter.held_prop and not prop.grip, event + " drop")
		for part in prop._parts:
			_check(part.linear_velocity == v, event + " inherited velocity")
			_near(part.angular_velocity.z, _metric(SPINS[prop.kind], "axis_radps"), .001, event + " tumble")
		prop.free()


func _fighter_hits() -> void:
	for item in ITEMS:
		for speed in [2.99, 3.0, 12.0]:
			_reset()
			var source := _actor(-5)
			var target := _actor(5)
			var prop := _throw(item, source, Vector3.ZERO, Vector2.RIGHT)
			var v: Vector3 = Vector3.RIGHT * speed
			prop._resolve(source.pelvis, Vector3.ZERO, v, 0)
			_check(source.health == 100 and not prop.is_queued_for_deletion(), item + " grace")
			prop._resolve(target.pelvis, Vector3.ZERO, v, 0)
			prop._resolve(target.bodies.Head, Vector3.ZERO, v, 0)
			_check(target.health == (90 if speed >= 3 else 100), item + " speed gate, one hit per pass")
			_check(prop.is_queued_for_deletion() == (item == "shuriken"), item + " star consumed")


func _live_hits() -> void:
	_reset()
	_solid(Vector3(0, -.25, 10), Vector3(40, .5, 40))
	var source := _actor(-6)
	var victims := []
	for i in ITEMS.size():
		victims.append(_actor(i * 4))
	await _ticks(hz / 2)
	for i in ITEMS.size():
		var start: Vector3 = victims[i].bodies.Torso.global_position + Vector3.LEFT * 2.5
		_throw(ITEMS[i], source, start, Vector2(1, .08))
	await _ticks(hz / 3)
	for i in ITEMS.size():
		_check(victims[i].health == 90, ITEMS[i] + " one live fighter hit")
	_check(source.health == 100, "thrower excluded")


func _managed_fish() -> void:
	_reset()
	var fish: WeaponProp = load("res://scenes/props/fish.tscn").instantiate()
	fish.mode_managed = true
	fish.freeze = true
	arena.add_child(fish)
	await physics_frame
	_check(not fish.available() and fish.collision_mask == WeaponProp.WORLD, "mode ownership")
	var aim := Vector3.RIGHT.rotated(Vector3.BACK, deg_to_rad(_metric("goal", "launch_angle_deg")))
	fish.freeze = false
	fish.linear_velocity = aim * data.classes.fish.code_mode_speed_mps
	fish.angular_velocity.z = -fish.linear_velocity.x
	await physics_frame
	_near(fish.linear_velocity.x, _metric("goal", "launch_vx_mps"), .01, "basket shot")
	_near(fish.angular_velocity.z, _metric("goal", "axis_radps"), .005, "basket spin")
	fish.freeze = true
	await physics_frame
	fish.freeze = false
	fish.linear_velocity = Vector3.LEFT * 3
	await physics_frame
	_near(fish.linear_velocity.x, -3, .001, "mode drop retains momentum")


func _surfaces() -> Dictionary:
	var trace := {}
	_reset()
	_solid(Vector3(0, -.25, 0), Vector3(80, .5, 100))
	var slides := []
	var loose := []
	var heights := {"fish": .14, "staff": .042, "crate": .35}
	for item in SLIDES:
		for side in [-1, 1]:
			var prop := _spawn(item, Vector3(0, heights[item], 3 * slides.size()))
			var initial := absf(_metric(SLIDES[item], "slide_a_vx_mps"))
			prop.linear_velocity.x = side * initial
			slides.append([prop, initial])
	for item in ITEMS:
		# Loose stars can settle. Thrown ones retire on impact.
		var prop := _spawn(item, Vector3(0, .54, -3 - loose.size() * 3))
		for part in prop._parts:
			part.linear_velocity.x = 1.5
		prop.angular_velocity.z = -2
		loose.append(prop)
	var pot := _spawn("clay_pot", Vector3(0, .275, 21))
	var incoming := _metric("rebound", "incoming_vy_mps")
	pot.linear_velocity.y = incoming
	var source := _actor(-30)
	var fragile := []
	for item in ["clay_pot", "crate", "shuriken"]:
		fragile.append(_throw(item, source, Vector3(0, 2, 25 + 3 * fragile.size()), Vector2.DOWN))
	var rebounds := 0
	var previous := incoming
	var apex := 0.0
	for tick in range(1, hz * 3 + 1):
		await physics_frame
		if is_instance_valid(pot):
			trace[tick] = _state(pot)
			var vertical := pot.linear_velocity.y
			if previous < 0 and vertical > .25:
				rebounds += 1
				if rebounds == 1:
					_near(vertical / -incoming, _metric("rebound", "vertical_ratio"), .045, "loose clay restitution")
				else:
					_check(vertical < apex, "diminishing bounce")
				apex = vertical
			previous = vertical
		if tick == roundi(data.classes.staff.settle_s * hz):
			for job in slides:
				if job[0].kind == &"staff":
					_near(job[0].linear_velocity.x, 0, .05, "staff stopped by measured plateau")
		if tick == hz / 6:
			for job in slides:
				var prop: WeaponProp = job[0]
				var decel: float = (job[1] - absf(prop.linear_velocity.x)) * hz / tick
				_near(decel, _metric(SLIDES[prop.kind], "slide_slowing_mps2"), .6, str(prop.kind) + " slide")
	for shot in fragile:
		_check(not is_instance_valid(shot), "floor fracture or projectile removal")
	_check(is_instance_valid(pot) and rebounds >= 2, "intact clay rebound sequence")
	loose.append(pot)
	for job in slides:
		loose.append(job[0])
	for prop in loose:
		_check(is_instance_valid(prop), "low drop survival")
		if is_instance_valid(prop):
			for part in prop._parts:
				_check(part.linear_velocity.length() < .05 and part.angular_velocity.length() < .1,
						"%s settle v=%s w=%s" % [prop.kind, part.linear_velocity, part.angular_velocity])
	return trace


func _state(body) -> Array:
	if not is_instance_valid(body):
		return []
	var snapshot := []
	for part in body._parts:
		snapshot.append([part.transform, part.linear_velocity, part.angular_velocity])
	return snapshot


func _walls() -> Dictionary:
	var trace := {}
	_reset()
	var source := _actor(-10)
	var jobs := []
	var soft_hits := []
	for side in [-1, 1]:
		var wall := _solid(Vector3(3 * side, 0, 20), Vector3(.25, 20, 50))
		# Low-speed wall impacts isolate the material from fracture.
		var pot := _spawn("clay_pot", Vector3(2.5 * side, 2, 39))
		pot.linear_velocity.x = side * 2
		soft_hits.append([pot, side])
		for item in ITEMS:
			var prop := _throw(item, source, Vector3(0, 2, jobs.size() * 3), Vector2.RIGHT * side)
			var hits := []
			prop.struck.connect(func(body, _point, speed):
				if body == wall:
					hits.append(speed))
			jobs.append([item, prop, side, hits])
	await _ticks(hz / 3)
	for job in soft_hits:
		_near(-job[0].linear_velocity.x * job[1] / 2, .45, .06, "intact wall restitution")
	for job in jobs:
		var item: String = job[0]
		trace[item + str(job[2])] = [job[3], _state(job[1])]
		_check(not job[3].is_empty(), item + " wall strike")
		if item in ["clay_pot", "crate", "shuriken"]:
			_check(not is_instance_valid(job[1]), item + " wall fracture or removal")
		else:
			var prop: WeaponProp = job[1]
			_check(prop.position.x * job[2] < 3 and prop.linear_velocity.x * job[2] < .5, item + " wall stopped")
			if item == "fish":
				_check(prop.linear_velocity.x * job[2] < 0, "fish wall rebound")
	return trace


func _pairs() -> Dictionary:
	var trace := {}
	_reset()
	var source := _actor(-6)
	var jobs := []
	for a in ITEMS:
		for b in ITEMS:
			var lane := Vector3(0, 0, 3 * jobs.size())
			var shot := _throw(a, source, lane, Vector2.RIGHT)
			var other := _spawn(b, lane + Vector3.RIGHT * 3.1)
			var contacts := []
			shot.struck.connect(func(body, _point, speed):
				if body is RigidBody3D:
					contacts.append(speed))
			other.struck.connect(func(body, _point, speed):
				if body is RigidBody3D:
					contacts.append(speed))
			jobs.append([a + " vs " + b, shot, other, contacts, a == "shuriken"])
	await _ticks(hz / 3)
	for job in jobs:
		trace[job[0]] = [job[3], _state(job[1]), _state(job[2])]
		_check(not job[3].is_empty(), job[0] + " contact")
		if job[4]:
			_check(not is_instance_valid(job[1]), job[0] + " consume projectile")
			# One-way layer 64 sees props. Their mask excludes projectiles.
			_near(job[2].linear_velocity.x, 0, .001, job[0] + " one-way contact")
		else:
			_check(not is_instance_valid(job[2]) or job[2].linear_velocity.x > .01, job[0] + " transfer or fracture")
	return trace


func _debris() -> Dictionary:
	_reset()
	var trace := {}
	var bursts := []
	_solid(Vector3(0, -.25, 0), Vector3(40, .5, 40))
	for item in ["clay_pot", "gold_pot", "crate"]:
		for side in [-1, 1]:
			var prop := _spawn(item, Vector3(0, 1, bursts.size() * 3))
			var threshold := 7.2 if item == "crate" else 3.6
			var incoming: Vector3 = Vector3.RIGHT * side * 18
			_check(not prop.shatter(threshold - .001), item + " below threshold")
			_check(prop.shatter(threshold, incoming), item + " at threshold")
			_check(not prop.shatter(threshold * 2), item + " duplicate suppressed")
			var burst := arena.get_child(-1)
			var bodies := burst.find_children("*", "RigidBody3D", false, false)
			_check(bodies.size() == 6, item + " shard count")
			for body in bodies:
				_check(body.collision_layer == 0 and body.collision_mask == 3 and body.continuous_cd,
						item + " passive world-only CCD")
			bursts.append(burst)
	for tick in range(hz + 1):
		if tick % (hz / 4) == 0:
			for i in bursts.size():
				var snapshot := []
				for piece in bursts[i].get_children():
					if piece is RigidBody3D:
						_check(piece.transform.is_finite() and piece.position.y > -.15, "finite shard above floor")
						snapshot.append([piece.transform, piece.linear_velocity, piece.angular_velocity])
				trace[Vector2i(i, tick)] = snapshot
		await physics_frame
	for burst in bursts:
		_check(is_instance_valid(burst), "debris persists past 1.0 s")
	await _ticks(hz * 11 / 10)
	for burst in bursts:
		_check(not is_instance_valid(burst), "retire debris at 2.0 s")
	return trace
