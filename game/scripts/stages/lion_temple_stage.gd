@tool
extends Node3D

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts

# Coordinates on the L1 fighting plane. The lens is level with row 180.
const H := 46.25
const SIDE_Y := 84.0 / H
const BRIDGE_Y := 155.0 / H
const LIMIT := 283.0 / H
const PIVOT := Vector3(-12, 141, 0) / H
const ARM := 123.0 / H
# F 169–254 (f7fM3VLyGVg), 53 ±8° and 2.836 ±0.17 s.
const SWING := deg_to_rad(53.0)
const PERIOD := 2.836
const OPENING := 0.676 # L1 unscaled survey pose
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
uniform bool polished = false;
uniform bool bronze = false;
uniform bool east_guard = false;
uniform bool steps = false;
uniform bool petals = false;
uniform bool rock = false;
uniform float exposure = 1.0;
uniform bool gong = false;
uniform bool horizon = false;
varying vec2 disc;
varying float bounce;
varying float haze;
varying float mist;
void vertex() {
	if (bronze) {
		// Light falls across the inside of each figure from the stairwell.
		// Both instances share the west mesh in local coordinates.
		float inward = smoothstep(-6.9, -4.7, VERTEX.x);
		float floor_light = smoothstep(0.1, 1.9, VERTEX.y);
		bounce = mix(0.83, 0.93, inward) * mix(0.91, 1.0, floor_light);
		if (east_guard) {
			bounce *= mix(0.79, 1.37, inward);
		}
	}
	if (steps) {
		// The staircase climbs backwards into the sunlit landing.
		mist = smoothstep(1.35, 3.24, VERTEX.y) * smoothstep(3.2, 5.8, -VERTEX.z)
			* (1.0 - smoothstep(6.3, 10.45, -VERTEX.z))
			* (1.0 - smoothstep(1.14, 1.75, abs(VERTEX.x)));
	}
	if (horizon) {
		// The closer camera looks into the sun over the stair landing.
		float distance_to_lane = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).z;
		haze = 1.0 - smoothstep(10.5, 12.4, distance_to_lane);
	}
	if (gong) {
		vec2 delta = VERTEX.xy * 46.25 + vec2(0.0, 123.0);
		disc = normalize(MODEL_MATRIX[0].xy)*delta.x + normalize(MODEL_MATRIX[1].xy)*delta.y;
	}
}
void fragment() {
	vec3 pattern = texture(grain, UV).rgb * (255.0 / 128.0);
	vec3 rgb = clamp(COLOR.rgb * exposure * mix(vec3(1.0), pattern, texture_amount), vec3(0.0), vec3(1.0));
	if (horizon) {
		rgb = mix(rgb, vec3(1.0,0.81,0.60), haze * (0.046 + 0.19 * smoothstep(0.65,0.89,rgb.r)));
	}
	if (steps) {
		rgb = mix(rgb, vec3(0.76,0.53,0.32), mist * 0.29);
	}
	if (gong) {
		// Keep the reflection upstage as the turned lip rotates past it.
		float radius = length(disc);
		float edge = 1.0 - smoothstep(0.1, 0.71, abs(radius-19.85));
		float lit = max(0.0, dot(disc, vec2(-0.8, 0.6)) / max(radius, 0.01));
		vec2 glint = (disc - vec2(-3.8, 11.6)) / vec2(3.4, 2.4);
		rgb += vec3(0.41,0.29,0.20) * edge * (0.17+pow(lit, 4.0))
		     + vec3(0.40,0.38,0.35) * exp(-dot(glint,glint)) * pow(pattern.r, 3.1);
		vec2 pin = glint + vec2(0.7, -0.42);
		rgb += vec3(0.44,0.41,0.39)*exp(-dot(pin,pin)*4.7);
	}
	if (petals) {
		// Thin, cupped petals pick up the sky along their outer edges.
		float warm = abs(dot(NORMAL, normalize(vec3(-0.4, 0.8, 0.42))));
		rgb *= 0.88 + 0.24 * warm;
	}
	if (polished || bronze || rock) {
		// Vary the reflection with the grain and preserve the baked colour
		// inside deep joints. Two sky openings light the edges of the relief.
		vec3 n = faceforward(NORMAL, -VIEW, NORMAL);
		vec2 slope = vec2(dFdx(pattern.g), dFdy(pattern.g));
		n = normalize(n + vec3(slope * (rock ? 0.35 : 0.64), 0.0));
		vec3 reflection = reflect(-VIEW, n);
		float sun = pow(max(0.0, dot(reflection, normalize(vec3(0.52,0.79,-0.32)))), 31.0);
		float rim = pow(max(0.0, dot(reflection, normalize(vec3(-0.72,0.43,-0.54)))), 24.0);
		float fresnel = pow(clamp(1.0 - dot(VIEW,n), 0.0, 1.0), 3.0);
		float strength = rock ? 0.15 : (bronze ? 0.59 : 0.84);
		float mask = smoothstep(0.04,0.23,rgb.r);
		if (bronze) {
			rgb *= bounce;
		}
		rgb += vec3(0.43,0.31,0.21) * (sun + 0.74*rim + 0.42*fresnel) * mask * strength;
	}
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

# Safety limits in metres from the stage origin. No paired crossing/KO in the captures.
@export var kill_x := 11.5
@export var kill_y := -2.5
@export var swing_enabled := true
@export var pendulum_impulse := 1.1
@export var pendulum_damage := 12
var _contacts := Contacts.new()
var _elapsed := 0.0
var _angular_speed := 0.0
var _bob: AnimatableBody3D


func _amplitude() -> float:
	return OPENING if is_equal_approx(scale.x, 1.0) else SWING


func _frequency() -> float:
	# Calibrate the small-angle frequency to the observed driven swing
	# at the reference arm length (4.52 m), then scale with world length.
	var arm_world := ARM * global_basis.y.length()
	return TAU / PERIOD * sqrt(ARM * ActiveRagdollFighter.H / arm_world)


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > kill_x or offset.y < kill_y


func _ready() -> void:
	# The focus shader measures distance in the quad's local Z units.
	# Widen the focal range without changing the camera or the combat plane.
	$Focus.scale.z = 2.04
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var grain := STONE
		match mesh.name:
			&"sky":
				grain = SKY
				mat.set_shader_parameter("horizon", true)
			&"lions", &"guards", &"guards_east":
				grain = CARVING
				mat.set_shader_parameter("polished", mesh.name == &"lions")
				mat.set_shader_parameter("bronze", mesh.name != &"lions")
				mat.set_shader_parameter("texture_amount", 0.79)
				if mesh.name == &"guards_east":
					mat.set_shader_parameter("east_guard", true)
					mat.set_shader_parameter("exposure", 1.24)
			&"stone":
				mat.set_shader_parameter("rock", true)
				mat.set_shader_parameter("steps", true)
			&"flowers":
				mat.set_shader_parameter("texture_amount", 0.32)
				mat.set_shader_parameter("petals", true)
				mat.set_shader_parameter("response", 0.13)
			&"pendulum":
				grain = METAL
				mat.set_shader_parameter("gong", true)
			&"pagoda":
				mat.set_shader_parameter("horizon", true)
				mat.set_shader_parameter("texture_amount", 0.0)
				mat.set_shader_parameter("steps", true)
			&"deck", &"floor":
				mat.set_shader_parameter("rock", true)
				mat.set_shader_parameter("response", 0.12)
		mat.set_shader_parameter("grain", grain)
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pose(_amplitude())
	if Engine.is_editor_hint():
		return
	process_physics_priority = 1
	_surface($Floor, -LIMIT, LIMIT, 0.0, 1.0)
	_surface($LeftShelf, -227.0/H, -99.0/H, SIDE_Y, 0.65)
	_surface($RightShelf, 99.0/H, 227.0/H, SIDE_Y, 0.65)
	_surface($Bridge, -88.0/H, 88.0/H, BRIDGE_Y, 0.65)
	# L4 arch has a 2.1 H opening. The upper returns are solid under
	# the outer bridge ends, leaving the continuous lower lane to the bob.
	var arch := StaticBody3D.new()
	arch.name = "Arch"
	arch.collision_layer = Contacts.MOVING
	arch.collision_mask = Contacts.TARGETS
	add_child(arch)
	for side in [-1, 1]:
		var stone := BoxShape3D.new()
		stone.size = Vector3(0.8, 0.45, 0.85)
		Contacts.attach(arch, stone, Vector3(side * 1.45, BRIDGE_Y - 0.225, 0))
	$Pendulum.collision_mask = Contacts.TARGETS
	$Pendulum.body_entered.connect(_hit_weight)
	_bob = AnimatableBody3D.new()
	_bob.name = "Bob"
	_bob.transform = $Pendulum.transform
	# The weight sits just above the tiles at bottom dead centre.
	# Use a separate layer to keep floor and grip rays on the architecture.
	_bob.collision_layer = Contacts.MOVING
	_bob.collision_mask = Contacts.TARGETS
	add_child(_bob)
	var weight := CylinderShape3D.new()
	weight.radius = 0.36
	weight.height = 0.65
	Contacts.attach(_bob, weight, Vector3.DOWN * ARM).rotation.x = PI / 2
	$Scenery/pendulum.reset_physics_interpolation()
	$Pendulum.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	Contacts.update_actors(self, true)
	_contacts.tick(delta)
	if not swing_enabled:
		_angular_speed = 0.0
		return
	_elapsed += delta
	var frequency := _frequency()
	_angular_speed = -_amplitude() * frequency * sin(_elapsed * frequency)
	_pose(_amplitude() * cos(_elapsed * frequency))
	_bob.transform = $Pendulum.transform


func _hit_weight(body: Node3D) -> void:
	if swing_enabled and body is RigidBody3D:
		body.collision_mask |= Contacts.MOVING
		var radius: Vector3 = $Pendulum/Weight.global_position - $Pendulum.global_position
		_contacts.strike(body, Vector3.BACK.cross(radius) * _angular_speed,
			pendulum_impulse, pendulum_damage)


func _pose(angle: float) -> void:
	var pose := Transform3D(Basis(Vector3.BACK, angle), PIVOT)
	$Scenery/pendulum.transform = pose
	$Pendulum.transform = pose


func _surface(body: StaticBody3D, left: float, right: float, y: float, depth: float) -> void:
	Contacts.strip(body, [Vector2(left, y), Vector2(right, y)], depth)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck not in [$LeftShelf, $RightShelf, $Bridge]:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
