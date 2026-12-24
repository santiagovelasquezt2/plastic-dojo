@tool
extends Node3D

# 45 px per 1.70 m fighter at Z = 0. The stone fan is upstage of the
# moss track. Vertical pairs define the solid risers at each end.
const PIXELS_PER_METRE := 45.0 / 1.7
# Bounds are tuning values in stage-local units, beyond the stone walls.
@export var kill_x := 13.0
@export var kill_y := -3.4
const TRACK := [
	Vector2(0, 209), Vector2(92, 209), Vector2(92, 273), Vector2(140, 273),
	Vector2(140, 297), Vector2(160, 301), Vector2(220, 317), Vector2(264, 328),
	Vector2(304, 330), Vector2(409, 330), Vector2(454, 325), Vector2(484, 317),
	Vector2(515, 312), Vector2(515, 241), Vector2(640, 241),
]
const BEAM := [Vector2(234, 201), Vector2(372, 201)]

const MAPS := {
	&"inclined": preload("res://assets/stages/staring_forest/textures/inclined.png"),
	&"upright": preload("res://assets/stages/staring_forest/textures/upright.png"),
	&"foliage": preload("res://assets/stages/staring_forest/textures/foliage.png"),
	&"grain": preload("res://assets/stages/staring_forest/textures/grain.png"),
	&"haze": preload("res://assets/stages/staring_forest/textures/haze.png"),
	&"moss": preload("res://assets/stages/staring_forest/textures/moss.png"),
}

# The baked relief and vertex lighting are display values. Sample as data
# and convert once for linear rendering. The moss also receives live shadows.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D paint : filter_linear_mipmap, repeat_enable;
uniform float gain = 1.0;
uniform float diffuse = 0.0;
// Close cameras (the tight F3 plate) read the lit stone about 20% brighter
// than the wide plate. Treat it as exposure keyed to the camera's distance
// from the fighting plane: full lift inside 12 m, none beyond 17 m, so the
// 21.6 m wide view is untouched.
uniform float close_lift = 0.16;
void fragment() {
	float lift = 1.0 + close_lift * clamp((17.0 - INV_VIEW_MATRIX[3].z) / 5.0, 0.0, 1.0);
	vec4 texel = texture(paint, UV);
	if (texel.a < 0.42) { discard; }
	vec3 rgb = clamp(texel.rgb * COLOR.rgb * gain * lift, vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * diffuse * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for piece: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("paint", MAPS[piece.name])
		if piece.name in [&"grain", &"foliage"]:
			mat.set_shader_parameter("gain", 255.0 / 128.0)
		elif piece.name == &"moss":
			mat.set_shader_parameter("diffuse", 0.24)
		piece.material_override = mat
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not Engine.is_editor_hint():
		# Forest alone is already authored in metres. The multiplayer stage
		# selector applies the fighter-height conversion to every scene.
		scale = Vector3.ONE
		var path := PackedVector2Array()
		for pixel in TRACK:
			var point := _point(pixel, 0)
			path.append(Vector2(point.x, point.y))
		StageContacts.floor_slabs($Floor, path, 1.0)
		add_child(StageContacts.new())
		StageContacts.platform($Beam, _point(BEAM[0], 0), _point(BEAM[1], 0), 0.62)
		# Stepping branches put the beam within one more ordinary jump.
		_branch("LeftBranch", Vector2(168, 259), Vector2(222, 256))
		_branch("RightBranch", Vector2(391, 257), Vector2(436, 259))


func _point(pixel: Vector2, z: float) -> Vector3:
	return Vector3((pixel.x - 320.0) / PIXELS_PER_METRE, (330.0 - pixel.y) / PIXELS_PER_METRE, z)


func _branch(label: String, start: Vector2, end: Vector2) -> void:
	var a := _point(start, 0)
	var b := _point(end, 0)
	var branch := StageContacts.new_deck(self, label)
	StageContacts.platform(branch, a, b, 0.42)
	var limb := MeshInstance3D.new()
	var timber := CylinderMesh.new()
	timber.top_radius = 0.10
	timber.bottom_radius = 0.14
	timber.height = a.distance_to(b)
	limb.mesh = timber
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("725033")
	limb.material_override = bark
	limb.rotation.z = atan2(b.y - a.y, b.x - a.x) - PI / 2
	limb.position = (a + b) / 2 + Vector3.DOWN * 0.12
	branch.add_child(limb)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)


# Shared by the four arenas. Keep thin, upward-only triangles on layer 2
# for the fighter's hand rays. Layer 1 ground has a solid interior instead.
class StageContacts extends Node:
	static func new_deck(stage: Node3D, label: String) -> StaticBody3D:
		var deck := StaticBody3D.new()
		deck.name = label
		deck.collision_layer = 2
		deck.collision_mask = 0
		deck.add_to_group(&"one_way_platform")
		stage.add_child(deck)
		return deck

	static func platform(deck: StaticBody3D, start: Vector3, end: Vector3, depth: float) -> void:
		var a := start + Vector3.FORWARD * depth
		var b := end + Vector3.FORWARD * depth
		var across := Vector3.BACK * (2 * depth)
		var top := ConcavePolygonShape3D.new()
		# Acrobatics reads the first and last vertices as the grip endpoints.
		top.set_faces([a, b, b + across, a + across, a, b + across])
		top.backface_collision = false
		var collision := CollisionShape3D.new()
		collision.shape = top
		deck.add_child(collision)

	static func floor_slabs(body: StaticBody3D, path: PackedVector2Array, depth: float) -> void:
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if a.x == b.x:
				# The taller adjacent slab supplies the vertical riser.
				continue
			# Continue adjoining slopes below concave seams. A large prop
			# straddling a joint must not see an interior vertical wall.
			var slope := (b - a) / (b.x - a.x)
			if i > 1 and (a - path[i - 2]).cross(slope) > 0:
				a -= slope * minf(0.45, a.x - path[i - 2].x)
			if i + 1 < path.size() and slope.cross(path[i + 1] - b) > 0:
				b += slope * minf(0.45, path[i + 1].x - b.x)
			var vertices := PackedVector3Array()
			for end in [a, b]:
				for z in [-depth, depth]:
					vertices.append(Vector3(end.x, end.y, z))
					vertices.append(Vector3(end.x, -1.25, z))
			var slab := ConvexPolygonShape3D.new()
			slab.margin = 0.001
			slab.points = vertices
			var shape := CollisionShape3D.new()
			shape.shape = slab
			body.add_child(shape)

	func _ready() -> void:
		# Run after the fighter's narrow standing probe and mode scoring.
		process_physics_priority = 30

	func _physics_process(dt: float) -> void:
		var stage := get_parent() as Node3D
		for f: ActiveRagdollFighter in get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
			if f.get_world_3d() != stage.get_world_3d() or not f.can_process() or f.health <= 0:
				continue
			var p := f.pelvis.global_position
			var local := stage.to_local(p)
			if local.y < stage.kill_y or absf(local.x) > stage.kill_x:
				f._interrupt()
				f.health = 0
				f.impact.emit(true)
				f.combat_cue.emit(&"ko", p)
				continue

			# A fast descent can skip the pelvis probe's 22 cm window.
			# Keep prone limbs and compressed landings on the upper face,
			# without catching a rising jumper, a hanging arm or a drop.
			var support := false
			if f._drop_time <= 0 and not is_instance_valid(f.grip):
				var ray := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 1.65, 2)
				var hit := stage.get_world_3d().direct_space_state.intersect_ray(ray)
				if not hit.is_empty() and hit.collider.get_parent() == stage:
					var clearance: float = p.y - hit.position.y
					var retained := f.pelvis.get_collision_mask_value(2) and clearance < 0.93
					support = retained or (clearance >= 0.71 and f.pelvis.linear_velocity.y < 0.5)
					# Extend standing recovery below the fighter's probe cutoff
					# only for an existing contact, never while passing through.
					if retained and clearance < 0.71 and (not f.knocked_down or f._down_time <= 0):
						var lift := clampf(20 + (0.795 - clearance) * 180 - f._velocity().y * 20, 0, 90)
						f._push(Vector3.UP * lift * dt)
			for part: RigidBody3D in f.bodies.values():
				if part.get_collision_mask_value(2) != support:
					part.set_collision_mask_value(2, support)
