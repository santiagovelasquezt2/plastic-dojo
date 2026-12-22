class_name StaffWeapon
extends WeaponBase
## 1.70 m lacquered wooden martial-arts staff: 360-degree right-stick swing & throwable.

const STAFF_LENGTH: float = 1.70
const STAFF_RADIUS: float = 0.045
const GLB_PATH: String = "res://assets/models/weapons/staff.glb"


func _ready() -> void:
	weapon_kind = "staff"
	base_damage = 14.0
	throw_damage = 19.0
	knockback_force = 12.0
	min_hit_speed = 3.8
	mass = 1.4
	linear_damp = 0.4
	angular_damp = 1.6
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


func apply_swing_input(right_stick: Vector2, hand_pos: Vector3, facing: float, dt: float) -> void:
	super.apply_swing_input(right_stick, hand_pos, facing, dt)
	if holder == null:
		return
	if right_stick.length() > 0.20:
		# Extra brisk leverage for sweeping/lifting foes with the long pole.
		var target_angle: float = atan2(right_stick.y, right_stick.x) - PI * 0.5
		var angle_err: float = wrapf(target_angle - rotation.z, -PI, PI)
		var extra_torque: float = clampf(angle_err * 28.0 - angular_velocity.z * 2.4, -38.0, 38.0)
		apply_torque(Vector3(0.0, 0.0, extra_torque))
