extends Node3D
## ui_hud [20] and S 1200-1245 s. A bright edge along the deck and a floating
## crown. Both run through one colour cycle whoever stands there; the gold crown
## over the holder's pointer (combat_hud) tells players who is scoring.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
## Read frame by frame from S 1206.5-1209 and 1237.4-1240 s: 0.85 s a turn.
const PERIOD := 0.85
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
var width := 4.0
var stripe: MeshInstance3D
var halo: MeshInstance3D
var holder := -1
var _emblem: Array[MeshInstance3D] = []
var _gradient := Gradient.new()
var _clock := 0.0


func _ready() -> void:
	_gradient.offsets = PackedFloat32Array(CYCLE.map(func(stop: Array) -> float: return stop[0]))
	_gradient.colors = PackedColorArray(CYCLE.map(func(stop: Array) -> Color: return Color(stop[1])))
	var center := Vector3(0, 0.05, 0.59)
	stripe = Parts.part(self, BoxMesh.new(), center, Vector3(width, .05, .08), Color.WHITE, true)
	halo = Parts.glow(self, center + Vector3.BACK * .08, Vector2(width * 1.12, .34), Color.WHITE)
	var crown := Vector3(0, .42, .65)
	_emblem.append(Parts.glow(self, crown, Vector2(.95, .95), Color.WHITE))
	_emblem.append(Parts.part(self, BoxMesh.new(), crown + Vector3.DOWN * .12, Vector3(.34, .11, .08), Color.WHITE, true))
	for i in 5:
		var lean := (i - 2) * .24
		var up := Vector3(sin(lean), cos(lean), 0)
		var root_at := crown + Vector3((i - 2) * .07, -.07, 0)
		var prong := Parts.part(self, BoxMesh.new(), root_at + up * .09, Vector3(.062, .2, .06), Color.WHITE, true)
		prong.rotation.z = -lean
		_emblem.append(prong)
		_emblem.append(Parts.part(self, SphereMesh.new(), root_at + up * .2, Vector3.ONE * .085, Color.WHITE, true))
	_tint()


func _physics_process(dt: float) -> void:
	_clock = fposmod(_clock + dt, PERIOD)
	_tint()


func _tint() -> void:
	var color := _gradient.sample(_clock / PERIOD)
	for node in [stripe, halo] + _emblem:
		node.material_override.albedo_color = color


func set_holder(index: int) -> void:
	holder = index
