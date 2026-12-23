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
		float inward = smoothstep(-6.8, -4.7, VERTEX.x);
		float floor_light = smoothstep(0.1, 1.9, VERTEX.y);
		bounce = mix(0.90, 1.02, inward) * mix(0.82, 1.0, floor_light);
		if (east_guard) {
			// The returning light is strongest below the elbow.
			float lower = 1.0 - smoothstep(2.4, 4.5, VERTEX.y);
			bounce *= mix(0.63, 1.34 + 0.24 * lower, inward);
		}
	}
	if (steps) {
		// The staircase climbs backwards into the sunlit landing.
		mist = smoothstep(1.2, 3.3, VERTEX.y) * smoothstep(3.4, 6.1, -VERTEX.z)
			* (1.0 - smoothstep(6.9, 11.4, -VERTEX.z))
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
	vec3 grain_color = (polished || bronze) ? pattern.bbb : pattern;
	vec3 rgb = clamp(COLOR.rgb * exposure * mix(vec3(1.0), grain_color, texture_amount), vec3(0.0), vec3(1.0));
	if (horizon) {
		rgb = mix(rgb, vec3(1.0,0.87,0.79), haze * (0.035 + 0.74 * smoothstep(0.60,0.89,rgb.r)));
	}
	if (steps) {
		rgb = mix(rgb, vec3(0.78,0.59,0.52), mist * 0.42);
	}
	if (steps && horizon) {
		// The landing and upper flight pick up more glare as the
		// camera approaches the sunlit opening above the bridge.
		rgb = mix(rgb, vec3(1.0, 0.87, 0.69), haze * smoothstep(0.34, 0.65, rgb.r) * 0.30);
	}
	if (gong) {
		// Keep the reflection upstage as the turned lip rotates past it.
		float radius = length(disc);
		float edge = 1.0 - smoothstep(0.18, 0.81, abs(radius-20.1));
		edge += 0.57 * (1.0 - smoothstep(0.1, 0.68, abs(radius-18.5)));
		float lit = max(0.0, dot(disc, vec2(-0.8, 0.6)) / max(radius, 0.01));
		vec2 glint = (disc - vec2(-4.0, 11.1)) / vec2(4.7, 2.25);
		rgb += vec3(0.52,0.36,0.25) * edge * (0.18+pow(lit, 6.0))
		     + vec3(0.51,0.49,0.45) * exp(-dot(glint,glint)) * pow(pattern.r, 3.2);
	}
	if (petals) {
		// Thin, cupped petals pick up the sky along their outer edges.
		float warm = abs(dot(NORMAL, normalize(vec3(-0.4, 0.8, 0.42))));
		rgb *= 0.85 + 0.22 * warm;
	}
	if (polished || bronze || rock) {
		vec3 n = faceforward(NORMAL, -VIEW, NORMAL);
		float roughness = 0.78;
		if (rock) {
			n = normalize(n + 0.35 * vec3(dFdx(pattern.g), dFdy(pattern.g), 0.0));
		} else {
			// Resolve the carved slopes against the actual UV frame. The
			// mirrored sentinel reverses the direction of the first axis.
			vec3 a = cross(dFdy(VERTEX), n);
			vec3 b = cross(n, dFdx(VERTEX));
			vec3 t = a*dFdx(UV.x) + b*dFdy(UV.x);
			vec3 v = a*dFdx(UV.y) + b*dFdy(UV.y);
			float inv_scale = inversesqrt(max(1e-16, max(dot(t,t), dot(v,v))));
			vec2 slope = pattern.rg - vec2(1.0);
			n = normalize(n + (t*slope.x + v*slope.y) * inv_scale * (bronze ? 0.39 : 0.35));
			float wear = smoothstep(0.66, 1.35, pattern.b);
			roughness = mix(0.80, bronze ? 0.32 : 0.49, wear);
			if (bronze) {
				rgb *= bounce * mix(vec3(0.92,0.96,1.0), vec3(1.06,1.02,0.99), wear);
			} else {
				// Break the edge light across the worn chisel marks.
				float cut = max(0.0, dot(slope, vec2(0.73,-0.68)));
				rgb += vec3(0.15,0.105,0.054) * cut * wear;
			}
		}
		vec3 reflection = reflect(-VIEW, n);
		float power = mix(76.0, 15.0, roughness);
		float sun = pow(max(0.0, dot(reflection, normalize(vec3(0.52,0.79,-0.32)))), power);
		float rim = pow(max(0.0, dot(reflection, normalize(vec3(-0.72,0.43,-0.54)))), power*0.8);
		float fresnel = pow(clamp(1.0 - dot(VIEW,n), 0.0, 1.0), 3.0);
		float strength = rock ? 0.11 : (bronze ? 0.74 : 0.72) * (1.36-roughness);
		float mask = smoothstep(0.035,0.21,rgb.r);
		rgb += vec3(0.51,0.36,0.21) * (sun + 0.76*rim + 0.39*fresnel) * mask * strength;
	}
	// Dusty bounce below the ledges and inside the carved recesses.
	rgb += vec3(0.020,0.018,0.022) * (1.0 - smoothstep(0.015,0.13,rgb.g));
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
	# Bias the focal plane just behind the lane. The projecting jambs
	# soften before the far side of the opening, keeping the brow cuts.
	$Focus.position.z = -0.95
	$Focus.scale.z = 1.13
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
				mat.set_shader_parameter("texture_amount", 0.43 if mesh.name == &"lions" else 0.5)
				if mesh.name == &"guards_east":
					mat.set_shader_parameter("east_guard", true)
					mat.set_shader_parameter("exposure", 1.11)
			&"stone":
				mat.set_shader_parameter("rock", true)
				mat.set_shader_parameter("steps", true)
			&"flowers":
				mat.set_shader_parameter("texture_amount", 0.32)
				mat.set_shader_parameter("petals", true)
				mat.set_shader_parameter("response", 0.06)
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
