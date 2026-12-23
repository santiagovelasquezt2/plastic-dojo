extends Node3D
## ui_hud [20]. Broad glowing edge, floating cyan emblem and four knuckles.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
const TINTS := [Color("61eaff"), Color("09ff00"), Color("385aff"), Color("fff807"), Color("e00000")]
var width := 4.0
var stripe: MeshInstance3D
var halo: MeshInstance3D


func _ready() -> void:
	var center := Vector3(0, 0.05, 0.59)
	stripe = Parts.part(self, BoxMesh.new(), center, Vector3(width, .05, .08), TINTS[0], true)
	halo = Parts.glow(self, center + Vector3.BACK * .08, Vector2(width * 1.36, .45), TINTS[0])
	var palm := Vector3(0, .52, .65)
	Parts.glow(self, palm, Vector2(1.35, 1.35), TINTS[0])
	Parts.part(self, SphereMesh.new(), palm, Vector3(.51,.37,.21), TINTS[0], true)
	Parts.part(self, BoxMesh.new(), palm + Vector3.DOWN * .18, Vector3(.33,.11,.15), Color.WHITE, true)
	for i in 4:
		var offset := Vector3((i - 1.5) * .128, .16 - .02 * absf(i - 1.5), .04)
		Parts.part(self, SphereMesh.new(), palm + offset, Vector3(.124,.24,.13), Color.WHITE, true)
	Parts.part(self, SphereMesh.new(), palm + Vector3(-.14,0,.1), Vector3(.25,.12,.11), Color.WHITE, true)


func set_holder(index: int) -> void:
	stripe.material_override.albedo_color = TINTS[index + 1]
	halo.material_override.albedo_color = TINTS[index + 1]
