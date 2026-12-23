@tool
extends Node3D

# 45 px per 1.70 m fighter at Z = 0. The stone fan is upstage of the
# moss track. Vertical pairs define the solid risers at each end.
const PIXELS_PER_METRE := 45.0 / 1.7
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
void fragment() {
	vec4 texel = texture(paint, UV);
	if (texel.a < 0.42) { discard; }
	vec3 rgb = clamp(texel.rgb * COLOR.rgb * gain, vec3(0.0), vec3(1.0));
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
		_build_surface($Floor, TRACK, 1.0)
		_build_surface($Beam, BEAM, 0.62)


func _point(pixel: Vector2, z: float) -> Vector3:
	return Vector3((pixel.x - 320.0) / PIXELS_PER_METRE, (330.0 - pixel.y) / PIXELS_PER_METRE, z)


func _build_surface(body: StaticBody3D, profile: Array, half_depth: float) -> void:
	var triangles := PackedVector3Array()
	var depth := Vector3.BACK * (2.0 * half_depth)
	for i in range(1, profile.size()):
		var a := _point(profile[i - 1], -half_depth)
		var b := _point(profile[i], -half_depth)
		triangles.append_array([a, b, b + depth, a, b + depth, a + depth])
	var surface := ConcavePolygonShape3D.new()
	surface.set_faces(triangles)
	surface.backface_collision = false
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck != $Beam:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
