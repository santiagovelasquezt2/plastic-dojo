class_name ShurikenWeapon
extends WeaponBase
## 4-point spinning shuriken: functions as both a grabbable rapid-fire stash (Left Stick + J)
## and as a fast-spinning thrown projectile on Layer 7 (Projectile).

signal ricocheted(world_pos: Vector3, normal: Vector3)

const SHURIKEN_DIAMETER: float = 0.28
const SHURIKEN_THICKNESS: float = 0.025
const PROJECTILE_SPEED: float = 19.0
const FIRE_COOLDOWN: float = 0.14
const RICOCHET_SPEED_KEEP: float = 0.72
const SPARK_LIFETIME: float = 0.24
const GLB_PATH: String = "res://assets/models/weapons/shuriken.glb"
const SHURIKEN_SCENE_PATH: String = "res://scenes/weapons/shuriken.tscn"

@export var is_projectile: bool = false
@export var ammo: int = 8
@export var max_ricochets: int = 1

var ricochet_count: int = 0
var _fire_timer: float = 0.0
var _projectile_life: float = 3.0
var _hit_consumed: bool = false
var _flight_velocity: Vector3 = Vector3.ZERO
var _prev_position: Vector3 = Vector3.ZERO
var _has_prev_position: bool = false
var _ricochet_cooldown: float = 0.0
var _visual_spin_speed: float = 0.0


class ShurikenSparkBurst extends Node3D:
	var _sparks: Array[MeshInstance3D] = []
	var _vels: Array[Vector3] = []
	var _elapsed: float = 0.0
	var _lifetime: float = SPARK_LIFETIME

	func setup(origin: Vector3, surface_normal: Vector3, spark_count: int = 5) -> void:
		name = "ShurikenSpark"
		add_to_group("shuriken_sparks")
		global_position = origin
		var mat := WeaponBase.make_glossy_material(
			Color(1.0, 0.94, 0.55), 0.12, 0.0, Color(1.0, 0.85, 0.35), 2.2
		)
		var base_dir: Vector3 = surface_normal.normalized() if surface_normal.length_squared() > 0.001 else Vector3.UP
		var base_angle: float = atan2(base_dir.y, base_dir.x)
		for i in range(spark_count):
			var spark := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.085, 0.028, 0.028)
			spark.mesh = mesh
			spark.material_override = mat
			add_child(spark)
			_sparks.append(spark)
			var spread: float = lerpf(-1.05, 1.05, float(i) / maxf(1.0, float(spark_count - 1))) + randf_range(-0.18, 0.18)
			var ang: float = base_angle + spread
			var spd: float = randf_range(4.2, 8.2)
			var vel := Vector3(cos(ang) * spd, sin(ang) * spd, randf_range(-0.7, 0.7))
			spark.rotation = Vector3(0.0, 0.0, ang)
			_vels.append(vel)

	func _physics_process(delta: float) -> void:
		_elapsed += delta
		var progress: float = clampf(_elapsed / _lifetime, 0.0, 1.0)
		var scale_f: float = maxf(0.01, 1.0 - progress)
		for i in range(_sparks.size()):
			var spark: MeshInstance3D = _sparks[i]
			var vel: Vector3 = _vels[i]
			vel.y -= 9.5 * delta
			_vels[i] = vel
			spark.position += vel * delta
			spark.scale = Vector3(scale_f * 1.2, scale_f, scale_f)
		if _elapsed >= _lifetime:
			queue_free()


func _ready() -> void:
	weapon_kind = "shuriken"
	base_damage = 9.0
	throw_damage = 10.0
	knockback_force = 6.5
	min_vertical_knockback = 3.0
	min_hit_speed = 3.0
	effective_reach = SHURIKEN_DIAMETER
	throw_spin_speed = 42.0
	mass = 0.25
	can_swing = false
	_ensure_collider()
	if is_projectile:
		_configure_as_projectile()
	else:
		collision_layer = LAYER_WEAPON_PROP
		collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	super._ready()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := SphereShape3D.new()
	shape.radius = SHURIKEN_DIAMETER * 0.48
	col.shape = shape
	add_child(col)


func _configure_as_projectile() -> void:
	collision_layer = LAYER_PROJECTILE
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	gravity_scale = 0.12
	linear_damp = 0.02
	angular_damp = 0.0
	var star_mat := PhysicsMaterial.new()
	star_mat.friction = 0.12
	star_mat.bounce = 0.72
	physics_material_override = star_mat
	is_thrown = true


func _build_visuals() -> void:
	_attach_glb_or_fallback(GLB_PATH, _build_fallback_mesh)


func _build_fallback_mesh(root: Node3D) -> void:
	var metal_mat: StandardMaterial3D = make_glossy_material(Color(0.84, 0.87, 0.92), 0.16, 0.92)
	var core := MeshInstance3D.new()
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.055
	core_mesh.bottom_radius = 0.055
	core_mesh.height = SHURIKEN_THICKNESS
	core.mesh = core_mesh
	core.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	core.material_override = metal_mat
	root.add_child(core)

	for i in range(4):
		var blade := MeshInstance3D.new()
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(0.11, 0.042, SHURIKEN_THICKNESS * 0.85)
		blade.mesh = blade_mesh
		var angle: float = float(i) * PI * 0.5
		blade.position = Vector3(cos(angle) * 0.085, sin(angle) * 0.085, 0.0)
		blade.rotation = Vector3(0.0, 0.0, angle)
		blade.material_override = metal_mat
		root.add_child(blade)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _fire_timer > 0.0:
		_fire_timer = maxf(0.0, _fire_timer - delta)
	if _ricochet_cooldown > 0.0:
		_ricochet_cooldown = maxf(0.0, _ricochet_cooldown - delta)
	if is_projectile:
		_projectile_life -= delta
		if _projectile_life <= 0.0:
			queue_free()
			return
		if not _hit_consumed and not is_queued_for_deletion():
			# Keep crisp aerodynamic plastic star spin throughout flight (both physics body and visual blur spin).
			var body_spin_floor: float = 12.0
			if absf(angular_velocity.z) < body_spin_floor:
				var spin_dir: float = signf(angular_velocity.z) if absf(angular_velocity.z) > 0.5 else -signf(linear_velocity.x if absf(linear_velocity.x) > 0.1 else 1.0)
				angular_velocity = Vector3(0.0, 0.0, spin_dir * body_spin_floor)
			if _visual_root != null and is_instance_valid(_visual_root):
				# Add extra visual spin beyond Jolt's RigidBody angular velocity cap for a blazing spinning star.
				var extra_spin: float = _visual_spin_speed - angular_velocity.z
				_visual_root.rotation.z = wrapf(_visual_root.rotation.z + extra_spin * delta, -PI, PI)
			_sweep_hit_check()
			if linear_velocity.length_squared() > 1.0:
				_flight_velocity = linear_velocity
			_prev_position = global_position
			_has_prev_position = true


func can_be_grabbed_by(fighter: Node) -> bool:
	if is_projectile:
		return false
	return super.can_be_grabbed_by(fighter)


func launch_as_projectile(thrower: Node, aim_dir: Vector2, spawn_pos: Vector3) -> void:
	is_projectile = true
	last_thrower = thrower
	holder = null
	_hit_consumed = false
	ricochet_count = 0
	_ricochet_cooldown = 0.0
	_configure_as_projectile()
	global_position = Vector3(spawn_pos.x, spawn_pos.y, 0.0)
	_prev_position = global_position
	_has_prev_position = true
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.01 else Vector2(1.0, 0.0)
	linear_velocity = Vector3(dir.x * PROJECTILE_SPEED, dir.y * PROJECTILE_SPEED, 0.0)
	_flight_velocity = linear_velocity
	var spin_z: float = -throw_spin_speed * signf(dir.x if absf(dir.x) > 0.05 else 1.0)
	angular_velocity = Vector3(0.0, 0.0, spin_z)
	_visual_spin_speed = spin_z
	if thrower != null:
		_set_fighter_collision_exceptions(thrower, true)


func _sweep_hit_check() -> void:
	if not _has_prev_position or not is_inside_tree():
		return
	var seg: Vector3 = global_position - _prev_position
	if seg.length_squared() < 0.0004:
		return
	var world: World3D = get_world_3d()
	if world == null:
		return
	var exclude: Array[RID] = [get_rid()]
	if last_thrower != null and is_instance_valid(last_thrower) and last_thrower.has_method("get_ragdoll_bodies"):
		var bodies: Variant = last_thrower.call("get_ragdoll_bodies")
		if bodies is Array:
			for b in bodies:
				if b is PhysicsBody3D and is_instance_valid(b):
					exclude.append((b as PhysicsBody3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(_prev_position, global_position, LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP, exclude)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Variant = hit.get("collider", null)
		if collider is Node:
			_apply_projectile_hit_body(collider as Node)


func use_primary_action(fighter: Node, aim_dir: Vector2) -> bool:
	if is_projectile or _fire_timer > 0.0 or ammo <= 0:
		return true
	_fire_timer = FIRE_COOLDOWN
	ammo -= 1

	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.04 else Vector2(1.0, 0.0)
	var spawn_pos := Vector3(global_position.x + dir.x * 0.35, global_position.y + dir.y * 0.35, 0.0)

	var proj: ShurikenWeapon = null
	if ResourceLoader.exists(SHURIKEN_SCENE_PATH):
		var packed: Resource = load(SHURIKEN_SCENE_PATH)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is ShurikenWeapon:
				proj = inst as ShurikenWeapon
	if proj == null:
		proj = ShurikenWeapon.new()

	proj.is_projectile = true
	var parent_node: Node = get_parent()
	if parent_node != null:
		parent_node.add_child(proj)
		proj.launch_as_projectile(fighter, dir, spawn_pos)

	_emit_sfx_with_fighter("whoosh", spawn_pos, fighter)

	if ammo <= 0:
		if fighter != null and fighter.has_method("release_weapon_reference"):
			fighter.call("release_weapon_reference", self)
		queue_free()
	return true


func _on_body_entered(body: Node) -> void:
	# Several ragdoll limbs may report contact in one physics frame.
	if _hit_consumed or is_queued_for_deletion():
		return
	if not is_projectile:
		super._on_body_entered(body)
		return
	if body == null:
		return
	_apply_projectile_hit_body(body)


func _apply_projectile_hit_body(body: Node) -> bool:
	if _hit_consumed or is_queued_for_deletion() or body == null:
		return false
	var victim: Node = _resolve_fighter_owner(body)
	if victim != null and victim == last_thrower:
		return false
	var impact_vel: Vector3 = _flight_velocity if _flight_velocity.length_squared() > linear_velocity.length_squared() else linear_velocity
	if victim != null:
		_hit_consumed = true
		collision_layer = 0
		collision_mask = 0
		var vel_dir := Vector3(impact_vel.x, impact_vel.y, 0.0)
		vel_dir = vel_dir.normalized() if vel_dir.length_squared() > 0.01 else Vector3(1.0, 0.1, 0.0)
		var kb := Vector3(vel_dir.x * knockback_force, maxf(vel_dir.y * knockback_force, min_vertical_knockback), 0.0)
		if victim.has_method("receive_hit"):
			victim.call("receive_hit", throw_damage, kb, last_thrower, false, "shuriken")
		_emit_sfx_with_fighter("plastic_clack", global_position, last_thrower)
		queue_free()
		return true
	elif body is WeaponBase and body != self:
		_hit_consumed = true
		collision_layer = 0
		collision_mask = 0
		var prop := body as WeaponBase
		prop.receive_weapon_hit(throw_damage, impact_vel * 0.3, last_thrower)
		_emit_sfx_with_fighter("plastic_clack", global_position, last_thrower)
		queue_free()
		return true
	elif body is StaticBody3D:
		if _ricochet_cooldown > 0.0:
			return false
		_handle_wall_ricochet(impact_vel)
		return true
	return false


func _handle_wall_ricochet(incoming_vel: Vector3) -> void:
	var incoming := Vector3(incoming_vel.x, incoming_vel.y, 0.0)
	var incoming_dir: Vector3 = incoming.normalized() if incoming.length_squared() > 0.01 else Vector3(1.0, 0.0, 0.0)
	var hit_pos: Vector3 = Vector3(global_position.x, global_position.y, 0.0)
	var normal: Vector3 = -incoming_dir

	if is_inside_tree() and get_world_3d() != null:
		var from_pos: Vector3 = _prev_position if _has_prev_position else (hit_pos - incoming_dir * 0.35)
		var to_pos: Vector3 = hit_pos + incoming_dir * 0.35
		var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, LAYER_WORLD | LAYER_ONEWAY, [get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			hit_pos = hit.get("position", hit_pos)
			hit_pos.z = 0.0
			var n: Vector3 = hit.get("normal", normal)
			n.z = 0.0
			if n.length_squared() > 0.001:
				normal = n.normalized()

	_spawn_spark_burst(hit_pos, normal, 5 if ricochet_count < max_ricochets else 3)
	_emit_sfx_with_fighter("plastic_clack", hit_pos, last_thrower)

	if ricochet_count < max_ricochets:
		ricochet_count += 1
		_ricochet_cooldown = 0.04
		var reflected: Vector3 = incoming.bounce(normal) * RICOCHET_SPEED_KEEP
		reflected.z = 0.0
		if reflected.length() < 6.0:
			var fallback_dir: Vector3 = reflected.normalized() if reflected.length_squared() > 0.001 else normal
			reflected = fallback_dir * 6.0
		linear_velocity = reflected
		_flight_velocity = reflected
		var next_spin: float = -angular_velocity.z * 0.85 if absf(angular_velocity.z) > 1.0 else 32.0
		angular_velocity = Vector3(0.0, 0.0, next_spin)
		_visual_spin_speed = -_visual_spin_speed * 0.85 if absf(_visual_spin_speed) > 1.0 else 34.0
		_projectile_life = minf(_projectile_life, 0.55)
		ricocheted.emit(hit_pos, normal)
	else:
		_hit_consumed = true
		collision_layer = 0
		collision_mask = 0
		queue_free()


func _spawn_spark_burst(origin: Vector3, normal: Vector3, count: int) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var burst := ShurikenSparkBurst.new()
	parent_node.add_child(burst)
	burst.setup(origin, normal, count)
