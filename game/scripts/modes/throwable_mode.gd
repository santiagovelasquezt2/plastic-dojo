extends "res://scripts/modes/mode_base.gd"
## GR-1: the objective prop (fish or dodgeball) remains a dynamic planar Jolt
## body while carried, attached to the carrier's sternum chest-cradle via a
## compliant Generic6DOFJoint3D linear spring (no freeze, no position teleport).
## The fighter's throw window controls the release tick.

const CRADLE_STIFFNESS := 280.0
const CRADLE_DAMPING := 22.0
const CRADLE_BREAK_DIST := 1.35
const HELD_ANG_DAMP := 4.0

var prop: RigidBody3D
var grip: Generic6DOFJoint3D
var origin := Vector3(0, 1.1, 0)
var carrier := -1
var thrower := -1
var previous: Vector3
var _held_fighter: Fighter
var _saved_ang_damp := 0.0
var _saved_ang_damp_mode: RigidBody3D.DampMode = RigidBody3D.DAMP_MODE_COMBINE
var _grace_timer := 0.0
var _excluded_fighter: Fighter
var _init_facing := 1


func cradle_position(fighter: Fighter) -> Vector3:
	return fighter.bodies.Torso.global_position + Vector3(0.28 * fighter.facing, -0.04, 0.0)


func _cradle_equilibrium(fighter: Fighter) -> Vector3:
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity")) * prop.gravity_scale
	var sag := prop.mass * gravity / CRADLE_STIFFNESS
	# Joint was bound at cradle_position(fighter) for _init_facing, so offset is
	# relative to that initial anchor (0 when facing is unchanged, swings smoothly
	# across the chest on facing flip, and sweeps forward to the hand during a throw cast).
	var target_world := cradle_position(fighter)
	if fighter.action == &"throw":
		var cast := smoothstep(0.0, 8.0, fighter.frame)
		target_world = target_world.lerp(fighter.hand_position(), cast)
	var base_world := fighter.bodies.Torso.global_position + Vector3(0.28 * _init_facing, -0.04, 0.0)
	var world_off := target_world - base_world + Vector3.UP * sag
	return fighter.bodies.Torso.global_basis.inverse() * world_off


func _exclude_carrier(fighter: Fighter, exclude: bool) -> void:
	if not is_instance_valid(fighter) or not is_instance_valid(prop):
		return
	for limb in fighter.bodies.values():
		if is_instance_valid(limb):
			if exclude:
				prop.add_collision_exception_with(limb)
			else:
				prop.remove_collision_exception_with(limb)


func _detach_grip() -> void:
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.node_b = NodePath()
		grip.queue_free()
	grip = null
	if is_instance_valid(prop):
		prop.angular_damp_mode = _saved_ang_damp_mode
		prop.angular_damp = _saved_ang_damp


func respawn() -> void:
	super()
	for i in fighters.size():
		if not fighters[i].prop_thrown.is_connected(_throw.bind(i)):
			fighters[i].prop_thrown.connect(_throw.bind(i))
	reset_prop()


func reset_prop() -> void:
	_detach_grip()
	if is_instance_valid(_excluded_fighter):
		_exclude_carrier(_excluded_fighter, false)
		_excluded_fighter = null
	_grace_timer = 0.0
	if carrier >= 0 and carrier < fighters.size():
		fighters[carrier].holding_prop = false
	carrier = -1
	_held_fighter = null
	thrower = -1
	prop.freeze = false
	prop.global_position = origin
	prop.rotation = Vector3.ZERO
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.reset_physics_interpolation()
	previous = origin


func handle_input(i: int, move: StringName, _aim: Vector2) -> bool:
	if move != &"grab":
		return false
	var fighter := fighters[i]
	if carrier == i:
		drop(i)
		return true
	if carrier >= 0 or fighter.health <= 0 or fighter.knocked_down or fighter.held_by \
			or fighter.held_prop or fighter.carrying or fighter.grip or fighter.action != &"" or is_armed():
		return false
	if fighter.pelvis.global_position.distance_to(prop.global_position) > 1.25:
		return false
	if is_instance_valid(_excluded_fighter):
		_exclude_carrier(_excluded_fighter, false)
	carrier = i
	_held_fighter = fighter
	_excluded_fighter = fighter
	_grace_timer = 0.0
	thrower = -1
	fighter.holding_prop = true
	prop.freeze = false
	prop.sleeping = false
	_saved_ang_damp_mode = prop.angular_damp_mode
	_saved_ang_damp = prop.angular_damp
	prop.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	prop.angular_damp = HELD_ANG_DAMP
	_exclude_carrier(fighter, true)
	prop.global_position = cradle_position(fighter)
	prop.linear_velocity = fighter.bodies.Torso.linear_velocity
	prop.angular_velocity = Vector3.ZERO
	prop.reset_physics_interpolation()
	# Bind a dynamic chest-cradle spring joint between Torso and the prop so
	# carrying transfers bob/inertia cleanly without freezing or teleporting.
	_init_facing = fighter.facing
	var anchor := cradle_position(fighter)
	var torso: RigidBody3D = fighter.bodies.Torso
	grip = Generic6DOFJoint3D.new()
	grip.position = anchor
	fighter.get_parent().add_child(grip)
	grip.global_position = anchor
	grip.node_a = grip.get_path_to(torso)
	grip.node_b = grip.get_path_to(prop)
	var eq := _cradle_equilibrium(fighter)
	for ax in ["x", "y"]:
		grip.set("linear_limit_" + ax + "/enabled", false)
		grip.set("linear_spring_" + ax + "/enabled", true)
		grip.set("linear_spring_" + ax + "/stiffness", CRADLE_STIFFNESS)
		grip.set("linear_spring_" + ax + "/damping", CRADLE_DAMPING)
		grip.set("linear_spring_" + ax + "/equilibrium_point", eq.x if ax == "x" else eq.y)
	grip.set("linear_limit_z/enabled", true)
	grip.set("linear_limit_z/lower_distance", 0.0)
	grip.set("linear_limit_z/upper_distance", 0.0)
	fighter.combat_cue.emit(&"grab", prop.global_position)
	return true


func drop(i: int) -> void:
	_release(fighters[i].pelvis.linear_velocity, -1)


func is_armed() -> bool:
	return false


func _throw(aim: Vector3, i: int) -> void:
	if carrier == i:
		var vel := launch_velocity(aim, fighters[i].facing)
		if prop is WeaponProp and prop.kind != &"" and is_equal_approx(vel.length(), 15.0):
			vel = vel.normalized() * prop.throw_speed
		fighters[i].audio_cue.emit(&"throw_release", prop.global_position)
		_release(vel, i)
		if prop is WeaponProp and WeaponProp.SPIN.has(prop.kind):
			prop.angular_velocity.z = signf(vel.x) * WeaponProp.SPIN[prop.kind]


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	return (Vector3(facing, 0.65, 0).normalized() if aim == Vector3.ZERO else aim) * 15.0


func _release(velocity: Vector3, index: int) -> void:
	_detach_grip()
	if carrier >= 0 and carrier < fighters.size():
		fighters[carrier].holding_prop = false
	carrier = -1
	_held_fighter = null
	_grace_timer = 0.18
	thrower = index
	previous = prop.global_position
	prop.freeze = false
	prop.linear_velocity = velocity
	prop.angular_velocity = Vector3.FORWARD * velocity.x


func play(dt: float) -> void:
	if _grace_timer > 0.0:
		_grace_timer -= dt
		if _grace_timer <= 0.0 and is_instance_valid(_excluded_fighter):
			_exclude_carrier(_excluded_fighter, false)
			_excluded_fighter = null
	if carrier >= 0:
		var fighter := fighters[carrier]
		var broken := not is_instance_valid(grip) \
				or prop.global_position.distance_to(cradle_position(fighter)) > CRADLE_BREAK_DIST
		if fighter.in_hitstun() or fighter.knocked_down or fighter.health <= 0 or fighter.held_by or broken:
			_release(fighter.pelvis.linear_velocity, -1)
		else:
			var eq := _cradle_equilibrium(fighter)
			grip.set("linear_spring_x/equilibrium_point", eq.x)
			grip.set("linear_spring_y/equilibrium_point", eq.y)
			if not prop.lock_rotation:
				var turn := angle_difference(prop.rotation.z, 0.0)
				prop.apply_torque_impulse(Vector3.BACK * prop.inertia.z * clampf(turn * 24.0 - prop.angular_velocity.z * 6.0, -40.0, 40.0) * dt)
	elif prop.global_position.y < -2 * H or absf(prop.global_position.x) > 9 * H:
		reset_prop()
	elif thrower >= 0:
		in_flight(dt)
	previous = prop.global_position


func in_flight(_dt: float) -> void:
	pass
