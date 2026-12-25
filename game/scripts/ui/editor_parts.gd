extends RefCounted
## Indices follow the four-column grids in characters_tang_custom.md.
## Empty entries are locks. Combine the revealed cells across R, C and V.

enum { HEAD, TOP, HANDS, LEGS, FEET, EYES, HAIR }
enum { P1, P2, P3, P4, BAO }

const SAVE_PATH := "user://character_editor.cfg"
const Rig := preload("res://scenes/characters/fighter_p1.gd")
const MODELS := [
	preload("res://scenes/characters/fighter_p1.tscn"),
	preload("res://scenes/characters/fighter_p2.tscn"),
	preload("res://scenes/characters/fighter_p3.tscn"),
	preload("res://scenes/characters/fighter_p4.tscn"),
	preload("res://scenes/characters/master_bao.tscn")
]
const PRESETS := [
	[0, 0, 0, 0, 0, 0, 1],
	[4, 6, 3, 6, 1, 0, 5],
	[1, 2, 1, 2, 3, 0, 2],
	[3, 4, 4, 4, 2, 0, 4],
	[5, 7, 0, 7, 11, 0, 0],
]
const GRID := [
	["stern", "pale", "moustache", "fine brow", "red", "Bao", "green", "blue",
	"cropped", "purple", "", ""],
	["open coat", "bare", "pink wrap", "dark bare", "blue wrap", "pale cross", "red vest", "cream",
	"ochre", "black", "green vest", "navy vest", "ochre cross", "blue dots", "teal", "brown bare",
	"patterned", "purple", "round green", "", "", "", "", "grey", "sleeveless", "open dark",
	"", "", "", "", "", "", "", "", "", ""],
	["tan", "pale", "dark", "cuff", "glove", "brown", "wraps", "nails", "green", "", "", "boxing", ""],
	["black crop", "wide black", "pink skirt", "flares", "blue", "grey", "red", "cream",
	"ochre", "black shorts", "green", "navy", "", "teal skirt", "blue crop", "purple",
	"green thin", "", "grey skirt", "", "", "", "", "", "", "", "", ""],
	["slipper", "bare", "brown", "strap", "dark bare", "black", "navy", "pale", "tan",
	"charcoal", "blue", "gold bare", "boot", "green", "red navy", "low black", "", "", "", ""],
	["remove", "eye mask", "purple scowl", "shades", "", "", "", "yellow"],
	["remove", "shag", "pins", "Afro", "bun", "cone", "bowler", "top hat", "swept", "blue",
	"ears", "pointed", "", "wide brim", "red pins", "", "", "", "grille", ""],
]
const HAIR_MESHES := ["Crown", "Fringe", "Fringe_001", "Coil", "Roll", "PinTip", "Hairpin", "Clasp",
	"ConicalHat", "BrimBinding"]
## Modeled parts from tools/blender/costume. Each file holds nodes named
## <Tab>_<index>__<joint>, with an L or R joint suffix where the sides differ.
const COSTUMES := ["hats", "masks", "tops", "legs", "feet", "hands"]
const TAB_NAMES := ["Head", "Top", "Hand", "Legs", "Foot", "Eyes", "Hair"]
## Grid angles of the parts that the original turns away from the common view.
const ICON_TURN := {
	TOP: {4: Vector3(.08, -.62, 0), 5: Vector3(.08, -.62, 0), 6: Vector3(.08, -.7, 0),
		10: Vector3(.08, -.7, 0), 11: Vector3(.08, -.7, 0), 17: Vector3(.08, -.62, 0)},
	HAIR: {1: Vector3(.12, 3.2, 0), 4: Vector3(.12, -1.15, -.5), 5: Vector3(.58, 0, .42),
		13: Vector3(.21, -.36, -.22), 14: Vector3(.95, 3.05, 0)},
}
## Largest icon in each tab, in pixels at 1280 by 720.
const ICON_BOX := [Vector2(106, 81), Vector2(100, 73), Vector2(88, 69), Vector2(62, 74), Vector2(90, 69),
	Vector2(94, 78), Vector2(98, 74)]
## The original's icons are darker than the worn part by a different amount each.
const ICON_SHADE := {
	EYES: {1: Color(1.28, 1.29, 1.16), 3: Color(1.49, 1.53, 1.53)},
	FEET: {1: Color(0.92, 0.93, 0.86), 2: Color(1.02, 1.10, 1.14), 3: Color(0.82, 0.82, 0.82),
		4: Color(0.73, 0.71, 0.80), 6: Color(0.95, 0.94, 0.75), 7: Color(0.81, 0.82, 0.80),
		8: Color(0.93, 0.90, 0.83), 9: Color(0.83, 0.84, 0.80), 10: Color(0.85, 0.81, 0.75),
		12: Color(0.91, 1.07, 0.86), 14: Color(0.61, 0.54, 0.64)},
	HAIR: {1: Color(1.38, 1.27, 0.98), 2: Color(1.53, 1.53, 1.16), 3: Color(1.05, 1.27, 1.08),
		4: Color(0.84, 0.91, 0.91), 5: Color(1.04, 1.37, 1.53), 6: Color(1.42, 1.44, 1.26),
		7: Color(1.10, 1.17, 1.37), 8: Color(0.92, 0.91, 0.91), 9: Color(0.95, 0.93, 0.91),
		10: Color(0.80, 0.80, 0.80), 11: Color(1.40, 1.53, 1.26), 18: Color(1.11, 1.30, 1.22)},
	HANDS: {0: Color(1.07, 1.10, 1.07), 2: Color(1.08, 1.07, 0.98), 3: Color(1.10, 1.07, 1.15),
		4: Color(0.88, 0.91, 0.99), 5: Color(1.07, 1.06, 1.09), 6: Color(0.96, 0.94, 0.88),
		7: Color(1.13, 1.11, 0.93), 8: Color(1.43, 1.19, 1.45), 11: Color(0.72, 0.69, 0.70)},
	LEGS: {1: Color(1.30, 1.31, 1.28), 2: Color(0.89, 1.20, 1.14), 3: Color(1.53, 1.53, 1.53),
		4: Color(0.44, 0.44, 0.48), 5: Color(0.88, 0.89, 0.92), 6: Color(0.62, 0.54, 0.93),
		7: Color(1.30, 1.36, 1.36), 8: Color(0.57, 0.53, 0.81), 9: Color(0.80, 0.74, 0.67),
		10: Color(0.78, 0.77, 0.94), 11: Color(0.93, 0.79, 0.85), 14: Color(1.22, 1.00, 0.93),
		15: Color(0.97, 1.08, 0.91), 18: Color(1.15, 1.15, 1.15)},
	TOP: {1: Color(1.00, 1.04, 1.11), 2: Color(0.96, 1.16, 1.22), 4: Color(0.61, 0.53, 0.54),
		5: Color(0.85, 0.85, 0.88), 6: Color(0.79, 0.66, 0.73), 8: Color(0.81, 0.79, 0.79),
		9: Color(0.93, 1.11, 1.03), 10: Color(0.77, 0.88, 0.70), 11: Color(0.79, 0.77, 0.83),
		13: Color(1.37, 1.42, 1.15), 15: Color(1.04, 1.06, 1.36), 17: Color(1.53, 1.53, 1.40),
		18: Color(0.92, 0.88, 0.96), 23: Color(1.12, 1.13, 1.16)},
}
static var _library := {}
const TOP_TINT := {1: "ac744c", 3: "74442e", 5: "e8e2e2", 8: "c18a33", 9: "241c20",
	10: "458c22", 11: "202c52", 12: "af771d", 13: "322695", 14: "178165", 15: "855135",
	16: "865a3a", 17: "412052", 18: "80a24e", 23: "bab6b8", 24: "37352c", 25: "161519"}
const LEG_TINT := {1: "28252b", 3: "0f0d12", 5: "d9d2d6", 8: "a98a1c", 9: "17141a",
	10: "296117", 11: "273b67", 13: "247e5d", 14: "2a5cc2", 15: "2a1c33", 16: "5e8232", 18: "5f5c62"}


static func available(category: int, index: int) -> bool:
	return category >= 0 and category < GRID.size() and index >= 0 and index < GRID[category].size() \
			and GRID[category][index] != ""


static func valid(parts: Variant) -> bool:
	if not parts is Array or parts.size() != GRID.size():
		return false
	for tab in GRID.size():
		if not parts[tab] is int or not available(tab, parts[tab]):
			return false
	return true


# Missing slots have factory outfits. Keep invalid data distinct so legacy
# matches can fall back to their stage's default costume for that seat.
static func read_slots(path := SAVE_PATH) -> Array[Array]:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path) and file.load(path) != OK:
		file.clear()
	var slots: Array[Array] = []
	for slot in PRESETS.size():
		var parts: Variant = file.get_value("custom", str(slot), PRESETS[slot])
		slots.append(parts.duplicate() if valid(parts) else [])
	return slots


# Build before entering the tree. The rig shader sees all seven choices,
# including printed material overrides, before physics binds the joints.
static func visual_rig(base: int, parts: Array = [], selector := false) -> Node3D:
	var model: Node3D = assemble(parts, base) if valid(parts) else MODELS[base].instantiate()
	if not model.get_script():
		model.set_script(Rig)
	model.selector_finish = selector
	return model


# Use the donor's actual socket positions. Bao's wrists and ankles are at
# different heights from P1–4. The receiving limb owns the joint transform.
static func _replace(socket: Node3D, part: Node3D) -> void:
	var joint := socket.transform
	var parent := socket.get_parent()
	socket.free()
	parent.add_child(part)
	part.transform = joint


static func assemble(parts: Array, base: int) -> Node3D:
	var fighter := Node3D.new()
	fighter.name = "Fighter"
	var pelvis := piece(LEGS, parts[LEGS])
	var torso := piece(TOP, parts[TOP])
	var head := piece(HEAD, parts[HEAD])
	fighter.add_child(pelvis)
	_replace(pelvis.get_node("Torso"), torso)
	_replace(torso.get_node("Head"), head)
	for category in [EYES, HAIR]:
		if parts[category] != 0:
			head.add_child(piece(category, parts[category]))
	for side in ["L", "R"]:
		for category in [HANDS, FEET]:
			var limb := piece(category, parts[category], side, base)
			_replace(pelvis.find_child(limb.name, true, false), limb)
			if category == FEET and parts[FEET] == 0:
				limb.rotate_y(.32 if side == "L" else -.32)
	return fighter


static func _segment(donor: int, joint: String) -> Node3D:
	var model := MODELS[donor].instantiate() as Node3D
	var segment := model.find_child(joint, true, false) as Node3D
	segment.get_parent().remove_child(segment)
	model.free()
	return segment


# Gather the modeled groups once. The scenes keep the meshes alive.
static func _costume(category: int, index: int) -> Dictionary:
	if _library.is_empty():
		_library[""] = {}
		for file: String in COSTUMES:
			var path := "res://assets/characters/costume/%s.glb" % file
			if not ResourceLoader.exists(path):
				continue
			var scene := (load(path) as PackedScene).instantiate()
			for group: Node in scene.find_children("*__*", "", true, false):
				if group is MeshInstance3D:
					continue
				var meshes := []
				for mesh: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
					# Blender numbers repeated names (Wrap.001). Both sides use the plain one.
					var label := String(mesh.name).rstrip("0123456789").trim_suffix("_")
					meshes.append([label, mesh.mesh, mesh.transform])
				var key := group.name.get_slice("__", 0)
				if not _library.has(key):
					_library[key] = {}
				_library[key][group.name.get_slice("__", 1)] = meshes
			scene.free()
	return _library.get("%s_%02d" % [TAB_NAMES[category], index], {})


static func _mount(parent: Node3D, meshes: Array) -> void:
	for entry: Array in meshes:
		var mesh := MeshInstance3D.new()
		mesh.name = entry[0]
		mesh.mesh = entry[1]
		mesh.transform = entry[2]
		parent.add_child(mesh, true)


# Swap the visible shells of each modeled joint. Balls and sockets stay with
# the donor so that the articulation never changes with the outfit.
static func _dress(segment: Node3D, category: int, index: int) -> bool:
	var groups := _costume(category, index)
	for joint: String in groups:
		# Wraps are laid over the donor's fist, which stays.
		if joint.begins_with("WristBall"):
			if joint.right(1) == String(segment.name).right(1):
				_mount(segment, groups[joint])
			continue
		var target := segment if segment.name == joint else segment.find_child(joint, true, false) as Node3D
		if not target:
			continue
		for child in target.get_children():
			if child is MeshInstance3D and "Ball" not in child.name and "Socket" not in child.name:
				child.free()
		_mount(target, groups[joint])
	return not groups.is_empty()


static func _socket(node: Node3D) -> void:
	for child in node.get_children():
		child.free()


static func _paint(node: Node3D, tint: String, materials := []) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var source := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if materials.is_empty() or source.resource_name in materials:
			var finish := source.duplicate() as StandardMaterial3D
			finish.albedo_color = Color(tint)
			mesh.material_override = finish


static func _shape(parent: Node3D, label: String, tint: String, center: Vector3,
		dimensions: Vector3, taper := -1.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = label
	if taper < 0:
		var ball := SphereMesh.new()
		ball.radial_segments = 24
		ball.rings = 12
		mesh.mesh = ball
	else:
		var drum := CylinderMesh.new()
		drum.height = 1.0
		drum.top_radius = taper * 0.5
		drum.radial_segments = 32
		mesh.mesh = drum
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color(tint)
	finish.roughness = 0.34
	mesh.material_override = finish
	mesh.position = center
	mesh.scale = dimensions
	parent.add_child(mesh, true)
	return mesh


static func piece(category: int, index: int, side := "L", base := P1) -> Node3D:
	if category in [EYES, HAIR] and _costume(category, index).has("Head"):
		var worn := Node3D.new()
		worn.name = "Eyewear" if category == EYES else "Headwear"
		_mount(worn, _costume(category, index)["Head"])
		return worn
	var item := _donor_piece(category, index, side, base)
	if item:
		_dress(item, category, index)
	return item


# The grid shows a relaxed open hand while the figure makes a fist. Parts with
# an Icon group use it in the grid only.
static func icon(category: int, index: int, base := P1) -> Node3D:
	var groups := _costume(category, index)
	if not groups.has("Icon"):
		return piece(category, index, "L", base)
	var item := Node3D.new()
	_mount(item, groups["Icon"])
	return item


static func _donor_piece(category: int, index: int, side: String, base: int) -> Node3D:
	match category:
		HEAD: return _head(index)
		TOP: return _top(index)
		HANDS: return _hand(index, side, base)
		LEGS: return _legs(index)
		FEET: return _foot(index, side)
		HAIR: return _hair(index)
	return null


static func _head(index: int) -> Node3D:
	var head := _segment([P1, P3, P1, P4, P2, BAO, P2, P2, P1, P1][index], "Head")
	for child in head.get_children():
		if child.name in HAIR_MESHES:
			child.free()
	if index in [6, 7]:
		_paint(head, "368220" if index == 6 else "0a1137", ["RedSilk", "Trousers"])
	if index in [2, 8, 9]:
		_paint(head, {2: "b7bdb4", 8: "ceaa93", 9: "a0c0ff"}[index], ["Expression", "Vinyl"])
	# Facial hair and a smooth crown sit over the finished face.
	_mount(head, _costume(HEAD, index).get("Extra", []))
	return head


static func _top(index: int) -> Node3D:
	var donor: int = [P1, P2, P3, P2, P4, P4, P2, BAO, P1, P1, P2, P2, P4, P4, P3, P2, P2, P4, P2,
		-1, -1, -1, -1, P3, P2, P1][index]
	var torso := _segment(donor, "Torso")
	for joint in ["Head", "HandL", "HandR"]:
		_socket(torso.find_child(joint, true, false))
	if TOP_TINT.has(index):
		var surfaces := ["Jacket", "Cream jacket"]
		if index in [1, 3, 15, 16, 18]:
			surfaces.append("Vinyl")
		_paint(torso, TOP_TINT[index], surfaces)
	return torso


static func _legs(index: int) -> Node3D:
	var donor: int = [P1, P2, P3, P1, P4, P4, P2, BAO, BAO, BAO, P2, P2, -1, P3, P1, P4, BAO, -1, P3][index]
	var legs := _segment(donor, "Pelvis")
	for joint in ["Torso", "FootL", "FootR"]:
		_socket(legs.find_child(joint, true, false))
	if LEG_TINT.has(index):
		_paint(legs, LEG_TINT[index], ["Trousers", "Jacket", "Ivory trousers", "Band"])
	# The grey skirt is worn over black leggings.
	if index == 18:
		_paint(legs, "18161b", ["Trousers"])
	return legs


static func _hand(index: int, side: String, base: int) -> Node3D:
	var donor: int = [BAO if base == BAO else P1, P3, P1, P2, P4, P1, P3, P1, BAO, -1, -1, P1][index]
	var hand := _segment(donor, "Hand" + side)
	var tint := {1: "ddd1d5", 2: "5f4434", 5: "80604f", 6: "b1a18c", 7: "724639", 8: "639527", 11: "942f18"}
	if tint.has(index):
		_paint(hand, tint[index])
	if index == 3:
		_shape(hand, "Cuff", "151016", Vector3(0, -.062, 0), Vector3(.143, .09, .14), .73)
	return hand


static func _foot(index: int, side: String) -> Node3D:
	var foot := _segment([P1, P2, P4, P3, BAO, P4, P4, P4, P4, P1, P1, BAO, P4, BAO, P1, P1][index], "Foot" + side)
	var tint := {0: "222333", 4: "7a4d30", 5: "181416", 6: "181e45", 7: "d8cdd2", 8: "a56633", 9: "393539",
		10: "3b609b", 12: "191420", 13: "518124", 14: "171642", 15: "131419"}
	if tint.has(index):
		_paint(foot, tint[index], ["Honey vinyl", "Shoe"])
	return foot


static func _hair(index: int) -> Node3D:
	if index in [1, 2, 4, 5, 8, 14]:
		var donor: int = {1: P1, 2: P3, 4: P4, 5: P2, 8: P4, 14: P3}[index]
		var hair := _segment(donor, "Head")
		hair.name = "Headwear"
		hair.transform = Transform3D.IDENTITY
		for child in hair.get_children():
			if child.name not in HAIR_MESHES:
				child.free()
		if index in [2, 14]:
			_paint(hair, "b4aeae", ["Pins", "Antique brass"])
		if index in [8, 14]:
			_paint(hair, "bbb7ad" if index == 8 else "93243b", ["Hair", "HairHigh", "Blonde", "BlondeHigh"])
		return hair
	return null
