extends RefCounted
## Last visual pass on the arms. The physics arms are planar, so an arm that
## crosses the body has no depth of its own and sinks into the chest. No reference
## frame studied shows that, and a turn carries both forearms in front of the
## chest (rACw 122.64-122.74). Each arm gets the smallest lift toward the camera
## that frees it: the elbow swings forward, the forearm stays across the body, and
## the bone lengths hold.
## Bodies and hitboxes do not move. Hats are left alone: in the original a punch
## goes straight through the wearer's brim.

const TRUNK := Vector2(.175, .125) # Half width and depth, m.
const MIDDLE := .08                # Centre and half height, chest to hips.
const HALF := .32
const FOREARM := .07
const FIST := .075
const REACH := .125                # Wrist to the middle of the fist.
const FIST_GAP := .17              # Centre to centre when the fists touch.
const TOUCH := -.1                 # The lift ramps in from just outside the trunk
const SUNK := .4                   # to about 4 cm inside, so its edge is not a step.
const CHIN := .04                  # A lifted fist near the face goes this much lower.
const REST := .02
const TRACE := .01                 # What is left of a fading lift counts as none, or a raised fist grazes the hat.
const RISE := 20.0                 # Smoothing rates, 1/s.
const FALL := 6.0
const FLY := 25.0
const LET_GO := 14.0
const PART := 20.0
# Poses with their own depth. They turn the shells, not the trunk node.
const POSED: Array[StringName] = [&"taunt", &"victory", &"slam", &"meditate", &"lightning_ball"]

var _lift := {"L": 0.0, "R": 0.0}
var _way := {"L": 1.0, "R": 1.0} # +1 passes in front of the body, -1 behind it.
var _apart := Vector2.ZERO
var _facing := 0
var _turning := 0.0


func apply(rig: Node3D, fighter: ActiveRagdollFighter, dt: float) -> void:
	var torso := rig.get_node("Pelvis/Torso") as Node3D
	# Limp, carried and posed fighters overlap in the original too.
	var idle: bool = fighter.knocked_down or fighter.in_hitstun() or is_instance_valid(fighter.held_by) \
		or is_instance_valid(fighter.carrying) or fighter.holding_prop or fighter.action in POSED
	var prop := fighter.held_prop if is_instance_valid(fighter.held_prop) else null
	var one_handed: bool = prop != null and prop.kind in [&"nunchaku", &"fish", &"shuriken"]
	var before := {}
	var after := {}
	var used := {}
	_turning = .2 if _facing != fighter.facing else maxf(0, _turning - dt)
	for side: String in _lift:
		var lower := torso.get_node("UpperArm%s/LowerArm%s" % [side, side]) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		# A grip places its own hand. The free hand is still ours.
		var grips: bool = prop != null and (not one_handed or prop._hand == fighter.bodies["LowerArm" + side])
		var free := idle or grips
		var arm: Array[Vector3] = [(lower.get_parent() as Node3D).global_position, lower.global_position, hand.global_position]
		var bare := _depth(torso, arm, 0.0)
		if free or _turning > 0 or (bare <= 0 and absf(_lift[side]) < REST):
			# Which side of the body the arm is on. It never crosses through, but a turn picks again.
			var fist := _local(torso, arm[2] + (arm[2] - arm[1]).normalized() * REACH)
			_way[side] = -1.0 if fist.z < -.6 * TRUNK.y and absf(fist.x) < TRUNK.x + FIST else 1.0
		var want := 0.0 if free else _wanted(torso, arm, _way[side], bare)
		if _facing == 0:
			_lift[side] = want
		var rate := LET_GO if free else (RISE if absf(want) > absf(_lift[side])
			# Settle slowly at the trunk's edge. Further out let go fast.
			else lerpf(FALL, FLY, clampf(-bare, 0.0, 1.0)))
		_lift[side] = lerpf(_lift[side], want, 1.0 - exp(-rate * dt))
		before[side] = arm
		used[side] = signf(_lift[side]) * maxf(0, absf(_lift[side]) - TRACE)
		after[side] = _place(arm, used[side]) if used[side] != 0 else arm
	_facing = fighter.facing
	_part_fists(after, used, not idle and prop == null, dt)
	for side: String in _lift:
		if before[side] == after[side]:
			continue
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		upper.global_basis = _swing(before[side][1] - before[side][0], after[side][1] - after[side][0]) * upper.global_basis
		lower.global_basis = _swing(hand.global_position - lower.global_position,
			after[side][2] - after[side][1]) * lower.global_basis


# An arm lifted onto the other fist would share its place. Swing the lifted forearms
# apart on screen until the fists touch. The far fist goes over the near one on a tie.
func _part_fists(arms: Dictionary, used: Dictionary, on: bool, dt: float) -> void:
	var fists := {}
	for side: String in arms:
		fists[side] = arms[side][2] + (arms[side][2] - arms[side][1]).normalized() * REACH
	var gap: Vector3 = fists.L - fists.R
	var flat := Vector2(gap.x, gap.y)
	var short := maxf(0, sqrt(maxf(0, FIST_GAP * FIST_GAP - gap.z * gap.z)) - flat.length()) if on else 0.0
	_apart = _apart.lerp((flat + Vector2(0, .05 * signf(_facing))).normalized() * short, 1.0 - exp(-PART * dt))
	if _apart.length() < .001:
		return
	# Only lifted arms give way. A free arm may be striking.
	var share := {"L": minf(1.0, absf(used.L) / .1), "R": minf(1.0, absf(used.R) / .1)}
	for side: String in arms:
		if share[side] < .01:
			continue
		var arm: Array[Vector3] = arms[side].duplicate()
		var push: Vector2 = _apart * (share[side] / maxf(1.0, share.L + share.R)) * (1 if side == "L" else -1)
		var line: Vector3 = fists[side] + Vector3(push.x, push.y, 0) - arm[1]
		arm[2] = arm[1] + line.normalized() * arm[1].distance_to(arm[2])
		arms[side] = arm


## Smallest lift that frees the forearm and fist, or the best one found.
func _wanted(torso: Node3D, arm: Array[Vector3], way: float, bare: float) -> float:
	if bare <= TOUCH:
		return 0.0
	var depth := bare
	var best := 0.0
	var low := 0.0
	var high := -1.0
	for i in range(1, 8):
		var lift := i * .04
		var now := _depth(torso, arm, lift * way)
		if now < depth:
			depth = now
			best = lift
		if now <= 0:
			high = lift
			break
		low = lift
	if high >= 0:
		for i in 5:
			best = (low + high) * .5
			if _depth(torso, arm, best * way) > 0:
				low = best
			else:
				high = best
		best = high
	return best * way * smoothstep(TOUCH, SUNK, bare)


# Above zero while any part of the lifted forearm or fist is inside the trunk.
func _depth(torso: Node3D, arm: Array[Vector3], lift: float) -> float:
	var moved := _place(arm, lift)
	var bone := moved[2] - moved[1]
	var deepest := _inside(_local(torso, moved[2] + bone.normalized() * REACH), FIST)
	for share: float in [.3, .65, 1.0]:
		deepest = maxf(deepest, _inside(_local(torso, moved[1] + bone * share), FOREARM))
	return deepest


func _local(torso: Node3D, point: Vector3) -> Vector3:
	return (point - torso.global_position) * torso.global_basis.orthonormalized()


func _inside(at: Vector3, radius: float) -> float:
	return 1.0 - (at.x / (TRUNK.x + radius)) ** 2 - (at.z / (TRUNK.y + radius)) ** 2 \
		- ((at.y - MIDDLE) / (HALF + radius)) ** 4


# Shoulder, elbow and wrist once the arm is lifted. The upper arm swings forward
# first, so the forearm keeps lying across the body and only adds what is missing.
func _place(arm: Array[Vector3], lift: float) -> Array[Vector3]:
	var upper := arm[1] - arm[0]
	var raised := _forward(upper, lift, .85)
	var forearm := _forward(arm[2] - arm[1], lift - (raised.z - upper.z), .88)
	# The elbow rises as it swings. Lower a high fist again, so it does not ride up over the face.
	var flat := Vector2(forearm.x, forearm.y)
	var long := flat.length()
	if long > .001:
		var bare := arm[2].y - arm[0].y
		var weight := smoothstep(-.28, -.1, bare) * smoothstep(.32, 1, absf(flat.x) / long)
		var y := flat.y + minf(0, bare - CHIN * minf(1, absf(lift) / .1) - raised.y - flat.y) * weight
		y = maxf(y, minf(flat.y, -.5 * long))
		forearm = Vector3(signf(flat.x) * sqrt(maxf(0, long * long - y * y)), y, forearm.z)
	return [arm[0], arm[0] + raised, arm[0] + raised + forearm]


# The same bone with `gain` more depth, up to `most` of its length.
func _forward(bone: Vector3, gain: float, most: float) -> Vector3:
	var length := bone.length()
	var z := maxf(bone.z, minf(bone.z + gain, length * most)) if gain > 0 \
		else minf(bone.z, maxf(bone.z + gain, -length * most))
	var flat := Vector3(bone.x, bone.y, 0)
	if flat.length() < .001:
		flat = Vector3.DOWN
	return flat.normalized() * sqrt(maxf(0, length * length - z * z)) + Vector3.BACK * z


# Smallest turn between two directions, so sleeves and fists keep their roll.
func _swing(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))
