extends MeshInstance3D
## One soft contact patch per shoe. Sample the sole after the rigid segments
## have moved, including when the ragdoll root remains at its spawn point.

const SHADOW := preload("res://assets/characters/contact_shadow.gdshader")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FADE_HEIGHT := 1.35
const SOLE := Vector3(0, -37, 10) * Fighter.PX

var _foot: Node3D
var _material := ShaderMaterial.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _init(foot: Node3D, sun_direction := Vector3.ZERO) -> void:
	_foot = foot
	name = "ContactShadow" + String(foot.name).right(1)
	process_physics_priority = 30
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := PlaneMesh.new()
	disc.size = Vector2(0.8, 0.96)
	mesh = disc
	_material.shader = SHADOW
	_material.set_shader_parameter("cast_direction", -Vector2(sun_direction.x, sun_direction.z))
	material_override = _material
	_ray.collision_mask = Fighter.WORLD | Fighter.PLATFORM
	_ray.hit_back_faces = false


func _physics_process(_delta: float) -> void:
	var sole := _foot.to_global(SOLE)
	_ray.from = sole + Vector3.UP * 0.12
	_ray.to = sole + Vector3.DOWN * FADE_HEIGHT
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or hit.normal.y < 0.55:
		visible = false
		return
	var ground: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var height := maxf(0.0, sole.y - ground.y)
	var spread := 1.0 + 0.35 * height
	var tangent := normal.cross(Vector3.BACK).normalized()
	var frame := Basis(tangent, normal, tangent.cross(normal))
	var previous := global_position
	global_transform = Transform3D(frame.scaled(Vector3.ONE * spread), ground + Vector3.UP * 0.014)
	_material.set_shader_parameter("strength", 0.68 * (1.0 - smoothstep(0.0, FADE_HEIGHT, height)))
	if not visible or absf(previous.y - global_position.y) > 0.25:
		reset_physics_interpolation()
	visible = true
