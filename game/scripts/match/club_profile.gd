extends RefCounted
## Local-only cabinet. Reads have no side effects, including on a fresh install.
const STAGES := preload("res://scripts/match/stage_variants.gd").NAMES
const TRIMS := ["Original", "Milk white", "Baoerine", "Jade", "Gold leaf"]
const COLORS := [Color.WHITE, Color("fff3da"), Color("ff6321"), Color("00caa4"), Color("ffca38")]
const PARTS := ["Headgear", "Lenses", "Collar", "Gloves", "Knees", "Boots", "Gi", "Sash", "Finish"]
const HATS := ["Spikes", "Reed hat", "Topknot", "Streamers", "Chef hat", "Dragon crown", "Ninja hood", "Master beard"]
# IDs 0–3 are the fighter's stock hats. Keep saved outfit indices stable.
const HAT_MODELS := ["hat_chef", "hat_dragon_crown", "hat_ninja_hood", "hat_master_beard"]
const ACCESSORIES := {
	2: {"label": "Shoulder pads", "model": "acc_shoulder_pads", "rank": 2},
	7: {"label": "Back scroll", "model": "acc_back_scroll", "rank": 3},
}
const FINISH := ["Classic", "Satin", "High gloss"]
const ROUGHNESS := [0.22, 0.55, 0.07]
const MEDALS := ["", "Bronze", "Silver", "Gold", "Plastic"]
const REWARDS := ["Gold leaf", "Chef hat + shoulder pads", "Dragon crown + back scroll", "Ninja hood + master beard"]
const PRESETS := ["Scout", "Gardener", "Dancer", "Boxer"]
const OUTFITS := [
	[0, 1, 0, 0, 1, 0, 3, 1, 2], [1, 0, 3, 0, 0, 3, 1, 2, 1],
	[2, 0, 1, 0, 1, 1, 2, 3, 2], [3, 0, 0, 2, 3, 2, 0, 1, 0],
]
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
	if data.has_section("scores"):
		for key in data.get_section_keys("scores"):
			best[key] = maxi(0, int(data.get_value("scores", key)))

	# Scores are keyed by display name. Keep the best across previous titles.
	var renamed := {
		"Belt Basics": "Master Bao's Tutorial",
		"Master Pip's Tutorial": "Master Bao's Tutorial",
		"Sky Circuit": "Acrobatics",
		"Jugglery": "Kung Fu Juggling",
		"Catch & Cast": "Cleaning Up",
		"Chi Flight": "Way of the Firefly",
		"Last Stand": "Survival",
	}
	for old in renamed:
		var key: String = renamed[old]
		if best.has(old):
			best[key] = maxi(best.get(key, 0), best[old])
			best.erase(old)
	var rank := highest_rank()
	for i in 5:
		var parts := PackedInt32Array()
		for j in PARTS.size():
			var value := int(data.get_value("look%d" % i, PARTS[j], i % 4 if j == 0 else 0))
			parts.append(clampi(value, 0, choice_count(j, rank) - 1))
		slots.append(parts)
	for i in 4:
		selected[i] = clampi(int(data.get_value("players", str(i), -1)), -1, 4)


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
	if score >= drill.plastic:
		return "Plastic"
	if score >= drill.gold:
		return "Gold"
	if score >= drill.silver:
		return "Silver"
	if score >= drill.bronze:
		return "Bronze"
	return ""


func highest_rank() -> int:
	var rank := 0
	for drill in load("res://scripts/match/solo_drills.gd").DRILLS:
		rank = maxi(rank, MEDALS.find(medal(drill, best.get(drill.name, 0))))
	return rank


static func choice_count(index: int, rank: int) -> int:
	if index == 0:
		return HATS.size() if rank == 4 else 4 + maxi(0, rank - 1)
	if index == 8:
		return FINISH.size()
	if ACCESSORIES.has(index) and rank >= ACCESSORIES[index].rank:
		return TRIMS.size() + 1
	return TRIMS.size() if rank > 0 else 4


static func choice_name(index: int, id: int) -> String:
	if index == 0:
		return HATS[id]
	if index == 8:
		return FINISH[id]
	if id == TRIMS.size():
		return ACCESSORIES[index].label
	return TRIMS[id]


static func optional_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var scene := load(path) as PackedScene
	if scene == null or not scene.can_instantiate():
		return null
	var model := scene.instantiate()
	if model is Node3D:
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		if model is MeshInstance3D:
			meshes.append(model)
		for piece: MeshInstance3D in meshes:
			if piece.mesh != null and piece.mesh.get_surface_count() > 0:
				piece.set_layer_mask_value(2, true) # Fighter fill light.
				return model
	if model != null:
		model.free()
	return null


static func _attach(parent: Node3D, model_name: String) -> bool:
	var model := optional_model("res://assets/models/custom/%s.glb" % model_name)
	if model == null:
		return false
	model.name = "ClubTrim"
	parent.add_child(model)
	return true


# Decorative soft plastic shells follow the existing mesh holders. The
# collision bodies, joint motors, masses and scoring radii stay untouched.
static func decorate(f: RagdollFighter, parts: PackedInt32Array) -> void:
	if parts.size() != PARTS.size():
		return
	if parts[0] >= 4:
		_headpiece(f, parts[0])
	for index in [1, 2, 3, 4, 5, 7]:
		if parts[index] == 0:
			continue
		if parts[index] == TRIMS.size():
			if not _attach(f._visual_nodes.torso, ACCESSORIES[index].model):
				_accessory_fallback(f._visual_nodes.torso, index)
			continue
		var ink := StandardMaterial3D.new()
		ink.albedo_color = COLORS[parts[index]]
		ink.metallic = 0.55 if parts[index] == 4 else 0.08
		ink.roughness = 0.24
		if index == 7:
			_oval(f._visual_nodes.pelvis, ink, Vector3.ZERO, Vector3(0.38, 0.16, 0.38))
			_oval(f._visual_nodes.belt_sash, ink, Vector3.ZERO, Vector3(0.12, 0.30, 0.11))
			continue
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


static func _accessory_fallback(torso: Node3D, index: int) -> void:
	var ink := StandardMaterial3D.new()
	ink.roughness = 0.24
	ink.albedo_color = COLORS[4]
	if index == 2:
		for side in [-1, 1]:
			_oval(torso, ink, Vector3(0, 0.12, side * 0.23), Vector3(0.30, 0.18, 0.26))
	else:
		var roll := CylinderMesh.new()
		roll.top_radius = 0.10
		roll.bottom_radius = 0.10
		roll.height = 0.50
		ink.albedo_color = COLORS[1]
		_part(torso, roll, ink, Vector3(-0.21, 0, 0)).rotation.x = 1.05


static func _headpiece(f: RagdollFighter, style: int) -> void:
	var head: Node3D = f._visual_nodes.head
	if _attach(head, HAT_MODELS[style - 4]):
		return
	var ink := StandardMaterial3D.new()
	ink.roughness = 0.21
	if style == 7:
		ink.albedo_color = COLORS[1]
		_oval(head, ink, Vector3(0.18, -0.21, 0), Vector3(0.15, 0.34, 0.21))
		for side in [-1, 1]:
			_oval(head, ink, Vector3(0.19, -0.08, side * 0.09), Vector3(0.07, 0.055, 0.18))
		return
	ink.albedo_color = f.player_color if f.team_id >= 0 else [COLORS[1], COLORS[4], Color("25243a")][style - 4]
	if style == 6:
		_oval(head, ink, Vector3(-0.044, 0, 0), Vector3(0.41, 0.49, 0.48))
		_oval(head, ink, Vector3(0.115, -0.098, 0), Vector3(0.25, 0.17, 0.39))
		return
	var band := CylinderMesh.new()
	band.top_radius = 0.23
	band.bottom_radius = 0.202
	band.height = 0.145
	_part(head, band, ink, Vector3.UP * 0.176)
	for i in 6:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6)
		if style == 4:
			_oval(head, ink, Vector3.UP * 0.30 + radial * 0.12, Vector3.ONE * 0.31)
		else:
			var peak := CylinderMesh.new()
			peak.top_radius = 0.016
			peak.bottom_radius = 0.093
			peak.height = 0.17
			_part(head, peak, ink, Vector3.UP * 0.31 + radial * 0.165)
