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
var _frontal := 0.0


class Leg:
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	var lead: bool
	var ankle: Vector3
	var toe: Basis
	var hip_socket: Vector3
	var knee_socket: Vector3
	var hip_angle: float
	var flexion: float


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
		leg.hip_socket = leg.thigh.position
		leg.knee_socket = leg.shin.position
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
	# Retain the ankle constraint while the opening guard turns to camera.
	var plant := _weight * (1.0 + _frontal * _weight)
	leg.thigh.global_basis = leg.thigh.global_basis.slerp(upper, plant)
	leg.shin.global_basis = leg.shin.global_basis.slerp(lower, plant)
	# Only the ankle has no Jolt driver. Always blend from its bind rotation.
	leg.foot.basis = Basis.IDENTITY.slerp(leg.shin.global_basis.inverse() * leg.toe, plant)


func release() -> void:
	released = true


# Two-link planar solve for the planted sweep and celebration dips. Measure
# the angle between the actual bind segments, including the shin offset.
func _plant_frontal(leg: Leg, side: int, ground: float, reach: float) -> void:
	var socket := _pelvis.to_global(leg.hip_socket)
	var drop := socket.y - ground + ContactShadow.SOLE.y - side * reach * _slope
	var span := Vector2(side * reach, -drop)
	var upper := Vector2(leg.knee_socket.x, leg.knee_socket.y)
	var lower := Vector2(leg.foot.position.x, leg.foot.position.y)
	var cosine := (span.length_squared() - upper.length_squared() - lower.length_squared()) \
		/ (2 * upper.length() * lower.length())
	var fold := acos(clampf(cosine, -1, 1)) + side * upper.angle_to(lower)
	leg.flexion = -side * clampf(fold, 0, deg_to_rad(135))
	leg.hip_angle = (upper + lower.rotated(leg.flexion)).angle_to(span)


# The planar body stops can still be in profile during the turn. Rebuild
# the visible chain at its bind sockets, blending signed hinge angles through
# extension (a shortest-arc quaternion blend can go through the knee stop).
func _face_camera(fighter: ActiveRagdollFighter, front: bool) -> void:
	var angles: Array[float] = []
	var planted := front and fighter._motion.clip == ActiveRagdollFighter.Motion.TAUNT
	if front and not planted:
		angles = fighter._motion.targets()
	for leg in _legs:
		var side := 1 if leg.hip_socket.x > 0 else -1
		if planted:
			_plant_frontal(leg, side, fighter._ground_y, 0.16 if fighter.action == &"taunt" else 0.25)
		elif front:
			var hip := 9 if side == fighter.facing else 5
			leg.hip_angle = deg_to_rad(angles[hip] * fighter.facing)
			leg.flexion = deg_to_rad((angles[hip + 1] - angles[hip]) * fighter.facing)
		leg.thigh.position = leg.thigh.position.lerp(leg.hip_socket, _frontal)
		leg.shin.position = leg.shin.position.lerp(leg.knee_socket, _frontal)
		leg.thigh.global_basis = leg.thigh.global_basis.slerp(Basis(Vector3.BACK, leg.hip_angle), _frontal)
		leg.shin.rotation.z = lerpf(leg.shin.rotation.z, leg.flexion, _frontal)
		leg.foot.basis = Basis.IDENTITY.slerp(leg.shin.global_basis.inverse(), _frontal)


# Match the palms after torso yaw. A planar physics pin alone leaves the
# rendered fist behind the pole, particularly during the opening guard.
func _weapon_arm(side: String, prop: WeaponProp, support: bool) -> void:
	var upper := _torso.get_node("UpperArm" + side) as Node3D
	var lower := upper.get_node("LowerArm" + side) as Node3D
	var wrist := lower.get_node("Hand" + side) as Node3D
	var elbow_socket := _pose[lower].origin
	var palm := wrist.position + Vector3.DOWN * .125
	upper.position = _pose[upper].origin
	lower.position = elbow_socket
	var a := elbow_socket.length()
	var b := palm.length()
	var target := prop.global_position
	if prop.kind == &"staff":
		# Each hand may slide along the shaft, never across it. Intersect
		# the arm's reach sphere with the shaft before bending the elbow.
		var shaft := prop.global_basis.x
		var centre := prop.get_node("Collision").global_position as Vector3
		var to_shoulder := upper.global_position - centre
		var along := to_shoulder.dot(shaft)
		var radius := sqrt(maxf(0, (a + b) ** 2 - to_shoulder.length_squared() + along * along))
		var grip := .385 if side == "L" else -.385
		target = centre + shaft * clampf(grip, along - radius, along + radius)
	var span := target - upper.global_position
	var d := clampf(span.length(), absf(b - a) + .001, a + b - .001)
	var axis := span.normalized()
	var reach := (a * a + d * d - b * b) / (2 * d)
	var bend := Vector3(-.45 if side == "L" else .45, -1, .48 if support else -.32)
	var elbow := axis * reach + bend.slide(axis).normalized() * sqrt(maxf(0, a * a - reach * reach))
	upper.global_basis = Basis(Quaternion(elbow_socket.normalized(), elbow.normalized()))
	lower.global_basis = Basis(Quaternion(palm.normalized(), (span - elbow).normalized()))


func apply(dt: float, fighter: ActiveRagdollFighter) -> void:
	# Physics sync restores the planar +Z bind facing before each pass.
	var front := fighter.action in [&"taunt", &"victory", &"meditate", &"slam"] \
		and fighter._motion != null and fighter._motion.is_frontal_pose()
	var turning := _frontal > 0.0
	_frontal = move_toward(_frontal, 1.0 if front else 0.0, dt * 10.0)
	var profile := fighter.facing * (1.0 - _frontal)
	var armed := fighter.has_melee_weapon() or (fighter.held_prop and fighter.held_prop.kind == &"shuriken")
	var yaw := 32.0
	if armed:
		yaw = -12.0
		if fighter.held_prop.kind == &"staff":
			# Rotate the shoulder line with the grip pair. The palms
			# exchange screen sides without jumping across the shaft.
			yaw = -12 + rad_to_deg(fighter.held_prop.rotation.z) * fighter.facing
			if (not fighter._staff_turn or fighter._weapon_clock < 0) and fighter.action == &"":
				yaw *= .4
		if fighter.action == &"throw":
			yaw += 42 * (1 - smoothstep(3, 8, fighter.frame))
	_torso.rotate_object_local(Vector3.UP, profile * deg_to_rad(yaw))
	_head.rotate_object_local(Vector3.UP, profile * deg_to_rad(30))
	if front or turning:
		_face_camera(fighter, front)
	if armed:
		release()
		fighter.opening_guard = false
		_weight = 0.0
		var left := fighter.held_prop._hand == fighter.bodies.LowerArmL
		_weapon_arm("L" if left else "R", fighter.held_prop, false)
		if fighter.held_prop.kind == &"staff":
			_weapon_arm("R" if left else "L", fighter.held_prop, true)
	if _weight == 0.0:
		return
	if fighter.action != &"" or fighter.health < 100 or fighter.knocked_down \
			or is_instance_valid(fighter.held_by) or (dt > 0.0 and not fighter.grounded) \
			or absf(_pelvis.position.x) > 0.45:
		release()
	fighter.opening_guard = not released
	if released:
		_weight = move_toward(_weight, 0.0, dt * (10.0 if front else 7.5))
	var hip := _pelvis.position
	for joint in _pose:
		joint.transform = joint.transform.interpolate_with(_pose[joint], _weight)
	_pelvis.position = hip + Vector3.UP * (-0.023 if _facing < 0 else 0.008) * _weight
	for leg in _legs:
		_plant(leg)
	_age += dt
	_torso.rotate_object_local(Vector3.RIGHT, 0.03 * _weight * sin(_age * 3.2 + _facing))
