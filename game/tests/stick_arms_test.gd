extends SceneTree
## Right-stick arm aiming with empty hands, Free Pose hand control, states that
## ignore the right stick, held non-weapon props and neutral sticks, at both
## tick rates. Held opponents are covered by stick_grab_test.gd and input glue
## by controls_sticks_glue_test.gd.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Actions := preload("res://scripts/input/input_actions.gd")

const AIM_TIME := .4
const BEARING_TOL := 25.0  # deg, hand against stick
const SETTLED_TOL := 25.0  # deg, both rates against the stick bearing itself
const PROP_TOL := 35.0  # deg, a load hangs off the palm
const HAND_SPEED := 15.0  # m/s; a snapped pose would cross the arm span in a tick
const SLIDE := .1
const DIRECTIONS: Array[Vector2] = [Vector2.RIGHT, Vector2(0, 1), Vector2.LEFT,
	Vector2(-.707107, -.707107), Vector2(.707107, -.707107)]

var hz: int
var checks := 0
var failures := 0
var lab: Node3D
var a: Fighter
var b: Fighter
var prop: WeaponProp
var ls := Vector2.ZERO
var rs := Vector2.ZERO
var sticks := true
var posing := false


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
	await physics_frame
	# "-- --only=aim_hands,prop" runs a subset while iterating. The gate runs all.
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	for side in [1, -1]:
		for section: Callable in [_aim_hands, _circle_sweep, _free_pose, _pose_dip, _pose_armed, _pose_air, _handoff, _ignored, _prop, _neutral]:
			if only.is_empty() or String(section.get_method()).trim_prefix("_") in only:
				await section.call(side)
	print("[STICK_ARMS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	if lab:
		lab.free()
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 120:
			printerr("[FAIL] ", label, " ", detail)


func _note(text: String) -> void:
	print("[STICK_ARMS] %d Hz " % hz, text)


# Mirrors the per-tick order of glade_match.gd for one human seat.
func _frame() -> void:
	if sticks:
		a.free_pose = posing and a.action == &"" and not a.carrying and not a.held_by \
				and (ls.length() > .2 or rs.length() > .2)
		if a.free_pose:
			a.pose_sticks = Vector2(90 + rad_to_deg(ls.angle()), -90 - rad_to_deg(rs.angle()))
		a.set_sticks(ls, rs)
		if is_instance_valid(a.held_prop) and not a.free_pose:
			a.set_aim(rs if not rs.is_zero_approx() else ls)
			a.swing_prop(rs, rs.length() > Actions.SWEEP_HEAVY)
	await physics_frame


func _go(seconds: float, each := Callable()) -> void:
	for i in roundi(seconds * hz):
		await _frame()
		if each.is_valid():
			each.call(i)


func _fighter(side: int, x: float) -> Fighter:
	var f := Fighter.new()
	f.facing = side
	f.position.x = x
	lab.add_child(f)
	return f


## Fighter a at the origin. A rival at `gap` metres ahead when gap > 0.
func _setup(side: int, gap := 0.0, item := "") -> void:
	if lab:
		lab.free()
		await physics_frame
	seed(618)
	ls = Vector2.ZERO
	rs = Vector2.ZERO
	sticks = true
	posing = false
	b = null
	prop = null
	lab = Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(90, 1, 5)
	floor_body.position = Vector3.DOWN * .5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	a = _fighter(side, 0)
	if gap > 0:
		b = _fighter(-side, gap * side)
	await _go(.5)
	if item != "":
		prop = load("res://scenes/props/%s.tscn" % item).instantiate()
		prop.position = Vector3(.55 * side, .45, 0)
		lab.add_child(prop)
		await _go(.5)
		a.press(&"grab")
		await _go(1.2)
		_check(a.held_prop == prop and prop.holder == a, "setup pickup", [item, side, gap])


## The palm, where props are pinned. ARM_SPAN is measured to this point.
func _hand(f: Fighter, left: bool) -> Vector3:
	return f.bodies[&"LowerArmL" if left else &"LowerArmR"].to_global(Vector3.DOWN * 21 * Fighter.PX)


func _shoulder(f: Fighter, left: bool) -> Vector3:
	return f._shoulder(7 if left else 3)


func _neck(f: Fighter) -> Vector3:
	return f.bodies.Torso.to_global(f._anchors[2] - f._rest[1])


func _xy(v: Vector3) -> Vector2:
	return Vector2(v.x, v.y)


func _error(want: Vector2, offset: Vector3) -> float:
	return absf(rad_to_deg(angle_difference(want.angle(), _xy(offset).angle())))


func _foot(f: Fighter, id: StringName) -> Vector3:
	var shin: RigidBody3D = f.bodies[id]
	return shin.to_global(Vector3.DOWN * shin.get_child(0).shape.height * .5)


func _finite(f: Fighter) -> bool:
	for body: RigidBody3D in f.bodies.values():
		if not (body.global_position.is_finite() and body.linear_velocity.is_finite()
				and body.angular_velocity.is_finite()):
			return false
	return true


## Watches both hands each tick for snapping and stretched arms.
func _watch_hands(state: Dictionary) -> void:
	for left in [true, false]:
		var now := _hand(a, left) - a.pelvis.global_position
		var key := "l" if left else "r"
		if state.has(key):
			state.speed = maxf(state.speed, now.distance_to(state[key]) * hz)
		state[key] = now
		state.stretch = maxf(state.stretch, _hand(a, left).distance_to(_shoulder(a, left)))


# 1. Empty hands: a hand follows the right stick, feet stay put. In front and
# overhead that is the leading hand, behind the back the rear one.
func _aim_hands(side: int) -> void:
	for d: Vector2 in DIRECTIONS:
		var left := (side > 0) == (d.x * side > -.5)
		await _setup(side)
		await _go(.5)
		var idle := [_hand(a, true) - a.pelvis.global_position, _hand(a, false) - a.pelvis.global_position]
		var feet := [_foot(a, &"ShinL"), _foot(a, &"ShinR")]
		var state := {"speed": 0.0, "stretch": 0.0, "slide": 0.0, "turned": false, "first": -1.0}
		var start := _error(d, _hand(a, left) - _shoulder(a, left))
		var watch := func(i):
			_watch_hands(state)
			state.slide = maxf(state.slide, maxf(absf(_foot(a, &"ShinL").x - feet[0].x),
					absf(_foot(a, &"ShinR").x - feet[1].x)))
			state.turned = state.turned or a.facing != side
			if state.first < 0 and _error(d, _hand(a, left) - _shoulder(a, left)) <= BEARING_TOL:
				state.first = float(i + 1) / hz
		_watch_hands(state)
		rs = d
		await _go(AIM_TIME, watch)
		var at_time := _error(d, _hand(a, left) - _shoulder(a, left))
		await _go(.8, watch)
		var settled := _error(d, _hand(a, left) - _shoulder(a, left))
		var reach := _hand(a, left).distance_to(_shoulder(a, left))
		rs = Vector2.ZERO
		await _go(.8, watch)
		var back := maxf((_hand(a, true) - a.pelvis.global_position).distance_to(idle[0]),
				(_hand(a, false) - a.pelvis.global_position).distance_to(idle[1]))
		var tag := "aim side=%d rs=(%.2f,%.2f)" % [side, d.x, d.y]
		_note("%s err@0.4=%.1f err@1.2=%.1f first_in_tol_s=%.3f reach=%.3f slide=%.3f hand_speed=%.2f release_off=%.3f" % [
			tag, at_time, settled, state.first, reach, state.slide, state.speed, back])
		_check(at_time <= BEARING_TOL, "hand on bearing within 0.4 s " + tag, at_time)
		_check(settled <= SETTLED_TOL, "settled bearing at this rate " + tag, settled)
		# The idle fist can already hang near the bearing. Time only real swings.
		if start > 60:
			_check(state.first < 0 or state.first >= .05, "motors, not a snap " + tag, state.first)
		_check(state.speed <= HAND_SPEED, "bounded hand motion " + tag, state.speed)
		_check(state.stretch <= Fighter.ARM_SPAN * 1.15, "arm not stretched " + tag, state.stretch)
		_check(state.slide <= SLIDE, "feet do not slide " + tag, state.slide)
		_check(not state.turned, "facing unchanged " + tag)
		_check(back <= .12, "release returns to idle " + tag, back)


# 1b. Two full turns of the stick in each sense: no flip, snap or lost footing.
func _circle_sweep(side: int) -> void:
	for spin in [1, -1]:
		await _setup(side)
		var x := a.pelvis.global_position.x
		var state := {"speed": 0.0, "stretch": 0.0, "finite": true}
		await _go(3.0, func(i):
			rs = Vector2.from_angle(spin * TAU * (i + 1) / (1.5 * hz))
			_watch_hands(state)
			state.finite = state.finite and _finite(a))
		var drift := absf(a.pelvis.global_position.x - x)
		_note("circle side=%d spin=%d hand_speed=%.2f stretch=%.3f drift=%.3f" % [
			side, spin, state.speed, state.stretch, drift])
		_check(state.finite, "finite stick circles", [side, spin])
		_check(state.speed <= HAND_SPEED, "no hand snap over stick circles", [side, spin, state.speed])
		_check(state.stretch <= Fighter.ARM_SPAN * 1.15, "arm not stretched in circles", [side, spin, state.stretch])
		_check(drift <= SLIDE and a.facing == side and not a.knocked_down, "stays planted in circles",
				[side, spin, drift, a.facing])


func _pose_trace(side: int, left_stick: Vector2, right_stick: Vector2) -> void:
	await _setup(side)
	posing = true
	ls = left_stick
	rs = right_stick
	await _go(1.0)


## The hand a stick drives in Free Pose: the one on its own side of the screen.
func _posed(left_stick: bool) -> Vector3:
	return _hand(a, not left_stick)


# 2. Free Pose: LS is one hand, RS the other, both in screen space.
func _free_pose(side: int) -> void:
	# Each hand alone, the other stick neutral.
	for left in [true, false]:
		for d: Vector2 in [Vector2.RIGHT, Vector2(0, 1), Vector2.LEFT, Vector2(.707107, -.707107),
				Vector2(-.707107, -.707107)]:
			await _pose_trace(side, d if left else Vector2.ZERO, Vector2.ZERO if left else d)
			var error := _error(d, _posed(left) - _neck(a))
			var full := _posed(left).distance_to(_neck(a))
			await _pose_trace(side, d * .5 if left else Vector2.ZERO, Vector2.ZERO if left else d * .5)
			var half := _posed(left).distance_to(_neck(a))
			var tag := "pose side=%d %s=(%.2f,%.2f)" % [side, "ls" if left else "rs", d.x, d.y]
			_note("%s err=%.1f reach_full=%.3f reach_half=%.3f facing=%d" % [tag, error, full, half, a.facing])
			_check(error <= BEARING_TOL, "hand on stick bearing " + tag, error)
			_check(full - half >= .07, "reach scales with deflection " + tag, [full, half])
			_check(a.facing == side, "pose keeps facing " + tag, a.facing)
	# Move one stick while the other holds. The held hand must stay.
	for moving_left in [true, false]:
		await _setup(side)
		posing = true
		var held := Vector2(1 if moving_left else -1, 0)
		ls = Vector2(0, 1) if moving_left else held
		rs = held if moving_left else Vector2(0, 1)
		await _go(1.0)
		var rest := _posed(not moving_left) - _neck(a)
		var start := _posed(moving_left) - _neck(a)
		var state := {"drift": 0.0, "travel": 0.0, "speed": 0.0, "stretch": 0.0}
		for d: Vector2 in [Vector2(-held.x, 0), Vector2(0, -1), Vector2(0, 1)]:
			if moving_left:
				ls = d
			else:
				rs = d
			await _go(.7, func(_i):
				_watch_hands(state)
				state.drift = maxf(state.drift, (_posed(not moving_left) - _neck(a)).distance_to(rest))
				state.travel = maxf(state.travel, (_posed(moving_left) - _neck(a)).distance_to(start)))
		_note("independence side=%d moving=%s other_drift=%.3f moved_travel=%.3f hand_speed=%.2f" % [
			side, "ls" if moving_left else "rs", state.drift, state.travel, state.speed])
		_check(state.travel >= .3, "moved hand travels", [side, moving_left, state.travel])
		_check(state.drift <= .12, "other hand stays", [side, moving_left, state.drift])
		_check(state.speed <= HAND_SPEED, "bounded pose motion", [side, moving_left, state.speed])
		ls = Vector2.ZERO
		rs = Vector2.ZERO
		await _go(.8)
		_check(not a.free_pose and a._pose_left == Vector2.ZERO and a._pose_right == Vector2.ZERO,
				"pose releases", [side, a._pose_left, a._pose_right])


# 3. The belt rides on the mean height of the hands: 4FBm7 364-390 s, belt =
# min(.52, .28 + .27 * hands) in body heights, about .04 either way. Down in
# .12 s, up in .16 s.
func _pose_dip(side: int) -> void:
	await _setup(side)
	posing = true
	var h := Fighter.H
	# 4FBm7 373.783 s: arms spread, each hand about .46 h out from the neck.
	ls = Vector2.LEFT
	rs = Vector2.RIGHT
	await _go(1.0)
	var spread := [(_neck(a) - _posed(true)).x / h, (_posed(false) - _neck(a)).x / h]
	_note("spread side=%d out_h=%s" % [side, spread])
	_check(spread.min() >= .33, "sticks apart open the arms", [side, spread])
	# 4FBm7 372.117 s: both arms up in a straight V.
	ls = Vector2(-.72, .69)
	rs = Vector2(.72, .69)
	await _go(1.0)
	for left in [true, false]:
		var reach := _posed(left).distance_to(_shoulder(a, not left)) / Fighter.ARM_SPAN
		_note("raised side=%d %s reach=%.2f" % [side, "ls" if left else "rs", reach])
		var arm := 3 if left else 7
		var elbow := absf(rad_to_deg(angle_difference(a._parts[arm].rotation.z, a._parts[arm + 1].rotation.z)))
		_check(reach >= .97 and elbow <= 20.0, "raised arm is straight", [side, left, reach, elbow])
	# A held pose holds still from every start. Overshooting the shoulder stop
	# used to send the arm round without end.
	for goal: Array in [[Vector2(-.72, .69), Vector2(.60, .80)], [Vector2(-1, .05), Vector2(.60, .80)],
			[Vector2(-.3, .95), Vector2(.3, .95)], [Vector2.LEFT, Vector2.RIGHT]]:
		for from: Array in [[Vector2.ZERO, Vector2.ZERO], [Vector2(0, -1), Vector2(0, -1)], [Vector2(1, .3), Vector2(-1, .3)]]:
			ls = from[0]
			rs = from[1]
			await _go(.5)
			ls = goal[0]
			rs = goal[1]
			await _go(.8)
			var held := [_posed(true) - _neck(a), _posed(false) - _neck(a)]
			var still := {"worst": 0.0}
			await _go(.8, func(_i):
				still.worst = maxf(still.worst, maxf((_posed(true) - _neck(a)).distance_to(held[0]),
						(_posed(false) - _neck(a)).distance_to(held[1]))))
			if still.worst > .06:
				_note("unsteady side=%d from=%s to=%s drift=%.3f" % [side, from, goal, still.worst])
			_check(still.worst <= .10, "held pose is steady", [side, from, goal, still.worst])
	ls = Vector2(0, 1)
	rs = Vector2(0, 1)
	await _go(1.0)
	var tall := a.pelvis.global_position.y / h
	var feet := [_foot(a, &"ShinL").x, _foot(a, &"ShinR").x]
	var down := Vector2(0, -1)
	ls = down
	rs = down
	var s := {"drop": -1.0, "rise": -1.0}
	var falls := {"hands": [], "hips": []}
	await _go(.8, func(i):
		falls.hands.append((_hand(a, true).y + _hand(a, false).y) * .5)
		falls.hips.append(a.pelvis.global_position.y)
		if s.drop < 0 and a.pelvis.global_position.y / h < tall - .15:
			s.drop = float(i + 1) / hz)
	# When each is half way down. Film has the hands a frame or two ahead.
	var half := []
	for part: String in ["hands", "hips"]:
		var path: Array = falls[part]
		var middle: float = (path[0] + path.back()) * .5
		half.append(path.find_custom(func(y: float) -> bool: return y < middle) / float(hz))
	_note("half way down side=%d hands=%.3f hips=%.3f s" % [side, half[0], half[1]])
	var low := a.pelvis.global_position.y / h
	var hands := (_hand(a, true).y + _hand(a, false).y) * .5 / h
	var drift := maxf(absf(_foot(a, &"ShinL").x - feet[0]), absf(_foot(a, &"ShinR").x - feet[1]))
	ls = Vector2(0, 1)
	rs = Vector2(0, 1)
	await _go(.8, func(i):
		if s.rise < 0 and a.pelvis.global_position.y / h > tall - .05:
			s.rise = float(i + 1) / hz)
	var back := a.pelvis.global_position.y / h
	rs = down
	await _go(.8)
	var mixed := a.pelvis.global_position.y / h
	_note("dip side=%d tall=%.3f low=%.3f back=%.3f mixed=%.3f hands_low=%.3f drop_s=%.3f rise_s=%.3f foot_drift=%.3f" % [
			side, tall, low, back, mixed, hands, s.drop, s.rise, drift])
	# Letting go of a squat: no hop, no slide, back to the idle height.
	ls = down
	rs = down
	await _go(.8)
	feet = [_foot(a, &"ShinL").x, _foot(a, &"ShinR").x]
	ls = Vector2.ZERO
	rs = Vector2.ZERO
	var free := {"top": 0.0, "slide": 0.0, "air": 0}
	await _go(1.0, func(_i):
		free.top = maxf(free.top, a.pelvis.global_position.y)
		free.slide = maxf(free.slide, maxf(absf(_foot(a, &"ShinL").x - feet[0]), absf(_foot(a, &"ShinR").x - feet[1])))
		free.air += int(not a.grounded))
	var rest := a.pelvis.global_position.y
	_note("release side=%d rest=%.3f %s" % [side, rest, free])
	_check(free.air == 0 and free.top - rest < .06, "no hop on release", [side, rest, free])
	_check(free.slide < .2, "feet stay on release", [side, free])
	_check(tall >= .47 and tall <= .55, "hands up stands tall", [side, tall])
	_check(low >= .22 and low <= .33, "hands down drops the hips", [side, low])
	_check(hands <= .24, "low hands come near the floor", [side, hands])
	_check(s.drop > 0 and s.drop <= .25 and s.rise > 0 and s.rise <= .32, "dip is quick", [side, s.drop, s.rise])
	_check(absf(back - tall) < .02, "dip returns", [side, tall, back])
	# 4FBm7 389.90 and 390.00 s: one hand up, one on the floor, belt .43 to .45 H.
	_check(mixed >= .40 and mixed <= .47, "one hand low dips part way", [side, low, mixed, tall])
	_check(drift <= .15 * h, "feet stay near the spot", [side, drift])
	_check(_finite(a), "finite dip", side)


## Free Pose works with a weapon in hand. The right stick moves the hand that holds it.
func _pose_armed(side: int) -> void:
	await _setup(side, 0, "nunchaku")
	if not is_instance_valid(a.held_prop):
		return
	posing = true
	var left: bool = a.held_prop._hand == a.bodies.LowerArmL
	var at := []
	for d: Vector2 in [Vector2(.3, .95), Vector2(.3, -.95)]:
		ls = Vector2.LEFT
		rs = d
		await _go(1.0)
		at.append([(_hand(a, left) - _neck(a)).y, (_hand(a, not left) - _neck(a)).y])
	_note("armed pose side=%d holds_left=%s heights=%s" % [side, left, at])
	_check(a.held_prop == prop, "Free Pose keeps the weapon", side)
	_check(at[0][0] - at[1][0] > .4, "right stick moves the armed hand", [side, at])
	_check(absf(at[0][1] - at[1][1]) < .2, "other hand stays with the left stick", [side, at])


## The hip rule lets go in the air and takes over again on the floor.
func _pose_air(side: int) -> void:
	await _setup(side)
	posing = true
	ls = Vector2(0, -1)
	rs = Vector2(0, -1)
	await _go(.6)
	var low := a.pelvis.global_position.y
	a.press(&"jump")
	var s := {"top": 0.0, "air": 0, "held": 0}
	await _go(1.8, func(_i):
		s.top = maxf(s.top, a.pelvis.global_position.y)
		if not a.grounded:
			s.air += 1
			s.held += int(a._dip_now != Vector2.ZERO))
	_note("air pose side=%d low=%.3f top=%.3f air=%d back=%.3f" % [side, low, s.top, s.air, a.pelvis.global_position.y])
	_check(s.air > 0 and s.top > low + .8, "jumps out of a low pose", [side, s])
	_check(s.held <= 1, "no hip rule in the air", [side, s])
	_check(a.grounded and not a.knocked_down and absf(a.pelvis.global_position.y - low) < .05, "lands back in the pose", [side, low])


## Arm goals through a punch or a stagger, entered from a held stick or not.
func _handoff_trace(side: int, state: String, held: bool, pose: bool) -> Array:
	await _setup(side, 3.0)
	posing = pose
	if held:
		ls = Vector2(-.72, .69) if pose else Vector2.ZERO
		rs = Vector2(.72, .69)
	await _go(.8)
	if state == "punch":
		a.press(&"punch", Vector2(side, 0))
	else:
		a.spawn_shield = 0.0
		var tier := Fighter.HitTier.HEAVY_STAGGER if state == "heavy" else Fighter.HitTier.LIGHT
		a.receive_hit(b, 5, Vector3(-side * 2, .5, 0), false, false, tier)
	var trace := []
	for i in roundi(.2 * hz):
		await _frame()
		# The clip cross-fade takes four 60 Hz ticks.
		if i >= 6 * hz / 60 and (a.action == &"punch" if state == "punch" else a.in_hitstun()):
			trace.append([3, 4, 7, 8].map(func(k): return angle_difference(a._last_angles[1], a._last_angles[k])))
	return trace


# 4. A held stick gives the arms up to strikes and flinches at once, and an
# arm whose own stick rests does not copy the other one.
func _handoff(side: int) -> void:
	for state in ["punch", "light", "heavy"]:
		var base := await _handoff_trace(side, state, false, false)
		for pose in [true, false]:
			var moved := await _handoff_trace(side, state, true, pose)
			var worst := 0.0
			for i in mini(base.size(), moved.size()):
				for k in 4:
					worst = maxf(worst, absf(rad_to_deg(angle_difference(base[i][k], moved[i][k]))))
			_note("handoff side=%d %s pose=%s samples=%d/%d worst_deg=%.1f" % [side, state, pose, base.size(), moved.size(), worst])
			_check(base.size() > 0 and moved.size() > 0 and worst <= 12.0, "stick gives way to " + state, [side, pose, worst])
	# The body too: a punch out of any held stick lands like one from rest, near
	# the edge of its range as well.
	for move: StringName in [&"punch", &"heavy_punch"]:
		for gap: float in [.8, .95]:
			var base := []
			for stick: Array in [[false, Vector2.ZERO], [true, Vector2(.72, .69)], [false, Vector2(.72, .69)],
					[false, Vector2(-.72, .69)], [false, Vector2.LEFT], [false, Vector2.RIGHT],
					[false, Vector2(-.707, -.707)], [false, Vector2(.707, -.707)], [false, Vector2.UP * -1]]:
				await _setup(side, gap)
				posing = stick[0]
				ls = Vector2(-stick[1].x, stick[1].y) if posing else Vector2.ZERO
				rs = stick[1]
				await _go(.8)
				var full := b.health
				var landed := {"at": -1.0}
				a.press(move, Vector2(side, 0))
				await _go(.6, func(i):
					if landed.at < 0 and b.health < full:
						landed.at = float(i + 1) / hz)
				var got := [landed.at, full - b.health]
				if base.is_empty():
					base = got
					_note("%s side=%d gap=%.2f from rest [s, damage]=%s" % [move, side, gap, got])
					_check(gap > .8 or got[1] > 0, "punch from rest lands", [side, move, got])
					continue
				_note("%s side=%d gap=%.2f from %s [s, damage]=%s" % [move, side, gap, stick, got])
				_check(got[1] == base[1] and absf(got[0] - base[0]) <= .035, "punch lands from a held stick",
						[side, move, gap, stick, base, got])
	for left in [true, false]:
		var idle := []
		for d: Vector2 in [Vector2(0, 1), Vector2(1 if left else -1, 0), Vector2(0, -1)]:
			await _pose_trace(side, Vector2.ZERO if left else d, d if left else Vector2.ZERO)
			idle.append(_posed(left) - _shoulder(a, not left))
		var spread := maxf(idle[0].distance_to(idle[1]), idle[0].distance_to(idle[2]))
		_note("idle arm side=%d %s spread=%.3f" % [side, "ls" if left else "rs", spread])
		_check(spread <= .15, "resting stick leaves its arm alone", [side, left, spread])


func _snapshot(f: Fighter) -> Array:
	var state := []
	for body: RigidBody3D in f.bodies.values():
		state.append_array([body.global_transform, body.linear_velocity, body.angular_velocity])
	if prop:
		state.append_array([prop.global_transform, prop.linear_velocity, prop.angular_velocity])
	return state


func _first_difference(first: Array, second: Array) -> int:
	if first.size() != second.size():
		return mini(first.size(), second.size())
	for i in first.size():
		if var_to_bytes(first[i]) != var_to_bytes(second[i]):
			return i
	return -1


func _worst(one: Array, two: Array) -> float:
	var worst := 0.0
	for k in one.size():
		if one[k] is Transform3D:
			worst = maxf(worst, one[k].origin.distance_to(two[k].origin))
	return worst


## Enter a state, then apply `stick` only while it lasts and trace the subject.
func _state_trace(side: int, state: String, stick: Vector2) -> Array:
	await _setup(side, .86 if state == "held" else 3.0)
	var subject := a
	var inside := Callable()
	match state:
		"punch":
			a.press(&"punch")
			inside = func(): return a.action == &"punch"
		"hitstun", "down":
			a.spawn_shield = 0.0
			var tier := Fighter.HitTier.HEAVY_STAGGER if state == "hitstun" else Fighter.HitTier.LAUNCH
			a.receive_hit(b, 10, Vector3(-side * 4, 2, 0), false, false, tier)
			if state == "hitstun":
				inside = func(): return a.in_hitstun()
			else:
				inside = func(): return a.knocked_down
		"held":
			# The rival grabs; the stick belongs to the captive.
			b.press(&"grab", Vector2(-side, 0))
			await _go(1.2)
			inside = func(): return a.held_by == b
	for i in hz:
		if inside.call():
			break
		await _frame()
	_check(inside.call(), "setup state " + state, side)
	var trace := []
	for i in roundi(1.0 * hz):
		if not inside.call():
			break
		rs = stick
		await _frame()
		trace.append(_snapshot(subject))
	return trace


# 3. RS changes nothing while the fighter cannot use the arms.
func _ignored(side: int) -> void:
	for state: String in ["punch", "hitstun", "down", "held"]:
		var base := await _state_trace(side, state, Vector2.ZERO)
		for stick: Vector2 in [Vector2(0, 1), Vector2(-side, 0)]:
			var moved := await _state_trace(side, state, stick)
			var first := _first_difference(base, moved)
			var control := -1
			if first >= 0:
				control = _first_difference(base, await _state_trace(side, state, Vector2.ZERO))
			_note("ignored side=%d state=%s rs=%s ticks=%d/%d first_diff=%d control_diff=%d" % [
				side, state, stick, base.size(), moved.size(), first, control])
			_check(base.size() >= hz / 10 and first < 0, "RS ignored while " + state,
					[side, stick, base.size(), moved.size(), first, control])


func _lowest_prop() -> float:
	var collider: CollisionShape3D = prop.get_node("Collision")
	return (collider.global_transform * collider.shape.get_debug_mesh().get_aabb()).position.y


func _load_center() -> Vector3:
	return prop.get_node("Collision").global_position


func _attach_gap() -> float:
	return prop.global_position.distance_to(prop._hand.to_global(Vector3.DOWN * 21 * Fighter.PX))


# 4. Crates and pots move with the right stick and both arms.
func _prop(side: int) -> void:
	var lead := side > 0
	# A rival far away braces the load in both hands; alone it rides one palm.
	for case: Array in [["crate", 8.0], ["clay_pot", 8.0], ["crate", 0.0], ["clay_pot", 0.0]]:
		var item: String = case[0]
		var tag := "prop %s braced=%s side=%d" % [item, case[1] > 0, side]
		await _setup(side, case[1], item)
		if a.held_prop != prop:
			continue
		var centers := {}
		var state := {"gap": 0.0, "low": INF, "finite": true, "held": true, "speed": 0.0, "stretch": 0.0}
		var watch := func(_i):
			_watch_hands(state)
			state.held = state.held and is_instance_valid(prop) and a.held_prop == prop and prop.holder == a
			if not state.held:
				return
			state.gap = maxf(state.gap, _attach_gap())
			state.low = minf(state.low, _lowest_prop())
			state.finite = state.finite and _finite(a) and prop.global_position.is_finite() \
					and prop.linear_velocity.is_finite()
		for d: Vector2 in [Vector2(side, 0), Vector2(0, 1), Vector2(-side, 0),
				Vector2(-.707107, -.707107), Vector2(.707107, -.707107)]:
			rs = d
			await _go(.8, watch)
			if not state.held:
				break
			var middle := (_shoulder(a, true) + _shoulder(a, false)) * .5
			var error := _error(d, _load_center() - middle)
			var near := _error(d, _hand(a, lead) - middle)
			var far := _error(d, _hand(a, not lead) - middle)
			centers[d] = _load_center() - a.pelvis.global_position
			_note("%s rs=(%.2f,%.2f) load_err=%.1f lead_err=%.1f rear_err=%.1f lowest=%.3f gap=%.3f" % [
				tag, d.x, d.y, error, near, far, _lowest_prop(), _attach_gap()])
			# The floor stops a load aimed below the belt, so only the others
			# are held to the load bearing.
			if d.y >= 0:
				_check(error <= PROP_TOL, "load toward stick " + tag, [d, error])
				_check(near <= PROP_TOL, "lead arm goes with load " + tag, [d, near])
				_check(far <= PROP_TOL, "rear arm goes with load " + tag, [d, far])
		if not state.held:
			_note("%s LOST at rs=%s lowest=%.3f" % [tag, rs, state.low])
		_note("%s max_gap=%.3f lowest=%.3f hand_speed=%.2f" % [tag, state.gap, state.low, state.speed])
		_check(state.held, "prop stays attached " + tag)
		_check(state.gap <= .12, "prop stays on the palm " + tag, state.gap)
		_check(state.finite, "finite with load " + tag)
		_check(state.low > -.08, "load stays above the floor " + tag, state.low)
		if centers.size() == 5:
			var travel: float = centers[Vector2(side, 0)].distance_to(centers[Vector2(-side, 0)])
			_check(travel >= .35, "load travels round the carrier " + tag, travel)
		# Throws: stick released before the press, and stick still on the aim.
		for aim: Vector2 in [Vector2(side, 0), Vector2(-side, 0), Vector2(0, 1)]:
			for keep in [false, true]:
				await _setup(side, case[1], item)
				if a.held_prop != prop:
					continue
				rs = -aim if aim.x != 0 else Vector2(side, 0)
				await _go(.6)
				rs = aim if keep else Vector2.ZERO
				await _go(.1)
				_check(is_instance_valid(prop) and a.held_prop == prop, "still held at the throw " + tag, [aim, keep])
				if not is_instance_valid(prop):
					continue
				a.press(&"throw", aim)
				for i in hz:
					await _frame()
					if not is_instance_valid(prop) or prop.holder == null:
						break
				var free: bool = is_instance_valid(prop) and prop.holder == null
				var v := _xy(prop.linear_velocity) if free else Vector2.ZERO
				_note("%s throw aim=%s rs_held=%s v=(%.2f,%.2f)" % [tag, aim, keep, v.x, v.y])
				_check(free and v.length() > 3.0, "throw releases " + tag, [aim, keep, v])
				var right_way := v.x * aim.x > 0 if aim.x != 0 else v.y > absf(v.x)
				_check(right_way, "throw leaves toward aim " + tag, [aim, keep, v])


func _neutral_trace(side: int, mode: String, call_sticks: bool) -> Array:
	# The pickup itself runs inside the compared window's setup.
	await _setup(side, 8.0 if mode == "prop" else 0.0)
	sticks = call_sticks
	var trace := []
	var record := func(_i): trace.append(_snapshot(a))
	if mode == "prop":
		prop = load("res://scenes/props/crate.tscn").instantiate()
		prop.position = Vector3(.55 * side, .45, 0)
		lab.add_child(prop)
		# The loose crate lands with its contacts in either order. The pickup
		# squares it to the palm, so compare from the grip until it lands again.
		await _go(.5)
		a.press(&"grab")
		for i in hz:
			if a.held_prop == prop:
				break
			await _frame()
		await _go(1.2, record)
		_check(a.held_prop == prop, "neutral pickup", [side, call_sticks])
	if mode != "idle":
		a.set_move(side)
		await _go(.8, record)
		a.set_move(-side)
		await _go(.5, record)
		a.set_move(0)
	await _go(1.5, record)
	if mode == "prop":
		a.press(&"throw", Vector2(side, 0))
		await _go(.3, record)
	prop = null
	return trace


# 5. Neutral sticks are byte-identical to never calling set_sticks.
func _neutral(side: int) -> void:
	for mode: String in ["idle", "walk", "prop"]:
		var never := await _neutral_trace(side, mode, false)
		var replay := await _neutral_trace(side, mode, false)
		var zero := await _neutral_trace(side, mode, true)
		var control := _first_difference(never, replay)
		var first := _first_difference(never, zero)
		_note("neutral side=%d mode=%s ticks=%d control_diff=%d zero_diff=%d" % [
			side, mode, never.size(), control, first])
		if mode == "prop":
			for i in range(maxi(0, first), mini(never.size(), zero.size()), 30):
				_note("DIFF t=%d control=%s zero=%s" % [i, _worst(never[i], replay[i]), _worst(never[i], zero[i])])
		_check(control < 0, "harness replay is deterministic", [side, mode, control])
		_check(first < 0, "neutral sticks byte-identical", [side, mode, first])
