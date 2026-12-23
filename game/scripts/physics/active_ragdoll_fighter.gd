class_name ActiveRagdollFighter
extends Node3D
## Spawn at sole level, with identity rotation and scale. The root stays at spawn.
## Read pelvis for live position. Call set_move for continuous input, press once
## for an action. Simulation and move windows advance exclusively on physics ticks.

signal prop_thrown(aim: Vector3)
signal impact(knockout: bool)
signal combat_cue(kind: StringName, point: Vector3)
signal moving_cue(kind: StringName, point: Vector3, source: Object)

const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const H := 1.70
const PX := H / 335.0
const WORLD := 1
const PLATFORM := 2
const FIGHTER := 4
const GROUP := &"ragdoll_fighters"

# Common ballistic arc. A stationary jump adds six anticipation ticks.
const RISE := 26.0 / 60
const FALL := 0.603
const HEIGHT := 3.55
const UP_G := 2.0 * HEIGHT / (RISE * RISE)
const DOWN_G := 2.0 * HEIGHT / (FALL * FALL)
const RUN := 4.0 * H
const WALK := 1.85 * H

# 60 Hz frames: preparation, reach, recovery. See T 6592–6633, 6732–6765,
# S 27949–27977. Heavy is a rising variant of the same directional attack.
const WINDOWS := {
	&"punch": Vector3i(5, 8, 11),
	&"heavy_punch": Vector3i(6, 6, 16),
	&"kick": Vector3i(7, 4, 11),
	&"heavy_kick": Vector3i(4, 5, 11),
	&"grab": Vector3i(12, 6, 5),
	&"throw": Vector3i(20, 6, 12),
	&"firefly": Vector3i(4, 22, 12),
	&"slam": Vector3i(60, 12, 12),
	&"lightning_ball": Vector3i(24, 1, 20),
	&"meditate": Vector3i(20, 44, 24),
	&"guard": Vector3i(3, 1, 4),
}

@export_enum("Left:-1", "Right:1") var facing := 1
@export_range(0, 100) var health := 100:
	set(value): health = clampi(value, 0, 100)
@export_range(0, 5) var chi := 1:
	set(value): chi = clampi(value, 0, 5)

var bodies: Dictionary[StringName, RigidBody3D] = {}
var pelvis: RigidBody3D
var grounded := false
var action: StringName = &""
var frame := 0.0
var knocked_down := false
var holding_prop := false
var free_pose := false
var pose_sticks := Vector2.ZERO
var carrying: ActiveRagdollFighter
var held_by: ActiveRagdollFighter
var grip: PinJoint3D
var held_prop: WeaponProp

# Parent-first arrays. All anchors and offsets are in the standing bind pose.
var _parts: Array[RigidBody3D] = []
var _rest: Array[Vector3] = []
var _parents: Array[int] = []
var _anchors: Array[Vector3] = []
var _mass := 0.0
var _visuals: Dictionary[Node3D, Transform3D] = {}
var _axis := 0.0
var _run := false
var _motion: Motion.Pose
var _gait: StringName = Motion.IDLE
var _gait_clock := 0.0
var _turning := false
var _stopping := false
var _strike: StringName
var _strike_clock := 0.0
var _strike_origin := 0.0
var _flying := false
var _jump_clock := -1.0
var _standing_jump := false
var _turn_from_facing := 1
var _mirror_stop := false
var _blend_from: Array[float] = []
var _blend_ticks := 0.0
var _prop_throw := false
var _guard_age := 0.0
var _guard_hp := 30.0
var _grab_clock := 0.0
var _escape_meter := 0.0
var _staff_clock := -1.0
var _staff_turn := false
var _combo_step := 0
var _combo_buffer: StringName
var _combo_extended := false
var _combo_window := 0.0
# Start, startup, active, duration. Take B begins with a kick input.
const STRING_A := [Vector4i(0,8,8,24), Vector4i(24,2,8,18), Vector4i(42,4,8,35)]
const STRING_B := [Vector4i(77,4,8,20), Vector4i(97,6,10,20), Vector4i(117,2,12,20), Vector4i(137,2,10,33)]

enum HitTier { LIGHT, HEAVY_STAGGER, LAUNCH, SWEEP_KNOCKDOWN }
var _hit_state := -1
var _hit_clock := 0.0
var _hit_origin := 0.0
var _getup_clip: StringName
var _getup_clock := 0.0
var _thrown_timer := 0.0
var _wall_slammed := false
var _rebound_clock := 0.0
var _last_angles: Array[float] = []
var _last_goals: Array[Vector3] = []
var _plants := {}
var _plant_facing := 0
var _idle_x := INF
var _request: StringName
var _direction := Vector3.RIGHT
var _steer := Vector3.ZERO
var _default_throw := false
var _aim := Vector3.ZERO
var _hold := false
var _requested_hold := false
var _held_frames := 0.0
var _phase_started := false
var _hit: Array[Node] = []
var _previous_tip := Vector3.ZERO
var _dash_tip := Vector3.ZERO
var _down_time := 0.0
var _rise_time := 0.0
var _jumping := false
var _flight_time := 0.0
var _drop_time := 0.0
var _ground_y := 0.0
var _on_deck := false
var _projectiles: Array[LightningBall] = []
var _charges := 0
var _next_pulse := 0.0


class LightningBall:
	var position: Vector3
	var velocity: Vector3
	var damage: int

	func _init(origin: Vector3, direction: Vector3, charges: int) -> void:
		position = origin
		velocity = direction * 15.7
		damage = 12 + 4 * charges


func _ready() -> void:
	add_to_group(GROUP)
	# characters_fighters selector landmarks (origin at feet, y=420).
	# Mass distribution and angular stops are simulation estimates.
	pelvis = _part("Pelvis", 0, 250, 41, 16, 3.0)
	_part("Torso", 0, 196, 69, 26, 4.0, "Pelvis", 230, 40)
	_part("Head", 0, 121, 72, 29, 2.2, "Torso", 157, 48)
	for side in [-1, 1]:
		var s := "L" if side > 0 else "R"
		var arm: int = 47 * side
		var leg: int = 19 * side
		_part("UpperArm" + s, arm, 203.5, 40, 10, 0.85, "Torso", 185, 175, 44 * side)
		_part("LowerArm" + s, 55 * side, 264.5, 85, 16, 1.0, "UpperArm" + s, 222, 148, 50 * side)
		_part("Thigh" + s, leg, 283, 64, 14, 1.65, "Pelvis", 253, 128, 16 * side)
		_part("Shin" + s, 24 * side, 366.5, 107, 14, 1.3, "Thigh" + s, 313, 140, 21 * side)


func _part(id: StringName, x: int, y: float, length_px: float, radius: float, kg: float,
		parent_id: StringName = &"", pivot_y := 0, stop := 0, pivot_x := 0) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = id
	body.position = Vector3(x, 420 - y, 0) * PX
	body.mass = kg
	body.can_sleep = false
	body.continuous_cd = true
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.collision_layer = FIGHTER
	body.collision_mask = WORLD
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 1.35
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.36
	if id in [&"Head", &"Pelvis", &"Torso"]:
		body.physics_material_override.bounce = 0.28 if id == &"Head" else 0.05
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius * PX
	capsule.height = length_px * PX
	collider.shape = capsule
	body.add_child(collider)
	# Include a transverse moment for the wide shells and flared extremities.
	body.inertia = Vector3.ONE * kg * (capsule.height ** 2 / 12.0 + capsule.radius ** 2 / 4.0)
	add_child(body)
	bodies[id] = body
	_mass += kg
	_rest.append(body.position)
	_parts.append(body)
	var anchor := Vector3(pivot_x, 420 - pivot_y, 0) * PX
	_anchors.append(anchor)
	if parent_id == &"":
		_parents.append(-1)
		return body

	var parent := bodies[parent_id]
	_parents.append(_parts.find(parent))
	var joint := Generic6DOFJoint3D.new()
	joint.name = parent_id + "_" + id
	joint.position = anchor
	joint.node_a = NodePath("../" + parent.name)
	joint.node_b = NodePath("../" + body.name)
	for axis in ["x", "y", "z"]:
		joint.set("linear_limit_" + axis + "/enabled", true)
		joint.set("linear_limit_" + axis + "/lower_distance", 0.0)
		joint.set("linear_limit_" + axis + "/upper_distance", 0.0)
		joint.set("angular_limit_" + axis + "/enabled", true)
		var angle := deg_to_rad(stop) if axis == "z" else 0.0
		joint.set("angular_limit_" + axis + "/lower_angle", -angle)
		joint.set("angular_limit_" + axis + "/upper_angle", angle)
	add_child(joint)
	return body


## Pass a neutral, sole-origin rig. Preserve mesh pivots, nested transforms
## and authored scale, including hand and foot children of the distal shells.
func bind_visual_rig(visual_root: Node3D) -> void:
	_visuals.clear()
	for node in visual_root.find_children("*", "Node3D", true, false):
		if bodies.has(node.name):
			var bind := Transform3D(Basis.IDENTITY, _rest[_parts.find(bodies[node.name])])
			_visuals[node as Node3D] = bind.affine_inverse() * visual_root.global_transform.affine_inverse() * node.global_transform
	_sync_visuals()


func _sync_visuals() -> void:
	for node in _visuals:
		if is_instance_valid(node):
			node.global_transform = bodies[node.name].global_transform * _visuals[node]


func set_move(axis: float, running := false) -> void:
	if is_instance_valid(held_by) and axis * _axis < -0.25:
		_escape_meter += 0.25
	_axis = clampf(axis, -1.0, 1.0)
	_run = running


func swing_prop(aim: Vector2, full_turn := false) -> void:
	if is_instance_valid(held_prop) and aim.length_squared() > 0.04:
		if held_prop.kind == &"staff":
			if _staff_clock < 0:
				_staff_clock = 0
				_staff_turn = full_turn
			elif not _staff_turn and absf(aim.x) > 0.7 and _staff_clock < 22:
				_staff_clock = 22
		held_prop.swing(aim)


## World XY, positive Y up. Guard latches until release_action(). For a
## platform grab, sustained meditation or a charged ball, pass hold=true.
## Punch with a captive throws. Down + jump drops through a platform.
func press(move: StringName, aim := Vector2.ZERO, hold := false) -> void:
	if is_instance_valid(held_by):
		_escape_meter += 0.25
		return
	if move in [&"punch", &"kick"] and action in [&"punch", &"kick"] and frame >= _window().x:
		_combo_buffer = move
		return
	_request = move
	_aim = Vector3(aim.x, aim.y, 0).normalized()
	_requested_hold = hold or move == &"guard"


## Update the aim of a held ball or steer during Firefly travel.
func set_aim(aim: Vector2) -> void:
	if aim.is_zero_approx():
		return
	var direction := Vector3(aim.x, aim.y, 0).normalized()
	if action in [&"lightning_ball", &"guard"] and _hold:
		_direction = direction
		if absf(direction.x) > 0.01:
			facing = 1 if direction.x > 0 else -1
	elif action == &"firefly":
		_steer = direction


func release_action() -> void:
	_requested_hold = false
	_hold = false
	if action == &"meditate":
		_stop_meditating()
	if is_instance_valid(grip):
		_release_grip()


func _physics_process(dt: float) -> void:
	_sync_visuals()
	_update_balls(dt)
	_drop_time = maxf(0, _drop_time - dt)
	var landing := not grounded and pelvis.linear_velocity.y < -1.0
	_probe_floor()
	if landing and grounded:
		combat_cue.emit(&"dust", _floor_point())
	if action != &"guard":
		_guard_hp = minf(30, _guard_hp + dt * 9)
	_combo_window = maxf(0, _combo_window - dt * 60)
	if is_instance_valid(held_by):
		_escape_meter += dt / 3.0
		if _escape_meter >= 0.99999:
			var carrier := held_by
			carrier._drop()
			_launch(Vector3(carrier.facing * 3.5, 4.2, 0))
			carrier._push(Vector3(-carrier.facing * 1.8, 0, 0))
		else:
			_passive(dt, 0.08)
		return
	if health == 0:
		_request = &""
		if knocked_down:
			_passive(dt)
		return
	if knocked_down and _hit_state != HitTier.LAUNCH:
		_request = &""
		_flop(dt)
		return
	if in_hitstun():
		_request = &""
		_balance(dt)
		return
	if _request != &"":
		_start(_request, dt)
		_request = &""
	if is_instance_valid(grip):
		pelvis.apply_central_force(Vector3.RIGHT * _axis * _mass * 7.0)
		return
	if action == &"" and absf(_axis) > 0.05 and not carrying:
		if not _turning and _gait == Motion.RUN and _run and grounded and facing * _axis < 0:
			_turn_from_facing = facing
			_turning = true
			_gait_clock = 0
		if _turning:
			facing = _turn_from_facing if _gait_clock < 13 else -_turn_from_facing
		else:
			facing = 1 if _axis > 0 else -1
	if action != &"":
		_advance(dt)
		_track_power()
	if is_instance_valid(grip):
		return
	if is_instance_valid(carrying):
		_carry(dt)
	_balance(dt)


func _floor_point() -> Vector3:
	var point := pelvis.global_position
	point.y = _ground_y
	return point


func _track_power() -> void:
	match action:
		&"meditate":
			if _next_pulse != INF:
				moving_cue.emit(&"chi_aura", bodies.Torso.global_position, self)
		&"lightning_ball":
			if not _phase_started:
				moving_cue.emit(&"charge", _tip(), self)
		&"firefly":
			if frame <= 26:
				moving_cue.emit(&"firefly", _tip(), self)
		&"slam":
			if not _phase_started:
				for hand in [bodies.LowerArmL, bodies.LowerArmR]:
					moving_cue.emit(&"palm", hand.to_global(Vector3.DOWN * 21 * PX), hand)


func _probe_floor() -> void:
	var start := pelvis.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 0.93, WORLD)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(query)
	var was_on_deck := _on_deck
	_on_deck = false
	if _drop_time <= 0 and (knocked_down or _rise_time > 0 or pelvis.linear_velocity.y < 0.5 or (was_on_deck and not _jumping)) and not is_instance_valid(grip):
		query.collision_mask = PLATFORM
		var deck := get_world_3d().direct_space_state.intersect_ray(query)
		if not deck.is_empty() and start.y - deck.position.y >= (0.0 if knocked_down or _rise_time > 0 else (0.32 if was_on_deck else 0.71)):
			floor_hit = deck
			_on_deck = true
	grounded = not floor_hit.is_empty() and floor_hit.normal.y > 0.55
	if grounded:
		_ground_y = floor_hit.position.y
		if pelvis.linear_velocity.y <= 0.5:
			_jumping = false
		else:
			grounded = not _jumping
	for foot in [bodies.ShinL, bodies.ShinR]:
		foot.collision_mask = WORLD | PLATFORM if _on_deck else WORLD


func _start(move: StringName, dt: float) -> void:
	if move == &"jump":
		var from_grip := is_instance_valid(grip)
		if from_grip:
			_release_grip()
		elif not grounded or action != &"" or (_jump_clock >= 0 and _jump_clock < 7):
			return
		elif _aim.y < -0.5 and _on_deck:
			_drop_time = 0.24
			grounded = false
			return
		_clear_motion()
		_standing_jump = not from_grip and absf(_axis) <= 0.05
		_jump_clock = 0.0 if _standing_jump else 6.0
		if not _standing_jump:
			_jumping = true
			_flight_time = 0
			grounded = false
			_launch(Vector3(_velocity().x, UP_G * (RISE + dt * 0.5), 0))
		return
	if not WINDOWS.has(move) or action != &"" or is_instance_valid(grip):
		return
	if is_instance_valid(held_prop):
		if move == &"grab":
			held_prop.drop()
			return
		if move == &"punch":
			move = &"throw"
	elif is_instance_valid(carrying) or holding_prop:
		if move != &"throw" and move != &"punch":
			return
		move = &"throw"
	elif move == &"throw":
		return
	if move in [&"slam", &"meditate"] and not grounded:
		return
	if move in [&"lightning_ball", &"firefly", &"slam", &"meditate"]:
		if chi == 0 or (move == &"meditate" and health == 100):
			return
		if move != &"meditate":
			chi -= 1
		_charges = 1
		_next_pulse = 64 if move == &"meditate" else (48 if move == &"slam" else 24)
	if _aim.x * facing < 0:
		_combo_window = 0
	if absf(_aim.x) > 0.01:
		facing = 1 if _aim.x > 0 else -1
	_direction = _aim if _aim != Vector3.ZERO else Vector3.RIGHT * facing
	if move == &"grab" and grounded and _aim == Vector3.ZERO:
		# T 3739–3745. Reach down for loose objects even with a neutral stick.
		var low := _nearest_prop(_floor_point() + Vector3(.52 * facing, .18, 0), .64)
		if low:
			_direction = Vector3(facing, -.85, 0).normalized()
	_default_throw = _aim == Vector3.ZERO
	_steer = Vector3.ZERO
	action = move
	_strike = Motion.STRIKES.get(action, &"")
	_strike_clock = 0
	_strike_origin = pelvis.global_position.x
	_flying = action == &"heavy_kick" and grounded and _aim.y > 0.5
	_prop_throw = action == &"throw" and not carrying
	_guard_age = 0
	_grab_clock = 0 if action == &"grab" else _grab_clock
	_staff_clock = -1
	if _combo_window > 0 and move in [&"punch", &"kick"]:
		_next_link()
	else:
		_combo_step = 0
		_combo_extended = action == &"kick"
	_combo_window = 0
	if move in [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"throw"]:
		combat_cue.emit(&"whoosh", pelvis.global_position)
	elif move == &"slam":
		combat_cue.emit(&"chi_charge", pelvis.global_position)
	_hold = _requested_hold
	_held_frames = 0
	frame = 0
	_phase_started = false
	_hit.clear()
	_previous_tip = _tip()


# T 10400–10422. The light briefly stalls halfway through travel.
func _dash_speed() -> float:
	return 9.54 + 3.65 * cos(TAU * (frame - 4) / 22)


func _links() -> Array:
	return STRING_B if _combo_extended else STRING_A


func _window() -> Vector3i:
	if _flying:
		return Vector3i(25, 5, 16)
	if _prop_throw and action == &"throw":
		return Vector3i(8, 1, 24)
	if _combo_step > 0:
		var link: Vector4i = _links()[_combo_step]
		return Vector3i(link.y, link.z, link.w - link.y - link.z)
	return WINDOWS[action]


func _next_link() -> void:
	_combo_step += 1
	_combo_buffer = &""
	action = &"punch"
	_strike = Motion.COMBO
	_strike_clock = _links()[_combo_step].x
	_strike_origin = pelvis.global_position.x
	_hit.clear()
	_phase_started = false
	frame = 0
	_previous_tip = _tip()


func _advance(dt: float) -> void:
	if action == &"firefly" and _steer != Vector3.ZERO and frame < 26:
		var turn := _direction.signed_angle_to(_steer, Vector3.BACK)
		_direction = _direction.rotated(Vector3.BACK, clampf(turn, -6 * dt, 6 * dt))
	var window := _window()
	var reach := window.x
	var end := reach + window.y
	if action == &"guard":
		_guard_age += dt * 60
		if _hold and frame >= reach:
			return
	if _flying and frame >= 3 and frame < 4 and not _jumping:
		_jumping = true
		grounded = false
		_flight_time = 0
		_launch(Vector3(6 * facing, 11.8, 0))
	if _flying and frame >= 33 and frame < 35:
		if not grounded:
			return
		frame = 35
		_strike_clock = 35
	if _combo_buffer != &"" and not _hit.is_empty() and _combo_step < _links().size() - 1 and frame >= maxi(end, window.x + window.y + window.z - 8):
		_next_link()
		window = _window()
		reach = window.x
		end = reach + window.y
	if action == &"meditate" and _next_pulse != INF:
		if frame >= _next_pulse:
			chi -= 1
			health += 20
			combat_cue.emit(&"chi_pulse", bodies.Torso.global_position)
			if not _hold or chi == 0 or health == 100:
				_stop_meditating()
			else:
				_next_pulse += 58
		if _next_pulse != INF:
			frame += dt * 60
			return
	if action == &"lightning_ball" and _hold and frame >= 18:
		_held_frames += dt * 60
		if frame + _held_frames >= _next_pulse and chi > 0 and _charges < 5:
			chi -= 1
			_charges += 1
			_next_pulse += 24
		return
	if action == &"slam" and frame >= _next_pulse and chi > 0:
		chi -= 1
		_charges += 1
		_next_pulse = INF
	if action == &"grab" and _hold and not grounded and not carrying and not is_instance_valid(held_prop) and not holding_prop:
		# The hand can catch the underside before the close-grab transfer.
		_try_grip()
		if is_instance_valid(grip):
			return
		frame = minf(frame, reach)
	# A low reach can touch a loose prop before the two-hand latch.
	if action == &"grab" and frame < reach and _direction.y < -0.3 and not held_prop:
		var loose := _nearest_prop(_tip(), 0.86)
		if loose:
			loose.pickup(self)
	if frame >= reach and frame < end:
		if not _phase_started:
			_phase_started = true
			_strike_impulse()
		if action == &"slam":
			_wave((frame - reach + 1) / window.y)
		elif action in [&"punch", &"heavy_punch", &"kick", &"heavy_kick", &"grab", &"firefly"]:
			_contact()
	_previous_tip = _tip()
	frame += dt * 60.0
	if frame >= end + window.z:
		if action in [&"punch", &"kick"] and _hit and _combo_step < _links().size() - 1:
			_combo_window = 5
		else:
			_combo_step = 0
		_combo_buffer = &""
		action = &""
		_strike = &""
		_flying = false


func _stop_meditating() -> void:
	frame = 64
	_next_pulse = INF


func _push(delta_v: Vector3) -> void:
	for body in _parts:
		body.apply_central_impulse(delta_v * body.mass)


func _velocity() -> Vector3:
	var total := Vector3.ZERO
	for body in _parts:
		total += body.linear_velocity * body.mass
	return total / _mass


func _launch(velocity: Vector3) -> void:
	_push(velocity - _velocity())


func _limb() -> RigidBody3D:
	var prefix := "Shin" if action in [&"kick", &"heavy_kick"] else "LowerArm"
	var rear := _combo_step % 2 == 1
	return bodies[prefix + ("L" if (facing > 0) != rear else "R")]


func hand_position() -> Vector3:
	var arm := bodies[&"LowerArmL" if facing > 0 else &"LowerArmR"]
	return arm.to_global(Vector3.DOWN * 40 * PX)


func _tip() -> Vector3:
	var limb := _limb()
	var offset := 21
	if limb.name.begins_with("Shin"):
		offset = 40 if _jumping else 52
	elif action in [&"punch", &"heavy_punch", &"grab"]:
		offset = 40 if action == &"grab" or _jumping else 21
	return limb.to_global(Vector3.DOWN * offset * PX)


func _strike_impulse() -> void:
	match action:
		&"slam":
			combat_cue.emit(&"slam", _floor_point())
		&"punch", &"heavy_punch", &"kick", &"heavy_kick":
			var limb := _limb()
			var speed := 7.0 if action.begins_with("heavy") else 4.5
			limb.apply_impulse(_direction * speed * limb.mass, _tip() - limb.global_position)
		&"throw":
			if is_instance_valid(held_prop):
				held_prop.throw_prop(Vector2(_direction.x, _direction.y))
			elif holding_prop:
				prop_thrown.emit(Vector3.ZERO if _default_throw else _direction)
			elif is_instance_valid(carrying):
				var victim := carrying
				_drop()
				var dir := Vector3(facing, 0.77, 0).normalized() if _default_throw else _direction
				victim.receive_hit(self, 14, dir * 14.8, false, false, HitTier.SWEEP_KNOCKDOWN)
				victim._thrown_timer = 1.1
				victim._wall_slammed = false
		&"lightning_ball":
			var ball := LightningBall.new(_tip(), _direction, _charges)
			_projectiles.append(ball)
			moving_cue.emit(&"lightning_ball", ball.position, ball)


# Swept sphere on the actual extremity. Resolve simultaneous overlaps in tree
# order because Jolt does not guarantee an order for broad-phase candidates.
func sweep_fighters(start: Vector3, finish: Vector3, radius: float) -> Array[Node]:
	var line := finish - start
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = line.length() + radius * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = FIGHTER
	query.transform = Transform3D(Basis(Vector3.BACK, atan2(-line.x, line.y)), (start + finish) / 2)
	var found: Array[Node] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 64):
		var other: Node = hit.collider.get_parent()
		if other is ActiveRagdollFighter and other != self and other.health > 0 and not found.has(other):
			found.append(other)
	found.sort_custom(func(a, b): return a.is_greater_than(b))
	return found


func _nearest_prop(point: Vector3, distance: float) -> WeaponProp:
	var nearest: WeaponProp
	for prop: WeaponProp in get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if prop.get_world_3d() != get_world_3d() or not prop.available():
			continue
		var offset := prop.global_position - point
		if offset.length() < distance and offset.x * facing > -.65:
			distance = offset.length()
			nearest = prop
	return nearest


func _contact() -> void:
	if action == &"grab":
		if is_instance_valid(held_prop) or is_instance_valid(carrying) or holding_prop:
			return
		var prop := _nearest_prop(_tip(), H * .59)
		if not prop and _direction.y < -0.3:
			prop = _nearest_prop(_floor_point() + Vector3(.52 * facing, .18, 0), .64)
		if prop and prop.pickup(self):
			return
	var radius := 0.22 if action in [&"grab", &"firefly"] else 0.145
	for other: ActiveRagdollFighter in sweep_fighters(_previous_tip, _tip(), radius):
		if _hit.has(other) or is_instance_valid(other.held_by):
			continue
		_hit.append(other)
		if action == &"grab":
			if not is_instance_valid(carrying):
				other._interrupt()
				carrying = other
				other.held_by = self
				other._escape_meter = 0
				other.knocked_down = false
				_grab_clock = 12
				combat_cue.emit(&"grab", _tip())
			return
		var heavy := action.begins_with("heavy")
		var kick := action.ends_with("kick")
		var damage := (12 if heavy else 6) + (2 if kick else 0)
		var launch := Vector3(3 * facing, 6.2, 0) if heavy else Vector3(1.6 * facing, 0.35, 0)
		var tier := HitTier.LAUNCH if heavy else HitTier.LIGHT
		if _combo_step == _links().size() - 1:
			damage = 12
			tier = HitTier.LAUNCH
			launch = Vector3(2.4 * facing, 6.4, 0)
		elif _combo_step > 0:
			tier = HitTier.HEAVY_STAGGER
		if action == &"firefly":
			damage = 16
			tier = HitTier.SWEEP_KNOCKDOWN
			launch = _direction * 5.0 + Vector3.UP * 2.0
			frame = 26
		var landed := other.receive_hit(self, damage, launch * H, true, false, tier)
		if action == &"":
			return
		if landed:
			if action == &"firefly":
				combat_cue.emit(&"firefly_burst", _tip())
			else:
				combat_cue.emit(&"kick" if kick else &"punch", _tip())
				chi += 1
		if action == &"firefly":
			return


func _wave(progress: float) -> void:
	var center := Vector3(pelvis.global_position.x, _ground_y + 0.17, 0)
	for side in [-1, 1]:
		var front: Vector3 = center + Vector3.RIGHT * side * progress * 1.45 * H
		for other: ActiveRagdollFighter in sweep_fighters(center, front, 0.25):
			if not _hit.has(other):
				_hit.append(other)
				other.receive_hit(self, 10 * _charges, Vector3(2 * side, 5, 0) * H, true, false, HitTier.SWEEP_KNOCKDOWN)


func _update_balls(dt: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var ball := _projectiles[i]
		var start := ball.position
		# T 8916–8932. Integrate the apparent downward acceleration at mid-step.
		var dv := Vector3.DOWN * 17.8 * dt
		var finish := start + (ball.velocity + dv * 0.5) * dt
		ball.velocity += dv
		var ray := PhysicsRayQueryParameters3D.create(start, finish, WORLD)
		var wall := get_world_3d().direct_space_state.intersect_ray(ray)
		var blocked := not wall.is_empty()
		var victims := sweep_fighters(start, finish, H * 0.11)
		if not blocked and not victims.is_empty():
			var target: ActiveRagdollFighter = victims[0]
			var incoming := -ball.velocity.normalized()
			if target._blocking(incoming) and target._guard_age <= 6:
				target.combat_cue.emit(&"parry", finish)
				ball.velocity *= -1
				ball.position = start
				target._projectiles.append(ball)
				_projectiles.remove_at(i)
				continue
			target.receive_hit(self, ball.damage, ball.velocity * 0.5 + Vector3.UP * 4.0, target._blocking(incoming))
		if blocked or not victims.is_empty() or finish.distance_to(pelvis.global_position) > 24 * H:
			if blocked or not victims.is_empty():
				combat_cue.emit(&"lightning_explosion", wall.position if blocked else finish)
			_projectiles.remove_at(i)
		else:
			ball.position = finish
			moving_cue.emit(&"lightning_ball", finish, ball)


func _receive(source: ActiveRagdollFighter, damage: int, velocity: Vector3, blockable := true) -> bool:
	return receive_hit(source, damage, velocity, blockable)


func in_hitstun() -> bool:
	return _hit_state >= 0 or _getup_clip != &""


func _blocking(incoming: Vector3) -> bool:
	return action == &"guard" and frame >= 3 and frame < 5 and incoming.dot(_direction) > 0.35


func receive_hit(source: ActiveRagdollFighter, damage: int, velocity: Vector3,
		blockable := true, ceramic := false, tier := -1) -> bool:
	var incoming := (source.pelvis.global_position - pelvis.global_position).normalized()
	if blockable and _blocking(incoming):
		if _guard_age <= 6:
			_push(velocity * 0.03)
			combat_cue.emit(&"parry", _tip())
			source.receive_hit(self, 0, incoming * 2.5 * H, false, false, HitTier.LIGHT)
			return false
		_guard_hp -= damage
		if _guard_hp > 0:
			_push(velocity * 0.06)
			combat_cue.emit(&"block", _tip())
			return false
		tier = HitTier.HEAVY_STAGGER
		combat_cue.emit(&"guard_fade", _tip())
	var interrupted := _hit_state == HitTier.HEAVY_STAGGER and _hit_clock < 50
	_interrupt()
	var was_alive := health > 0
	health -= damage
	# Legacy hazard calls carry no tier. A light strike can still
	# bypass guard without sweeping a standing fighter off their feet.
	var hazard := not blockable and tier < 0 and (source == self or damage > 8 or velocity.length() > 4.5)
	if ceramic or health == 0 or hazard:
		tier = HitTier.SWEEP_KNOCKDOWN
	elif tier != HitTier.SWEEP_KNOCKDOWN and (not grounded or velocity.y >= 4.2 * H):
		tier = HitTier.LAUNCH
	elif tier < 0:
		if damage <= 8 and velocity.y < 3 * H:
			tier = HitTier.LIGHT
		elif damage <= 12:
			tier = HitTier.HEAVY_STAGGER
		else:
			tier = HitTier.SWEEP_KNOCKDOWN
	if absf(incoming.x) > 0.01:
		facing = 1 if incoming.x > 0 else -1
	_hit_state = tier
	_hit_origin = pelvis.global_position.x
	_hit_clock = [0, 50 if interrupted else 24, 73, 4][tier]
	knocked_down = tier >= HitTier.LAUNCH
	match tier:
		HitTier.LIGHT, HitTier.HEAVY_STAGGER:
			_push(Vector3.RIGHT * clampf(velocity.x, -3.5, 3.5))
		HitTier.LAUNCH:
			grounded = false
			_launch(velocity)
		HitTier.SWEEP_KNOCKDOWN:
			_down_time = 0.027 if ceramic else 0.23
			_launch(velocity + Vector3.UP * (0.27 if ceramic else 0.0))
			# An unlifted sweep rotates more slowly so the hip catches
			# first and the skull can follow through on the neck hinge.
			var spin := 3.0 if absf(velocity.y) < 0.5 else 4.0
			_tumble(-signf(velocity.x) * (3.7 if ceramic else spin))
	impact.emit(health == 0)
	if health == 0 and was_alive:
		combat_cue.emit(&"ko", bodies.Torso.global_position)
	return true


func _tumble(spin: float) -> void:
	var pivot := Vector3.ZERO
	for part in _parts:
		pivot += part.global_position * part.mass
	pivot /= _mass
	for part in _parts:
		var r := part.global_position - pivot
		part.apply_central_impulse(Vector3.BACK.cross(r) * spin * part.mass)


func _wall_contact(dt: float) -> void:
	_thrown_timer -= dt
	var v := _velocity()
	if _wall_slammed or absf(v.x) <= 4.5:
		return
	for part in [pelvis, bodies.Torso, bodies.Head]:
		var start: Vector3 = part.global_position
		var ray := PhysicsRayQueryParameters3D.create(start, start + Vector3.RIGHT * (v.x * dt + signf(v.x) * (0.18 if part == bodies.Head else 0.35)), WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or absf(hit.normal.x) <= 0.65:
			continue
		_wall_slammed = true
		_rebound_clock = 30
		health -= 10
		impact.emit(health == 0)
		combat_cue.emit(&"hit", hit.position)
		combat_cue.emit(&"smoke", hit.position)
		if health == 0:
			combat_cue.emit(&"ko", hit.position)
		_launch(Vector3(hit.normal.x * clampf(absf(v.x) * 0.48, 4.5, 6.5), maxf(v.y, 6.8), 0))
		return


func _flop(dt: float) -> void:
	if _thrown_timer > 0:
		_wall_contact(dt)
	_hit_clock = minf(32, _hit_clock + dt * 60)
	_motion = Motion.sample(Motion.FLOP, _hit_clock)
	if _wall_slammed:
		_motion = Motion.sample(Motion.THROW, minf(90, _rebound_clock))
		_rebound_clock += dt * 60
	_passive(dt)
	# The normal standing probe extends well beyond a curled doll.
	if not grounded or pelvis.global_position.y - _ground_y > 0.48 or _velocity().y > 1.2 or absf(_velocity().x) > 3.8:
		return
	_down_time -= dt
	if _down_time > 0:
		return
	_getup_clip = Motion.SUPINE if _wall_slammed or sin(bodies.Torso.rotation.z) * facing >= 0 else Motion.PRONE
	_getup_clock = 0
	_hit_state = -1
	knocked_down = false
	_rise_time = Motion.data(_getup_clip).total_frames_60hz / 60.0
	_hit_origin = pelvis.global_position.x
	_thrown_timer = 0
	_wall_slammed = false
	_plants.clear()


# Local spring couples leave the root free to tumble. Reduced inertia
# keeps the response independent of which side of a hinge is heavier.
func _passive(dt: float, struggle := 0.0) -> void:
	for body in [pelvis, bodies.Torso]:
		body.physics_material_override.friction = 0.24
	var targets: Array = _motion.targets() if _motion != null and struggle == 0 else []
	for i in [2, 3, 4, 6, 7, 8, 10]:
		var b := _parts[i]
		var p := _parents[i]
		var parent := _parts[p]
		var knee: bool = i in [6, 10]
		var k := 0.14 if knee else 0.06
		var target := 0.0
		if struggle > 0:
			k = struggle
			target = (-70 if knee else 0) + 48 * sin(_escape_meter * 54 + i)
		elif targets:
			var index: int = i if facing > 0 or i == 2 else (i + 4 if i < 7 else i - 4)
			target = targets[index] - targets[Motion.PARENT[index]]
			if knee:
				target = clampf(target, -135, -130)
			if _wall_slammed and _rebound_clock < 41 and index == 8:
				k = 0.18
				target = 3
		var delta := deg_to_rad(target * facing) - angle_difference(parent.rotation.z, b.rotation.z)
		var speed := b.angular_velocity.z - parent.angular_velocity.z
		var torque := delta * 1150 * k - speed * (1.3 if knee else 0.8) * sqrt(1150 * k)
		var impulse := Vector3.BACK * torque * dt / (1.0 / b.inertia.z + 1.0 / parent.inertia.z)
		b.apply_torque_impulse(impulse)
		parent.apply_torque_impulse(-impulse)


func _clear_motion() -> void:
	_combo_step = 0
	_combo_buffer = &""
	_combo_window = 0
	_staff_clock = -1
	_blend_ticks = 0
	_getup_clip = &""
	_hit_state = -1
	_rise_time = 0
	_wall_slammed = false
	_thrown_timer = 0
	_strike = &""
	_flying = false
	_jump_clock = -1
	_standing_jump = false
	_turning = false
	_stopping = false
	_plants.clear()
	_last_angles.clear()
	_last_goals.clear()


func _interrupt() -> void:
	_clear_motion()
	for part in _parts:
		part.gravity_scale = 1
	action = &""
	_request = &""
	_jumping = false
	_release_grip()
	_drop()
	if is_instance_valid(held_by):
		held_by._drop()


func _carry(dt: float) -> void:
	for high in [true, false]:
		var arm := bodies.LowerArmL if high == (facing > 0) else bodies.LowerArmR
		var grip_point := arm.to_global(Vector3.DOWN * 40 * PX)
		var part := carrying.bodies.Head if high else carrying.pelvis
		if action == &"throw":
			var trace := Motion.sample(Motion.THROW, frame + 5)
			var belt := Vector3(clampf(trace.root.x, -0.45, 0.78) * facing, trace.root.y - 0.78, 0)
			if high:
				belt += Vector3.UP.rotated(Vector3.BACK, deg_to_rad(trace.bearing("spine") * facing)) * 0.58
			grip_point = grip_point.lerp(pelvis.global_position + belt, 0.72)
		var accel := (grip_point - part.global_position) * 180 + (pelvis.linear_velocity - part.linear_velocity) * 22
		if action != &"throw" and _grab_clock >= 23:
			accel.y += 22
		if action == &"grab" and frame < 23:
			accel.y += 174 * smoothstep(11, 13, frame)
		var impulse := (accel + Vector3.UP * 20).limit_length(165) * carrying._mass * 0.5 * dt
		part.apply_central_impulse(impulse)
		bodies.Torso.apply_central_impulse(-impulse * 0.35)


func _drop() -> void:
	if is_instance_valid(held_prop):
		held_prop.drop()
	if is_instance_valid(carrying):
		carrying.held_by = null
		carrying.knocked_down = true
		carrying._down_time = 0.2
		carrying._hit_state = HitTier.SWEEP_KNOCKDOWN
		carrying._hit_clock = 4
	carrying = null


func _exit_tree() -> void:
	_drop()
	if is_instance_valid(held_by):
		held_by.carrying = null


func _try_grip() -> void:
	var hand := _tip()
	var ray := PhysicsRayQueryParameters3D.create(hand + Vector3.UP * 0.26, hand - Vector3.UP * 0.15, PLATFORM)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return
	# Shed the approach velocity along the hanging arm, retain the swing.
	_push(Vector3.DOWN * _velocity().y)
	for part in _parts:
		part.gravity_scale = 1
	_clear_motion()
	grip = PinJoint3D.new()
	grip.position = to_local(hand)
	grip.node_a = NodePath("../" + _limb().name)
	grip.node_b = NodePath("../" + str(get_path_to(hit.collider)))
	add_child(grip)
	action = &""
	_jumping = false


func _release_grip() -> void:
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.queue_free()
		grip = null


# The lead hand pins the shaft. Solve the other arm toward a sliding point
# on that line. A second hard joint would overconstrain the two shoulders.
func _staff_support(upper: float, lower: float) -> Vector2:
	var arm := 37 * PX
	var forearm := 63.5 * PX
	var lead := Vector2.RIGHT * 88 * PX
	lead += Vector2(6 * PX, -arm).rotated(deg_to_rad(upper))
	lead += Vector2(5 * PX, -forearm).rotated(deg_to_rad(lower))
	var shaft := Vector2.RIGHT.rotated(held_prop.rotation.z * facing)
	var along := lead.dot(shaft)
	var target := lead - shaft * signf(along) * clampf(absf(along), .3, .69)
	var d := clampf(target.length(), forearm - arm + .01, arm + forearm)
	var reach := atan2(target.x, -target.y)
	var shoulder := acos(clampf((arm*arm + d*d - forearm*forearm) / (2*arm*d), -1, 1))
	var elbow := acos(clampf((forearm*forearm + d*d - arm*arm) / (2*forearm*d), -1, 1))
	return Vector2(rad_to_deg(reach - shoulder), rad_to_deg(reach + elbow))


# Locomotion clocks are in source frames. Walk 23–28 is a stop, and run
# 0–34 is a reversal filmed separately from the 35–55 sprint.
func _blend_start() -> void:
	_blend_from = _last_angles.duplicate()
	_blend_ticks = 4.0 if _blend_from else 0.0


func _locomotion(step: float) -> Motion.Pose:
	var gait := Motion.IDLE if absf(_axis) <= 0.05 else (Motion.RUN if _run else Motion.WALK)
	if gait == Motion.IDLE and _gait == Motion.WALK and not _stopping:
		_stopping = true
		_mirror_stop = _motion.right
		_blend_start()
		_gait_clock = 15
	if _stopping and (gait != Motion.IDLE or _gait_clock > 28):
		_stopping = false
	if _turning and (gait != Motion.RUN or _gait_clock >= 35):
		_turning = false
		_blend_start()
		_gait_clock = 0
	if not _stopping and gait != _gait:
		_gait = gait
		_gait_clock = 0
	var tick := _gait_clock if _turning or _stopping else Motion.loop_tick(_gait, _gait_clock)
	if _gait == Motion.WALK and not _stopping:
		var walk := Motion.walk(_gait_clock)
		_gait_clock += step * clampf(absf(_velocity().x) / 4.2, 0.45, 1.25)
		return walk
	_gait_clock += step
	var p := Motion.sample(_gait, tick)
	p.mirror_legs = _stopping and _mirror_stop
	return p


func _reaction(step: float) -> Motion.Pose:
	if _getup_clip != &"":
		var supine := _getup_clip == Motion.SUPINE
		var catch_tick := 3 if supine else 9
		var pose := Motion.sample(_getup_clip, _getup_clock)
		if _getup_clock == catch_tick:
			combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
		_getup_clock += step
		_rise_time = maxf(0, _rise_time - step / 60)
		if _getup_clock >= (51 if supine else 30) or (absf(_axis) > 0.05 and _getup_clock >= (35 if supine else 28)):
			_getup_clip = &""
			_rise_time = 0
		return pose
	if _hit_state == HitTier.LAUNCH and knocked_down:
		if grounded and _velocity().y <= 0 and _hit_clock >= 76:
			_hit_clock = 103
			knocked_down = false
			combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
		else:
			_hit_clock = minf(102, _hit_clock)
	var pose := Motion.sample(Motion.HIT, _hit_clock)
	_hit_clock += step
	if _hit_clock >= [24, 73, 139][_hit_state]:
		_hit_state = -1
	return pose


func _timeline(dt: float) -> Motion.Pose:
	var step := dt * 60
	if in_hitstun():
		return _reaction(step)
	var base: Motion.Pose
	if _jump_clock >= 0:
		if _jump_clock >= 7 and _jump_clock < 69 and grounded and not _jumping:
			_jump_clock = 69
		if not grounded and _jump_clock >= 65 and _jump_clock < 69:
			_jump_clock = 65
		base = Motion.sample(Motion.JUMP, _jump_clock)
		if _standing_jump and _jump_clock >= 6 and _jump_clock < 7 and not _jumping:
			_jumping = true
			grounded = false
			_flight_time = 0
			_launch(Vector3(_velocity().x, UP_G * (RISE + dt * 0.5), 0))
		_jump_clock += step
		if _jump_clock >= 83:
			_jump_clock = -1
			_standing_jump = false
	else:
		base = _locomotion(step)
	if action == &"guard":
		var tick := _guard_age - step
		if not _hold:
			tick = 62 + maxf(0, frame - 3 - step)
		elif tick >= 21:
			tick = 21 + fposmod(tick - 21, 29)
		return Motion.sample(Motion.BLOCK, tick)
	if (action == &"grab" and not (_hold and not grounded) and not held_prop) or (carrying and action != &"throw"):
		var pose := Motion.sample(Motion.GRAB, _grab_clock)
		_grab_clock += step
		if _grab_clock >= 84:
			_grab_clock = 48
		return pose
	if _staff_clock >= 0 and is_instance_valid(held_prop):
		var pose := Motion.sample(Motion.STAFF, _staff_clock)
		if _staff_turn:
			held_prop.swing(Vector2.from_angle(deg_to_rad(pose.bearing("wrist_L") * facing)))
		_staff_clock += step
		if _staff_clock >= 54:
			_staff_clock = -1
		return pose
	if _strike == &"":
		return base
	var tick := _strike_clock
	if not _flying or tick < 33 or grounded:
		_strike_clock += step
	if _strike == &"kick_heavy" and not _flying:
		tick += 21
	return Motion.sample(_strike, tick)


func _pose() -> Array[float]:
	var pose_angles := _motion.targets()
	var lean := pose_angles[1]
	var head := pose_angles[2]
	if _motion.clip == Motion.SUPINE and _motion.tick >= 6 and _motion.tick < 23:
		lean = Motion.sample(Motion.SUPINE, _motion.tick + 1.5).targets()[1]
	if _motion.clip == Motion.IDLE and action == &"" and not holding_prop and not held_prop:
		# Center the load over the soles at rest.
		lean += 2.5
		head += 5
	var rear_upper := pose_angles[3]
	var rear_lower := pose_angles[4]
	var rear_thigh := pose_angles[5]
	var rear_shin := pose_angles[6]
	var upper := pose_angles[7]
	var lower := pose_angles[8]
	var thigh := pose_angles[9]
	var shin := pose_angles[10]
	if _motion.clip == Motion.JUMP and _jumping:
		# Advance the rapidly moving thighs to account for their inertia.
		var next := Motion.sample(Motion.JUMP, minf(_motion.tick + 2.5, 65)).targets()
		thigh = next[9]
		rear_thigh = next[5]
	if _motion.clip == Motion.JUMP and _jumping and _motion.tick >= 52:
		thigh -= 15 * (1.0 - smoothstep(57, 61, _motion.tick))
	if _motion.clip == Motion.JUMP and not _standing_jump and _jumping:
		# Brace the upper body into the travel direction on running jumps.
		var curl := smoothstep(22, 29, _motion.tick) * (1.0 - smoothstep(40, 52, _motion.tick))
		lean = lean * 0.19 + 38 * curl
		head = head * 0.12 - 15 * curl
		thigh = lerpf(thigh, 118, curl)
		rear_thigh = lerpf(rear_thigh, 105, curl)
		shin = lerpf(shin, -12, curl)
		rear_shin = lerpf(rear_shin, -25, curl)
		upper = lerpf(upper, 120, curl)
		lower = lerpf(lower, 156, curl)
		rear_upper = lerpf(rear_upper, -110, curl)
		rear_lower = lerpf(rear_lower, -162, curl)
	if _motion.clip == Motion.RUN and _turning:
		var turn_weight := smoothstep(0, 8, _motion.tick)
		lean *= turn_weight
		head = lerpf(0, clampf(head, -20, 20), turn_weight)
	var aim := rad_to_deg(atan2(_direction.y, absf(_direction.x)))
	if _strike != &"":
		if _strike == Motion.COMBO:
			pass
		elif _strike.begins_with("punch"):
			if _strike == &"punch_heavy":
				upper += 4
				lower += 4
			if _strike == &"punch_light" and _motion.tick < 4:
				lower = upper - absf(lower - upper)
			if _jumping:
				lean -= 12
			upper += aim
			lower += aim
		elif not _flying:
			if _strike == &"kick_light" and _motion.tick >= 12:
				thigh -= 75 * smoothstep(10, 14, _motion.tick)
				shin = thigh - lerpf(25, 95, smoothstep(12, 16, _motion.tick))
			if _strike == &"kick_light" and _motion.tick <= 10:
				shin = Motion.sample(_strike, _motion.tick + 1.25).targets()[10]
			var offset := aim - (22.0 if _strike == &"kick_heavy" else 0.0)
			thigh += offset
			shin += offset
			if _strike == &"kick_heavy" and grounded:
				rear_thigh = 9
				rear_shin = -18
	elif action != &"" and _motion.clip not in [Motion.BLOCK, Motion.GRAB]:
		# Two-handed tools, powers and grips need a stable shoulder base.
		lean = -12.0 * absf(_axis) * (1.0 if _run else WALK / RUN)
		head = lean * 0.4
		upper = 43
		lower = 132
		rear_upper = -5
		rear_lower = 129
		thigh = 34
		shin = -2
		rear_thigh = 3
		rear_shin = -28
		if not grounded:
			thigh = 60
			shin = -20
			rear_thigh = -12
			rear_shin = -50
			rear_upper = -50
			rear_lower = -75
	if free_pose and action == &"":
		upper = pose_sticks.x
		lower = upper + 12
		rear_upper = pose_sticks.y
		rear_lower = rear_upper - 12

	var aim_angle := aim
	var pose := action
	if action != &"":
		var window := _window()
		if frame > window.x + window.y and not (action == &"meditate" and _next_pulse != INF):
			pose = &""
	match pose:
		&"grab", &"firefly":
			if _motion.clip == Motion.GRAB:
				if _turning:
					lean *= smoothstep(2, 8, _motion.tick)
					head *= smoothstep(2, 8, _motion.tick)
				upper += aim
				lower += aim
				return _oriented([pose_angles[0], lean, head, rear_upper, rear_lower, rear_thigh, rear_shin, upper, lower, thigh, shin])
			lean -= 13
			upper = 89 + aim_angle
			lower = 92 + aim_angle
			if action == &"firefly":
				lean = -70 + aim_angle
				thigh = -60
				shin = -80
		&"guard":
			if _hold and _guard_age > 5:
				var high := Motion.sample(Motion.BLOCK, 53 + fposmod(_guard_age, 7)).targets()
				var mix := clampf(aim / 80, 0, 1)
				upper = lerpf(upper, high[7], mix) + minf(aim, 0)
				lower = lerpf(lower, high[8], mix) + minf(aim, 0)
				rear_upper = lerpf(rear_upper, high[3], mix) + minf(aim, 0)
				rear_lower = lerpf(rear_lower, high[4], mix) + minf(aim, 0)
		&"meditate":
			thigh = 83
			shin = -39
			rear_thigh = -83
			rear_shin = 39
			upper = 63
			rear_upper = -63
			rear_lower = -125
		&"slam":
			upper = 172 - clampf(frame - 48, 0, 10) * 15
			lower = upper + 6
			rear_upper = upper
			rear_lower = lower
		&"lightning_ball", &"throw":
			upper = 164 if frame <= (18 if action == &"lightning_ball" else 3) else 78
			lower = upper + 14
	if action == &"throw" and not _prop_throw:
		var swing := Motion.sample(Motion.THROW, minf(25, frame + 5))
		var release := smoothstep(20, 28, frame)
		var arc := rad_to_deg(atan2(swing.root.y - 1.14, clampf(swing.root.x + 0.32, 0.05, 1.0)))
		upper = lerpf(90 + arc, 43, release)
		lower = lerpf(upper + 6, 132, release)
		rear_upper = lerpf(upper + 12, -5, release)
		rear_lower = lerpf(upper + 22, 129, release)
	if holding_prop and action != &"throw":
		lean = 0
		head = 0
		upper = 164
		lower = 181
	if is_instance_valid(held_prop) and action != &"throw":
		if held_prop.kind == &"staff":
			if _motion.clip != Motion.STAFF or not _staff_turn:
				upper = 66 + 80 * absf(sin(held_prop.rotation.z))
				lower = 97 + 70 * absf(sin(held_prop.rotation.z))
			var support := _staff_support(upper, lower)
			rear_upper = support.x
			rear_lower = support.y
		else:
			upper = 112
			lower = 149
	var hip := lean - clampf(lean * 0.6, -37, 37)
	return _oriented([hip, lean, head, rear_upper, rear_lower, rear_thigh, rear_shin, upper, lower, thigh, shin])


func _oriented(angles: Array[float]) -> Array[float]:
	Motion.Pose._clamp_anatomical(angles)
	if facing < 0:
		for i in range(3, 7):
			var tmp := angles[i]
			angles[i] = angles[i + 4]
			angles[i + 4] = tmp
	for i in angles.size():
		angles[i] = deg_to_rad(angles[i] * facing)
	return angles


func _ground_height() -> float:
	if _turning:
		return 0.80 if action != &"grab" else 0.92
	if action == &"meditate" and _next_pulse != INF:
		return 0.98
	var y := _motion.root.y
	var datum: float = Motion.CLIP_SPEC[_motion.clip].datum_y
	match _motion.clip:
		Motion.HIT:
			return clampf(y + datum, 0.44, 0.81)
		Motion.GRAB, Motion.STAFF:
			return clampf(y, 0.55, 0.87)
		Motion.BLOCK, Motion.IDLE, Motion.WALK:
			return y + datum
		Motion.RUN:
			# Remove the downhill trend in take B.
			return 0.79 + (y + maxf(0, _motion.tick - 35) * 0.0096 - 0.75) * 0.5
		Motion.JUMP:
			if _motion.tick >= 67 and _motion.tick <= 74:
				return clampf(y, 0.34, 0.55)
			return y
		&"punch_heavy":
			return clampf(datum + y * 0.45, 0.56, 0.78)
		&"kick_light":
			return datum + y
		&"kick_heavy":
			return datum if not _flying or _motion.tick < 35 else clampf(0.45 + y - 1.22, 0.45, 0.80)
	return y


func _drive_root(dt: float, velocity: Vector3, gravity: float) -> Vector3:
	var speed := _axis * (RUN if _run else WALK)
	var rate := 14.0 if grounded else 3.6
	if not grounded or _motion.clip != Motion.IDLE or action != &"" or _rise_time > 0:
		_idle_x = INF
	if _turning and _motion.clip == Motion.RUN and action == &"":
		speed = _turn_from_facing * _motion.velocity.x
		rate = 35
	if _stopping:
		speed = facing * 0.5
	if action in [&"meditate", &"slam"]:
		speed = 0
	elif grounded and action == &"" and _strike == &"":
		if _motion.clip == Motion.IDLE:
			if is_inf(_idle_x) or absf(velocity.x) > 0.75:
				_idle_x = pelvis.global_position.x
			var x_error := clampf(_idle_x - pelvis.global_position.x, -0.1, 0.1)
			speed += 4.5 * x_error + (_motion.root.x * 7 + _motion.velocity.x) * facing
		elif _motion.clip == Motion.RUN and not _turning:
			speed *= lerpf(1, -_motion.velocity.x / 5.93, 0.32)
		elif _motion.clip == Motion.WALK and not _stopping:
			speed *= lerpf(1, -_motion.velocity.x / 4.16, 0.35)
	elif grounded and _strike != &"" and _strike != &"kick_heavy":
		match _strike:
			&"punch_light":
				if _motion.tick <= 14:
					var error := -_motion.root.x - (pelvis.global_position.x - _strike_origin) * facing
					speed += facing * clampf(-_motion.velocity.x * 0.55 + error * 9, -2.5, 3.8)
			&"kick_light":
				if _motion.tick <= 11:
					var error := -_motion.root.x - (pelvis.global_position.x - _strike_origin) * facing
					speed += facing * clampf(-_motion.velocity.x * 0.45 + error * 23 - 2.9, -2, 2.8)
			&"punch_heavy":
				var goal := _strike_origin + facing * clampf(-_motion.root.x, 0, 0.85)
				speed = clampf((goal - pelvis.global_position.x) * 22, -3, 5)
			Motion.COMBO:
				speed += facing * clampf(_motion.velocity.x * _motion.direction(), 0, 3.5)
		rate = 30
	if _motion.clip == Motion.STAFF and not _staff_turn and _staff_clock >= 30:
		speed += facing * 2.6
	if _motion.clip == Motion.HIT:
		if knocked_down:
			return Vector3.ZERO
		var shift := clampf(_motion.root.x, -0.4, 0.2) if _motion.tick < 73 else 0.0
		speed = clampf((_hit_origin + facing * shift - pelvis.global_position.x) * 12, -4, 4)
	elif _motion.clip == Motion.SUPINE:
		speed = clampf((_hit_origin - facing * _motion.root.x - pelvis.global_position.x) * 12, -2, 2)
	elif _motion.clip == Motion.PRONE:
		speed = velocity.x * 0.65 if _motion.tick < 9 else clampf(_motion.velocity.x * facing, -3, 3)
	elif _motion.clip == Motion.BLOCK:
		speed = 0
	elif _motion.clip == Motion.STAFF and _staff_turn:
		speed += clampf(_motion.velocity.x, -3, 3) * facing
	var accel := Vector3.RIGHT * (speed - velocity.x) * rate
	accel.x += _separation()
	if action == &"firefly" and frame <= 4:
		_dash_tip = _tip()
	if action == &"firefly" and frame > 4 and frame <= 26:
		# Propulsion follows the leading fist. Share the travel between
		# the hand swinging out and the center of mass.
		var tip_speed := (_tip() - _dash_tip) / dt
		_dash_tip = _tip()
		var swing := (tip_speed - velocity).limit_length(10)
		return (_direction * _dash_speed() - velocity - swing * 0.55) / dt
	if action == &"grab" and _turning:
		accel.x = (_axis * RUN - velocity.x) * 24
	if _flying and _jumping:
		accel.x = ((5.35 + smoothstep(8, 20, _motion.tick) * 1.25) * facing - velocity.x) * 21
	if grounded or (action == &"meditate" and _next_pulse != INF):
		var error := _ground_height() + _ground_y - pelvis.global_position.y
		var braking := -100.0 if _rise_time > 0 or _motion.clip == Motion.JUMP else -25.0
		var damping := 25 if _motion.clip == Motion.JUMP and velocity.y < 0 else 33
		accel.y = clampf(gravity + error * 520 - velocity.y * damping, braking, 115)
		if _motion.clip in [Motion.SUPINE, Motion.PRONE]:
			if not _motion.left and not _motion.right:
				accel.y = 0
			else:
				accel.y = clampf(gravity + error * 360 - velocity.y * 31, -25, 53)
	return accel


func _separation() -> float:
	var push := 0.0
	for other: ActiveRagdollFighter in get_tree().get_nodes_in_group(GROUP):
		if other == self or other == carrying or other.held_by or other.health <= 0 or other.get_world_3d() != get_world_3d():
			continue
		var d := pelvis.global_position - other.pelvis.global_position
		if absf(d.y) >= 0.65 * H or absf(d.z) > 0.4 or absf(d.x) >= 0.34 * H:
			continue
		var side := signf(d.x) if d.x != 0 else (1.0 if is_greater_than(other) else -1.0)
		push += side * (0.34 * H - absf(d.x)) * 55 * (1.0 if grounded and other.grounded else 0.35)
	return clampf(push, -28, 28)


# Soften support at release. The anchor pulls only within a short radius
# so a turn or a ledge cannot hold a puppet suspended by one shin.
func _support(i: int, body: RigidBody3D) -> Vector3:
	if not grounded or action != &"" and _strike == &"" and _motion.clip not in [Motion.BLOCK, Motion.GRAB, Motion.STAFF] and action != &"throw":
		_plants.erase(i)
		return Vector3.ZERO
	var lead := (i == 10) == (facing > 0)
	var planted := _motion.lead_planted() if lead else _motion.rear_planted()
	if not lead and (_strike == &"kick_heavy" and not _flying or _strike == &"punch_heavy" and _motion.tick <= 11 or action == &"throw"):
		planted = true
	if not planted:
		_plants.erase(i)
		return Vector3.ZERO
	var sole := body.to_global(Vector3.DOWN * 53.5 * PX)
	if not _plants.has(i):
		_plants[i] = Vector3(sole.x, _ground_y, sole.z)
	var delta: Vector3 = _plants[i] - sole
	delta.y = _ground_y - sole.y
	var speed := body.linear_velocity + body.angular_velocity.cross(sole - body.global_position)
	return (delta * 370 - speed * 10).limit_length(36)


func _balance(dt: float) -> void:
	_motion = _timeline(dt)
	for body in [pelvis, bodies.Torso]:
		if body.physics_material_override.friction < 0.3:
			body.physics_material_override.friction = 0.36
	var velocity := _velocity()
	var angles := _pose()
	var world_gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var gravity := world_gravity
	if _blend_ticks > 0:
		# Interpolate local hinges inside their legal interval. Taking
		# the shortest world arc can wrap an elbow through its stop.
		var weight := 1.0 - _blend_ticks / 4
		for i in range(10, 0, -1):
			var parent := _parents[i]
			var start := angle_difference(_blend_from[parent], _blend_from[i])
			var finish := angle_difference(angles[parent], angles[i])
			angles[i] = lerpf(start, finish, weight)
		angles[0] = lerp_angle(_blend_from[0], angles[0], weight)
		for i in range(1, 11):
			angles[i] += angles[_parents[i]]
		_blend_ticks -= dt * 60
	if _flying and _jumping:
		gravity = 36.8 if _flight_time < 0.33 else DOWN_G
		_flight_time += dt
	elif _jumping:
		gravity = DOWN_G * (1.0 if _standing_jump else 1.05)
		if is_equal_approx(_flight_time, RISE):
			gravity = (UP_G + DOWN_G) * 0.5
		elif _flight_time < RISE:
			gravity = UP_G
		_flight_time += dt
	if action == &"firefly" and frame > 4 and frame <= 26:
		gravity = 0
	var accel := _drive_root(dt, velocity, gravity)
	var driving := (action == &"" or _strike != &"" or _motion.clip in [Motion.GRAB, Motion.BLOCK]) and not free_pose and not holding_prop
	var stiffness := _motion.stiffness if driving else 1.0
	var damping := _motion.damping if driving else 0.72
	var tension := 0.32 if knocked_down else 1.0
	if _motion.clip in [Motion.SUPINE, Motion.PRONE]:
		var plant := 3 if _motion.clip == Motion.SUPINE else 9
		tension = 0.45 if _motion.tick < plant else lerpf(0.55, 1, smoothstep(plant, plant + 9, _motion.tick))
	var follow := driving and _last_angles.size() == angles.size() and facing == _plant_facing
	if facing != _plant_facing:
		_plants.clear()
		_plant_facing = facing

	# Compute target velocities in pelvis space. Subtract the total internal
	# impulse so changing pose in flight cannot accelerate the centre of mass.
	var angular: Array[float] = []
	var goals: Array[Vector3] = []
	var drives: Array[Vector3] = []
	var mean := Vector3.ZERO
	for i in _parts.size():
		var body := _parts[i]
		var p := _parents[i]
		var goal := Vector3.ZERO
		if p >= 0:
			goal = goals[p] + (_anchors[i] - _rest[p]).rotated(Vector3.BACK, angles[p])
			goal += (_rest[i] - _anchors[i]).rotated(Vector3.BACK, angles[i])
		goals.append(goal)
		var relative := body.linear_velocity - velocity
		var distal := i in [2, 4, 6, 8, 10]
		var spin := body.angular_velocity.z
		if follow:
			relative -= ((goal - _last_goals[i]) / dt).limit_length(6) * 0.58
			spin -= clampf(angle_difference(_last_angles[i], angles[i]) / dt, -22, 22) * (0.25 if distal else 0.58)
		var k := stiffness
		if distal and _motion.phase == &"overshoot":
			k *= 0.55
		if action == &"firefly" and i in [3, 4, 7, 8]:
			k *= 1.35
		if _motion.clip == Motion.RUN and i == 1:
			k *= 1.18
		if _motion.clip == Motion.HIT:
			k *= 0.55 if i == 2 else (0.72 if i == 1 else 1.0)
		if holding_prop and action != &"throw" and i in [3, 4, 7, 8]:
			k *= 1.18
		if driving and i in [4, 6, 8, 10] and _motion.phase == &"recovery":
			k *= 0.8
		var punching := _strike in [&"punch_light", &"punch_heavy"] and _motion.tick <= 15
		var arm := 7 if facing > 0 else 3
		if punching and i in [arm, arm + 1]:
			k *= 0.85
		if _strike == &"kick_light" and _motion.phase == &"active" and i == arm + 3:
			k *= 1.5
		var error := goal + pelvis.global_position - body.global_position
		var drive := Vector3.ZERO
		if not distal:
			drive = error * (420 * k) - relative * (2 * damping * sqrt(420 * k))
		if i in [6, 10]:
			drive += _support(i, body)
		drives.append(drive)
		mean += drive * body.mass
		var turn := angle_difference(body.rotation.z, angles[i])
		if p >= 0:
			# A shortest absolute turn may cross the forbidden side of a
			# hinge. Unwind in local space through the open interval.
			var hinge := angle_difference(_parts[p].rotation.z, body.rotation.z)
			var target := angle_difference(angles[p], angles[i])
			turn = clampf(target - hinge + angle_difference(_parts[p].rotation.z, angles[p]), -PI, PI)
		if _flying and i == arm + 3 and _motion.tick >= 24 and _motion.tick <= 30:
			turn += 2.3 * (angle_difference(angles[p], angles[i]) - angle_difference(_parts[p].rotation.z, body.rotation.z))
		var zeta := (0.46 if i == 2 else 0.52) if distal else damping
		if (punching or action == &"firefly") and i in [arm, arm + 1]:
			zeta = 0.72
		if _motion.clip == Motion.SUPINE and i == 1 and _motion.tick >= 24:
			zeta = 0.58
		var torque := turn * 1150 * k - spin * (2 * zeta * sqrt(1150 * k))
		angular.append(torque)
	# During a fast extension, include the forearm's reflected inertia
	# about the shoulder. Both links still receive angular impulses only.
	var lead := 7 if facing > 0 else 3
	if holding_prop or action in [&"firefly", &"lightning_ball"] or (_strike in [&"punch_light", &"punch_heavy"] and _motion.tick <= 15):
		var upper := _parts[lead]
		var lower := _parts[lead + 1]
		var coupling := cos(lower.rotation.z - upper.rotation.z)
		var a := angular[lead]
		var b := angular[lead + 1]
		if action == &"firefly" and frame <= 6:
			# Chase a bounded angular rate through the draw.
			a = (clampf((angles[lead] - upper.rotation.z) * 40, -45, 45) - upper.angular_velocity.z) * 68
			b = (clampf((angles[lead + 1] - lower.rotation.z) * 40, -80, 80) - lower.angular_velocity.z) * 68
		angular[lead] = (a * 0.046 + b * 0.039 * coupling) / upper.inertia.z
		angular[lead + 1] = (b * 0.062 + a * 0.039 * coupling) / lower.inertia.z
	for i in _parts.size():
		var body := _parts[i]
		body.apply_torque_impulse(Vector3.BACK * body.inertia.z * angular[i] * tension * dt)
	mean /= _mass
	for i in _parts.size():
		var body := _parts[i]
		body.gravity_scale = gravity / world_gravity
		body.apply_central_impulse((accel + (drives[i] - mean) * tension) * body.mass * dt)
	_last_angles = angles
	_last_goals = goals
