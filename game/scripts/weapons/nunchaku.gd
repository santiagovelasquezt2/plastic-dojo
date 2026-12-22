class_name NunchakuWeapon
extends WeaponBase
## Two-handle nunchaku built from 2 rigid handles (1:1 mass ratio, CCD enabled) + 1 distance-limit
## constraint + 3 visual metallic chain links. Supports dual-wielding in Free Pose.

const HANDLE_LENGTH: float = 0.34
const HANDLE_RADIUS: float = 0.038
const CHAIN_LENGTH: float = 0.18
const CHAIN_LINKS: int = 3
const HANDLE_B_THROW_SPIN: float = 36.0
const MULTI_HIT_WINDOW_GUARD: float = 0.045
const GLB_PATH: String = "res://assets/models/weapons/nunchaku_handle.glb"

var handle_b: RigidBody3D = null
var _chain_joint: Generic6DOFJoint3D = null
var _chain_visual_root: Node3D = null
var _chain_link_meshes: Array[MeshInstance3D] = []
var _prev_swing_dir: Vector2 = Vector2.ZERO
var _whip_sfx_cooldown: float = 0.0
var _handle_b_approach_speed: float = 0.0
var _handle_b_approach_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	weapon_kind = "nunchaku"
	base_damage = 12.0
	throw_damage = 16.0
	knockback_force = 9.5
	horizontal_knockback_scale = 0.95
	min_vertical_knockback = 4.6
	min_hit_speed = 3.2
	effective_reach = HANDLE_LENGTH * 2.0 + CHAIN_LENGTH
	throw_spin_speed = 30.0
	hit_cooldown_duration = 0.10
	mass = 0.45
	linear_damp = 0.22
	angular_damp = 0.55
	var plastic := PhysicsMaterial.new()
	plastic.friction = 0.30
	plastic.bounce = 0.25
	physics_material_override = plastic
	collision_layer = LAYER_WEAPON_PROP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	_ensure_collider()
	super._ready()
	call_deferred("_setup_second_handle_and_chain")


func _exit_tree() -> void:
	if _chain_joint != null and is_instance_valid(_chain_joint):
		_chain_joint.queue_free()
	if handle_b != null and is_instance_valid(handle_b):
		handle_b.queue_free()
	if _chain_visual_root != null and is_instance_valid(_chain_visual_root):
		_chain_visual_root.queue_free()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := CapsuleShape3D.new()
	shape.radius = HANDLE_RADIUS
	shape.height = HANDLE_LENGTH
	col.shape = shape
	add_child(col)


func _build_visuals() -> void:
	_attach_glb_or_fallback(GLB_PATH, _build_handle_fallback)


func _build_handle_fallback(root: Node3D) -> void:
	var body := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = HANDLE_RADIUS
	mesh.bottom_radius = HANDLE_RADIUS * 0.92
	mesh.height = HANDLE_LENGTH - 0.05
	body.mesh = mesh
	body.material_override = make_glossy_material(Color(0.18, 0.16, 0.18), 0.24)
	root.add_child(body)

	var collar := MeshInstance3D.new()
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = HANDLE_RADIUS * 1.12
	collar_mesh.bottom_radius = HANDLE_RADIUS * 1.12
	collar_mesh.height = 0.05
	collar.mesh = collar_mesh
	collar.position = Vector3(0.0, HANDLE_LENGTH * 0.5 - 0.025, 0.0)
	collar.material_override = make_glossy_material(Color(0.84, 0.86, 0.90), 0.18, 0.9)
	root.add_child(collar)


func _setup_second_handle_and_chain() -> void:
	if not is_inside_tree() or handle_b != null:
		return

	handle_b = RigidBody3D.new()
	handle_b.name = "HandleB"
	handle_b.top_level = true
	handle_b.mass = mass # Exact 1:1 mass ratio (well under 10:1 stability ceiling)
	handle_b.linear_damp = 0.22
	handle_b.angular_damp = 0.48
	handle_b.physics_material_override = physics_material_override
	handle_b.continuous_cd = true
	handle_b.can_sleep = false
	handle_b.contact_monitor = true
	handle_b.max_contacts_reported = 8
	handle_b.axis_lock_linear_z = true
	handle_b.axis_lock_angular_x = true
	handle_b.axis_lock_angular_y = true
	handle_b.collision_layer = LAYER_WEAPON_PROP
	handle_b.collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	handle_b.set_collision_mask_value(2, get_collision_mask_value(2))

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = HANDLE_RADIUS
	shape.height = HANDLE_LENGTH
	col.shape = shape
	handle_b.add_child(col)

	var vis := Node3D.new()
	if ResourceLoader.exists(GLB_PATH):
		var res: Resource = load(GLB_PATH)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				vis.add_child(inst)
	if vis.get_child_count() == 0:
		_build_handle_fallback(vis)
	handle_b.add_child(vis)

	add_child(handle_b)
	handle_b.global_position = Vector3(global_position.x, global_position.y + HANDLE_LENGTH + CHAIN_LENGTH, 0.0)
	add_collision_exception_with(handle_b)
	handle_b.add_collision_exception_with(self)
	handle_b.body_entered.connect(_on_handle_b_body_entered)

	# Single distance-limit joint connecting handle A distal tip to handle B proximal tip at Z = 0.
	_chain_joint = Generic6DOFJoint3D.new()
	_chain_joint.name = "NunchakuChainJoint"
	_chain_joint.top_level = true
	_chain_joint.exclude_nodes_from_collision = true
	add_child(_chain_joint)

	var anchor_pos: Vector3 = Vector3(global_position.x, global_position.y + HANDLE_LENGTH * 0.5 + CHAIN_LENGTH * 0.5, 0.0)
	_chain_joint.global_position = anchor_pos
	_chain_joint.node_a = _chain_joint.get_path_to(self)
	_chain_joint.node_b = _chain_joint.get_path_to(handle_b)

	# Limit X and Y within chain reach; leave Z and angular X/Y unlocked to avoid fighting planar axis_locks.
	_chain_joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	_chain_joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, -CHAIN_LENGTH)
	_chain_joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, CHAIN_LENGTH)
	_chain_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	_chain_joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, -CHAIN_LENGTH)
	_chain_joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, CHAIN_LENGTH)
	_chain_joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
	_chain_joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
	_chain_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
	_chain_joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)

	# Visual chain links (purely cosmetic capsules between the two sockets).
	_chain_visual_root = Node3D.new()
	_chain_visual_root.name = "ChainVisuals"
	_chain_visual_root.top_level = true
	add_child(_chain_visual_root)

	var link_mat: StandardMaterial3D = make_glossy_material(Color(0.78, 0.80, 0.86), 0.2, 0.9)
	_chain_link_meshes.clear()
	for i in range(CHAIN_LINKS):
		var link := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.014
		cap.height = 0.07
		link.mesh = cap
		link.material_override = link_mat
		_chain_visual_root.add_child(link)
		_chain_link_meshes.append(link)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _whip_sfx_cooldown > 0.0:
		_whip_sfx_cooldown = maxf(0.0, _whip_sfx_cooldown - delta)
	if handle_b == null or not is_instance_valid(handle_b):
		return

	if absf(handle_b.global_position.z) > 0.002:
		var p: Vector3 = handle_b.global_position
		p.z = 0.0
		handle_b.global_position = p

	# Soft circular distance tether between handle A tip and handle B tip for crisp chain physics.
	var tip_a: Vector3 = _get_handle_a_tip()
	var tip_b: Vector3 = _get_handle_b_tip()
	var diff: Vector3 = tip_b - tip_a
	diff.z = 0.0
	var dist: float = diff.length()
	if dist > CHAIN_LENGTH and dist > 0.0001:
		var dir: Vector3 = diff / dist
		var stretch: float = dist - CHAIN_LENGTH
		var rel_vel: Vector3 = handle_b.linear_velocity - linear_velocity
		var radial_speed: float = rel_vel.dot(dir)
		var pull_mag: float = clampf(stretch * 145.0 + maxf(0.0, radial_speed) * 14.0, 0.0, 58.0)
		var pull: Vector3 = dir * pull_mag
		handle_b.apply_force(-pull, tip_b - handle_b.global_position)
		apply_force(pull * 0.45, tip_a - global_position)

	_handle_b_approach_velocity = handle_b.linear_velocity
	_handle_b_approach_speed = handle_b.linear_velocity.length() + absf(handle_b.angular_velocity.z) * 0.35
	_update_chain_visuals(tip_a, tip_b)


func _get_handle_a_tip() -> Vector3:
	return to_global(Vector3(0.0, HANDLE_LENGTH * 0.5, 0.0))


func _get_handle_b_tip() -> Vector3:
	if handle_b == null or not is_instance_valid(handle_b):
		return global_position
	return handle_b.to_global(Vector3(0.0, -HANDLE_LENGTH * 0.5, 0.0))


func _update_chain_visuals(tip_a: Vector3, tip_b: Vector3) -> void:
	if _chain_link_meshes.is_empty():
		return
	var span: Vector3 = tip_b - tip_a
	var angle: float = atan2(span.y, span.x) - PI * 0.5 if span.length_squared() > 0.0001 else 0.0
	var count: int = _chain_link_meshes.size()
	for i in range(count):
		var t: float = (float(i) + 0.5) / float(count)
		var mesh_inst: MeshInstance3D = _chain_link_meshes[i]
		mesh_inst.global_position = tip_a.lerp(tip_b, t)
		mesh_inst.rotation = Vector3(0.0, 0.0, angle)


func on_picked_up(fighter: Node, hand_body: RigidBody3D) -> void:
	super.on_picked_up(fighter, hand_body)
	_prev_swing_dir = Vector2.ZERO
	_handle_b_approach_speed = 0.0
	_handle_b_approach_velocity = Vector3.ZERO
	_set_handle_b_fighter_exceptions(fighter, true)


func _set_platform_collision(enabled: bool) -> void:
	super._set_platform_collision(enabled)
	if is_instance_valid(handle_b):
		handle_b.set_collision_mask_value(2, enabled)


func _clear_of_platforms() -> bool:
	return super._clear_of_platforms() and (not is_instance_valid(handle_b) or not _intersects_platform(handle_b))


func on_dropped(release_vel: Vector3) -> void:
	var prev_holder: Node = holder
	super.on_dropped(release_vel)
	_prev_swing_dir = Vector2.ZERO
	if handle_b != null and is_instance_valid(handle_b):
		handle_b.linear_velocity = Vector3(release_vel.x, release_vel.y, 0.0)
		_handle_b_approach_velocity = handle_b.linear_velocity
		_handle_b_approach_speed = handle_b.linear_velocity.length()
	if prev_holder != null:
		_set_handle_b_fighter_exceptions(prev_holder, false)


func on_thrown(thrower: Node, launch_vel: Vector3) -> void:
	var prev_holder: Node = holder if holder != null else thrower
	super.on_thrown(thrower, launch_vel)
	_prev_swing_dir = Vector2.ZERO
	if handle_b != null and is_instance_valid(handle_b):
		var spin_sign: float = signf(launch_vel.x if absf(launch_vel.x) > 0.1 else 1.0)
		var planar_launch := Vector3(launch_vel.x, launch_vel.y, 0.0)
		var whip_scale: float = clampf(planar_launch.length() / 12.0, 0.0, 1.0)
		var perp := Vector3(-planar_launch.y, planar_launch.x, 0.0)
		perp = perp.normalized() if perp.length_squared() > 0.001 else Vector3(0.0, 1.0, 0.0)
		handle_b.linear_velocity = planar_launch + perp * (3.2 * whip_scale * spin_sign)
		handle_b.angular_velocity = Vector3(0.0, 0.0, -HANDLE_B_THROW_SPIN * spin_sign)
		_handle_b_approach_velocity = handle_b.linear_velocity
		_handle_b_approach_speed = handle_b.linear_velocity.length() + absf(handle_b.angular_velocity.z) * 0.35
	if prev_holder != null and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.create_timer(0.18, false, true).timeout.connect(func() -> void:
				if is_instance_valid(self) and is_instance_valid(prev_holder):
					_set_handle_b_fighter_exceptions(prev_holder, false)
			)


func apply_swing_input(right_stick: Vector2, hand_pos: Vector3, facing: float, dt: float) -> void:
	super.apply_swing_input(right_stick, hand_pos, facing, dt)
	if holder == null:
		return
	if right_stick.length() <= 0.18:
		_prev_swing_dir = Vector2.ZERO
		return

	var stick_dir: Vector2 = right_stick.normalized()
	var angular_flick: float = 0.0
	if _prev_swing_dir.length_squared() > 0.01:
		var delta_angle: float = _prev_swing_dir.angle_to(stick_dir)
		angular_flick = clampf(delta_angle / maxf(dt, 0.004), -22.0, 22.0)
	_prev_swing_dir = stick_dir

	# Snappy extra whip torque on handle A for crisp flick arcs.
	var target_angle: float = atan2(stick_dir.y, stick_dir.x) - PI * 0.5
	var angle_err: float = wrapf(target_angle - rotation.z, -PI, PI)
	var snap_torque: float = clampf(angle_err * 20.0 + angular_flick * 1.15, -28.0, 28.0)
	apply_torque(Vector3(0.0, 0.0, snap_torque))

	if handle_b != null and is_instance_valid(handle_b):
		var whip_dir := Vector3(stick_dir.x, stick_dir.y, 0.0)
		var chain_vec: Vector3 = handle_b.global_position - global_position
		chain_vec.z = 0.0
		var tangent := Vector3(-whip_dir.y, whip_dir.x, 0.0)
		if chain_vec.length_squared() > 0.001:
			var chain_dir: Vector3 = chain_vec.normalized()
			tangent = Vector3(-chain_dir.y, chain_dir.x, 0.0)
		var tangential_push: float = clampf(angular_flick * 2.2, -22.0, 22.0)
		handle_b.apply_central_force(whip_dir * 24.0 + tangent * tangential_push)
		handle_b.apply_torque(Vector3(0.0, 0.0, clampf(angular_flick * 1.35 + angle_err * 8.0, -16.0, 16.0)))

	if absf(angular_flick) > 8.5 and _whip_sfx_cooldown <= 0.0:
		_whip_sfx_cooldown = 0.26
		_emit_sfx_with_fighter("whoosh", global_position, holder)


func _on_body_entered(body: Node) -> void:
	if body == null or body == handle_b:
		return
	var speed: float = _compute_impact_speed()
	if speed < min_hit_speed:
		if is_thrown and (body is StaticBody3D):
			is_thrown = false
		return
	var victim: Node = _resolve_fighter_owner(body)
	var attacker: Node = last_thrower if is_thrown else holder
	if victim != null and victim != attacker:
		if _try_register_multi_hit(victim, attacker, "a", global_position, speed):
			if is_thrown:
				is_thrown = false
		return
	super._on_body_entered(body)


func _on_handle_b_body_entered(body: Node) -> void:
	if body == null or body == self or handle_b == null:
		return
	var live_speed: float = handle_b.linear_velocity.length() + absf(handle_b.angular_velocity.z) * 0.35
	var speed: float = maxf(live_speed, _handle_b_approach_speed)
	if speed < min_hit_speed:
		return
	var victim: Node = _resolve_fighter_owner(body)
	var attacker: Node = last_thrower if is_thrown else holder
	if victim != null and victim != attacker:
		_try_register_multi_hit(victim, attacker, "b", handle_b.global_position, speed)
	elif body is WeaponBase and body != self:
		var prop := body as WeaponBase
		var impact_vel: Vector3 = _handle_b_approach_velocity if _handle_b_approach_velocity.length_squared() > handle_b.linear_velocity.length_squared() else handle_b.linear_velocity
		prop.receive_weapon_hit(base_damage, impact_vel * 0.5, attacker)
		_emit_sfx_with_fighter("plastic_clack", handle_b.global_position, attacker)


func _try_register_multi_hit(victim: Node, attacker: Node, handle_tag: String, hit_pos: Vector3, speed: float) -> bool:
	if not is_thrown and regrab_lock_timer > 0.0 and victim == _regrab_locked_fighter:
		return false
	var vid: String = str(victim.get_instance_id())
	var handle_key: String = handle_tag + ":" + vid
	var any_key: String = "any:" + vid
	if _hit_cooldowns.has(handle_key) or _hit_cooldowns.has(any_key):
		return false
	_hit_cooldowns[handle_key] = hit_cooldown_duration
	_hit_cooldowns[any_key] = MULTI_HIT_WINDOW_GUARD
	var victim_pos: Vector3 = victim.call("get_focus_position") as Vector3 if victim.has_method("get_focus_position") else (victim as Node3D).global_position
	var dmg: float = throw_damage if is_thrown else base_damage
	var kb: Vector3 = compute_hit_knockback(victim_pos, speed, hit_pos)
	if victim.has_method("receive_hit"):
		victim.call("receive_hit", dmg, kb, attacker, is_thrown or speed > 9.5, "nunchaku")
	_emit_sfx_with_fighter("plastic_clack", hit_pos, attacker)
	return true


func _set_handle_b_fighter_exceptions(fighter: Node, enabled: bool) -> void:
	if handle_b == null or not is_instance_valid(handle_b):
		return
	if fighter == null or not fighter.has_method("get_ragdoll_bodies"):
		return
	var bodies: Variant = fighter.call("get_ragdoll_bodies")
	if not (bodies is Array):
		return
	for b in bodies:
		if b is PhysicsBody3D and is_instance_valid(b):
			if enabled:
				handle_b.add_collision_exception_with(b)
			else:
				handle_b.remove_collision_exception_with(b)
