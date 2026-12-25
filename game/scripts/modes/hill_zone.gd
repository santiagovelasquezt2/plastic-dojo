extends Node3D
## ui_hud [20] and S 1200-1245 s. A bright edge along the deck and a floating
## crown. Both run through one colour cycle whoever stands there. Each point pops
## a small gold crown out of the scorer's head (S 1211-1213 s).
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## Read frame by frame from S 1206.5-1209 and 1237.4-1240 s. The green returns every
## 52 frames at 60 fps and lasts 11 of them. At its deepest it lies between the yellow green of
## 1207.33 s and the teal of City Park (1uev 4.67 s).
const PERIOD := 52.0 / 60
const CYCLE := [[0.0, "6cac64"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "6cac64"]]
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
		# 4FBm7 1196-1229 s: at every zoom the light is 0.15-0.17 units thick at half its
		# brightness, and full up to the last 0.025 of its length at each end. The core clips
		# to white. The violet round it reaches a little further, so it also shows at the ends.
		stripe = _band(center, Vector2(width * 1.03, .3), .452, 1.7)
		halo = _band(center + Vector3.BACK * -.01, Vector2(width * 1.05, .58), .338, 1.69)
	var at := Vector3(0, .42, .65)
	_emblem.append(Parts.glow(self, at, Vector2(1.5, 1.4), Color.WHITE))
	_emblem.append_array(_crown(self, at, [Color.WHITE, Color.WHITE, Color.WHITE]))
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
		halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .8) * .85
	else:
		# Violet beside the white, more of it beside the blue, none beside the green, which is
		# also the narrowest (4FBm7 1207-1208.2 s, 1uev 4.2-4.8 s).
		stripe.scale.y = lerpf(.6, 1, color.r) - 4 * maxf(0, color.b - color.g)
		halo.material_override.albedo_color = Color(color.lerp(Color("4d1aff"), clampf(.35 + 3.5 * (color.b - color.g), 0, 1)),
				clampf(1.8 * color.r - .5, 0, 1))
	_emblem[0].material_override.albedo_color = color * Color(.06, .2, .34)
	# Read off every fourth frame of the same turn. The tips hold half the red of the
	# edge, so they are cyan beside white and emerald beside green. The heart and the foot
	# are paler, the rim palest.
	var paints := [Color(.55 + .5 * color.r, 1.5 * color.g, .25 + .75 * color.b),
			Color(.52 * color.r, 1.28 * color.g, 1.3 * color.b), Color(.36 + .52 * color.r, 1.5 * color.g, 1.45 * color.b)]
	for i in paints.size():
		_emblem[i + 1].material_override.albedo_color = paints[i].clamp()


func set_holder(index: int) -> void:
	holder = index


func pop_crown(head: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = head
	node.rotation.z = _random.randf_range(-.2, .2)
	node.scale = Vector3.ONE * .01
	# 1207.7-1208.4 s: bright yellow prongs, amber towards the foot.
	var parts := _crown(node, Vector3.ZERO, [Color("ffdc68"), Color("ffe63a"), Color("fac02c")])
	_gold.append({node = node, parts = parts, age = 0.0, from = head,
			rise = Vector3(_random.randf_range(-.24, .24), .62, .25)})


## 4FBm7 1206.8-1211.4 s: four splayed prongs with round tips and V notches between them,
## on a block with a wider foot. Drawn as strokes: ends and half width. at is its middle.
const STROKES := [[-.125, -.03, -.19, .1, .026], [-.05, -.02, -.066, .18, .028], [.05, -.02, .066, .18, .028],
	[.125, -.03, .19, .1, .026], [-.105, -.055, .105, -.055, .044], [-.15, -.17, .15, -.17, .02], [-.15, -.187, .15, -.187, .02]]
const CROWN_EXTENT := .64 # side of the square that holds the crown and its glow
static var _layers: Array[ImageTexture] = []


## From back to front: the light round the strokes, the strokes, their heart and foot.
static func _crown(parent: Node3D, at: Vector3, paints: Array) -> Array[MeshInstance3D]:
	if _layers.is_empty():
		_draw_crown()
	var made: Array[MeshInstance3D] = []
	for layer in _layers.size():
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * CROWN_EXTENT
		var node := _luminous(parent, quad, at + Vector3.BACK * .004 * layer, paints[layer])
		node.material_override.albedo_texture = _layers[layer]
		node.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override.render_priority = layer
		node.material_override.texture_repeat = false
		made.append(node)
	return made


static func _draw_crown() -> void:
	const SIDE := 128
	var images: Array[Image] = []
	for layer in 3:
		images.append(Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8))
	for x in SIDE:
		for y in SIDE:
			var point := (Vector2(x, SIDE - 1 - y) + Vector2(.5, .5)) / SIDE * CROWN_EXTENT - Vector2.ONE * CROWN_EXTENT * .5
			var gap := INF
			for stroke: Array in STROKES:
				var near := Geometry2D.get_closest_point_to_segment(point, Vector2(stroke[0], stroke[1]), Vector2(stroke[2], stroke[3]))
				gap = minf(gap, point.distance_to(near) - stroke[4])
			var ink := 1.0 - smoothstep(-.012, .008, gap)
			var light := maxf(1.0 - smoothstep(.026, .04, gap), .4 * (1.0 - smoothstep(.02, .09, gap)))
			images[0].set_pixel(x, y, Color(1, 1, 1, light))
			images[1].set_pixel(x, y, Color(1, 1, 1, ink))
			images[2].set_pixel(x, y, Color(1, 1, 1, ink * (1.0 - smoothstep(-.05, .07, point.y))))
	for image in images:
		image.generate_mipmaps()
		_layers.append(ImageTexture.create_from_image(image))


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


## A soft horizontal band: Gaussian across and clipped at full, faded tips along.
func _band(at: Vector3, size: Vector2, spread: float, strength: float) -> MeshInstance3D:
	var image := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	for x in 256:
		var u := absf(x / 255.0 * 2.0 - 1.0)
		var fade := 1.0 - smoothstep(0.93, 1.0, u)
		for y in 64:
			var v := absf((y - 31.5) / 32.0)
			var alpha := minf(1, exp(-pow(v / spread, 2.0)) * strength) * (1.0 - smoothstep(0.75, 1.0, v))
			image.set_pixel(x, y, Color(1, 1, 1, alpha * fade))
	image.generate_mipmaps()
	var quad := QuadMesh.new()
	quad.size = size
	var node := Parts.part(self, quad, at, Vector3.ONE, Color.WHITE, true)
	var mat := node.material_override as StandardMaterial3D
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_repeat = false
	return node
