@tool
extends Node3D

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts
const StageContacts := preload("res://scripts/stages/staring_forest_stage.gd").StageContacts
# Local fighter heights. No exact boundary is visible in the capture.
@export var kill_x := 7.0
@export var kill_y := -2.0

# Units on the 640 x 360 P1 plate. One metre spans a fighter at Z = 0.
# The observed hill is a flat scoring zone. A configurable crown permits
# sloped play while retaining the measured P1 stripe and spawn heights.
@export_range(0, 0.4, 0.01) var hill_rise := 0.0
const SCALE_PX := 64.0
const LEFT := [Vector2(-88, 204 - 190 * 47.0 / 102), Vector2(102, 204)]
const RIGHT := [Vector2(475, 207), Vector2(665, 207 - 190 * 60.0 / 165)]
const MAPS := {
	&"bark": preload("res://assets/stages/city_park/textures/bark.png"),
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
uniform float boost = 1.0;

// The height in the paving alpha channel describes the same bevels as the mesh.
// Sample across the joints at a fixed scale to keep the glint stable on zoom.
vec3 moon_reflection(vec2 uv, vec3 view) {
	vec2 step_uv = vec2(1.0/512.0, 0.0);
	float dx = textureLod(grain, uv+step_uv.xy, 0.0).a - textureLod(grain, uv-step_uv.xy, 0.0).a;
	float dz = textureLod(grain, uv+step_uv.yx, 0.0).a - textureLod(grain, uv-step_uv.yx, 0.0).a;
	vec3 n = normalize(vec3(-dx*1.18, 1.0, dz*1.86));
	vec3 half_dir = normalize(view+normalize(vec3(-0.11, 0.31, -1.0)));
	// Broad wet stone and a broken, narrower glint on the worn faces.
	float gloss = max(0.0, dot(half_dir,n));
	vec2 offset = (uv-vec2(0.43,0.72))*vec2(4.35,4.85);
	float pool = exp(-dot(offset,offset));
	float height = textureLod(grain,uv,0.0).a;
	float crown = smoothstep(0.14,0.62,height);
	float spec = pow(gloss,37.0) + 1.75*pow(gloss,mix(88.0,185.0,height));
	return vec3(0.033,0.038,0.042)*spec*pool*crown;
}
void fragment() {
	vec3 texel = mapped ? texture(grain, UV).rgb * (255.0 / 128.0) : vec3(1.0);
	vec3 rgb = clamp(COLOR.rgb * texel * boost, vec3(0.0), vec3(1.0));
	if (ground) {
		rgb += moon_reflection(UV, (INV_VIEW_MATRIX * vec4(VIEW,0.0)).xyz);
	}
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
	add_child(StageContacts.new())
	$Floor.physics_material_override = PhysicsMaterial.new()
	$Floor.physics_material_override.friction = 0.78
	Contacts.seal_walls($Walls)
	$Floor/Lane.disabled = true
	var path := PackedVector2Array([Vector2(-248, 0) / SCALE_PX, Vector2(185, 0) / SCALE_PX])
	if hill_rise > 0:
		path = PackedVector2Array([Vector2(-248, 0) / SCALE_PX, Vector2(-62, 0) / SCALE_PX,
				Vector2(0, hill_rise), Vector2(54, 0) / SCALE_PX, Vector2(185, 0) / SCALE_PX])
		for i in [1, 2]:
			var ramp := MeshInstance3D.new()
			var a := path[i]
			var b := path[i + 1]
			ramp.mesh = BoxMesh.new()
			ramp.rotation.z = (b - a).angle()
			ramp.scale = Vector3(a.distance_to(b), 0.05, 1.25)
			ramp.position = Vector3((a.x + b.x) / 2, hill_rise / 2 - 0.025, 0)
			var stone := StandardMaterial3D.new()
			stone.albedo_color = Color("7c7981")
			ramp.material_override = stone
			add_child(ramp)
	StageContacts.floor_slabs($Floor, path, 1.0)
	_roof($LeftRoof, LEFT)
	_roof($RightRoof, RIGHT)
	_house($Walls/LeftHouse, LEFT)
	_house($Walls/RightHouse, RIGHT)
	# Low seats occupy only the recesses outside the open 102–475 lane.
	_bench("LeftBench", 87)
	_bench("RightBench", 490)


func _bench(label: String, pixel: float) -> void:
	var seat := StageContacts.new_deck(self, label)
	seat.position = Vector3(pixel - 320, 22, 0) / SCALE_PX
	var half := Vector3.RIGHT * 15 / SCALE_PX
	StageContacts.platform(seat, -half, half, 0.22)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("623e38")
	for x in [-0.16, 0.0, 0.16]:
		var board := MeshInstance3D.new()
		board.mesh = BoxMesh.new()
		board.material_override = wood
		if x == 0:
			board.scale = Vector3(30 / SCALE_PX, 0.06, 0.44)
			board.position.y = -0.03
		else:
			board.scale = Vector3(0.06, 0.29, 0.34)
			board.position = Vector3(x, -0.2, 0)
		seat.add_child(board)


# The house is solid right up to its tiles. A level top would leave a wedge
# under the pitch that traps a fighter who drops or is slammed through.
func _house(shape: CollisionShape3D, profile: Array) -> void:
	var box := shape.shape as BoxShape3D
	var half := box.size * 0.5
	var points := PackedVector3Array()
	for x: float in [shape.position.x - half.x, shape.position.x + half.x]:
		var along := inverse_lerp(profile[0].x - 320.0, profile[1].x - 320.0, x * SCALE_PX)
		var tiles := (325.0 - lerpf(profile[0].y, profile[1].y, along)) / SCALE_PX - 0.01
		for z: float in [-half.z, half.z]:
			points.append(Vector3(x, tiles, z) - shape.position)
			points.append(Vector3(x, -1.25, z) - shape.position)
	var house := ConvexPolygonShape3D.new()
	house.margin = 0.001
	house.points = points
	shape.shape = house


func _roof(body: StaticBody3D, profile: Array) -> void:
	# K 719: the scoring strip is level, the tile pitches carry
	# downhill momentum. Coefficients are gameplay tuning.
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.30
	var a := Vector3(profile[0].x - 320, 325 - profile[0].y, 0) / SCALE_PX
	var b := Vector3(profile[1].x - 320, 325 - profile[1].y, 0) / SCALE_PX
	StageContacts.platform(body, a, b, 36 / SCALE_PX)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	Contacts.drop_through(fighter, deck, dropping)
