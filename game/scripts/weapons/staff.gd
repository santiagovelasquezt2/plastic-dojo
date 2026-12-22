class_name StaffWeapon
extends WeaponBase
## 1.70 m lacquered wooden martial-arts staff: 360-degree right-stick swing & throwable.

const STAFF_LENGTH: float = 1.70
const STAFF_RADIUS: float = 0.045
const HEAVY_SWING_SPEED: float = 8.5
const HEAVY_SWING_ANGULAR_SPEED: float = 4.8
const HEAVY_SWING_HORIZONTAL_MULT: float = 1.40
const HELD_LINEAR_DAMP: float = 0.40
const HELD_ANGULAR_DAMP: float = 1.55
const LOOSE_LINEAR_DAMP: float = 0.24
const LOOSE_ANGULAR_DAMP: float = 1.05
const GLB_PATH: String = "res://assets/models/weapons/staff.glb"

var _clatter_active: bool = false
var _clatter_count: int = 0
var _clatter_sfx_cooldown: float = 0.0
var _sweep_sfx_cooldown: float = 0.0
var _roll_direction: float = 1.0


func _ready() -> void:
	weapon_kind = "staff"
	base_damage = 14.0
	throw_damage = 19.0
	knockback_force = 16.5
	horizontal_knockback_scale = 1.15
	min_vertical_knockback = 4.4
	min_hit_speed = 3.8
	effective_reach = STAFF_LENGTH
	throw_spin_speed = 11.0
	hit_cooldown_duration = 0.24
	mass = 1.4
	linear_damp = LOOSE_LINEAR_DAMP
	angular_damp = LOOSE_ANGULAR_DAMP
	var lacquer := PhysicsMaterial.new()
	lacquer.friction = 0.22
	lacquer.bounce = 0.24
	physics_material_override = lacquer
	collision_layer = LAYER_WEAPON_PROP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	_ensure_collider()
	super._ready()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := CapsuleShape3D.new()
	shape.radius = STAFF_RADIUS
	shape.height = STAFF_LENGTH
	col.shape = shape
	add_child(col)


func _build_visuals() -> void:
	_attach_glb_or_fallback(GLB_PATH, _build_fallback_mesh)


func _build_fallback_mesh(root: Node3D) -> void:
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = STAFF_RADIUS
	shaft_mesh.bottom_radius = STAFF_RADIUS
	shaft_mesh.height = STAFF_LENGTH - 0.12
	shaft.mesh = shaft_mesh
	shaft.material_override = make_glossy_material(Color(0.72, 0.14, 0.10), 0.22)
	root.add_child(shaft)

	var brass_mat: StandardMaterial3D = make_glossy_material(Color(0.88, 0.72, 0.28), 0.18, 0.85)
	for side in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = STAFF_RADIUS * 1.08
		cap_mesh.bottom_radius = STAFF_RADIUS * 1.08
		cap_mesh.height = 0.08
		cap.mesh = cap_mesh
		cap.position = Vector3(0.0, side * (STAFF_LENGTH * 0.5 - 0.04), 0.0)
		cap.material_override = brass_mat
		root.add_child(cap)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _clatter_sfx_cooldown > 0.0:
		_clatter_sfx_cooldown = maxf(0.0, _clatter_sfx_cooldown - delta)
	if _sweep_sfx_cooldown > 0.0:
		_sweep_sfx_cooldown = maxf(0.0, _sweep_sfx_cooldown - delta)


func _angular_hit_radius() -> float:
	return STAFF_LENGTH * 0.5


func is_heavy_swing(impact_speed: float) -> bool:
	if is_thrown:
		return false
	return impact_speed >= HEAVY_SWING_SPEED or absf(angular_velocity.z) >= HEAVY_SWING_ANGULAR_SPEED or _approach_angular_speed >= HEAVY_SWING_ANGULAR_SPEED


func compute_hit_knockback(target_pos: Vector3, impact_speed: float, origin_pos: Vector3 = global_position) -> Vector3:
	var dir: Vector3 = target_pos - origin_pos
	dir.z = 0.0
	if dir.length_squared() < 0.001:
		var vel_x: float = linear_velocity.x if absf(linear_velocity.x) > 0.1 else _approach_linear_velocity.x
		dir = Vector3(signf(vel_x) if absf(vel_x) > 0.1 else 1.0, 0.25, 0.0)
	else:
		dir = dir.normalized()
	var heavy: bool = is_heavy_swing(impact_speed)
	var horiz_sign: float = signf(dir.x) if absf(dir.x) > 0.08 else (signf(linear_velocity.x) if absf(linear_velocity.x) > 0.1 else 1.0)
	var horiz_mag: float = knockback_force * (HEAVY_SWING_HORIZONTAL_MULT if heavy else horizontal_knockback_scale)
	var horiz_component: float = horiz_sign * maxf(absf(dir.x), 0.85 if heavy else 0.65) * horiz_mag
	var vert_component: float = maxf(dir.y * knockback_force * (0.55 if heavy else 0.75), min_vertical_knockback)
	return Vector3(horiz_component, vert_component, 0.0)


func _should_cause_knockdown(damage: float, impact_speed: float) -> bool:
	return is_heavy_swing(impact_speed) or super._should_cause_knockdown(damage, impact_speed)


func on_picked_up(fighter: Node, hand_body: RigidBody3D) -> void:
	super.on_picked_up(fighter, hand_body)
	linear_damp = HELD_LINEAR_DAMP
	angular_damp = HELD_ANGULAR_DAMP
	_clatter_active = false
	_clatter_count = 0


func on_dropped(release_vel: Vector3) -> void:
	super.on_dropped(release_vel)
	linear_damp = LOOSE_LINEAR_DAMP
	angular_damp = LOOSE_ANGULAR_DAMP
	_clatter_active = true
	_clatter_count = 0
	var tilt_x: float = sin(rotation.z)
	if absf(release_vel.x) > 0.25:
		_roll_direction = signf(release_vel.x)
	elif absf(tilt_x) > 0.15:
		_roll_direction = signf(tilt_x)
	else:
		_roll_direction = 1.0
	# Let the dropped staff tumble naturally and clatter/roll once it hits the deck.
	angular_velocity.z = clampf(angular_velocity.z - _roll_direction * 1.8, -6.0, 6.0)
	_approach_linear_velocity = linear_velocity
	_approach_angular_speed = 0.0
	_approach_speed = linear_velocity.length()


func on_thrown(thrower: Node, launch_vel: Vector3) -> void:
	super.on_thrown(thrower, launch_vel)
	linear_damp = LOOSE_LINEAR_DAMP
	angular_damp = LOOSE_ANGULAR_DAMP
	_clatter_active = false
	_clatter_count = 0


func apply_swing_input(right_stick: Vector2, hand_pos: Vector3, facing: float, dt: float) -> void:
	super.apply_swing_input(right_stick, hand_pos, facing, dt)
	if holder == null:
		return
	if right_stick.length() > 0.20:
		# Extra brisk leverage for sweeping/lifting foes with the long pole.
		var target_angle: float = atan2(right_stick.y, right_stick.x) - PI * 0.5
		var angle_err: float = wrapf(target_angle - rotation.z, -PI, PI)
		var extra_torque: float = clampf(angle_err * 32.0 - angular_velocity.z * 2.2, -42.0, 42.0)
		apply_torque(Vector3(0.0, 0.0, extra_torque))
		if absf(angular_velocity.z) > 6.5 and _sweep_sfx_cooldown <= 0.0:
			_sweep_sfx_cooldown = 0.32
			_emit_sfx_with_fighter("whoosh", global_position, holder)


func _on_body_entered(body: Node) -> void:
	var pre_speed: float = _compute_impact_speed()
	var was_thrown: bool = is_thrown
	super._on_body_entered(body)
	if body is StaticBody3D and holder == null:
		if not was_thrown and pre_speed >= 1.4 and _clatter_sfx_cooldown <= 0.0 and _clatter_count < 4:
			_clatter_sfx_cooldown = 0.14
			_clatter_count += 1
			_emit_sfx_with_fighter("plastic_clack", global_position)
			if _clatter_active and _clatter_count <= 2:
				var roll_dir: float = signf(linear_velocity.x) if absf(linear_velocity.x) > 0.2 else _roll_direction
				apply_central_impulse(Vector3(roll_dir * 0.95 * mass, 0.0, 0.0))
