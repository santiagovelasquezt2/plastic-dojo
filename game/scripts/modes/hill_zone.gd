extends Node3D
## ui_hud [20] and S 1200-1245 s. A bright edge along the deck and a floating
## crown. Both run through one colour cycle whoever stands there. Each point pops
## a small gold crown out of the scorer's head (S 1211-1213 s).
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## Read frame by frame from S 1206.5-1209 and 1237.4-1240 s. The green returns every
## 52 frames at 60 fps and lasts 11 of them.
const PERIOD := 52.0 / 60
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
## Multipliers on the cycle colour, so the white phase reads cyan-white in the
## middle and lavender at the ends (monitor-2338 hill_edge_versus_27f5537f).
const CENTRE_TINT := Color("d8f8ff")
const END_TINT := Color("d8c8ff")
var width := 4.0
var front := 0.59 # just clear of the deck's front face
var worn := false # City Park's courtyard edge; the other decks are cut straight
var stripe: MeshInstance3D
var halo: MeshInstance3D
var _bloom: Array[MeshInstance3D] = [] # Soft light in front of the City Park edge and the crown.
var holder := -1
var _emblem: Array[MeshInstance3D] = []
var _gradient := Gradient.new()
var _clock := 0.0
const CROWN_SECONDS := 0.55
const CROWN_SIZE := 0.9
var _gold: Array[Dictionary] = []
var _random := RandomNumberGenerator.new() # never disturbs the match's own dice


func _ready() -> void:
	_gradient.offsets = PackedFloat32Array(CYCLE.map(func(stop: Array) -> float: return stop[0]))
	_gradient.colors = PackedColorArray(CYCLE.map(func(stop: Array) -> Color: return Color(stop[1])))
	var center := Vector3(0, 0.05, front)
	if worn:
		stripe = _luminous(self, _edge(), center, Color.WHITE)
		halo = Parts.glow(self, center + Vector3(0, .05, .08), Vector2(width * 1.05, .62), Color.WHITE)
	else:
		stripe = _band(center, Vector2(width * 1.08, .2), .5, .95)
		halo = _band(center + Vector3.BACK * -.01, Vector2(width * 1.16, .58), .5, .65)
	var at := Vector3(0, .42, .65)
	_emblem.append(Parts.glow(self, at, Vector2(1.5, 1.4), Color.WHITE))
	_emblem.append_array(_crown(self, at, Color.WHITE, Color(.2, .8, .9)))
	_bloom.append(Parts.glow(self, at + Vector3(0, .02, .12), Vector2(.85, .8), Color.WHITE))
	if worn:
		_bloom.append(Parts.glow(self, center + Vector3(0, 0, .1), Vector2(width * 1.05, .2), Color.WHITE))
	_tint()


func _physics_process(dt: float) -> void:
	_clock = fposmod(_clock + dt, PERIOD)
	_tint()
	for i in range(_gold.size() - 1, -1, -1):
		var gold := _gold[i]
		gold.age += dt
		var left: float = 1.0 - gold.age / CROWN_SECONDS
		if left <= 0:
			gold.node.queue_free()
			_gold.remove_at(i)
			continue
		# Quick at first, almost still when it fades.
		gold.node.global_position = gold.from + gold.rise * (1.0 - left * left)
		gold.node.scale = Vector3.ONE * smoothstep(0, .12, gold.age) * CROWN_SIZE
		for part: MeshInstance3D in gold.parts:
			part.material_override.albedo_color.a = minf(1, left * 2.5)


func _tint() -> void:
	var color := _gradient.sample(_clock / PERIOD)
	stripe.material_override.albedo_color = color.lerp(Color("8f96ff"), .4) if worn else color
	_bloom[0].material_override.albedo_color = color * Color(.3, .5, .55)
	if worn:
		_bloom[1].material_override.albedo_color = color.lerp(Color("8a7bff"), .5) * .7
	# A violet fringe stays above the edge through the whole cycle (1uev 4-5 s).
	halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .8 if worn else .5) * (.85 if worn else .7)
	# The emblem keeps a cyan body while the edge goes white (S 1208, 1uev 4 s).
	for node in _emblem:
		node.material_override.albedo_color = color.lerp(Color(.5, .88, .95), .75)
	_emblem[0].material_override.albedo_color = color * Color(.08, .5, .58)
	_emblem[1].material_override.albedo_color = color.lerp(Color("eafcff"), .6)


func set_holder(index: int) -> void:
	holder = index


func pop_crown(head: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = head
	node.rotation.z = _random.randf_range(-.2, .2)
	node.scale = Vector3.ONE * .01
	var parts := _crown(node, Vector3.ZERO, Color("ffe22e"))
	for part in parts:
		part.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_gold.append({node = node, parts = parts, age = 0.0, from = head,
			rise = Vector3(_random.randf_range(-.24, .24), .62, .25)})


## S 1207 s, close up, and 1uev 4.3-4.6 s: a solid block about as tall as wide with a
## slight waist. Five fat round tips run together, the notches between them are shallow,
## and a white rim goes all the way round. at is its middle. The light is palest across
## the top and falls to shade at the foot.
static func _crown(parent: Node3D, at: Vector3, color: Color, shade := Color.WHITE) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	var body := _outline(0.0)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fill(rim, _outline(.017), Color.WHITE, Color.WHITE)
	made.append(_luminous(parent, rim.commit(), at + Vector3.FORWARD * .006, color.lerp(Color.WHITE, .6)))
	var block := SurfaceTool.new()
	block.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fill(block, body, shade, shade.lerp(Color.WHITE, .45))
	# A pale band over the foot and pale streaks between the tips.
	_bar(block, Vector2(0, -.115), Vector2(.17, .022), shade.lerp(Color.WHITE, .8))
	for i in 4:
		_bar(block, Vector2((i - 1.5) * .1, .12), Vector2(.012, .05), shade.lerp(Color.WHITE, .85))
	made.append(_luminous(parent, block.commit(), at, color))
	return made


static func _outline(grow: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(-.2, -.24), Vector2(.2, -.24), Vector2(.185, -.1), Vector2(.2, .02)])
	for i in range(4, -1, -1):
		var centre := Vector2((i - 2) * .102, .185 - (i - 2) * (i - 2) * .012)
		for step in 7:
			var turn := lerpf(-.12, 1.12, step / 6.0) * PI
			points.append(centre + Vector2(cos(turn), sin(turn)) * .056)
	points.append(Vector2(-.2, .02))
	points.append(Vector2(-.185, -.1))
	if grow > 0:
		points = Geometry2D.offset_polygon(points, grow, Geometry2D.JOIN_ROUND)[0]
	return points


## A plain bar just in front of the block.
static func _bar(tool: SurfaceTool, at: Vector2, half: Vector2, color: Color) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		tool.set_color(color)
		tool.add_vertex(Vector3(at.x + corner.x * half.x, at.y + corner.y * half.y, .004))


static func _fill(tool: SurfaceTool, points: PackedVector2Array, foot: Color, top: Color) -> void:
	for corner in Geometry2D.triangulate_polygon(points):
		tool.set_color(foot.lerp(top, smoothstep(-.2, .17, points[corner].y)))
		tool.add_vertex(Vector3(points[corner].x, points[corner].y, 0))


static func _luminous(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


## In City Park the light catches a worn stone lip, so it runs thick and thin, bright and dim
## along the deck (1uev 4-5 s). Each end tapers to a point.
func _edge() -> Mesh:
	var steps := maxi(8, ceili(width / .12))
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps + 1:
		var x := width * (float(i) / steps - .5)
		var end := smoothstep(0, .3, width * .5 - absf(x))
		var wear := .5 + .3 * sin(x * 2.3 + 1.0) + .2 * sin(x * 5.9)
		var light := lerpf(.5, 1.0, .5 + .5 * sin(x * 1.7 + .4)) * lerpf(.6, 1.0, end)
		strip.set_color(Color(light, light, light))
		strip.add_vertex(Vector3(x, .018, 0))
		strip.set_color(Color(light, light, light))
		strip.add_vertex(Vector3(x, .018 - lerpf(.008, .05, wear) * lerpf(.3, 1.0, end), 0))
	return strip.commit()


## A soft horizontal band: Gaussian across, faded tips along.
func _band(at: Vector3, size: Vector2, spread: float, strength: float) -> MeshInstance3D:
	var image := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	for x in 256:
		var u := absf(x / 255.0 * 2.0 - 1.0)
		var tint := CENTRE_TINT.lerp(END_TINT, smoothstep(0.15, 0.8, u))
		var fade := 1.0 - smoothstep(0.84, 1.0, u)
		for y in 64:
			var v := absf((y - 31.5) / 32.0)
			var alpha := exp(-pow(v / spread, 2.0)) * (1.0 - smoothstep(0.75, 1.0, v))
			image.set_pixel(x, y, Color(tint, alpha * fade * strength))
	image.generate_mipmaps()
	var quad := QuadMesh.new()
	quad.size = size
	var node := Parts.part(self, quad, at, Vector3.ONE, Color.WHITE, true)
	var mat := node.material_override as StandardMaterial3D
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_repeat = false
	return node
