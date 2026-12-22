class_name ChiBall
extends RigidBody3D
## Energy / Lightning Ball (Lv.1-5): grows in scale, glow, damage (12..48), and blast radius (0.8..2.6 m).
## Catchable and stealable mid-flight with Grab (U / R1 / RB) at zero Chi cost!

signal sfx_event(event_name: String, world_pos: Vector3)
signal detonated(ball: Node, pos: Vector3, level: int)

const LAYER_WORLD: int = 1
const LAYER_ONEWAY: int = 2
const LAYER_FIGHTER_BODY: int = 4
const LAYER_WEAPON_PROP: int = 16
const LAYER_PROJECTILE: int = 64

enum BallState {
	CHARGING,
	THROWN,
	DETONATED,
}

var ball_state: BallState = BallState.CHARGING
var level: int = 1
var owner_fighter: Node = null

var _flight_time: float = 0.0
var _pulse_time: float = 0.0
var _core_mesh: MeshInstance3D = null
var _shell_mesh: MeshInstance3D = null
var _light: OmniLight3D = null
var _collider: CollisionShape3D = null


func _ready() -> void:
	axis_lock_linear_z = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	gravity_scale = 0.06
	linear_damp = 0.05
	add_to_group("chi_balls")
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_build_nodes()
	set_level(level)
	_apply_state_physics()


func _build_nodes() -> void:
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collider == null:
		_collider = CollisionShape3D.new()
		_collider.name = "CollisionShape3D"
		var shape := SphereShape3D.new()
		shape.radius = 0.24
		_collider.shape = shape
		add_child(_collider)

	_core_mesh = MeshInstance3D.new()
	_core_mesh.name = "CoreMesh"
	var core_sphere := SphereMesh.new()
	core_sphere.radius = 0.16
	core_sphere.height = 0.32
	_core_mesh.mesh = core_sphere
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.92, 0.97, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.75, 0.93, 1.0)
	core_mat.emission_energy_multiplier = 4.0
	core_mat.roughness = 0.08
	_core_mesh.material_override = core_mat
	add_child(_core_mesh)

	_shell_mesh = MeshInstance3D.new()
	_shell_mesh.name = "ShellMesh"
	var shell_sphere := SphereMesh.new()
	shell_sphere.radius = 0.24
	shell_sphere.height = 0.48
	_shell_mesh.mesh = shell_sphere
	var shell_mat := StandardMaterial3D.new()
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.albedo_color = Color(0.28, 0.76, 1.0, 0.42)
	shell_mat.emission_enabled = true
	shell_mat.emission = Color(0.22, 0.68, 1.0)
	shell_mat.emission_energy_multiplier = 2.6
	shell_mat.roughness = 0.1
	shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shell_mesh.material_override = shell_mat
	add_child(_shell_mesh)

	_light = OmniLight3D.new()
	_light.name = "ChiLight"
	_light.light_color = Color(0.45, 0.85, 1.0)
	_light.light_energy = 2.5
	_light.omni_range = 3.5
	add_child(_light)


func get_damage() -> float:
	# Lv.1 = 12, Lv.2 = 21, Lv.3 = 30, Lv.4 = 39, Lv.5 = 48
	return lerpf(12.0, 48.0, float(clampi(level, 1, 5) - 1) / 4.0)


func get_blast_radius() -> float:
	# Lv.1 = 0.8 m .. Lv.5 = 2.6 m
	return lerpf(0.8, 2.6, float(clampi(level, 1, 5) - 1) / 4.0)


func get_launch_force() -> float:
	return lerpf(11.0, 25.0, float(clampi(level, 1, 5) - 1) / 4.0)


func set_level(new_level: int) -> void:
	level = clampi(new_level, 1, 5)
	var s: float = 0.80 + 0.28 * float(level - 1)
	if _core_mesh != null:
		_core_mesh.scale = Vector3.ONE * s
	if _shell_mesh != null:
		_shell_mesh.scale = Vector3.ONE * (s * 1.15)
	if _collider != null and _collider.shape is SphereShape3D:
		(_collider.shape as SphereShape3D).radius = 0.18 + 0.055 * float(level)
	if _light != null:
		_light.light_energy = 1.8 + 1.1 * float(level)
		_light.omni_range = 2.4 + 1.2 * float(level)


func attach_to_hand(fighter: Node, world_pos: Vector3) -> void:
	owner_fighter = fighter
	ball_state = BallState.CHARGING
	_flight_time = 0.0
	_apply_state_physics()
	global_position = Vector3(world_pos.x, world_pos.y, 0.0)


func follow_hand(world_pos: Vector3) -> void:
	if ball_state != BallState.CHARGING:
		return
	global_position = Vector3(world_pos.x, world_pos.y, 0.0)


func launch(thrower: Node, aim_dir: Vector2, start_pos: Vector3) -> void:
	owner_fighter = thrower
	ball_state = BallState.THROWN
	_flight_time = 0.0
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.01 else Vector2(1.0, 0.08).normalized()
	global_position = Vector3(start_pos.x, start_pos.y, 0.0)
	_apply_state_physics()
	_set_owner_exceptions(thrower, true)
	var speed: float = lerpf(14.5, 19.5, float(level - 1) / 4.0)
	linear_velocity = Vector3(dir.x * speed, dir.y * speed, 0.0)
	angular_velocity = Vector3(0.0, 0.0, -18.0 * signf(dir.x if absf(dir.x) > 0.05 else 1.0))
	sfx_event.emit("lightning_throw", global_position)


func can_be_caught_by(fighter: Node) -> bool:
	if ball_state != BallState.THROWN or fighter == null:
		return false
	if fighter == owner_fighter and _flight_time < 0.25:
		return false
	return true


func catch_by(fighter: Node) -> void:
	if not can_be_caught_by(fighter):
		return
	if owner_fighter != null and is_instance_valid(owner_fighter):
		_set_owner_exceptions(owner_fighter, false)
	owner_fighter = fighter
	ball_state = BallState.CHARGING
	_flight_time = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_apply_state_physics()
	sfx_event.emit("grab", global_position)


func _apply_state_physics() -> void:
	if ball_state == BallState.CHARGING:
		freeze = true
		collision_layer = 0
		collision_mask = 0
	elif ball_state == BallState.THROWN:
		freeze = false
		collision_layer = LAYER_PROJECTILE
		collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	else:
		freeze = true
		collision_layer = 0
		collision_mask = 0


func _physics_process(delta: float) -> void:
	_pulse_time += delta
	if _shell_mesh != null:
		var base_s: float = (0.80 + 0.28 * float(level - 1)) * 1.15
		var pulse: float = 1.0 + 0.12 * sin(_pulse_time * 18.0)
		_shell_mesh.scale = Vector3.ONE * (base_s * pulse)
		_shell_mesh.rotation.z += delta * 6.0

	if ball_state == BallState.THROWN:
		_flight_time += delta
		if absf(global_position.z) > 0.002:
			var p: Vector3 = global_position
			p.z = 0.0
			global_position = p
		if _flight_time >= 4.5 or global_position.y < -8.0 or absf(global_position.x) > 22.0:
			detonate()


func _on_body_entered(body: Node) -> void:
	if ball_state != BallState.THROWN or body == null:
		return
	var hit_fighter: Node = _resolve_fighter(body)
	if hit_fighter != null and hit_fighter == owner_fighter and _flight_time < 0.22:
		return
	detonate()


func detonate() -> void:
	if ball_state == BallState.DETONATED:
		return
	ball_state = BallState.DETONATED
	_apply_state_physics()

	var blast_pos := Vector3(global_position.x, global_position.y, 0.0)
	var radius: float = get_blast_radius()
	var dmg: float = get_damage()
	var force_mag: float = get_launch_force()

	# Apply splash damage & radial impulse to all fighters within blast radius.
	var tree: SceneTree = get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("fighters"):
			if not is_instance_valid(node) or not node.has_method("get_focus_position"):
				continue
			var f_pos: Vector3 = node.call("get_focus_position") as Vector3
			var diff := Vector3(f_pos.x - blast_pos.x, f_pos.y - blast_pos.y, 0.0)
			var dist: float = diff.length()
			if dist > radius + 0.45:
				continue
			# Owner takes reduced self-damage only if point-blank on Lv.4+.
			if node == owner_fighter and (level < 4 or dist > radius * 0.5):
				continue
			var falloff: float = clampf(1.0 - (dist / (radius + 0.55)) * 0.45, 0.45, 1.0)
			var dir: Vector3 = diff.normalized() if dist > 0.01 else Vector3(0.0, 1.0, 0.0)
			var kb := Vector3(dir.x * force_mag * falloff, maxf(dir.y * force_mag * falloff, 6.5), 0.0)
			var applied_dmg: float = dmg * falloff * (0.35 if node == owner_fighter else 1.0)
			if node.has_method("receive_hit"):
				node.call("receive_hit", applied_dmg, kb, owner_fighter, true, "chi_ball_lv%d" % level)

		# Push weapons, crates, pots, and pickups ("Fishy Billiards" / arena physics).
		for prop in tree.get_nodes_in_group("weapons"):
			if not is_instance_valid(prop) or not (prop is RigidBody3D):
				continue
			var rb := prop as RigidBody3D
			var diff := Vector3(rb.global_position.x - blast_pos.x, rb.global_position.y - blast_pos.y, 0.0)
			var dist: float = diff.length()
			if dist <= radius + 0.5:
				var dir: Vector3 = diff.normalized() if dist > 0.01 else Vector3(0.0, 1.0, 0.0)
				rb.apply_central_impulse(dir * (force_mag * 0.65) + Vector3(0.0, 4.0, 0.0))
				if prop.has_method("receive_weapon_hit"):
					prop.call("receive_weapon_hit", dmg, dir * force_mag, owner_fighter)

	sfx_event.emit("lightning_boom", blast_pos)
	if owner_fighter != null and is_instance_valid(owner_fighter) and owner_fighter.has_signal("sfx_event"):
		owner_fighter.emit_signal("sfx_event", "lightning_boom", blast_pos)
	detonated.emit(self, blast_pos, level)
	_spawn_explosion_vfx(blast_pos, radius)
	queue_free()


func _spawn_explosion_vfx(pos: Vector3, radius: float) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var fx := Node3D.new()
	fx.name = "ChiBallBlastVFX"
	parent_node.add_child(fx)
	fx.global_position = pos

	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.50
	sphere.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.90, 1.0, 0.13)
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.55
	sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sphere.material_override = mat
	fx.add_child(sphere)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.25
	tm.outer_radius = 0.28
	ring.mesh = tm
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var rim := mat.duplicate() as StandardMaterial3D
	rim.emission_energy_multiplier = 1.25
	rim.albedo_color.a = 0.88
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = rim
	fx.add_child(ring)

	var target_scale: float = maxf(1.5, radius * 3.8)
	var tween: Tween = fx.create_tween()
	tween.set_parallel(true)
	tween.tween_property(sphere, "scale", Vector3.ONE * target_scale, 0.28).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tween.tween_property(ring, "scale", Vector3.ONE * (target_scale), 0.30).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.30)
	tween.chain().tween_callback(fx.queue_free)


func _resolve_fighter(body: Node) -> Node:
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


func _set_owner_exceptions(fighter: Node, enabled: bool) -> void:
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
