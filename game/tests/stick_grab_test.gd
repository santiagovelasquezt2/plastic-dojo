extends SceneTree
## Right-stick control of a held opponent: swing, slam, escape, drop, throw
## aim, team rules and the pure HeldLoad helper at both tick rates.
## Evidence: docs/fp1224/stick-arms-grab-original-rules.md.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const HeldLoad := preload("res://scripts/physics/held_load.gd")

var hz: int
var step: int
var checks := 0
var failures := 0
var lab: Node3D
var a: Fighter
var b: Fighter
var ls := Vector2.ZERO
var rs := Vector2.ZERO
var sticks := true
var ground: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	await physics_frame
	# "-- --only=slam,gentle" runs a subset while iterating. The gate runs all.
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	_pure_load()
	for side in [1, -1]:
		for section: Callable in [_directions, _neutral, _whirl, _slam, _gentle, _escape_and_regrab,
				_drop_and_regrab, _dip, _lunge_ends, _lunge_pressed, _lunge_to_pose, _lunge_ground, _throws, _reaim, _strike_aim, _team]:
			if only.is_empty() or String(section.get_method()).trim_prefix("_") in only:
				await section.call(side)
	print("[STICK_GRAB] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	if lab:
		lab.free()
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 80:
			printerr("[FAIL] ", label, " ", detail)


func _note(text: String) -> void:
	print("[STICK_GRAB] %d Hz " % hz, text)


func _frame() -> void:
	if sticks:
		a.set_sticks(ls, rs)
	await physics_frame


func _go(seconds: float, each := Callable()) -> void:
	for i in roundi(seconds * hz):
		await _frame()
		if each.is_valid():
			each.call(i)


func _pair(side: int, gap := .86, team := -1) -> void:
	if lab:
		lab.free()
		await physics_frame
	seed(618)
	ls = Vector2.ZERO
	rs = Vector2.ZERO
	lab = Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(90, 1, 5)
	floor_body.position = Vector3.DOWN * .5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	ground = floor_body
	a = Fighter.new()
	b = Fighter.new()
	a.facing = side
	b.facing = -side
	a.team = team
	b.team = team
	b.position.x = gap * side
	lab.add_child(a)
	lab.add_child(b)
	await _go(.5)


func _grab(side: int, team := -1) -> void:
	await _pair(side, .86, team)
	a.press(&"grab", Vector2(side, 0))
	await _go(1.2)
	_check(a.carrying == b and b.held_by == a, "setup grab", side)


## Held body centre (mean of head and belt) from the carrier's shoulder line.
func _rel() -> Vector2:
	var c := (b.bodies.Head.global_position + b.pelvis.global_position) * .5 - a.pelvis.global_position
	return Vector2(c.x, c.y) - HeldLoad.CENTER


## Tilt of the held body from level, head behind the carrier, in degrees.
func _slant(side: int) -> float:
	var axis := b.bodies.Head.global_position - b.pelvis.global_position
	return rad_to_deg(Vector2(-side, 0).angle_to(Vector2(axis.x, axis.y)))


func _center(f: Fighter) -> Vector3:
	return (f.pelvis.global_position + f.bodies.Head.global_position) * .5


func _lowest(f: Fighter) -> float:
	var low := INF
	for body: RigidBody3D in f.bodies.values():
		low = minf(low, body.global_position.y)
	return low


func _finite() -> bool:
	for f: Fighter in [a, b]:
		for body: RigidBody3D in f.bodies.values():
			if not (body.global_position.is_finite() and body.linear_velocity.is_finite()
					and body.angular_velocity.is_finite()):
				return false
	return true


# Contract 1.
func _directions(side: int) -> void:
	for d: Vector2 in [Vector2.RIGHT, Vector2(0, 1), Vector2.LEFT]:
		await _grab(side)
		rs = d
		await _go(.6)
		var rel := _rel()
		var error := rad_to_deg(angle_difference(d.angle(), rel.angle()))
		_note("direction side=%d rs=%s error_deg=%.1f radius=%.3f" % [side, d, error, rel.length()])
		_check(a.carrying == b, "hold while aimed", [side, d])
		_check(absf(error) <= 20.0, "load bearing follows stick", [side, d, error])
		_check(rel.length() >= .55 and rel.length() <= 1.05, "load radius", [side, d, rel.length()])
		# Overhead the body lies level, head behind (rACwTMDssIE 1:30-1:31). Out to
		# a side it hangs: head down on the head side, feet down on the other
		# (4FBm7 225.0 and 225.8-226.6 s, read by eye to about 15 degrees).
		var axis := b.bodies.Head.global_position - b.pelvis.global_position
		var s := {"least": INF, "most": -INF, "turn": 0.0, "last": Vector2(axis.x, axis.y)}
		await _go(1.0, func(_i):
			s.least = minf(s.least, _slant(side))
			s.most = maxf(s.most, _slant(side))
			var line := b.bodies.Head.global_position - b.pelvis.global_position
			s.turn += s.last.angle_to(Vector2(line.x, line.y))
			s.last = Vector2(line.x, line.y))
		_note("tilt side=%d rs=%s slant=%.1f..%.1f turned=%.1f" % [side, d, s.least, s.most, rad_to_deg(s.turn)])
		if d.x == 0:
			_check(maxf(absf(s.least), absf(s.most)) <= 35.0, "overhead body lies level", [side, s.least, s.most])
		else:
			var hang := [s.least * -d.x, s.most * -d.x]
			_check(hang.min() >= 45.0 and hang.max() <= 100.0, "body hangs out to the side", [side, d, hang])
		_check(absf(s.turn) <= deg_to_rad(45), "no somersault at a steady stick", [side, d, rad_to_deg(s.turn)])
	# Continuous sweep across all three without a fresh grab.
	await _grab(side)
	for d: Vector2 in [Vector2.RIGHT, Vector2(0, 1), Vector2.LEFT, Vector2(0, 1), Vector2.RIGHT]:
		rs = d
		await _go(.6)
		var rel := _rel()
		var error := rad_to_deg(angle_difference(d.angle(), rel.angle()))
		_note("sweep side=%d rs=%s error_deg=%.1f radius=%.3f" % [side, d, error, rel.length()])
		_check(a.carrying == b and absf(error) <= 20.0 and rel.length() >= .55 and rel.length() <= 1.05,
			"sweep follows stick", [side, d, error, rel.length()])


func _snapshot() -> Array:
	var state := []
	for f: Fighter in [a, b]:
		for body: RigidBody3D in f.bodies.values():
			state.append_array([body.global_transform, body.linear_velocity, body.angular_velocity])
		state.append(f.health)
	return state


func _neutral_trace(side: int, call_sticks: bool) -> Array:
	sticks = call_sticks
	await _pair(side)
	var trace := []
	var record := func(_i): trace.append(_snapshot())
	a.press(&"grab", Vector2(side, 0))
	await _go(1.2, record)
	_check(a.carrying == b, "neutral carry", [side, call_sticks])
	a.set_move(side)
	await _go(.7, record)
	a.press(&"jump")
	await _go(.3, record)
	a.set_move(0)
	await _go(1.0, record)
	a.press(&"kick")
	await _go(.8, record)
	a.press(&"throw", Vector2(side, 0))
	await _go(.8, record)
	sticks = true
	return trace


func _compare(first: Array, second: Array) -> Dictionary:
	var result := {"tick": -1, "worst": 0.0}
	for i in mini(first.size(), second.size()):
		if var_to_bytes(first[i]) == var_to_bytes(second[i]):
			continue
		if result.tick < 0:
			result.tick = i
		for k in first[i].size():
			if first[i][k] is Transform3D:
				result.worst = maxf(result.worst, first[i][k].origin.distance_to(second[i][k].origin))
	return result


# Contract 2. The never-called run is replayed too, so a difference can be
# told apart from solver noise.
func _neutral(side: int) -> void:
	var never := await _neutral_trace(side, false)
	var replay := await _neutral_trace(side, false)
	var zero := await _neutral_trace(side, true)
	var control := _compare(never, replay)
	var result := _compare(never, zero)
	_note("neutral side=%d ticks=%d control_first_diff=%d control_worst_m=%.6f zero_first_diff=%d zero_worst_m=%.6f" % [
		side, never.size(), control.tick, control.worst, result.tick, result.worst])
	_check(control.tick < 0, "harness replay is deterministic", [side, control])
	_check(never.size() == zero.size() and result.tick < 0, "neutral sticks byte-identical", [side, result])


# Contract 3, plus strike spacing while whirling.
func _whirl(side: int) -> void:
	for spin in [1, -1]:
		await _grab(side)
		var s := {"last": _rel(), "turn": 0.0, "lost": -1, "finite": true, "low": INF,
			"hp": b.health, "hits": []}
		await _go(1.5, func(i):
			rs = Vector2.from_angle(PI / 2 + spin * TAU * 2.0 * (i + 1) / hz)
			var now := _rel()
			s.turn += s.last.angle_to(now)
			s.last = now
			if (a.carrying != b or b.held_by != a) and s.lost < 0:
				s.lost = i
			s.finite = s.finite and _finite()
			s.low = minf(s.low, _lowest(b))
			if b.health < s.hp:
				s.hits.append([i, s.hp - b.health])
				s.hp = b.health)
		var revs: float = s.turn * spin / TAU
		_note("whirl side=%d spin=%d revs=%.2f lowest_y=%.3f hits[tick,dmg]=%s" % [side, spin, revs, s.low, s.hits])
		_check(revs >= 2.0, "load whirls two revolutions", [side, spin, revs])
		_check(s.lost < 0, "hold survives whirl", [side, spin, s.lost])
		_check(s.finite, "finite whirl", [side, spin])
		_check(s.low > -.05, "no floor fall-through while whirling", [side, spin, s.low])
		_check_hits(s.hits, "whirl", side)


func _check_hits(hits: Array, label: String, side: int) -> void:
	for n in hits.size():
		_check(hits[n][1] >= 2 and hits[n][1] <= 5, label + " damage 2-5", [side, hits[n]])
		if n:
			var gap: float = float(hits[n][0] - hits[n - 1][0]) / hz
			_check(gap >= HeldLoad.COOLDOWN - .0001, label + " strikes 0.65 s apart", [side, gap])


# Contract 4. Slow alternation gives separate strikes, fast alternation
# presses on the cooldown.
func _slam(side: int) -> void:
	for half: float in [.5, .25]:
		await _grab(side)
		rs = Vector2(0, 1)
		await _go(.5)
		var s := {"hp": b.health, "hits": [], "lost": false, "low": INF, "meter": 0.0, "at_hit": []}
		var meter := b._escape_meter
		await _go(6.0, func(i):
			rs = Vector2(0, -1 if int(float(i) / hz / half) % 2 == 0 else 1)
			s.lost = s.lost or a.carrying != b or b.held_by != a
			s.low = minf(s.low, _lowest(b))
			s.meter = maxf(s.meter, absf(b._escape_meter - meter))
			if b.health < s.hp:
				s.hits.append([i, s.hp - b.health])
				s.at_hit.append(snappedf(_lowest(b), .001))
				s.hp = b.health)
		_note("slam side=%d half=%.2f strikes=%d hp=%d lowest_y=%.3f hits[tick,dmg]=%s low_at_hit=%s" % [
			side, half, s.hits.size(), b.health, s.low, s.hits, s.at_hit])
		if half >= .5:
			_check(s.hits.size() >= 2, "up-down slams strike the floor", [side, half, s.hits.size()])
		else:
			_check(s.hits.size() >= 1, "fast up-down slams strike the floor", [side, half, s.hits.size()])
		_check_hits(s.hits, "slam", side)
		_check(not s.lost, "hold survives slam", [side, half])
		_check(s.meter == 0.0, "slam leaves escape meter", [side, half, s.meter])
		_check(s.low > -.05, "no floor fall-through while slamming", [side, half, s.low])


func _gentle(side: int) -> void:
	# Lower the load slowly round either side, then leave it at the bottom.
	for way in [1, -1]:
		await _grab(side)
		rs = Vector2(0, 1)
		await _go(.5)
		var s := {"low": INF}
		var watch := func(_i): s.low = minf(s.low, _lowest(b))
		await _go(4.0, func(i):
			rs = Vector2.from_angle(PI / 2 - way * PI * minf(1.0, float(i + 1) / (4.0 * hz)))
			watch.call(i))
		var lowered := b.health
		rs = Vector2(0, -1)
		await _go(3.0, watch)
		_note("gentle side=%d way=%d hp_after_lower=%d hp_after_rest=%d lowest_y=%.3f" % [
			side, way, lowered, b.health, s.low])
		_check(a.carrying == b, "gentle hold survives", [side, way])
		_check(lowered == 100, "gentle lowering does no damage", [side, way, lowered])
		_check(b.health == lowered, "resting load does no damage", [side, way, b.health])
		_check(s.low < .35, "gentle load reaches the floor region", [side, way, s.low])


## Gap between the soles, signed so that crossed feet read negative.
func _stance() -> float:
	var at := func(part: String) -> float:
		return a.bodies[part].to_global(Vector3.DOWN * 53.5 * Fighter.PX).x
	return at.call("ShinL") - at.call("ShinR")


# The hips follow the hands down (4FBm7 225.2-225.8 s: a deep lunge or squat
# with the load at the belt or lower, standing again once it is at the chest).
func _dip(side: int) -> void:
	await _grab(side)
	rs = Vector2(0, 1)
	await _go(.8)
	var tall := a.pelvis.global_position.y
	rs = Vector2(0, -1)
	var s := {"half": -1.0, "low": INF}
	await _go(1.0, func(i):
		if s.half < 0 and a.pelvis.global_position.y < tall - .12:
			s.half = float(i + 1) / hz
		s.low = minf(s.low, _lowest(b)))
	var squat := a.pelvis.global_position.y
	var kept := a.carrying == b
	var wide := _stance()
	rs = Vector2(0, 1)
	await _go(.8)
	var back := a.pelvis.global_position.y
	var narrow := _stance()
	_note("dip side=%d tall=%.3f squat=%.3f back=%.3f half_s=%.3f load_low=%.3f stance=%.3f/%.3f" % [side, tall, squat, back, s.half, s.low, wide, narrow])
	_check(wide > .42 * 1.70 and wide < .54 * 1.70, "holder lunges under a low load", [side, wide])
	_check(narrow > 0 and narrow < .17 * 1.70, "feet come back under a raised load", [side, narrow])
	_check(kept and a.carrying == b, "hold survives the dip", side)
	_check(tall - squat >= .24 and squat > .30, "hips sink with a low load", [side, tall, squat])
	_check(s.half > 0 and s.half <= .35, "hips sink quickly", [side, s.half])
	_check(s.low < .25, "low load reaches the floor", [side, s.low])
	_check(absf(back - tall) < .05, "hips rise with the load", [side, tall, back])


## However the load is lost out of a lunge, the feet come back under the belt.
func _lunge_ends(side: int) -> void:
	await _pair(side, 3.0)
	await _go(1.0)
	var idle := _stance()
	for way in ["escape", "ko", "drop", "throw"]:
		await _grab(side)
		rs = Vector2(0, -1)
		await _go(.7)
		var wide := _stance()
		match way:
			"escape":
				b._escape_meter = 1.0
			"ko":
				b.health = 1
				b._take_slam(a, 5) # what a hard landing on the floor calls
			"drop":
				a._drop()
			"throw":
				rs = Vector2.ZERO
				a.press(&"throw", Vector2(side, 0))
		await _go(1.0)
		rs = Vector2.ZERO
		_check(a.carrying == null, "load is gone", [side, way])
		_check(wide > .30 * 1.70, "was in a lunge before " + way, [side, wide])
		await _go(1.0)
		_note("lunge ends side=%d %s stance=%.3f/%.3f idle=%.3f belt=%.3f" % [side, way, wide, _stance(), idle, a.pelvis.global_position.y])
		_check(_stance() > 0 and _stance() < maxf(idle, .22) + .06, "feet come back after " + way, [side, wide, _stance(), idle])
		_check(not a.knocked_down and a.pelvis.global_position.y > .38 * 1.70, "stands after " + way, [side, a.pelvis.global_position.y])
		_check(not a._stepped, "legs are free again after " + way, side)


## A wall behind and a rival pressing in front cannot keep the legs held apart.
func _lunge_pressed(side: int) -> void:
	await _grab(side)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(.4, 3, 5)
	wall.add_child(shape)
	wall.position = Vector3(a.pelvis.global_position.x - side * .62, 1.5, 0)
	lab.add_child(wall)
	rs = Vector2(0, -1)
	await _go(.7)
	_check(a._stepped, "was in a lunge by the wall", side)
	b._escape_meter = 1.0
	await _go(.3)
	rs = Vector2.ZERO
	b.set_move(-side)
	await _go(1.6)
	_note("lunge pressed side=%d stance=%.3f gap=%.3f stepped=%s" % [side, _stance(),
			absf(b.pelvis.global_position.x - a.pelvis.global_position.x), a._stepped])
	_check(a.carrying == null and not a._stepped, "legs are free again between wall and rival", side)
	# The rival above only just touches. Hold one foot out for certain: the time
	# limit alone has to free the legs.
	await _grab(side)
	rs = Vector2(0, -1)
	await _go(.7)
	a._drop()
	rs = Vector2.ZERO
	var s := {"held": 0.0}
	await _go(Fighter.STEP_BACK + .3, func(_i):
		if a._stepped:
			s.held += 1.0 / hz
			a._plants[6] = Vector3(a.pelvis.global_position.x - .40, a._ground_y, a.bodies.ShinR.global_position.z))
	_note("lunge foot held out side=%d for %.2f s stepped=%s" % [side, s.held, a._stepped])
	_check(s.held > .8 and not a._stepped, "a foot held out frees the legs in time", [side, s.held])


## Straight from a lost load into a Free Pose squat: the trunk leans in smoothly.
func _lunge_to_pose(side: int) -> void:
	await _grab(side)
	rs = Vector2(0, -1)
	await _go(.7)
	b._escape_meter = 1.0
	await _go(.1)
	ls = Vector2(0, -1)
	var s := {"last": INF, "jump": 0.0, "ticks": 0}
	await _go(1.2, func(_i):
		a.free_pose = a.pose_ready()
		if not a.free_pose or a._last_angles.is_empty():
			return
		var lean: float = a._last_angles[1]
		if s.ticks > .15 * hz: # past the hand-over from the hold
			s.jump = maxf(s.jump, absf(angle_difference(s.last, lean)) * hz / 60.0)
		s.last = lean
		s.ticks += 1)
	a.free_pose = false
	_note("lunge to pose side=%d ticks=%d worst_trunk_step_deg=%.1f stepped=%s" % [side, s.ticks, rad_to_deg(s.jump), a._stepped])
	_check(s.ticks > .5 * hz and not a._stepped, "Free Pose follows a lunge", [side, s.ticks])
	_check(rad_to_deg(s.jump) <= 6.0, "no trunk jump out of a lunge", [side, rad_to_deg(s.jump)])


## A lunge keeps each foot on its own ground: a slope, a wall and a ledge.
func _lunge_ground(side: int) -> void:
	for kind in ["slope", "wall", "ledge"]:
		await _grab(side)
		var x := a.pelvis.global_position.x
		match kind:
			"slope":
				var tilt := Basis(Vector3.BACK, deg_to_rad(10))
				ground.transform = Transform3D(tilt, Vector3(x, 0, 0) + tilt * Vector3(0, -.5, 0))
			"wall":
				var wall := StaticBody3D.new()
				var shape := CollisionShape3D.new()
				shape.shape = BoxShape3D.new()
				shape.shape.size = Vector3(.4, .5, 5)
				wall.add_child(shape)
				wall.position = Vector3(x + side * (.28 + .2), .25, 0)
				lab.add_child(wall)
			"ledge":
				ground.position.x = x + side * (.25 - 45)
		await _go(.5)
		x = a.pelvis.global_position.x
		rs = Vector2(0, -1)
		await _go(1.0)
		var soles := []
		for part in ["ShinL", "ShinR"]:
			soles.append(a.bodies[part].to_global(Vector3.DOWN * 53.5 * Fighter.PX))
		var ahead := maxf((soles[0].x - x) * side, (soles[1].x - x) * side)
		var ahead_by := (a.pelvis.global_position.x - x) * side
		var moved := absf(ahead_by)
		var off := 0.0
		if kind == "slope":
			# Clearance of the round end of each shin, which is what touches.
			for part in ["ShinL", "ShinR"]:
				var hull: CollisionShape3D = a.bodies[part].get_child(0)
				var end := hull.to_global(Vector3.DOWN * (hull.shape.height * .5 - hull.shape.radius))
				var gap: float = (ground.transform.affine_inverse() * end).y - .5 - hull.shape.radius
				_note("slope %s clearance=%.3f" % [part, gap])
				off = maxf(off, absf(gap))
		_note("lunge on %s side=%d stance=%.3f ahead=%.3f hip_moved=%.3f off_ground=%.3f" % [kind, side, _stance(), ahead, moved, off])
		_check(a.carrying == b and a.grounded and not a.knocked_down, "keeps footing on a " + kind, side)
		# The captive lies across the feet and needs room beside a wall.
		_check(ahead_by < .15 and ahead_by > (-.20 if kind == "wall" else -.15), "hips stay put on a " + kind, [side, ahead_by])
		var settled := a.pelvis.global_position.x
		await _go(2.0)
		_check(absf(a.pelvis.global_position.x - settled) < .05, "hips do not creep on a " + kind, [side, a.pelvis.global_position.x - settled])
		if kind == "slope":
			_check(off < .04 and _stance() > .34 * 1.70, "both soles rest on the slope", [side, off, _stance()])
		else:
			_check(ahead < .32, "foot stops at the " + kind, [side, ahead])


func _regrab(side: int, rest: Vector2, label: String) -> void:
	_check(a._load.mix == 0.0, label + " clears load mix", [side, a._load.mix])
	rs = Vector2.ZERO
	b.free()
	await _go(2.0)
	b = Fighter.new()
	b.facing = -a.facing
	b.position = Vector3(a.pelvis.global_position.x + .86 * a.facing, 0, 0)
	lab.add_child(b)
	await _go(.5)
	a.press(&"grab", Vector2(a.facing, 0))
	await _go(1.2)
	_check(a.carrying == b, label + " second grab", side)
	var now := _rel()
	now.x *= a.facing * side
	_note("%s regrab side=%d first=%s second=%s mix=%.3f" % [label, side, rest, now, a._load.mix])
	_check(a._load.mix == 0.0, label + " second grab mix zero", [side, a._load.mix])
	_check(now.distance_to(rest) < .12, label + " second grab starts from normal hold", [side, rest, now])


func _circle(i: int) -> void:
	rs = Vector2.from_angle(PI / 2 - TAU * 2.0 * i / hz)


# Contract 5, escape.
func _escape_and_regrab(side: int) -> void:
	await _grab(side)
	var rest := _rel()
	await _go(.6, _circle)
	_check(a._load.mix > .9, "load is being swung", [side, a._load.mix])
	for tap in 4:
		b.press(&"punch")
		await _go(6.0 / 60, _circle)
		if tap < 3:
			_check(a.carrying == b and b.held_by == a and is_equal_approx(b._escape_meter, (tap + 1) * .25),
				"struggle while swung", [side, tap, b._escape_meter])
	_check(not is_instance_valid(a.carrying) and not is_instance_valid(b.held_by),
		"four presses escape while swung", [side, b._escape_meter])
	_check(_finite(), "finite after escape", side)
	await _regrab(side, rest, "escape")


# Contract 5, drop.
func _drop_and_regrab(side: int) -> void:
	await _grab(side)
	var rest := _rel()
	rs = Vector2(side, 0)
	await _go(.6)
	_check(a._load.mix > .9, "load is extended", [side, a._load.mix])
	a._drop()
	await _go(.1)
	_check(not is_instance_valid(a.carrying) and not is_instance_valid(b.held_by), "drop releases", side)
	await _regrab(side, rest, "drop")


## Press throw from the current hold and return the launch velocity, with the
## release tick's gravity added back as in phase_d_combat_grab_test.gd.
func _release(aim: Vector2, during := Callable()) -> Vector3:
	a.press(&"throw", aim)
	for i in hz:
		if during.is_valid():
			during.call(i)
		await _frame()
		if not is_instance_valid(a.carrying):
			# Gravity follows the launch direction, not the pressed aim.
			var v := b._velocity()
			var gravity := 12.46 if v.y > 8.0 else 20.0
			return v + Vector3.UP * gravity / hz
	_check(false, "throw released", aim)
	return Vector3.ZERO


func _check_retail(v: Vector3, aim: Vector2, side: int, label: String) -> void:
	var want := Vector2(signf(aim.x) * 11.92, 4.64)
	if aim.y > 0:
		want = Vector2(0, 9.92)
	elif aim.y < 0:
		want = aim.normalized() * 12.51
	_note("throw %s side=%d aim=%s launch=(%.3f, %.3f) speed=%.3f want_speed=%.3f" % [
		label, side, aim, v.x, v.y, Vector2(v.x, v.y).length(), want.length()])
	_check(absf(Vector2(v.x, v.y).length() - want.length()) < .01, "reference throw speed " + label,
		[side, aim, v.length()])
	_check(Vector2(v.x, v.y).distance_to(want) < .15, "reference throw direction " + label, [side, aim, v])


# Contract 6.
func _throws(side: int) -> void:
	# Away from the facing, up, and down on the away side.
	for aim: Vector2 in [Vector2(-side, 0), Vector2(0, 1), Vector2(-side, -1), Vector2(side, 0)]:
		for mode in ["rest", "swung", "flicked"]:
			await _grab(side)
			if mode == "swung":
				await _go(1.0, _circle)
				rs = Vector2.ZERO
			elif mode == "flicked":
				# Swing to the far side, then whip toward the aim and throw.
				rs = -aim.normalized() if aim.y == 0 else Vector2(side, 0)
				await _go(.6)
				rs = aim.normalized()
				await _go(.1)
			var v := await _release(aim)
			_check_retail(v, aim, side, mode)
			if aim.x != 0:
				_check(v.x * aim.x > 0, "throw goes toward aim", [side, aim, mode, v])


func _after_release(side: int, change: bool) -> Array[Vector3]:
	await _grab(side)
	await _release(Vector2(side, 0))
	var trace: Array[Vector3] = []
	if change:
		rs = Vector2(-side, 0)
	for i in 12 * step:
		await _frame()
		trace.append(_center(b))
		trace.append(b._velocity())
	return trace


# Contract 7, throws. The left stick aims, the right one only moves the load.
func _reaim(side: int) -> void:
	for stick in ["rs", "ls"]:
		for aim: Vector2 in [Vector2(-side, 0), Vector2(0, 1)]:
			await _grab(side)
			var v := await _release(Vector2(side, 0), func(i):
				if i == 4 * step:
					if stick == "rs":
						rs = aim
					else:
						ls = aim)
			_note("reaim %s side=%d to=%s launch=(%.3f, %.3f)" % [stick, side, aim, v.x, v.y])
			_check_retail(v, aim if stick == "ls" else Vector2(side, 0), side, "reaim_" + stick)
	var base := await _after_release(side, false)
	var moved := await _after_release(side, true)
	var worst := 0.0
	for i in mini(base.size(), moved.size()):
		worst = maxf(worst, base[i].distance_to(moved[i]))
	_note("aim after release side=%d worst_divergence=%.6f" % [side, worst])
	_check(base.size() == moved.size() and worst < .001, "aim after release is ignored", [side, worst])


func _strike_trace(side: int, move: StringName, change: bool) -> Array[Vector3]:
	await _pair(side, 12)
	a.press(move, Vector2(side, 0))
	var trace: Array[Vector3] = []
	for i in 20 * step:
		if change and i >= 2 * step:
			rs = Vector2(0, 1) if i < 8 * step else Vector2(-side, 0)
		await _frame()
		if a.action == move:
			trace.append(a.hand_position() - a.pelvis.global_position)
			trace.append(a._direction)
	return trace


# Contract 7, strikes keep the aim of their press.
func _strike_aim(side: int) -> void:
	var base := await _strike_trace(side, &"punch", false)
	var moved := await _strike_trace(side, &"punch", true)
	var worst := 0.0
	for i in mini(base.size(), moved.size()):
		worst = maxf(worst, base[i].distance_to(moved[i]))
	_note("punch aim side=%d samples=%d/%d worst_divergence=%.6f" % [side, base.size(), moved.size(), worst])
	_check(base.size() > 0 and base.size() == moved.size() and worst < .001,
		"punch ignores stick after press", [side, worst])
	for i in range(1, moved.size(), 2):
		if not moved[i].is_equal_approx(Vector3(side, 0, 0)):
			_check(false, "punch direction fixed", [side, i, moved[i]])
			break


# Contract 8.
func _run_load(rate: int, side: int, agility: float) -> Array[Vector2]:
	var load_state := HeldLoad.new()
	var places: Array[Vector2] = []
	var fastest := 0.0
	var hardest := 0.0
	# Stick samples are held on a 60 Hz grid so both rates see one input.
	for i in 360:
		var stick := Vector2.ZERO
		if i < 40:
			stick = Vector2.RIGHT
		elif i < 80:
			stick = Vector2(0, 1)
		elif i < 120:
			stick = Vector2.LEFT
		elif i < 180:
			stick = Vector2.from_angle(PI / 2 + TAU * 2.0 * i / 60)
		elif i < 220:
			stick = Vector2(0, -1)
		elif i < 250:
			stick = Vector2.ZERO
		elif i < 290:
			stick = Vector2(.3, -.3)
		else:
			stick = Vector2(0, 1)
		stick.x *= side
		for k in rate / 60:
			load_state.tick(1.0 / rate, stick, agility)
			fastest = maxf(fastest, load_state.speed.length())
			hardest = maxf(hardest, load_state.push.length())
		# What _carry chases. A goal with no weight left does not move the body.
		places.append(HeldLoad.REST.lerp(load_state.at, load_state.mix))
		if not (load_state.at.is_finite() and load_state.speed.is_finite() and is_finite(load_state.mix)):
			_check(false, "finite load state", [rate, side, i])
			break
	_check(fastest <= HeldLoad.SPEED * agility + .001 and hardest <= HeldLoad.SLEW * agility + .001,
			"load goal has bounded speed and acceleration", [rate, side, agility, fastest, hardest])
	return places


func _pure_load() -> void:
	for side in [1, -1]:
		for agility: float in [1.0, .5]:
			var slow := _run_load(60, side, agility)
			var fast := _run_load(120, side, agility)
			var worst := 0.0
			for i in mini(slow.size(), fast.size()):
				worst = maxf(worst, slow[i].distance_to(fast[i]))
			var final := slow[-1].distance_to(fast[-1])
			_note("pure load side=%d agility=%.1f end_diff_m=%.5f worst_diff_m=%.5f" % [side, agility, final, worst])
			_check(slow.size() == 360 and fast.size() == 360 and worst < .01, "60/120 same path", [side, final, worst])
		for stick: Vector2 in [Vector2.ZERO, Vector2(0, -1), Vector2(-0.0, -1)]:
			for rate in [60, 120]:
				var load_state := HeldLoad.new()
				var ok := true
				for i in rate * 2:
					load_state.tick(1.0 / rate, stick)
					ok = ok and load_state.at.is_finite() and load_state.speed.is_finite() \
							and load_state.push.is_finite() and is_finite(load_state.mix)
				_check(ok, "no NaN for zero or straight-down stick", [side, stick, rate])
				if stick == Vector2.ZERO:
					_check(load_state.mix == 0.0 and load_state.at == HeldLoad.REST and load_state.speed == Vector2.ZERO,
						"zero stick stays inert", [load_state.mix, load_state.at, load_state.speed])
	var bad := []
	for i in range(-2000, 40001):
		var speed := i * .001
		var amount: int = HeldLoad.damage(speed)
		if (speed < 2.5 and amount != 0) or (speed >= 2.5 and (amount < 2 or amount > 5)):
			bad.append([speed, amount])
	_check(bad.is_empty(), "damage curve bounds", bad.slice(0, 4))
	_check(HeldLoad.damage(2.4999) == 0 and HeldLoad.damage(2.5) >= 2 and HeldLoad.damage(1000) == 5,
		"damage curve edges")


# Contract 9.
func _team(side: int) -> void:
	# Teammates cannot be grabbed, so the pair joins one team mid-hold.
	await _grab(side)
	a.team = 1
	b.team = 1
	rs = Vector2(0, 1)
	await _go(.5)
	var s := {"low": INF, "lost": false}
	await _go(4.0, func(i):
		rs = Vector2(0, -1 if (i / (hz / 2)) % 2 == 0 else 1)
		s.low = minf(s.low, _lowest(b))
		s.lost = s.lost or a.carrying != b)
	_note("same team side=%d hp=%d lowest_y=%.3f" % [side, b.health, s.low])
	_check(s.low < .35, "same-team load reaches the floor", [side, s.low])
	_check(b.health == 100, "same team takes no slam damage", [side, b.health])
	_check(not s.lost, "same team hold survives", side)
