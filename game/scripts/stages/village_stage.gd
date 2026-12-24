@tool
extends Node3D

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts
const StageContacts := preload("res://scripts/stages/staring_forest_stage.gd").StageContacts
# Local fighter heights. No exact boundary is visible in the capture.
@export var kill_x := 7.9
@export var kill_y := -2.0

# One metre per fighter height, centred on the active picture in Village V1.
# The endpoints outside the measured bank and right rocks are estimates.
const FLOOR_TRACE := [
	Vector2(-7.2, 1.0), Vector2(-6.775, 0.925), Vector2(-5.7, 0.625),
	Vector2(-4.825, 0.225), Vector2(-4.15, 0), Vector2(0.95, 0.1),
	# The right end climbs a rock mound (bYCJoRnUvY8, 95-98 s and 669 s): the
	# fighter there stands about one height above the left spawn.
	Vector2(4.25, 0.228), Vector2(5.2, 0.82), Vector2(5.8, 1.15), Vector2(7.2, 1.3)
]
const MAPS := {
	&"bark": preload("res://assets/stages/village/textures/bark.png"),
	&"stone": preload("res://assets/stages/village/textures/stone.png"),
	&"grass": preload("res://assets/stages/village/textures/grass.png"),
	&"bronze": preload("res://assets/stages/village/textures/bronze.png"),
	&"sky": preload("res://assets/stages/village/textures/sky.png"),
}

# The GLB holds display-space lighting in COLOR_0. Read textures as data and
# convert the product once. Only the ground receives additional dynamic light.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float diffuse_response = 0.0;
uniform float relief = 0.0;
void fragment() {
	// Vertex alpha keeps the coarse moss tufts local to the floor.
	vec3 detail = texture(grain, UV).rgb * (255.0 / 128.0);
	if (diffuse_response > 0.0 && COLOR.a > 0.9) {
		// The terrace recedes at a grazing angle. A second, longer patch
		// of turf retains the small tufts when the fine layer mipmaps out.
		vec3 clumps = texture(grain, UV * vec2(0.68, 0.41) + vec2(0.37, 0.81)).rgb;
		detail = mix(detail, clumps * (255.0 / 128.0), 0.38);
	}
	vec3 rgb = clamp(COLOR.rgb * mix(vec3(1.0), detail, COLOR.a), vec3(0.), vec3(1.));
	// Use the same height field for the cut edge and the stone exposure.
	// Mip-filter before taking derivatives so the relief fades with distance.
	if (relief > 0.0) {
		float height = dot(detail, vec3(0.25, 0.5, 0.25));
		vec2 slope = vec2(dFdx(height), dFdy(height));
		vec3 normal = normalize(vec3(-slope * relief, 1.0));
		float light = dot(normal, normalize(vec3(-0.51, 0.8, 0.42)));
		rgb *= 0.82 + 0.54 * light;
	}
	if (diffuse_response > 0.0 && COLOR.a > 0.9) {
		vec2 slope = vec2(dFdx(detail.g), dFdy(detail.g));
		NORMAL = normalize(NORMAL + vec3(slope, 0.0) * 0.93);
		rgb *= clamp(1.0 + dot(slope, vec2(-0.6, 0.95)), 0.77, 1.2);
	}
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 paint = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = paint;
	ALBEDO = paint * diffuse_response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("grain", MAPS[mesh.name])
		if mesh.name == &"grass":
			material.set_shader_parameter("diffuse_response", 0.18)
		elif mesh.name == &"stone" or mesh.name == &"bark":
			material.set_shader_parameter("relief", 2.4)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The packed scene owns the full-screen geometry and canvas ordering.
	# Use per-instance materials so scaled matches don't share lens uniforms.
	var lens := ShaderMaterial.new()
	lens.shader = preload("res://assets/stages/village/aperture.gdshader")
	lens.render_priority = -100
	$Camera3D/Lens.material_override = lens
	var diffusion := ShaderMaterial.new()
	diffusion.shader = preload("res://assets/stages/village/diffusion.gdshader")
	$Atmosphere/Diffusion.material = diffusion
	set_notify_transform(true)
	_update_optics()
	if not Engine.is_editor_hint():
		Contacts.seal_walls($Walls)
		StageContacts.floor_slabs($Floor, PackedVector2Array(FLOOR_TRACE), 1.0)
		add_child(StageContacts.new())
		_hang_statue()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_update_optics()


func _update_optics() -> void:
	$Camera3D/Lens.material_override.set_shader_parameter("world_to_stage", global_transform.affine_inverse())


# The plinth in V 9395 is background. This separate hanging charm is a
# playable extension using the small Glade pickup's T 7555–7592 cadence.
const PULSES := [0, 10, 18, 28, 37]
var _recipient: ActiveRagdollFighter
var _elapsed := 0.0
var _next := 0


func _hang_statue() -> void:
	set_physics_process(false)
	var charm: WeaponProp = preload("res://scenes/props/gold_pot.tscn").instantiate()
	charm.name = "ChiStatue"
	charm.kind = &"chi_statue"
	charm.get_node("Model").free()
	charm.position = Vector3(0, 0.74, 0)
	charm.mass = 0.65
	charm.break_impulse = 2.8
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc75a")
	gold.metallic = 0.55
	gold.roughness = 0.32
	gold.emission_enabled = true
	gold.emission = Color("55300b")
	# Plinth, folded legs, robe, head and topknot.
	for part in [Vector3(-0.145, 0.33, 0.06), Vector3(-0.09, 0.30, 0.10),
			Vector3(-0.015, 0.22, 0.22), Vector3(0.106, 0.17, 0.16), Vector3(0.185, 0.07, 0.06)]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = SphereMesh.new()
		mesh.scale = Vector3(part.y, part.z * 0.5, part.y * 0.8)
		mesh.position.y = part.x
		mesh.material_override = gold
		charm.add_child(mesh)
	var shape := CylinderShape3D.new()
	shape.radius = 0.15
	shape.height = 0.36
	charm.get_node("Collision").shape = shape
	add_child(charm)
	# Let weapons hit the charm without obstructing a passing fighter.
	charm.collision_mask = WeaponProp.WORLD | WeaponProp.PROP | WeaponProp.PROJECTILE
	var pin := PinJoint3D.new()
	pin.name = "Hanger"
	pin.position = charm.position + Vector3.UP * 0.59
	pin.node_a = ^"../ChiStatue"
	add_child(pin)
	var cord := MeshInstance3D.new()
	cord.mesh = BoxMesh.new()
	cord.scale = Vector3(0.012, 0.44, 0.012)
	cord.position.y = 0.39
	cord.material_override = gold
	charm.add_child(cord)
	charm.picked_up.connect(_collect.bind(charm))
	charm.struck.connect(_struck)
	charm.shattered.connect(_open_roofs)


func _collect(fighter: ActiveRagdollFighter, charm: WeaponProp) -> void:
	_recipient = fighter
	charm.shatter(charm.break_impulse)


func _struck(body: Node3D, _point: Vector3, _speed: float) -> void:
	if body is WeaponProp:
		_recipient = body.holder if is_instance_valid(body.holder) else body._source


func _open_roofs(_point: Vector3, _impulse: float) -> void:
	$Hanger.queue_free()
	# Opening the side awnings leaves the full grass lane traversable.
	_roof("LeftRoof", Vector2(-3.7, 1.62), 3.6)
	_roof("RightRoof", Vector2(0.35, 3.04), 3.4)
	if is_instance_valid(_recipient):
		_pulse()
		set_physics_process(true)


func _physics_process(dt: float) -> void:
	if Engine.is_editor_hint():
		return
	if not is_instance_valid(_recipient) or _recipient.health == 0:
		set_physics_process(false)
		return
	_elapsed += dt * 60.0
	while _next < PULSES.size() and _elapsed + 0.00001 >= PULSES[_next]:
		_pulse()
	if _next == PULSES.size():
		set_physics_process(false)


func _pulse() -> void:
	_recipient.chi += 1
	_recipient.combat_cue.emit(&"chi_pulse", _recipient.bodies.Torso.global_position)
	_next += 1


func _roof(label: String, at: Vector2, width: float) -> void:
	var deck := StageContacts.new_deck(self, label)
	deck.position = Vector3(at.x, at.y, 0)
	StageContacts.platform(deck, Vector3.LEFT * width / 2, Vector3.RIGHT * width / 2, 0.5)
	var tile := StandardMaterial3D.new()
	tile.albedo_color = Color("425752")
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color("954126")
	for i in 3:
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.scale = Vector3(width - 0.14 * i, 0.07, 1.0 - 0.1 * i)
		mesh.position.y = -0.035 - i * 0.07
		mesh.material_override = tile if i == 0 else trim
		deck.add_child(mesh)


func set_drop_through(body: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	Contacts.drop_through(body, deck, dropping)
