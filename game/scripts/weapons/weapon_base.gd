class_name WeaponBase
extends RigidBody3D
## Base class for grabbable, swingable, and throwable 2.5D props, weapons, containers, and pickups.

signal sfx_event(event_name: String, world_pos: Vector3)

const LAYER_WORLD: int = 1
const LAYER_ONEWAY: int = 2
const LAYER_FIGHTER_BODY: int = 4
const LAYER_WEAPON_PROP: int = 16
const LAYER_PICKUP: int = 32
const LAYER_PROJECTILE: int = 64

@export var weapon_kind: String = "weapon"
@export var base_damage: float = 12.0
@export var throw_damage: float = 16.0
@export var knockback_force: float = 10.0
@export var horizontal_knockback_scale: float = 1.0
@export var min_vertical_knockback: float = 4.5
@export var min_hit_speed: float = 4.5
@export var effective_reach: float = 0.50
@export var throw_spin_speed: float = 14.0
@export var hit_cooldown_duration: float = 0.22
@export var grip_offset: Vector3 = Vector3.ZERO
@export var can_swing: bool = true
@export var can_throw: bool = true
@export var regrab_lock_duration: float = 0.30

var holder: Node = null
var last_thrower: Node = null
var is_thrown: bool = false
var regrab_lock_timer: float = 0.0
var _regrab_locked_fighter: Node = null
var _hit_cooldowns: Dictionary = {}
var _visual_root: Node3D = null
var _age: float = 0.0
var _approach_linear_velocity: Vector3 = Vector3.ZERO
var _approach_angular_speed: float = 0.0
var _approach_speed: float = 0.0


func _ready() -> void:
	_enforce_planar_lock()
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true
	can_sleep = false
	add_to_group("weapons")
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_build_visuals()


func _physics_process(delta: float) -> void:
	_age += delta
	# A released prop can still straddle a platform. Arming the mask inside
	# the slab lets the solver eject the prop upward through the carrier.
	if holder == null and not get_collision_mask_value(2) and _clear_of_platforms():
		_set_platform_collision(true)
	if regrab_lock_timer > 0.0:
		regrab_lock_timer = maxf(0.0, regrab_lock_timer - delta)
		if regrab_lock_timer <= 0.0:
			_regrab_locked_fighter = null

	if not _hit_cooldowns.is_empty():
		var expired: Array = []
		for key in _hit_cooldowns.keys():
			var next_t: float = (_hit_cooldowns[key] as float) - delta
			if next_t <= 0.0:
				expired.append(key)
			else:
				_hit_cooldowns[key] = next_t
		for key in expired:
			_hit_cooldowns.erase(key)

	# Keep strictly on Z = 0 plane.
	if absf(global_position.z) > 0.002:
		var pos := global_position
		pos.z = 0.0
		global_position = pos

	# Clean up props that fall past the kill plane.
	if holder == null and (global_position.y < -9.0 or global_position.x < -20.0):
		queue_free()

	# Jolt reports body_entered after resolving impact impulses; remember pre-impact motion.
	_approach_linear_velocity = linear_velocity
	_approach_angular_speed = absf(angular_velocity.z)
	_approach_speed = linear_velocity.length() + _approach_angular_speed * _angular_hit_radius()


func _angular_hit_radius() -> float:
	return 0.45


func _compute_impact_speed() -> float:
	var live_speed: float = linear_velocity.length() + absf(angular_velocity.z) * _angular_hit_radius()
	return maxf(live_speed, _approach_speed)


func compute_hit_knockback(target_pos: Vector3, _impact_speed: float, origin_pos: Vector3 = global_position) -> Vector3:
	var dir: Vector3 = target_pos - origin_pos
	dir.z = 0.0
	if dir.length_squared() < 0.001:
		dir = Vector3(1.0, 0.3, 0.0)
	else:
		dir = dir.normalized()
	return Vector3(
		dir.x * knockback_force * horizontal_knockback_scale,
		maxf(dir.y * knockback_force, min_vertical_knockback),
		0.0
	)


func _should_cause_knockdown(damage: float, _impact_speed: float) -> bool:
	return is_thrown or damage >= 14.0


func _enforce_planar_lock() -> void:
	axis_lock_linear_z = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true


func _build_visuals() -> void:
	pass


func can_be_grabbed_by(fighter: Node) -> bool:
	if fighter == null or holder != null or is_queued_for_deletion():
		return false
	if regrab_lock_timer > 0.0 and fighter == _regrab_locked_fighter:
		return false
	return true


func on_picked_up(fighter: Node, _hand_body: RigidBody3D) -> void:
	holder = fighter
	last_thrower = fighter
	is_thrown = false
	regrab_lock_timer = 0.0
	_regrab_locked_fighter = null
	_approach_linear_velocity = Vector3.ZERO
	_approach_angular_speed = 0.0
	_approach_speed = 0.0
	# Let the carrier's feet decide which platforms support the pair. A
	# separate one-way collision can leave a weapon pinned above the hand.
	_set_platform_collision(false)
	_set_fighter_collision_exceptions(fighter, true)
	_emit_sfx_with_fighter("grab", global_position, fighter)


func on_dropped(release_vel: Vector3) -> void:
	var prev_holder: Node = holder
	holder = null
	last_thrower = null
	is_thrown = false
	regrab_lock_timer = regrab_lock_duration
	_regrab_locked_fighter = prev_holder
	linear_velocity = Vector3(release_vel.x, release_vel.y, 0.0)
	_approach_linear_velocity = linear_velocity
	_approach_angular_speed = absf(angular_velocity.z)
	_approach_speed = linear_velocity.length()
	if prev_holder != null:
		_set_fighter_collision_exceptions(prev_holder, false)


func on_thrown(thrower: Node, launch_vel: Vector3) -> void:
	var prev_holder: Node = holder if holder != null else thrower
	holder = null
	last_thrower = thrower
	is_thrown = true
	regrab_lock_timer = regrab_lock_duration
	_regrab_locked_fighter = prev_holder
	linear_velocity = Vector3(launch_vel.x, launch_vel.y, 0.0)
	var spin_sign: float = signf(launch_vel.x if absf(launch_vel.x) > 0.1 else 1.0)
	angular_velocity = Vector3(0.0, 0.0, -throw_spin_speed * spin_sign)
	_approach_linear_velocity = linear_velocity
	_approach_angular_speed = absf(angular_velocity.z)
	_approach_speed = linear_velocity.length() + _approach_angular_speed * _angular_hit_radius()
	if prev_holder != null:
		# Brief grace so thrown weapon exits thrower's body cleanly.
		_schedule_clear_thrower_exceptions(prev_holder)
	_emit_sfx_with_fighter("whoosh", global_position, thrower)


func apply_swing_input(right_stick: Vector2, hand_pos: Vector3, _facing: float, _dt: float) -> void:
	if holder == null:
		return
	var target_pos := Vector3(hand_pos.x + grip_offset.x, hand_pos.y + grip_offset.y, 0.0)
	var pos_err: Vector3 = target_pos - global_position
	var pull_force: Vector3 = pos_err * (mass * 240.0) - linear_velocity * (mass * 18.0)
	var max_pull: float = mass * 500.0
	if pull_force.length() > max_pull:
		pull_force = pull_force.normalized() * max_pull
	apply_central_force(Vector3(pull_force.x, pull_force.y, 0.0))

	if can_swing and right_stick.length() > 0.18:
		var target_angle: float = atan2(right_stick.y, right_stick.x) - PI * 0.5
		var angle_err: float = wrapf(target_angle - rotation.z, -PI, PI)
		var torque_z: float = clampf(angle_err * 32.0 - angular_velocity.z * 3.2, -45.0, 45.0)
		apply_torque(Vector3(0.0, 0.0, torque_z))


func use_primary_action(_fighter: Node, _aim_dir: Vector2) -> bool:
	# Override in ranged weapons (e.g. Shuriken) to fire instead of throwing the whole stack.
	return false


func receive_weapon_hit(_damage: float, _impulse: Vector3, _attacker: Node) -> void:
	# Override in breakable containers.
	pass


func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	var speed: float = _compute_impact_speed()
	if speed < min_hit_speed:
		if is_thrown and (body is StaticBody3D):
			is_thrown = false
		return

	var victim: Node = _resolve_fighter_owner(body)
	var attacker: Node = last_thrower if is_thrown else holder

	if victim != null and victim != attacker:
		if not is_thrown and regrab_lock_timer > 0.0 and victim == _regrab_locked_fighter:
			return
		var key: int = victim.get_instance_id()
		if _hit_cooldowns.has(key):
			return
		_hit_cooldowns[key] = hit_cooldown_duration
		var dmg: float = throw_damage if is_thrown else base_damage
		var victim_pos: Vector3 = victim.call("get_focus_position") as Vector3 if victim.has_method("get_focus_position") else (victim as Node3D).global_position
		var kb: Vector3 = compute_hit_knockback(victim_pos, speed, global_position)
		if victim.has_method("receive_hit"):
			victim.call("receive_hit", dmg, kb, attacker, _should_cause_knockdown(dmg, speed), weapon_kind)
		_emit_sfx_with_fighter("plastic_clack", global_position, attacker)
		if is_thrown:
			is_thrown = false
	elif body is WeaponBase and body != self:
		var other_prop := body as WeaponBase
		if other_prop.has_method("receive_weapon_hit"):
			var impact_vel: Vector3 = _approach_linear_velocity if _approach_linear_velocity.length_squared() > linear_velocity.length_squared() else linear_velocity
			other_prop.receive_weapon_hit(base_damage, impact_vel * 0.5, attacker)
		_emit_sfx_with_fighter("plastic_clack", global_position, attacker)
	elif body is StaticBody3D:
		if is_thrown and speed >= 6.0:
			_emit_sfx_with_fighter("plastic_clack", global_position, attacker)
			is_thrown = false


func _resolve_fighter_owner(body: Node) -> Node:
	if body == null:
		return null
	if body.has_meta("fighter"):
		var f: Variant = body.get_meta("fighter")
		if f is Node and is_instance_valid(f):
			return f as Node
	if body.has_method("receive_hit"):
		return body
	var p: Node = body.get_parent()
	while p != null:
		if p.has_method("receive_hit"):
			return p
		p = p.get_parent()
	return null


func _set_platform_collision(enabled: bool) -> void:
	set_collision_mask_value(2, enabled)


func _clear_of_platforms() -> bool:
	return not _intersects_platform(self)


func _intersects_platform(body: RigidBody3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = LAYER_ONEWAY
	for collider in body.get_children():
		if collider is CollisionShape3D and not collider.disabled and collider.shape != null:
			query.shape = collider.shape
			query.transform = collider.global_transform
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				return true
	return false


func _set_fighter_collision_exceptions(fighter: Node, enabled: bool) -> void:
	if fighter == null or not fighter.has_method("get_ragdoll_bodies"):
		return
	var bodies: Variant = fighter.call("get_ragdoll_bodies")
	if not (bodies is Array):
		return
	for b in bodies:
		if b is PhysicsBody3D and is_instance_valid(b):
			if enabled:
				add_collision_exception_with(b)
			else:
				remove_collision_exception_with(b)


func _schedule_clear_thrower_exceptions(thrower: Node) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var timer: SceneTreeTimer = tree.create_timer(0.18, false, true)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(thrower):
			_set_fighter_collision_exceptions(thrower, false)
	)


func _attach_glb_or_fallback(glb_path: String, fallback_builder: Callable) -> Node3D:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if ResourceLoader.exists(glb_path):
		var res: Resource = load(glb_path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				_visual_root.add_child(inst)
				return _visual_root

	if fallback_builder.is_valid():
		fallback_builder.call(_visual_root)
	return _visual_root


func _emit_sfx_with_fighter(event_name: String, world_pos: Vector3, fighter: Node = null) -> void:
	if sfx_event.has_connections():
		sfx_event.emit(event_name, world_pos)
		return
	var target: Node = fighter if (fighter != null and is_instance_valid(fighter)) else (holder if (holder != null and is_instance_valid(holder)) else last_thrower)
	if target != null and is_instance_valid(target) and target.has_signal("sfx_event"):
		target.emit_signal("sfx_event", event_name, world_pos)


static func make_glossy_material(color: Color, roughness: float = 0.24, metallic: float = 0.0, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.85
	mat.clearcoat_roughness = 0.12
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat
