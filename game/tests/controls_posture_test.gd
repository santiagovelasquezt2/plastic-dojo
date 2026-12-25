extends SceneTree
## Left-stick posture and the stick struggle against a hold, on the real rig.
## Run with --fixed-fps 60 and 120. Every bound must hold at both rates.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
const Stick = preload("res://scripts/physics/stick_driver.gd")

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[POSTURE] FAIL %d Hz %s got %s" % [hz, label, actual])


func _spawn(x := 0.0, facing := 1) -> Fighter:
	var fighter: Fighter = Scene.instantiate()
	fighter.position = Vector3(x, 0.03, 0)
	fighter.facing = facing
	root.add_child(fighter)
	return fighter


func _hold(fighter: Fighter, seconds: float, ls: Vector2, rs := Vector2.ZERO) -> void:
	for tick in roundi(seconds * hz):
		fighter.set_move(0)
		fighter.set_sticks(ls, rs)
		await physics_frame


# Mean over whole seconds removes the idle breathing from the comparison.
func _sample(fighter: Fighter, ls: Vector2) -> Dictionary:
	var out := {pelvis = 0.0, tilt = 0.0, x = 0.0, foot_l = 0.0, foot_r = 0.0, low = INF, hands = INF}
	var n := hz
	for tick in n:
		await _hold(fighter, 1.0 / hz, ls)
		out.pelvis += fighter.pelvis.global_position.y / n
		out.x += fighter.pelvis.global_position.x / n
		out.tilt += -rad_to_deg(fighter.bodies.Torso.rotation.z) / n
		for side in ["L", "R"]:
			var sole: Vector3 = fighter.bodies["Shin" + side].to_global(Vector3.DOWN * 53.5 * Fighter.PX)
			out["foot_" + side.to_lower()] += sole.x / n
			out.low = minf(out.low, sole.y)
		var crown: float = fighter.bodies.Head.to_global(Vector3.UP * 36 * Fighter.PX).y
		for arm in ["LowerArmL", "LowerArmR"]:
			out.hands = minf(out.hands, fighter.bodies[arm].to_global(Vector3.DOWN * 40 * Fighter.PX).y - crown)
	return out


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 1
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	_helpers()
	for facing in [1, -1]:
		await _postures(facing)
	await _yield_to_actions()
	for facing in [1, -1]:
		await _staff_stance(facing)
		await _staff_moving(facing)
		await _staff_carry(facing)
		await _staff_feet(facing)
		await _hand_dip(facing)
	await _staff_palms()
	await _struggles()
	if failures == 0:
		print("[POSTURE] PASS %d Hz %d cases" % [hz, checks])
	quit(1 if failures else 0)


func _helpers() -> void:
	for deg in range(-180, 181, 15):
		for r: float in [0.35, 0.5, 0.8]:
			for sigma: float in [-1.0, 1.0]:
				var target := Vector2.from_angle(deg_to_rad(deg)) * r
				var tip := Stick.two_bone_tip(Stick.two_bone(target, .305, .543, sigma, .3), .305, .543)
				_check(tip.distance_to(target) < 1e-3, "two-bone reaches %s" % target, tip)


func _postures(facing: int) -> void:
	var fighter := _spawn(0, facing)
	await _hold(fighter, 1.0, Vector2.ZERO)
	var rest := await _sample(fighter, Vector2.ZERO)
	var label := "facing %d " % facing
	for shape in [["crouch", Vector2(0, -1)], ["half crouch", Vector2(0, -.5)], ["right", Vector2.RIGHT],
			["left", Vector2.LEFT], ["reach", Vector2(0, 1)], ["down-right", Vector2(.7, -.7)]]:
		var ls: Vector2 = shape[1]
		await _hold(fighter, 0.6, ls)
		var got := await _sample(fighter, ls)
		print("[POSTURE] %d Hz %s%s pelvis %+.3f tilt %+.1f x %+.3f feet %+.3f %+.3f low %.3f hands %+.3f" % [hz, label,
				shape[0], got.pelvis - rest.pelvis, got.tilt - rest.tilt, got.x - rest.x,
				got.foot_l - rest.foot_l, got.foot_r - rest.foot_r, got.low, got.hands])
		_check(fighter.facing == facing, label + shape[0] + " keeps facing", fighter.facing)
		_check(absf(got.x - rest.x) < 0.12, label + shape[0] + " stays put", got.x - rest.x)
		_check(absf(got.foot_l - rest.foot_l) < .12 and absf(got.foot_r - rest.foot_r) < .12,
				label + shape[0] + " keeps its soles", [got.foot_l - rest.foot_l, got.foot_r - rest.foot_r])
		_check(got.low > -.05, label + shape[0] + " stays above the floor", got.low)
		match shape[0]:
			"crouch":
				_check(rest.pelvis - got.pelvis > .09 and rest.pelvis - got.pelvis < .18, label + "crouch depth", rest.pelvis - got.pelvis)
			"half crouch":
				_check(rest.pelvis - got.pelvis > .04 and rest.pelvis - got.pelvis < .10, label + "analog crouch depth", rest.pelvis - got.pelvis)
			"right", "left":
				var side := signf(ls.x)
				_check((got.tilt - rest.tilt) * side > 7 and (got.tilt - rest.tilt) * side < 17, label + shape[0] + " lean", got.tilt - rest.tilt)
			"reach":
				_check(got.pelvis - rest.pelvis > .005 and got.pelvis - rest.pelvis < .06, label + "stretch", got.pelvis - rest.pelvis)
	await _hold(fighter, 0.6, Vector2.ZERO)
	_check(fighter._posture == Vector2.ZERO, label + "returns to exact neutral", fighter._posture)
	var back := await _sample(fighter, Vector2.ZERO)
	_check(absf(back.pelvis - rest.pelvis) < .02 and absf(back.tilt - rest.tilt) < 3, label + "recovers the stance", [back.pelvis - rest.pelvis, back.tilt - rest.tilt])
	fighter.free()


func _yield_to_actions() -> void:
	var fighter := _spawn()
	await _hold(fighter, 1.0, Vector2(0, -1))
	fighter.press(&"punch", Vector2.RIGHT)
	await _hold(fighter, 2.0 / hz, Vector2(0, -1))
	_check(fighter.action == &"punch" and not fighter._posing_stance(), "a punch takes over the crouch", fighter.action)
	await _hold(fighter, 1.5, Vector2(0, -1))
	fighter.press(&"jump")
	await _hold(fighter, 0.25, Vector2(0, -1))
	_check(not fighter.grounded and not fighter._posing_stance(), "a jump leaves the crouch")
	fighter.free()
	# Callers that never send sticks, such as bots, see no posture.
	fighter = _spawn()
	fighter._ls = Vector2(0, -1)
	for tick in hz:
		fighter.set_move(0)
		await physics_frame
	_check(fighter._posture == Vector2.ZERO, "stale sticks are inert", fighter._posture)
	fighter.free()


func _held() -> Array:
	var carrier := _spawn(0, 1)
	var captive := _spawn(.62, -1)
	for tick in roundi(.4 * hz):
		await physics_frame
	carrier.press(&"grab", Vector2.RIGHT)
	for tick in hz:
		await physics_frame
		if captive.held_by == carrier:
			break
	_check(captive.held_by == carrier, "setup grab")
	captive._escape_meter = 0
	return [carrier, captive]


func _struggles() -> void:
	# One slow crossing passes through the middle at every tick rate.
	for sweep in [["slow", .10], ["slower", .30], ["snap", 0.0]]:
		var pair := await _held()
		var captive: Fighter = pair[1]
		var n := roundi(sweep[1] * hz)
		captive.set_move(.8)
		captive.set_sticks(Vector2(.8, 0), Vector2.ZERO)
		await physics_frame
		for i in range(1, n):
			var x := lerpf(.8, -.8, float(i) / n)
			captive.set_move(x)
			captive.set_sticks(Vector2(x, 0), Vector2.ZERO)
			await physics_frame
		for i in 3:
			captive.set_move(-.8)
			captive.set_sticks(Vector2(-.8, 0), Vector2.ZERO)
			await physics_frame
		_check(is_equal_approx(captive._escape_meter, .25), sweep[0] + " wiggle counts once", captive._escape_meter)
		pair.map(func(node): node.free())
	for channel in ["LS y", "RS x", "RS y"]:
		var pair := await _held()
		var captive: Fighter = pair[1]
		for i in 4:
			var v := .9 if i % 2 == 0 else -.9
			var axis := Vector2(v, 0) if channel == "RS x" else Vector2(0, v)
			await _hold(captive, .12, axis if channel == "LS y" else Vector2.ZERO, Vector2.ZERO if channel == "LS y" else axis)
		_check(is_equal_approx(captive._escape_meter, .75) and captive.held_by, channel + " three reversals", captive._escape_meter)
		var last := Vector2(.9, 0) if channel == "RS x" else Vector2(0, .9)
		await _hold(captive, .12, last if channel == "LS y" else Vector2.ZERO, Vector2.ZERO if channel == "LS y" else last)
		_check(not captive.held_by, channel + " fourth reversal breaks free")
		pair.map(func(node): node.free())
	# Both sticks thrown corner to corner are one motion, not four.
	var corner := await _held()
	var thrown: Fighter = corner[1]
	for v in [Vector2(.7, .7), Vector2(-.7, -.7)]:
		for tick in roundi(.15 * hz):
			thrown.set_move(v.x)
			thrown.set_sticks(v, v)
			await physics_frame
	_check(is_equal_approx(thrown._escape_meter, .25), "diagonal snap counts once", thrown._escape_meter)
	corner.map(func(node): node.free())
	# Bots send no sticks. Only their direct reversals count, as before.
	corner = await _held()
	thrown = corner[1]
	for x in [1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 1.0]:
		thrown.set_move(x)
		await physics_frame
	_check(thrown._escape_meter == 0.0, "spaced bot taps stay inert", thrown._escape_meter)
	corner.map(func(node): node.free())
	# Contact chatter faster than the gap counts once.
	var pair := await _held()
	var captive: Fighter = pair[1]
	for v in [.9, -.9, .9]:
		await _hold(captive, .05, Vector2(0, v))
	_check(is_equal_approx(captive._escape_meter, .25), "chatter", captive._escape_meter)
	pair.map(func(node): node.free())


## Reference 01:17.0: legs nearly straight with a staff in hand. The shaft comes up
## in front of the chest on a sustained turn and settles again after it.
func _staff_stance(facing: int) -> void:
	var label := "staff facing %d " % facing
	var fighter := _spawn(0, facing)
	await _hold(fighter, 1.0, Vector2.ZERO)
	var bare := await _sample(fighter, Vector2.ZERO)
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(staff)
	_check(staff.pickup(fighter), label + "pickup")
	await _hold(fighter, .8, Vector2.ZERO)
	var held := await _sample(fighter, Vector2.ZERO)
	_check(held.pelvis - bare.pelvis > .06 and held.pelvis - bare.pelvis < .2, label + "stands tall", held.pelvis - bare.pelvis)
	_check(held.low > -.05, label + "keeps its soles down", held.low)
	var rest: float = staff.get_node("Collision").global_position.y - fighter.pelvis.global_position.y
	_check(rest > .1 and rest < .25, label + "shaft at the waist at rest", rest)
	var top := -INF
	var step := 0.0
	var last := INF
	for tick in hz:
		var aim := Vector2.from_angle(12.0 * tick / hz * facing)
		fighter.swing_prop(aim)
		await _hold(fighter, 1.0 / hz, Vector2.ZERO, aim)
		var height: float = staff.get_node("Collision").global_position.y - fighter.pelvis.global_position.y
		top = maxf(top, height)
		if is_finite(last):
			step = maxf(step, absf(height - last))
		last = height
	print("[POSTURE] %d Hz %sbelt %+.3f shaft %.2f to %.2f largest tick %.3f m" % [hz, label, held.pelvis - bare.pelvis, rest, top, step])
	_check(top - rest > .1, label + "shaft rises on a turn", top - rest)
	# A fixed turn takes over at full height. The shaft has to ease down.
	_check(fighter.staff_lift > .5, label + "lifted before the fixed turn", fighter.staff_lift)
	fighter.swing_prop(Vector2(facing, 0), true)
	for tick in roundi(.3 * hz):
		await _hold(fighter, 1.0 / hz, Vector2.ZERO)
		var height: float = staff.get_node("Collision").global_position.y - fighter.pelvis.global_position.y
		step = maxf(step, absf(height - last))
		last = height
	_check(step * hz < 9, label + "shaft never jumps", step * hz)
	await _hold(fighter, 1.0, Vector2.ZERO)
	await _hold(fighter, .3, Vector2(0, -1))
	await _hold(fighter, .3, Vector2(0, -1))
	_check(held.pelvis - fighter.pelvis.global_position.y > .2, label + "stick down still crouches", fighter.pelvis.global_position.y)
	staff.queue_free()
	fighter.queue_free()
	await _hold_nothing()


func _pose(fighter: Fighter, left: Vector2, right: Vector2) -> void:
	fighter.free_pose = true
	fighter.pose_sticks = Vector2(90 + rad_to_deg(left.angle()), -90 - rad_to_deg(right.angle()))
	fighter.set_move(0)
	fighter.set_sticks(left, right)
	await physics_frame


## Reference 4FBm7 06:12.2-06:12.9, the fake crouch. In Free Pose the hips follow
## the hands: .20 H (.34 m) down with both hands low, back up with them raised.
func _hand_dip(facing: int) -> void:
	var label := "hand dip facing %d " % facing
	var fighter := _spawn(0, facing)
	await _hold(fighter, 1.0, Vector2.ZERO)
	var rest: float = (await _sample(fighter, Vector2.ZERO)).pelvis
	var up := Vector2(.35, .93)
	var tall := 0.0
	for tick in 2 * hz:
		await _pose(fighter, Vector2(-up.x, up.y), up)
		tall += fighter.pelvis.global_position.y / hz if tick >= hz else 0.0
	var feet := [fighter.bodies.ShinL.to_global(Vector3.DOWN * 53.5 * Fighter.PX).x,
			fighter.bodies.ShinR.to_global(Vector3.DOWN * 53.5 * Fighter.PX).x]
	var trace: Array[float] = []
	for tick in roundi(.5 * hz):
		await _pose(fighter, Vector2(-.1, -1).normalized(), Vector2(.1, -1).normalized())
		trace.append(tall - fighter.pelvis.global_position.y)
	var deep: float = trace.back()
	var down := trace.find_custom(func(d: float) -> bool: return d > deep * .9) / float(hz)
	for side: int in 2:
		var x: float = fighter.bodies[["ShinL", "ShinR"][side]].to_global(Vector3.DOWN * 53.5 * Fighter.PX).x
		_check(absf(x - feet[side]) < .15, label + "feet stay", x - feet[side])
	var low := fighter.pelvis.global_position.y
	trace.clear()
	for tick in roundi(.5 * hz):
		await _pose(fighter, Vector2(-up.x, up.y), up)
		trace.append(fighter.pelvis.global_position.y - low)
	var rise := trace.find_custom(func(d: float) -> bool: return d > deep * .9) / float(hz)
	_check(absf(trace.back() - deep) < .05, label + "stands back up", trace.back())
	for tick in roundi(.6 * hz):
		await _pose(fighter, Vector2(-.1, -1).normalized(), Vector2(up.x, up.y))
	var one := tall - fighter.pelvis.global_position.y
	for tick in roundi(.6 * hz):
		await _pose(fighter, Vector2.LEFT, Vector2.RIGHT)
	var level := tall - fighter.pelvis.global_position.y
	print("[POSTURE] %d Hz %ships %.3f idle %.3f tall, drop %.3f in %.3f s, up in %.3f s, one hand %.3f, level %.3f" % [hz, label, rest, tall, deep, down, rise, one, level])
	_check(deep > .27 and deep < .41, label + "depth", deep)
	_check(down > .05 and down < .20 and rise > .05 and rise < .24, label + "speed", [down, rise])
	# controls-truth.md 7: both hands up, belt at .52 to .53 of body height.
	_check(tall > rest + .05 and absf(tall - .525 * 1.70) < .04, label + "raised hands stand tall", tall)
	_check(one > .10 and one < deep * .8, label + "one low hand goes part way", one)
	_check(absf(level) < .06, label + "level hands stay up", level)
	fighter.free_pose = false
	await _hold(fighter, .8, Vector2.ZERO)
	_check(fighter._posture == Vector2.ZERO and not fighter.knocked_down, label + "returns to neutral", fighter._posture)
	fighter.queue_free()
	await _hold_nothing()


func _wrist_gap(fighter: Fighter) -> float:
	var at := func(part: String) -> Vector3:
		return fighter.bodies[part].to_global(Vector3.DOWN * 31.75 * Fighter.PX)
	return at.call("LowerArmL").distance_to(at.call("LowerArmR"))


## Reference 01:18.90-01:20.44. The right stick keeps steering the shaft on the run
## and in the air. The hands stay about .6 m apart and the trunk never lies back.
func _staff_moving(facing: int) -> void:
	var label := "staff on the move facing %d " % facing
	var fighter := _spawn(0, facing)
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(staff)
	await _hold(fighter, .6, Vector2.ZERO)
	_check(staff.pickup(fighter), label + "pickup")
	await _hold(fighter, .5, Vector2.ZERO)
	var drive := func(aim: Vector2) -> void:
		fighter.set_move(facing, true)
		fighter.set_sticks(Vector2(facing, 0), aim)
		fighter.swing_prop(aim)
		await physics_frame
	for tick in roundi(.6 * hz):
		await drive.call(Vector2.RIGHT)
	var gap := INF
	var wide := 0.0
	var worst := 0.0
	for bearing: float in [0, 60, 20, -40, 0]:
		var aim := Vector2.from_angle(deg_to_rad(bearing))
		for tick in roundi(.3 * hz):
			await drive.call(aim)
			gap = minf(gap, _wrist_gap(fighter))
			wide = maxf(wide, _wrist_gap(fighter))
		worst = maxf(worst, absf(rad_to_deg(angle_difference(staff.rotation.z * 2, aim.angle() * 2) / 2)))
	_check(gap > .4 and wide < .95, label + "hands apart on the run", [gap, wide])
	_check(worst < 6, label + "shaft follows the stick on the run", worst)
	fighter.press(&"jump", Vector2(facing, 0))
	var back := -INF
	var turned := 0.0
	var air := 0
	for tick in roundi(.7 * hz):
		var aim := Vector2.from_angle(deg_to_rad(-60 if tick > .3 * hz else 0))
		await drive.call(aim)
		if fighter.grounded:
			continue
		air += 1
		turned = absf(rad_to_deg(angle_difference(staff.rotation.z * 2, aim.angle() * 2) / 2))
		if tick > .2 * hz:
			var trunk: Vector3 = fighter.bodies.Head.global_position - fighter.pelvis.global_position
			back = maxf(back, -rad_to_deg(atan2(trunk.x, trunk.y)) * facing)
	print("[POSTURE] %d Hz %sgap %.2f to %.2f steer error %.1f run %.1f air, lean back %.0f" % [hz, label, gap, wide, worst, turned, back])
	_check(air > .4 * hz, label + "airborne", air)
	_check(back < 5, label + "trunk never lies back in the air", back)
	_check(turned < 6, label + "shaft follows the stick in the air", turned)
	staff.queue_free()
	fighter.queue_free()
	await _hold_nothing()


## The shuffle under the body is for standing. A lunge or a landing keeps its feet.
func _staff_feet_stay(fighter: Fighter, facing: int) -> void:
	for move in ["button turn", "landing"]:
		if move == "landing":
			fighter.press(&"jump")
		else:
			fighter.swing_prop(Vector2(facing, 0), true)
		var before := {}
		var slid := 0.0
		var seen := 0
		for tick in roundi(1.5 * hz):
			await _hold(fighter, 1.0 / hz, Vector2.ZERO)
			var busy: bool = fighter._fixed_turn() if move != "landing" else \
					fighter.grounded and fighter._motion.clip == Fighter.Motion.JUMP
			if busy:
				for i in fighter._plants:
					if before.has(i):
						slid = maxf(slid, absf(fighter._plants[i].x - before[i]))
						seen += 1
			before.clear()
			if busy:
				for i in fighter._plants:
					before[i] = fighter._plants[i].x
		print("[POSTURE] %d Hz staff %s facing %d: planted feet slide %.3f m a tick, %d samples" % [hz, move, facing, slid, seen])
		_check(seen > 0, "feet were down in the " + move)
		_check(slid < .002, "feet stay put in the " + move, slid)


## After a stop or a turn the feet stand under the body, soles on the ground.
func _staff_feet(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(staff)
	await _hold(fighter, .6, Vector2.ZERO)
	_check(staff.pickup(fighter), "staff feet pickup")
	await _hold(fighter, 1.0, Vector2.ZERO)
	var tall: float = (await _sample(fighter, Vector2.ZERO)).pelvis
	for way: int in [facing, -facing, facing]:
		for tick in roundi(.5 * hz):
			fighter.set_move(way, true)
			fighter.set_sticks(Vector2(way, 0), Vector2.ZERO)
			await physics_frame
		await _hold(fighter, .6, Vector2.ZERO)
		var out := 0.0
		var wide := 0.0
		var narrow := INF
		var high := 0.0
		var hip := 0.0
		for tick in hz:
			await _hold(fighter, 1.0 / hz, Vector2.ZERO)
			var mid := 0.0
			var soles: Array[float] = []
			for part in ["ShinL", "ShinR"]:
				var sole: Vector3 = fighter.bodies[part].to_global(Vector3.DOWN * 53.5 * Fighter.PX)
				mid += (sole.x - fighter.pelvis.global_position.x) / 2
				soles.append(sole.x)
				high = maxf(high, sole.y - fighter._ground_y)
			var apart := absf(soles[0] - soles[1])
			out = maxf(out, absf(mid))
			wide = maxf(wide, apart)
			narrow = minf(narrow, apart)
			hip += fighter.pelvis.global_position.y / hz
		print("[POSTURE] %d Hz staff feet facing %d after running %d: %.2f m from under the hips, %.2f to %.2f m apart, soles up to %.2f m high, hip %.2f of %.2f" % [hz, facing, way, out, narrow, wide, high, hip, tall])
		_check(out < .16, "feet under the body facing %d after %d" % [facing, way], out)
		_check(high < .08, "soles on the ground facing %d after %d" % [facing, way], high)
		# Two soles at the .13 m limit each, plus the .06 m slack.
		_check(wide < .32, "feet not left wide facing %d after %d" % [facing, way], wide)
		_check(narrow > .08, "two feet, not one, facing %d after %d" % [facing, way], narrow)
		_check(absf(hip - tall) < .04, "stands tall again facing %d after %d" % [facing, way], hip - tall)
	await _staff_feet_stay(fighter, facing)
	staff.queue_free()
	fighter.queue_free()
	await _hold_nothing()


## Reference 01:18.90-01:20.45: belt height on the run, ribs in flight, hands apart
## in flight. Holds after a turn round, a button swing and a fresh pickup. The gap
## printed here is the hidden physics arms; _staff_palms checks the drawn ones.
func _staff_carry(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(staff)
	await _hold(fighter, .6, Vector2.ZERO)
	_check(staff.pickup(fighter), "staff carry facing %d pickup" % facing)
	await _hold(fighter, .5, Vector2.ZERO)
	for bearing: float in [0, 35, -35]:
		var aim := Vector2.from_angle(deg_to_rad(bearing))
		for leg in 3:
			var way := -facing if leg == 1 else facing
			await _carry_run(fighter, staff, way, aim, "facing %d, running %d, shaft at %d" % [facing, way, bearing], leg == 0 and bearing == 0)
	var top := -INF
	for tick in hz:
		var aim := Vector2.from_angle(9.0 * tick / hz * facing)
		fighter.set_move(facing, true)
		fighter.set_sticks(Vector2(facing, 0), aim)
		fighter.swing_prop(aim)
		await physics_frame
		if tick > .3 * hz:
			top = maxf(top, _shaft_height(fighter, staff))
	print("[POSTURE] %d Hz staff turning on the run facing %d: highest %.2f above hip" % [hz, facing, top])
	_check(top < .27, "a turn on the run stays below the chest facing %d" % facing, top)
	# Bots swing with the button turn and never send the sticks.
	fighter.swing_prop(Vector2.RIGHT, true)
	for tick in roundi(1.2 * hz):
		fighter.set_move(facing, true)
		await physics_frame
	await _carry_run(fighter, staff, facing, Vector2.ZERO, "facing %d after a button swing" % facing)
	_check(fighter._staff_run > .9, "running hold back after a button swing", fighter._staff_run)
	fighter.press(&"jump", Vector2(facing, 0))
	var gap := INF
	var height := 0.0
	var air := 0
	for tick in roundi(.6 * hz):
		fighter.set_move(facing, true)
		fighter.set_sticks(Vector2(facing, 0), Vector2.RIGHT)
		fighter.swing_prop(Vector2.RIGHT)
		await physics_frame
		if fighter.grounded or tick < .25 * hz:
			continue
		air += 1
		gap = minf(gap, _wrist_gap(fighter))
		height += _shaft_height(fighter, staff)
	height /= maxi(1, air)
	print("[POSTURE] %d Hz staff in flight facing %d gap %.2f shaft above hip %.2f" % [hz, facing, gap, height])
	_check(air > .2 * hz, "staff carry airborne", air)
	_check(gap > .4, "hands apart in flight facing %d" % facing, gap)
	_check(height > .22 and height < .42, "shaft across the ribs in flight facing %d" % facing, height)
	# A button swing cut short by a throw must not disable the next staff.
	await _hold(fighter, 1.0, Vector2.ZERO)
	fighter.swing_prop(Vector2.RIGHT, true)
	await _hold(fighter, .1, Vector2.ZERO)
	fighter.press(&"throw", Vector2(facing, 0))
	await _hold(fighter, 1.2, Vector2.ZERO)
	_check(not is_instance_valid(fighter.held_prop), "staff thrown facing %d" % facing)
	var second: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(second)
	_check(second.pickup(fighter), "second staff picked up facing %d" % facing)
	await _carry_run(fighter, second, facing, Vector2.ZERO, "facing %d after throw and pickup" % facing)
	_check(fighter._staff_run > .9, "running hold back after throw and pickup", fighter._staff_run)
	for node in [staff, second, fighter]:
		if is_instance_valid(node):
			node.queue_free()
	await _hold_nothing()


## The drawn arms are solved apart from the physics ones. Reference keeps the palms
## .40 to .47 H (.68 to .80 m) apart whichever way the shaft points.
func _staff_palms() -> void:
	var arena = load("res://scenes/matches/glade_match.tscn").instantiate()
	root.add_child(arena)
	for tick in roundi(.5 * hz):
		await physics_frame
	var fighter: Fighter = arena.fighters[0]
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	arena.add_child(staff)
	_check(staff.pickup(fighter), "drawn palms pickup")
	var was := 0
	for leg: Array in [[-1, 180], [1, 180], [-1, 180], [-1, 150], [1, 180], [1, 0], [1, 60], [-1, 60], [-1, 0], [-1, -30]]:
		var aim := Vector2.from_angle(deg_to_rad(leg[1]))
		var gap := INF
		var wide := 0.0
		var off := 0.0
		var turn_gap := INF
		var near := 0
		for tick in roundi(.9 * hz):
			fighter.set_move(leg[0], true)
			fighter.set_sticks(Vector2(leg[0], 0), aim)
			fighter.swing_prop(aim)
			await physics_frame
			await process_frame
			var palms := _drawn_palms(fighter)
			turn_gap = minf(turn_gap, palms[0].distance_to(palms[1]))
			near += int(palms[0].distance_to(palms[1]) < .34)
			if tick < .55 * hz: # The steady hold starts once a turn round has finished.
				continue
			for side in 2:
				var local: Vector3 = staff.get_node("Collision").to_local(palms[side])
				off = maxf(off, Vector2(local.x, local.z).length())
			gap = minf(gap, palms[0].distance_to(palms[1]))
			wide = maxf(wide, palms[0].distance_to(palms[1]))
		print("[POSTURE] %d Hz drawn palms running %d shaft %d: %.2f to %.2f m apart, %.2f off the shaft, closest while turning %.2f" % [hz, leg[0], leg[1], gap, wide, off, turn_gap])
		# Turning round with the stick held still. When the shaft itself flips end
		# for end the hands have to pass each other. mo6_weapons2 also asks .34 m.
		_check(near <= .05 * hz, "drawn hands pass each other quickly %s" % [leg], near)
		if leg[1] == was:
			_check(turn_gap > .34, "drawn palms never meet in a turn round %s" % [leg], turn_gap)
		was = leg[1]
		_check(gap > .6 and wide < .85, "drawn palms apart %s" % [leg], [gap, wide])
		_check(off < .06, "drawn palms on the shaft %s" % [leg], off)
	# Throws and button turns, from either end of the shaft.
	for move: String in ["turn", "throw"]:
		for start: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
			for facing: int in [1, -1]:
				for tick in roundi(.8 * hz):
					fighter.set_move(facing if tick < .1 * hz else 0, true)
					fighter.set_sticks(Vector2.ZERO, start)
					fighter.swing_prop(start)
					await physics_frame
					await process_frame
				fighter.set_sticks(Vector2.ZERO, Vector2.ZERO)
				if move == "turn":
					fighter.swing_prop(Vector2(facing, 0), true)
				else:
					fighter.press(&"throw", Vector2(facing, 0))
				var held := 0
				var near := 0
				var closest := INF
				var trail := ""
				var tilt := 0.0
				for tick in roundi((.8 if move == "turn" else .3) * hz):
					await physics_frame
					await process_frame
					if fighter.held_prop != staff:
						break
					held += 1
					tilt = rad_to_deg(angle_difference(0, staff.rotation.z * 2) / 2)
					var palms := _drawn_palms(fighter)
					var apart := palms[0].distance_to(palms[1])
					closest = minf(closest, apart)
					near += int(apart < .34)
					if tick % (hz / 60) == 0 and move == "throw":
						trail += " %.2f@%.0f" % [apart, rad_to_deg(staff.rotation.z)]
				print("[POSTURE] %d Hz drawn palms, %s facing %d from a shaft at %.0f: closest %.2f m, %d of %d ticks under .34%s" % [hz, move, facing, rad_to_deg(start.angle()), closest, near, held, trail])
				_check(held > .03 * hz and near <= .05 * hz, "drawn palms part again in a %s facing %d" % [move, facing], near)
				if move == "throw":
					_check(absf(tilt) < 25, "the staff leaves along the throw, facing %d from %.0f" % [facing, rad_to_deg(start.angle())], tilt)
				if fighter.held_prop != staff:
					staff.queue_free()
					staff = load("res://scenes/props/staff.tscn").instantiate()
					arena.add_child(staff)
					for tick in hz:
						fighter.set_move(0)
						await physics_frame
					_check(staff.pickup(fighter), "next staff")
	arena.free()
	await _hold_nothing()


func _drawn_palms(fighter: Fighter) -> Array[Vector3]:
	var palms: Array[Vector3] = []
	for side in ["L", "R"]:
		var hand: Node3D = fighter.find_child("Hand" + side, true, false)
		palms.append(hand.to_global(Vector3.DOWN * .125))
	return palms


func _shaft_height(fighter: Fighter, staff: WeaponProp) -> float:
	return staff.get_node("Collision").global_position.y - fighter.pelvis.global_position.y


func _carry_run(fighter: Fighter, staff: WeaponProp, way: int, aim: Vector2, label: String, steady := true) -> void:
	var gap := INF
	var off := 0.0
	var height := 0.0
	var speed := 0.0
	var last := INF
	var n := 0
	for tick in roundi(1.0 * hz):
		fighter.set_move(way, true)
		if aim != Vector2.ZERO:
			fighter.set_sticks(Vector2(way, 0), aim)
			fighter.swing_prop(aim)
		await physics_frame
		var now := _shaft_height(fighter, staff)
		if last != INF:
			speed = maxf(speed, absf(now - last) * hz)
		last = now
		if tick < .5 * hz:
			continue
		n += 1
		height += now
		gap = minf(gap, _wrist_gap(fighter))
		var line := Vector2.from_angle(staff.rotation.z)
		var centre: Vector3 = staff.get_node("Collision").global_position
		for part in ["LowerArmL", "LowerArmR"]:
			var palm: Vector3 = fighter.bodies[part].to_global(Vector3.DOWN * 37 * Fighter.PX) - centre
			off += absf(line.cross(Vector2(palm.x, palm.y))) / 2
	height /= n
	off /= n
	print("[POSTURE] %d Hz staff carry %s: gap %.2f palms off shaft %.2f shaft above hip %.2f speed %.1f" % [hz, label, gap, off, height, speed])
	# The hidden physics arms: checked wherever no turn round came just before.
	if steady:
		_check(gap > .4, "physics hands apart " + label, gap)
		if absf(sin(staff.rotation.z)) < .2:
			_check(off < .1, "physics palms on a level shaft " + label, off)
	_check(height > -.05 and height < .25, "shaft at the belt " + label, height)
	_check(speed < 9, "shaft never jumps " + label, speed)


func _hold_nothing() -> void:
	for tick in roundi(.1 * hz):
		await physics_frame
