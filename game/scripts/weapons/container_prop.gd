class_name ContainerProp
extends WeaponBase
## Breakable Clay Pot or Weapon Crate that falls into the arena, can be picked up/thrown,
## and shatters on heavy impact or strike to spawn random weapons, Noodle Boxes, or Chi Idols.

signal spawn_requested(kind: String, pos: Vector3, vel: Vector3)
signal shattered(debris_root: Node3D)

const POT_HEIGHT: float = 0.45
const POT_RADIUS: float = 0.22
const CRATE_SIZE: float = 0.55
const SHARD_COUNT_MIN: int = 4
const SHARD_COUNT_MAX: int = 6
const SHARD_LIFETIME: float = 1.2
const SHARD_GRAVITY: float = 18.0
const POT_GLB: String = "res://assets/models/weapons/clay_pot.glb"
const CRATE_GLB: String = "res://assets/models/weapons/weapon_crate.glb"

const LOOT_TABLE: Array[String] = [
	"res://scenes/weapons/staff.tscn",
	"res://scenes/weapons/nunchaku.tscn",
	"res://scenes/weapons/shuriken.tscn",
	"res://scenes/weapons/noodle_box.tscn",
	"res://scenes/weapons/chi_idol.tscn",
]

@export_enum("clay_pot", "weapon_crate") var container_kind: String = "clay_pot"
@export var max_hp: float = 16.0
@export var break_impact_speed: float = 7.8

var _hp: float = 16.0
var _shattered: bool = false


class ShatterDebrisBurst extends Node3D:
	var shards: Array[MeshInstance3D] = []
	var velocities: Array[Vector3] = []
	var angular_velocities: Array[Vector3] = []
	var base_scales: Array[Vector3] = []
	var lifetime: float = SHARD_LIFETIME
	var gravity: float = SHARD_GRAVITY
	var elapsed: float = 0.0
	var floor_y: float = 0.04

	func setup(origin: Vector3, kind: String, inherited_vel: Vector3) -> void:
		name = "ContainerDebris"
		add_to_group("container_debris")
		global_position = origin
		var is_crate: bool = (kind == "weapon_crate")
		var primary_mat: StandardMaterial3D = WeaponBase.make_glossy_material(
			Color(0.64, 0.44, 0.24) if is_crate else Color(0.76, 0.36, 0.20),
			0.34 if is_crate else 0.26
		)
		var accent_mat: StandardMaterial3D = WeaponBase.make_glossy_material(
			Color(0.28, 0.24, 0.22) if is_crate else Color(0.86, 0.48, 0.26),
			0.30,
			0.45 if is_crate else 0.0
		)

		var shard_count: int = randi_range(SHARD_COUNT_MIN, SHARD_COUNT_MAX)
		for i in range(shard_count):
			var shard := MeshInstance3D.new()
			var box := BoxMesh.new()
			if is_crate:
				box.size = Vector3(randf_range(0.14, 0.22), randf_range(0.05, 0.08), randf_range(0.04, 0.07))
			else:
				box.size = Vector3(randf_range(0.10, 0.15), randf_range(0.08, 0.12), randf_range(0.035, 0.055))
			shard.mesh = box
			shard.material_override = accent_mat if (i == 0 or i == shard_count - 1) else primary_mat
			var t: float = float(i) / maxf(1.0, float(shard_count - 1))
			var fan_ang: float = lerpf(0.32, PI - 0.32, t) + randf_range(-0.18, 0.18)
			shard.position = Vector3(cos(fan_ang) * 0.08, sin(fan_ang) * 0.08, randf_range(-0.06, 0.06))
			shard.rotation = Vector3(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2), randf_range(-1.8, 1.8))
			add_child(shard)
			shards.append(shard)
			base_scales.append(Vector3.ONE)

			var spd: float = randf_range(3.2, 6.2)
			var vel := Vector3(
				cos(fan_ang) * spd + inherited_vel.x,
				sin(fan_ang) * spd + maxf(0.0, inherited_vel.y) + 1.4,
				randf_range(-1.1, 1.1)
			)
			velocities.append(vel)
			angular_velocities.append(Vector3(
				randf_range(-11.0, 11.0),
				randf_range(-11.0, 11.0),
				randf_range(-14.0, 14.0)
			))

	func _physics_process(delta: float) -> void:
		elapsed += delta
		var shrink_start: float = lifetime * 0.72
		var scale_factor: float = 1.0
		if elapsed > shrink_start:
			var fade_t: float = clampf((elapsed - shrink_start) / maxf(0.05, lifetime - shrink_start), 0.0, 1.0)
			scale_factor = maxf(0.01, 1.0 - fade_t)

		for i in range(shards.size()):
			var shard: MeshInstance3D = shards[i]
			var vel: Vector3 = velocities[i]
			var ang: Vector3 = angular_velocities[i]
			vel.y -= gravity * delta
			var next_pos: Vector3 = shard.position + vel * delta
			var world_y: float = global_position.y + next_pos.y
			if world_y < floor_y and vel.y < 0.0:
				next_pos.y = floor_y - global_position.y
				vel.y = -vel.y * 0.36
				vel.x *= 0.72
				vel.z *= 0.72
				ang *= 0.76
			shard.position = next_pos
			shard.rotation += ang * delta
			shard.scale = base_scales[i] * scale_factor
			velocities[i] = vel
			angular_velocities[i] = ang

		if elapsed >= lifetime:
			queue_free()


func _ready() -> void:
	weapon_kind = container_kind
	_hp = max_hp if container_kind == "weapon_crate" else 10.0
	base_damage = 14.0
	throw_damage = 18.0
	knockback_force = 11.5
	min_hit_speed = 4.2
	effective_reach = CRATE_SIZE if container_kind == "weapon_crate" else POT_HEIGHT
	throw_spin_speed = 12.0
	mass = 1.6 if container_kind == "clay_pot" else 2.2
	linear_damp = 0.35
	angular_damp = 1.1
	collision_layer = LAYER_WEAPON_PROP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP | LAYER_PROJECTILE
	_ensure_collider()
	super._ready()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	if container_kind == "weapon_crate":
		var box := BoxShape3D.new()
		box.size = Vector3(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE)
		col.shape = box
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = POT_RADIUS
		cyl.height = POT_HEIGHT
		col.shape = cyl
	add_child(col)


func _build_visuals() -> void:
	if container_kind == "weapon_crate":
		_attach_glb_or_fallback(CRATE_GLB, _build_crate_fallback)
	else:
		_attach_glb_or_fallback(POT_GLB, _build_pot_fallback)


func _build_pot_fallback(root: Node3D) -> void:
	var clay_mat: StandardMaterial3D = make_glossy_material(Color(0.76, 0.36, 0.20), 0.28)
	var body := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = POT_RADIUS * 0.72
	mesh.bottom_radius = POT_RADIUS * 0.85
	mesh.height = POT_HEIGHT * 0.82
	body.mesh = mesh
	body.position = Vector3(0.0, -0.02, 0.0)
	body.material_override = clay_mat
	root.add_child(body)

	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = POT_RADIUS * 0.88
	rim_mesh.bottom_radius = POT_RADIUS * 0.72
	rim_mesh.height = POT_HEIGHT * 0.22
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, POT_HEIGHT * 0.38, 0.0)
	rim.material_override = make_glossy_material(Color(0.84, 0.44, 0.24), 0.22)
	root.add_child(rim)


func _build_crate_fallback(root: Node3D) -> void:
	var wood_mat: StandardMaterial3D = make_glossy_material(Color(0.64, 0.44, 0.24), 0.38)
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE)
	box.mesh = mesh
	box.material_override = wood_mat
	root.add_child(box)

	var band_mat: StandardMaterial3D = make_glossy_material(Color(0.28, 0.24, 0.22), 0.35, 0.5)
	for y_off in [-0.17, 0.17]:
		var band := MeshInstance3D.new()
		var band_mesh := BoxMesh.new()
		band_mesh.size = Vector3(CRATE_SIZE + 0.02, 0.06, CRATE_SIZE + 0.02)
		band.mesh = band_mesh
		band.position = Vector3(0.0, y_off, 0.0)
		band.material_override = band_mat
		root.add_child(band)


func receive_weapon_hit(damage: float, impulse: Vector3, _attacker: Node) -> void:
	if _shattered:
		return
	_hp -= damage
	apply_central_impulse(Vector3(impulse.x, impulse.y, 0.0))
	if _hp <= 0.0:
		shatter()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)


func _on_body_entered(body: Node) -> void:
	if _shattered:
		return
	var impact_speed := maxf(_approach_linear_velocity.length(), linear_velocity.length())
	var thrown_impact := is_thrown and impact_speed >= 5.5
	super._on_body_entered(body)

	var should_break: bool = false
	if thrown_impact:
		should_break = true
	elif _age > 0.35 and impact_speed >= break_impact_speed:
		should_break = true

	if should_break:
		shatter()


func shatter() -> void:
	if _shattered:
		return
	_shattered = true
	var shatter_pos := Vector3(global_position.x, global_position.y, 0.0)
	var inherited_vel := Vector3(_approach_linear_velocity.x, _approach_linear_velocity.y, 0.0) * 0.25
	if holder != null and holder.has_method("release_weapon_reference"):
		holder.call("release_weapon_reference", self)
	holder = null

	# Immediately disarm collisions and hide so spawned loot never overlaps the breaking container.
	collision_layer = 0
	collision_mask = 0
	visible = false
	set_deferred("freeze", true)
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", true)

	var sfx_name: String = "crate_break" if container_kind == "weapon_crate" else "pot_shatter"
	_emit_sfx_with_fighter(sfx_name, shatter_pos, last_thrower)
	var debris_root: Node3D = _spawn_debris_burst(shatter_pos, inherited_vel)
	_spawn_loot(shatter_pos)
	shattered.emit(debris_root)
	queue_free()


func _spawn_loot(pos: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	# Weighted loot roll: weapons 55%, noodle box 28%, chi idol 17%.
	var roll: float = randf()
	var loot_kind: String = "staff"
	var scene_path: String = LOOT_TABLE[0]
	if roll < 0.20:
		loot_kind = "staff"
		scene_path = LOOT_TABLE[0]
	elif roll < 0.38:
		loot_kind = "nunchaku"
		scene_path = LOOT_TABLE[1]
	elif roll < 0.55:
		loot_kind = "shuriken"
		scene_path = LOOT_TABLE[2]
	elif roll < 0.83:
		loot_kind = "noodle_box"
		scene_path = LOOT_TABLE[3]
	else:
		loot_kind = "chi_idol"
		scene_path = LOOT_TABLE[4]

	# Spawn cleanly above deck height on Z = 0 with gentle pop velocity to prevent physics jitter.
	var spawn_pos := Vector3(pos.x, maxf(pos.y + 0.18, 0.35), 0.0)
	var pop_vel := Vector3(randf_range(-1.5, 1.5), 4.4, 0.0)

	# Prefer MatchManager-tracked spawning when connected so loot props get SFX & cleanup wiring.
	if spawn_requested.get_connections().size() > 0:
		spawn_requested.emit(loot_kind, spawn_pos, pop_vel)
		return

	if not ResourceLoader.exists(scene_path):
		return
	var packed: Resource = load(scene_path)
	if not (packed is PackedScene):
		return
	var loot: Node = (packed as PackedScene).instantiate()
	if loot is Node3D:
		var loot_node := loot as Node3D
		loot_node.position = spawn_pos
		if loot is RigidBody3D:
			var rb := loot as RigidBody3D
			rb.linear_velocity = pop_vel
		parent_node.call_deferred("add_child", loot)
		loot_node.set_deferred("global_position", spawn_pos)
		if loot is RigidBody3D:
			var rb := loot as RigidBody3D
			rb.set_deferred("linear_velocity", pop_vel)


func _spawn_debris_burst(pos: Vector3, inherited_vel: Vector3 = Vector3.ZERO) -> Node3D:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	var burst := ShatterDebrisBurst.new()
	parent_node.add_child(burst)
	burst.setup(pos, container_kind, inherited_vel)
	return burst
