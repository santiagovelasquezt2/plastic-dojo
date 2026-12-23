@tool
extends Node3D

## Fires once per entering physics body. The match owns the outcome for a
## fighter (potentially several limb bodies), weapon or pickup.
signal water_entered(body: Node3D)

const MAPS := {
	&"sky": preload("res://assets/stages/whale_restaurant/textures/sky.png"),
	&"rock": preload("res://assets/stages/whale_restaurant/textures/rock.png"),
	&"timber": preload("res://assets/stages/whale_restaurant/textures/timber.png"),
	&"water": preload("res://assets/stages/whale_restaurant/textures/water.png"),
	&"enamel": preload("res://assets/stages/whale_restaurant/textures/enamel.png"),
}

# The GLB holds display-space lighting in COLOR_0. Read textures as data and
# convert the product once. Only the timber receives additional dynamic light.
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

@export var show_basket := true:
	set(value):
		show_basket = value
		if is_node_ready():
			$Scenery/basket.visible = value


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("grain", MAPS[&"enamel" if mesh.name == &"basket" else mesh.name])
		if mesh.name == &"timber":
			material.set_shader_parameter("diffuse_response", 0.12)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Scenery/basket.visible = show_basket
	if Engine.is_editor_hint():
		return
	_surface($Floor, 111, 506, 287, 0.65)
	_surface($LeftShelf, 10, 87, 151)
	_surface($Balcony, 259, 383, 187)
	_surface($RightLower, 463, 532, 215)
	_surface($RightUpper, 466, 536, 112)
	$WaterHazard.body_entered.connect(water_entered.emit)


# W1 projection at the Z = 0 lane, in fighter heights. Upward winding lets
# the fighter ascend through the shelves and land on their top faces.
func _surface(body: StaticBody3D, left: float, right: float, row: float, half_depth := 0.36) -> void:
	var a := Vector3((left - 320) / 38, (287 - row) / 38, -half_depth)
	var b := Vector3((right - 320) / 38, a.y, -half_depth)
	var across := Vector3.BACK * (2 * half_depth)
	var surface := ConcavePolygonShape3D.new()
	surface.backface_collision = false
	surface.set_faces([a, b, b + across, a, b + across, a + across])
	var collision := CollisionShape3D.new()
	collision.shape = surface
	body.add_child(collision)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
