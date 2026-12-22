extends MeshInstance3D
## Grounded & airborne drop-shadow patch beneath each plastic ragdoll fighter.
## Anchors standing soles on the deck and projects a height-attenuated shadow
## onto floors and one-way platforms below jumping, juggling, or tumbling figures.

const BASE_SIZE := Vector2(1.16, 0.72)
const SURFACE_OFFSET: float = 0.012
const MAX_SHADOW_HEIGHT: float = 8.5
const FOOT_RADIUS_MARGIN: float = 0.14
const SNAP_HEIGHT_THRESHOLD: float = 0.35
const SURFACE_MASK: int = RagdollFighter.LAYER_WORLD | RagdollFighter.LAYER_ONEWAY

@onready var fighter := get_parent() as RagdollFighter

var _last_surface_y: float = 0.0
var _has_surface: bool = false


func _ready() -> void:
	var patch := PlaneMesh.new()
	patch.size = BASE_SIZE
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/contact_shadow.gdshader")
	patch.material = ink
	mesh = patch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


func _physics_process(_dt: float) -> void:
	if fighter == null or not is_instance_valid(fighter) or not fighter.is_alive:
		_has_surface = false
		hide()
		return

	var focus: Vector3 = fighter.get_focus_position()
	var shadow_x: float = focus.x
	var lowest_y: float = focus.y - 0.95
	var span_x: float = 0.55

	var bodies: Array[RigidBody3D] = fighter.get_ragdoll_bodies()
	var exclude_rids: Array[RID] = []
	if not bodies.is_empty():
		var min_x: float = INF
		var max_x: float = -INF
		var sum_x: float = 0.0
		var valid_count: int = 0
		lowest_y = INF
		for body in bodies:
			if body == null or not is_instance_valid(body):
				continue
			exclude_rids.append(body.get_rid())
			var bpos: Vector3 = body.global_position
			min_x = minf(min_x, bpos.x)
			max_x = maxf(max_x, bpos.x)
			sum_x += bpos.x
			lowest_y = minf(lowest_y, bpos.y)
			valid_count += 1
		if valid_count > 0:
			var centroid_x: float = sum_x / float(valid_count)
			shadow_x = lerpf(focus.x, centroid_x, 0.35 if fighter.is_grounded() else 0.65)
			span_x = max_x - min_x
		else:
			lowest_y = focus.y - 0.95

	var found_surface: bool = false
	var surface_y: float = fighter._ground_y

	var world: World3D = get_world_3d()
	if world != null and world.direct_space_state != null:
		var ray_start_y: float = minf(focus.y + 0.15, lowest_y + 0.28)
		if fighter.is_grounded():
			ray_start_y = maxf(ray_start_y, fighter._ground_y + 0.25)
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(shadow_x, ray_start_y, 0.0),
			Vector3(shadow_x, ray_start_y - MAX_SHADOW_HEIGHT, 0.0),
			SURFACE_MASK
		)
		query.exclude = exclude_rids
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			surface_y = (hit["position"] as Vector3).y
			found_surface = true

	if not found_surface and fighter.is_grounded() and not fighter.is_grabbed():
		surface_y = fighter._ground_y
		found_surface = true

	if not found_surface:
		_has_surface = false
		hide()
		return

	var clearance: float = 0.0 if fighter.is_grounded() else maxf(0.0, lowest_y - surface_y - FOOT_RADIUS_MARGIN)
	var height_t: float = clampf(clearance / MAX_SHADOW_HEIGHT, 0.0, 1.0)
	var sprawl: float = clampf((span_x - 0.55) / 1.15, 0.0, 1.0)

	var sx: float = lerpf(1.0 + 0.32 * sprawl, 0.50, height_t)
	var sz: float = lerpf(1.0 + 0.12 * sprawl, 0.50, height_t)
	scale = Vector3(sx, 1.0, sz)
	transparency = lerpf(0.0, 0.66, pow(height_t, 0.82))

	var target_pos := Vector3(shadow_x, surface_y + SURFACE_OFFSET, 0.0)
	var tier_jump: bool = (not _has_surface) or absf(surface_y - _last_surface_y) > SNAP_HEIGHT_THRESHOLD
	_last_surface_y = surface_y
	_has_surface = true

	global_position = target_pos
	global_rotation = Vector3.ZERO
	if not visible or tier_jump:
		reset_physics_interpolation()
		show()
