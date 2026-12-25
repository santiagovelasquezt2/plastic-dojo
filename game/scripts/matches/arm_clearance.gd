extends RefCounted
## Last visual pass on the arms. The physics arms are planar, so an arm that
## crosses the body has no depth of its own and would pass through the chest.
## The original always carries it in front (rACw 122.456-123.056, 37 of 37 frames).
## Lifts the forearm and fist toward the camera, only as far as the trunk needs,
## and refits the elbow with the real bone lengths. Bodies and hitboxes do not move.
## Hats are left alone: in the original a punch goes straight through the brim.

const TRUNK := Vector2(.175, .125)       # Half width and depth, m. Chest shells are .18-.19 x .13.
const SPAN := Vector4(-.30, -.18, .30, .42) # Fade in, full, full, fade out along the spine.
const FOREARM := .045
const FIST := .075
const RISE := 6.0                        # m/s. A crossing arm clears within three frames.
const FALL := 3.0

var _lift := {"L": 0.0, "R": 0.0}


func apply(rig: Node3D, fighter: ActiveRagdollFighter, dt: float) -> void:
	var torso := rig.get_node("Pelvis/Torso") as Node3D
	var prop := fighter.held_prop if is_instance_valid(fighter.held_prop) else null
	var one_handed: bool = prop != null and prop.kind in [&"nunchaku", &"fish", &"shuriken"]
	for side: String in _lift:
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		# A carried fighter hangs limp and does overlap in the original.
		# Grips and carries place their hands themselves. A free hand is still ours.
		var gripping: bool = is_instance_valid(fighter.carrying) or is_instance_valid(fighter.held_by) or (prop != null
			and not (one_handed and prop._hand != fighter.bodies["LowerArm" + side]))
		var want := 0.0 if gripping else _needed(torso, lower, hand)
		_lift[side] = move_toward(_lift[side], want, dt * (RISE if want > _lift[side] else FALL))
		if _lift[side] > .001 and not gripping:
			_raise(upper, lower, hand, _lift[side])
			# Foreshortening moves the hand over a thicker part of the trunk.
			var left := _needed(torso, lower, hand) * minf(1.0, _lift[side] / maxf(want, .001))
			if left > .001:
				_raise(upper, lower, hand, left)


# How far the wrist must come forward for the forearm and fist to leave the trunk.
func _needed(torso: Node3D, lower: Node3D, hand: Node3D) -> float:
	var elbow := lower.global_position
	var wrist := hand.global_position
	var need := maxf(_exit(torso, wrist, FOREARM), _exit(torso, hand.to_global(Vector3(0, -.13, .015)), FIST))
	for share in [.5, .75]:
		need = maxf(need, _exit(torso, elbow.lerp(wrist, share), FOREARM) / share)
	return minf(need, .38)


# Distance from a point inside the trunk to its front surface, toward the camera.
func _exit(torso: Node3D, point: Vector3, radius: float) -> float:
	var frame := torso.global_basis.orthonormalized()
	var at := (point - torso.global_position) * frame
	var along := Vector3.BACK * frame
	var size := TRUNK + Vector2(radius, radius)
	var p := Vector2(at.x, at.z) / size
	var d := Vector2(along.x, along.z) / size
	var inside := 1.0 - p.length_squared()
	if inside <= 0 or d.length_squared() < .01:
		return 0.0
	var b := p.dot(d)
	var reach := (-b + sqrt(b * b + d.length_squared() * inside)) / d.length_squared()
	return reach * smoothstep(SPAN.x, SPAN.y, at.y) * (1.0 - smoothstep(SPAN.z, SPAN.w, at.y))


# Swing the upper arm forward first so the forearm still lies across the chest,
# as in rACw 122.689. Only what the elbow cannot give is taken by the forearm.
func _raise(upper: Node3D, lower: Node3D, hand: Node3D, lift: float) -> void:
	var arm := lower.global_position - upper.global_position
	var forearm := hand.global_position - lower.global_position
	var raised := _forward(arm, lift, .8)
	upper.global_basis = _swing(arm, raised) * upper.global_basis
	lower.global_basis = _swing(hand.global_position - lower.global_position,
		_forward(forearm, lift - (raised.z - arm.z), .9)) * lower.global_basis


# Same length, `gain` further forward, up to `most` of the bone's length.
func _forward(bone: Vector3, gain: float, most: float) -> Vector3:
	var length := bone.length()
	var z := maxf(bone.z, minf(bone.z + gain, length * most))
	var flat := Vector3(bone.x, bone.y, 0)
	if flat.length_squared() < 1e-6:
		flat = Vector3.DOWN
	return flat.normalized() * sqrt(maxf(0, length * length - z * z)) + Vector3.BACK * z


# Smallest turn between two directions, so sleeves and fists keep their roll.
func _swing(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))
