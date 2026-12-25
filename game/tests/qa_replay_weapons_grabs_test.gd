extends SceneTree
## Live Jolt replays. Durations are in 60 Hz ticks at either physics rate.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
var hz: int
var step: int
var lab: Node3D
var a: Fighter
var b: Fighter
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(42)
	await physics_frame
	for side in [-1, 1]:
		await _throw(side, false)
		await _throw(side, true)
		await _spin(side)
		await _staff(side)
		await _fish(side)
		await _projectile(side, "staff")
		await _projectile(side, "clay_pot")
		for kind in ["crate", "clay_pot", "gold_pot"]:
			await _carry(side, kind)
	lab.free()
	print("[QA_WEAPONS_GRABS] %s %d Hz assertions=%d failures=%d" %
		["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[QA_WEAPONS_GRABS] FAIL side=", a.facing, " ", label, " ", value)


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _box(at: Vector3, size: Vector3, layer := Fighter.WORLD) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


func _setup(side: int, opponent := false, gap := .86) -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(40, 1, 5))
	a = Fighter.new()
	a.facing = side
	lab.add_child(a)
	if opponent:
		b = Fighter.new()
		b.facing = -side
		b.position.x = gap * side
		lab.add_child(b)
	await _wait(30)


func _equip(kind: String) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	lab.add_child(item)
	_check(item.pickup(a), kind + " pickup")
	return item


func _throw(side: int, up: bool) -> void:
	await _setup(side, true)
	a.press(&"grab")
	await _wait(70)
	_check(a.carrying == b and b.held_by == a, "grab")
	var low := INF
	var high := -INF
	for i in 36 * step:
		await physics_frame
		var dy := b.bodies.Head.global_position.y - b.pelvis.global_position.y
		low = minf(low, dy)
		high = maxf(high, dy)
	_check(low >= .30 and high - low < .12, "steady diagonal hold", [low, high])
	if up:
		# Like Glade's upper deck, this sits between release and apex.
		_box(Vector3(side * 1.5, 3.8, 0), Vector3(4, .15, 4), Fighter.PLATFORM)
	else:
		_box(Vector3(a.pelvis.position.x + 2.6 * side, 4, 0), Vector3(.25, 10, 4))
	a.press(&"throw", Vector2(0, 1) if up else Vector2(side, 0))
	await _wait(20)
	await physics_frame
	_check(b._throw_flight and not b.held_by, "throw release")
	if up:
		var apex := -INF
		var peak_tick := 0
		var floor_tick := 0
		var gravity_error := 0.0
		for i in 110 * step:
			if b.pelvis.position.y > apex:
				apex = b.pelvis.position.y
				peak_tick = i
			if i > 0 and b.grounded and b._velocity().y < 0:
				floor_tick = i
				break
			if i > step:
				gravity_error = maxf(gravity_error, absf(b.pelvis.gravity_scale - Fighter.TOSS_GRAVITY / 20.0))
			await physics_frame
			if i == 3 * step:
				var v := b._velocity()
				# U 11706: 9.92 m/s up; the lean keeps the victim clear.
				_check(v.y > 8.8 and absf(v.x * side / v.y - Fighter.TOSS_LEAN) < .08, "toss launch", v)
		# U 11706–11754: the apex falls 0.80 s after the release (48 ticks at 60 Hz).
		_check(peak_tick >= 43 * step and peak_tick <= 53 * step, "toss apex", [peak_tick, apex])
		_check(gravity_error < .01 and b._ground_y < .1, "one fitted curvature and return to floor")
		_check(floor_tick - peak_tick >= peak_tick * .8, "toss descent", [peak_tick, floor_tick])
		_check((b.pelvis.position.x - a.pelvis.position.x) * side > .8, "toss clears thrower")
		var head_low := INF
		for i in 60 * step:
			await physics_frame
			head_low = minf(head_low, b.bodies.Head.global_position.y)
		_check(head_low > 0 and not b.knocked_down and b.bodies.Head.global_position.y > 1.0,
			"head stays above floor through get-up", head_low)
		return
	var incoming := b._velocity()
	for i in 30 * step:
		incoming = b._velocity()
		await physics_frame
		if b._wall_slammed:
			break
	var rebound := b._velocity()
	_check(b._wall_slammed and incoming.x * side > 0 and rebound.x * side < 0 and rebound.y > 8,
		"wall pop and reversal", [incoming, rebound])
	_check(absf(b.pelvis.gravity_scale - .62) < .02, "rebound gravity", b.pelvis.gravity_scale)
	await _wait(3)
	var restitution := -b._velocity().x / incoming.x
	_check(restitution >= .34 and restitution <= .45, "wall separation", restitution)
	await _wait(33)
	_check(not b.grounded and b.pelvis.position.y > a.bodies.Head.position.y, "rebound hang time")
	await _wait(30)
	_check((b.pelvis.position.x - a.pelvis.position.x) * side < 0, "rebound crosses thrower")


func _spin(side: int) -> void:
	await _setup(side)
	var item := _equip("nunchaku")
	var tip: RigidBody3D = item.get_node("FreeHandle")
	for part in item._parts:
		_check(part.angular_damp <= .10, "held damping", part.angular_damp)
	await _wait(18)
	a.swing_prop(Vector2.RIGHT * side)
	var peak := -INF
	var shoulder_clearance := INF
	for pass_index in 2:
		var angle := 0.0
		var orbit := 0.0
		var taut := 0
		for i in 30 * step:
			var before := item.rotation.z
			var offset := tip.global_position - item.global_position
			await physics_frame
			var after := tip.global_position - item.global_position
			angle += angle_difference(before, item.rotation.z)
			orbit += offset.signed_angle_to(after, Vector3.BACK)
			taut += int(after.length() >= .75)
			peak = maxf(peak, tip.global_position.y - a.bodies.Head.global_position.y)
			if pass_index == 0 and i >= 8 * step:
				var shoulder := a.bodies.Torso.to_global(Vector3(44 * side, 11, 0) * Fighter.PX)
				shoulder_clearance = minf(shoulder_clearance, item.global_position.y - shoulder.y)
		_check(absf(absf(angle) / PI - 3.5) < .5 and absf(orbit) > 2.5 * PI,
			"continuous spin (rev/s)", [angle / PI, orbit / PI])
		_check(taut >= 24 * step, "extended chain", taut)
	_check(peak > 0, "overhead pass", peak)
	_check(shoulder_clearance > 0, "raised WHIP wrist", shoulder_clearance)
	item.drop()
	for part in item._parts:
		_check(is_equal_approx(part.angular_damp, .35), "loose damping", part.angular_damp)


func _staff(side: int) -> void:
	await _setup(side)
	var item := _equip("staff")
	await _wait(24)
	var length: float = item.get_node("Collision").shape.height
	var arm := a.bodies.LowerArmL if side > 0 else a.bodies.LowerArmR
	for aim in [Vector2(0, 1), Vector2.RIGHT * side]:
		var palm := arm.to_global(Vector3.DOWN * 21 * Fighter.PX)
		var grip := .5 + side * item.to_local(palm).x / length
		_check(absf(grip - .42) < .025, "staff grip fraction", grip)
		a.swing_prop(aim)
		await _wait(18)


func _fish(side: int) -> void:
	await _setup(side, true, 1.02)
	var fish := _equip("fish")
	var hits: Array[int] = []
	fish.combat_cue.connect(func(cue, _at):
		if cue == &"hit":
			hits.append(b.health))
	await _wait(22)
	var start := a.pelvis.position
	a.swing_prop(Vector2.DOWN)
	await _wait(12)
	_check(a.bodies.Torso.rotation_degrees.z * side > 10 and b.health == 100,
		"fish loaded before contact", a.bodies.Torso.rotation_degrees.z)
	a.swing_prop(Vector2(side, -.3))
	var elapsed := 0
	while elapsed < 12 * step and b.health == 100:
		await physics_frame
		elapsed += 1
	var tick := 34.0 + float(elapsed) / step
	_check(tick >= 36 and tick <= 44 and hits == [90], "one confirmed fish hit", [tick, hits])
	_check(absf(a.pelvis.position.x - start.x) < .2, "planted fish swing")
	var contact := b.pelvis.position
	await _wait(6)
	_check(b._hit_state == Fighter.HitTier.LAUNCH and not b.grounded and b._motor_strength() <= .2,
		"limp fish launch", b._hit_state)
	await _wait(14)
	var travel := b.pelvis.position - contact
	_check(travel.x * side > 1 and travel.y >= 2 * Fighter.H and hits.size() == 1,
		"fish up and away", travel)
	fish.drop()
	_check(fish.collision_mask & Fighter.FIGHTER != 0, "loose fish collision restored")


func _projectile(side: int, kind: String) -> void:
	var staff := kind == "staff"
	await _setup(side, true, 4.8 if staff else 3.2)
	var item := _equip(kind)
	await _wait(32)
	a.press(&"throw", Vector2(side, .08))
	await _wait(8)
	_check(a.held_prop == item, kind + " windup")
	var elapsed := 0
	while elapsed < 22 * step and b.health == 100:
		await physics_frame
		elapsed += 1
	var flight := float(elapsed) / step
	# Smaller 0.78 clay pot radius (Review 89) adds ~0.5-1 tick over 3.2 m flight.
	_check(absf(flight - (11.5 if staff else 8.0)) <= 1, kind + " flight ticks", flight)
	# A staff only staggers. A clay pot takes the target off its feet (rAC 3801, 3904, 4019).
	_check(b.health == 90 and b.knocked_down != staff, kind + " hit", [b.health, b._hit_state])
	var contact := b.pelvis.position
	if staff:
		_check(item.linear_velocity.x * side < -3 and -item.angular_velocity.z * side > 8,
			"staff rebounds with spin", [item.linear_velocity, item.angular_velocity])
		await _wait(20)
		var shift := (b.pelvis.position.x - contact.x) * side
		_check(shift >= .6 and b.health == 90, "staff stagger travel", shift)
		return
	_check(not is_instance_valid(item) or item.shattered_already, "clay shatters")
	var ring := [false]
	b.combat_cue.connect(func(cue, _at): ring[0] = ring[0] or cue == &"recovery_ring")
	var after := 0
	var low := INF
	while after < 60 * step and not ring[0]:
		low = minf(low, b.bodies.Head.global_position.y)
		await physics_frame
		after += 1
	# Reference shows the green ring 30-36 F60 after the flash, read from every sixth frame.
	_check(ring[0] and after >= 25 * step and after <= 41 * step, "clay knockdown to ring", float(after) / step)
	# Ours travels 1.5 m. The reference distance is not measured, 2 m only guards against a runaway.
	var travel := (b.pelvis.position.x - contact.x) * side
	_check(low < .35 and travel > .1 and travel < 2, "laid out away from the thrower", [low, travel])
	await _wait(60)
	_check(b.grounded and not b.knocked_down and not b.in_hitstun() and b.health == 90, "clay target stands again")


func _carry(side: int, kind: String) -> void:
	await _setup(side)
	var item := _equip(kind)
	await _wait(30)
	var low := INF
	var high := -INF
	var front := INF
	var clearance := INF
	for i in 48 * step:
		if i == 24 * step:
			a.set_move(side)
		await physics_frame
		if not is_instance_valid(item) or a.held_prop != item:
			_check(false, kind + " retained")
			return
		var offset := item.global_position - a.pelvis.global_position
		low = minf(low, item.global_position.y / Fighter.H)
		high = maxf(high, item.global_position.y / Fighter.H)
		front = minf(front, offset.x * side)
		clearance = minf(clearance, a.bodies.Head.global_position.y - item.global_position.y)
	_check(low >= .35 and high <= .55 and front > .20 and clearance > .4,
		kind + " belly carry", [low, high, front, clearance])
	if kind == "crate":
		a.set_move(-side)
		await _wait(24)
		a.press(&"jump")
		await _wait(18)
		_check(not a.grounded and is_instance_valid(item) and a.held_prop == item
			and (item.global_position.x - a.pelvis.global_position.x) * a.facing > .2
			and absf(item.global_position.y - a.pelvis.global_position.y) < .2,
			"belly carry through turn and jump")
