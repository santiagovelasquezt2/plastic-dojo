extends Node3D
## ui_hud [20]. Broad glowing edge, a crown that stands on the deck and small
## gold crowns that rise over the holder, one for each point.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## The edge runs through one colour cycle, whoever stands there. Read frame by
## frame from 4FBm7_KmQbI 1206.5-1209 and 1237.4-1240 s: the green returns every
## 52 frames at 60 fps and lasts 11 of them.
const PERIOD := 52.0 / 60
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
## The emblem and the rising crowns are one glyph: a crown. Read pixel by pixel
## from gYKXwta95RE 3 s (42 px high, 44 px wide): two upright inner prongs and
## two shorter splayed outer prongs with round tips, a body that narrows to a
## waist, and a foot band. Lighter light fills the outline between and round
## these strokes. gYKXwta95RE 633 s and 1ueveCIqD-Q 83 s agree. The unit is the
## height of the lit outline. The foot is at y = 0 and x is mirrored.
const PRONG_LINES := [[Vector2(.125, .56), Vector2(.125, .895)], [Vector2(.33, .56), Vector2(.415, .76)]]
const PRONG_RADIUS := .055
const BODY := [Vector2(-.05, .325), Vector2(.297, .325), Vector2(.355, .585), Vector2(-.05, .585)]
const FOOT := Rect2(-.325, .05, .65, .155)
## Light between the strokes: from the foot to the body, and between the prongs
## up to a shallow notch. Then RIM of light round all of it.
const WEB := [Vector2(-.05, .12), Vector2(.285, .12), Vector2(.285, .40), Vector2(.33, .56),
	Vector2(.415, .76), Vector2(.125, .79), Vector2(.125, .90), Vector2(-.05, .90)]
const RIM := .05
const SOFT := .02
const GLYPH_SPAN := 1.6
const GLYPH_PIXELS := 128
const LIGHT_STRENGTH := .45
const LIGHT_REACH := .12
enum {LIGHT, OUTLINE, PRONGS, BLOCK}
## Body and foot with the white edge 7cfcfd (1ueveCIqD-Q 83 s), cyan 49fffe
## (gYKXwta95RE 3 s), mint 42fdd7 (1ueveCIqD-Q 43 s), green 1aff63 (gYKXwta95RE
## 633 s): the hue of the edge, deeper, and cyan when the edge is white or blue.
## The light round them is near white with the white edge (d0ffff), lighter than
## the strokes with cyan (87ffff) and mint (6bfee3), and a darker, paler green
## with the green edge (31c14f to 40b857).
const CYAN_HUE := .5
const DEEP_EDGE := .45
const OUTLINE_WHITE := [.64, .1]
const OUTLINE_SHADE := .22
## The thin prongs are between the two: almost the light with the white edge,
## nearer to the body colour with cyan (5cfffb) and green (3ddd6f).
const PRONG_DEPTH := [.3, .6]
## Lit outline 0.28 to 0.35 H high in those frames. Its base is on the deck, in
## front of the fighters and behind the edge strip (1ueveCIqD-Q 73 s: base
## 0.13 H below the feet line and 0.2 H above the strip). No reference frame has
## a limb over the emblem: it stands clear of a posed leg, 0.18 m from the strip.
const EMBLEM_AT := Vector3(0, 0, 0.45)
const EMBLEM_HEIGHT := 0.53
## Crowns: the same glyph at half the size of the emblem (12 against 24 px at
## gYKXwta95RE 633 s, 19 against 38 px in ui_hud [20]), lemon yellow f4f538 with
## a lighter outline, each at its own tilt. gYKXwta95RE 633 s shows three at
## once between the head and 0.3 H above the seat marker.
const CROWN_HEIGHT := 0.27
const CROWN_LIFE := 0.7
const CROWN_RISE := 1.6
const CROWN_DRIFT := [-0.2, 0.17, -0.05, 0.24, -0.26, 0.08]
const CROWN_TILT := [-0.32, 0.12, 0.26, -0.1, 0.2, -0.22]
const GOLD := Color("f2ec3c")
const GOLD_PRONGS := Color("f7f164")
const GOLD_OUTLINE := Color("fffaa0")
static var _glyph: Array[ImageTexture] = []
var width := 4.0
var front := 0.59 # just clear of the deck's front face
var worn := false # City Park's courtyard edge; the other decks are cut straight
var stripe: MeshInstance3D
var halo: MeshInstance3D
var _bloom: MeshInstance3D # Soft light in front of the City Park edge.
var emblem: Node3D
var holder := -1
var _gradient := Gradient.new()
var _clock := 0.0
var _crowns: Array[Node3D] = []
var _crown_count := 0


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
	if worn:
		_bloom = Parts.glow(self, center + Vector3(0, 0, .1), Vector2(width * 1.05, .2), Color.WHITE)
	emblem = _crown(EMBLEM_HEIGHT, Vector3.UP * EMBLEM_HEIGHT * .5)
	emblem.name = "Emblem"
	emblem.position = EMBLEM_AT
	_tint()


func set_holder(index: int) -> void:
	holder = index


## One gold crown that rises from `at` (world) and fades. The mode sends one for
## each point.
func spawn_crown(at: Vector3) -> void:
	# Mode ticks can run ahead of drawn frames (benches, the winner hold).
	if _crowns.size() >= 8:
		_crowns.pop_front().queue_free()
	var node := _crown(CROWN_HEIGHT, Vector3.ZERO)
	node.top_level = true
	node.global_position = at + Vector3(CROWN_DRIFT[_crown_count % CROWN_DRIFT.size()], 0, .3)
	node.rotation.z = CROWN_TILT[_crown_count % CROWN_TILT.size()]
	_crown_count += 1
	_paint(node, GOLD, GOLD_PRONGS, GOLD_OUTLINE, 1.0)
	node.set_meta(&"age", 0.0)
	_crowns.append(node)


## The crowns in the air at this instant, oldest first.
func crowns() -> Array[Node3D]:
	return _crowns


func _physics_process(dt: float) -> void:
	_clock = fposmod(_clock + dt, PERIOD)
	_tint()
	for i in range(_crowns.size() - 1, -1, -1):
		var node := _crowns[i]
		var age: float = node.get_meta(&"age") + dt
		if age >= CROWN_LIFE - 0.000001:
			_crowns.remove_at(i)
			node.queue_free()
			continue
		node.set_meta(&"age", age)
		node.global_position.y += CROWN_RISE * dt
		# A short pop, then a fade over the last third.
		node.scale = Vector3.ONE * minf(1.0, .55 + 4.5 * age)
		_paint(node, GOLD, GOLD_PRONGS, GOLD_OUTLINE, clampf((CROWN_LIFE - age) / (CROWN_LIFE * .34), 0.0, 1.0))


func _tint() -> void:
	var color := _gradient.sample(_clock / PERIOD)
	stripe.material_override.albedo_color = color.lerp(Color("8f96ff"), .4) if worn else color
	if worn:
		_bloom.material_override.albedo_color = color.lerp(Color("8a7bff"), .5) * .7
		# A violet fringe stays above the edge through the whole cycle (1uev 4-5 s).
		halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .8) * .85
	else:
		# Violet beside the white, more of it beside the blue, none beside the green, which is
		# also the narrowest (4FBm7 1207-1208.2 s, 1uev 4.2-4.8 s).
		stripe.scale.y = lerpf(.6, 1, color.r) - 4 * maxf(0, color.b - color.g)
		halo.material_override.albedo_color = Color(color.lerp(Color("4d1aff"), clampf(.35 + 3.5 * (color.b - color.g), 0, 1)),
				clampf(1.8 * color.r - .5, 0, 1))
	_paint(emblem, emblem_color(), emblem_prongs(), emblem_outline(), 1.0)


## How deep the colour of the edge is at this instant: 0 white, 1 green.
func _depth() -> float:
	return clampf(_gradient.sample(_clock / PERIOD).s / DEEP_EDGE, 0.0, 1.0)


## The body and the foot of the emblem at this instant.
func emblem_color() -> Color:
	var hue := minf(_gradient.sample(_clock / PERIOD).h, CYAN_HUE)
	return Color.from_hsv(lerpf(CYAN_HUE, hue, _depth()), lerpf(.5, .86, _depth()), 1.0)


## The light between and round the strokes of the emblem at this instant.
func emblem_outline() -> Color:
	var lit := emblem_color().lerp(Color.WHITE, lerpf(OUTLINE_WHITE[0], OUTLINE_WHITE[1], _depth() * _depth()))
	return lit.darkened(OUTLINE_SHADE * smoothstep(.85, 1.0, _depth()))


## The prongs of the emblem at this instant.
func emblem_prongs() -> Color:
	return emblem_outline().lerp(emblem_color(), lerpf(PRONG_DEPTH[0], PRONG_DEPTH[1], minf(1.0, 2.0 * _depth())))


## Distance from `point` to the body and the foot of the glyph, negative inside.
static func block_distance(point: Vector2) -> float:
	var p := Vector2(absf(point.x), point.y)
	return minf(_polygon(p, BODY), _box(p, FOOT))


## Distance from `point` to the prongs of the glyph, negative inside.
static func prong_distance(point: Vector2) -> float:
	var p := Vector2(absf(point.x), point.y)
	var gap := INF
	for prong: Array in PRONG_LINES:
		gap = minf(gap, p.distance_to(Geometry2D.get_closest_point_to_segment(p, prong[0], prong[1])) - PRONG_RADIUS)
	return gap


## Distance from `point` to the lit outline of the glyph, negative inside.
static func outline_distance(point: Vector2) -> float:
	var web := _polygon(Vector2(absf(point.x), point.y), WEB)
	return minf(web, minf(block_distance(point), prong_distance(point))) - RIM


static func _box(point: Vector2, box: Rect2) -> float:
	var out := (point - box.get_center()).abs() - box.size * .5
	return Vector2(maxf(out.x, 0.0), maxf(out.y, 0.0)).length() + minf(maxf(out.x, out.y), 0.0)


static func _polygon(point: Vector2, corners: Array) -> float:
	var gap := INF
	for i in corners.size():
		var near := Geometry2D.get_closest_point_to_segment(point, corners[i], corners[(i + 1) % corners.size()])
		gap = minf(gap, point.distance_to(near))
	return -gap if Geometry2D.is_point_in_polygon(point, PackedVector2Array(corners)) else gap


## The glyph as four masks: soft light, lit outline, prongs, body and foot.
## The middle of each mask is the middle of the glyph.
static func _masks() -> Array[ImageTexture]:
	if _glyph.is_empty():
		var images: Array[Image] = []
		for layer in 4:
			images.append(Image.create(GLYPH_PIXELS, GLYPH_PIXELS, false, Image.FORMAT_RGBA8))
		var texel := GLYPH_SPAN / GLYPH_PIXELS
		for x in GLYPH_PIXELS:
			for y in GLYPH_PIXELS:
				var point := Vector2((x + .5) * texel - GLYPH_SPAN * .5, .5 + GLYPH_SPAN * .5 - (y + .5) * texel)
				var outline := outline_distance(point)
				var light := exp(-pow(maxf(outline, 0.0) / LIGHT_REACH, 2.0)) * (1.0 - smoothstep(.2, .27, outline))
				images[LIGHT].set_pixel(x, y, Color(1, 1, 1, LIGHT_STRENGTH * light))
				images[OUTLINE].set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(-SOFT, SOFT, outline)))
				images[PRONGS].set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(-SOFT, SOFT, prong_distance(point))))
				images[BLOCK].set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(-SOFT, SOFT, block_distance(point))))
		for image in images:
			image.generate_mipmaps()
			_glyph.append(ImageTexture.create_from_image(image))
	return _glyph


## A crown `height` high from foot to prong tip, its middle at `middle`. The
## layers draw after the edge strip, in the order light, outline, prongs, body.
func _crown(height: float, middle: Vector3) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	for layer in 4:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * GLYPH_SPAN * height
		var piece := Parts.part(node, quad, middle + Vector3.BACK * .004 * layer, Vector3.ONE, Color.WHITE, true)
		piece.name = ["Light", "Outline", "Prongs", "Block"][layer]
		var mat := piece.material_override as StandardMaterial3D
		mat.albedo_texture = _masks()[layer]
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.texture_repeat = false
		mat.render_priority = layer + 1
		if layer == LIGHT:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return node


func _paint(crown: Node3D, block: Color, prongs: Color, outline: Color, alpha: float) -> void:
	var colors := [block, outline, prongs, block]
	for layer in 4:
		var piece: MeshInstance3D = crown.get_child(layer)
		piece.material_override.albedo_color = Color(colors[layer], alpha)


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
