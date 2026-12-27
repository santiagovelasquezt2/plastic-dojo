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

# The wheel is drawn in the timber and enamel batches. Its wood and iron turn
# about the hub in the vertex stage, and the painted light is taken off at the
# drawn place and put back at the turned place, so the shade of the balcony
# and of the brace stay where they are. wet_oak() and worn() are the finishes
# of tools/blender/build_stage_whale.py, on its 640x360 plate (y down).
const SURFACE := DISPLAY + """
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float diffuse_response = 0.0;
uniform float wheel_reach = 0.0;
uniform float wheel_turn = 0.0;
uniform bool wheel_iron = false;
uniform vec3 wheel_hub;
uniform vec2 wheel_depth;
uniform float wheel_unit = 1.0;
float wet_oak(vec2 p, vec3 n, float figure) {
	float glint = pow(max(0.0, 0.74 * n.x - 0.65 * n.y + 0.25 * n.z), 19.0);
	float edge = pow(max(0.0, -0.56 * n.x - 0.79 * n.y + 0.25 * n.z), 12.0);
	float light = clamp((p.y - 202.0 + 0.07 * (p.x - 328.0)) / 34.0, 0.0, 1.0);
	float band = (p.y - 260.0 + 0.31 * (p.x - 295.0)) / 11.0;
	float shade = (0.30 + 0.70 * light) * (1.0 - 0.40 * exp(-band * band));
	return shade * (0.75 - 0.21 * n.y + 0.11 * n.z + figure + 0.94 * glint + 0.58 * edge);
}
float worn(vec3 n, float grit) {
	float rim = pow(max(0.0, -0.5 * n.x - 0.83 * n.y + 0.25 * n.z), 8.0);
	return (0.73 - 0.30 * n.y + 0.12 * n.z + 0.75 * rim + grit) * (1.0 - 0.57 * max(0.0, n.y));
}
void vertex() {
	vec3 arm = VERTEX - wheel_hub;
	if (dot(arm.xy, arm.xy) < wheel_reach * wheel_reach && arm.z > wheel_depth.x && arm.z < wheel_depth.y) {
		float c = cos(wheel_turn);
		float s = sin(wheel_turn);
		mat2 spin = mat2(vec2(c, s), vec2(-s, c));
		vec2 turned = spin * arm.xy;
		vec2 facing = spin * NORMAL.xy;
		// The model's normals point into the wood. The plate has y down.
		vec3 n0 = vec3(-NORMAL.x, NORMAL.y, -NORMAL.z);
		vec3 n1 = vec3(-facing.x, facing.y, -NORMAL.z);
		vec2 lift = vec2(wheel_hub.x, 107.0 / 38.0 - wheel_hub.y);
		vec3 p0 = vec3(lift + vec2(arm.x, -arm.y), arm.z) / wheel_unit + vec3(320.0, 180.0, 0.0);
		vec2 p1 = (lift + vec2(turned.x, -turned.y)) / wheel_unit + vec2(320.0, 180.0);
		if (wheel_iron) {
			float grit = 0.07 * sin(3.1 * p0.x + p0.y) * cos(1.8 * p0.z - p0.y);
			COLOR.rgb *= worn(n1, grit) / worn(n0, grit);
		} else {
			float figure = 0.10 * sin(p0.y * 0.62 + p0.x * 0.49) + 0.11 * cos(p0.x * 2.1 - 0.66 * p0.y);
			COLOR.rgb *= wet_oak(p1, n1, figure) / wet_oak(p0.xy, n0, figure);
		}
		VERTEX.xy = wheel_hub.xy + turned;
		NORMAL.xy = facing;
	}
}
void fragment() {
	vec3 paint = display_color(COLOR.rgb * texture(grain, UV).rgb * (255.0 / 128.0));
	EMISSION = paint;
	ALBEDO = paint * diffuse_response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

# Pits in the lacquer break up the broad skylight painted on the carving.
# The UVs wrap with the body, keeping the reflected flecks on the surface.
const LACQUER := DISPLAY + """
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 uv = vec2(UV.x + UV.y * 0.44, UV.y * 2.25);
	float pit = texture(grain, uv).r - 0.5;
	float ripple = texture(grain, uv * 2.16 + 0.32).r - 0.5;
	float gloss = smoothstep(0.31, 0.65, COLOR.g);
	float grain_light = pit + 0.64 * ripple;
	float chip = texture(grain, uv * 0.67 + ripple * 0.038).r - 0.5;
	float pits = texture(grain, vec2(uv.x + uv.y * 0.29, uv.y) * 1.54).r - 0.5;
	vec3 color = COLOR.rgb * (1.0 + 0.32 * grain_light + 0.34 * chip);
	// The small pale reflection over the ribs breaks up over pitted enamel.
	// Keep the grazing highlight broad and amber on the taper into the tail.
	vec3 N = normalize(NORMAL + vec3(pit, ripple, 0.0) * 0.67);
	vec3 key = normalize((VIEW_MATRIX * vec4(-0.29, -0.70, 0.65, 0.0)).xyz);
	float shine = pow(max(0.0, dot(reflect(-VIEW, N), key)), 32.0);
	// Pitted varnish interrupts the cool sky reflection above the ribs.
	float sky = smoothstep(0.38, 0.68, COLOR.b);
	float glint = smoothstep(0.035, 0.14, chip - 0.55 * ripple);
	color += sky * (glint * 0.14 + 0.33 * grain_light + 0.77 * pits) * vec3(1.0, 0.97, 0.83);
	float flecks = smoothstep(0.11, 0.23, grain_light);
	color += gloss * (0.28 * grain_light + 0.071 * flecks + 0.13 * shine) * vec3(1.0, 0.96, 0.74);
	EMISSION = display_color(color);
	ALBEDO = vec3(0.0);
}
"""

const GLASS := DISPLAY + """
uniform bool cable = false;
void fragment() {
	EMISSION = display_color(COLOR.rgb);
	ALBEDO = vec3(0.0);
	float facing = min(1.0, abs(dot(NORMAL, VIEW)));
	// The fine cable fades into the haze at its edges.
	ALPHA = cable ? 0.135 * facing : 0.26 + 0.32 * pow(1.0 - facing, 3.0);
}
"""

const WATER := DISPLAY + """
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform mat4 world_to_stage;
void fragment() {
	// UVs map to the water plane in dock units. Low, broad swells break up
	// the sky reflection without turning the sea into horizontal stripes.
	vec2 p = UV * vec2(320.0, 310.0);
	vec3 waves = texture(grain, UV).rgb;
	float swell = waves.r - 0.5;
	float ripple = waves.g - 0.5;
	float depth = smoothstep(42.0, 440.0, -p.y);
	vec2 eye = (world_to_stage * vec4(CAMERA_POSITION_WORLD, 1.0)).xz * 38.0;
	float close_up = 1.0 - smoothstep(270.0, 570.0, eye.y);
	vec3 water = COLOR.rgb * (1.0 + 0.126 * swell + 0.072 * ripple);
	water += vec3(0.040, 0.043, 0.032) * waves.b;
	// Sparse glints on ripples in the shallows.
	float broken = texture(grain, UV * vec2(1.9, 2.5) + vec2(swell*0.07, ripple*0.09)).b;
	float glints = 1.0 + 1.58 * close_up + 1.21 * smoothstep(50.0, 225.0, -p.y);
	water += vec3(0.074, 0.075, 0.058) * broken * glints;
	// Narrow wind ripples viewed across the water. Fade them into the mist.
	vec3 chop = texture(grain, UV * vec2(0.88, 4.8) + vec2(ripple, swell) * 0.018).rgb;
	float rough = 1.0 - smoothstep(260.0, 930.0, -p.y);
	water += (chop.r - 0.5) * rough * vec3(0.041, 0.048, 0.038);
	water += chop.b * rough * vec3(0.057, 0.064, 0.048);
	// Intersect a reflected ray with the post line, spreading the footprint
	// with distance from each wet foot. Do the same for both rock banks.
	float run = max(0.0, p.y - 36.0);
	float slope = (p.x - eye.x) / max(1.0, eye.y - p.y);
	float drift = (swell + 0.6 * ripple) * (3.0 + 0.23 * run);
	float x = (p.x + slope * run) / 0.937 + 320.0 + drift;
	float dx = min(min(abs(x-139.0), abs(x-234.0)), abs(x-301.0));
	dx = min(dx, min(abs(x-403.0), abs(x-491.0)));
	float width = 6.2 + 0.29 * run;
	float post = exp(-pow(dx / width, 2.0)) * smoothstep(26.0, 39.0, p.y);
	post *= exp(-run / 39.0);
	vec2 bank_x = (p.x + slope * (p.y - vec2(60.0, 110.0))) / vec2(0.895, 0.807) + 320.0 + drift;
	vec2 delta = (bank_x - vec2(82.0, 556.0)) / vec2(43.0, 59.0);
	vec2 rock = exp(-delta * delta) * smoothstep(vec2(26.0, 46.0), vec2(61.0, 107.0), vec2(p.y));
	float reflectance = min(1.0, 0.67 * post + dot(rock, vec2(0.51, 0.61)));
	water = mix(water, vec3(0.072, 0.091, 0.076), reflectance);
	water = mix(water, vec3(0.22, 0.36, 0.30), 0.088 * (1.0 - depth));
	float fog = smoothstep(2680.0, 5190.0, -p.y + 230.0 * swell);
	EMISSION = display_color(mix(water, vec3(0.84, 0.78, 0.49), fog * 0.72));
	ALBEDO = vec3(0.0);
}
"""

# 0q06WJR4-4k W 6840-6927 (228.2-231.1 s): the spokes of the water wheel pass
# clockwise behind the brace, 2.30 +/- 0.25 of them each second. The wheel is
# sight only. That take does not resolve the shaft speed or the spoke count,
# so the pass rate is held with the ten spokes of this model.
const WHEEL_SPOKES := 10
@export var wheel_spoke_rate := 2.30
## Clockwise turn of the drawn wheel from its modelled pose, in degrees.
var wheel_degrees := 0.0
# build_stage_whale.py wheel(): hub at plate pixel (328, 247) on layer 2.13.
const WHEEL_LAYER := 2.13
const WHEEL_UNIT := (1.0 + WHEEL_LAYER / 15.0233438) / 38.0
const WHEEL_HUB := Vector3(8.0 * WHEEL_UNIT, 107.0 / 38.0 - 67.0 * WHEEL_UNIT, -WHEEL_LAYER)
# How far from the hub each batch turns. The rim wood ends at 1.70. The pale
# catchlight on the rim (enamel, 1.62 to 1.65) stays with the light.
const WHEEL_REACH := {&"timber": 1.72, &"enamel": 1.56}
# Back and front of the wheel from the hub layer.
const WHEEL_DEPTH := Vector2(-0.27, 0.33)

@export var show_basket := true:
	set(value):
		show_basket = value
		if is_node_ready():
			$Scenery/basket.visible = value


# The outer shelves overhang open water (W1), so a side fall ends in the sea.
# `kill_x` only frames the camera. This limit sits just inside the water volume.
const SEA_LIMIT := 48.0


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > SEA_LIMIT or offset.y < kill_y


func _ready() -> void:
	var surface := Shader.new()
	surface.code = SURFACE
	var water := Shader.new()
	water.code = WATER
	var lacquer := Shader.new()
	lacquer.code = LACQUER
	var glass := Shader.new()
	glass.code = GLASS
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		if mesh.name == &"lacquer":
			material.shader = lacquer
			material.set_shader_parameter("grain", MAPS[&"rock"])
		elif mesh.name == &"glass" or mesh.name == &"wire":
			material.shader = glass
			material.set_shader_parameter("cable", mesh.name == &"wire")
		else:
			material.shader = water if mesh.name == &"water" else surface
			var map_name := &"enamel" if mesh.name == &"basket" else mesh.name
			material.set_shader_parameter("grain", MAPS[map_name])
		if mesh.name == &"timber":
			material.set_shader_parameter("diffuse_response", 0.12)
		if WHEEL_REACH.has(mesh.name):
			material.set_shader_parameter("wheel_reach", WHEEL_REACH[mesh.name])
			material.set_shader_parameter("wheel_iron", mesh.name == &"enamel")
			material.set_shader_parameter("wheel_hub", WHEEL_HUB)
			material.set_shader_parameter("wheel_depth", WHEEL_DEPTH)
			material.set_shader_parameter("wheel_unit", WHEEL_UNIT)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Scenery/basket.visible = show_basket
	set_notify_transform(true)
	_update_optics()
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


# Matches scale the scenery and its camera together by the fighter height.
# Keep focus distances, sea level and reflections in the authored space.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_update_optics()


func _update_optics() -> void:
	var to_stage := global_transform.affine_inverse()
	$Scenery/water.material_override.set_shader_parameter("world_to_stage", to_stage)
	$Camera3D/Lens.mesh.material.set_shader_parameter("world_to_stage", to_stage)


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


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	wheel_degrees = fposmod(wheel_degrees + wheel_spoke_rate * 360.0 / WHEEL_SPOKES * delta, 360.0)
	# The lens is on +Z, so clockwise in the picture is a negative turn.
	for label: StringName in WHEEL_REACH:
		var piece: MeshInstance3D = $Scenery.get_node(NodePath(label))
		piece.material_override.set_shader_parameter("wheel_turn", -deg_to_rad(wheel_degrees))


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
	Contacts.drop_through(fighter, deck, dropping)
