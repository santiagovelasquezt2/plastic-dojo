extends SceneTree
## Jolt contact fixtures use calibrated tip paths against posed, articulated
## capsules. Live duels below exercise the controller and solver end to end.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const Tier = Fighter.HitTier
# Controller action, string index, string B, damage, projected reach, radius.
# Reach is a sample for placing the striking limb, never a maximum belt gap.
const ATTACKS := {
	"punch_light": [&"punch", 0, false, 6, 1.05, .145],
	"punch_heavy": [&"heavy_punch", 0, false, 12, .97, .145],
	"kick_light": [&"kick", 0, true, 8, .92, .145],
	"kick_heavy": [&"heavy_kick", 0, false, 14, .76, .145],
	"combo_jab": [&"punch", 0, false, 6, .83, .145],
	"combo_cross": [&"punch", 1, false, 6, 1.00, .145],
	"combo_launcher": [&"punch", 2, false, 12, .73, .145],
	"combo_lob_kick": [&"kick", 1, false, 12, .81, .145],
	"combo_side_kick": [&"kick", 2, false, 12, .81, .145],
	"combo_B1": [&"kick", 0, true, 8, .88, .145],
	"combo_plastic_fist": [&"punch", 1, true, 12, 1.00, .145],
	"combo_KK": [&"kick", 1, true, 8, .88, .145],
	"combo_plastic_ram": [&"punch", 2, true, 14, .83, .145],
	"combo_back_kick": [&"kick", 2, true, 12, .81, .145],
	"aerial_punch": [&"punch", 0, false, 6, .63, .145],
	"aerial_kick": [&"kick", 0, true, 8, .76, .145],
	"dive": [&"dive", 0, false, 12, .45, .145],
	"firefly": [&"firefly", 0, false, 16, 1.06, .22],
	"lightning_ball": [&"lightning_ball", 0, false, 16, .89, .187],
	"chi_slam": [&"slam", 0, false, 10, 2.79, .25],
	"charged_slam": [&"slam", 0, false, 20, 2.79, .25],
	"swing_staff": [&"staff", 0, false, 10, 1.21, .042],
	"swing_nunchaku": [&"nunchaku", 0, false, 10, .83, .041],
	"swing_fish": [&"fish", 0, false, 10, .45, .14],
}
# Radius and total height in bind-space pixels.
const PARTS := [[16,41], [26,69], [29,72], [10,40], [16,85], [14,64], [14,107],
	[10,40], [16,85], [14,64], [14,107]]
const POSES := {
	"standing": [Motion.IDLE, 0, .86],
	"crouched": [Motion.CARRY, 9, .49],
	"airborne": [Motion.AERIAL, 14, 1.35],
	"knocked_down": [Motion.FLOP, 29, .17],
}

var hz: int
var step: int
var dt: float
var checks := 0
var failures := 0
var cases := 0
var lab: Node3D
var a: Fighter
var b: Fighter


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[PHASE_D_COMBAT] FAIL ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	dt = 1.0 / hz
	seed(804)
	await physics_frame
	_capsules()
	_guard_angles()
	_contacts()
	_windows()
	_combos()
	await _staff()
	await _holds()
	await _floor_contact()
	await _throws()
	lab.free()
	print("[PHASE_D_COMBAT] contact scenarios=", cases)
	print("[PHASE_D_COMBAT] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(0 if failures == 0 else 1)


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


func _pair(side := 1, gap := .83, live := false) -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	if live:
		_box(Vector3.DOWN * .5, Vector3(90, 1, 5))
	a = Fighter.new()
	b = Fighter.new()
	a.facing = side
	b.facing = -side
	b.position.x = gap * side
	for fighter in [a, b]:
		lab.add_child(fighter)
		fighter.set_physics_process(live)
		fighter.grounded = true


func _capsules() -> void:
	_pair()
	_check(b._parts.size() == 11, "articulated body count")
	for i in PARTS.size():
		var part := b._parts[i]
		var shape: CapsuleShape3D = part.get_child(0).shape
		var radius: float = PARTS[i][0] * 1.70 / 335
		var height: float = PARTS[i][1] * 1.70 / 335
		_check(is_equal_approx(shape.radius, radius) and is_equal_approx(shape.height, height), part.name)
		# Separate parts to isolate the end cap and the cylindrical flank.
		part.global_position = Vector3(i * 4, 4, 0)
		part.force_update_transform()
		for sweep in [.145, .187, .22, .25]:
			for axis in [Vector3.UP, Vector3.RIGHT]:
				for delta in [-.004, .004]:
					var extent: float = height / 2 if axis == Vector3.UP else radius
					var point: Vector3 = part.global_position + axis * (extent + sweep + delta)
					var contacts := a.sweep_fighters(point, point, sweep)
					_check(contacts.has(b) == (delta < 0), "capsule graze", [part.name, sweep, axis, delta])


func _guard_angles() -> void:
	for side in [-1, 1]:
		_pair(side)
		# The shooter moved past the target while the ball was in flight.
		a.pelvis.position.x = side * 2
		for age in [5, 7]:
			b.action = &"guard"
			b._hold = true
			b.frame = 3
			b._guard_age = age
			b._direction = Vector3.LEFT * side
			var ball := Fighter.LightningBall.new(b.pelvis.global_position, Vector3.RIGHT * side, 1)
			_check(absf(ball.velocity.length() - 16.43) < .001, "lightning speed")
			a._projectiles.append(ball)
			a._update_balls(dt)
			_check(b.health == 100 and a._projectiles.is_empty(), "guard along flight")
			if age == 5:
				_check(b._projectiles.has(ball) and ball.velocity.x * side < 0, "reflect and transfer")
			else:
				_check(b._guard_hp == 14 and not b._projectiles.has(ball), "late projectile guard")
		_pair(side)
		for age in [2.5, 3., 3.5, 5.5, 6., 6.5, 7.]:
			for dot in [-1., 0., .349, .35, .351, .9, 1.]:
				for sign_y in [-1, 1]:
					a._interrupt()
					b._interrupt()
					b.action = &"guard"
					b._hold = true
					b.frame = minf(age, 3)
					b._guard_age = age
					b._guard_hp = 30
					b.health = 100
					b._direction = Vector3(-side * dot, sign_y * sqrt(1 - dot * dot), 0)
					var guarded: bool = age >= 3 and dot > .35
					var parry: bool = guarded and age <= 6
					var landed := b.receive_hit(a, 6, Vector3.RIGHT * side)
					_check(landed != guarded and b.health == (100 if guarded else 94), "guard cone", [dot, age])
					_check(a.in_hitstun() == parry, "parry counter", [dot, age])
					_check(b._guard_hp == (24 if guarded and not parry else 30), "guard cost", [dot, age])


func _pose_target(profile: String) -> void:
	var data: Array = POSES[profile]
	var angles := b._oriented(Motion.sample(data[0], data[1]).targets())
	for i in b._parts.size():
		var part := b._parts[i]
		part.rotation.z = angles[i]
		part.global_position = Vector3(0, data[2], 0)
		var parent := b._parents[i]
		if parent >= 0:
			var joint := b._parts[parent].to_global(b._anchors[i] - b._rest[parent])
			part.global_position = joint + part.basis * (b._rest[i] - b._anchors[i])
		part.force_update_transform()


# Independent segment-distance oracle for the union of all hurt capsules.
func _clearance(start: Vector3, end: Vector3, radius: float) -> float:
	var best := INF
	for i in b._parts.size():
		var part := b._parts[i]
		var r: float = PARTS[i][0] * 1.70 / 335
		var axis: Vector3 = part.basis.y * (PARTS[i][1] * 0.85 / 335 - r)
		var points := Geometry3D.get_closest_points_between_segments(start, end,
			part.global_position - axis, part.global_position + axis)
		best = minf(best, points[0].distance_to(points[1]) - r - radius)
	return best


func _contacts() -> void:
	for label: String in ATTACKS:
		var spec: Array = ATTACKS[label]
		var landed := 0
		var missed := 0
		for side in [-1, 1]:
			for profile: String in POSES:
				_pair(side, 0)
				_pose_target(profile)
				var prop: WeaponProp
				if label.begins_with("swing"):
					prop = load("res://scenes/props/%s.tscn" % spec[0]).instantiate()
					lab.add_child(prop)
					_check(prop.pickup(a), "weapon grip", label)
					a.swing_prop(Vector2(side, -.5))
					prop._swinging = true
				for gap in [.4, .65, .8, 1., 1.2, 1.5, 2., 2.5, 2.79, 3.4]:
					for depth in [0., .14, .4]:
						for height in [.22, .85, 1.42]:
							var origin := Vector3(-gap * side, height, depth)
							var forward: Vector3 = Vector3.RIGHT * side
							var end: Vector3 = origin + forward * spec[4]
							var start: Vector3 = end - forward * .29
							if prop:
								var length: float = prop.get_node("Collision").shape.height
								start = end - forward * (length - 2 * spec[5])
							elif spec[0] == &"slam":
								start = Vector3(origin.x, .17, depth)
								end = start + forward * 2.79
							elif label == "lightning_ball":
								start = end
								end = start + forward * 16.43 * dt + Vector3.DOWN * 8.9 * dt * dt
							var clearance := _clearance(start, end, spec[5])
							# Avoid using ambiguous solver contacts as the damage oracle.
							if absf(clearance) < .002:
								continue
							for defense in ["open", "parry", "block", "rear"]:
								_case(label, profile, origin, side, start, end, defense, clearance, prop)
							if clearance < 0:
								landed += 1
							else:
								missed += 1
		_check(landed > 0 and missed > 0, "positive and negative controls", label)
	_check(cases > 54000, "contact coverage", cases)


func _case(label: String, profile: String, origin: Vector3, side: int, start: Vector3,
		end: Vector3, defense: String, clearance: float, prop: WeaponProp) -> void:
	cases += 1
	var spec: Array = ATTACKS[label]
	var forward: Vector3 = Vector3.RIGHT * side
	if prop:
		a._clear_motion()
		prop._swinging = true
	else:
		a._interrupt()
	a._projectiles.clear()
	a._hit.clear()
	a.facing = side
	a.pelvis.global_position = Vector3(origin.x, b.pelvis.global_position.y, origin.z)
	a._direction = forward
	a.action = spec[0]
	a._combo_step = spec[1]
	a._combo_extended = spec[2]
	var combo_ids := {
		"combo_jab": &"P",
		"combo_cross": &"PP",
		"combo_launcher": &"PPP",
		"combo_lob_kick": &"PK",
		"combo_side_kick": &"PPK",
		"combo_B1": &"K",
		"combo_plastic_fist": &"KP",
		"combo_KK": &"KK",
		"combo_plastic_ram": &"KKP",
		"combo_back_kick": &"KKK",
	}
	a._combo_id = combo_ids.get(label, &"")
	a._jumping = label.begins_with("aerial")
	a.grounded = not a._jumping and label != "dive"
	a._charges = 2 if label == "charged_slam" else 1
	b._interrupt()
	b._projectiles.clear()
	b.facing = -side
	b.knocked_down = profile == "knocked_down"
	b.grounded = profile != "airborne"
	b.health = 100
	b._guard_hp = 30
	if defense != "open":
		b.action = &"guard"
		b._guard_age = 7 if defense == "block" else 5
		b._hold = true
		b.frame = 3
		b._direction = forward if defense == "rear" else -forward
	if prop:
		prop._struck.clear()
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = prop.get_node("Collision").shape
		query.collision_mask = Fighter.FIGHTER
		query.transform = Transform3D(Basis(Vector3.BACK, PI / 2), (start + end) / 2)
		for hit in root.world_3d.direct_space_state.intersect_shape(query, 64):
			if hit.collider.get_parent() == b:
				prop._resolve(hit.collider, hit.collider.global_position, forward * 9, 0)
				prop._resolve(hit.collider, hit.collider.global_position, forward * 9, 0)
	elif label == "lightning_ball":
		a._projectiles.append(Fighter.LightningBall.new(start, forward, 1))
		a._update_balls(dt)
	elif spec[0] == &"slam":
		a._ground_y = 0
		a._wave(1)
		a._wave(1)
	else:
		var offset := 52 if a.action.ends_with("kick") else 21
		if a._jumping:
			offset = 40
		a._limb().rotation.z = 0
		a._limb().global_position = end + Vector3.UP * offset * 1.7 / 335
		a._previous_tip = start
		a._contact()
		if a.action != &"":
			a._contact()
	var touched := clearance < 0
	var damage: int = spec[3] if touched and defense in ["open", "rear"] else 0
	var parried := not b._projectiles.is_empty() if label == "lightning_ball" else a.in_hitstun()
	var detail := [profile, side, origin, defense, clearance, b.health]
	_check(b.health == 100 - damage, label + " damage once", detail)
	_check(parried == (touched and defense == "parry"), label + " parry", detail)
	_check(b._guard_hp == (30 - spec[3] if touched and defense == "block" else 30), label + " guard", detail)
	if damage and not prop:
		var expected := Tier.LIGHT
		if label in ["firefly", "charged_slam"] or (label == "lightning_ball" and profile != "airborne"):
			expected = Tier.SWEEP_KNOCKDOWN
		elif profile == "airborne" or spec[3] >= 12:
			expected = Tier.LAUNCH
		elif spec[1] > 0:
			expected = Tier.HEAVY_STAGGER
		_check(b._hit_state == expected, label + " reaction", detail)


func _windows() -> void:
	# Drive the real startup and recovery clocks independently of the
	# contact matrix. A distant opponent leaves even Firefly uninterrupted.
	var windows := {
		"punch_light": Vector3i(5, 8, 11), "punch_heavy": Vector3i(6, 6, 16),
		"kick_light": Vector3i(7, 4, 11), "kick_heavy": Vector3i(4, 5, 11),
		"flying_kick": Vector3i(25, 5, 16), "dive": Vector3i(38, 18, 25),
		"aerial_punch": Vector3i(5, 8, 11), "aerial_kick": Vector3i(7, 4, 11),
		"firefly": Vector3i(4, 22, 12), "chi_slam": Vector3i(60, 12, 12),
		"lightning_ball": Vector3i(24, 1, 20),
	}
	for side in [-1, 1]:
		for label: String in windows:
			_pair(side, 8)
			var flying := label == "flying_kick"
			var air := label.begins_with("aerial") or label == "dive"
			var window: Vector3i = windows[label]
			a.grounded = not air
			a._jumping = air
			a._aim = Vector3(side, 1 if flying else 0, 0).normalized()
			a._start(&"heavy_kick" if flying else ATTACKS[label][0], dt)
			_check(a.action != &"" and a._window() == window, label + " window")
			_check((a._air_take >= 0) == air and a._flying == flying, label + " air branch")
			var length := (window.x + window.y + window.z) * step
			for tick in length:
				# The flying branch holds frame 33 until landing, then resumes at 35.
				if flying and tick >= 35 * step:
					a.grounded = true
				if a.action == &"":
					_check(false, label + " premature exit", tick)
					break
				a._advance(dt)
				_check(a._phase_started == (tick >= window.x * step), label + " first active", tick)
				_check(a.action.is_empty() == (tick == length - 1), label + " end", tick)
				if label == "lightning_ball":
					_check(a._projectiles.size() == int(tick >= 24 * step), "one projectile", tick)
			_check(b.health == 100, label + " range exclusion")


func _combos() -> void:
	# Keep both fighters stationary and the tips in contact for every substep
	# so misses cannot hide a cancel or an extra active frame. Test all 6 reference
	# CB-1 strings with one timed press inside each link's pre-window (CB-3).
	var strings := [
		{chain = [&"punch", &"punch", &"punch"], onsets = [5, 24, 46], durations = [8, 8, 8], finisher_id = &"PPP", dmg = 12},
		{chain = [&"punch", &"punch", &"kick"], onsets = [5, 24, 45], durations = [8, 8, 10], finisher_id = &"PPK", dmg = 12},
		{chain = [&"punch", &"kick"], onsets = [5, 20], durations = [8, 8], finisher_id = &"PK", dmg = 12},
		{chain = [&"kick", &"punch"], onsets = [7, 24], durations = [4, 8], finisher_id = &"KP", dmg = 12},
		{chain = [&"kick", &"kick", &"punch"], onsets = [7, 25, 45], durations = [4, 10, 9], finisher_id = &"KKP", dmg = 14},
		{chain = [&"kick", &"kick", &"kick"], onsets = [7, 25, 43], durations = [4, 10, 10], finisher_id = &"KKK", dmg = 12},
	]
	for side in [-1, 1]:
		for s in strings:
			_pair(side)
			var chain: Array = s.chain
			var onsets: Array = s.onsets
			var durations: Array = s.durations
			a._start(chain[0], dt)
			var hits := []
			var sent_for := -1
			for tick in (onsets.back() + durations.back() + 1) * step:
				var link := a._combo_step
				if link + 1 < chain.size() and sent_for != link:
					var node := a._combo_node()
					var edge := node.edge_for(chain[link + 1]) if node else null
					if edge != null and a.frame >= edge.link_end - 3.0:
						a.press(chain[link + 1])
						sent_for = link
				a._limb().global_position += b.pelvis.global_position - a._tip()
				a._previous_tip = a._tip()
				var hp := b.health
				a._advance(dt)
				if hp != b.health:
					hits.append(tick)
				if link == chain.size() - 1:
					_check(a._combo_id == s.finisher_id, "finisher id " + str(s.finisher_id), a._combo_id)
					_check(a._phase_started == (tick >= onsets.back() * step), "finisher startup", tick)
					# Remove the per-target lock for a fresh collision at each boundary.
					if tick >= onsets.back() * step - 1:
						a._hit.clear()
						var active: bool = tick >= onsets.back() * step and tick < (onsets.back() + durations.back()) * step
						_check((hp - b.health) == (s.dmg if active else 0), "finisher active interval", tick)
						b.health = 100
			_check(hits.slice(0, chain.size()) == onsets.map(func(t): return t * step), "buffered onsets " + str(s.finisher_id), hits)


func _staff() -> void:
	for side in [-1, 1]:
		_pair(side, 1.2)
		var shaft: WeaponProp = preload("res://scenes/props/staff.tscn").instantiate()
		lab.add_child(shaft)
		_check(shaft.pickup(a), "staff offset grip")
		shaft._swinging = true
		shaft.linear_velocity = Vector3.RIGHT * side * 9
		shaft.position = Vector3(0, .22, .14)
		b.facing = -side
		a._staff_sweep(shaft)
		a._staff_sweep(shaft)
		_check(b.health == 90 and b._hit_state == Tier.SWEEP_KNOCKDOWN, "low pass at hand depth")
		for part in [&"ShinL", &"ShinR", &"Torso"]:
			for thrown in [false, true]:
				_pair(side, 1.2)
				var prop: WeaponProp = preload("res://scenes/props/staff.tscn").instantiate()
				lab.add_child(prop)
				_check(prop.pickup(a), "staff pickup")
				if thrown:
					prop.throw_prop(Vector2(side, -.2))
				else:
					prop._swinging = true
				var limb := b.bodies[part]
				prop._resolve(limb, limb.global_position, Vector3.RIGHT * side * 2.99, 0)
				_check(b.health == 100, "staff minimum speed")
				prop._resolve(limb, limb.global_position, Vector3.RIGHT * side * 9, 0)
				prop._resolve(limb, limb.global_position, Vector3.RIGHT * side * 9, 0)
				var low: bool = part != &"Torso"
				_check(b.health == 90 and b.knocked_down == low, "staff tier and dedup", part)
				_check(b._hit_state == (Tier.SWEEP_KNOCKDOWN if low else Tier.HEAVY_STAGGER), "staff part", part)
				await physics_frame
				_check(absf(b._velocity().x * side - (8.66 if low else 3.5)) < .01, "staff horizontal", b._velocity())


func _holds() -> void:
	for side in [-1, 1]:
		_pair(side, 1.8, true)
		await _wait(30)
		a.press(&"grab")
		await _wait(23)
		_check(not a.carrying and not b.held_by, "distant grab misses")
		_pair(side, .83, true)
		await _wait(30)
		a.press(&"grab")
		await _wait(12)
		_check(not b.held_by, "no early latch")
		await physics_frame
		_check(a.carrying == b and b.held_by == a, "two-hand latch")
		var start_x := 0.
		var stop_x := 0.
		for tick in 550 * step:
			if tick == 70 * step:
				a.set_move(side, true)
			if tick == 82 * step:
				start_x = a.pelvis.global_position.x
			if tick == 142 * step:
				var travel: float = (a.pelvis.global_position.x - start_x) * side
				_check(absf(travel - 3.84) < .28, "carry metres per second", travel)
				a.set_move(0)
			if tick == 200 * step:
				stop_x = a.pelvis.global_position.x
			await physics_frame
			_check(a.carrying == b and b.held_by == a and b._escape_meter == 0, "sustained hold", tick)
			if tick >= 60 * step:
				_check(b.pelvis.global_position.y > 1.0 and b.bodies.Head.global_position.y > 1.0, "load supported", tick)
		_check(absf(a.pelvis.global_position.x - stop_x) < .3, "stationary hold", a.pelvis.position)
		var effects: Array[StringName] = []
		a.combat_cue.connect(func(id, _pos): effects.append(id))
		a.press(&"kick")
		var lowest := INF
		for tick in 30 * step:
			await physics_frame
			lowest = minf(lowest, b.bodies.Head.global_position.y)
			_check(b.held_by == a and a.carrying == b, "retained sweep")
		_check(effects.count(&"hit") == 1 and a.chi == 1, "one held impact", [effects, lowest])
		await _wait(30)
		for reversal in 3:
			b.set_move(-1 if reversal % 2 else 1)
		b.press(&"kick")
		await physics_frame
		_check(b.held_by == a and b._escape_meter == .75, "partial struggle")
		b.press(&"punch")
		await physics_frame
		_check(not b.held_by and not a.carrying and b._velocity().y > 3.5 and b._velocity().x * side > 3,
			"escape launch", b._velocity())
		_pair(side, .83, true)
		await _wait(30)
		a.press(&"grab")
		await _wait(13)
		a.press(&"punch", Vector2(side, .77))
		await _wait(23)
		_check(b.held_by == a, "buffered throw windup")
		await physics_frame
		_check(not b.held_by and b.health == 86, "24 tick quick release", [a.frame, b.health])


func _center(fighter: Fighter) -> Vector3:
	var total := Vector3.ZERO
	for part in fighter._parts:
		total += part.global_position * part.mass
	return total / fighter._mass


func _floor_contact() -> void:
	for side in [-1, 1]:
		_pair(side, 1.5)
		_box(Vector3.DOWN * .5, Vector3(20, 1, 4))
		var crown := b.bodies.Head
		var origin := crown.global_position
		for part in b._parts:
			part.rotation.z = PI
			part.global_position = origin - part.global_position + Vector3(1.5 * side, .185, 0)
			part.force_update_transform()
		b._take_throw(a, Vector3.DOWN * 8.41)
		_check(is_equal_approx(crown.physics_material_override.bounce, .015), "crown response")
		var peak := 0.
		for tick in 4 * step:
			await physics_frame
			if tick == 0:
				_check(absf(crown.linear_velocity.y / 8.41 - .015) < .005, "crown rebound velocity")
			b._probe_floor()
			b._flop(dt)
			peak = maxf(peak, crown.global_position.y - .185)
		_check(peak / (8.41 * 4 / 60) < .085, "crown compression", peak)
		b._interrupt()
		_check(is_equal_approx(crown.physics_material_override.bounce, .28), "interrupted throw cleanup")


func _throws() -> void:
	for side in [-1, 1]:
		for gap in [2.79, 3.7]:
			_pair(side, gap, true)
			await _wait(30)
			a.press(&"slam")
			await _wait(64)
			_check(b.health == 100, "wave before distant impact", [side, gap, b.health])
			await physics_frame
			_check(b.health == (90 if gap < 3 else 100), "wave four ticks after impact", [side, gap, b.health])
			await _wait(12)
			_check(b.health == (90 if gap < 3 else 100), "wave once")
		for vy in [-3., 0., 7.56]:
			for vx in [4.49, 4.5, 4.51, 9.85, 10.92, 16.]:
				_pair(side, 0)
				_box(Vector3(side * .25, 1, 0), Vector3(.2, 8, 3))
				for part in b._parts:
					part.collision_mask = 0
					part.gravity_scale = 0
					part.linear_velocity = Vector3(vx * side, vy, 0)
				b._thrown_timer = 1.1
				b._wall_contact(dt)
				b._wall_contact(dt)
				var slam: bool = vx > 4.5
				_check(b._wall_slammed == slam and b.health == (90 if slam else 100), "wall gate", [vx, vy])
				if slam:
					await physics_frame
					var v := b._velocity()
					var ratio: float = -side * v.x / vx
					_check(ratio >= .2399 and ratio <= .5701 and absf(v.y - vy) < .001, "wall restitution", [vx, vy, v])
					if vy <= 0 or (vy == 7.56 and vx == 9.85):
						_check(absf(ratio - (.24 if vy <= 0 else .57)) < .001, "wall trajectory", ratio)
		for aim in [Vector2(side, 0), Vector2(0, 1), Vector2(side, -1)]:
			var first := await _flight(side, aim)
			var replay := await _flight(side, aim)
			_check(first.size() == replay.size() and not first.is_empty(), "replay length", [aim, first.size(), replay.size()])
			for i in mini(first.size(), replay.size()):
				_check(first[i].distance_to(replay[i]) < .0001, "replay trajectory", [aim, i, first[i], replay[i]])


func _flight(side: int, aim: Vector2) -> Array[Vector3]:
	_pair(side, .86, true)
	var cues: Array[StringName] = []
	b.combat_cue.connect(func(id, _pos): cues.append(id))
	await _wait(30)
	a.press(&"grab")
	await _wait(60)
	a.press(&"throw", aim)
	await _wait(20)
	_check(b.held_by == a, "release windup")
	var trace: Array[Vector3] = []
	var slide := INF
	var airborne_ring := false
	var start_height := 0.
	var apex := 0.
	for tick in 180 * step:
		var previous := _center(b)
		await physics_frame
		var center := _center(b)
		trace.append(center)
		trace.append(b._velocity())
		if tick == 0:
			var speed := 9.92 if aim.y > 0 else (12.51 if aim.y < 0 else 12.79)
			var gravity := 12.46 if aim.y > 0 else 20.
			var launch := b._velocity() + Vector3.UP * gravity * dt
			_check(b.health == 86 and not b.held_by and b.knocked_down, "release and damage")
			_check(absf(launch.length() - speed) < .01, "throw speed", [aim, launch])
			if aim.y == 0:
				_check(absf(side * launch.x - 11.92) < .01 and absf(launch.y - 4.64) < .01, "lateral pitch", launch)
			start_height = center.y
		apex = maxf(apex, center.y - start_height)
		if &"recovery_ring" in cues and not b.grounded:
			airborne_ring = true
		if b._sliding and is_inf(slide):
			slide = previous.x
		if not b.knocked_down:
			break
	_check(not b.knocked_down and b.grounded, "floor recovery", aim)
	_check(cues.count(&"recovery_ring") == 1, "single recovery ring", cues)
	_check(is_equal_approx(b.bodies.Head.physics_material_override.bounce, .28), "restore head material")
	if aim.y > 0:
		_check(airborne_ring and absf(apex - 3.95) < .35, "vertical toss arc", [apex, airborne_ring])
	elif aim.y < 0:
		var travel := side * (_center(b).x - slide)
		print("[PHASE_D_COMBAT] downward slide m=", travel)
		_check(absf(travel - .42) < .075, "flat slide", travel)
		_check(absf(b._velocity().x) < .35, "slide settled", b._velocity())
	return trace
