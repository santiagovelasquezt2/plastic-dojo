class_name PickupItem
extends WeaponBase
## Collectible pickups:
## - Noodle Box: heals +35 HP on grab/touch when hurt, or is held & throwable at full HP!
## - Chi Idol: glowing golden figurine granting instant full 5.0 Chi orbs!

const NOODLE_SIZE: Vector3 = Vector3(0.26, 0.30, 0.26)
const IDOL_HEIGHT: float = 0.38
const IDOL_RADIUS: float = 0.14
const NOODLE_GLB: String = "res://assets/models/weapons/noodle_box.glb"
const IDOL_GLB: String = "res://assets/models/weapons/chi_idol.glb"

const NOODLE_HEAL_AMOUNT: float = 35.0
const FULL_CHI_ORBS: float = 5.0

@export_enum("noodle_box", "chi_idol") var pickup_kind: String = "noodle_box"

var _consumed: bool = false
var _aura_light: OmniLight3D = null


func _ready() -> void:
	weapon_kind = pickup_kind
	base_damage = 12.0
	throw_damage = 22.0 # Throwable Noodle Box ("First Aid" throwable!)
	knockback_force = 13.0
	min_hit_speed = 4.0
	mass = 0.65
	can_swing = (pickup_kind == "noodle_box")
	can_throw = (pickup_kind == "noodle_box")
	collision_layer = LAYER_PICKUP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY
	_ensure_collider()
	super._ready()
	add_to_group("pickups")
	if pickup_kind == "chi_idol":
		_attach_golden_aura()


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	if pickup_kind == "chi_idol":
		var cyl := CylinderShape3D.new()
		cyl.radius = IDOL_RADIUS
		cyl.height = IDOL_HEIGHT
		col.shape = cyl
	else:
		var box := BoxShape3D.new()
		box.size = NOODLE_SIZE
		col.shape = box
	add_child(col)


func _build_visuals() -> void:
	if pickup_kind == "chi_idol":
		_attach_glb_or_fallback(IDOL_GLB, _build_idol_fallback)
	else:
		_attach_glb_or_fallback(NOODLE_GLB, _build_noodle_fallback)


func _build_noodle_fallback(root: Node3D) -> void:
	var carton := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = NOODLE_SIZE
	carton.mesh = box
	carton.material_override = make_glossy_material(Color(0.96, 0.94, 0.88), 0.28)
	root.add_child(carton)

	var stamp := MeshInstance3D.new()
	var stamp_mesh := BoxMesh.new()
	stamp_mesh.size = Vector3(0.14, 0.14, NOODLE_SIZE.z + 0.01)
	stamp.mesh = stamp_mesh
	stamp.material_override = make_glossy_material(Color(0.86, 0.16, 0.14), 0.25)
	root.add_child(stamp)

	var stick_mat: StandardMaterial3D = make_glossy_material(Color(0.82, 0.65, 0.38), 0.35)
	for side in [-1.0, 1.0]:
		var stick := MeshInstance3D.new()
		var stick_mesh := CylinderMesh.new()
		stick_mesh.top_radius = 0.01
		stick_mesh.bottom_radius = 0.012
		stick_mesh.height = 0.28
		stick.mesh = stick_mesh
		stick.position = Vector3(side * 0.03, 0.18, 0.0)
		stick.rotation = Vector3(0.0, 0.0, side * -0.22)
		stick.material_override = stick_mat
		root.add_child(stick)


func _build_idol_fallback(root: Node3D) -> void:
	var gold_mat: StandardMaterial3D = make_glossy_material(
		Color(1.0, 0.82, 0.22), 0.16, 0.92, Color(1.0, 0.78, 0.18), 0.9
	)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = IDOL_RADIUS * 0.85
	base_mesh.bottom_radius = IDOL_RADIUS
	base_mesh.height = 0.10
	base.mesh = base_mesh
	base.position = Vector3(0.0, -0.14, 0.0)
	base.material_override = gold_mat
	root.add_child(base)

	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = IDOL_RADIUS * 0.62
	body_mesh.height = 0.26
	body.mesh = body_mesh
	body.position = Vector3(0.0, 0.04, 0.0)
	body.material_override = gold_mat
	root.add_child(body)


func _attach_golden_aura() -> void:
	_aura_light = OmniLight3D.new()
	_aura_light.light_color = Color(1.0, 0.84, 0.25)
	_aura_light.light_energy = 2.2
	_aura_light.omni_range = 2.8
	add_child(_aura_light)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _aura_light != null and is_instance_valid(_aura_light):
		_aura_light.light_energy = 1.8 + 0.6 * sin(_age * 5.0)


func try_consume_by(fighter: Node) -> bool:
	if _consumed or fighter == null or not is_instance_valid(fighter):
		return false
	if is_thrown and fighter == last_thrower:
		return false

	if pickup_kind == "chi_idol":
		_consumed = true
		if fighter.has_method("set_chi"):
			fighter.call("set_chi", FULL_CHI_ORBS)
		elif fighter.has_method("add_chi"):
			fighter.call("add_chi", FULL_CHI_ORBS)
		_emit_sfx_with_fighter("chi_charge", global_position, fighter)
		queue_free()
		return true

	# Noodle Box: consume to heal +35 HP if fighter is below full health; otherwise allow holding/throwing!
	var current_hp: float = float(fighter.get("health")) if "health" in fighter else 100.0
	if current_hp < 99.5:
		_consumed = true
		if fighter.has_method("heal"):
			fighter.call("heal", NOODLE_HEAL_AMOUNT)
		_emit_sfx_with_fighter("noodle_eat", global_position, fighter)
		queue_free()
		return true
	return false


func on_picked_up(fighter: Node, hand_body: RigidBody3D) -> void:
	if try_consume_by(fighter):
		return
	super.on_picked_up(fighter, hand_body)


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null:
		return
	var fighter: Node = _resolve_fighter_owner(body)
	if fighter != null and holder == null:
		if is_thrown and fighter != last_thrower:
			# Thrown Noodle Box strikes the target for heavy damage!
			super._on_body_entered(body)
			return
		if not is_thrown and _age > 0.15 and not _hit_cooldowns.has(fighter.get_instance_id()):
			if try_consume_by(fighter):
				return
	super._on_body_entered(body)
