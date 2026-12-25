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
var _bloom: Array[MeshInstance3D] = [] # Soft light in front of the City Park edge.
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
	_emblem.append_array(_crown(self, at, Color.WHITE, Color.WHITE))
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
	if worn:
		_bloom[0].material_override.albedo_color = color.lerp(Color("8a7bff"), .5) * .7
	# A violet fringe stays above the edge through the whole cycle (1uev 4-5 s).
	halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .8 if worn else .5) * (.85 if worn else .7)
	# White light round mint strokes, and all of it green when the edge is (4FBm7 1207.4 s).
	var white := smoothstep(.45, .8, color.r)
	_emblem[0].material_override.albedo_color = color * Color(.06, .2, .34)
	_emblem[1].material_override.albedo_color = Color(.2, .85, .25, .8).lerp(Color(1, .985, 1, 1), white)
	_emblem[2].material_override.albedo_color = Color(.08, .85, .35).lerp(Color(.04, .93, .86), white)


func set_holder(index: int) -> void:
	holder = index


func pop_crown(head: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = head
	node.rotation.z = _random.randf_range(-.2, .2)
	node.scale = Vector3.ONE * .01
	var parts := _crown(node, Vector3.ZERO, Color("ffcc20"), Color("f2ac00"))
	_gold.append({node = node, parts = parts, age = 0.0, from = head,
			rise = Vector3(_random.randf_range(-.24, .24), .62, .25)})


## 4FBm7 1206.8-1211.4 s: four splayed prongs with round tips and V notches between them,
## on a block with a wider foot. Drawn as strokes: ends and half width. at is its middle.
const STROKES := [[-.125, -.03, -.19, .1, .026], [-.05, -.02, -.066, .18, .028], [.05, -.02, .066, .18, .028],
	[.125, -.03, .19, .1, .026], [-.105, -.055, .105, -.055, .044], [-.15, -.17, .15, -.17, .02], [-.15, -.187, .15, -.187, .02]]
const CROWN_EXTENT := .64 # side of the square that holds the crown and its glow
static var _ink: ImageTexture
static var _light: ImageTexture


## The light round the strokes, then the strokes.
static func _crown(parent: Node3D, at: Vector3, light: Color, ink: Color) -> Array[MeshInstance3D]:
	if not _ink:
		_draw_crown()
	var made: Array[MeshInstance3D] = []
	for layer in 2:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * CROWN_EXTENT
		var node := _luminous(parent, quad, at + Vector3.BACK * .004 * layer, [light, ink][layer])
		node.material_override.albedo_texture = [_light, _ink][layer]
		node.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override.render_priority = layer
		node.material_override.texture_repeat = false
		made.append(node)
	return made


static func _draw_crown() -> void:
	const SIDE := 96
	var ink := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var light := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for x in SIDE:
		for y in SIDE:
			var point := (Vector2(x, SIDE - 1 - y) + Vector2(.5, .5)) / SIDE * CROWN_EXTENT - Vector2.ONE * CROWN_EXTENT * .5
			var gap := INF
			for stroke: Array in STROKES:
				var near := Geometry2D.get_closest_point_to_segment(point, Vector2(stroke[0], stroke[1]), Vector2(stroke[2], stroke[3]))
				gap = minf(gap, point.distance_to(near) - stroke[4])
			ink.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(-.012, .008, gap)))
			var glow := 1.0 - smoothstep(.026, .04, gap)
			light.set_pixel(x, y, Color(1, 1, 1, maxf(glow, .4 * (1.0 - smoothstep(.02, .09, gap)))))
	ink.generate_mipmaps()
	light.generate_mipmaps()
	_ink = ImageTexture.create_from_image(ink)
	_light = ImageTexture.create_from_image(light)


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
