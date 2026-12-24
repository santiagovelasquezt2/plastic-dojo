extends "res://tools/record_gameplay_sbs.gd"
## Motor checks use the requested Jolt rate. The edited takes use the
## movie driver's 120 Hz physics at both output rates.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FX := preload("res://scenes/vfx/combat_vfx.tscn")
var checks := 0
var failures := 0
var hz: int
var step: int
var hits: Array[float] = []
var rings: Array[float] = []


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt and fixed fps 60 or 120")
		quit(1)
		return
	seed(42)
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	await physics_frame
	for side in [-1, 1]:
		await _braced(side)
		await _shield(side)
		await _slide(side)
		await _fragments(side)
	_effects()
	Engine.physics_ticks_per_second = 120
	await physics_frame
	await _guard_take()
	await _kick_take()
	await _chain()
	await _dock()
	await _recovery()
	print("[MO6_COMBAT3] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _pair(side: int, gap: float) -> Node3D:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 4)
	floor_body.position.y = -.5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	p1 = Fighter.new()
	p2 = Fighter.new()
	p1.facing = side
	p2.facing = -side
	p2.position.x = gap * side
	lab.add_child(p1)
	lab.add_child(p2)
	for i in 30 * step:
		await physics_frame
	return lab


func _braced(side: int) -> void:
	for kick in [false, true]:
		var lab := await _pair(side, .99)
		var fx: CombatVFX = FX.instantiate()
		lab.add_child(fx)
		fx.set_physics_process(false)
		p1.combat_cue.connect(fx.trigger.bind(p1))
		p1.press(&"heavy_kick" if kick else &"heavy_punch", Vector2(side, .21 if kick else 0))
		var peak := 0.0
		var burst: CombatVFX.Effect
		for i in 52 * step:
			await physics_frame
			if not fx._bursts.is_empty():
				var effect: CombatVFX.Effect = fx._bursts.back()
				if not burst:
					burst = effect
					_check(effect.heavy and effect.grounded_strike, "grounded flash", [side, kick])
					var center := effect.origin - p1.pelvis.global_position
					_check(center.x * side > .48, "contact ahead of attacker", center)
					if kick:
						_check(center.y < -.1 and center.y > -.4, "pool below shin", center)
					else:
						_check(center.y > .1, "above waist", center)
				var age := effect.frame - effect.delay
				fx.advance(1.0 / hz)
				if age < 0:
					_check(fx.mesh.get_surface_count() == 0, "delay until extension", age)
				elif age >= 4 and age <= 6:
					var bounds := fx.mesh.get_aabb()
					_check(bounds.size.x > 2.5 and bounds.size.y > 2.5, "full glow", bounds.size)
					_check(fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() >= 15 * 6, "core and embers")
			var t := (i + 1.0) / step
			var pitch := side * p1.bodies.Torso.rotation_degrees.z
			peak = maxf(peak, p2.pelvis.global_position.y)
			_check(p1.grounded and not p1._flying, "braced support", [side, t])
			_check(p1.pelvis.global_position.y >= .46, "belt clearance", [kick, side, t])
			if t >= 9 and t <= (13 if kick else 16):
				var tip := p1._tip() - p1.pelvis.global_position
				_check(tip.x * side > .73 and tip.y > .16, "extended contact", [kick, side, t, tip])
				_check(pitch >= 35 and pitch <= 49 if kick else pitch >= -30 and pitch <= -12,
					"counterlean" if kick else "lunge", [side, t, pitch])
				var rear: RigidBody3D = p1.bodies.LowerArmR if side > 0 else p1.bodies.LowerArmL
				if kick:
					_check(rear.global_position.y < p1.pelvis.global_position.y, "hand below belt", [side, t])
			elif kick and t >= 15 and t <= 17:
				_check(pitch > 33 and p1._tip().y > p1.pelvis.global_position.y, "held through flash", [side, t, pitch])
			elif not kick and t >= 22 and t < 25:
				var arm := p1.bodies.LowerArmR if side > 0 else p1.bodies.LowerArmL
				var hand := arm.to_global(Vector3.DOWN * 40 * Fighter.PX)
				_check((hand.x - p1.hand_position().x) * side > 0, "rear hand passes fist", [side, t, hand, p1.hand_position()])
			elif t > 34:
				_check(absf(pitch) < 24, "upright follow-through", [side, t, pitch])
		_check(p2.health == (86 if kick else 88), "one heavy contact", [kick, side, p2.health])
		_check(burst != null and fx._bursts.is_empty(), "one contact burst runs to completion")
		if kick:
			_check(peak > 4.8 and peak < 5.7, "steep grounded arc", peak)
		lab.free()


func _shield(side: int) -> void:
	var lab := await _pair(side, 1.47)
	var fx: CombatVFX = FX.instantiate()
	lab.add_child(fx)
	p1.press(&"guard", Vector2(side, 0))
	for i in 45 * step:
		if i == 22 * step:
			p1.set_aim(Vector2(0, 1))
		await physics_frame
		var t := float(i) / step
		if t < 12 or (t >= 22 and t < 34):
			continue
		var other: RigidBody3D = p1.bodies.LowerArmR if side > 0 else p1.bodies.LowerArmL
		var palm := other.to_global(Vector3.DOWN * 40 * Fighter.PX)
		var effect: CombatVFX.Effect = fx._tracked.get(p1.get_instance_id())
		_check(effect != null, "held guard")
		_check(p1.pelvis.global_position.y < .66 and p1._plants.size() == 2, "low double support")
		if effect:
			var mid := p1.hand_position().lerp(palm, .5)
			_check(effect.origin.distance_to(mid) < .25, "shield tracks wrists", [side, t, effect.origin, mid])
			if t < 22:
				_check(fx.mesh.get_aabb().size.y < 1.22, "short shield")
				_check((p2.pelvis.global_position.x - effect.origin.x) * side > .46, "guard gap")
			else:
				_check(minf(palm.y, p1.hand_position().y) > p1.bodies.Head.global_position.y + .1, "both hands up")
	p1.release_action()
	for i in 8 * step:
		await physics_frame
	_check(fx._tracked.is_empty() and not p1._blocking(Vector3.UP), "guard released")
	lab.free()


func _slide(side: int) -> void:
	var lab := await _pair(side, -5)
	p1.receive_hit(p2, 14, Vector3(side * 5.55, 1.5, 0), false, false,
		Fighter.HitTier.SWEEP_KNOCKDOWN, Vector3.RIGHT * side)
	var start := INF
	var last := -INF
	for i in 66 * step:
		if i == 34 * step:
			p1.set_move(side, true)
		await physics_frame
		if not p1._motion or p1._motion.clip != Motion.PRONE:
			continue
		var x := p1.pelvis.global_position.x * side
		start = minf(x, start)
		_check(x > last - .015, "slide direction", [i, x, last])
		last = x
		_check(p1.bodies.Torso.rotation_degrees.z * side < 10, "no back arch", i)
		if p1._motion.tick >= 11 and p1._motion.tick < 19:
			var split := p1.bodies.ThighL.rotation_degrees.z - p1.bodies.ThighR.rotation_degrees.z
			_check(absf(split) > 32, "stagger the knees", [i, split])
	_check(last - start > 2.0 and p1.grounded and not p1.in_hitstun(), "slide into stride", [side, start, last])
	lab.free()


func _fragments(side: int) -> void:
	var discs := Targets.new()
	root.add_child(discs)
	discs.place(Vector3.UP)
	_check(discs.strike(Vector3.UP, Vector3.UP + Vector3.RIGHT * .15, .18, side), "disc contact")
	_check(discs.discs.is_empty(), "target consumed")
	_check(not discs.strike(Vector3.UP, Vector3.UP, .18, side), "no duplicate")
	var pieces: Array[RigidBody3D] = []
	for piece in discs.get_children():
		if piece is RigidBody3D:
			pieces.append(piece)
	_check(pieces.size() == 5, "all five sectors", pieces.size())
	for i in 16 * step:
		await physics_frame
		if i < 2:
			continue
		for piece in pieces:
			if is_instance_valid(piece):
				_check(piece.linear_velocity.x * side > 0 or piece.position.x * side > 0, "disc follows punch", piece.position)
	discs.free()


func _effects() -> void:
	var fx: CombatVFX = FX.instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	for cue in [&"recovery_ring", &"disc_break"]:
		fx.trigger(cue, Vector3.ZERO)
		for i in CombatVFX.LENGTH[cue] * step:
			fx.advance(1.0 / hz)
			_check(fx.mesh.get_surface_count() == 1, "continuous mist or flecks", [cue, i])
			if fx.mesh.get_surface_count() == 0:
				continue
			var colors = fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if cue == &"recovery_ring":
				for color in colors:
					_check(color.a <= .50, "no opaque ring core", [i, color])
				if i > 13 * step:
					_check(fx.mesh.get_aabb().size.x < 2, "mist outlives rim")
			else:
				_check(colors.size() >= 21 * 6, "disc confetti", colors.size())
		fx.advance(1.0 / hz)
		_check(fx.mesh.get_surface_count() == 0, "burst retired")
	fx.free()


func _take(id: String) -> void:
	shot = id
	tick = 0
	move_shot = false
	observed.clear()
	hits.clear()
	rings.clear()
	down = false
	seed(42)
	_start_take()
	p2.impact.connect(func(_ko): hits.append(tick * .5))
	p2.combat_cue.connect(func(kind, _point):
		if kind == &"recovery_ring":
			rings.append(tick * .5))


func _guard_take() -> void:
	_take("block")
	for i in 184:
		_drive()
		await physics_frame
		var t := tick * .5
		if (t >= 75 and t < 79) or (t >= 86 and t < 87):
			_check(p1._blocking(Vector3.UP), "overhead coverage", t)
			_check(p1.hand_position().y > p1.bodies.Head.global_position.y, "lift above hat", t)
		if t >= 81.5 and t < 82.5:
			_check(p1._blocking(Vector3.RIGHT), "brief dip to side", t)
		if t > 89:
			_check(not p1._blocking(Vector3.UP), "released after second lift", t)
	_check(p1.health == 100 and observed.has("side_return"), "guard survives")
	arena.free()
	await physics_frame


func _kick_take() -> void:
	_take("kick_heavy_ground")
	for i in 120:
		_drive()
		await physics_frame
		if tick < 58:
			continue
		var camera: Camera3D = arena.camera
		var support := camera.unproject_position(p1.pelvis.global_position)
		var airborne := camera.unproject_position(p2.pelvis.global_position)
		var height := camera.get_viewport().get_visible_rect().size.y
		_check(support.y < height * .89, "launcher stays in frame", [tick, support, height])
		_check(airborne.y > height * .04, "canopy stays in frame", [tick, airborne, height])
	_check(hits.size() == 1 and rings.size() == 1, "contact and canopy cue")
	arena.free()
	await physics_frame


func _chain() -> void:
	_take("combo_string")
	var low := INF
	var peak := 0.0
	var apex := 0.0
	var chased := false
	var righted := false
	for i in 540:
		_drive()
		await physics_frame
		var t := tick * .5
		var pitch := p1.bodies.Torso.rotation_degrees.z * p1.facing
		var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
		var belt := p2.pelvis.global_position.y
		if t >= 24 and t < 62:
			low = minf(low, absf(gap))
			_check(p1.pelvis.global_position.y - p1._ground_y > .48, "chain belt", t)
			_check(p2.grounded and p1.grounded, "two planted roots", t)
			_check(absf(pitch) <= 39, "punch pitch", [t, pitch])
		if t >= 29 and t < 34:
			var recoil := p2.bodies.Torso.rotation_degrees.z * p2.facing
			_check(recoil > 12 and recoil < 32, "standing recoil", [t, recoil])
		if t >= 68 and t < 71:
			_check(p1.hand_position().y > p1.bodies.Head.global_position.y, "uppercut above brow", t)
		if t >= 70 and t < 114:
			peak = maxf(peak, belt)
		if t >= 85 and t <= 91:
			_check(pitch > 68 and pitch < 96, "recline under pop", [t, pitch])
			_check(p1.pelvis.global_position.y < .5, "low pass", t)
		if t >= 103 and t <= 108:
			_check(pitch < -10 and p1.grounded, "fold over the plant", t)
		if t >= 110 and t < 127:
			_check(gap > .94, "landing room", [t, gap])
		if t >= 160 and t < 164:
			var shin := p1.bodies.ShinL.rotation_degrees.z
			var thigh := p1.bodies.ThighL.rotation_degrees.z
			_check(shin > 105 and shin < 140 and absf(thigh - shin) < 15, "diagonal boot", [t, thigh, shin])
			_check(p1.grounded and p1._plants.size() == 1, "weight on far foot", t)
		if t >= 193 and t < 198:
			_check(pitch > 29 and pitch < 49, "launcher brace", [t, pitch])
		if t >= 200:
			apex = maxf(apex, belt)
			chased = chased or (t < 220 and p1._velocity().x > 4)
			if t > 240 and t < 259 and belt < 3.9 and not p2.grounded:
				righted = true
				_check(absf(p2.bodies.Torso.rotation_degrees.z) < 30, "feet-first descent", t)
		_check(arena.camera.position.z < 6.4, "camera scale", [t, arena.camera.position])
		var lens: Camera3D = arena.camera
		var height := lens.get_viewport().get_visible_rect().size.y
		_check(lens.unproject_position(p1.pelvis.global_position).y < .89 * height, "pursuer in shot", t)
		_check(lens.unproject_position(p2.pelvis.global_position).y > .05 * height, "launch in shot", t)
	_check(low > .75, "first string spacing", low)
	_check(peak > 2.8 and peak < 3.6, "short pop", peak)
	_check(apex > 4.9 and apex < 5.7, "canopy crest", apex)
	_check(chased and righted and p2.grounded and not p2._on_deck, "pursuit and return")
	_check(hits.size() == 7 and p2.health == 44, "unbroken take", hits)
	var beats := [22, 41, 63, 134, 154, 166, 189]
	for i in mini(hits.size(), beats.size()):
		_check(absf(hits[i] - beats[i]) < 4, "impact beat", [i, hits[i]])
	_check(rings.size() == 2 and absf(rings[0] - 110) < 5 and absf(rings[1] - 217) < 5, "two distinct rings", rings)
	arena.free()
	await physics_frame


func _dock() -> void:
	_take("getup_prone")
	var x := 0.0
	for i in 180:
		_drive()
		await physics_frame
		if tick == 80:
			x = p2.pelvis.global_position.x
		if tick > 96:
			_check(p2.pelvis.global_position.x > x, "forward dock travel", tick)
		if tick > 152:
			_check(p2.bodies.Torso.rotation_degrees.z < 10, "exit over lead foot", tick)
	_check(p2.pelvis.global_position.x - x > 4, "dock travel")
	# Review 111 / S 9254: the halo opens ~9 ticks before the hips tip, during descent.
	_check(rings.size() == 1 and rings[0] >= 34 and rings[0] < 50, "dock mist", rings)
	_check(observed.has("standing") and p2._motion.clip == Motion.RUN, "rise to run")
	arena.free()
	await physics_frame


func _recovery() -> void:
	_take("recovery_c3")
	var rises := 0
	var in_roll := false
	for i in 488:
		_drive()
		await physics_frame
		if i >= 20:
			var lens: Camera3D = arena.camera
			var floor_point := p2.pelvis.global_position
			floor_point.y = p2._ground_y
			var floor_y := lens.unproject_position(floor_point).y / lens.get_viewport().get_visible_rect().size.y
			_check(floor_y > .69 and floor_y < .87, "clearing floor below action", [i, floor_y])
		if not p2._motion:
			continue
		var rolling := p2._motion.clip == Motion.SUPINE
		if rolling and not in_roll:
			rises += 1
		in_roll = rolling
		if rolling and p2._motion.tick > 24:
			_check(absf(p2.bodies.Torso.rotation_degrees.z) < 25, "recovered stance", tick)
			_check(p2.pelvis.global_position.y > p2._ground_y + .55, "stand clear", tick)
	_check(hits.size() == 2 and rings.size() == 2 and rises == 2, "two supine recoveries", [hits, rings, rises])
	arena.free()
