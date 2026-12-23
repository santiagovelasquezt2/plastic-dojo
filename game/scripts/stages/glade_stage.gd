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
uniform bool bark;
uniform bool moss;
varying vec3 grain_position;
uniform float response = 0.16;
void vertex() {
	// Restore the survey projection as the eye rises to the lower tread.
	// The underside correction is stored in metres in the GLB's alpha channel.
	// Both the offset and the fade thresholds are in local fighter heights.
	grain_position = VERTEX;
	float eye_height = (CAMERA_POSITION_WORLD.y - NODE_POSITION_WORLD.y) / length(MODEL_MATRIX[1].xyz);
	VERTEX.x += (1.0 - COLOR.a) * (1.0 - smoothstep(0.73, 1.48, eye_height));
}
void fragment() {
	vec4 sample_rgba = mapped ? texture(grain, UV) : vec4(0.502,0.502,0.502,1.0);
	if (sample_rgba.a < 0.38) { discard; }
	if (bark) {
		// Keep the growth lines running up each sweep. A broad, low
		// contrast wash links the roots without crossing the grain.
		vec2 p = grain_position.xy + grain_position.z * vec2(.46,-.22);
		float patina = texture(grain, p * vec2(.47,.26), .21).r;
		sample_rgba.rgb = mix(sample_rgba.rgb,vec3(.5),.177)
			* clamp(.355+1.29*patina,.64,1.44) * vec3(1.0,1.02,1.03);
	}
	if (moss) {
		sample_rgba.rgb = mix(sample_rgba.rgb, vec3(.5), .58*smoothstep(.52,.92,grain_position.z));
	}
	vec3 rgb = clamp(COLOR.rgb * sample_rgba.rgb * (255.0/128.0), vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055)/1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

# Safety limits in metres from the stage origin. No paired crossing/KO in the captures.
@export var kill_x := 8.0
@export var kill_y := -3.0
@export var four_player_opening := false


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > kill_x or offset.y < kill_y


func _ready() -> void:
	_paint_scenery()
	if Engine.is_editor_hint():
		return
	process_physics_priority = 1
	if four_player_opening:
		$SpawnP1.position = Vector3(3.55, 0.2152, 0)
		$SpawnP2.position = Vector3(-3.62, 0.293284, 0)
	Contacts.strip($Floor, PATH, 1.0)
	Contacts.strip($LowerDeck, LOWER, 0.63)
	Contacts.strip($UpperDeck, UPPER, 0.63)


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
		if mesh.name == &"bark":
			mat.set_shader_parameter("bark", true)
			mat.set_shader_parameter("response", .074)
		if mesh.name in [&"sky", &"stone", &"water"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mat.set_shader_parameter("response", 0.0)
		elif mesh.name == &"moss":
			mat.set_shader_parameter("moss", true)
			mat.set_shader_parameter("response", 0.055)
		mesh.material_override = mat


# Shared lane geometry and contact rules for the four arenas. Keep the surveyed
# top edge exact even where slopes change. Only pass-through decks have open backs.
class Contacts:
	const MOVING := 256
	const TARGETS := 4 | 16 | 32 | 64 # ragdoll, prop, pickup, projectile

	static func attach(body: CollisionObject3D, shape: Shape3D, at := Vector3.ZERO) -> CollisionShape3D:
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = at
		body.add_child(collider)
		return collider

	static func strip(body: StaticBody3D, trace: Array, half_depth: float) -> void:
		var faces := PackedVector3Array()
		var span := Vector3.BACK * (2.0 * half_depth)
		for i in range(1, trace.size()):
			var a := Vector3(trace[i-1].x, trace[i-1].y, -half_depth)
			var b := Vector3(trace[i].x, trace[i].y, -half_depth)
			if body.is_in_group(&"one_way_platform"):
				faces.append_array([a, b, b + span, a, b + span, a + span])
				continue
			var down := Vector3.DOWN * 0.4
			var slab := ConvexPolygonShape3D.new()
			slab.margin = 0.001
			slab.points = [a, b, b + span, a + span, a + down, b + down,
				b + span + down, a + span + down]
			attach(body, slab)
		if not faces.is_empty():
			var deck := ConcavePolygonShape3D.new()
			deck.set_faces(faces)
			attach(body, deck)

	static func update_actors(stage: Node3D, moving := false) -> void:
		if moving:
			for prop: WeaponProp in stage.get_tree().get_nodes_in_group(WeaponProp.GROUP):
				if prop.get_world_3d() == stage.get_world_3d() and (prop.collision_mask & MOVING) == 0:
					prop.collision_mask |= MOVING
		for fighter: ActiveRagdollFighter in stage.get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
			if fighter.get_world_3d() != stage.get_world_3d() or fighter.health <= 0:
				continue
			if stage.is_out_of_bounds(fighter.pelvis.global_position):
				fighter.receive_hit(fighter, fighter.health, fighter.pelvis.linear_velocity, false)
				continue
			_support_fall(fighter, moving)

	# Run after the fighter's standing probe. At 25 m/s the hips can skip
	# its entire 22 cm acceptance window. Let CCD catch the leading limbs
	# on a descending or crumpled rig, respecting jump and hang releases.
	static func _support_fall(fighter: ActiveRagdollFighter, moving: bool) -> void:
		var hip := fighter.pelvis
		var recovering := fighter.knocked_down or fighter._rise_time > 0.0
		var falling := hip.linear_velocity.y < -5.0 or recovering
		var catch_deck := false
		if falling and fighter._drop_time <= 0 and not is_instance_valid(fighter.grip):
			var start := hip.global_position
			var ray := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 1.5, 2)
			var hit := fighter.get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty():
				var gap: float = start.y - hit.position.y
				catch_deck = recovering or gap > 0.7
		for part: RigidBody3D in fighter.bodies.values():
			var mask := part.collision_mask
			if moving:
				mask |= MOVING
			if catch_deck:
				mask |= ActiveRagdollFighter.PLATFORM
			elif part != fighter.bodies.ShinL and part != fighter.bodies.ShinR:
				mask &= ~ActiveRagdollFighter.PLATFORM
			if part.collision_mask != mask:
				part.collision_mask = mask

	# Each limb enters separately. Resolve one blow per actor, allowing Jolt to
	# supply any part of the outgoing speed already transferred by the solid.
	var cooldown := {}

	func tick(dt: float) -> void:
		for id in cooldown.keys():
			cooldown[id] -= dt
			if cooldown[id] <= 0:
				cooldown.erase(id)

	func strike(body: RigidBody3D, surface_velocity: Vector3, gain: float, damage: int) -> void:
		var fighter := body.get_parent() as ActiveRagdollFighter
		var id := fighter.get_instance_id() if fighter else body.get_instance_id()
		if cooldown.has(id) or body.freeze or surface_velocity.length() < 1.0:
			return
		var velocity := fighter._velocity() if fighter else body.linear_velocity
		var direction := surface_velocity.normalized()
		var speed := surface_velocity.length() * gain - velocity.dot(direction)
		if speed <= 0.0:
			return
		cooldown[id] = 0.45
		if fighter:
			if fighter.health > 0:
				# receive_hit requires a valid source even for unblockable hits.
				fighter.receive_hit(fighter, damage, velocity + direction * speed, false)
		else:
			body.apply_central_impulse(direction * speed * body.mass)


func _physics_process(_dt: float) -> void:
	if not Engine.is_editor_hint():
		Contacts.update_actors(self)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck != $LowerDeck and deck != $UpperDeck:
		return
	if dropping:
		fighter.add_collision_exception_with(deck)
	else:
		fighter.remove_collision_exception_with(deck)
