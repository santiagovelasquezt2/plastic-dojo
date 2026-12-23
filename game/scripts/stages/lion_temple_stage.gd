@tool
extends Node3D

# Coordinates on the L1 fighting plane. The lens is level with row 180.
const H := 46.25
const SIDE_Y := 84.0 / H
const BRIDGE_Y := 155.0 / H
const LIMIT := 283.0 / H
const PIVOT := Vector3(-12, 141, 0) / H
const ARM := 123.0 / H
const ANGLE := 0.676
const STONE := preload("res://assets/stages/lion_temple/textures/stone.png")
const CARVING := preload("res://assets/stages/lion_temple/textures/carving.png")
const METAL := preload("res://assets/stages/lion_temple/textures/metal.png")
const SKY := preload("res://assets/stages/lion_temple/textures/sky.png")

# Vertex colours are baked in display space. Convert to linear once on
# Forward+. The light term lets the fighters cast shadows across the tiles.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float texture_amount = 1.0;
uniform float response = 0.0;
uniform bool falling = false;
void vertex() {
	if (falling) {
		float t = TIME * 0.38;
		float origin = (329.0 - (1.0 - UV.y) * 360.0) / 46.25;
		VERTEX.y += mod(origin - t + 0.45, 7.9) - 0.45 - origin;
		VERTEX.x += 0.29 * sin(3.2*t + VERTEX.z * 1.6 + VERTEX.x);
	}
}
void fragment() {
	vec3 pattern = texture(grain, UV).rgb * (255.0 / 128.0);
	vec3 rgb = clamp(COLOR.rgb * mix(vec3(1.0), pattern, texture_amount), vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

@export var swing_enabled := true
# At 60 fps the 15-frame reference capture catches the rightmost deflection.
var _elapsed := -0.25
var _frequency := sqrt(float(ProjectSettings.get_setting("physics/3d/default_gravity")) / ARM)


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var grain := STONE
		match mesh.name:
			&"sky":
				grain = SKY
			&"lions", &"guards":
				grain = CARVING
			&"pendulum":
				grain = METAL
			&"pagoda":
				mat.set_shader_parameter("texture_amount", 0.0)
			&"petals":
				mat.set_shader_parameter("falling", true)
			&"deck", &"floor":
				mat.set_shader_parameter("response", 0.12)
		mat.set_shader_parameter("grain", grain)
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pose(ANGLE)
	if Engine.is_editor_hint():
		return
	_surface($Floor, -LIMIT, LIMIT, 0.0, 1.0)
	_surface($LeftShelf, -227.0/H, -99.0/H, SIDE_Y, 0.65)
	_surface($RightShelf, 99.0/H, 227.0/H, SIDE_Y, 0.65)
	_surface($Bridge, -88.0/H, 88.0/H, BRIDGE_Y, 0.65)
	$Scenery/pendulum.reset_physics_interpolation()
	$Pendulum.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not swing_enabled:
		return
	_elapsed += delta
	_pose(ANGLE * cos(_elapsed * _frequency))


func _pose(angle: float) -> void:
	var pose := Transform3D(Basis(Vector3.BACK, angle), PIVOT)
	$Scenery/pendulum.transform = pose
	$Pendulum.transform = pose


func _surface(body: StaticBody3D, left: float, right: float, y: float, depth: float) -> void:
	var a := Vector3(left, y, -depth)
	var b := Vector3(right, y, -depth)
	var across := Vector3.BACK * (2.0 * depth)
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = false
	surface.set_faces([a, b, b + across, a, b + across, a + across])
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck not in [$LeftShelf, $RightShelf, $Bridge]:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
