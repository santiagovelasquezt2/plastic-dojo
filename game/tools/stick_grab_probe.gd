extends SceneTree
## Prints stick-driven hold, slam, whirl, throw and arm measurements.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
var lab: Node3D
var a: ActiveRagdollFighter
var b: ActiveRagdollFighter
var rs := Vector2.ZERO
var ls := Vector2.ZERO
var hz := 60

func _initialize() -> void: _run.call_deferred()

func box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)

func pair(side := 1) -> void:
	if lab: lab.free()
	rs = Vector2.ZERO
	ls = Vector2.ZERO
	lab = Node3D.new()
	root.add_child(lab)
	box(Vector3.DOWN * .5, Vector3(90, 1, 5))
	a = Fighter.new()
	b = Fighter.new()
	a.facing = side
	b.facing = -side
	b.position.x = .86 * side
	lab.add_child(a)
	lab.add_child(b)
	await go(.5)

func go(sec: float, each := Callable()) -> void:
	for i in roundi(sec * hz):
		a.set_sticks(ls, rs)
		await physics_frame
		if each: each.call(i)

func grab(side := 1) -> void:
	await pair(side)
	a.press(&"grab", Vector2(side, 0))
	await go(1.2)

func rel() -> Vector2:
	var c := (b.bodies.Head.global_position + b.pelvis.global_position) * .5 - a.pelvis.global_position
	return Vector2(c.x, c.y - .33)

func _run() -> void:
	hz = Engine.physics_ticks_per_second
	for side in [1, -1]:
		await grab(side)
		print("REST ", side, " ", a.carrying == b, " ", rel(), " torso ", a.bodies.Torso.rotation_degrees.z)
		for d in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(.7, .7), Vector2(0, -1), Vector2(.5, 0)]:
			rs = d
			await go(.6)
			print("HOLD ", d, " -> r=%.2f ang=%.0f " % [rel().length(), rad_to_deg(rel().angle())], "torso %.0f pelvisy %.2f x %.2f hold %s" % [a.bodies.Torso.rotation_degrees.z, a.pelvis.global_position.y, a.pelvis.global_position.x, a.carrying == b])
			var w := a.hand_position().distance_to(b.pelvis.global_position)
			print("   hand-belt %.2f" % w)
		rs = Vector2.ZERO
		await go(.8)
		print("BACK ", rel())
	await grab()
	var acc := [0.0, 0.0, Vector2.ZERO, 0.0]
	acc[2] = rel()
	await go(1.5, func(i):
		rs = Vector2.from_angle(PI / 2 - TAU * 2 * i / hz)
		var now := rel()
		acc[0] += acc[2].angle_to(now)
		if i > hz / 2: acc[1] = maxf(acc[1], absf(acc[2].angle_to(now)) * hz)
		acc[3] = maxf(acc[3], absf(a.pelvis.global_position.x))
		acc[2] = now)
	print("WHIRL revs %.2f peak %.1f drift %.2f grounded %s hold %s hp %d" % [acc[0] / TAU, acc[1], acc[3], a.grounded, a.carrying == b, b.health])
	a.press(&"punch", Vector2(1, .5))
	rs = Vector2(1, .5).normalized()
	var t := [0]
	for i in hz:
		a.set_sticks(ls, rs)
		await physics_frame
		if not a.carrying: break
		t[0] += 1
	await go(3.0 / hz)
	print("WHIRL THROW after %d ticks v=%s ang=%.0f" % [t[0], b._velocity(), rad_to_deg(atan2(b._velocity().y, b._velocity().x))])
	for from in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
		await grab()
		var cues := []
		a.combat_cue.connect(func(id, _p): cues.append(id))
		rs = from
		await go(.5)
		rs = Vector2(0, -1)
		var low := [9.0, 0.0]
		await go(1.5, func(_i):
			low[0] = minf(low[0], b.bodies.Head.global_position.y)
			low[1] = minf(low[1], b.bodies.Head.linear_velocity.y))
		print("SLAM from ", from, " hp ", b.health, " cues ", cues, " low %.2f vy %.1f hold %s esc %.2f rel %s torso %.0f" % [low[0], low[1], a.carrying == b, b._escape_meter, rel(), a.bodies.Torso.rotation_degrees.z])
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		await grab()
		rs = d
		await go(.5)
		a.press(&"punch", d)
		var n := [0]
		for i in hz:
			a.set_sticks(ls, rs)
			await physics_frame
			if not a.carrying: break
			n[0] += 1
		var v := b._velocity()
		print("THROW ", d, " ticks %d speed %.2f ang %.0f hp %d" % [n[0], v.length(), rad_to_deg(atan2(v.y, v.x)), b.health])
	await grab()
	a.press(&"jump")
	var top := [0.0]
	await go(1.0, func(i):
		rs = Vector2.from_angle(PI / 2 - TAU * 2 * i / hz)
		top[0] = maxf(top[0], a.pelvis.global_position.y))
	print("AIR WHIRL top %.2f x %.2f grounded %s" % [top[0], a.pelvis.global_position.x, a.grounded])
	await pair()
	b.position.x += 5
	for d in [Vector2(1, 0), Vector2(0, 1), Vector2(.7, -.7), Vector2(.4, 0), Vector2(-1, 0)]:
		rs = d
		await go(.5)
		var s := a._shoulder(7 if a.facing > 0 else 3)
		var h := a.hand_position() - s
		print("ARM ", d, " facing ", a.facing, " r=%.2f ang=%.0f torso %.0f pel %s" % [h.length(), rad_to_deg(atan2(h.y, h.x)), a.bodies.Torso.rotation_degrees.z, a.pelvis.global_position])
	print("DONE")
	quit()
