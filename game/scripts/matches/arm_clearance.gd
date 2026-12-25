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
const REST := .004
const RISE := 20.0                 # Smoothing rates, 1/s.
const FALL := 6.0
const LET_GO := 25.0
# Poses with their own depth. They turn the shells, not the trunk node.
const POSED: Array[StringName] = [&"taunt", &"victory", &"slam", &"meditate", &"lightning_ball"]

var _lift := {"L": 0.0, "R": 0.0}
var _way := {"L": 1.0, "R": 1.0} # +1 passes in front of the body, -1 behind it.
var _started := false


func apply(rig: Node3D, fighter: ActiveRagdollFighter, dt: float) -> void:
	var torso := rig.get_node("Pelvis/Torso") as Node3D
	# Limp, carried and posed fighters overlap in the original too.
	var idle: bool = fighter.knocked_down or fighter.in_hitstun() or is_instance_valid(fighter.held_by) \
		or is_instance_valid(fighter.carrying) or fighter.holding_prop or fighter.action in POSED
	var prop := fighter.held_prop if is_instance_valid(fighter.held_prop) else null
	var one_handed: bool = prop != null and prop.kind in [&"nunchaku", &"fish", &"shuriken"]
	var before := {}
	var after := {}
	for side: String in _lift:
		var lower := torso.get_node("UpperArm%s/LowerArm%s" % [side, side]) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		# A grip places its own hand. The free hand is still ours.
		var grips: bool = prop != null and (not one_handed or prop._hand == fighter.bodies["LowerArm" + side])
		var free := idle or grips
		var arm: Array[Vector3] = [(lower.get_parent() as Node3D).global_position, lower.global_position, hand.global_position]
		var bare := _depth(torso, arm, 0.0)
		var want := 0.0 if free else _wanted(torso, arm, side, bare)
		if not _started:
			_lift[side] = want
		var rate := LET_GO if free else (RISE if absf(want) > absf(_lift[side])
			# Settle slowly on the trunk's edge, where the need flickers. Let go at once further out.
			else lerpf(FALL, LET_GO, clampf(-bare, 0.0, 1.0)))
		_lift[side] = lerpf(_lift[side], want, 1.0 - exp(-rate * dt))
		before[side] = arm
		after[side] = _place(arm, _lift[side]) if absf(_lift[side]) > .001 else arm
	_started = true
	if not idle and prop == null:
		_part_fists(after, fighter.facing)
	for side: String in _lift:
		if before[side] == after[side]:
			continue
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		upper.global_basis = _swing(before[side][1] - before[side][0], after[side][1] - after[side][0]) * upper.global_basis
		lower.global_basis = _swing(hand.global_position - lower.global_position,
			after[side][2] - after[side][1]) * lower.global_basis


# Two arms lifted to the same spot would share it. Swing the forearms apart on
# screen until the fists touch. The far fist goes over the near one on a tie.
func _part_fists(arms: Dictionary, facing: int) -> void:
	var fists := {}
	for side: String in arms:
		fists[side] = arms[side][2] + (arms[side][2] - arms[side][1]).normalized() * REACH
	var gap: Vector3 = fists.L - fists.R
	var apart := Vector2(gap.x, gap.y)
	var share := minf(1.0, maxf(absf(_lift.L), absf(_lift.R)) / .1)
	var push := maxf(0, sqrt(maxf(0, FIST_GAP * FIST_GAP - gap.z * gap.z)) - apart.length()) * .5 * share
	if push < .001:
		return
	var way := (apart + Vector2(0, .05 * signf(facing))).normalized() * push
	for side: String in arms:
		var arm: Array[Vector3] = arms[side].duplicate()
		var line: Vector3 = fists[side] + Vector3(way.x, way.y, 0) * (1 if side == "L" else -1) - arm[1]
		arm[2] = arm[1] + line.normalized() * arm[1].distance_to(arm[2])
		arms[side] = arm


## Smallest signed lift that frees the forearm and fist, or the best one found.
func _wanted(torso: Node3D, arm: Array[Vector3], side: String, bare: float) -> float:
	var depth := bare
	if depth <= 0:
		if absf(_lift[side]) < REST:
			# Remember which side of the body a free arm is on. It never crosses through.
			var fist := _local(torso, arm[2] + (arm[2] - arm[1]).normalized() * REACH)
			_way[side] = -1.0 if fist.z < -.6 * TRUNK.y and absf(fist.x) < TRUNK.x else 1.0
		return 0.0
	var best := 0.0
	var low := 0.0
	var high := -1.0
	for i in range(1, 8):
		var lift := i * .04
		var now := _depth(torso, arm, lift * _way[side])
		if now < depth:
			depth = now
			best = lift
		if now <= 0:
			high = lift
			break
		low = lift
	if high < 0:
		return best * _way[side]
	for i in 5:
		var half := (low + high) * .5
		if _depth(torso, arm, half * _way[side]) > 0:
			low = half
		else:
			high = half
	return high * _way[side]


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
	var forearm := _forward(arm[2] - arm[1], lift - (raised.z - upper.z), .9)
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
