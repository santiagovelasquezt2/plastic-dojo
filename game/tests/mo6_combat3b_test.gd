extends "res://tools/record_gameplay_sbs.gd"
## The same sweep seen from each side, plus the edited takes on the
## movie driver's clock. Local times are expressed in 60 Hz frames.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FX := preload("res://scenes/vfx/combat_vfx.tscn")
var hz: int
var step: int
var checks := 0
var failures := 0
var rings: Array[float] = []
var impacts: Array[float] = []
var pickups := 0
var breaks := 0
var elapsed := 0.0


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt with --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	await physics_frame
	for side in [-1, 1]:
		for stride in [12, 18, 24, 30]:
			await _stepping(side, stride)
		for prone in [false, true]:
			var first := await _sweep(side, prone)
			var again := await _sweep(side, prone)
			_check(first == again, "repeat the articulated fall byte-for-byte", [side, prone])
	Engine.physics_ticks_per_second = 120
	await physics_frame
	await _dock_take()
	await _glade_take()
	print("[MO6_COMBAT3B] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _pair(side: int) -> Node3D:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40, 1, 3)
	floor_body.position.y = -.5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	p1 = Fighter.new()
	p1.facing = side
	p1.position.x = -4 * side
	lab.add_child(p1)
	p2 = Fighter.new()
	p2.facing = -side
	lab.add_child(p2)
	for i in 30 * step:
		await physics_frame
	return lab


func _ring(kind: StringName, at: Vector3) -> void:
	if kind != &"recovery_ring":
		return
	rings.append(elapsed)
	_check(p2.grounded and p2.knocked_down, "cue at support", [elapsed, at])
	_check(at.y - p2._ground_y >= .4 * Fighter.H, "lower rim clears floor", at)
	_check(absf(at.x - p2.pelvis.global_position.x) < .29, "cue over body", at)


func _stepping(side: int, stride: int) -> void:
	var lab := await _pair(side)
	p2.set_move(-side * .78)
	for i in stride * step:
		await physics_frame
	p2.receive_hit(p1, 10, Vector3(4.08 * side, 3.96, 0), false, true)
	p2.set_move(0)
	var brace := p2._step_into_hit
	_check(brace > .5, "step absorbed part of impact", [stride, side, brace])
	var rise := false
	for i in 65 * step:
		await physics_frame
		if i == 10 * step and stride == 12:
			# An interruption must release the temporary landing facing.
			p2.receive_hit(p1, 3, Vector3.RIGHT * side, false, false, Fighter.HitTier.LIGHT)
		if i > 10 * step and stride == 12:
			_check(not p2._sweep_rise and p2._roll_return == 0, "new hit cancels roll")
		if p2._motion.clip == Motion.SUPINE:
			rise = true
			if p2._motion.tick < 4:
				_check(absf(p2.bodies.Torso.rotation_degrees.z) < 65, "higher catch", [stride, side])
	_check(rise == (stride != 12), "stand from the catch unless interrupted", [stride, side])
	_check(not p2._sweep_rise and p2._step_into_hit == 0 and p2._roll_return == 0,
		"clear the swept state on exit")
	_check(not p2.in_hitstun() and p2.facing == -side, "return to attacker", [stride, side])
	lab.free()


func _sweep(side: int, prone: bool) -> PackedByteArray:
	seed(54)
	var lab := await _pair(side)
	var fx: CombatVFX = FX.instantiate()
	lab.add_child(fx)
	fx.set_physics_process(false)
	# Isolate the halo surface from the separate landing dust pass.
	p2.combat_cue.connect(func(kind, at):
		if kind == &"recovery_ring":
			fx.trigger(kind, at, p2))
	p2.combat_cue.connect(_ring)
	rings.clear()
	var impulse := Vector3(5.95 * side, 2.45, 0) if prone else Vector3(4.08 * side, 3.96, 0)
	p2.receive_hit(p1, 10, impulse, false, not prone, Fighter.HitTier.SWEEP_KNOCKDOWN)
	var trace := PackedByteArray()
	var folded := false
	var enter := -1.0
	var exit := -1.0
	var origin := 0.0
	var lean := 0.0
	var split := 0.0
	for i in 76 * step:
		elapsed = (i + 1.0) / step
		if i == 33 * step and prone:
			p2.set_move(side, true)
		await physics_frame
		fx.advance(1.0 / hz)
		var pitch := p2.bodies.Torso.rotation_degrees.z * side
		var pos := p2.pelvis.global_position
		var x := pos.x * side
		var joints := PackedFloat32Array()
		for part in p2._parts:
			joints.append_array([part.global_position.x, part.global_position.y, part.rotation.z, part.angular_velocity.z])
		trace.append_array(joints.to_byte_array())
		_check(pos.is_finite() and pos.y > -.05 and pos.y < 1.28, "bounded arc", [elapsed, pos])
		for limb in ["R", "L"]:
			var thigh: RigidBody3D = p2.bodies["Thigh" + limb]
			var shin: RigidBody3D = p2.bodies["Shin" + limb]
			var flex := absf(rad_to_deg(angle_difference(thigh.rotation.z, shin.rotation.z)))
			_check(flex <= 140.1, "knee within passive stop", [elapsed, limb, flex])
			if p2.knocked_down and elapsed >= 7 and elapsed < 21:
				folded = folded or flex > (70 if prone else 100)
		if p2.knocked_down:
			_check(p2._motion.clip == Motion.FLOP, "physical flop precedes rise", elapsed)
			lean = maxf(lean, pitch)
		elif p2._motion.clip in [Motion.PRONE, Motion.SUPINE]:
			_check(p2._motion.clip == (Motion.PRONE if prone else Motion.SUPINE), "correct support side")
			if enter < 0:
				enter = elapsed
				origin = x
				_check(pitch > 43, "head trails travel", [prone, side, pitch])
			var t := p2._motion.tick
			if t >= (23 if prone else 13):
				_check(p2.facing == (side if prone else -side), "turn over planted feet", [prone, side, t])
			elif t < 9:
				_check(p2.facing == (-side if prone else side), "keep the turn out of the tuck", [prone, side, t])
			if t >= 9 and t <= 19:
				var a := p2.bodies.ThighL.rotation.z
				var b := p2.bodies.ThighR.rotation.z
				split = maxf(split, absf(rad_to_deg(angle_difference(a, b))))
			if t >= 23:
				_check(absf(pitch) < 26 and pos.y > .53, "recover upright", [side, prone, t, pitch, pos.y])
			if not prone:
				_check(absf(x - origin) < .5, "roll stays over its landing", [elapsed, x - origin])
		elif enter >= 0 and exit < 0:
			exit = elapsed
			if prone:
				_check(x - origin > 2, "continue sliding through the plant", x - origin)
		if not rings.is_empty():
			var age := elapsed - rings[0]
			if age >= 0 and age < 23:
				_check(fx.mesh.get_surface_count() == 1, "continuous halo and haze", age)
				var bounds := fx.mesh.get_aabb()
				if age >= 2 and age <= 6:
					# Review 108: the face-down ring is a broad soft sphere.
					_check(bounds.size.x < (2.2 if prone else 1.24) * Fighter.H, "compact crest", bounds)
					var colors = fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
					_check(colors.size() >= (6 if prone else 12) * 6, "filled crest and wisps", age)
					for color in colors:
						_check(color.a <= .5, "translucent fill", [age, color])
				if age >= 14:
					_check(bounds.size.x < (2.0 if prone else 1.0) * Fighter.H, "mist remains after ring", age)
			elif age > 25:
				_check(fx._bursts.is_empty(), "cue retired", age)
	_check(folded and lean >= 55, "curl in flight", [side, prone, folded, lean])
	_check(rings.size() == 1 and enter > rings[0] and enter - rings[0] <= 14, "one cue before push", [rings, enter])
	_check(exit > enter and exit - enter <= 31, "stand within half a second", [enter, exit])
	_check(p2.grounded and not p2.in_hitstun() and p2.facing == (side if prone else -side), "resume facing")
	_check(not p2._sweep_rise and p2._slide_speed == 0 and p2._roll_return == 0, "release sweep after final sample")
	if prone:
		_check(split > 48, "knees pass each other", split)
	lab.free()
	return trace


func _mark(event: String) -> void:
	if event == "pickup":
		pickups += 1
	elif event == "shatter":
		breaks += 1


func _take(id: String) -> void:
	seed(42)
	rings.clear()
	impacts.clear()
	_start_shot(id)
	p2.combat_cue.connect(_ring)
	p2.impact.connect(func(_ko): impacts.append(tick * .5))


func _dock_take() -> void:
	_take("getup_prone")
	_check(p2.has_node("FighterP3") and p1.has_node("FighterP4"), "maroon figure under the red marker")
	var start := 0.0
	var last := -INF
	for i in 180:
		elapsed = (i + 1) * .5
		_drive()
		await physics_frame
		if elapsed < 40:
			continue
		var pitch := p2.bodies.Torso.rotation_degrees.z
		var x := p2.pelvis.global_position.x
		if elapsed == 40:
			start = x
			var lens: Camera3D = arena.camera
			var belt := lens.unproject_position(p2.pelvis.global_position).x / lens.get_viewport().get_visible_rect().size.x
			_check(belt > .37 and belt < .43, "enter over the near side of the wheel", belt)
		if elapsed <= 57:
			_check(pitch > 58 and p2.bodies.Head.global_position.x < x, "backward landing", [elapsed, pitch])
		if elapsed >= 70:
			_check(absf(pitch) < 27, "upright before stride", [elapsed, pitch])
		if elapsed >= 75.5:
			_check(p2.facing == 1, "face down the dock before entering the run", elapsed)
		_check(x > last - .01, "no pause or reversal", [elapsed, x - last])
		last = x
	_check(last - start > 4.1 and last - start < 5.7, "dock distance", last - start)
	_check(observed.has("getup_prone") and observed.has("standing") and p2._motion.clip == Motion.RUN, "rise to run")
	_check(rings.size() == 1 and absf(rings[0] - 38) <= 3, "mist trails the reaching hand", rings)
	arena.free()
	await physics_frame


func _glade_take() -> void:
	_take("recovery_c3")
	_check(arena is Solo and arena.hud.tutorial, "solo instructor take")
	for i in 488:
		elapsed = (i + 1) * .5
		_drive()
		await physics_frame
		var pitch := p2.bodies.Torso.rotation_degrees.z
		if elapsed >= 84 and elapsed <= 91:
			_check(pitch > 45 and p2.bodies.Head.global_position.x < p2.pelvis.global_position.x,
				"flat catch with head left", [elapsed, pitch])
		var height := p2.pelvis.global_position.y - p2._ground_y
		if elapsed >= 96 and elapsed <= 101:
			_check(height > .39, "hips lift ahead of the head", [elapsed, height])
		if elapsed >= 182 and elapsed <= 188:
			_check(pitch > 0 and pitch < 58, "step into seated catch", [elapsed, pitch])
			_check(height > .31, "braced foot keeps the belt off the dirt", [elapsed, height])
		if elapsed >= 195 and elapsed <= 201:
			_check(height > .66, "stand over the braced foot", [elapsed, height])
		if elapsed >= 211:
			var lens: Camera3D = arena.camera
			var x := lens.unproject_position(p2.pelvis.global_position).x / lens.get_viewport().get_visible_rect().size.x
			_check(x > .72 and x < .84, "closing shot follows the retreat", [elapsed, x])
		if (elapsed >= 109 and elapsed < 117) or (elapsed >= 204 and elapsed < 210):
			_check(absf(pitch) < 26 and p2.pelvis.global_position.y - p2._ground_y > .54,
				"guard restored", [elapsed, pitch])
		if p2._motion and p2._motion.clip == Motion.SUPINE:
			_check(p2._motion.tick < 28, "short roll")
			if p2._motion.tick >= 13:
				_check(p2.facing == -1, "face attacker before the hands settle", elapsed)
		var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
		_check(gap > 1.3 and gap < 8.8, "both in clearing", [elapsed, gap])
	_check(pickups == 3 and breaks == 2, "ground pickups and shatters", [pickups, breaks])
	_check(impacts.size() == 2 and absf(impacts[0] - 58) < 4 and absf(impacts[1] - 159) < 4, "impact beats", impacts)
	_check(rings.size() == 2 and absf(rings[0] - 87) < 4 and absf(rings[1] - 186) < 5, "two recovery beats", rings)
	arena.free()
