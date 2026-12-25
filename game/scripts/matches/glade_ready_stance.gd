extends RefCounted
## Glade [05]. Build the opening guard once from the neutral rig's socket
## lengths. Blend back to Jolt's moving transforms as soon as play begins.

const ContactShadow := preload("res://scenes/characters/contact_shadow.gd")
const ArmClearance := preload("res://scripts/matches/arm_clearance.gd")

const POSE_STANCE := .11  # m, half the gap between the feet in Free Pose
const OPEN_HANDS := preload("res://assets/characters/open_hands.glb") # tools/blender/open_hand.py
const FIST_YAW := deg_to_rad(19.0) # YAW in tools/blender/fist_retail.py

var clearance := ArmClearance.new()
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
var _slam_age := -1.0
var _throw_guard := 0.0
var _shell_rest: Dictionary[Node3D, Transform3D] = {}
var _rest := 0.0
var _rest_facing: int
var _open := 0.0 # Turn of the chest and face toward the camera.
var _palms: Array[MeshInstance3D] = []
var _fists: Array[MeshInstance3D] = []
var _fitted := false
var _spread := false
var _block := 0.0
var _block_side := 0.0 # -1 to 1, eased when a held block turns round.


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
	var hand: Node3D
	var label: String
	var lower: Node3D
	var shoulder_socket: Vector3
	var elbow_socket: Vector3


func _init(rig: Node3D, facing: int) -> void:
	_facing = facing
	_rest_facing = facing
	var actor := rig.get_parent() as ActiveRagdollFighter
	if actor:
		actor.damaged_by.connect(_on_damage)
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
		leg.label = side
		leg.hand = hand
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
		_tuck(leg, facing)
		for joint: Node3D in [leg.thigh, leg.shin, upper, lower, hand]:
			_pose[joint] = joint.transform
	for joint: Node3D in [_pelvis, _torso, _head]:
		_pose[joint] = joint.transform


func _aim(base: Node3D, tip: Node3D, direction: Vector3) -> void:
	direction.x *= _facing
	base.global_basis = Basis(Quaternion(tip.position.normalized(), direction.normalized()))


# The original's settled guard (4FBm7 151.9 and 357.0, glade [05]). The near
# forearm lies level across the chest with the back of the fist to the camera.
# The far fist waits at the same height, curled fingers to the camera.
func _tuck(leg: Leg, facing: int, weight := 1.0, sway := 0.0) -> void:
	var lead := (leg.label == "L") == (facing > 0)
	var mirror := Vector3(facing, 1, 1)
	var elbow := Vector3(.1, -.155, .05) if lead else Vector3(-.13, -.06, .11)
	var wrist := Vector3(.1, .03 + sway, .14) if lead else Vector3(.19, -.025 - sway, .06)
	var knuckles := Vector3(-.3, 1, 0) if lead else Vector3(0, .6, 1)
	fold_arm(leg.upper, leg.lower, leg.hand, elbow * mirror, wrist * mirror, knuckles * mirror, weight)


## Point both arm links and roll the fist. `knuckles` is the world direction
## the back of the hand faces, perpendicular to the forearm once projected.
static func fold_arm(upper: Node3D, lower: Node3D, hand: Node3D, elbow: Vector3, wrist: Vector3,
		knuckles: Vector3, weight: float) -> void:
	var forearm := lower.global_basis
	var fist := hand.global_basis
	var u := Basis(Quaternion(lower.position.normalized(), elbow.normalized()))
	var l := Basis(Quaternion(hand.position.normalized(), wrist.normalized()))
	upper.global_basis = upper.global_basis.slerp(u, weight)
	lower.global_basis = forearm.slerp(l, weight)
	hand.global_basis = fist.slerp(_hand_basis(signf(upper.position.x), wrist, knuckles), weight)


# The hand hangs along -Y with its back turned FIST_YAW to the front.
static func _hand_basis(side: float, wrist: Vector3, knuckles: Vector3) -> Basis:
	var back := Vector3(side * cos(FIST_YAW), 0, sin(FIST_YAW))
	var bind := Basis(back, Vector3.UP, back.cross(Vector3.UP))
	var along := -wrist.normalized()
	var out := knuckles.slide(along).normalized()
	return Basis(out, along, out.cross(along)) * bind.inverse()


# Reference opens both hands for exactly as long as the block shield is held, with
# no frame in between (5bfIZyc1oE0 242.9-244.1 s). The hand nearest the camera
# rises with its palm to the shield. The far one shows its palm to the camera.
func _block_hands(fighter: ActiveRagdollFighter, dt: float) -> void:
	var block := fighter.action == &"guard" and fighter._hold and not fighter.held_prop
	if block and not _fitted:
		_fitted = true
		_fit_palms()
	if block != _spread:
		_spread = block
		for part in _palms:
			part.visible = block
		for part in _fists:
			part.visible = not block
	# The fists stay out in front for a moment as the shield drops (243.48 s).
	# Strikes and hits take the arms back faster.
	var struck := not block and (fighter.action not in [&"", &"guard"] or fighter.in_hitstun() or fighter.knocked_down \
		or is_instance_valid(fighter.held_by))
	if _block == 0.0:
		_block_side = fighter.facing
	_block = move_toward(_block, 1.0 if block else 0.0, dt * (18.0 if block or struck else 6.0))
	if fighter.held_prop or fighter.carrying:
		_block = 0.0
	if _block == 0.0:
		return
	if block:
		_block_side = move_toward(_block_side, fighter.facing, dt * 20.0)
	var mirror := Vector3(_block_side, 1, 1)
	for leg in _legs:
		var near := .5 + .5 * _block_side * (1 if leg.label == "R" else -1)
		var elbow := Vector3(-.03, -.17, .07).lerp(Vector3(.15, -.085, .1), near)
		var wrist := Vector3(.17, .03, .09).lerp(Vector3(.16, .03, .08), near)
		var back := Vector3(-.25, .2, -1).lerp(Vector3(-1, .5, .55), near)
		fold_arm(leg.upper, leg.lower, leg.hand, elbow * mirror, wrist * mirror, back * mirror, smoothstep(0.0, 1.0, _block))
		if block:
			var forearm := (leg.hand.global_position - leg.lower.global_position).normalized()
			var bend := Vector3(.1, .1, .4).lerp(Vector3(0, .43, .03), near)
			leg.hand.global_basis = _hand_basis(signf(leg.upper.position.x), forearm + bend * mirror, back * mirror)


# Paint the open hands with whatever the fists wear. Boxing gloves and claws
# keep their own shape. Cuffs and wraps sit on the wrist, clear of the fingers.
# An editor glove's Cover is a fingerless glove moulded to the closed fist: the
# open palm wears its paint instead. A Cover that ends at the wrist stays on.
func _fit_palms() -> void:
	var source := OPEN_HANDS.instantiate()
	for leg in _legs:
		var skin: MeshInstance3D
		var glove: MeshInstance3D
		var studs: Array[MeshInstance3D] = []
		var extra := false
		for part in leg.hand.get_children():
			var label := String(part.name)
			if label.begins_with("Fist"):
				skin = part
			elif label.begins_with("Glove"):
				glove = part
			elif label.begins_with("Cover"):
				if part.get_aabb().position.y < -.1:
					glove = part
			elif label.begins_with("Diamond"):
				studs.append(part)
			elif not (label.begins_with("WristBall") or label.contains("Cuff") or label.contains("Wrap")):
				extra = true
		if not skin or extra:
			continue
		# A full glove hides the fingers too, a fingerless one only the palm.
		var full := glove != null and glove.get_aabb().size.y > .18
		for label: String in ["Palm", "Fingers"]:
			var part := source.get_node(label + leg.label) as MeshInstance3D
			part.owner = null
			part.reparent(leg.hand, false)
			var dress := glove if glove and (full or label == "Palm") else skin
			part.material_override = dress.material_override if dress.material_override else dress.get_active_material(0)
			part.layers = dress.layers
			part.cast_shadow = dress.cast_shadow
			part.hide()
			_palms.append(part)
		for part: MeshInstance3D in [skin, glove] + studs:
			if part and part.visible:
				_fists.append(part)
	source.free()


func _standing_guard(fighter: ActiveRagdollFighter, front: bool, armed: bool, dt: float) -> void:
	var ready := fighter.action == &"" and fighter.grounded and not front and not armed \
		and not fighter.held_prop and not fighter.carrying and not fighter.knocked_down \
		and not fighter.in_hitstun() and not is_instance_valid(fighter.held_by) and absf(fighter._axis) < .05 \
		and fighter._motion != null and fighter._motion.clip == ActiveRagdollFighter.Motion.IDLE \
		and fighter._arm_aim == Vector2.ZERO and fighter._posture == Vector2.ZERO # The sticks place the arms.
	# Grips place the hands themselves. Strikes and hits take over in 3-4 ticks.
	if armed or fighter.held_prop or fighter.carrying:
		_rest = 0.0
	var struck := fighter.action != &"" or fighter.in_hitstun() or fighter.knocked_down \
		or is_instance_valid(fighter.held_by)
	_rest = move_toward(_rest, 1.0 if ready and _rest_facing == fighter.facing else 0.0, dt * (18.0 if struck or fighter._arm_aim != Vector2.ZERO or fighter._posture != Vector2.ZERO else 8.0))
	if _rest == 0.0:
		_rest_facing = fighter.facing
	_open = move_toward(_open, 1.0 if ready else 0.0, dt * (8.0 if ready else 18.0))
	for leg in _legs:
		# Physics drives the links every tick. Only the hand keeps its last roll.
		leg.hand.basis = Basis.IDENTITY
		if _rest > 0.0:
			_tuck(leg, _rest_facing, smoothstep(0.0, 1.0, _rest), .012 * sin(_age * 3.2 + _facing))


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


# Rigid costumes have separate painted shells, neck and shoulder sockets.
# Turn them about their bind pivots, keeping the planar hinge frames used
# for the leg solve and the collision proxies independent of the twist.
func _turn_shell(pivot: Node3D, turn: Basis) -> void:
	for part in pivot.get_children():
		if part is Node3D and not _pose.has(part):
			_shell_rest[part as Node3D] = part.transform
			part.transform = Transform3D(turn, Vector3.ZERO) * part.transform


func _body(roll: float, yaw: float, look: float, pitch := 0.0) -> void:
	var tilt := Basis(Vector3.BACK, deg_to_rad(roll))
	var twist := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	_torso.position = _torso.position.lerp(_pose[_torso].origin, _frontal)
	_torso.global_basis = _torso.global_basis.slerp(tilt, _frontal)
	_head.position = _head.position.lerp(twist * _pose[_head].origin, _frontal)
	_head.global_basis = _head.global_basis.slerp(Basis(Vector3.BACK, deg_to_rad(roll * .63)), _frontal)
	_turn_shell(_torso, Basis.IDENTITY.slerp(twist, _frontal))
	var gaze := Basis(Vector3.UP, deg_to_rad(look)) * Basis(Vector3.RIGHT, deg_to_rad(pitch * .62))
	_turn_shell(_head, Basis.IDENTITY.slerp(gaze, _frontal))
	for leg in _legs:
		leg.upper.position = leg.upper.position.lerp(twist * leg.shoulder_socket, _frontal)
		leg.lower.position = leg.lower.position.lerp(leg.elbow_socket, _frontal)


# Directions are world-space vectors along the two bones, not Euler angles
# from a nominal vertical bind. The off-axis sockets differ between outfits.
func _point_arm(leg: Leg, upper: Vector3, lower: Vector3, weight: float) -> void:
	var forearm := leg.lower.global_basis
	var u := Basis(Quaternion(leg.elbow_socket.normalized(), upper.normalized()))
	var l := Basis(Quaternion(leg.hand.position.normalized(), lower.normalized()))
	leg.upper.global_basis = leg.upper.global_basis.slerp(u, weight)
	leg.lower.global_basis = forearm.slerp(l, weight)


func _flourish(leg: Leg, side: int, sweep: float, open: float, drop := 0.0) -> void:
	var reach := clampf(side * sweep, 0, 1)
	var cross := clampf(-side * sweep, 0, 1)
	# The extended arm lifts 15–22 degrees above horizontal, then lowers
	# smoothly through the release instead of snapping between poses.
	var lift := 22.0 if side > 0 else 15.0
	var pitch := deg_to_rad(lift * maxf(open, smoothstep(.4, .99, reach)) - 34.0 * drop)
	var line := Vector3(side * cos(pitch), sin(pitch), .19)
	# Fold the near arm up in front of the jaw. The far shoulder is
	# already behind the chest, so let the reaching arm travel forward.
	var elbow := Vector3(side * .26, -.86, .48).lerp(Vector3(-side * .35, -.67, .78), cross)
	var wrist := Vector3(-side * .91, .2, .51).lerp(Vector3(-side * .58, .92, .06), cross)
	var extend := maxf(open, smoothstep(.04, .73, reach))
	_point_arm(leg, elbow.slerp(line, extend), wrist.slerp(line + Vector3(0, .04, .08), extend), _frontal)


func _cast(leg: Leg, side: int, fighter: ActiveRagdollFighter) -> void:
	var t := fighter._action_tick
	var wind := smoothstep(18, 21.5, t)
	var whip := smoothstep(21.5, 24.5, t)
	var recover := smoothstep(25, 33, t)
	var sign_x := fighter.facing
	var cup := _pelvis.global_position + Vector3(side * .125, .16, .205)
	var guard := _pelvis.global_position + Vector3(sign_x * .28, .3, .12 * side)
	var target := cup
	if side == sign_x:
		# The throwing hand pulls the orb behind the hip, rises over the
		# crown, releases high and then follows through across the body.
		var behind := Vector3(-sign_x * .18, .42, .18)
		var crown := Vector3(sign_x * .16, 1.02, .16)
		var release := Vector3(sign_x * .55, .66, .07)
		var arc := behind.lerp(crown, smoothstep(0, .5, whip)).lerp(release, smoothstep(.5, 1, whip))
		target = cup.lerp(_pelvis.global_position + arc, wind)
		target = target.lerp(_pelvis.global_position + Vector3(-sign_x * .2, .16, .3), recover)
	else:
		target += Vector3(.09 * sign_x, .1, .04) * wind
		target = target.lerp(_pelvis.global_position + Vector3(-sign_x * .16, .19, .27), whip)
		target = target.lerp(guard + Vector3(-sign_x * .16, -.14, .17), recover)
	var pole := Vector3(side, -1, .22)
	if side == sign_x:
		pole = pole.lerp(Vector3(-side, .26, .71), wind * (1 - recover))
	_reach(leg.label, target, pole, _frontal)


func _slam_arms(leg: Leg, side: int, t: float, facing: int) -> void:
	var gather := smoothstep(34, 41, t)
	var lift := smoothstep(41, 50, t)
	var strike := smoothstep(54, 60, t)
	var rise := smoothstep(62, 71, t)
	var guard := 1 - gather + rise
	var high := Vector3(side * .39, 1, .14)
	var low := Vector3(-side * .14, -1, .18)
	var elbow := Vector3(side * .31, -.78, .62).slerp(high, lift).slerp(low, strike)
	var wrist := Vector3(-side * .22, .92, .36).slerp(high * Vector3(.63, 1, 1), lift).slerp(low, strike)
	var lead := side == facing
	elbow = elbow.slerp(Vector3(facing * (.7 if lead else .26), -.65, .5), guard)
	wrist = wrist.slerp(Vector3(facing * .79, .75 if lead else .51, .26), guard)
	_point_arm(leg, elbow, wrist, _frontal)


func _lotus(leg: Leg, side: int, fighter: ActiveRagdollFighter) -> void:
	var t := fighter._motion.tick
	var fold := smoothstep(10, 19, t) * (1 - smoothstep(185, 196, t))
	# Fold thighs wide and keep shin flexion inside the 135-deg visual knee cap.
	leg.hip_angle = deg_to_rad(side * lerpf(13, 74, fold))
	leg.flexion = deg_to_rad(-side * lerpf(28, 134, fold))
	# Offset the shins in depth so one instep lies over the other.
	leg.pole = Basis(Vector3.RIGHT, -.31 * (1 - fold)) * Basis(Vector3.UP, -.26 * fold)
	var lift := smoothstep(13, 28, t) if side < 0 else smoothstep(19, 38, t)
	var open := smoothstep(37, 58, t)
	var pulse := fighter.heal_pulse()
	var draw := pulse * (1.0 if side < 0 else .44)
	var palm := Vector3(side * .34, .04, .15)
	var float_y := .021 * sin(t * .11 + side)
	# Open the mudra wide: horizontal on the entry sweep, then splayed
	# palms as the levitation settles.
	palm = palm.lerp(Vector3(side * (.28 + .26 * open), .31 - .1 * open + float_y, .19), lift)
	palm = palm.lerp(Vector3(side * .14, .33, .24), draw)
	_reach(leg.label, _pelvis.global_position + palm, Vector3(side, -1, .22), _frontal)


func _face_camera(fighter: ActiveRagdollFighter, front: bool) -> void:
	var directed := fighter.action != &"" and fighter.action == ActiveRagdollFighter.Motion.directed_take
	var planted := front and (_throw_guard > 0 or fighter.action in [&"taunt", &"victory", &"lightning_ball", &"slam"])
	var posing := front and fighter.free_pose and fighter.pose_ready() and _throw_guard == 0
	var t := fighter._action_tick
	var shift := 0.0
	var reach := .086
	var sweep := 0.0
	var open := 0.0
	var drop := 0.0
	var lotus := front and fighter.action == &"meditate" and not directed
	if planted and _throw_guard == 0 and not directed:
		var roll := 0.0
		var yaw := 0.0
		var look := 0.0
		var pitch := 0.0
		var bend := 20.0
		match fighter.action:
			&"victory":
				# Two low beats on the existing 82-tick flourish loop. Keep visual
				# twist on the shell so Pelvis/Torso/Head pivots stay +Z-aligned.
				sweep = -cos(t * TAU / 82)
				var dip := 1 - smoothstep(0, .46, absf(sweep))
				shift = .076 * sweep
				bend = 19 + 28 * dip
				roll = -5 * sweep
				yaw = 39 * clampf(sweep * 1.45, -1, 1)
				look = 27 * clampf(sweep * 1.7, -1, 1)
				pitch = 22 * dip
			&"taunt":
				var bounce := sin(TAU * t / 22)
				sweep = -cos(TAU * t / 45)
				open = smoothstep(6, 15, t) * (1 - smoothstep(24, 33, t))
				# Carry the horizontal flex into a downward sweep on the
				# way out instead of snapping back to the T-pose.
				drop = smoothstep(26, 36, t)
				yaw = 37 * sweep
				look = 26 * sweep
				roll = -4 * sweep
				bend = 22.5 + 2.5 * bounce
				shift = .035 * sweep + .012 * bounce
				reach = .047
			&"lightning_ball":
				var wind := smoothstep(18, 21.5, t) * (1 - smoothstep(21.5, 24, t))
				var whip := smoothstep(21.5, 24.5, t)
				var cast := whip * (1 - smoothstep(25, 33, t))
				roll = fighter.facing * (25 * wind - 13 * cast)
				bend = 30 + 15 * wind - 10 * cast
				yaw = fighter.facing * (32 * whip - 24 * wind)
				look = fighter.facing * (16 + 36 * whip) * .7
				shift = fighter.facing * (.056 * cast - .037 * wind)
				pitch = -22 * wind + 14 * cast
			&"slam":
				var guard := 1 - smoothstep(34, 41, t) + smoothstep(63, 71, t)
				var fold := smoothstep(54, 60, t) * (1 - smoothstep(62, 70, t))
				bend = 13 + 30 * guard + 14 * smoothstep(50, 54, t) + 93 * fold
				yaw = fighter.facing * 54 * guard
				look = fighter.facing * 68 * guard
				roll = -fighter.facing * (5 * guard + 17 * fold)
				pitch = 58 * fold
				reach = .105 + .116 * guard - .054 * fold
				shift = .069 * guard * fighter.facing
		shift *= _frontal
		_pelvis.global_position.x += shift
		if fighter.grounded:
			var leg := _legs[0]
			var length := (leg.knee_socket.length() + leg.foot.position.length()) * cos(deg_to_rad(bend * .5))
			var height := sqrt(maxf(0, length * length - reach * reach)) - ContactShadow.SOLE.y
			_pelvis.global_position.y = lerpf(_pelvis.global_position.y, fighter._ground_y + height, _frontal)
		_pelvis.global_basis = _pelvis.global_basis.slerp(Basis.IDENTITY, _frontal)
		_body(roll, yaw, look, pitch)
	elif planted:
		reach = .31 if _throw_guard > 0 else reach
		var tilt := clampf(fighter._motion.targets()[1], -15, 15)
		_torso.global_basis = _torso.global_basis.slerp(Basis(Vector3.BACK, deg_to_rad(tilt)), _frontal)
		_head.global_basis = _head.global_basis.slerp(Basis(Vector3.BACK, deg_to_rad(tilt * .47)), _frontal)
	elif posing:
		# The belt height is the fighter's own, so the knees fold with the dip.
		_pelvis.global_basis = _pelvis.global_basis.slerp(Basis.IDENTITY, _frontal)
		_body(rad_to_deg(fighter.bodies.Torso.rotation.z) * .5, 0, 0)
	elif lotus:
		_pelvis.global_position.y += fighter.hover_offset() * _frontal
		_pelvis.global_basis = _pelvis.global_basis.slerp(Basis.IDENTITY, _frontal)
		_body(1.8 * sin(t * .09), 0, 0, 4 + 7 * fighter.heal_pulse())
	var angles: Array[float] = []
	if front and not planted and not lotus and not posing:
		angles = fighter._motion.targets()
	for leg in _legs:
		var side := 1 if leg.hip_socket.x > 0 else -1
		if planted:
			_plant_frontal(leg, side, fighter._ground_y, reach - side * shift)
			if not directed and _throw_guard == 0:
				match fighter.action:
					&"victory", &"taunt":
						_flourish(leg, side, sweep, open, drop)
					&"lightning_ball":
						_cast(leg, side, fighter)
					&"slam":
						_slam_arms(leg, side, t, fighter.facing)
		elif posing:
			_plant_frontal(leg, side, fighter._ground_y, POSE_STANCE)
			# The hands stay where the sticks hold the physical arms.
			for arm: Node3D in [leg.upper, leg.lower]:
				arm.global_basis = arm.global_basis.slerp(fighter.bodies[arm.name].global_basis.orthonormalized(), _frontal)
		elif lotus:
			_lotus(leg, side, fighter)
		elif front:
			leg.pole = Basis.IDENTITY
			var hip := 9 if side == fighter.facing else 5
			leg.hip_angle = deg_to_rad(angles[hip] * fighter.facing)
			leg.flexion = deg_to_rad((angles[hip + 1] - angles[hip]) * fighter.facing)
		leg.thigh.position = leg.thigh.position.lerp(leg.hip_socket, _frontal)
		leg.shin.position = leg.shin.position.lerp(leg.knee_socket, _frontal)
		leg.thigh.global_basis = leg.thigh.global_basis.slerp(leg.pole * Basis(Vector3.BACK, leg.hip_angle), _frontal)
		leg.shin.rotation.z = lerpf(leg.shin.rotation.z, leg.flexion, _frontal)
		var toe := Basis.IDENTITY
		if lotus:
			var tuck := smoothstep(10, 19, fighter._motion.tick) * (1 - smoothstep(185, 196, fighter._motion.tick))
			toe = Basis(Vector3.BACK, -side * 1.27 * tuck) * Basis(Vector3.UP, -side * .59 * tuck)
		leg.foot.basis = Basis.IDENTITY.slerp(leg.shin.global_basis.inverse() * toe, _frontal)


# 1 with the left palm on the shaft's + half, -1 once the hands have swapped ends.
var _staff_palm := 1.0
var _staff_end := 1.0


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
		var grip := (.385 if side == "L" else -.385) * _staff_palm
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


# Flight and landing use the actual dash axis and ground probe. Keep the
# figure compact until propulsion starts, then trail both boots together.
func _firefly(fighter: ActiveRagdollFighter) -> void:
	var coast := fighter._coast_tick
	var landing := coast >= 0 and fighter.grounded
	var t := fighter.frame
	var fly := smoothstep(0, 4, t) if coast < 0 else 1.0
	var weight := smoothstep(0, 3, t) if coast < 0 else 1.0
	if coast < 0:
		weight *= 1 - smoothstep(fighter._dash_end, fighter._dash_end + 10, t)
	var facing := fighter.facing
	var heading := atan2(fighter._direction.y, absf(fighter._direction.x))
	var pitch := lerpf(-.3, heading - deg_to_rad(82), fly)
	var tuck := 1 - fly
	var rise := 0.0
	if coast >= 0:
		var arc := smoothstep(0, 12, coast)
		pitch = lerpf(pitch, -deg_to_rad(104), arc)
		tuck = .45 * smoothstep(7, 20, coast)
	if landing:
		rise = smoothstep(34, 46, coast)
		tuck = 1 - rise
		weight = 1 - smoothstep(43, 48, coast)
		pitch = deg_to_rad(-64 + 58 * rise)
		var plant := fighter._ground_y + lerpf(.53, .816, rise)
		_pelvis.global_position.y = lerpf(_pelvis.global_position.y, plant, weight)
	_pelvis.global_basis = _pelvis.global_basis.slerp(Basis(Vector3.BACK, pitch * facing * .8), weight)
	_torso.position = _torso.position.lerp(_pose[_torso].origin, weight)
	var spine := Basis(Vector3.BACK, pitch * facing)
	_torso.global_basis = _torso.global_basis.slerp(spine * Basis(Vector3.UP, facing * .8), weight)
	_head.position = _head.position.lerp(_pose[_head].origin, weight)
	_head.global_basis = _head.global_basis.slerp(Basis(Vector3.BACK, (pitch + .16) * facing)
			* Basis(Vector3.UP, facing * 1.04), weight)
	for leg in _legs:
		var side := signf(leg.hip_socket.x)
		var lead := side == facing
		leg.upper.position = leg.upper.position.lerp(leg.shoulder_socket, weight)
		leg.lower.position = leg.lower.position.lerp(leg.elbow_socket, weight)
		var arm := Vector3(facing, -.16 if lead else .19, .2)
		var fist := Vector3(facing, .16, .08)
		if not landing:
			var axis := Basis(Vector3.BACK, heading * facing)
			arm = axis * arm
			fist = axis * fist
		var curl := maxf(1 - fly, smoothstep(3, 15, coast)) if not landing else 1.0
		arm = arm.lerp(Vector3(.41 * facing, -.85, side * .33), curl)
		fist = fist.lerp(Vector3(.82 * facing, .28 + .6 * rise, .19), curl)
		_point_arm(leg, arm, fist, weight)
		leg.thigh.position = leg.thigh.position.lerp(leg.hip_socket, weight)
		leg.shin.position = leg.shin.position.lerp(leg.knee_socket, weight)
		var hip := lerpf(pitch + (.19 if lead else .02), 1.23 if lead else .83, tuck)
		var bend := lerpf(.29, 1.59, tuck)
		if landing:
			hip = lerpf(1.31 if lead else .76, .61 if lead else -.015, rise)
			bend = lerpf(2.04, .62, rise)
		var thigh := Basis(Vector3.BACK, hip * facing)
		var shin := Basis(Vector3.BACK, (hip - bend) * facing)
		leg.thigh.global_basis = leg.thigh.global_basis.slerp(thigh, weight)
		leg.shin.global_basis = leg.shin.global_basis.slerp(shin, weight)
		var toe := Basis(Vector3.UP, facing * 1.1) if landing else shin
		leg.foot.basis = Basis.IDENTITY.slerp(leg.shin.global_basis.inverse() * toe, weight)


func _on_damage(source: ActiveRagdollFighter, _amount: int) -> void:
	_slam_age = 0 if source.action == &"slam" else -1


func _crumple(fighter: ActiveRagdollFighter, dt: float) -> void:
	if not fighter.in_hitstun() or _slam_age >= 42:
		_slam_age = -1
		return
	var t := _slam_age
	_slam_age += dt * 60
	var flinch := smoothstep(0, 4, t) * (1 - smoothstep(7, 17, t))
	var fall := smoothstep(14, 25, t) * (1 - smoothstep(31, 42, t))
	var amount := .72 * flinch + .96 * fall
	_torso.rotate_object_local(Vector3.BACK, -fighter.facing * .56 * amount)
	_head.rotate_object_local(Vector3.BACK, -fighter.facing * .24 * amount)
	for leg in _legs:
		leg.thigh.rotate_object_local(Vector3.BACK, fighter.facing * .58 * amount)
		leg.shin.rotation.z = lerpf(leg.shin.rotation.z, -fighter.facing * 1.95, amount)
		leg.lower.rotation.z = lerpf(leg.lower.rotation.z, fighter.facing * 1.78, amount)


func apply(dt: float, fighter: ActiveRagdollFighter) -> void:
	for part in _shell_rest:
		if is_instance_valid(part):
			part.transform = _shell_rest[part]
	_shell_rest.clear()
	# Physics sync restores the planar +Z bind facing before each pass.
	var front := fighter.action in [&"taunt", &"victory", &"meditate", &"slam"] \
		and fighter._motion != null and fighter._motion.is_frontal_pose()
	# Turn while the feet are lifting, before the recorded shin crossing.
	if fighter.action == &"meditate" and fighter._motion and fighter._motion.tick < 12:
		front = fighter._motion.tick >= 4
	if fighter.action == &"lightning_ball" and fighter.grounded:
		front = fighter._action_tick <= 34
	# Keep the planted guard through the apex, releasing on fresh input.
	if fighter.action == &"throw" and not fighter._prop_throw and fighter.frame >= 20 and fighter.grounded:
		_throw_guard = .42
	elif fighter.action == &"" and fighter.grounded and not fighter.knocked_down and absf(fighter._axis) < .05:
		_throw_guard = maxf(0, _throw_guard - dt)
	else:
		_throw_guard = 0
	# 4FBm7 364-390 s. Free Pose faces the player, feet planted, arms wide.
	var posing := fighter.free_pose and fighter.grounded and fighter.pose_ready()
	front = front or _throw_guard > 0 or posing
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
			var steered: bool = fighter.action == &"" and not fighter._fixed_turn()
			var shaft: float = fighter.held_prop.rotation.z
			# The chest faces the camera whichever way the feet run, so only the
			# shaft decides. Swap well past vertical, never on a steep hold.
			# The button turn winds the shoulders round with the shaft, so there the
			# left palm keeps the + half once the shaft has come over to it.
			if fighter._fixed_turn():
				if cos(shaft) > 0:
					_staff_end = 1.0
			elif cos(shaft) * _staff_end < -.35:
				_staff_end *= -1
			_staff_palm = lerpf(_staff_palm, _staff_end, 1 - exp(-dt / .03))
			# With the ends swapped the same line of the shaft reads half a turn back.
			yaw = -12 + rad_to_deg(lerpf(angle_difference(PI, shaft), shaft, (_staff_palm + 1) / 2)) * fighter.facing
			if steered:
				yaw *= .4
		if fighter.action == &"throw":
			yaw += 42 * (1 - smoothstep(3, 8, fighter.frame))
	# At rest the chest opens and the face turns to the camera (4FBm7 357.0).
	# Turn before any grip is solved. Weapon and carry yaws already face it.
	if armed or bracket or fighter.carrying:
		_open = 0.0
	var turn := smoothstep(0.0, 1.0, _open) * fighter.facing
	_torso.rotate_object_local(Vector3.UP, profile * deg_to_rad(yaw) - deg_to_rad(9) * turn)
	_head.rotate_object_local(Vector3.UP, profile * deg_to_rad(30) - deg_to_rad(33) * turn)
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
	_age += dt
	_standing_guard(fighter, front or turning, armed, dt)
	_block_hands(fighter, dt)
	if fighter.action == &"firefly" or fighter._coast_tick >= 0:
		_firefly(fighter)
	elif _slam_age >= 0:
		_crumple(fighter, dt)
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
	_torso.rotate_object_local(Vector3.RIGHT, 0.03 * _weight * sin(_age * 3.2 + _facing))
