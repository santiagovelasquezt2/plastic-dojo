@tool
extends Node3D

# Units on the 640 x 360 P1 plate. One metre spans a fighter at Z = 0.
const SCALE_PX := 64.0
const LEFT := [Vector2(-88, 204 - 190 * 47.0 / 102), Vector2(102, 204)]
const RIGHT := [Vector2(475, 207), Vector2(665, 207 - 190 * 60.0 / 165)]
const MAPS := {
	&"wood": preload("res://assets/stages/city_park/textures/wood.png"),
	&"stone": preload("res://assets/stages/city_park/textures/stone.png"),
	&"night": preload("res://assets/stages/city_park/textures/night.png"),
	&"paper": preload("res://assets/stages/city_park/textures/paper.png"),
	&"paving": preload("res://assets/stages/city_park/textures/paving.png"),
}

# The GLB stores painted RGB as vertex data. Convert the finished product
# once in Forward+. The floor also receives the actors' moon shadows.
const PAINT := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool mapped = true;
uniform bool ground = false;
void fragment() {
	vec3 texel = mapped ? texture(grain, UV).rgb * (255.0 / 128.0) : vec3(1.0);
	vec3 rgb = clamp(COLOR.rgb * texel, vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb/12.92, pow((rgb+0.055)/1.055, vec3(2.4)), step(vec3(0.04045),rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = vec3(0.0);
	if (ground) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz);
		EMISSION = base * (OUTPUT_IS_SRGB ? 0.87 : 0.74);
		ALBEDO = base * (OUTPUT_IS_SRGB ? 0.5 : 1.0);
	}
}
"""

# Local spill stays attached to its pane or pendant as the camera moves.
const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
void fragment() {
	vec2 delta = UV - 0.5;
	vec3 c = COLOR.rgb * max(0.0, exp(-16.0 * dot(delta,delta)) - 0.0183);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c, vec3(1.85));
	ALPHA = 1.0;
}
"""


func _ready() -> void:
	var paint := Shader.new()
	paint.code = PAINT
	var spill := Shader.new()
	spill.code = HALO
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		if mesh.name == &"halo":
			material.shader = spill
			material.render_priority = -110
		else:
			material.shader = paint
			if MAPS.has(mesh.name):
				material.set_shader_parameter("grain", MAPS[mesh.name])
			else:
				material.set_shader_parameter("mapped", false)
			material.set_shader_parameter("ground", mesh.name == &"paving")
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if Engine.is_editor_hint():
		return
	_roof($LeftRoof, LEFT)
	_roof($RightRoof, RIGHT)


func _roof(body: StaticBody3D, profile: Array) -> void:
	var a := Vector3(profile[0].x - 320, 325 - profile[0].y, -36) / SCALE_PX
	var b := Vector3(profile[1].x - 320, 325 - profile[1].y, -36) / SCALE_PX
	var across := Vector3.BACK * 72.0 / SCALE_PX
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = false
	surface.set_faces([a, b, b + across, a, b + across, a + across])
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck != $LeftRoof and deck != $RightRoof:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
