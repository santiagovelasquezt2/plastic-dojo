extends Node3D
## ui_hud [20] and S 1200-1245 s. A bright edge along the deck and a floating
## crown. Both run through one colour cycle whoever stands there. Each point pops
## a small gold crown out of the scorer's head (S 1211-1213 s).
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## Read frame by frame from S 1206.5-1209 and 1237.4-1240 s: 0.85-0.9 s a turn.
const PERIOD := 0.9
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
var width := 4.0
var stripe: MeshInstance3D
var halo: MeshInstance3D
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
	var center := Vector3(0, 0.05, 0.59)
	stripe = Parts.part(self, BoxMesh.new(), center, Vector3(width, .05, .08), Color.WHITE, true)
	halo = Parts.glow(self, center + Vector3.BACK * .08, Vector2(width * 1.12, .34), Color.WHITE)
	var at := Vector3(0, .42, .65)
	_emblem.append(Parts.glow(self, at, Vector2(.95, .95), Color.WHITE))
	_emblem.append_array(_crown(self, at, Color.WHITE))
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
	stripe.material_override.albedo_color = color
	halo.material_override.albedo_color = color
	# The emblem keeps a cyan body while the edge goes white (S 1208, 1uev 4 s).
	for node in _emblem:
		node.material_override.albedo_color = color * Color(.36, .86, .9)
	_emblem[0].material_override.albedo_color = color * Color(.1, .34, .38)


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


static func _crown(parent: Node3D, at: Vector3, color: Color) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	made.append(Parts.part(parent, BoxMesh.new(), at + Vector3.DOWN * .12, Vector3(.34, .11, .08), color, true))
	for i in 5:
		var lean := (i - 2) * .24
		var up := Vector3(sin(lean), cos(lean), 0)
		var root_at := at + Vector3((i - 2) * .07, -.07, 0)
		var prong := Parts.part(parent, BoxMesh.new(), root_at + up * .09, Vector3(.062, .2, .06), color, true)
		prong.rotation.z = -lean
		made.append(prong)
		made.append(Parts.part(parent, SphereMesh.new(), root_at + up * .2, Vector3.ONE * .085, color, true))
	return made
