extends SceneTree
## Hit reactions of the real fighter in Jolt: light flinch, stagger, knockdown
## and launch. HitReactionProfile strikes an unmodified fighter and weakens the
## motors that the fighter runs. The limits come from the reference takes in
## docs/fp1224/cod27/10_hit_reactions.md. Runs at --fixed-fps 60 and 120.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Reaction := preload("res://scripts/physics/hit_reaction_profile.gd")

const GRAVITY := 20.0
# T 6603-6608: the struck head moves at (-3.41, -1.13) m/s.
const PUNCH := Vector3(-.949, -.315, 0) * Reaction.LIGHT_PUNCH

var hz := 60
var checks := 0
var failures := 0


# Runs after the fighter, so it weakens the motor impulses of the same tick.
class Muscles extends Node:
	var fighter: Fighter
	var reaction: Reaction

	func _init(target: Fighter) -> void:
		process_physics_priority = 1
		fighter = target
		reaction = Reaction.new(target._parents)

	func _physics_process(dt: float) -> void:
		reaction.step(dt)
		reaction.slacken(fighter._parts, fighter._angular, fighter._drives, dt)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	# The fixed frame time is only valid after the first frames.
	await process_frame
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt with --fixed-fps 60 or 120")
		quit(1)
		return
	seed(77)
	for side in [-1, 1]:
		await _check_head_flinch(side)
		await _check_body_blow(side)
		await _check_low_and_limb_hits(side)
		await _check_stagger(side)
		await _check_thresholds(side)
		await _check_launches(side)
		await _check_sweep(side)
		await _check_combo(side)
		await _check_moving_victim(side)
		await _check_slack_is_internal(side)
	await _check_recovery()
	await _check_rest_is_neutral()
	await _check_rates_agree()
	await _check_determinism()
	print("[HIT_REACTION] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


## A standing fighter at the origin that faces an attacker on `side`.
func _stand(side: int, rate := hz) -> Dictionary:
	Engine.physics_ticks_per_second = rate
	# A frame in progress still runs its last step at the old rate.
	await process_frame
	var lab := Node3D.new()
	root.add_child(lab)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 4)
	ground.position.y = -.5
	ground.add_child(shape)
	lab.add_child(ground)
	var fighter := Fighter.new()
	fighter.facing = side
	lab.add_child(fighter)
	var muscles := Muscles.new(fighter)
	lab.add_child(muscles)
	# The guard takes one small step of its own in the first second.
	for i in rate:
		await physics_frame
	return {"lab": lab, "fighter": fighter, "muscles": muscles, "reaction": muscles.reaction, "side": side, "rate": rate,
		"soles": _soles(fighter), "belt": fighter.pelvis.global_position.x, "lean": _lean(fighter)}


func _soles(fighter: Fighter) -> Array[Vector3]:
	return [fighter.bodies.ShinR.to_global(Vector3.DOWN * 53.5 * Fighter.PX),
		fighter.bodies.ShinL.to_global(Vector3.DOWN * 53.5 * Fighter.PX)]


## Head-to-belt line in degrees, positive away from the attacker.
func _lean(fighter: Fighter) -> float:
	var line: Vector3 = fighter.bodies.Head.global_position - fighter.pelvis.global_position
	return rad_to_deg(atan2(-line.x * fighter.facing, line.y))


## The node shows the velocity of the last step. The server has the live one.
func _velocity(part: RigidBody3D) -> Vector3:
	return PhysicsServer3D.body_get_state(part.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)


func _com_velocity(fighter: Fighter) -> Vector3:
	var sum := Vector3.ZERO
	for part in fighter._parts:
		sum += _velocity(part) * part.mass
	return sum / fighter._mass


func _com(fighter: Fighter) -> Vector3:
	var sum := Vector3.ZERO
	for part in fighter._parts:
		sum += part.global_position * part.mass
	return sum / fighter._mass


## Limbs are named for a fighter that faces right. The mirror image leads with
## the other side.
func _part(part: String, side: int) -> String:
	if side > 0 or part[-1] not in "LR":
		return part
	return part.left(-1) + ("R" if part.ends_with("L") else "L")


## Strike the front of a part. `impulse` is written for an attacker on +x.
func _strike(stand: Dictionary, part: String, impulse: Vector3, up := 0.0) -> int:
	var side: int = stand.side
	var fighter: Fighter = stand.fighter
	return stand.reaction.strike(fighter._parts, fighter.bodies[_part(part, side)].global_position + Vector3(.08 * side, up, 0),
		impulse * Vector3(side, 1, 1), _soles(fighter), GRAVITY)


## Off its feet, the fighter runs only the weak hinge motors of a doll.
func _go_limp(stand: Dictionary, tier: int) -> void:
	var fighter: Fighter = stand.fighter
	stand.muscles.set_physics_process(false)
	fighter._hit_state = tier
	fighter._hit_clock = 73 if tier == Fighter.HitTier.LAUNCH else 4
	fighter.knocked_down = true
	fighter.grounded = false


## Step `ticks` F60 ticks and record what a viewer can see.
func _watch(stand: Dictionary, ticks: int) -> Dictionary:
	var fighter: Fighter = stand.fighter
	var side: int = stand.side
	var out := {"lean": PackedFloat64Array(), "belt": PackedFloat64Array(), "head": 0.0, "head_at": 0, "torso": 0.0,
		"torso_at": 0, "neck": 0.0, "neck_at": 0, "slide": 0.0, "step": 0.0, "lift": 0.0, "gap": 0.0, "low": INF, "control": -1, "bytes": PackedByteArray()}
	var before := _soles(fighter)
	for tick in ticks + 1:
		if tick:
			for i in stand.rate / 60:
				await physics_frame
		out.lean.append(_lean(fighter) - stand.lean)
		out.belt.append((stand.belt - fighter.pelvis.global_position.x) * side)
		for name in ["Head", "Torso"]:
			var turn: float = rad_to_deg(fighter.bodies[name].rotation.z) * side
			var key: String = name.to_lower()
			if turn > out[key]:
				out[key] = turn
				out[key + "_at"] = tick
		var neck: float = rad_to_deg(fighter.bodies.Head.rotation.z - fighter.bodies.Torso.rotation.z) * side
		if neck < out.neck:
			out.neck = neck
			out.neck_at = tick
		var soles := _soles(fighter)
		var shifts := [absf(soles[0].x - before[0].x), absf(soles[1].x - before[1].x)]
		out.slide = maxf(out.slide, shifts.min())  # one shoe holds the ground
		out.step = maxf(out.step, shifts.max())  # the other can step
		out.lift = maxf(out.lift, minf(soles[0].y, soles[1].y))
		out.low = minf(out.low, fighter.pelvis.global_position.y)
		for i in range(1, fighter._parts.size()):
			var parent: int = fighter._parents[i]
			var a: Vector3 = fighter._parts[i].to_global(fighter._anchors[i] - fighter._rest[i])
			var b: Vector3 = fighter._parts[parent].to_global(fighter._anchors[i] - fighter._rest[parent])
			out.gap = maxf(out.gap, Vector2(a.x - b.x, a.y - b.y).length())
		if out.control < 0 and not stand.reaction.stunned():
			out.control = tick
		for part in fighter._parts:
			out.bytes.append_array(var_to_bytes(part.global_transform))
		out.bytes.append_array(var_to_bytes(stand.reaction.tone))
	return out


func _peak(values: PackedFloat64Array) -> int:
	var best := 0
	for i in values.size():
		if values[i] > values[best]:
			best = i
	return best


## rACwTMDssIE 110.183 s: the head-to-belt line leans 25 degrees more at +6
## ticks and 13 at +12, both shoes hold and the hip moves less than 0.05 m.
func _check_head_flinch(side: int) -> void:
	var stand := await _stand(side)
	_check(_strike(stand, "Head", PUNCH) == Reaction.Severity.FLINCH, "light punch is a flinch", side)
	_check(stand.reaction.stunned(), "light punch interrupts", side)
	var seen := await _watch(stand, 30)
	var top := _peak(seen.lean)
	var peak: float = seen.lean[top]
	_check(peak >= 20 and peak <= 32, "light punch leans the body 25 degrees", [side, peak])
	_check(top >= 5 and top <= 9, "lean peaks at the reference tick", [side, top])
	_check(seen.lean[12] > peak * .3 and seen.lean[12] < peak * .8, "body is halfway back at +12", [side, seen.lean[12], peak])
	_check(absf(seen.lean[23]) < 6, "guard is back by +23", [side, seen.lean[23]])
	_check(seen.head > seen.torso * 2 and seen.head_at <= seen.torso_at, "head whips before the spine",
		[side, seen.head, seen.head_at, seen.torso, seen.torso_at])
	_check(seen.slide < .03 and seen.lift < .02, "shoes hold the ground", [side, seen.slide, seen.lift])
	_check(seen.belt[_peak(seen.belt)] < .14 and seen.low > .6, "belt stays over the shoes", [side, seen.low])
	# 5bfIZyc1oE0 365.717 and 365.950 s: a struck fighter lands a blow 14
	# ticks later and starts an uppercut at +16.
	_check(seen.control >= 6 and seen.control <= 14, "control returns inside the reference bound", [side, seen.control])
	_check(seen.gap < .03, "whip keeps the joints together", [side, seen.gap])
	stand.lab.free()


## sD5j8GSyq4k 170.150 s: a blow on the body leaves the head behind. The neck
## bends 57 degrees toward the attacker by +9, the chest tips 49 away by +15.
func _check_body_blow(side: int) -> void:
	var stand := await _stand(side)
	_strike(stand, "Torso", Vector3.LEFT * 70, .08)
	var seen := await _watch(stand, 40)
	_check(seen.neck < -25 and seen.neck > -60, "neck bends toward the attacker", [side, seen.neck])
	_check(seen.torso > 25 and seen.torso < 50, "chest tips away from the attacker", [side, seen.torso])
	_check(seen.neck_at < seen.torso_at and seen.torso_at <= 15, "neck bends before the chest", [side, seen.neck_at, seen.torso_at])
	_check(seen.belt[_peak(seen.belt)] < .25 and seen.low > .6, "body blow leaves the fighter standing", [side, seen.low])
	stand.lab.free()


## rACwTMDssIE 112.017 s: a low kick leaves both shoes down and the body is
## upright again at +18 to +20 ticks.
func _check_low_and_limb_hits(side: int) -> void:
	for part: String in ["Torso", "Pelvis", "ThighL", "LowerArmL"]:
		var stand := await _stand(side)
		var fighter: Fighter = stand.fighter
		var from := {}
		for name in fighter.bodies:
			from[name] = fighter.bodies[name].global_position
		var got := _strike(stand, part, Vector3.LEFT * Reaction.LIGHT_PUNCH)
		_check(got == Reaction.Severity.FLINCH, "light blow never sweeps a planted fighter", [side, part, got])
		var early := await _watch(stand, 2)
		var travel := {}
		for name in fighter.bodies:
			travel[name] = fighter.bodies[name].global_position.distance_to(from[name])
		var farthest: String = travel.keys().reduce(func(a, b): return a if travel[a] >= travel[b] else b)
		_check(farthest == _part(part, side) or (part == "ThighL" and farthest == _part("ShinL", side)), "struck limb moves most",
			[side, part, farthest])
		var seen := await _watch(stand, 26)
		_check(maxf(early.slide, seen.slide) < .04 and seen.lift < .02, "shoes hold under a light blow", [side, part, seen.slide])
		_check(absf(seen.lean[18]) < 5, "body is upright at +20", [side, part, seen.lean[18]])
		_check(seen.control >= 0 and seen.control + 2 <= 14, "control returns after a light blow", [side, part, seen.control])
		if part == "LowerArmL":
			_check(absf(seen.lean[_peak(seen.lean)]) < 4 and seen.low > .66, "arm hit leaves the stance alone", [side, seen.low])
		stand.lab.free()


## bYCJoRnUvY8 461.267 s: the belt leaves at 5.1 m/s, the chest tips away from
## the blow by 43 degrees, the shoes catch it and the fighter does not fall.
func _check_stagger(side: int) -> void:
	var stand := await _stand(side)
	var fighter: Fighter = stand.fighter
	_check(_strike(stand, "Torso", Vector3.LEFT * 5.1 * fighter._mass, -.1) == Reaction.Severity.STAGGER, "heavy blow staggers", side)
	var seen := await _watch(stand, 60)
	var retreat: float = seen.belt[_peak(seen.belt)]
	_check(seen.belt[2] > .1 and seen.belt[2] < .2, "belt gives way at the reference speed", [side, seen.belt[2]])
	_check(retreat > .22 and retreat < .76, "belt goes back no farther than in reference", [side, retreat])
	_check(seen.torso > 15 and seen.torso < 50, "chest tips away from the blow", [side, seen.torso])
	_check(seen.step > .1, "a shoe steps back to catch the body", [side, seen.step])
	_check(seen.low > .6 and absf(seen.lean[60]) < 6, "stagger ends on the feet", [side, seen.low, seen.lean[60]])
	_check(seen.control >= 24 and seen.control <= 40, "stagger outlasts a flinch", [side, seen.control])
	stand.lab.free()


## Outcome against impulse, on one standing body in one tick.
func _check_thresholds(side: int) -> void:
	var stand := await _stand(side)
	var fighter: Fighter = stand.fighter
	var falls := {}
	for part: String in fighter.bodies:
		var worst := Reaction.Severity.NONE as int
		for size in range(5, 200, 5):
			stand.reaction = Reaction.new(fighter._parents)
			var got := _strike(stand, part, Vector3.LEFT * size)
			for body in fighter._parts:
				body.linear_velocity = Vector3.ZERO
				body.angular_velocity = Vector3.ZERO
			_check(got >= worst, "more impulse never gives a lighter reaction", [side, part, size])
			_check(size > Reaction.LIGHT_PUNCH or got < Reaction.Severity.KNOCKDOWN, "light impulse never knocks down", [side, part, size])
			worst = maxi(worst, got)
			if got >= Reaction.Severity.KNOCKDOWN and part not in falls:
				falls[part] = size
	# A blow topples more easily the higher it lands above the shoes.
	_check(falls.Head < falls.Torso and falls.Torso < falls.Pelvis, "high blow topples first", [side, falls])
	_check(falls.Head > Reaction.LIGHT_PUNCH * 3, "one light punch is far from a knockdown", [side, falls])
	stand.lab.free()


## Measured reference launch speeds, with the contact at the flash.
func _check_launches(side: int) -> void:
	for take in [
		["rACwTMDssIE 110.417 s uppercut", "ThighL", Vector3(-1.67, 5.52, 0), -1],
		["rACwTMDssIE 112.383 s kick", "ShinL", Vector3(-5.19, 9.21, 0), -1],
		["rACwTMDssIE 63.410 s pot", "Pelvis", Vector3(-4.08, 3.96, 0), -1],
		["same uppercut on the head", "Head", Vector3(-1.67, 5.52, 0), 1],
	]:
		var stand := await _stand(side)
		var fighter: Fighter = stand.fighter
		# The victim steps into the blow. That momentum must survive it.
		for body in fighter._parts:
			body.linear_velocity = Vector3(.8 * side, 0, 0)
		var start := _com(fighter)
		var got := _strike(stand, take[1], take[2] * fighter._mass)
		_check(got == Reaction.Severity.LAUNCH and stand.reaction.stunned(), "reference launch leaves the ground", [side, take[0], got])
		var want: Vector3 = (take[2] + Vector3(.8, 0, 0)) * Vector3(side, 1, 1)
		_check(_com_velocity(fighter).distance_to(want) < .05, "blow adds to the victim's momentum",
			[side, take[0], _com_velocity(fighter), want])
		_go_limp(stand, Fighter.HitTier.LAUNCH)
		var seen := await _watch(stand, 12)
		_check(seen.lean[12] * take[3] > 8, "body turns about the contact", [side, take[0], seen.lean[12]])
		var time := .2
		var rise: float = take[2].y * time - GRAVITY * time * time / 2
		_check(absf(_com(fighter).y - start.y - rise) < .1, "flight follows gravity", [side, take[0], _com(fighter).y - start.y, rise])
		_check(seen.gap < .03, "launch keeps the joints together", [side, take[0], seen.gap])
		stand.lab.free()


## qDTqTf1FLE8 198.900 s: a fast blow at the ankles takes the feet away. The
## head stays behind and falls toward the attacker.
func _check_sweep(side: int) -> void:
	var stand := await _stand(side)
	var fighter: Fighter = stand.fighter
	_check(_strike(stand, "ShinL", Vector3.LEFT * 9.1 * fighter._mass) == Reaction.Severity.KNOCKDOWN, "sweep knocks down", side)
	_check(is_inf(stand.reaction.stun_left()), "limp fall lasts until the recovery ring", side)
	_go_limp(stand, Fighter.HitTier.SWEEP_KNOCKDOWN)
	var seen := await _watch(stand, 9)
	_check(seen.lean[9] < -30, "feet leave first", [side, seen.lean[9]])
	_check(seen.belt[9] > .6, "body slides with the blow", [side, seen.belt[9]])
	stand.lab.free()


## rACwTMDssIE 110.183 to 110.417 s: blows in a chain land 14 to 20 ticks apart.
func _check_combo(side: int) -> void:
	var single := await _stand(side)
	_strike(single, "Head", PUNCH)
	var one: float = single.reaction.stun_left()
	var alone := await _watch(single, 30)
	single.lab.free()

	var chain := await _stand(side)
	_strike(chain, "Head", PUNCH)
	await _watch(chain, 16)
	_check(not chain.reaction.stunned(), "a light chain leaves a gap to answer", side)
	_check(_strike(chain, "Head", PUNCH) == Reaction.Severity.FLINCH, "second light punch is a flinch", side)
	var seen := await _watch(chain, 24)
	_check(seen.lift < .02 and absf(seen.lean[24]) < 7, "light chain leaves the fighter standing", [side, seen.lean[24]])
	chain.lab.free()

	var fast := await _stand(side)
	_strike(fast, "Head", PUNCH)
	var weak: PackedFloat64Array = fast.reaction.tone.duplicate()
	await _watch(fast, 4)
	_strike(fast, "Head", PUNCH)
	for i in weak.size():
		_check(fast.reaction.tone[i] < weak[i], "second blow leaves less tone than the first", [side, i])
	_check(fast.reaction.stun_left() > one, "second blow extends the stun", [side, fast.reaction.stun_left(), one])
	var deeper := await _watch(fast, 24)
	_check(deeper.lean[_peak(deeper.lean)] > alone.lean[_peak(alone.lean)] + 5, "second blow bends the body further",
		[side, deeper.lean[_peak(deeper.lean)]])
	fast.lab.free()


## KYnpr34hca0 17.651 to 18.385 s: the victim of a chain already moves back at up
## to 1.6 m/s, takes the next blows and does not fall.
func _check_moving_victim(side: int) -> void:
	var got := {}
	for shoes: String in ["at rest", "moving along", "planted"]:
		var stand := await _stand(side)
		var fighter: Fighter = stand.fighter
		for body in fighter._parts:
			if shoes == "moving along" or (shoes == "planted" and not body.name.begins_with("Shin")):
				body.linear_velocity = Vector3(-1.7 * side, 0, 0)
		got[shoes] = _strike(stand, "Torso", Vector3.LEFT * 75)
		if shoes == "moving along":
			var seen := await _watch(stand, 60)
			_check(seen.torso < 57 and seen.low > .6 and absf(seen.lean[60]) < 8, "moving victim stays on the feet",
				[side, seen.torso, seen.low, seen.lean[60]])
		stand.lab.free()
	_check(got["at rest"] == Reaction.Severity.STAGGER and got["moving along"] == Reaction.Severity.STAGGER,
		"a step does not turn a stagger into a fall", [side, got])
	_check(got.planted == Reaction.Severity.KNOCKDOWN, "a body that already tips over its shoes falls", [side, got])


## Weaker motors change the pose. They must not push the whole body.
func _check_slack_is_internal(side: int) -> void:
	var stand := await _stand(side)
	var fighter: Fighter = stand.fighter
	_strike(stand, "Head", PUNCH)
	await _watch(stand, 3)
	var chest := _velocity(fighter.bodies.Torso)
	var whole := _com_velocity(fighter)
	stand.reaction.slacken(fighter._parts, fighter._angular, fighter._drives, .1)
	_check(_com_velocity(fighter).distance_to(whole) < 1e-3, "slack does not move the centre of mass", side)
	_check(_velocity(fighter.bodies.Torso).distance_to(chest) > .01, "slack weakens the pose motors", side)
	stand.lab.free()


## Ring to stand takes 14 to 21 ticks in reference. Tone must be back by then, from
## the belt outward, and the curve must not depend on the step length.
func _check_recovery() -> void:
	var stand := await _stand(1)
	var parents: Array[int] = stand.fighter._parents
	stand.lab.free()
	var back := {}
	for rate in [60, 120]:
		var reaction := Reaction.new(parents)
		reaction.limp = true
		reaction.severity = Reaction.Severity.KNOCKDOWN
		reaction.tone.fill(Reaction.LIMP)
		for i in rate:
			reaction.step(1.0 / rate)
		_check(reaction.tone[0] == Reaction.LIMP and reaction.stunned(), "limp body stays limp on the floor", rate)
		reaction.gather()
		var ticks := PackedInt32Array()
		ticks.resize(parents.size())
		ticks.fill(-1)
		var curve := PackedFloat64Array()
		for tick in range(1, 61):
			for i in rate / 60:
				reaction.step(1.0 / rate)
			curve.append_array(reaction.tone)
			for i in ticks.size():
				if ticks[i] < 0 and reaction.tone[i] >= Reaction.CONTROL:
					ticks[i] = tick
		_check(ticks[0] < ticks[1] and ticks[1] < ticks[2] and ticks[3] < ticks[4], "strength returns from the belt outward", ticks)
		_check(ticks[4] <= 21 and ticks[6] <= 21 and ticks[2] <= 21, "strength is back inside the reference stand-up", ticks)
		_check(reaction.severity == Reaction.Severity.NONE and not reaction.stunned(), "recovery ends", reaction.severity)
		back[rate] = curve
	for i in back[60].size():
		if absf(back[60][i] - back[120][i]) > .011:
			_check(false, "recovery matches at 60 and 120 Hz", [i, back[60][i], back[120][i]])
			return
	_check(true, "recovery matches at 60 and 120 Hz")


## Without a blow the profile must not touch the fighter.
func _check_rest_is_neutral() -> void:
	var traces := []
	for active in [true, false]:
		var stand := await _stand(1)
		stand.muscles.set_physics_process(active)
		var seen := await _watch(stand, 30)
		traces.append(seen.bytes)
		stand.lab.free()
	_check(traces[0] == traces[1], "profile at rest changes nothing")


func _check_rates_agree() -> void:
	var runs := {}
	for rate in [60, 120]:
		var flinch := await _stand(1, rate)
		_strike(flinch, "Head", PUNCH)
		var stun: float = flinch.reaction.stun_left() * 60
		var seen := await _watch(flinch, 24)
		flinch.lab.free()
		var launch := await _stand(1, rate)
		_strike(launch, "ShinL", Vector3(-5.19, 9.21, 0) * launch.fighter._mass)
		_go_limp(launch, Fighter.HitTier.LAUNCH)
		await _watch(launch, 18)
		runs[rate] = {"seen": seen, "stun": stun, "com": _com(launch.fighter)}
		launch.lab.free()
	Engine.physics_ticks_per_second = hz
	var a: Dictionary = runs[60]
	var b: Dictionary = runs[120]
	_check(absf(a.stun - b.stun) < .5 and absi(a.seen.control - b.seen.control) <= 1, "stun matches at both rates", [a.stun, b.stun])
	_check(absi(_peak(a.seen.lean) - _peak(b.seen.lean)) <= 1, "peak tick matches at both rates")
	for tick in a.seen.lean.size():
		_check(absf(a.seen.lean[tick] - b.seen.lean[tick]) < 3.5, "flinch matches at both rates", [tick, a.seen.lean[tick], b.seen.lean[tick]])
	_check(a.com.distance_to(b.com) < .08, "launch matches at both rates", [a.com, b.com])


func _check_determinism() -> void:
	for blow in [["Head", PUNCH], ["Torso", Vector3.LEFT * 80]]:
		var traces := []
		for run in 2:
			var stand := await _stand(1)
			_strike(stand, blow[0], blow[1])
			var seen := await _watch(stand, 40)
			traces.append(seen.bytes)
			stand.lab.free()
		_check(traces[0] == traces[1], "same blow gives the same bytes", blow)
