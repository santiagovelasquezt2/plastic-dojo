class_name ActiveRagdollFighter
extends Node3D
## Spawn at sole level, with identity rotation and scale. The root stays at spawn.
## Read pelvis for live position. Call set_move for continuous input, press once
## for an action. Simulation and move windows advance exclusively on physics ticks.

signal prop_thrown(aim: Vector3)
signal impact(knockout: bool)
signal combat_cue(kind: StringName, point: Vector3)
signal moving_cue(kind: StringName, point: Vector3, source: Object)

const H := 1.70
const PX := H / 335.0
const WORLD := 1
const PLATFORM := 2
const FIGHTER := 4
const GROUP := &"ragdoll_fighters"

# physics_vfx_audio T 2877–2941. Separate accelerations put the apex at F24.
const RISE := 0.40
const FALL := 0.64
const HEIGHT := 1.8 * H
const UP_G := 2.0 * HEIGHT / (RISE * RISE)
const DOWN_G := 2.0 * HEIGHT / (FALL * FALL)
const RUN := 4.0 * H
const WALK := 1.85 * H

# 60 Hz frames: preparation, reach, recovery. See T 6592–6633, 6732–6765,
# S 27949–27977. Heavy is a rising variant of the same directional attack.
const WINDOWS := {
	&"punch": Vector3i(4, 11, 6),
	&"heavy_punch": Vector3i(7, 8, 12),
	&"kick": Vector3i(5, 8, 6),
	&"heavy_kick": Vector3i(4, 16, 9),
	&"grab": Vector3i(9, 6, 8),
	&"throw": Vector3i(8, 1, 24),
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
var _stride := 0.0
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
	_axis = clampf(axis, -1.0, 1.0)
	_run = running


func swing_prop(aim: Vector2) -> void:
	if is_instance_valid(held_prop):
		held_prop.swing(aim)


## World XY, positive Y up. Guard latches until release_action(). For a
## platform grab, sustained meditation or a charged ball, pass hold=true.
## Punch with a captive throws. Down + jump drops through a platform.
func press(move: StringName, aim := Vector2.ZERO, hold := false) -> void:
	_request = move
	_aim = Vector3(aim.x, aim.y, 0).normalized()
	_requested_hold = hold or move == &"guard"


## Update the aim of a held ball or steer during Firefly travel.
func set_aim(aim: Vector2) -> void:
	if aim.is_zero_approx():
		return
	var direction := Vector3(aim.x, aim.y, 0).normalized()
	if action == &"lightning_ball" and _hold:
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
	if health == 0 or is_instance_valid(held_by):
		_request = &""
		return
	if knocked_down:
		_down_time -= dt
		_request = &""
		if _down_time > 0 or not grounded:
			return
		knocked_down = false
		_rise_time = 0.38
		_push(Vector3.UP * 3.9)

	if _request != &"":
		_start(_request, dt)
		_request = &""
	if is_instance_valid(grip):
		pelvis.apply_central_force(Vector3.RIGHT * _axis * _mass * 7.0)
		return
	if action == &"" and absf(_axis) > 0.05:
		facing = 1 if _axis > 0 else -1
	if action != &"":
		_advance(dt)
		_track_power()
	if is_instance_valid(grip):
		return
	if is_instance_valid(carrying):
		_carry(dt)
	_balance(dt)
	_rise_time = maxf(0, _rise_time - dt)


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
	_on_deck = false
	if _drop_time <= 0 and pelvis.linear_velocity.y < 0.5 and not is_instance_valid(grip):
		query.collision_mask = PLATFORM
		var deck := get_world_3d().direct_space_state.intersect_ray(query)
		if not deck.is_empty() and start.y - deck.position.y >= 0.71:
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
		if is_instance_valid(grip):
			_release_grip()
		elif not grounded or action != &"":
			return
		elif _aim.y < -0.5 and _on_deck:
			_drop_time = 0.24
			grounded = false
			return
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
	return 9.6 + 3.5 * cos(TAU * (frame - 4) / 22)


func _advance(dt: float) -> void:
	if action == &"firefly" and _steer != Vector3.ZERO and frame < 26:
		var turn := _direction.signed_angle_to(_steer, Vector3.BACK)
		_direction = _direction.rotated(Vector3.BACK, clampf(turn, -6 * dt, 6 * dt))
	var window: Vector3i = WINDOWS[action]
	var reach := window.x
	var end := reach + window.y
	if action == &"guard" and _hold and frame >= reach:
		return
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
		action = &""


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
	return bodies[prefix + ("L" if facing > 0 else "R")]


func hand_position() -> Vector3:
	var arm := bodies[&"LowerArmL" if facing > 0 else &"LowerArmR"]
	return arm.to_global(Vector3.DOWN * 40 * PX)


func _tip() -> Vector3:
	var limb := _limb()
	var offset := 40 if limb.name.begins_with("Shin") else 21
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
				var velocity := Vector3(6.6 * facing, 5.6, 0) if _default_throw else _direction * 7.2
				victim.receive_hit(self, 14, velocity * H)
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
				combat_cue.emit(&"grab", _tip())
			return
		var heavy := action.begins_with("heavy")
		var kick := action.ends_with("kick")
		var damage := (12 if heavy else 6) + (2 if kick else 0)
		var launch := Vector3(3 * facing, 6.2, 0) if heavy else Vector3(2.2 * facing, 2.4, 0)
		if action == &"firefly":
			damage = 16
			launch = _direction * 5.0 + Vector3.UP * 2.0
			frame = 26
		if other.receive_hit(self, damage, launch * H):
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
				other.receive_hit(self, 10 * _charges, Vector3(2 * side, 5, 0) * H)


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
			victims[0].receive_hit(self, ball.damage, ball.velocity * 0.5 + Vector3.UP * 4.0)
		if blocked or not victims.is_empty() or finish.distance_to(pelvis.global_position) > 24 * H:
			if blocked or not victims.is_empty():
				combat_cue.emit(&"lightning_explosion", wall.position if blocked else finish)
			_projectiles.remove_at(i)
		else:
			ball.position = finish
			moving_cue.emit(&"lightning_ball", finish, ball)


func _receive(source: ActiveRagdollFighter, damage: int, velocity: Vector3, blockable := true) -> bool:
	return receive_hit(source, damage, velocity, blockable)


func receive_hit(source: ActiveRagdollFighter, damage: int, velocity: Vector3, blockable := true, ceramic := false) -> bool:
	var side := source.pelvis.global_position.x - pelvis.global_position.x
	if blockable and action == &"guard" and frame >= 3 and frame < 5 and side * facing >= 0:
		_push(velocity * 0.09)
		combat_cue.emit(&"block", _tip())
		return false
	_interrupt()
	var was_alive := health > 0
	health -= damage
	knocked_down = true
	# T 3801–3852. Pot impacts tip into a longer supine recovery.
	_down_time = 0.65 if ceramic else 0.45
	_launch(velocity)
	# Give the torso a lead over the feet. The joints transmit the resulting
	# couple while all muscle drives are off, including through ground contact.
	var spin := -signf(velocity.x) * (3.4 if ceramic else 5.7)
	for part in _parts:
		var r := part.global_position - pelvis.global_position
		part.apply_central_impulse(Vector3.BACK.cross(r) * spin * part.mass)
	impact.emit(health == 0)
	if health == 0 and was_alive:
		combat_cue.emit(&"ko", bodies.Torso.global_position)
	return true


func _interrupt() -> void:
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
	# Compliant hand-to-pelvis grip. The captive's remaining joints swing free.
	var target := _tip()
	var error := target - carrying.pelvis.global_position
	var relative := pelvis.linear_velocity - carrying._velocity()
	var accel := (error * 230.0 + relative * 25.0 + Vector3.UP * 20).limit_length(140)
	carrying.pelvis.apply_central_impulse(accel * carrying._mass * dt)


func _drop() -> void:
	if is_instance_valid(held_prop):
		held_prop.drop()
	if is_instance_valid(carrying):
		carrying.held_by = null
		carrying.knocked_down = true
		carrying._down_time = 0.2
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


# Absolute plane angles, in degrees. Positive rotation lifts a hanging
# extremity toward +X. Reflect the lead and rear chains together on a turn.
func _pose(dt: float) -> Array[float]:
	var speed := _axis * (RUN if _run else WALK)
	var lean := -12.0 * absf(speed) / RUN
	var upper := 43.0
	var lower := 132.0
	var rear_upper := -5.0
	var rear_lower := 129.0
	var thigh := 34.0
	var shin := -2.0
	var rear_thigh := 3.0
	var rear_shin := -28.0
	if not grounded:
		thigh = 60.0 if pelvis.linear_velocity.y > 0 else 26.0
		shin = -20.0
		rear_thigh = -12.0
		rear_shin = -50.0
		rear_upper = -50.0
		rear_lower = -75.0
	elif absf(speed) > 0.1:
		_stride += dt * (14.0 if _run else 10.0)
		var spread := sin(_stride) * (44.0 if _run else 27.0)
		thigh = 20 + spread
		rear_thigh = 20 - spread
		shin = thigh - 32 - maxf(0, cos(_stride)) * 29
		rear_shin = rear_thigh - 32 - maxf(0, -cos(_stride)) * 29
		upper -= spread
		rear_upper += spread

	if free_pose and action == &"":
		upper = pose_sticks.x
		lower = upper + 12
		rear_upper = pose_sticks.y
		rear_lower = rear_upper - 12

	var aim_angle := rad_to_deg(atan2(_direction.y, absf(_direction.x)))
	var pose := action
	if action != &"":
		var window: Vector3i = WINDOWS[action]
		if frame > window.x + window.y and not (action == &"meditate" and _next_pulse != INF):
			pose = &""
	match pose:
		&"punch", &"heavy_punch", &"grab", &"firefly":
			lean -= 13
			upper = 89 + aim_angle
			lower = 92 + aim_angle
			if action == &"heavy_punch":
				upper += clampf(frame * 7 - 64, -50, 26)
				lower = upper + 10
			if action == &"firefly":
				lean = -70 + aim_angle
				thigh = -60
				shin = -80
		&"kick", &"heavy_kick":
			lean = 19
			thigh = 103 + aim_angle
			shin = 86 + aim_angle if frame > 2 else 12.0
			if action == &"heavy_kick":
				shin += clampf(5 * frame - 36, -35, 24)
		&"guard":
			upper = 65
			lower = 147
			rear_upper = 46
			rear_lower = 137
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
	if (is_instance_valid(carrying) or holding_prop) and action != &"throw":
		upper = 164
		lower = 181
	if is_instance_valid(held_prop) and action != &"throw":
		if held_prop.kind == &"staff":
			upper = 66 + 80 * absf(sin(held_prop.rotation.z))
			lower = 97 + 70 * absf(sin(held_prop.rotation.z))
			var support := _staff_support(upper, lower)
			rear_upper = support.x
			rear_lower = support.y
		else:
			upper = 112
			lower = 149
	if _rise_time > 0.28:
		thigh = 82
		rear_thigh = 65
		shin = 18
		rear_shin = 3
	var lead := [upper, lower, thigh, shin]
	var rear := [rear_upper, rear_lower, rear_thigh, rear_shin]
	var angles: Array[float] = [lean * 0.4, lean, lean * 0.4]
	angles.append_array(rear if facing > 0 else lead)
	angles.append_array(lead if facing > 0 else rear)
	for i in angles.size():
		angles[i] = deg_to_rad(angles[i] * facing)
	return angles


func _balance(dt: float) -> void:
	var velocity := _velocity()
	var angles := _pose(dt)
	var world_gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var gravity := world_gravity
	if _jumping:
		# The first step after the apex straddles the two half-step velocities.
		gravity = DOWN_G
		if is_equal_approx(_flight_time, RISE):
			gravity = (UP_G + DOWN_G) * 0.5
		elif _flight_time < RISE:
			gravity = UP_G
		_flight_time += dt
	var dash := action == &"firefly" and frame > 4 and frame <= 26
	if dash:
		gravity = 0
	var speed := _axis * (RUN if _run else WALK)
	if action == &"meditate" or action == &"slam":
		speed = 0
	var accel := Vector3.RIGHT * (speed - velocity.x) * (14 if grounded else 4)
	if dash:
		accel = (_direction * _dash_speed() - velocity) / dt
	elif grounded or (action == &"meditate" and _next_pulse != INF):
		var target := 0.795
		if action == &"meditate" and _next_pulse != INF:
			target = 0.98
		var error := target + _ground_y - pelvis.global_position.y
		# Brake the upward kip as the feet come back underneath the torso.
		var braking := -100.0 if _rise_time > 0 and not _jumping else 0.0
		accel.y = clampf(gravity + error * 520 - velocity.y * 33, braking, 115)

	# Forward kinematics supplies targets only. Mass-centering the positional
	# drives keeps the flight path independent of the arms and legs. Only
	# external impulses, floor support and steering change total momentum.
	var errors: Array[Vector3] = []
	var mean := Vector3.ZERO
	for i in _parts.size():
		var body := _parts[i]
		var p := _parents[i]
		var goal := pelvis.global_position
		if p >= 0:
			goal = _parts[p].global_position + errors[p]
			goal += (_anchors[i] - _rest[p]).rotated(Vector3.BACK, angles[p])
			goal += (_rest[i] - _anchors[i]).rotated(Vector3.BACK, angles[i])
		errors.append(goal - body.global_position)
		mean += errors[i] * body.mass
	mean /= _mass
	for i in _parts.size():
		var body := _parts[i]
		body.gravity_scale = gravity / world_gravity
		var spring := (errors[i] - mean) * 820 - (body.linear_velocity - velocity) * 41
		var turn := angle_difference(body.rotation.z, angles[i])
		var torque := turn * 1200 - body.angular_velocity.z * 50
		# Restore muscle tension progressively through the curl and kick.
		var tension := 1.0 - 0.78 * clampf((_rise_time - 0.22) / 0.16, 0, 1)
		spring *= tension
		torque *= tension
		body.apply_central_impulse((accel + spring) * body.mass * dt)
		body.apply_torque_impulse(Vector3.BACK * body.inertia.z * torque * dt)
