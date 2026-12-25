extends Node3D
## Local origin is the centre of the open rim. Positive Y faces the shooter.
##
## Reference goals are one smooth cream bowl, upright on the Windmill and on its
## side on the Lion Temple wall and the Ninja Hideout cliff:
## - f7fM3VLyGVg 43 s and research frame 0015 (Windmill): thin rounded lip,
##   convex sides, flat base. Depth is 0.43 of the rim diameter and the base is
##   0.55 of it. The body reads (165, 140, 90) in the evening sun.
## - f7fM3VLyGVg 3 s and 23 s (Lion Temple): mouth to the left. The depth reads
##   0.48 to 0.61 of the mouth, with the base in the wall. The inside is in
##   shadow: (75, 52, 24) against (173, 141, 86) for the body.
## - gYKXwta95RE 318 s (Ninja Hideout): the same bowl, 1.58 H across.
## - Rim diameter 1.52 to 1.58 H: f7fM3VLyGVg frame 1395 (rim 129 px, fighter
##   85 px) and spec frame windmill_4 (134 px). Two fighters stand in it.
## No frame with "Score!" on the HUD shows a label or a halo at the bowl
## (f7fM3VLyGVg 23 s, research frame 0015).
## The Village goal is a brown woven basket on its side (research 09c row 5,
## 2jKRaqpi5BQ and 8Ta0RguAzY8). `woven` keeps the coiled model for it.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
const CREAM := Color("e2d6aa")
## The light comes from above. It does not reach into a bowl on its side.
const SIDE_SHADE := Color(.46, .38, .27)
## Outer rim radius as a multiple of `radius`. 1.1 m * 1.2 = 1.32 m = 0.78 H.
const RIM := 1.2
const WALL := 0.07
const DEPTH := 0.44
const BASE := 0.55
const SIDES := 48
## Section points of the cavity: the floor and the inner wall below the lip.
const CAVITY := 13
## f7fM3VLyGVg 47 to 48 s (stages_all M4, windmill_4.jpg) and 79 s: at a goal
## the cavity fills with warm white light that blooms over the far rim. Cavity
## centre (254, 247, 210), body (202, 178, 112). Later in the "Score!" time
## there is no light (f7fM3VLyGVg 23 s). The life is an estimate.
const FLASH := Color("fff7d2")
const FLASH_LIFE := 1.0
var use_stage_mesh := false
var woven := false
## Half-width of the mouth that scores.
var radius := 1.1
var bowl: MeshInstance3D
var _flash: MeshInstance3D
var _flash_ticks := 0
var _flash_total := 1


func _ready() -> void:
	# The light is on the axis of the bowl, so the near wall hides its lower
	# half. It shows in the cavity and above the rim.
	_flash = Parts.glow(self, Vector3.UP * .05, Vector2(2.3, 1.5) * rim_radius(), FLASH)
	_flash.name = "Flash"
	_flash.hide()
	if woven and not use_stage_mesh:
		# Stacked wicker coils leave a hollow interior even at grazing angles.
		for i in 14:
			var ring := TorusMesh.new()
			ring.outer_radius = radius * sqrt(1.0 - .065 * i)
			ring.inner_radius = ring.outer_radius - (.16 if i == 0 else .105)
			ring.rings = 40
			ring.ring_segments = 8
			Parts.part(self, ring, Vector3.DOWN * i * .072, Vector3(1,1,.84),
					Color("e8c07f") if i % 2 == 0 else Color("bd8f55"))
		Parts.part(self, SphereMesh.new(), Vector3.DOWN * .95, Vector3(.88,.18,.73), Color("98683b"))
	elif not use_stage_mesh:
		bowl = MeshInstance3D.new()
		bowl.name = "Bowl"
		var glaze := StandardMaterial3D.new()
		glaze.albedo_color = CREAM
		glaze.vertex_color_use_as_albedo = true
		glaze.roughness = .7
		glaze.metallic_specular = .3
		bowl.material_override = glaze
		add_child(bowl)
		_shape()


## The goal light: full at the goal, then it fades.
func flash() -> void:
	_flash_total = maxi(1, roundi(FLASH_LIFE * Engine.physics_ticks_per_second))
	_flash_ticks = _flash_total
	_light()


## 1 at a goal, 0 when the light is out.
func flash_strength() -> float:
	return float(_flash_ticks) / _flash_total


func _physics_process(_dt: float) -> void:
	if _flash_ticks > 0:
		_flash_ticks -= 1
		_light()


func _light() -> void:
	var strength := flash_strength()
	_flash.visible = strength > 0
	_flash.material_override.albedo_color = Color(FLASH, strength)


## The colour of the cavity as a multiple of the body colour.
func inside_shade() -> Color:
	return SIDE_SHADE if absf(sin(rotation.z)) > .5 else Color.WHITE


func _shape() -> void:
	if bowl:
		bowl.mesh = _lathe(_profile(), inside_shade())


## Outer rim radius and depth of the drawn bowl, in metres.
func rim_radius() -> float:
	return radius * RIM


func depth() -> float:
	return rim_radius() * 2.0 * DEPTH


## The cross-section as (distance from the axis, height) points: up the inside
## from the middle of the floor, over the lip, down the outside to the middle
## of the base.
func _profile() -> PackedVector2Array:
	var outer := rim_radius()
	var deep := depth()
	var points := PackedVector2Array()
	var side := func(s: float) -> float:
		return outer * (BASE + (1.0 - BASE) * pow(1.0 - pow(s, 2.4), 1.0 / 2.4))
	points.append(Vector2(0, WALL - deep))
	for i in range(12, -1, -1):
		var s := i / 12.0
		points.append(Vector2(side.call(s) - WALL, -s * (deep - WALL)))
	for i in range(1, 6):
		var turn := PI * i / 6.0
		points.append(Vector2(outer - WALL * .5 * (1.0 + cos(turn)), WALL * .5 * sin(turn)))
	for i in 13:
		var s := i / 12.0
		points.append(Vector2(side.call(s), -s * deep))
	points.append(Vector2(0, -deep))
	return points


func _lathe(profile: PackedVector2Array, shade: Color) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count := profile.size()
	for i in count:
		# The outward normal of the section, from its neighbours.
		var before := profile[maxi(i - 1, 0)]
		var after := profile[mini(i + 1, count - 1)]
		var along := (after - before).normalized()
		var out := Vector2(-along.y, along.x)
		# The lip keeps the body colour. The shade starts below it.
		var tint := shade if i < CAVITY else Color.WHITE
		for j in SIDES + 1:
			var angle := TAU * j / SIDES
			var spin := Vector3(cos(angle), 0, sin(angle))
			vertices.append(spin * profile[i].x + Vector3.UP * profile[i].y)
			normals.append((spin * out.x + Vector3.UP * out.y).normalized())
			colors.append(tint)
	for i in count - 1:
		for j in SIDES:
			var a := i * (SIDES + 1) + j
			var b := a + SIDES + 1
			# Clockwise from outside, the front face in Godot.
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# A side goal receives the same swept fish in its local +Y half-space.
func mount_side_goal(at: Vector3, stone_texture: Texture2D = null) -> void:
	position = at
	rotation.z = PI / 2
	_shape()
	var pillar := Node3D.new()
	get_parent().add_child(pillar)
	pillar.position = at + Vector3(1.15, -3.15, -.48)
	var stone_map: Texture2D = stone_texture if stone_texture else preload("res://assets/stages/glade/textures/stone.png")
	for i in 7:
		var block := CylinderMesh.new()
		block.radial_segments = 8
		var rim := i in [0, 5, 6]
		var width := 1.53 if rim else 1.37
		var stone := Parts.part(pillar, block, Vector3.UP * .61 * i, Vector3(width, .3, width),
				Color("c5b8a3") if rim else Color("a79c89"))
		stone.material_override.roughness = .95
		stone.material_override.albedo_texture = stone_map
		stone.rotation.y = .12 * (i % 2)
