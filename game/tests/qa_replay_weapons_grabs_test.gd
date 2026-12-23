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


func _setup(side: int, opponent := false) -> void:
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
		b.position.x = .86 * side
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
				gravity_error = maxf(gravity_error, absf(b.pelvis.gravity_scale - 1))
			await physics_frame
			if i == 3 * step:
				var v := b._velocity()
				_check(v.y > 10 and absf(v.x * side / v.y - .35) < .08, "toss launch", v)
		_check(peak_tick >= 30 * step and peak_tick <= 40 * step, "toss apex", [peak_tick, apex])
		_check(gravity_error < .01 and b._ground_y < .1, "symmetric gravity and return to floor")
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
