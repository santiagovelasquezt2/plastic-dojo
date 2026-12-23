@tool
extends Node3D

# The common front plane is z = 0. Fighters constrain their own Z motion.
const PATH := [
	Vector2(-4.0, 0.35), Vector2(-3.33, 0.25), Vector2(-2.5, 0.1),
	Vector2(-1.67, 0.03), Vector2(-0.75, 0.02), Vector2.ZERO,
	Vector2(0.75, 0.08), Vector2(1.5, 0.17), Vector2(2.67, 0.18), Vector2(3.67, 0.22)
]
const LOWER := [Vector2(-2.45, 1.65), Vector2(-1.465, 1.52), Vector2(-0.48, 1.48)]
const UPPER := [Vector2(0.45, 2.28), Vector2(1.46, 2.4), Vector2(2.47, 2.52)]

const MAPS := {
	&"bark": preload("res://assets/stages/glade/textures/bark.png"),
	&"dirt": preload("res://assets/stages/glade/textures/dirt.png"),
	&"leaf": preload("res://assets/stages/glade/textures/leaf.png"),
	&"moss": preload("res://assets/stages/glade/textures/moss.png"),
	&"plaque": preload("res://assets/stages/glade/textures/plaque.png"),
	&"sky": preload("res://assets/stages/glade/textures/sky.png"),
	&"stone": preload("res://assets/stages/glade/textures/stone.png"),
	&"timber": preload("res://assets/stages/glade/textures/timber.png"),
	&"water": preload("res://assets/stages/glade/textures/water.png"),
}

# Map channels are data. Convert the painted display values once for Forward+.
# Emission holds the baked bounce. Low diffuse reflectance retains moving shadows.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool mapped = true;
uniform float response = 0.16;
void vertex() {
	// Restore the survey projection as the eye rises to the lower tread.
	// The underside correction is stored in metres in the GLB's alpha channel.
	// Both the offset and the fade thresholds are in local fighter heights.
	float eye_height = (CAMERA_POSITION_WORLD.y - NODE_POSITION_WORLD.y) / length(MODEL_MATRIX[1].xyz);
	VERTEX.x += (1.0 - COLOR.a) * (1.0 - smoothstep(0.73, 1.48, eye_height));
}
void fragment() {
	vec4 sample_rgba = mapped ? texture(grain, UV) : vec4(0.502,0.502,0.502,1.0);
	if (sample_rgba.a < 0.38) { discard; }
	vec3 rgb = clamp(COLOR.rgb * sample_rgba.rgb * (255.0/128.0), vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055)/1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

@export var four_player_opening := false


func _ready() -> void:
	_paint_scenery()
	if Engine.is_editor_hint():
		return
	if four_player_opening:
		$SpawnP1.position = Vector3(3.55, 0.2152, 0)
		$SpawnP2.position = Vector3(-3.62, 0.293284, 0)
	_strip($Floor, PATH, 1.0)
	_strip($LowerDeck, LOWER, 0.63)
	_strip($UpperDeck, UPPER, 0.63)


func _paint_scenery() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if mesh.name == &"solid":
			mat.set_shader_parameter("mapped", false)
		else:
			mat.set_shader_parameter("grain", MAPS[mesh.name])
		if mesh.name in [&"sky", &"stone", &"water"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mat.set_shader_parameter("response", 0.0)
		elif mesh.name == &"moss":
			mat.set_shader_parameter("response", 0.055)
		mesh.material_override = mat


# Clockwise triangles face up. Single-sided concave surfaces allow rising
# through the treads. For a deliberate drop, ignore the supporting body until
# the fighter clears the surface, preserving collisions with the other deck.
func _strip(body: StaticBody3D, trace: Array, half_depth: float) -> void:
	var triangles := PackedVector3Array()
	for i in range(1, trace.size()):
		var a := Vector3(trace[i-1].x, trace[i-1].y, -half_depth)
		var b := Vector3(trace[i].x, trace[i].y, -half_depth)
		var depth := Vector3.BACK * (2.0 * half_depth)
		triangles.append_array([a, b, b + depth, a, b + depth, a + depth])
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = false
	surface.set_faces(triangles)
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck != $LowerDeck and deck != $UpperDeck:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
