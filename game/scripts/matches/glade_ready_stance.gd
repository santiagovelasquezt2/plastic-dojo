extends RefCounted
## Glade [05]. Build the opening guard once from the neutral rig's socket
## lengths. Blend back to Jolt's moving transforms as soon as play begins.

const ContactShadow := preload("res://scenes/characters/contact_shadow.gd")

var _pose: Dictionary[Node3D, Transform3D] = {}
var _legs: Array[Leg] = []
var released := false
var _slope: float
var _pelvis: Node3D
var _torso: Node3D
var _head: Node3D
var _weight := 1.0
var _age := 0.0
var _facing: int


class Leg:
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	var lead: bool
	var ankle: Vector3
	var toe: Basis


func _init(rig: Node3D, facing: int) -> void:
	_facing = facing
	_pelvis = rig.get_node("Pelvis")
	_torso = _pelvis.get_node("Torso")
	_head = _torso.get_node("Head")
	# P1 sits into the knees. P2 leans back over a narrower base.
	var low := facing < 0
	# Sample the actual spawn, including custom starts and upper decks.
	var space := rig.get_world_3d().direct_space_state
	var heights: Array[float] = []
	for dx in [-0.2, 0.2]:
		var at: Vector3 = _pelvis.global_position + Vector3.RIGHT * dx
		var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 1.3,
			ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM)
		var floor_hit := space.intersect_ray(ray)
		if floor_hit and floor_hit.normal.y > 0.55:
			heights.append(floor_hit.position.y)
	if heights.size() == 2 and absf(heights[1] - heights[0]) < 0.2:
		_slope = (heights[1] - heights[0]) / 0.4
	_pelvis.rotation_degrees = Vector3(0, facing * (66 if low else 54), 0)
	_torso.global_rotation_degrees = Vector3(0, facing * (61 if low else 76), 0)
	_torso.global_rotate(Vector3.BACK, facing * deg_to_rad(-5 if low else 9))
	_head.global_rotation_degrees = Vector3(6 if low else -3, facing * 82, 0)
	for side: String in ["L", "R"]:
		var lead := (side == "L") == (facing > 0)
		var leg := Leg.new()
		leg.lead = lead
		leg.thigh = _pelvis.get_node("Thigh" + side)
		leg.shin = leg.thigh.get_node("Shin" + side)
		leg.foot = leg.shin.get_node("Foot" + side)
		var upper: Node3D = _torso.get_node("UpperArm" + side)
		var lower: Node3D = upper.get_node("LowerArm" + side)
		var hand: Node3D = lower.get_node("Hand" + side)
		# Stagger the feet along the two opening slopes. Keep the trailing
		# foot closer to the camera and turn the leading toe into the arena.
		var x := (0.16 if lead else -0.07) if low else (0.13 if lead else 0.03)
		var z := (0.135 if low else 0.08) * (-1 if lead else 1)
		var yaw := deg_to_rad(facing * (78 if lead else 32))
		var sole := Vector3(x * facing, x * facing * _slope, z)
		leg.toe = Basis(Vector3.UP, yaw)
		leg.ankle = sole - leg.toe * ContactShadow.SOLE
		_legs.append(leg)
		if lead:
			_aim(upper, lower, Vector3(0.13, -0.10, 0.06))
			_aim(lower, hand, Vector3(0.04, 0.125, 0.16) if low else Vector3(0.14, 0.12, 0.10))
		else:
			_aim(upper, lower, Vector3(-0.13, -0.13, 0.04) if low else Vector3(0.12, -0.04, 0.06))
			_aim(lower, hand, Vector3(-0.035, 0.08, 0.16) if low else Vector3(0.16, 0.04, -0.08))
		for joint: Node3D in [leg.thigh, leg.shin, upper, lower]:
			_pose[joint] = joint.transform
	for joint: Node3D in [_pelvis, _torso, _head]:
		_pose[joint] = joint.transform


func _aim(base: Node3D, tip: Node3D, direction: Vector3) -> void:
	direction.x *= _facing
	base.global_basis = Basis(Quaternion(tip.position.normalized(), direction.normalized()))


# Two-link solve as the physics pelvis settles. Use the original lengths and
# bend the knees forward, never translating a knee or ankle out of its socket.
func _plant(leg: Leg) -> void:
	var target := _pelvis.get_parent_node_3d().global_position + leg.ankle
	target += Vector3(1, _slope, 0) * _pelvis.position.x
	var span := target - leg.thigh.global_position
	var axis := span.normalized()
	var length := span.length()
	var a := leg.shin.position.length()
	var b := leg.foot.position.length()
	var along := (length * length + a * a - b * b) / (2.0 * length)
	var bend := Vector3(_facing, 0, -0.4 if leg.lead else 0.65).slide(axis).normalized()
	var knee := axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
	var upper := Basis(Quaternion(leg.shin.position.normalized(), knee.normalized()))
	var lower := Basis(Quaternion(leg.foot.position.normalized(), (span - knee).normalized()))
	leg.thigh.global_basis = leg.thigh.global_basis.slerp(upper, _weight)
	leg.shin.global_basis = leg.shin.global_basis.slerp(lower, _weight)
	# Only the ankle has no Jolt driver. Always blend from its bind rotation.
	leg.foot.basis = Basis.IDENTITY.slerp(leg.shin.global_basis.inverse() * leg.toe, _weight)


func release() -> void:
	released = true


func apply(dt: float, fighter: ActiveRagdollFighter) -> void:
	# Preserve the live combat facing after each planar physics sync.
	_torso.rotate_object_local(Vector3.UP, fighter.facing * deg_to_rad(32))
	_head.rotate_object_local(Vector3.UP, fighter.facing * deg_to_rad(30))
	if _weight == 0.0:
		return
	if fighter.action != &"" or fighter.health < 100 or fighter.knocked_down \
			or is_instance_valid(fighter.held_by) or (dt > 0.0 and not fighter.grounded) \
			or absf(_pelvis.position.x) > 0.45:
		release()
	fighter.opening_guard = not released
	if released:
		_weight = move_toward(_weight, 0.0, dt * 7.5)
	var hip := _pelvis.position
	for joint in _pose:
		joint.transform = joint.transform.interpolate_with(_pose[joint], _weight)
	_pelvis.position = hip + Vector3.UP * (-0.023 if _facing < 0 else 0.008) * _weight
	for leg in _legs:
		_plant(leg)
	_age += dt
	_torso.rotate_object_local(Vector3.RIGHT, 0.03 * _weight * sin(_age * 3.2 + _facing))
