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
	# Grips and carries place the hands themselves.
	var gripping := is_instance_valid(fighter.held_prop) or is_instance_valid(fighter.carrying)
	for side: String in _lift:
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		var hand := lower.get_node("Hand" + side) as Node3D
		var want := 0.0 if gripping else _needed(torso, lower, hand)
		_lift[side] = move_toward(_lift[side], want, dt * (RISE if want > _lift[side] else FALL))
		if _lift[side] > .001 and not gripping:
			_raise(upper, lower, hand, _lift[side])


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


# Two-bone refit. The elbow keeps its side and swings forward with the wrist.
func _raise(upper: Node3D, lower: Node3D, hand: Node3D, lift: float) -> void:
	var shoulder := upper.global_position
	var span := hand.global_position + Vector3.BACK * lift - shoulder
	var a := lower.position.length()
	var b := hand.position.length()
	var length := clampf(span.length(), absf(a - b) + .001, a + b - .001)
	var axis := span.normalized()
	var along := (length * length + a * a - b * b) / (2 * length)
	var pole := (lower.global_position - shoulder + Vector3.BACK * lift * .5).slide(axis)
	if pole.length_squared() < 1e-6:
		pole = Vector3.DOWN.slide(axis)
	var elbow := axis * along + pole.normalized() * sqrt(maxf(0, a * a - along * along))
	upper.global_basis = _swing(upper, lower.position, elbow)
	lower.global_basis = _swing(lower, hand.position, axis * length - elbow)


# Smallest turn that points a bone along `line`, so sleeves and fists keep their roll.
func _swing(joint: Node3D, bone: Vector3, line: Vector3) -> Basis:
	var now := (joint.global_basis * bone).normalized()
	return Basis(Quaternion(now, line.normalized())) * joint.global_basis
