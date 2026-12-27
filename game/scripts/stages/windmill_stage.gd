@tool
extends Node3D

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts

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

# Safety limits in metres from the stage origin. No paired crossing/KO in the captures.
@export var kill_x := 14.0
@export var kill_y := -3.2

# M 6390–6720 (cOZJkHw1MEw), fitted CCW slope 51.77 ±2°/s.
# Retain the original 50°/s opening plate at unit scale.
@export var degrees_per_second := 51.77
@export var sail_damage := 8
@export var sail_impulse := 1.18
const RADIUS := 194.0 / PIXELS_PER_METRE
# build_stage_windmill.py sails() draws blade 0 at 154.7 degrees in drafting
# space, where Y points down. Godot Y points up, so the angle changes sign:
# -154.7 = 205.3 degrees, M1 (cOZJkHw1MEw f_00061) end bar at 206 degrees.
# Local Y offsets of the drafting "side" axis change sign for the same reason.
const START := deg_to_rad(-154.7)
## Rotor angle at load, counterclockwise from the M1 opening picture; set it
## before the stage enters the tree. Drawn sails and contacts turn together.
@export var opening_degrees := 0.0:
	set(value):
		_angle = wrapf(_angle + deg_to_rad(value - opening_degrees), 0.0, TAU)
		opening_degrees = value
var _contacts := Contacts.new()
var _sails: Array[AnimatableBody3D] = []
var _hub := Vector3.ZERO
var _angle := 0.0


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > kill_x or offset.y < kill_y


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
	process_physics_priority = 1
	Contacts.seal_walls($Walls)
	_surface($Floor, TRACK, 1.0)
	_surface($MillDeck, MILL, 0.52)
	_surface($RightDeck, RIGHT, 0.52)
	_surface($ShedRoof, ROOF, 0.52)
	_hub = _point(Vector2(296, 65), 0.0)
	for i in 4:
		_add_sail(i)
	$Scenery/sailwood.rotation.z = _angle
	$Scenery/canvas.rotation.z = _angle


func _add_sail(index: int) -> void:
	var sail := AnimatableBody3D.new()
	sail.name = "Sail%d" % (index + 1)
	sail.transform = Transform3D(Basis(Vector3.BACK, START + index * PI / 2 + _angle), _hub)
	# The rotor crosses the stationary decks. Keep its solid contacts
	# separate from architecture-only floor and wall queries.
	sail.collision_layer = Contacts.MOVING
	sail.collision_mask = Contacts.TARGETS
	sail.sync_to_physics = true
	add_child(sail)
	_sails.append(sail)
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = Contacts.TARGETS
	sensor.body_entered.connect(_sail_contact.bind(sail))
	sail.add_child(sensor)
	# Outer timber rail and transverse end ledge. Leave the hub and
	# fabric clear. The slightly wider sensor sees incoming speed before contact.
	_rail(sail, sensor, Vector3(0.75 * RADIUS, 0, 0), Vector3(0.5 * RADIUS, 0.13, 0.7))
	_rail(sail, sensor, Vector3(RADIUS, 3.0/39, 0), Vector3(0.14, 52.0/39, 0.7))


func _rail(sail: AnimatableBody3D, sensor: Area3D, at: Vector3, size: Vector3) -> void:
	var wood := BoxShape3D.new()
	wood.size = size
	Contacts.attach(sail, wood, at)
	var reach := BoxShape3D.new()
	reach.size = size + Vector3(0.14, 0.14, 0)
	Contacts.attach(sensor, reach, at)


func _speed() -> float:
	var preview_ratio := 50.0 / 51.77 if is_equal_approx(scale.x, 1.0) else 1.0
	return deg_to_rad(degrees_per_second * preview_ratio)


func _sail_contact(body: Node3D, sail: AnimatableBody3D) -> void:
	if body is RigidBody3D:
		body.collision_mask |= Contacts.MOVING
		var fighter := body.get_parent() as ActiveRagdollFighter
		if fighter:
			if fighter.get_meta(&"_off_sails", false):
				return
			# A feet-first landing above a shallow rail is support. Let the
			# moving Jolt contact carry the rider until it tips or they jump.
			var hip := sail.to_local(fighter.pelvis.global_position)
			var up := sail.global_basis.y.normalized().y
			if absf(up) > 0.8 and hip.y * signf(up) > 0.3 and hip.x < RADIUS - 0.2:
				return
		var radius := body.global_position - sail.global_position
		var velocity := Vector3.BACK.cross(radius) * _speed()
		# A rider travelling with the rail should keep their footing.
		if (velocity - body.linear_velocity).dot(velocity.normalized()) > 1.0:
			# Multiple limbs may cross the sensor in the same Jolt step.
			# Test each approach at the contact, then transfer the blow at
			# the torso so callback order cannot change the launch vector.
			if fighter:
				var centre := fighter.bodies.Torso.global_position as Vector3
				velocity = Vector3.BACK.cross(centre - sail.global_position) * _speed()
			_contacts.strike(body, velocity, sail_impulse, sail_damage)


# The fighter's floor probe only sees static terrain. Supply the normal
# acceleration needed to keep pace with a rotating support at the feet.
func _carry_riders(delta: float) -> void:
	for fighter: ActiveRagdollFighter in get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
		if not Contacts.is_live(self, fighter) or fighter.knocked_down or fighter.health <= 0:
			continue
		var start := fighter.pelvis.global_position
		var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN, Contacts.MOVING)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.normal.y < 0.8 or hit.collider not in _sails:
			continue
		var support: Vector3 = hit.position
		var gap := start.y - support.y
		if gap < 0.5:
			continue
		var velocity := Vector3.BACK.cross(support - hit.collider.global_position) * _speed()
		var closing := (velocity - fighter._velocity()).dot(hit.normal)
		if closing < -1.0:
			continue # free departure
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
		var accel := clampf(gravity + (0.795 - gap) * 360.0 + closing * 32.0, 0, 140)
		fighter._push(hit.normal * accel * delta)


# The lane has no depth, so a knocked-down fighter cannot take an arm back round
# a rail and could otherwise ride the wheel for up to 39 s. Slip off after 0.6 s.
const HOOKED := 0.6 # s at the speed of the sail
const SLIP := 2.0 # m/s


func _drop_hooked(delta: float) -> void:
	for fighter: ActiveRagdollFighter in get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
		if not Contacts.is_live(self, fighter):
			continue
		var off: bool = fighter.get_meta(&"_off_sails", false)
		var time := 0.0
		if fighter.knocked_down and not fighter.grounded and not off:
			var arm := fighter.pelvis.global_position - _sails[0].global_position
			if (fighter._velocity() - Vector3.BACK.cross(arm) * _speed()).length() < SLIP:
				time = fighter.get_meta(&"_hooked", 0.0) + delta
		fighter.set_meta(&"_hooked", time)
		if time > HOOKED or off and not fighter.knocked_down:
			fighter.set_meta(&"_off_sails", not off)
			for part: RigidBody3D in fighter.bodies.values():
				for sail in _sails:
					if off:
						part.remove_collision_exception_with(sail)
					else:
						part.add_collision_exception_with(sail)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	Contacts.update_actors(self, true)
	_carry_riders(delta)
	_drop_hooked(delta)
	_contacts.tick(delta)
	_angle = wrapf(_angle + _speed() * delta, 0.0, TAU)
	for i in _sails.size():
		_sails[i].rotation.z = START + i * PI / 2 + _angle
	$Scenery/sailwood.rotation.z = _angle
	$Scenery/canvas.rotation.z = _angle


func _point(pixel: Vector2, z: float) -> Vector3:
	return Vector3((pixel.x - 320.0) / PIXELS_PER_METRE, (280.0 - pixel.y) / PIXELS_PER_METRE, z)


func _surface(body: StaticBody3D, profile: Array, half_depth: float) -> void:
	var trace := []
	for pixel in profile:
		var p := _point(pixel, 0.0)
		trace.append(Vector2(p.x, p.y))
	Contacts.strip(body, trace, half_depth)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck not in [$MillDeck, $RightDeck, $ShedRoof]:
		return
	Contacts.drop_through(fighter, deck, dropping)
