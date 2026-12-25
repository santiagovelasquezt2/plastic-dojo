extends Node3D
## ui_hud [20]. Broad glowing edge, floating cyan emblem and four knuckles.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
const CYAN := Color("61eaff")
## The edge runs through one colour cycle, whoever stands there. Read frame by
## frame from 4FBm7_KmQbI 1206.5-1209 and 1237.4-1240 s: the green returns every
## 52 frames at 60 fps and lasts 11 of them.
const PERIOD := 52.0 / 60
const CYCLE := [[0.0, "70cb80"], [.06, "80f190"], [.13, "9bfbcc"], [.24, "bcfbf9"], [.36, "e2fafc"],
	[.42, "fcfbfd"], [.72, "fcfbfd"], [.80, "d0effd"], [.88, "bce4fb"], [.95, "82d3cc"], [1.0, "70cb80"]]
var width := 4.0
var stripe: MeshInstance3D
var halo: MeshInstance3D
var holder := -1
var _gradient := Gradient.new()
var _clock := 0.0


func _ready() -> void:
	_gradient.offsets = PackedFloat32Array(CYCLE.map(func(stop: Array) -> float: return stop[0]))
	_gradient.colors = PackedColorArray(CYCLE.map(func(stop: Array) -> Color: return Color(stop[1])))
	var center := Vector3(0, 0.05, 0.59)
	stripe = Parts.part(self, BoxMesh.new(), center, Vector3(width, .05, .08), CYAN, true)
	halo = Parts.glow(self, center + Vector3.BACK * .08, Vector2(width * 1.36, .45), CYAN)
	var palm := Vector3(0, .52, .65)
	Parts.glow(self, palm, Vector2(1.35, 1.35), CYAN)
	Parts.part(self, SphereMesh.new(), palm, Vector3(.51,.37,.21), CYAN, true)
	Parts.part(self, BoxMesh.new(), palm + Vector3.DOWN * .18, Vector3(.33,.11,.15), Color.WHITE, true)
	for i in 4:
		var offset := Vector3((i - 1.5) * .128, .16 - .02 * absf(i - 1.5), .04)
		Parts.part(self, SphereMesh.new(), palm + offset, Vector3(.124,.24,.13), Color.WHITE, true)
	Parts.part(self, SphereMesh.new(), palm + Vector3(-.14,0,.1), Vector3(.25,.12,.11), Color.WHITE, true)
	_tint()


func set_holder(index: int) -> void:
	holder = index


func _physics_process(dt: float) -> void:
	_clock = fposmod(_clock + dt, PERIOD)
	_tint()


func _tint() -> void:
	var color := _gradient.sample(_clock / PERIOD)
	stripe.material_override.albedo_color = color
	# A violet fringe stays around the edge through the whole turn (1ueveCIqD-Q 4-5 s).
	halo.material_override.albedo_color = color.lerp(Color("8a5cff"), .5) * .7
