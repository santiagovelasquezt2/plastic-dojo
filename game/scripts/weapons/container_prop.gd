class_name ContainerProp
extends WeaponBase
## Breakable Clay Pot or Weapon Crate that falls into the arena, can be picked up/thrown,
## and shatters on heavy impact or strike to spawn random weapons, Noodle Boxes, or Chi Idols.

signal spawn_requested(kind: String, pos: Vector3, vel: Vector3)

const POT_HEIGHT: float = 0.45
const POT_RADIUS: float = 0.22
const CRATE_SIZE: float = 0.55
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
var _approach_speed := 0.0


func _ready() -> void:
	weapon_kind = container_kind
	_hp = max_hp if container_kind == "weapon_crate" else 10.0
	base_damage = 14.0
	throw_damage = 18.0
	knockback_force = 11.5
	min_hit_speed = 4.2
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
	# Jolt reports body_entered after solving the impact, often at rest.
	_approach_speed = linear_velocity.length()


func _on_body_entered(body: Node) -> void:
	if _shattered:
		return
	var impact_speed := maxf(_approach_speed, linear_velocity.length())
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
	if holder != null and holder.has_method("release_weapon_reference"):
		holder.call("release_weapon_reference", self)
	holder = null

	var sfx_name: String = "crate_break" if container_kind == "weapon_crate" else "pot_shatter"
	_emit_sfx_with_fighter(sfx_name, shatter_pos, last_thrower)
	_spawn_debris_burst(shatter_pos)
	_spawn_loot(shatter_pos)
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

	var spawn_pos := Vector3(pos.x, pos.y + 0.25, 0.0)
	var pop_vel := Vector3(randf_range(-2.2, 2.2), 5.2, 0.0)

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
		parent_node.call_deferred("add_child", loot)
		var loot_node := loot as Node3D
		loot_node.set_deferred("global_position", spawn_pos)
		if loot is RigidBody3D:
			var rb := loot as RigidBody3D
			rb.set_deferred("linear_velocity", pop_vel)


func _spawn_debris_burst(pos: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var shard_color: Color = Color(0.64, 0.44, 0.24) if container_kind == "weapon_crate" else Color(0.76, 0.36, 0.20)
	var shard_mat: StandardMaterial3D = make_glossy_material(shard_color, 0.32)

	var fx_root := Node3D.new()
	fx_root.name = "ContainerDebris"
	parent_node.add_child(fx_root)
	fx_root.global_position = pos

	var shards: Array[MeshInstance3D] = []
	var vels: Array[Vector3] = []
	for i in range(6):
		var shard := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.11, 0.08, 0.06)
		shard.mesh = box
		shard.material_override = shard_mat
		fx_root.add_child(shard)
		shards.append(shard)
		var ang: float = randf_range(0.3, PI - 0.3)
		var spd: float = randf_range(3.5, 7.5)
		vels.append(Vector3(cos(ang) * spd, sin(ang) * spd, randf_range(-1.2, 1.2)))

	var tween: Tween = fx_root.create_tween()
	tween.set_parallel(true)
	for i in range(shards.size()):
		var shard: MeshInstance3D = shards[i]
		var end_pos: Vector3 = vels[i] * 0.45 + Vector3(0.0, -1.6, 0.0)
		tween.tween_property(shard, "position", end_pos, 0.48)
		tween.tween_property(shard, "rotation", Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)), 0.48)
		tween.tween_property(shard, "scale", Vector3(0.01, 0.01, 0.01), 0.48)
	tween.chain().tween_callback(fx_root.queue_free)
