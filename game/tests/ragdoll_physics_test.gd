extends SceneTree

const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
const Camera = preload("res://scripts/camera/arena_camera.gd")
var rate: int
var arena: Node3D
var a: Fighter
var b: Fighter
var camera: Camera
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "backend")
	# --fixed-fps governs the frame clock, not the physics tick rate.
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = rate
		await physics_frame
		await _duel()
		await _combat()
		await _charged_ko()
		await _platform()
		arena.queue_free()
		await process_frame
	if failures:
		quit(1)
	else:
		print("[RAGDOLL_PHYSICS] PASS")
		quit()


func _setup(distance: float) -> void:
	if is_instance_valid(arena):
		arena.free()
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(100, 1, 5)
	collider.shape = shape
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	arena.add_child(floor_body)
	a = Scene.instantiate()
	b = Scene.instantiate()
	b.position.x = distance
	b.facing = -1
	arena.add_child(a)
	arena.add_child(b)
	camera = Camera.new()
	arena.add_child(camera)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[RAGDOLL_PHYSICS] FAIL ", rate, "Hz ", label)


func _duel() -> void:
	_setup(4.1 * Fighter.H)
	for i in range(2 * rate):
		await physics_frame
		for f: Fighter in [a, b]:
			for part in f.bodies.values():
				if not part.global_transform.is_finite() or absf(part.global_position.z) > 0.001 or part.linear_velocity.length() > 25:
					_check(false, "unstable " + str(part))
					return
			if f.bodies.Head.global_position.y < f.pelvis.global_position.y + 0.50:
				_check(false, "collapsed")
				return
	_check(a.grounded and b.grounded, "standing")
	_check(a.bodies.size() == 11 and a.find_children("*", "Generic6DOFJoint3D", false, false).size() == 10, "articulation")
	# Reference frames a pair of about 7 m at 9.5 m, 5.6 H (rACwTMDssIE 214.08 s:
	# 7.18 m at 9.53 m; 5bfIZyc1oE0 362.0-363 s: 6.97 m at 8.4-9.0 m). The value
	# here was 6.69 H: side padding that only the game had, never a reference shot.
	_check(absf(camera.position.z / Fighter.H - 5.6) < 0.2, "reference duel spawn zoom")
	_check(absf(camera.position.x - 2.05 * Fighter.H) < 0.08, "camera center")

	var start := a.pelvis.global_position.x
	a.set_move(1)
	await _frames(60)
	a.set_move(0)
	var walk := a.pelvis.global_position.x - start
	_check(walk > 3.5 and walk < 4.1, "walk")
	await _frames(30)
	# The lens now starts at the reference 5.6 H, so it is nearer than that after
	# the approach. The window keeps its width of 0.3 H.
	_check(camera.position.z / Fighter.H >= 5.25 and camera.position.z / Fighter.H < 5.55, "camera closes on approach")
	var floor_y := a.pelvis.global_position.y
	var peak := 0.0
	var apex := 0
	var landed := 0
	a.press(&"jump")
	for tick in range(1, rate * 2):
		await physics_frame
		var rise := a.pelvis.global_position.y - floor_y
		if rise > peak:
			peak = rise
			apex = tick
		if tick > rate / 3 and a.grounded:
			landed = tick
			break
	var t_peak := float(apex) / rate
	var t_land := float(landed) / rate
	# research/motion/jump_arc/study.md, qDT 2685–2754. Standing input
	# includes six load ticks. Compare floor-relative belt Y since the take
	# enters from a step. The T 2877 moving launch stays in the 1:1 suite.
	_check(absf(floor_y + peak - 4.25) <= 0.15, "jump height")
	_check(t_peak * 60 >= 33 and t_peak * 60 <= 38, "jump apex")
	_check(absf(t_land * 60 - 69) <= 2, "jump duration")
	print("[RAGDOLL_PHYSICS] %d Hz walk=%.3f m rise=%.3f m apex=%.3f s land=%.3f s" % [
		rate, walk, peak, t_peak, t_land])
	await _frames(30)

	# A missed swing cannot damage a distant opponent.
	a.press(&"punch")
	await _frames(24)
	_check(b.health == 100, "punch miss")
	a.set_move(1, true)
	for tick in range(rate):
		await physics_frame
		if b.pelvis.global_position.x - a.pelvis.global_position.x < 1.32:
			break
	_check(a.pelvis.linear_velocity.x > 5.5, "run")
	a.set_move(0)
	await _frames(28)
	var before := b.pelvis.global_position.x
	var retreat := 0.0
	var tipped := false
	var hit_frame := -1.0
	a.press(&"punch")
	for tick in range(rate):
		await physics_frame
		retreat = maxf(retreat, b.pelvis.global_position.x - before)
		if b.in_hitstun() and hit_frame < 0:
			hit_frame = 60.0 * tick / rate
		if b.bodies.Head.global_position.y < b.pelvis.global_position.y:
			tipped = true
	_check(hit_frame >= 5 and hit_frame < 13 and b.health == 94, "single punch in active frames")
	_check(retreat > 0.05 and retreat < 0.6 and not tipped, "standing jab recoil")
	_check(b.grounded and not b.knocked_down and b.bodies.Head.global_position.y > 1.3, "return to guard")
	_check(a.chi == 1 and is_equal_approx(a.taunt_charge, 0.30), "Chi earned on hit")


func _frames(count: int) -> void:
	for tick in range(count * rate / 60):
		await physics_frame


func _combat() -> void:
	_setup(0.86)
	await _frames(30)
	b.press(&"guard")
	a.press(&"punch")
	await _frames(24)
	_check(b.health == 100 and not b.knocked_down, "directional guard")
	b.release_action()
	await _frames(8)
	a.press(&"grab")
	await _frames(40)
	_check(a.carrying == b and b.held_by == a and b.pelvis.global_position.y > 1.25, "lift")
	a.press(&"throw")
	await _frames(20)
	_check(b.held_by == a, "swing before release")
	await _frames(3)
	_check(not a.carrying and not b.held_by and b.knocked_down and b.pelvis.linear_velocity.x > 6, "throw")

	for move in [&"heavy_punch", &"kick", &"heavy_kick"]:
		_setup(0.86)
		await _frames(24)
		a.press(move)
		await _frames(18)
		_check(b.knocked_down == (move != &"kick") and b.in_hitstun() and b.health < 100, move)
	for move in [&"firefly", &"lightning_ball", &"slam"]:
		_setup(2.0 if move == &"slam" else 3.7)
		await _frames(24)
		a.chi = 5
		a.press(move)
		await _frames(72)
		_check(b.health < 100 and a.chi == (3 if move == &"slam" else 4), move)
		if move == &"firefly":
			_check(a.pelvis.global_position.x > 2.0, "dash translates fighter")
		if move == &"lightning_ball":
			_check(absf(a.pelvis.global_position.x) < 0.25, "projectile separates")

	_setup(4.0)
	await _frames(24)
	a.health = 45
	a.chi = 7
	_check(a.chi == 5, "Chi cap")
	a.press(&"meditate", Vector2.ZERO, true)
	await _frames(62)
	_check(a.chi == 5 and a.health == 45, "meditation startup")
	await _frames(62)
	_check(a.chi == 3 and a.health == 85, "meditation pulses")
	await _frames(90)
	_check(a.chi == 2 and a.health == 100 and a.action == &"", "healing cap")
	a.chi = 0
	a.press(&"firefly")
	await _frames(12)
	_check(a.chi == 0 and a.action == &"", "insufficient Chi")


func _charged_ko() -> void:
	_setup(4)
	# Neutral nested rig with an off-center head pivot. A body transform
	# applied twice (once via the parent) will separate these landmarks.
	var rig := Node3D.new()
	var torso := Node3D.new()
	var head := Node3D.new()
	torso.name = "Torso"
	head.name = "Head"
	arena.add_child(rig)
	rig.add_child(torso)
	torso.add_child(head)
	torso.position.y = (420 - 230) * Fighter.PX
	head.position.y = (230 - 157) * Fighter.PX
	b.bind_visual_rig(rig)
	await _frames(30)
	a.chi = 5
	b.health = 10
	a.press(&"lightning_ball", Vector2.ZERO, true)
	await _frames(30)
	_check(a.chi == 3 and b.health == 10, "held ball charges before release")
	a.release_action()
	await _frames(25)
	_check(b.health == 0 and b.knocked_down, "knockout")
	await process_frame
	var pivot := b.bodies.Head.to_global(Vector3.DOWN * 36 * Fighter.PX)
	_check(head.global_position.distance_to(pivot) < 0.001, "nested visual attachment")
	# Hold both fighters for the flash and bounce, then settle on the survivor.
	await _frames(30)
	_check(camera.global_position.x > a.pelvis.global_position.x + 0.5, "camera retains KO")
	await _frames(75)
	_check(b.knocked_down and absf(camera.global_position.x - a.pelvis.global_position.x) < 0.1,
			"KO stays down and camera follows survivor")


func _platform() -> void:
	_setup(5)
	var deck := StaticBody3D.new()
	deck.collision_layer = Fighter.PLATFORM
	deck.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 0.15, 1)
	collider.shape = shape
	deck.add_child(collider)
	deck.position.y = 2.8
	arena.add_child(deck)
	await _frames(30)
	a.press(&"jump")
	await _frames(3)
	a.press(&"grab", Vector2(0, 1), true)
	await _frames(56)
	_check(is_instance_valid(a.grip) and a.pelvis.global_position.y < deck.position.y, "ledge grip")
	a.press(&"jump")
	await _frames(85)
	_check(not a.grip and a.grounded and a.pelvis.global_position.y > 3.5, "release and land")
	a.press(&"jump", Vector2(0, -1))
	await _frames(60)
	_check(a.grounded and a.pelvis.global_position.y < 0.9, "platform drop")
