@tool
extends Node3D

## One notification per physics body, damage once for the whole rig.
signal water_entered(body: Node3D)

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts

# Safety limits in metres from the stage origin. No paired crossing/KO in the captures.
@export var kill_x := 16.0
@export var kill_y := -3.2

# W 6840, 1.28–1.49 m below deck. Damage is tuning.
@export var water_level := -1.38
@export var water_damage := 100
var _wet := {}

const MAPS := {
	&"sky": preload("res://assets/stages/whale_restaurant/textures/sky.png"),
	&"rock": preload("res://assets/stages/whale_restaurant/textures/rock.png"),
	&"timber": preload("res://assets/stages/whale_restaurant/textures/timber.png"),
	&"water": preload("res://assets/stages/whale_restaurant/textures/water.png"),
	&"enamel": preload("res://assets/stages/whale_restaurant/textures/enamel.png"),
}

# The GLB holds display-space lighting in COLOR_0. Read textures as data and
# convert the product once. Only the timber receives additional dynamic light.
const DISPLAY := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
vec3 display_color(vec3 color) {
	vec3 rgb = clamp(color, vec3(0.0), vec3(1.0));
	if (OUTPUT_IS_SRGB) {
		return rgb;
	}
	return mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
}
"""

const SURFACE := DISPLAY + """
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float diffuse_response = 0.0;
void fragment() {
	vec3 paint = display_color(COLOR.rgb * texture(grain, UV).rgb * (255.0 / 128.0));
	EMISSION = paint;
	ALBEDO = paint * diffuse_response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

const WATER := DISPLAY + """
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	// Recover the builder's dock coordinates from the water plane.
	vec2 p = UV * vec2(320.0, 310.0);
	vec3 waves = texture(grain, UV).rgb;
	vec3 detail = texture(grain, UV * vec2(2.3, 1.7) + 0.37).rgb;
	float swell = waves.r - 0.5;
	float ripple = waves.g + 0.45 * detail.g - 0.725;
	float crest = waves.b * (0.38 + waves.r) + 0.34 * detail.b;
	vec3 water = COLOR.rgb * (1.0 + 0.25 * swell + 0.19 * ripple);
	water += vec3(0.105, 0.105, 0.069) * crest;

	// Intersect the reflected sightline with the five pilings at z = 42.
	vec2 eye = CAMERA_POSITION_WORLD.xz * 38.0;
	float x = p.x + (eye.x - p.x) * (42.0 - p.y) / max(1.0, eye.y - p.y);
	x = x / 0.928 + 320.0 + (swell + ripple) * 11.0;
	float dx = min(min(abs(x-140.0), abs(x-233.0)), abs(x-301.0));
	dx = min(dx, min(abs(x-401.0), abs(x-489.0)));
	float shadow = (1.0 - smoothstep(2.0, 12.0, dx)) * smoothstep(33.0, 44.0, p.y);
	water *= 1.0 - shadow * (1.0 - smoothstep(45.0, 124.0, p.y)) * 0.43;

	float fog = smoothstep(2500.0, 4880.0, -p.y);
	EMISSION = display_color(mix(water, vec3(0.83, 0.78, 0.49), fog * 0.87));
	ALBEDO = vec3(0.0);
}
"""

# Local falloff keeps each flower soft as the camera moves across the stage.
const FLOWERS := DISPLAY + """
void fragment() {
	vec2 p = (UV - 0.5) * 2.8;
	float radius = length(p);
	float petals = cos(18.0 * atan(p.y, p.x + 0.00001));
	float focus = smoothstep(0.37, 0.86, COLOR.r);
	float edge = 0.87 + 0.095 * focus * petals;
	float blur = mix(0.49, 0.30, focus);
	vec3 pink = vec3(0.51, 0.215, 0.33) * (1.0 + petals * focus * 0.08);
	float center = 1.0 - smoothstep(0.09, 0.42, radius);
	EMISSION = display_color(mix(pink, vec3(0.72, 0.56, 0.18), center));
	ALBEDO = vec3(0.0);
	ALPHA = (0.70 + focus * 0.11) * (1.0 - smoothstep(edge-blur, edge+blur, radius));
}
"""

@export var show_basket := true:
	set(value):
		show_basket = value
		if is_node_ready():
			$Scenery/basket.visible = value


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > kill_x or offset.y < kill_y


func _ready() -> void:
	var surface := Shader.new()
	surface.code = SURFACE
	var water := Shader.new()
	water.code = WATER
	var flowers := Shader.new()
	flowers.code = FLOWERS
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		if mesh.name == &"flowers":
			material.shader = flowers
		else:
			material.shader = water if mesh.name == &"water" else surface
			var map_name := &"enamel" if mesh.name == &"basket" else mesh.name
			material.set_shader_parameter("grain", MAPS[map_name])
		if mesh.name == &"timber":
			material.set_shader_parameter("diffuse_response", 0.12)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Scenery/basket.visible = show_basket
	if Engine.is_editor_hint():
		return
	process_physics_priority = 1
	_surface($Floor, 111, 506, 287, 0.65)
	_surface($LeftShelf, 10, 87, 151)
	_surface($Balcony, 259, 383, 187)
	_surface($RightLower, 463, 532, 215)
	_surface($RightUpper, 466, 536, 112)
	# G 11025 rock cap, W 6185 eave and build_stage_whale.py silhouette.
	_ledge("RockCap", [Vector2(55, 255), Vector2(105, 255)])
	_ledge("WhaleRoof", [Vector2(212, 84), Vector2(260, 89), Vector2(308, 75),
		Vector2(355, 45), Vector2(403, 6)])
	_ledge("WhaleBack", [Vector2(149, -9), Vector2(259, -11), Vector2(324, 6),
		Vector2(364, 11), Vector2(401, -8)])
	$WaterHazard.collision_mask = Contacts.TARGETS
	var volume: CollisionShape3D = $WaterHazard/WaterVolume
	volume.position.y = water_level / ActiveRagdollFighter.H - volume.shape.size.y * 0.5
	water_entered.connect(_on_water_entered)
	$WaterHazard.body_entered.connect(water_entered.emit)


func _ledge(label: String, pixels: Array) -> void:
	var ledge := StaticBody3D.new()
	ledge.name = label
	ledge.collision_layer = 2
	ledge.collision_mask = 0
	ledge.add_to_group(&"one_way_platform")
	add_child(ledge)
	var trace := []
	for pixel in pixels:
		trace.append(Vector2(pixel.x - 320, 287 - pixel.y) / 38.0)
	Contacts.strip(ledge, trace, 0.36)


func _water_y() -> float:
	return global_position.y + water_level * scale.y / ActiveRagdollFighter.H


func _on_water_entered(body: Node3D) -> void:
	if not body is RigidBody3D:
		return
	var fighter := body.get_parent() as ActiveRagdollFighter
	var id := fighter.get_instance_id() if fighter else body.get_instance_id()
	if _wet.has(id):
		return
	_wet[id] = true
	var point := body.global_position
	point.y = _water_y()
	_splash(point)
	if fighter and fighter.health > 0:
		fighter.receive_hit(fighter, water_damage, fighter._velocity() * 0.35, false)


func _splash(point: Vector3) -> void:
	var spray := CPUParticles3D.new()
	spray.name = "Splash"
	spray.one_shot = true
	spray.amount = 24
	spray.lifetime = 0.45
	spray.explosiveness = 0.94
	spray.direction = Vector3.UP
	spray.spread = 55
	spray.initial_velocity_min = 2
	spray.initial_velocity_max = 4.5
	spray.gravity = Vector3.DOWN * 16
	spray.color = Color(0.7, 0.95, 1)
	var drop := SphereMesh.new()
	drop.radius = 0.025
	drop.height = 0.08
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	drop.material = material
	spray.mesh = drop
	spray.position = to_local(point)
	add_child(spray)
	get_tree().create_timer(0.55, false, true).timeout.connect(spray.queue_free)


func _physics_process(_dt: float) -> void:
	if Engine.is_editor_hint():
		return
	Contacts.update_actors(self)
	var submerged := {}
	for body: Node3D in $WaterHazard.get_overlapping_bodies():
		if not body is RigidBody3D:
			continue
		var fighter := body.get_parent() as ActiveRagdollFighter
		submerged[fighter.get_instance_id() if fighter else body.get_instance_id()] = true
		var depth := maxf(_water_y() - body.global_position.y, 0.0)
		var lift := Vector3.UP * minf(36.0, 95.0 * depth)
		body.apply_central_force((lift - body.linear_velocity * 6.0) * body.mass)
	_wet = submerged


func _surface(body: StaticBody3D, left: float, right: float, row: float, half_depth := 0.36) -> void:
	var y := (287 - row) / 38
	Contacts.strip(body, [Vector2((left - 320) / 38, y), Vector2((right - 320) / 38, y)], half_depth)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
