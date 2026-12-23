@tool
extends Node3D

# One metre per fighter height, centred on the active picture in Village V1.
# The endpoints outside the measured bank and right rocks are estimates.
const FLOOR_TRACE := [
	Vector2(-7.2, 1.0), Vector2(-6.775, 0.925), Vector2(-5.7, 0.625),
	Vector2(-4.825, 0.225), Vector2(-4.15, 0), Vector2(0.95, 0.1),
	Vector2(5.45, 0.275), Vector2(7.2, 0.55)
]
const MAPS := {
	&"bark": preload("res://assets/stages/village/textures/bark.png"),
	&"stone": preload("res://assets/stages/village/textures/stone.png"),
	&"grass": preload("res://assets/stages/village/textures/grass.png"),
	&"bronze": preload("res://assets/stages/village/textures/bronze.png"),
	&"sky": preload("res://assets/stages/village/textures/sky.png"),
}

# The GLB holds display-space lighting in COLOR_0. Read textures as data and
# convert the product once. Only the ground receives additional dynamic light.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float diffuse_response = 0.0;
void fragment() {
	vec3 rgb = clamp(COLOR.rgb * texture(grain, UV).rgb * (255.0 / 128.0), vec3(0.), vec3(1.));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 paint = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = paint;
	ALBEDO = paint * diffuse_response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("grain", MAPS[mesh.name])
		if mesh.name == &"grass":
			material.set_shader_parameter("diffuse_response", 0.18)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not Engine.is_editor_hint():
		_build_floor()


func _build_floor() -> void:
	# A single continuous, upward-facing Jolt surface across the Z = 0 lane.
	# The temple roofs are on the far hillside, outside the fighting plane.
	var faces := PackedVector3Array()
	var across := Vector3.BACK * 2.0
	for i in range(1, FLOOR_TRACE.size()):
		var a := Vector3(FLOOR_TRACE[i - 1].x, FLOOR_TRACE[i - 1].y, -1)
		var b := Vector3(FLOOR_TRACE[i].x, FLOOR_TRACE[i].y, -1)
		faces.append_array([a, b, b + across, a, b + across, a + across])
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = false
	surface.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = surface
	$Floor.add_child(collision)
