extends SceneTree
## Live Jolt duels. Timings and measurement windows below use 60 Hz ticks.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Camera = preload("res://scripts/camera/arena_camera.gd")
const H := Fighter.H

var hz: int
var step: int
var checks := 0
var failures := 0
var lab: Node3D
var a: Fighter
var b: Fighter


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
	seed(804)
	await physics_frame
	await _finisher()
	for side in [-1, 1]:
		await _wall(side)
	await _firefly()
	await _slam()
	await _lightning()
	lab.free()
	print("[QA_COMBAT] %s %d Hz checks=%d failures=%d" % [
		"FAIL" if failures else "PASS", hz, checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[QA_COMBAT] FAIL ", hz, " Hz ", label, " ", detail)


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


func _fighter(x: float, facing: int) -> Fighter:
	var fighter := Fighter.new()
	fighter.position.x = x
	fighter.facing = facing
	lab.add_child(fighter)
	return fighter


func _setup(gap: float) -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(80, 1, 4))
	a = _fighter(0, 1)
	b = _fighter(gap, -1)


func _finisher() -> void:
	_setup(.86)
	var camera := Camera.new()
	lab.add_child(camera)
	camera.set_fighters([a, b])
	var ball := Node3D.new()
	ball.position = Vector3(2.2, .2, 0)
	lab.add_child(ball)
	camera.objectives.append(ball)
	await _wait(30)
	var size := H / (2 * camera.position.z * tan(deg_to_rad(camera.fov * .5)))
	_check(size >= .4 and size <= .45, "close duel height", size)
	var ball_uv := camera.unproject_position(ball.global_position) / root.get_visible_rect().size
	_check(Rect2(.05, .05, .9, .9).has_point(ball_uv), "loose ball in view", ball_uv)
	camera.objectives.clear()
	var start := Vector3.ZERO
	for i in 86 * step:
		var tick := i / step
		var gap := b.pelvis.global_position.x - a.pelvis.global_position.x
		a.set_move(1.0 if gap > .65 else 0.0, true)
		if i % step == 0 and tick in [0, 18, 38]:
			a.press(&"kick" if tick == 38 else &"punch", Vector2.RIGHT)
		start = b.pelvis.global_position
		await physics_frame
		if b.knocked_down:
			break
	a.set_move(0)
	_check(a.action == &"kick" and a._combo_id == &"PPK" and a._combo_step == 2 and b.health == 76 and b.knocked_down,
			"reference Side Kick (P-P-K) finisher", [a.action, a._combo_id, a._combo_step, b.health])
	if not b.knocked_down:
		return
	var peak := 0.0
	var travel := 0.0
	var framed := true
	var limp := true
	var rolled := false
	var landed := -1
	var recovered := -1
	for i in range(1, 106 * step):
		var delta := (b.pelvis.global_position - start) / H
		if i <= 40 * step:
			peak = maxf(peak, delta.y)
			travel = delta.x
			for fighter in [a, b]:
				for part: RigidBody3D in fighter.bodies.values():
					var uv := camera.unproject_position(part.global_position) / root.get_visible_rect().size
					framed = framed and uv.x > .04 and uv.x < .96 and uv.y > .14 and uv.y < .96
		if b.knocked_down and not b.grounded:
			limp = limp and b._motor_strength() >= .1 and b._motor_strength() <= .2
			rolled = rolled or b.bodies.Head.global_position.y < b.pelvis.global_position.y
		if landed < 0 and not b.knocked_down and b.grounded:
			landed = i
		if not b.in_hitstun():
			recovered = i
			break
		await physics_frame
	print("[QA_COMBAT] kick dx=%.2fH peak=%.2fH ground recovery=%.1f ticks" % [
			travel, peak, float(recovered - landed) / step])
	_check(travel >= 2.5 and peak >= .8 and peak <= 2 and travel >= 1.5 * peak, "launch arc", [travel, peak])
	_check(limp and rolled and is_equal_approx(b._motor_strength(), 1), "loose flight, rotation and restored motors")
	_check(landed > 0 and recovered - landed >= 30 * step and recovered - landed <= 40 * step,
			"ground recovery", [landed, recovered])
	_check(framed, "both fighters in view throughout launch")


func _wall(side: int) -> void:
	_setup(-10 * side)
	_box(Vector3(2.4 * side, 4, 0), Vector3(.4, 10, 3))
	await _wait(30)
	a.set_move(side, true)
	await _wait(8)
	a.press(&"jump")
	for i in 24 * step:
		await physics_frame
		if not a.grounded and a._wall_normal() == -side:
			break
	_check(not a.grounded and a._wall_normal() == -side, "approach wall", side)
	var contact := a.pelvis.global_position
	var sliding := true
	for i in 8 * step:
		await physics_frame
		var slide := a._velocity().y
		sliding = sliding and not a.grounded and slide <= 0 and slide >= -Fighter.WALL_SLIDE_SPEED - .05
	_check(sliding and a.pelvis.global_position.y < contact.y, "controlled slide", [contact, a.pelvis.global_position])
	var start := a.pelvis.global_position
	a.set_move(0)
	a.press(&"wall_jump")
	await physics_frame
	var v := a._velocity()
	_check(-side * v.x > v.y and v.y > 0, "sideways rebound", v)
	var peak := 0.0
	for i in 60 * step:
		a.press(&"wall_jump")
		await physics_frame
		peak = maxf(peak, a.pelvis.global_position.y - start.y)
		if a.grounded:
			break
	_check(peak < .5 * Fighter.HEIGHT and a.grounded and (start.x - a.pelvis.global_position.x) * side > 1,
			"bounded rebound and landing", [peak, a.pelvis.global_position])


func _firefly() -> void:
	_setup(1.2)
	var third := _fighter(2.1, -1)
	var bursts := []
	a.combat_cue.connect(func(kind, _point):
		if kind == &"firefly_burst":
			bursts.append(a.frame))
	await _wait(30)
	a.press(&"firefly", Vector2.RIGHT)
	for i in 26 * step:
		await physics_frame
		if bursts:
			break
	_check(b.health == 84 and a.action == &"firefly" and a.frame < 26, "early dash contact", a.frame)
	var start := a.pelvis.global_position.x
	var reached_third := false
	for i in 20 * step:
		if a.action != &"firefly":
			break
		reached_third = reached_third or a.sweep_fighters(a._tip(), a._tip(), .22).has(third)
		await physics_frame
	var travel := a.pelvis.global_position.x - start
	var travel_ticks := a.frame - float(bursts[0]) if bursts else 0.0
	print("[QA_COMBAT] Firefly follow=%.1f ticks dx=%.2f m" % [travel_ticks, travel])
	_check(travel_ticks >= 12 and travel_ticks <= 16 and travel > .55,
			"dash carries through contact", [travel_ticks, travel])
	_check(a.knocked_down and a.pelvis.gravity_scale > 0 and is_equal_approx(a._motor_strength(), .25),
			"gravity and loose tumble after dash")
	await _wait(100)
	_check(reached_third and bursts.size() == 1 and b.health == 84 and third.health == 100,
			"one victim per dash", [bursts.size(), b.health, third.health])
	_check(a.grounded and not a.in_hitstun(), "dash recovery")


func _slam() -> void:
	_setup(2)
	await _wait(30)
	a.chi = 1
	a.press(&"slam")
	await _wait(60)
	var start := b.pelvis.global_position
	var peak := 0.0
	var stagger := false
	var down := false
	for i in 36 * step:
		await physics_frame
		peak = maxf(peak, b.pelvis.global_position.y - start.y)
		stagger = stagger or b._hit_state in [Fighter.HitTier.LIGHT, Fighter.HitTier.HEAVY_STAGGER]
		down = down or b.knocked_down
	_check(a.chi == 0 and b.health == 90 and stagger and not down, "one-charge stagger", b.health)
	_check(peak < .35 and absf(b.pelvis.global_position.x - start.x) < .8, "planted slam reaction", peak)


func _lightning() -> void:
	_setup(8)
	await _wait(30)
	a.press(&"lightning_ball", Vector2(1, .6), true)
	await _wait(47)
	a.release_action()
	await _wait(7)
	_check(a._projectiles.size() == 1, "lightning released")
	await _wait(12)
	for hand in [a.bodies.LowerArmL, a.bodies.LowerArmR]:
		_check(hand.global_position.x > a.pelvis.global_position.x and hand.global_position.y < a.bodies.Head.global_position.y,
				"forward hand below crown", hand.global_position)
	_check(absf(a.bodies.Torso.rotation_degrees.z) < 15, "upright follow-through", a.bodies.Torso.rotation_degrees.z)
