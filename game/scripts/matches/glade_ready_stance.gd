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
var _throw_guard := 0.0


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
	var pole := Basis.IDENTITY
	var upper: Node3D
	var lower: Node3D
	var shoulder_socket: Vector3
	var elbow_socket: Vector3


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
		leg.upper = upper
		leg.lower = lower
		leg.shoulder_socket = upper.position
		leg.elbow_socket = lower.position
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
	if _frontal > 0:
		# The Glade costume also plants at the end of this pass. Ease
		# out the opening solve before the frontal knee pole takes over.
		plant = smoothstep(0.0, 1.0, plant)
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
	# The knee points toward the camera. Rolling around the planted
	# hip-to-ankle line retains both endpoints through each dip.
	leg.pole = Basis(Vector3(span.x, span.y, 0).normalized(), side * deg_to_rad(77))


func _arms(leg: Leg, upper: float, lower: float, weight: float, depth := 0.0) -> void:
	leg.upper.position = leg.upper.position.lerp(leg.shoulder_socket, weight)
	leg.lower.position = leg.lower.position.lerp(leg.elbow_socket, weight)
	var yaw := Basis(Vector3.RIGHT, -depth)
	var shoulder := yaw * Basis(Vector3.BACK, deg_to_rad(upper))
	var elbow := Basis(Vector3.BACK, deg_to_rad(lower))
	leg.upper.global_basis = leg.upper.global_basis.slerp(shoulder, weight)
	leg.lower.global_basis = leg.lower.global_basis.slerp(elbow, weight)


func _gesture(leg: Leg, side: int, fighter: ActiveRagdollFighter) -> void:
	var t := fighter._action_tick
	if fighter.action == &"victory":
		# One straight arm leads each sweep. The other forearm crosses
		# the chest, with the hand reaching the cheek before the reversal.
		var right := smoothstep(20, 36, t) * (1 - smoothstep(48, 60, t))
		var left := 1 - smoothstep(9, 18, t) + smoothstep(61, 77, t)
		var reach := right if side > 0 else left
		var cross := left if side > 0 else right
		var angle := side * (9 + 96 * reach - 102 * cross)
		_arms(leg, angle, side * (8 + 105 * reach - 143 * cross), _frontal, cross * .55)
	elif fighter.action == &"taunt":
		var rise := smoothstep(0, 16, t) * (1 - smoothstep(23, 43, t))
		var counter := smoothstep(28, 36, t) * (1 - smoothstep(36, 53, t))
		var upper := 20 + 91 * rise if side > 0 else -63 - 23 * counter + 34 * smoothstep(38, 55, t)
		var lower := 39 + 86 * rise if side > 0 else upper - 18 + 13 * sin(t * .25)
		_arms(leg, upper, lower, _frontal, .24)
	elif fighter.action == &"meditate":
		var tick := fighter._motion.tick
		var lift := smoothstep(16, 24, tick) if side < 0 else smoothstep(31, 67, tick)
		var gather := smoothstep(80, 111, tick) * (1 - smoothstep(127, 158, tick))
		var bend := lerpf(70, 84 + 5 * sin(tick * .12), lift)
		var fore := lerpf(66, 163 + 5 * cos(tick * .14), lift)
		_arms(leg, side * (bend - 76 * gather), side * (fore + 48 * gather), _frontal, .35)
	elif fighter.action == &"lightning_ball":
		# Cup the settled charge between the forearms at belt height.
		_arms(leg, side * 35, -side * 64, _frontal, .39)
	elif fighter.action == &"slam":
		var raise := smoothstep(31, 49, t)
		var drop := smoothstep(54, 60, t)
		var rebound := smoothstep(62, 71, t)
		var upper := lerpf(34, 151, raise) - 170 * drop + 53 * rebound
		var lower := lerpf(-108, 161, raise) - 178 * drop - 90 * rebound
		_arms(leg, side * upper, side * lower, _frontal, .28 * (1 - raise + rebound))



# The planar body stops can still be in profile during the turn. Rebuild
# the visible chain at its bind sockets, blending signed hinge angles through
# extension (a shortest-arc quaternion blend can go through the knee stop).
func _face_camera(fighter: ActiveRagdollFighter, front: bool) -> void:
	var angles: Array[float] = []
	# Directed shots use the recorded hand timing and crossed ankles.
	var directed := fighter.action != &"" and fighter.action == ActiveRagdollFighter.Motion.directed_take
	var planted := front and (_throw_guard > 0 or fighter.action in [&"taunt", &"victory", &"lightning_ball"])
	var shift := 0.0
	if planted and _throw_guard == 0:
		var settle := fighter.action == &"victory"
		var height := .842 + .016 * sin(fighter.frame * .25)
		if settle:
			height = .852 - .165 * (1 - smoothstep(0, 12, minf(absf(fighter.frame - 21), absf(fighter.frame - 62))))
			# Transfer the weight toward the extended arm while both
			# ankles keep the same horizontal targets.
			shift = -.075 * cos(fighter.frame * TAU / 82) * _frontal
			_pelvis.global_position.x += shift
		if fighter.grounded:
			_pelvis.global_position.y = lerpf(_pelvis.global_position.y, fighter._ground_y + height, _frontal)
		var tilt := clampf(fighter._motion.targets()[1], -15, 15)
		_torso.global_basis = _torso.global_basis.slerp(Basis(Vector3.BACK, deg_to_rad(tilt)), _frontal)
		_head.global_basis = _head.global_basis.slerp(Basis(Vector3.BACK, deg_to_rad(tilt * .47)), _frontal)
	if front and not planted:
		angles = fighter._motion.targets()
	for leg in _legs:
		var side := 1 if leg.hip_socket.x > 0 else -1
		if planted:
			_plant_frontal(leg, side, fighter._ground_y, .31 if _throw_guard > 0 else .086 - side * shift)
		elif front and fighter.action == &"meditate" and not directed:
			# T 8264. The two-link stack is only about 0.4 m high.
			var tuck := smoothstep(12, 23, fighter._motion.tick)
			leg.hip_angle = deg_to_rad(side * lerpf(48, 77, tuck))
			leg.flexion = deg_to_rad(-side * lerpf(20, 134, tuck))
			leg.pole = Basis.IDENTITY
		elif front:
			leg.pole = Basis.IDENTITY
			var hip := 9 if side == fighter.facing else 5
			leg.hip_angle = deg_to_rad(angles[hip] * fighter.facing)
			leg.flexion = deg_to_rad((angles[hip + 1] - angles[hip]) * fighter.facing)
		if front and not directed:
			_gesture(leg, side, fighter)
		leg.thigh.position = leg.thigh.position.lerp(leg.hip_socket, _frontal)
		leg.shin.position = leg.shin.position.lerp(leg.knee_socket, _frontal)
		leg.thigh.global_basis = leg.thigh.global_basis.slerp(leg.pole * Basis(Vector3.BACK, leg.hip_angle), _frontal)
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


# Close the visible hands around the two sides of the load. The Jolt
# arms lie on the arena plane, so the forward depth of a round vessel
# must be solved here, after yaw, using each costume's actual sockets.
func _reach(side: String, point: Vector3, pole: Vector3, weight: float) -> void:
	var upper := _torso.get_node("UpperArm" + side) as Node3D
	var lower := upper.get_node("LowerArm" + side) as Node3D
	var hand := lower.get_node("Hand" + side) as Node3D
	var span := point - upper.global_position
	var axis := span.normalized()
	var a := lower.position.length()
	var b := hand.position.length()
	var distance := clampf(span.length(), absf(a - b) + .001, a + b - .001)
	var along := (distance * distance + a * a - b * b) / (2 * distance)
	var elbow := axis * along + pole.slide(axis).normalized() * sqrt(maxf(0, a * a - along * along))
	var u := Basis(Quaternion(lower.position.normalized(), elbow.normalized()))
	var l := Basis(Quaternion(hand.position.normalized(), (axis * distance - elbow).normalized()))
	var forearm := lower.global_basis
	upper.global_basis = upper.global_basis.slerp(u, weight)
	lower.global_basis = forearm.slerp(l, weight)


func _brace(fighter: ActiveRagdollFighter) -> void:
	var prop := fighter.held_prop
	var cast := fighter.action == &"throw" and fighter._throw_take == 0
	for side in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0
		if prop and prop.kind in [&"clay_pot", &"gold_pot", &"crate"]:
			var radius := .35 if prop.kind == &"crate" else .27
			var center: Vector3 = prop.get_node("Model").global_position
			var rim := center + Vector3(sign_x * radius, .015, -.06)
			_reach(side, rim, Vector3(sign_x, -1, -.2), 1.0)
		elif cast and fighter.frame >= 8:
			var aim := fighter._direction
			var target := _torso.global_position + aim * .84 + Vector3.UP * .1
			_reach(side, target, Vector3(sign_x, -1, .25), 1 - smoothstep(14, 22, fighter.frame))
		elif fighter.carrying:
			var other := fighter.carrying
			var load := other.pelvis if sign_x == fighter.facing else other.bodies.Head
			var target := load.global_position + Vector3(0, -.13, .08)
			_reach(side, target, Vector3(sign_x, 0, .6), 1.0)
		elif fighter.action == &"grab" and fighter._direction.y >= -.3:
			# G5386–5387. One hand seeks the face as the other goes
			# straight to the belt. Preserve the crouching item reach.
			var height := -.20 if sign_x == fighter.facing else .26
			var target := _torso.global_position + fighter._direction * .84 + Vector3.UP * (.27 + height)
			var weight := smoothstep(6, 11, fighter.frame) * (1 - smoothstep(15, 22, fighter.frame))
			_reach(side, target, Vector3(sign_x, -1, .3), weight)
		elif _throw_guard > 0:
			var high := sign_x == fighter.facing
			var offset := Vector3(sign_x * .23, .37 if high else .19, .27)
			_reach(side, _torso.global_position + offset, Vector3(sign_x, -1, -.15), _frontal)


func apply(dt: float, fighter: ActiveRagdollFighter) -> void:
	# Physics sync restores the planar +Z bind facing before each pass.
	var front := fighter.action in [&"taunt", &"victory", &"meditate", &"slam"] \
		and fighter._motion != null and fighter._motion.is_frontal_pose()
	# Turn while the feet are lifting, before the recorded shin crossing.
	if fighter.action == &"meditate" and fighter._motion and fighter._motion.tick < 12:
		front = fighter._motion.tick >= 4
	if fighter.action == &"lightning_ball" and fighter.grounded:
		front = fighter._action_tick <= 18
	# Keep the planted guard through the apex, releasing on fresh input.
	if fighter.action == &"throw" and not fighter._prop_throw and fighter.frame >= 20 and fighter.grounded:
		_throw_guard = .42
	elif fighter.action == &"" and fighter.grounded and not fighter.knocked_down and absf(fighter._axis) < .05:
		_throw_guard = maxf(0, _throw_guard - dt)
	else:
		_throw_guard = 0
	front = front or _throw_guard > 0
	var turning := _frontal > 0.0
	_frontal = move_toward(_frontal, 1.0 if front else 0.0, dt * 10.0)
	var profile := fighter.facing * (1.0 - _frontal)
	var bracket := fighter._motion != null and fighter._motion.clip == ActiveRagdollFighter.Motion.CARRY
	if bracket or fighter.carrying:
		profile *= .24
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
	elif fighter.carrying or bracket or _throw_guard > 0 or fighter.action == &"grab" \
			or (fighter.action == &"throw" and fighter._throw_take == 0):
		_brace(fighter)
	if _weight == 0.0:
		return
	if fighter.action != &"" or fighter.held_prop or fighter.health < 100 or fighter.knocked_down \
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
