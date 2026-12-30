@tool
extends Node3D

const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts
const StageContacts := preload("res://scripts/stages/staring_forest_stage.gd").StageContacts
# Local fighter heights. No capture localizes a KO plane. With open sides
# the fall alone scores (StageContacts): kill_x only bounds the camera pan.
@export var kill_x := 7.6
@export var kill_y := -2.0
# Nothing stands beyond the cliffs. In 4E_mzoBrWxg f_00094 and f_00140 fighters
# fly far past either side and drop, so only the fall decides. kill_x frames
# the camera. This limit just ends a flight that would never come down.
const OPEN_LIMIT := 28.0

# N1 projected endpoints in the Z = 0 lane. Short bevels join the 1–2 pixel
# height differences without presenting a vertical edge to a moving foot.
# The outer ends run on 15 pixels under the cliffs. Two solids that only touch
# leave a seam, and each of them holds a limb in it against the other.
const PIXELS_PER_METRE := 34.0
const LANDINGS := [
	[Vector2(189, 318), Vector2(278, 318), Vector2(282, 316)],
	[Vector2(359, 311), Vector2(362, 310), Vector2(485, 310)],
]
# The planks between the landings let a fighter drop through, and the gap below
# is fatal: in 5bfIZyc1oE0 122.6-124.2 s P2 lies on them at full health, untouched,
# sinks through and loses a point (4 to 3).
const BRIDGE := [Vector2(282, 316), Vector2(359, 311)]
# The railed ledge right of the bridge is floor up to the rock: fighters stand
# on it in 5bfIZyc1oE0 f_00098 and f_00103. The cliffs are solid rock under
# their tops, so nobody drops through the drawn stone at either end.
const ROCKS := [Rect2(116, 249, 88, 0), Rect2(470, 224, 49, 0)]
const ROCK_BASE := -6.0
const SHELVES := {
	&"LeftCliff": [Vector2(116, 249), Vector2(211, 249)],
	&"LowerLeft": [Vector2(210, 179), Vector2(281, 183)],
	&"UpperLeft": [Vector2(208, 74), Vector2(292, 80)],
	&"LowerRight": [Vector2(379, 224), Vector2(519, 224)],
	&"UpperRight": [Vector2(351, 134), Vector2(499, 134)],
}
const MAPS := {
	&"wood": preload("res://assets/stages/ninja_hideout/textures/wood.png"),
	&"stone": preload("res://assets/stages/ninja_hideout/textures/stone.png"),
	&"sky": preload("res://assets/stages/ninja_hideout/textures/sky.png"),
}

# COLOR_0 stores the baked illumination as display values. Sample the maps
# as data before converting to the renderer's output space.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform bool interior = false;
void fragment() {
	vec3 rgb = COLOR.rgb;
	if (textured) {
		rgb *= texture(grain, UV).rgb * (255.0 / 128.0);
	}
	if (interior) {
		float moon = smoothstep(0.68, 0.95, min(rgb.r, rgb.g));
		rgb *= 1.0 - moon * 0.34;
		rgb += vec3(0.095, 0.084, 0.023) * (1.0 - moon) * (1.0 - smoothstep(0.4, 0.85, SCREEN_UV.x));
	}
	rgb = clamp(rgb, vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	ALBEDO = OUTPUT_IS_SRGB ? rgb : linear_rgb;
}
"""


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var material := ShaderMaterial.new()
		material.shader = shader
		if MAPS.has(mesh.name):
			material.set_shader_parameter("grain", MAPS[mesh.name])
		else:
			material.set_shader_parameter("textured", false)
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if Engine.is_editor_hint():
		return
	for landing: Array in LANDINGS:
		var path := PackedVector2Array()
		for pixel: Vector2 in landing:
			var p := _point(pixel, 0)
			path.append(Vector2(p.x, p.y))
		StageContacts.floor_slabs($Floor, path, 0.32)
	StageContacts.platform(StageContacts.new_deck(self, "Bridge"), _point(BRIDGE[0], 0), _point(BRIDGE[1], 0), 0.32)
	add_child(StageContacts.new())
	for rock: Rect2 in ROCKS:
		var left := _point(rock.position, 0)
		var right := _point(rock.position + Vector2(rock.size.x, 0), 0)
		var top := left.y - 0.01 # just under the deck that carries the feet
		var shape := CollisionShape3D.new()
		var stone := BoxShape3D.new()
		stone.size = Vector3(right.x - left.x, top - ROCK_BASE, 0.9)
		shape.shape = stone
		shape.position = Vector3((left.x + right.x) * 0.5, (top + ROCK_BASE) * 0.5, 0)
		$Floor.add_child(shape)
	# Open sky beyond both outer cliffs, with no wall: N3 (5bfIZyc1oE0 B 4500,
	# about 75 s) has a fighter 0.8 H outside the left cliff and 4E_mzoBrWxg
	# 303 s has a thrown enemy 0.7 H outside the right one, both still falling.
	for key in SHELVES:
		var ends: Array = SHELVES[key]
		StageContacts.platform(get_node(NodePath(key)), _point(ends[0], 0), _point(ends[1], 0), 0.45)
	# Short sections of the diagonal line at A 3210, either side of the
	# clear centre drop. The fighter pins its hand directly to layer 2.
	_bar("LeftBar", Vector2(295, 106), Vector2(309, 109))
	_bar("RightBar", Vector2(325, 112), Vector2(348, 117))


func _point(pixel: Vector2, depth: float) -> Vector3:
	return Vector3((pixel.x - 320) / PIXELS_PER_METRE, (314 - pixel.y) / PIXELS_PER_METRE, depth)


func _bar(label: String, start: Vector2, end: Vector2) -> void:
	var bar := StageContacts.new_deck(self, label)
	var a := _point(start, 0)
	var b := _point(end, 0)
	StageContacts.platform(bar, a, b, 0.09)
	var rail := MeshInstance3D.new()
	rail.mesh = BoxMesh.new()
	rail.position = (a + b) * 0.5 + Vector3.DOWN * 0.025
	rail.rotation.z = atan2(b.y - a.y, b.x - a.x)
	rail.scale = Vector3(a.distance_to(b), 0.05, 0.18)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("dbab55")
	rail.material_override = brass
	bar.add_child(rail)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck.get_parent() != self or not deck.is_in_group(&"one_way_platform"):
		return
	Contacts.drop_through(fighter, deck, dropping)
