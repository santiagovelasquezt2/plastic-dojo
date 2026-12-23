extends SceneTree
## Live controls, physical grips and visible weapons, one fixed tick at a time.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const MELEE := ["staff", "nunchaku", "fish"]
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")

var checks := 0
var failures := 0
var hz: int
var step: int


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] expected --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(402)
	await physics_frame
	await _bindings()
	await _grips()
	await _turnaround()
	await _contact()
	await _slide()
	print("[MO6_WEAPONS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _equip(f: ActiveRagdollFighter, kind: String) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	f.get_parent().add_child(item)
	_check(item.pickup(f), kind + " pickup")
	return item


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _bindings() -> void:
	var pads := root.get_node("Pads")
	for id in 2:
		pads.simulate_connect(id, "Xbox Controller")
		pads.join(id, id)
	for solo in [false, true]:
		var arena = SOLO.instantiate() if solo else MATCH.instantiate()
		root.add_child(arena)
		if solo:
			arena.setup("glade")
		await physics_frame
		for i in arena.fighters.size():
			var f: ActiveRagdollFighter = arena.fighters[i]
			for kind in MELEE:
				for event in [_key(KEY_F if i == 0 else KEY_J), _key(KEY_G if i == 0 else KEY_K),
						_pad(JOY_BUTTON_X), _pad(JOY_BUTTON_Y)]:
					var item := _equip(f, kind)
					if solo:
						arena.control(arena.command(event), true)
					else:
						# Route the simulated pad through the normal event queue.
						event.device = i
						arena._unhandled_input(event)
						arena._drain_input()
					_check(f._weapon_clock == 0 and f._request == &"", kind + " light swing", event)
					_check(arena._stances[i].released, kind + " opening stance")
					for frame in 12 * step:
						await physics_frame
						_check(f.held_prop == item and item.holder == f and f.action != &"throw",
							kind + " retained through release window", frame)
					if solo:
						arena.control(arena.command(_key(KEY_V)), true)
					else:
						arena._press(i, &"heavy_punch", Vector2.RIGHT)
					_check(f._request == &"throw", kind + " heavy throw")
					# Exercise drop on the same attachment before the queued throw starts.
					if solo:
						arena.control(arena.command(_key(KEY_H)), true)
					else:
						arena._press(i, &"grab", Vector2.ZERO)
					await physics_frame
					_check(item.available() and not f.held_prop, kind + " grab drops")
					item.free()
			var star := _equip(f, "shuriken")
			_check(not f.has_melee_weapon(), "star remains throwable")
			if solo:
				arena.control(arena.command(_key(KEY_F)), true)
			else:
				arena._press(i, &"punch", Vector2.UP)
			for frame in 10 * step:
				await physics_frame
			_check(not f.held_prop and f.action == &"throw", "star release by punch")
			if is_instance_valid(star):
				star.free()
		arena.free()
	for id in 2:
		# Disconnect alone reserves the seat and pauses the next match.
		pads.leave(id)
		pads.simulate_disconnect(id)


func _palm(f: ActiveRagdollFighter, side: String) -> Vector3:
	var path := "Fighter%s/Pelvis/Torso/UpperArm%s/LowerArm%s" % [f.name, side, side]
	var arm := f.get_node(path) as Node3D
	return arm.to_global(arm.get_node("Hand" + side).position + Vector3.DOWN * .125)


func _grips() -> void:
	for kind in ["staff", "nunchaku", "fish", "shuriken"]:
		var arena = MATCH.instantiate()
		root.add_child(arena)
		for frame in 24 * step:
			await physics_frame
		var items: Array[WeaponProp] = []
		for f in arena.fighters:
			items.append(_equip(f, kind))
		var length := 54 if kind == "staff" else (40 if kind == "nunchaku" else 21)
		var high := [-INF, -INF]
		var low := [INF, INF]
		var peak := [-INF, -INF]
		var gap := [0., 0.]
		var guard := [0., 0.]
		var flex := 0.0
		var last_socket := [0., 0.]
		var trails := 0
		for tick in range(-30 * step, length * step):
			if tick == 0 and kind != "shuriken":
				for f in arena.fighters:
					f.swing_prop(Vector2(0, 1), true)
			await physics_frame
			# Physics_frame precedes visual sync. Sample both the shaft
			# and the palm after the match has applied shoulder yaw.
			await process_frame
			if tick < -12 * step:
				continue
			for burst in arena.vfx._bursts:
				if burst.kind in [&"staff_trail", &"whip_trail"]:
					_check(burst.origin.distance_to(burst.end) < .85, "short trail segment")
					trails += 1
			for i in 2:
				var item := items[i]
				var f: ActiveRagdollFighter = arena.fighters[i]
				var front := "L" if f.facing > 0 else "R"
				var palm := _palm(f, front)
				var pose: Transform3D = item.get_node("Collision").global_transform
				var height := item.global_position.y - f.pelvis.global_position.y
				_check(item.holder == f and item.grip and f.held_prop == item, kind + " pinned", tick)
				_check(not f.opening_guard and arena._stances[i]._weight == 0, kind + " live rig")
				_check(pose.origin.distance_to(item.get_node("Model").global_position) < .001,
					kind + " collider follows mesh")
				if tick < 0:
					guard[i] = height
				else:
					high[i] = maxf(high[i], height)
					low[i] = minf(low[i], height)
				if kind == "staff":
					if tick >= 0:
						_check(absf(item._grip_offset - last_socket[i]) < .051 / step, "smooth grip change")
					last_socket[i] = item._grip_offset
					for hand in [palm, _palm(f, "R" if front == "L" else "L")]:
						var local: Vector3 = pose.affine_inverse() * hand
						var distance := Vector2(local.x, local.z).length()
						gap[i] = maxf(gap[i], distance)
						_check(absf(local.y) < 1.36, "staff palm inside caps")
				else:
					gap[i] = maxf(gap[i], palm.distance_to(item.global_position))
				if kind == "nunchaku":
					var tip: RigidBody3D = item.get_node("FreeHandle")
					var cap := tip.to_global(Vector3.LEFT * .295)
					var join := tip.to_global(Vector3.RIGHT * .295)
					var pin := item.to_global(Vector3.RIGHT * .295)
					_check(absf(join.distance_to(pin) - .16) < .005, "constant link length", tick)
					peak[i] = maxf(peak[i], cap.y - f.pelvis.global_position.y)
					_check(cap.is_finite() and cap.distance_to(item.global_position) < 1.48, "free baton reach", tick)
				if kind == "fish":
					_check(absf(item._grip_offset - .285) < .001, "grip at tail")
					flex = maxf(flex, absf(item._bend))
		print(kind, " palm gaps (m) ", gap)
		if kind in ["staff", "nunchaku"]:
			_check(trails > 0, kind + " moving tips leave trails")
		for i in 2:
			_check(guard[i] < .42, kind + " guard below chin", guard[i])
			_check(gap[i] < .16, kind + " visible fist", gap[i])
			if kind in ["nunchaku", "fish"]:
				_check(high[i] - low[i] > .45, kind + " vertical travel", high[i] - low[i])
			if kind == "nunchaku":
				_check(peak[i] > .95, "cap clears crown", peak[i])
			if kind == "fish":
				_check(flex > .2 and flex < .86, "fish flex bounded", flex)
		if kind in ["staff", "shuriken"]:
			await physics_frame
			for f in arena.fighters:
				f.press(&"throw", Vector2(0, 1) if kind == "shuriken" else Vector2(f.facing, 0))
			for tick in 9 * step:
				await physics_frame
				for i in 2:
					var f: ActiveRagdollFighter = arena.fighters[i]
					_check(f._motion.clip == Motion.PROP_THROW, kind + " throw pose")
					_check(f._throw_take == (2 if kind == "staff" else 1), kind + " dedicated take")
					if tick < 8 * step:
						_check(f.held_prop == items[i], kind + " windup")
					else:
						_check(not f.held_prop and items[i]._thrown, kind + " release")
			for item in items:
				_check(item._grip_offset == 0 and not item.grip, kind + " restored loose pivot")
				if kind == "shuriken":
					_check(item.linear_velocity.y > 30, "upward release")
				else:
					_check(absf(item.rotation.z - roundf(item.rotation.z / PI) * PI) < .16, "shallow shaft pitch")
		arena.free()


func _turnaround() -> void:
	for kind in MELEE:
		var arena = MATCH.instantiate()
		root.add_child(arena)
		var initial := []
		for f in arena.fighters:
			initial.append(f.facing)
			_equip(f, kind)
		for tick in 65 * step:
			for i in 2:
				var f: ActiveRagdollFighter = arena.fighters[i]
				if tick == 20 * step:
					f.set_move(-f.facing)
				if tick == 37 * step:
					f.set_move(0)
				if tick == 45 * step:
					f.swing_prop(Vector2.UP, true)
				if tick > 39 * step:
					_check(f.facing == -initial[i], "reversed stride")
					_check(f.held_prop and f.held_prop.grip and f._right_arm_leads() == (initial[i] < 0),
						kind + " strike stays on pickup arm")
			await physics_frame
		arena.free()


func _contact() -> void:
	var arena = MATCH.instantiate()
	root.add_child(arena)
	var f: ActiveRagdollFighter = arena.fighters[0]
	var target: ActiveRagdollFighter = arena.fighters[1]
	var pole := _equip(f, "staff")
	f.swing_prop(Vector2(0, 1), true)
	for tick in 9 * step:
		await physics_frame
	var at := target.bodies.Torso.global_position + Vector3.UP * .075
	var elapsed := f._weapon_clock
	var hits := []
	f.combat_cue.connect(func(kind, point):
		if kind == &"hit":
			hits.append(point))
	for part in [target.bodies.Torso, target.bodies.Head]:
		pole._resolve(part, at, Vector3.LEFT * 7, 0)
	_check(hits == [at], "one gameplay hit at contact")
	_check(f._weapon_pause == 2 and target.health == 90, "one hit starts pause")
	var flashes := 0
	for burst in arena.vfx._bursts:
		if burst.kind == &"weapon_hit":
			flashes += 1
			_check(burst.origin == at, "flash follows contact")
		_check(burst.kind != &"hit", "no full-body fireball")
	_check(flashes == 1, "single flash")
	for tick in 2 * step:
		await physics_frame
		_check(f._weapon_clock == elapsed, "contact hold", tick)
	for tick in 6 * step:
		await physics_frame
	_check(f._weapon_clock > elapsed, "sweep resumes")
	for burst in arena.vfx._bursts:
		_check(burst.kind != &"weapon_hit", "puff retired")
	arena.free()


func _slide() -> void:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(50, .5, 4)
	floor_body.add_child(floor_shape)
	floor_body.position.y = -.25
	lab.add_child(floor_body)
	var pole: WeaponProp = preload("res://scenes/props/staff.tscn").instantiate()
	lab.add_child(pole)
	pole.position.y = 1.0
	pole.rotation.z = deg_to_rad(-18)
	pole.angular_velocity.z = -.84
	pole.linear_velocity = Vector3(13.47, -4.86, 0)
	for tick in 90 * step:
		await physics_frame
		_check(not pole.freeze and pole.position.y > 0, "unconstrained staff", tick)
	_check(absf(sin(pole.rotation.z)) < .08, "level settle", pole.rotation_degrees)
	_check(pole.position.x > 3 and pole.linear_velocity.length() < .1, "slide then rest", pole.position)
	lab.free()
