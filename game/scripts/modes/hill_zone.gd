extends Node3D
## ui_hud [20]. Broad glowing edge, an emblem that stands on the deck and gold
## crowns that rise over a holder who poses.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## The edge runs through one colour cycle, whoever stands there. Read frame by
## frame from 4FBm7_KmQbI 1206.5-1209 and 1237.4-1240 s: the green returns every
## 52 frames at 60 fps and lasts 11 of them.
const PERIOD := 52.0 / 60
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
## Multipliers on the cycle colour, so the white phase reads cyan-white in the
## middle and lavender at the ends (monitor-2338 hill_edge_versus_27f5537f).
const CENTRE_TINT := Color("d8f8ff")
const END_TINT := Color("d8c8ff")
## The emblem has one colour, the colour of the edge at that instant, more
## saturated than the bloomed strip. Core samples: green 34e166 (gYKXwta95RE
## 633 s), cyan 77fffe (gYKXwta95RE 3 s), 74f7fd to c9feff (1ueveCIqD-Q research
## frames 0011, 0003), pale e3feff in the white phase (4FBm7_KmQbI 1263 s). The
## knuckles read a little lighter than the palm in each of those frames.
const EMBLEM_SATURATION := 1.6
const KNUCKLE_LIFT := 0.3
## Its base is on the deck, in front of the fighters and behind the edge strip
## (1ueveCIqD-Q 43 s, gYKXwta95RE 633 s). The glow ends about 0.1 H outside it.
const EMBLEM_AT := Vector3(0, 0.245, 0.32)
const EMBLEM_GLOW := 0.86
## Crowns: gYKXwta95RE 633 s shows three at once between the head and 0.3 H
## above the seat marker, each about 0.17 H wide. 1ueveCIqD-Q 53 s and 73 s
## show two.
const CROWN_LIFE := 0.7
const CROWN_RISE := 1.6
const CROWN_DRIFT := [-0.2, 0.17, -0.05, 0.24, -0.26, 0.08]
const GOLD := Color("ffd23c")
var width := 4.0
var stripe: MeshInstance3D
var halo: MeshInstance3D
var emblem: Node3D
var holder := -1
var _gradient := Gradient.new()
var _clock := 0.0
var _emblem_glow: MeshInstance3D
var _palm: Array[MeshInstance3D] = []
var _knuckles: Array[MeshInstance3D] = []
var _crowns: Array[Node3D] = []
var _crown_count := 0


func _ready() -> void:
	_gradient.offsets = PackedFloat32Array(CYCLE.map(func(stop: Array) -> float: return stop[0]))
	_gradient.colors = PackedColorArray(CYCLE.map(func(stop: Array) -> Color: return Color(stop[1])))
	var center := Vector3(0, 0.05, 0.63)
	stripe = _band(center, Vector2(width * 1.08, .2), .5, .95)
	halo = _band(center + Vector3.BACK * -.01, Vector2(width * 1.16, .58), .5, .65)
	emblem = Node3D.new()
	emblem.name = "Emblem"
	emblem.position = EMBLEM_AT
	add_child(emblem)
	_emblem_glow = Parts.glow(emblem, Vector3(0, .02, -.12), Vector2(EMBLEM_GLOW, EMBLEM_GLOW), Color.WHITE)
	_palm.append(Parts.part(emblem, SphereMesh.new(), Vector3.ZERO, Vector3(.51,.37,.21), Color.WHITE, true))
	_palm.append(Parts.part(emblem, BoxMesh.new(), Vector3.DOWN * .18, Vector3(.33,.11,.15), Color.WHITE, true))
	for i in 4:
		var offset := Vector3((i - 1.5) * .128, .16 - .02 * absf(i - 1.5), .04)
		_knuckles.append(Parts.part(emblem, SphereMesh.new(), offset, Vector3(.124,.24,.13), Color.WHITE, true))
	_knuckles.append(Parts.part(emblem, SphereMesh.new(), Vector3(-.14,0,.1), Vector3(.25,.12,.11), Color.WHITE, true))
	_tint()


func set_holder(index: int) -> void:
	holder = index


## One gold crown that rises from `at` (world) and fades. The mode sends one for
## each point of a holder who poses.
func spawn_crown(at: Vector3) -> void:
	# Mode ticks can run ahead of drawn frames (benches, the winner hold).
	if _crowns.size() >= 8:
		_crowns.pop_front().queue_free()
	var node := Node3D.new()
	node.top_level = true
	add_child(node)
	node.global_position = at + Vector3(CROWN_DRIFT[_crown_count % CROWN_DRIFT.size()], 0, .3)
	_crown_count += 1
	Parts.glow(node, Vector3(0, .05, -.03), Vector2(.62, .62), Color(GOLD, .5))
	Parts.part(node, BoxMesh.new(), Vector3.ZERO, Vector3(.29, .08, .07), GOLD, true)
	for i in 3:
		var point := Vector3((i - 1) * .1, .04 + (.085 if i == 1 else .07), 0)
		Parts.part(node, PrismMesh.new(), point, Vector3(.095, .17 if i == 1 else .14, .07), GOLD, true)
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
		var alpha := clampf((CROWN_LIFE - age) / (CROWN_LIFE * .34), 0.0, 1.0)
		for piece: MeshInstance3D in node.get_children():
			var mat := piece.material_override as StandardMaterial3D
			if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = alpha * (.5 if mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD else 1.0)


func _tint() -> void:
	var color := _gradient.sample(_clock / PERIOD)
	stripe.material_override.albedo_color = color
	# A violet fringe stays around the edge through the whole turn (1ueveCIqD-Q 4-5 s).
	halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .5) * .9
	var body := emblem_color()
	for piece in _palm:
		piece.material_override.albedo_color = body
	for piece in _knuckles:
		piece.material_override.albedo_color = body.lerp(Color.WHITE, KNUCKLE_LIFT)
	_emblem_glow.material_override.albedo_color = Color(body, .5)


## The edge colour of this instant, as the middle of the strip shows it.
func emblem_color() -> Color:
	var color := _gradient.sample(_clock / PERIOD)
	var vivid := Color.from_hsv(color.h, minf(1.0, color.s * EMBLEM_SATURATION), maxf(color.v, 0.9))
	return vivid * CENTRE_TINT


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
