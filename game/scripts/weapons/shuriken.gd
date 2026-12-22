class_name ShurikenWeapon
extends WeaponBase
## 4-point spinning shuriken: functions as both a grabbable rapid-fire stash (Left Stick + J)
## and as a fast-spinning thrown projectile on Layer 7 (Projectile).

const SHURIKEN_DIAMETER: float = 0.28
const SHURIKEN_THICKNESS: float = 0.025
const PROJECTILE_SPEED: float = 19.0
const FIRE_COOLDOWN: float = 0.14
const GLB_PATH: String = "res://assets/models/weapons/shuriken.glb"
const SHURIKEN_SCENE_PATH: String = "res://scenes/weapons/shuriken.tscn"

@export var is_projectile: bool = false
@export var ammo: int = 8

var _fire_timer: float = 0.0
var _projectile_life: float = 3.0


func _ready() -> void:
	weapon_kind = "shuriken"
	base_damage = 9.0
	throw_damage = 10.0
	knockback_force = 6.5
	min_hit_speed = 3.0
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
	linear_damp = 0.05
	angular_damp = 0.0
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
	if is_projectile:
		_projectile_life -= delta
		if _projectile_life <= 0.0:
			queue_free()


func can_be_grabbed_by(fighter: Node) -> bool:
	if is_projectile:
		return false
	return super.can_be_grabbed_by(fighter)


func launch_as_projectile(thrower: Node, aim_dir: Vector2, spawn_pos: Vector3) -> void:
	is_projectile = true
	last_thrower = thrower
	holder = null
	_configure_as_projectile()
	global_position = Vector3(spawn_pos.x, spawn_pos.y, 0.0)
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.01 else Vector2(1.0, 0.0)
	linear_velocity = Vector3(dir.x * PROJECTILE_SPEED, dir.y * PROJECTILE_SPEED, 0.0)
	angular_velocity = Vector3(0.0, 0.0, -38.0 * signf(dir.x if absf(dir.x) > 0.05 else 1.0))
	if thrower != null:
		_set_fighter_collision_exceptions(thrower, true)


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
	if is_queued_for_deletion():
		return
	if not is_projectile:
		super._on_body_entered(body)
		return
	if body == null:
		return
	var victim: Node = _resolve_fighter_owner(body)
	if victim != null and victim == last_thrower:
		return
	if victim != null:
		var vel_dir := Vector3(linear_velocity.x, linear_velocity.y, 0.0)
		vel_dir = vel_dir.normalized() if vel_dir.length_squared() > 0.01 else Vector3(1.0, 0.1, 0.0)
		var kb := Vector3(vel_dir.x * knockback_force, maxf(vel_dir.y * knockback_force, 3.0), 0.0)
		if victim.has_method("receive_hit"):
			victim.call("receive_hit", throw_damage, kb, last_thrower, false, "shuriken")
		_emit_sfx_with_fighter("plastic_clack", global_position, last_thrower)
		queue_free()
	elif body is WeaponBase and body != self:
		var prop := body as WeaponBase
		prop.receive_weapon_hit(throw_damage, linear_velocity * 0.3, last_thrower)
		sfx_event.emit("plastic_clack", global_position)
		queue_free()
	elif body is StaticBody3D:
		sfx_event.emit("plastic_clack", global_position)
		queue_free()
