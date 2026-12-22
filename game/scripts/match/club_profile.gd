extends RefCounted
## Local-only cabinet. Reads have no side effects, including on a fresh install.
const STAGES := ["Lantern Cliff Courtyard", "Tidal Workshop", "Sunpetal Grove", "Orbit Foundry"]
const TRIMS := ["Original", "Milk white", "Baoerine", "Jade", "Gold leaf"]
const COLORS := [Color.WHITE, Color("fff3da"), Color("ff6321"), Color("00caa4"), Color("ffca38")]
const PARTS := ["Headgear", "Lenses", "Collar", "Gloves", "Knees", "Boots"]
const HATS := ["Spikes", "Reed hat", "Topknot", "Streamers"]
var path := "user://dojo_club.cfg"
var stage := 0
var music := 2
var best := {}
var slots: Array[PackedInt32Array] = []
var selected := PackedInt32Array([-1, -1, -1, -1])


func _init(file := "user://dojo_club.cfg") -> void:
	path = file
	var data := ConfigFile.new()
	if FileAccess.file_exists(path):
		data.load(path)
	stage = clampi(int(data.get_value("club", "stage", 0)), 0, STAGES.size() - 1)
	music = clampi(int(data.get_value("club", "music", 2)), 0, 3)
	for i in 5:
		var parts := PackedInt32Array()
		for j in PARTS.size():
			var value := int(data.get_value("look%d" % i, PARTS[j], i % 4 if j == 0 else 0))
			parts.append(clampi(value, 0, 3 if j == 0 else 4))
		slots.append(parts)
	for i in 4:
		selected[i] = clampi(int(data.get_value("players", str(i), -1)), -1, 4)
	if data.has_section("scores"):
		for key in data.get_section_keys("scores"):
			best[key] = maxi(0, int(data.get_value("scores", key)))


func save() -> Error:
	var data := ConfigFile.new()
	data.set_value("club", "stage", stage)
	data.set_value("club", "music", music)
	for i in slots.size():
		for j in PARTS.size():
			data.set_value("look%d" % i, PARTS[j], slots[i][j])
	for i in 4:
		data.set_value("players", str(i), selected[i])
	for key in best:
		data.set_value("scores", key, best[key])
	return data.save(path)


func look(id: int) -> PackedInt32Array:
	return slots[selected[id]] if selected[id] >= 0 else PackedInt32Array()


static func medal(drill: Dictionary, score: int) -> String:
	if score >= drill.gold:
		return "Gold"
	if score >= drill.silver:
		return "Silver"
	if score >= drill.bronze:
		return "Bronze"
	return ""


# Decorative soft plastic shells follow the existing mesh holders. The
# collision bodies, joint motors, masses and scoring radii stay untouched.
static func decorate(f: RagdollFighter, parts: PackedInt32Array) -> void:
	if parts.size() != PARTS.size():
		return
	for index in range(1, parts.size()):
		if parts[index] == 0:
			continue
		var ink := StandardMaterial3D.new()
		ink.albedo_color = COLORS[parts[index]]
		ink.metallic = 0.55 if parts[index] == 4 else 0.08
		ink.roughness = 0.24
		for side in ["l", "r"]:
			var x := -1.0 if side == "l" else 1.0
			match index:
				1:
					var lens := TorusMesh.new()
					lens.inner_radius = 0.045
					lens.outer_radius = 0.061
					lens.rings = 18
					lens.ring_segments = 8
					var rim := _part(f._visual_nodes.head, lens, ink, Vector3(0.198, 0.012, 0.081 * x))
					rim.rotation = Vector3(0, -0.39 * x, -PI * 0.5)
				2:
					_oval(f._visual_nodes.torso, ink, Vector3(0, 0.10, x * 0.15), Vector3(0.32, 0.155, 0.19))
				3:
					_oval(f._visual_nodes["lower_arm_" + side], ink, Vector3(0, -0.11, 0), Vector3(0.223, 0.216, 0.212))
				4:
					_oval(f._visual_nodes["upper_leg_" + side], ink, Vector3(0, -0.126, 0), Vector3(0.216, 0.11, 0.215))
				5:
					_oval(f._visual_nodes["lower_leg_" + side], ink, Vector3(0.049, -0.144, 0), Vector3(0.30, 0.135, 0.194))


static func _oval(parent: Node3D, ink: Material, at: Vector3, size: Vector3) -> void:
	var shell := SphereMesh.new()
	shell.radial_segments = 16
	shell.rings = 8
	_part(parent, shell, ink, at).scale = size


static func _part(parent: Node3D, mesh: Mesh, ink: Material, at: Vector3) -> MeshInstance3D:
	var ornament := MeshInstance3D.new()
	ornament.name = "ClubTrim"
	mesh.material = ink
	ornament.mesh = mesh
	ornament.position = at
	parent.add_child(ornament)
	return ornament
