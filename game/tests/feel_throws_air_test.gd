extends SceneTree
## Airborne control feel. A voluntary jump steers and visibly leans toward the
## stick. A thrown fighter ignores the stick until the airborne recovery ring,
## then a press rights the body, steers at reduced authority and lands on the
## feet. Thrown objects keep their measured release, spin and curvature.
## See docs/feel/throws_air_control.md for the footage behind each target.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const DodgeballMode := preload("res://scripts/modes/dodgeball_mode.gd")

var hz: int
var step: int
var dt: float
var checks := 0
var failures := 0
var lab: Node3D
var a: Fighter
var b: Fighter
var cues: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FEEL_AIR] [FAIL] Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	dt = 1.0 / hz
	seed(1966)
	await physics_frame
	for side in [-1, 1]:
		await _jump_steer(side)
		await _jump_reverse(side)
		await _jump_quiet(side)
		await _toss(side)
		await _lateral(side)
	await _late_press()
	await _objects()
	await _replays()
	if lab:
		lab.free()
	print("[FEEL_AIR] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[FEEL_AIR] [FAIL] ", hz, " Hz ", label, " ", detail)


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


func _lab() -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(90, 1, 5))
	cues.clear()


func _solo(side: int) -> void:
	_lab()
	a = Fighter.new()
	a.facing = side
	lab.add_child(a)
	await _wait(40)


func _digest(f: Fighter) -> PackedByteArray:
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	for part in f._parts:
		trace.update(var_to_bytes([part.global_transform, part.linear_velocity, part.angular_velocity]))
	return trace.finish()


func _head_over(f: Fighter) -> float:
	var feet := (f.bodies.ShinL.global_position + f.bodies.ShinR.global_position) * .5
	return f.bodies.Head.global_position.y - feet.y


func _hand_lead(f: Fighter) -> float:
	var hands := (f.bodies.LowerArmL.global_position + f.bodies.LowerArmR.global_position) * .5
	return hands.x - f.pelvis.global_position.x


func _feet_lead(f: Fighter) -> float:
	var feet := (f.bodies.ShinL.global_position + f.bodies.ShinR.global_position) * .5
	return feet.x - f.pelvis.global_position.x


# Standing jump, then steer. A_m6 1.83–2.47 s: the body leans into the travel
# with the hands ahead and the shoes behind. The stick bends the arc at once.
func _jump_steer(side: int) -> void:
	await _solo(side)
	a.press(&"jump")
	var lean_peak := 0.0
	var lean_frame := -1
	var vx_at := {}
	var hand_gain := 0.0
	var feet_trail := 0.0
	var hand_start := 0.0
	var feet_start := 0.0
	for f in 60:
		if f == 8:
			hand_start = _hand_lead(a) * side
			feet_start = _feet_lead(a) * side
			a.set_move(side)
		await _wait(1)
		var state := a.air_control_state()
		if a.grounded:
			continue
		_check(state == &"steer", "own jump steers", [side, f, state])
		_check(a.air_steer_authority() == 1.0, "full authority in own jump", [side, f])
		var lean := a.air_lean_degrees() * side
		if f < 8:
			_check(lean == 0.0, "no lean before the stick", [side, f, lean])
		else:
			_check(lean >= -.001, "lean only toward the stick", [side, f, lean])
			if lean > lean_peak:
				lean_peak = lean
			if lean_frame < 0 and lean > 8:
				lean_frame = f
			hand_gain = maxf(hand_gain, _hand_lead(a) * side - hand_start)
			feet_trail = maxf(feet_trail, feet_start - _feet_lead(a) * side)
		vx_at[f] = a._velocity().x * side
	_check(lean_peak > 12 and lean_peak <= Fighter.AIR_LEAN_MAX + .001, "visible steer lean", [side, lean_peak])
	_check(lean_frame >= 8 and lean_frame <= 14, "lean reads within six frames", [side, lean_frame])
	_check(hand_gain > .08, "hands reach toward the stick", [side, hand_gain])
	_check(feet_trail > .04, "shoes trail behind", [side, feet_trail])
	_check(vx_at.get(9, 0.0) > .05, "stick bends the arc on the next frame", [side, vx_at.get(9)])
	_check(vx_at.get(20, 0.0) > 1.6 and vx_at.get(20, 0.0) < Fighter.WALK, "steer speed after twelve frames", [side, vx_at.get(20)])
	_check(vx_at.get(20, 0.0) > vx_at.get(14, 0.0), "steer keeps accelerating", [side, vx_at.get(14), vx_at.get(20)])
	var landed := false
	for f in 40:
		await _wait(1)
		if a.grounded:
			landed = true
			_check(a.air_lean_degrees() == 0.0, "no lean on the ground", [side, f])
			_check(a.air_control_state() == &"grounded", "grounded state", [side, a.air_control_state()])
			break
	_check(landed, "steered jump lands", side)


# Running jump with the stick held forward keeps the measured jump pose.
# Reversing the stick mid-air flips the lean before the drift reverses.
func _jump_reverse(side: int) -> void:
	await _solo(side)
	a.set_move(side, true)
	await _wait(20)
	a.press(&"jump")
	var flipped := -1
	var reversed := -1
	for f in 50:
		if f == 10:
			a.set_move(-side, true)
		await _wait(1)
		if a.grounded:
			continue
		var lean := a.air_lean_degrees() * side
		if f < 10:
			_check(is_zero_approx(lean), "forward stick at speed adds no lean", [side, f, lean])
		elif lean < -8 and flipped < 0:
			flipped = f
		if f >= 10 and reversed < 0 and a._velocity().x * side < 0:
			reversed = f
	_check(flipped > 10 and flipped <= 16, "lean flips with the stick", [side, flipped])
	_check(reversed < 0 or flipped < reversed, "body turns before the drift reverses", [side, flipped, reversed])


# Without the stick the jump is byte-identical whether or not the lean code
# runs, so a neutral jump has exactly zero lean on every frame.
func _jump_quiet(side: int) -> void:
	await _solo(side)
	a.press(&"jump")
	for f in 50:
		await _wait(1)
		_check(a.air_lean_degrees() == 0.0 and a._air_lean == 0.0, "neutral jump has no lean", [side, f])
	await _solo(side)
	a.set_move(side)
	await _wait(14)
	a.press(&"jump")
	for f in 50:
		await _wait(1)
		_check(a._air_lean == 0.0, "walking jump overshoots, no lean", [side, f, a._air_lean])


func _pair(side: int) -> void:
	_lab()
	a = Fighter.new()
	b = Fighter.new()
	a.facing = side
	b.facing = -side
	b.position.x = .86 * side
	lab.add_child(a)
	lab.add_child(b)
	b.combat_cue.connect(func(id, _where): cues.append([id, -1]))
	await _wait(30)


# Throw b with aim. stick steers b from release. mash taps jump every six
# frames from `mash_from`. Returns a frame record of the flight.
func _throw(side: int, aim: Vector2, stick: float, mash_from := -1) -> Dictionary:
	await _pair(side)
	a.press(&"grab")
	await _wait(60)
	a.press(&"throw", aim)
	var release := -1
	for f in 40:
		await _wait(1)
		if not b.held_by:
			release = f
			break
	var r := {
		"release": release, "launch": b._velocity() + Vector3.UP * 20 * b.pelvis.gravity_scale * dt,
		"states": [], "auth": [], "vx": [], "y": [], "torso": [], "head": [], "ring": -1,
		"tech": -1, "upright": -1, "land": -1, "free": -1, "head_over": 0.0, "apex": -INF, "apex_f": 0,
		"digest": PackedByteArray(), "spin": 0.0, "getup": false,
	}
	r["start_y"] = b.pelvis.global_position.y
	b.set_move(-side * stick)
	var start_head := b.bodies.Head.global_position
	var start_belt := b.pelvis.global_position
	var unwrap := 0.0
	var previous := atan2(start_belt.x - start_head.x, start_head.y - start_belt.y)
	for f in 180:
		if mash_from >= 0 and f >= mash_from and (f - mash_from) % 6 == 0 and b.knocked_down:
			b.press(&"jump")
		cues.clear()
		await _wait(1)
		var state: StringName = b.air_control_state()
		r.states.append(state)
		r.auth.append(b.air_steer_authority())
		r.vx.append(b._velocity().x)
		r.y.append(b.pelvis.global_position.y)
		r.torso.append(b.bodies.Torso.rotation_degrees.z)
		if b.pelvis.global_position.y > r.apex:
			r.apex = b.pelvis.global_position.y
			r.apex_f = f
		for cue in cues:
			if cue[0] == &"recovery_ring" and r.ring < 0:
				r.ring = f
		if state == &"recovering" and r.tech < 0:
			r.tech = f
		if r.tech >= 0 and r.upright < 0 and _head_over(b) > 0.0:
			r.upright = f
		if f < 34:
			var head := b.bodies.Head.global_position
			var belt := b.pelvis.global_position
			var angle := atan2(belt.x - head.x, head.y - belt.y)
			unwrap += angle_difference(previous, angle)
			previous = angle
			if f == 33:
				r.spin = rad_to_deg(unwrap) / (34.0 / 60.0)
		if r.land < 0 and not b.knocked_down:
			r.land = f
			r.head_over = _head_over(b)
			r.getup = b._getup_clip != &""
		if r.land >= 0 and r.free < 0 and not b.in_hitstun():
			r.free = f
			r.digest = _digest(b)
			break
	if r.digest.is_empty():
		r.digest = _digest(b)
	return r


# U 11706–11805. Up toss: helpless tumble, ring near the apex 1.0 s after the
# release, then with a press the fighter rights itself and lands on the feet.
func _toss(side: int) -> void:
	var still := await _throw(side, Vector2(0, 1), 0)
	var steer := await _throw(side, Vector2(0, 1), 1)
	var tech := await _throw(side, Vector2(0, 1), 1, 0)
	for r: Dictionary in [still, steer, tech]:
		_check(r.release >= 18 and r.release <= 22, "toss release frame", [side, r.release])
		# 9.92 m/s on 12.46 m/s² puts the apex 0.80 s after the release. The
		# lean is a clearance guard of TOSS_LEAN, the rest is vertical.
		_check(absf(r.apex_f / 60.0 - .80) < .09, "U apex 0.80 s after release", [side, r.apex_f])
		# U fit: 9.91 m/s over 12.46 m/s² rises 3.94 m from the belt at release.
		_check(absf(r.apex - r.start_y - 3.95) < .5, "U apex rise", [side, r.apex, r.start_y])
		_check(r.ring >= 54 and r.ring <= 64, "U ring at 1.0 s, aloft", [side, r.ring])
		_check(r.ring > r.apex_f and r.ring - r.apex_f < 20, "U ring just after the apex", [side, r.apex_f, r.ring])
		_check(r.y[r.ring] > 1.5, "ring shows near the apex", [side, r.y[r.ring]])
		_check(r.spin * side > 40 and r.spin * side < 260, "U head roll over the belt", [side, r.spin])
		for f in r.ring:
			_check(r.states[f] == &"helpless", "helpless before the ring", [side, f, r.states[f]])
			_check(r.auth[f] == 0.0, "no steering before the ring", [side, f])
	# The stick alone changes nothing. Same bytes until the fighter is free.
	var airborne := mini(mini(still.land, steer.land), mini(still.vx.size(), steer.vx.size()))
	for f in airborne - 2:
		_check(is_equal_approx(still.vx[f], steer.vx[f]) and is_equal_approx(still.y[f], steer.y[f]),
			"stick ignored while helpless", [side, f])
	_check(still.getup and not tech.getup, "passive landing gets up from the floor", [side, still.getup, tech.getup])
	_check(still.tech < 0 and steer.tech < 0, "no recovery without a press", [side, still.tech, steer.tech])
	# Masher: the press before the ring is buffered into the ring frame.
	_check(tech.tech >= tech.ring and tech.tech <= tech.ring + 1, "recovery opens at the ring", [side, tech.ring, tech.tech])
	# U 11766–11784: head over the belt 0.30 s after the ring.
	_check(tech.upright >= tech.tech and tech.upright - tech.tech <= 24, "head up within 0.4 s", [side, tech.tech, tech.upright])
	for f in range(tech.tech, tech.land if tech.land > 0 else tech.states.size()):
		_check(tech.states[f] == &"recovering", "recovering until touchdown", [side, f, tech.states[f]])
		if f >= tech.tech + 10:
			_check(is_equal_approx(tech.auth[f], Fighter.RECOVER_STEER), "reduced authority", [side, f, tech.auth[f]])
	var drift: float = tech.vx[tech.land - 1] * -side if tech.land > 0 else 0.0
	var passive: float = still.vx[tech.land - 1] * -side if tech.land > 0 and tech.land <= still.vx.size() else 0.0
	_check(drift > 1.0 and drift < Fighter.WALK, "recovered fighter drifts toward the stick", [side, drift])
	_check(drift - passive > .9, "drift comes from the stick", [side, drift, passive])
	# U 11766–11805: feet down 0.65 s after the ring.
	_check(absf((tech.land - tech.ring) / 60.0 - .65) < .17, "U ring to feet 0.65 s", [side, tech.ring, tech.land])
	_check(tech.head_over > .5, "lands feet first", [side, tech.head_over])
	_check(tech.free > 0 and tech.free - tech.land <= 40, "toe catch returns control", [side, tech.land, tech.free])
	_check(still.free > tech.free + 8, "recovery is faster than the floor get-up", [side, still.free, tech.free])
	_check(b.facing == -side, "landing faces the stick", [side, b.facing])


# H-like lateral throw with no wall: the ring arrives while the body is still
# airborne only on a high arc, so a press after landing does nothing.
func _lateral(side: int) -> void:
	var still := await _throw(side, Vector2(side, .38), 0)
	var tech := await _throw(side, Vector2(side, .38), 1, 0)
	for r: Dictionary in [still, tech]:
		_check(absf(r.launch.length() - 12.79) < .08, "H launch speed", [side, r.launch])
		_check(absf(rad_to_deg(atan2(r.launch.y, absf(r.launch.x))) - 21.3) < 1.5, "H launch pitch", [side, r.launch])
		_check(r.spin * side < -60, "H forward head roll", [side, r.spin])
		var end: int = r.ring if r.ring >= 0 else r.states.size()
		for f in end:
			_check(r.states[f] == &"helpless" or r.states[f] == &"grounded", "helpless lateral flight", [side, f, r.states[f]])
	_check(still.tech < 0, "no lateral recovery without a press", [side, still.tech])
	if tech.tech >= 0:
		_check(tech.head_over > .5, "lateral recovery lands feet first", [side, tech.head_over])
	else:
		_check(tech.getup, "low lateral flight still gets up from the floor", [side, tech.getup])


# A press long before the ring does not carry over into the ring window.
func _late_press() -> void:
	var early := await _throw(1, Vector2(0, 1), 1, -1)
	await _pair(1)
	a.press(&"grab")
	await _wait(60)
	a.press(&"throw", Vector2(0, 1))
	await _wait(24)
	b.press(&"jump")
	var recovered := false
	for f in 140:
		await _wait(1)
		recovered = recovered or b.air_control_state() == &"recovering"
	_check(not recovered, "stale press ignored", early.ring)
	# A press after the ring, while still high, opens the recovery late.
	await _pair(1)
	a.press(&"grab")
	await _wait(60)
	a.press(&"throw", Vector2(0, 1))
	var seen := {}
	var opened := -1
	b.combat_cue.connect(func(id, _w): if id == &"recovery_ring": seen.ring = true)
	for f in 160:
		if seen.has("ring") and opened < 0 and f % 3 == 0:
			b.press(&"jump")
		await _wait(1)
		if opened < 0 and b.air_control_state() == &"recovering":
			opened = f
	_check(seen.has("ring") and opened > 0, "late press after the ring recovers", opened)


func _throw_object(kind: String, aim: Vector2) -> Dictionary:
	_lab()
	a = Fighter.new()
	lab.add_child(a)
	await _wait(30)
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	lab.add_child(item)
	_check(item.pickup(a), kind + " pickup")
	await _wait(30)
	var launched := {}
	item.released.connect(func(v): launched.v = v)
	a.press(&"throw", aim)
	var hand := Vector3.ZERO
	for f in 60:
		hand = a.hand_position()
		await _wait(1)
		if launched.has("v"):
			break
	var points: Array[Vector3] = [item.global_position]
	var spin := item.angular_velocity.z
	for f in 8:
		await _wait(1)
		points.append(item.global_position)
	return {"v": launched.get("v", Vector3.ZERO), "spin": spin, "points": points, "hand": hand, "item": item}


# object_grab_throw measurements: pot 16.75 m/s, staff 16.29, fish 14.60,
# star 31.40. Fitted curvatures 21.56 (pot) and 21.79 (fish) m/s².
func _objects() -> void:
	var expected := {"clay_pot": [16.75, .58, 21.56], "fish": [14.60, -8.0, 21.79],
		"staff": [16.29, -.84, 20.0], "shuriken": [31.40, -43.0, 20.0]}
	for kind in expected:
		for side in [-1, 1]:
			var r := await _throw_object(kind, Vector2(side, 0))
			var v: Vector3 = r.v
			var e: Array = expected[kind]
			_check(absf(v.length() - e[0]) < .01, kind + " release speed", [side, v])
			_check(signf(v.x) == side, kind + " release side", [side, v])
			_check(absf(r.spin - side * e[1]) < .05, kind + " release spin", [side, r.spin])
			var p: Array = r.points
			_check(p[1].distance_to(r.hand) < .9 + v.length() / 60.0, kind + " leaves from the hand", [side, p[1], r.hand])
			# Second difference of the first clear frames gives the curvature.
			if kind != "shuriken":
				var g: float = -(p[5].y - 2 * p[3].y + p[1].y) / pow(2.0 / 60.0, 2)
				_check(absf(g - e[2]) < 2.5, kind + " arc curvature", [side, g])
				var vx: float = (p[3].x - p[1].x) / (2.0 / 60.0)
				_check(absf(vx - v.x) < 1.2, kind + " holds speed in flight", [side, vx, v.x])
			r.item.queue_free()
	# Dodgeball: J9A 787–791 flat drive at about 24 m/s.
	var mode := DodgeballMode.new()
	for side in [-1, 1]:
		var shot := mode.launch_velocity(Vector3.ZERO, side)
		_check(absf(shot.length() - 23.5) < .2 and signf(shot.x) == side, "dodgeball speed", shot)
		_check(absf(rad_to_deg(atan2(shot.y, absf(shot.x)))) < 5, "dodgeball flat drive", shot)
	mode.free()


# Byte-identical replays of every steering path at this rate.
func _replays() -> void:
	for aim in [Vector2(0, 1), Vector2(1, .38)]:
		for mash in [-1, 0]:
			var first := await _throw(1, aim, 1, mash)
			var second := await _throw(1, aim, 1, mash)
			_check(first.digest == second.digest, "throw replay bytes", [aim, mash])
			_check(first.land == second.land and first.ring == second.ring and first.tech == second.tech,
				"throw replay events", [aim, mash, first.land, second.land])
			for f in mini(first.y.size(), second.y.size()):
				_check(first.y[f] == second.y[f] and first.torso[f] == second.torso[f], "throw replay frame", [aim, mash, f])
	var traces := []
	for run in 2:
		await _solo(1)
		a.press(&"jump")
		var trace := []
		for f in 50:
			if f == 8:
				a.set_move(1)
			await _wait(1)
			trace.append([a._air_lean, a.pelvis.global_position, a.bodies.Torso.rotation.z])
		trace.append(_digest(a))
		traces.append(trace)
	_check(var_to_bytes(traces[0]) == var_to_bytes(traces[1]), "jump steer replay bytes")
