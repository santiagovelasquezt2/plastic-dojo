extends "res://tests/mo6_weapons_test.gd"
## Exercise live Jolt joints, including the handoff from held to loose.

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
	await _windmill(false)
	await _windmill(true)
	await _shelf(-5.98, -6.65)
	await _shelf(-5.82, -6.28)
	await _lever()
	await _direct_cast()
	await _aimed_staff()
	_weapon_effects()
	print("[MO6_WEAPONS2] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _windmill(turn: bool) -> void:
	var arena = MATCH.instantiate()
	arena.select_stage(preload("res://scenes/stages/windmill.tscn"))
	arena.stage.get_node("SpawnP1").position = Vector3(-2.08, 3.52, 0)
	arena.stage.get_node("SpawnP2").position = Vector3(.10, 3.48, 0)
	root.add_child(arena)
	var grips: Array[WeaponProp] = []
	var origins := []
	for f in arena.fighters:
		f.facing = 1 if turn and grips.size() == 1 else -1
		grips.append(_equip(f, "nunchaku"))
		origins.append(f.pelvis.global_position.x)
	var crests := [0., 0.]
	for i in 73 * step:
		for j in 2:
			var f: ActiveRagdollFighter = arena.fighters[j]
			if j == 1 and turn:
				f.set_move(-.08 if i / step == 19 else 0.)
			if j == 1 and i == 27 * step:
				f.swing_prop(Vector2.LEFT, true)
			if j == 0 and i in [14 * step, 55 * step]:
				f.swing_prop(Vector2.UP, true)
		await physics_frame
		await process_frame
		for j in 2:
			var item := grips[j]
			var f: ActiveRagdollFighter = arena.fighters[j]
			var chain: RigidBody3D = item.get_node("Chain")
			var free: RigidBody3D = item.get_node("FreeHandle")
			var pin := item.to_global(Vector3.RIGHT * .295)
			var eye := free.to_global(Vector3.RIGHT * .295)
			var cap := free.to_global(Vector3.LEFT * .295)
			var half: float = chain.get_node("Collision").shape.height * .5
			_check(half < .10 and half > .06, "short chain", half)
			_check(pin.distance_to(chain.to_global(Vector3.LEFT * half)) < .04, "first joint", i)
			_check(eye.distance_to(chain.to_global(Vector3.RIGHT * half)) < .04, "second joint", i)
			_check(cap.distance_to(item.global_position) < 1.10, "bounded extension", i)
			_check(f.health == 100 and f.held_prop == item, "clean flourish", i)
			var side := 1 if turn and j == 1 and i < 19 * step else -1
			_check(f.facing == side and f.grounded, "outward plant", i)
			_check(absf(f.pelvis.global_position.x - origins[j]) < .2, "stays over soles", i)
			if j == 1 and i >= 66 * step:
				_check(item.global_position.y > f.pelvis.global_position.y + .5, "overhead return", i)
			crests[j] = maxf(crests[j], cap.y - f.pelvis.global_position.y)
	for height in crests:
		_check(height > 1.15, "cap clears hat", height)
	arena.free()


func _shelf(right: float, left: float) -> void:
	for mirror in [false, true]:
		var arena = MATCH.instantiate()
		arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
		arena.stage.get_node("SpawnP1").position = Vector3(right, .86, 0)
		arena.stage.get_node("SpawnP2").position = Vector3(left, .86, 0)
		root.add_child(arena)
		var f: ActiveRagdollFighter = arena.fighters[0 if mirror else 1]
		var target: ActiveRagdollFighter = arena.fighters[1 if mirror else 0]
		var item := _equip(f, "fish")
		var origin := f.pelvis.global_position
		var hits := []
		f.combat_cue.connect(func(kind, at):
			if kind == &"hit":
				hits.append(at.y - target.pelvis.global_position.y))
		var high := 0.
		var lean := 0.
		var base := 0.
		for i in range(-9 * step, 54 * step):
			if i == 0:
				base = target.pelvis.global_position.y
				f.swing_prop(Vector2.UP, true)
			await physics_frame
			await process_frame
			var palm := _palm(f, "R" if mirror else "L")
			_check(item.holder == f and item.grip and f.held_prop == item, "fish retained", i)
			_check(item.global_position.distance_to(palm) < .10, "tail inside fist", i)
			_check(f.grounded and absf(f.pelvis.global_position.x - origin.x) < .24, "on rock", [i, mirror, right, f.pelvis.global_position.x, f.grounded])
			var nose := item.to_global(Vector3.RIGHT * .72)
			high = maxf(high, nose.y - f.bodies.Head.global_position.y)
			if i >= 44 * step:
				_check(target.bodies.Torso.rotation_degrees.z * f.facing > 25, "roll over far shoulder", i)
			if i >= 46 * step:
				var cheek := item.to_global(Vector3.RIGHT * .87)
				_check(cheek.y > f.pelvis.global_position.y - .70, "cheek clears shelf",
					[i, mirror, cheek.y - f.pelvis.global_position.y])
			lean = maxf(lean, f.facing * f.bodies.Torso.rotation_degrees.z)
			if i < 34 * step:
				_check(hits.is_empty() and target.health == 100, "no windup hit", i)
			elif i > 40 * step:
				_check(target.knocked_down and not target.grounded, "defender lifts", i)
				_check(hits.size() == 1 and target.health == 90, "single contact", i)
		_check(high > .45 and lean > 25, "overhead coil", [high, lean])
		_check(hits.size() == 1 and hits[0] > .15 and hits[0] < .72, "chest flash", hits)
		_check(target.pelvis.global_position.y > base + 3, "launch height", target.pelvis.position)
		_check(item.global_basis.x.y < -.8, "low follow-through")
		for i in 104 * step:
			await physics_frame
			_check(hits.size() == 1, "landing cannot retrigger spent stroke", i)
		arena.free()


func _lever() -> void:
	for downward in [false, true]:
		var arena = MATCH.instantiate()
		arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
		root.add_child(arena)
		var f: ActiveRagdollFighter = arena.fighters[0]
		var other: ActiveRagdollFighter = arena.fighters[1]
		var staff := _equip(f, "staff")
		var contacts := []
		f.combat_cue.connect(func(kind, point):
			if kind == &"hit":
				contacts.append(point))
		var total_roll := 0.
		var previous := 0.
		var front := 0.
		var back := 0.
		for i in 162 * step:
			f.set_move(1.0 if not downward and i < 30 * step and
				other.pelvis.global_position.x - f.pelvis.global_position.x > 1.45 else 0.)
			if not downward and i == 12 * step:
				f.swing_prop(Vector2.UP, true)
			if i == 102 * step:
				f.press(&"throw", Vector2(0, -1) if downward else Vector2(1, -.08))
			await physics_frame
			await process_frame
			var shape: CollisionShape3D = staff.get_node("Collision")
			var centre := shape.global_position
			_check(centre.distance_to(staff.get_node("Model").global_position) < .001, "shaft centre")
			_check(not staff.freeze and centre.is_finite(), "free lever")
			if i < 2 * step:
				continue
			if staff.holder:
				var span := _palm(f, "L").distance_to(_palm(f, "R"))
				_check(span > .34 and span < .86, "both fists spread", [i, span])
				for side in ["L", "R"]:
					var grip := shape.to_local(_palm(f, side))
					_check(Vector2(grip.x, grip.z).length() < .15, "palm on shaft", [i, grip])
				_check(centre.z - f.bodies.Head.global_position.z >= .24, "near-side clearance")
				if i > 80 * step and i < 102 * step:
					_check(span > .70 and span < .81, "middle third carry", span)
					_check(absf(centre.y - f.bodies.Torso.global_position.y) < .09, "sternum height")
				var delta := angle_difference(previous, staff.rotation.z)
				previous = staff.rotation.z
				total_roll += delta
				front = maxf(front, total_roll)
				if i > 102 * step:
					back = maxf(back, staff.rotation.z)
				_check(absf(delta) < .52, "continuous turn", delta)
				_check(other.pelvis.global_position.x - f.pelvis.global_position.x > 1.0, "leg clearance", i)
			else:
				_check(not staff.grip and f.held_prop == null, "empty hands")
				_check(absf(staff.global_position.z) < .001, "loose plane")
		if downward:
			_check(contacts.is_empty() and other.health == 100, "broadside drop misses distant fighter")
		else:
			_check(front > TAU + .65 and back > .14, "rotation and windup", [front, back])
			_check(contacts.size() == 2 and other.health == 80, "one blow plus rebound", contacts)
			_check(absf(staff.global_position.x - f.pelvis.global_position.x) > 1.38, "rear cap clears thrower")
		# On Glade the thrown staff can straddle the vertex between the 6.84 deg
		# ramp (x <= 2.55) and the 0.49 deg crest. Check flatness against the
		# supporting surface normals across the shaft's contact span.
		var col_node: Node3D = staff.get_node("Collision")
		var best_rel := INF
		var slopes := []
		for off in [-0.8, 0.0, 0.8]:
			var probe: Vector3 = col_node.to_global(Vector3.RIGHT * off)
			var hit := root.world_3d.direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(probe + Vector3.UP, probe + Vector3.DOWN * 2.0, 1))
			if not hit.is_empty():
				var a := atan2(-hit.normal.x, hit.normal.y)
				slopes.append(rad_to_deg(a))
				best_rel = minf(best_rel, absf(sin(staff.rotation.z - a)))
		_check(best_rel < .04 and absf(sin(staff.rotation.z)) < .16 and not staff.holder,
			"flat rest", [staff.rotation_degrees.z, slopes])
		arena.free()


func _direct_cast() -> void:
	var arena = MATCH.instantiate()
	root.add_child(arena)
	for f: ActiveRagdollFighter in arena.fighters:
		var item := _equip(f, "staff")
		item.swing(Vector2.from_angle(.7))
	for i in 24 * step:
		await physics_frame
	var shots := []
	for f: ActiveRagdollFighter in arena.fighters:
		var item := f.held_prop
		var start := item.global_position
		var centre: Vector3 = item.get_node("Collision").global_position
		var aim := Vector2(f.facing, .25)
		_check(item.throw_prop(aim), "direct cast")
		_check(item.global_position.distance_to(start) < .16, "pivot continuity")
		_check(item.get_node("Collision").global_position.distance_to(centre) < .32, "no shaft jump")
		shots.append([item, start.x, aim.normalized().x * item.throw_speed])
	for i in 4 * step:
		await physics_frame
	for shot in shots:
		var vx: float = (shot[0].global_position.x - shot[1]) * 15
		_check(absf(vx - shot[2]) < 1.5, "uninterrupted launch speed", vx)
	arena.free()


func _weapon_effects() -> void:
	var fx: CombatVFX = preload("res://scenes/vfx/combat_vfx.tscn").instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	var at := Vector3(-1.2, 1.4, 0)
	for cue in [&"weapon_hit", &"staff_break"]:
		if cue == &"weapon_hit":
			fx.trigger(&"hit", at)
		fx.trigger(cue, at)
		_check(fx._bursts.size() == 1 and fx._bursts[0].kind == cue, "single burst", cue)
		for i in (6 if cue == &"weapon_hit" else 34) * step:
			fx.advance(1.0 / hz)
			_check(fx.mesh.get_surface_count() == 1, "visible weapon burst", [cue, i])
			var bounds := fx.mesh.get_aabb()
			_check(bounds.is_finite() and bounds.size.x > .01, "finite burst", bounds)
			if cue == &"weapon_hit":
				var mat := fx.mesh.surface_get_material(0) as StandardMaterial3D
				_check(mat.no_depth_test, "flash clears overlapping hands")
				var flash_plane := at + Vector3.BACK * (.14 * CombatVFX.H)
				_check(bounds.size.x < 1.5 and bounds.get_center().distance_to(flash_plane) < .01,
					"flash stays on contact", bounds)
		fx.advance(1.0 / hz)
		_check(fx.mesh.get_surface_count() == 0, "burst ended", cue)
	for kind in ["staff", "nunchaku"]:
		var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		root.add_child(item)
		item.global_position = at
		var staff: bool = kind == "staff"
		var link: Node3D = item.get_node("Collision" if staff else "FreeHandle")
		# The physical pivot and the visual centre need not coincide.
		link.global_position = at + Vector3(.18, .35, 0)
		var cue := &"staff_trail" if staff else &"whip_trail"
		for i in 16 * step:
			var axis := Vector3.RIGHT.rotated(Vector3.BACK, i * .18 / step)
			for end in ([1, -1] if staff else [1]):
				var tip: Vector3 = link.global_position + axis * end * (1.32 if staff else .29)
				var prev := fx._bursts.size()
				fx.track(cue, tip, item if end == 1 else link)
				_check(fx._bursts.size() == prev + int(i > 0), "one echo per moving cap")
				if i > 0:
					var echo = fx._bursts.back()
					var inward := Vector2.from_angle(echo.angle)
					_check(inward.dot(Vector2(axis.x, axis.y)) * end < -.999, "echo follows shaft")
					_check(echo.end.distance_to(tip) < .001, "no detached streak")
			fx.advance(1.0 / hz)
		for i in 4 * step:
			fx.advance(1.0 / hz)
		_check(fx._tracked.is_empty() and fx.mesh.get_surface_count() == 0, "no stale trail", cue)
		item.free()
	fx.free()


func _aimed_staff() -> void:
	var arena = MATCH.instantiate()
	root.add_child(arena)
	for f: ActiveRagdollFighter in arena.fighters:
		_equip(f, "staff")
	var raised := [false, false]
	var lowered := [false, false]
	for i in 36 * step:
		for f: ActiveRagdollFighter in arena.fighters:
			var pitch := lerpf(76, -45, smoothstep(5, 18, float(i) / step))
			f.swing_prop(Vector2.from_angle(deg_to_rad(pitch)) * .65)
			f.set_move(-f.facing * .25 if i == 0 else .25 * f.facing)
		await physics_frame
		await process_frame
		for j in 2:
			var f: ActiveRagdollFighter = arena.fighters[j]
			var staff: WeaponProp = f.held_prop
			_check(not f._staff_turn and f._motion.clip != Motion.STAFF, "walk while aiming")
			_check(staff != null and staff.holder == f, "steering grip", i)
			var pitch := staff.rotation_degrees.z
			if i >= 6 * step and i < 10 * step:
				raised[j] = raised[j] or pitch > 60
			if i > 19 * step:
				lowered[j] = lowered[j] or pitch < -40
			if i >= 6 * step:
				var shape: CollisionShape3D = staff.get_node("Collision")
				var span := _palm(f, "L").distance_to(_palm(f, "R"))
				_check(span > .34 and span < .87, "steering hand span", [i, span])
				for side in ["L", "R"]:
					var local := shape.to_local(_palm(f, side))
					_check(Vector2(local.x, local.z).length() < .15, "steering wrist", [i, local])
				if absf(pitch) > 50:
					_check(shape.global_position.z - f.bodies.Head.global_position.z > .30, "brim clearance")
	for j in 2:
		_check(raised[j] and lowered[j], "lever reverses while walking", j)
	arena.free()
