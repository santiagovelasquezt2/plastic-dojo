@tool
extends Node3D

# Measurements in the 640 x 360 opening view, in the Z = 0 fighting plane.
const PIXELS_PER_METRE := 39.0
const TRACK := [Vector2(43, 280), Vector2(104, 277), Vector2(236, 282),
	Vector2(355, 287), Vector2(501, 288), Vector2(610, 287)]
const MILL := [Vector2(227, 143), Vector2(336, 145)]
const RIGHT := [Vector2(468, 145), Vector2(557, 145)]
const ROOF := [Vector2(419, 248), Vector2(471, 238), Vector2(513, 243), Vector2(544, 254)]
const MAPS := {
	&"timber": preload("res://assets/stages/windmill/textures/timber.png"),
	&"sailwood": preload("res://assets/stages/windmill/textures/timber.png"),
	&"canvas": preload("res://assets/stages/windmill/textures/canvas.png"),
	&"sign": preload("res://assets/stages/windmill/textures/sign.png"),
	&"sky": preload("res://assets/stages/windmill/textures/sky.png"),
	&"field": preload("res://assets/stages/windmill/textures/field.png"),
	&"wheat": preload("res://assets/stages/windmill/textures/wheat.png"),
	&"petal": preload("res://assets/stages/windmill/textures/petal.png"),
}

# Vertex attributes encode painted light. Treat both attributes and texture
# samples as data to keep the same baked exposure across rendering methods.
const PAINT := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform float diffuse = 0.12;
uniform bool timber = false;
void fragment() {
	vec4 paint = textured ? texture(grain, UV) : vec4(128.0/255.0);
	if (paint.a < 0.38) { discard; }
	vec3 rgb = clamp(COLOR.rgb * paint.rgb * (255.0/128.0), vec3(0.0), vec3(1.0));
	// Ground bounce reaches into occluded wood even where the key is blocked.
	if (timber) {
		rgb += vec3(0.042, 0.025, 0.013) * (1.0 - smoothstep(0.04, 0.32, rgb.r));
	}
	vec3 linear_rgb = mix(rgb/12.92, pow((rgb+0.055)/1.055, vec3(2.4)), step(vec3(0.04045),rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * diffuse * (OUTPUT_IS_SRGB ? 1.0 : 2.0);
}
"""

@export var degrees_per_second := 50.0
var _angle := 0.0


func _ready() -> void:
	var shader := Shader.new()
	shader.code = PAINT
	for piece: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if MAPS.has(piece.name):
			mat.set_shader_parameter("grain", MAPS[piece.name])
		else:
			mat.set_shader_parameter("textured", false)
		if piece.name in [&"timber", &"sailwood", &"sign"]:
			mat.set_shader_parameter("timber", true)
		if piece.name in [&"sky", &"wheat", &"petal", &"canvas"]:
			mat.set_shader_parameter("diffuse", 0.0)
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.material_override = mat
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	_surface($Floor, TRACK, 1.0)
	_surface($MillDeck, MILL, 0.52)
	_surface($RightDeck, RIGHT, 0.52)
	_surface($ShedRoof, ROOF, 0.52)


func _physics_process(delta: float) -> void:
	_angle = wrapf(_angle + deg_to_rad(degrees_per_second) * delta, 0.0, TAU)
	$Scenery/sailwood.rotation.z = _angle
	$Scenery/canvas.rotation.z = _angle


func _point(pixel: Vector2, z: float) -> Vector3:
	return Vector3((pixel.x - 320.0) / PIXELS_PER_METRE, (280.0 - pixel.y) / PIXELS_PER_METRE, z)


func _surface(body: StaticBody3D, profile: Array, half_depth: float) -> void:
	var faces := PackedVector3Array()
	for i in range(1, profile.size()):
		var a := _point(profile[i - 1], -half_depth)
		var b := _point(profile[i], -half_depth)
		var span := Vector3.BACK * (2.0 * half_depth)
		faces.append_array([a, b, b + span, a, b + span, a + span])
	var surface := ConcavePolygonShape3D.new()
	surface.set_faces(faces)
	surface.backface_collision = false
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck not in [$MillDeck, $RightDeck, $ShedRoof]:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
