extends RefCounted
## Indices follow the four-column grids in characters_tang_custom.md.
## Empty entries are locks. Combine the revealed cells across R, C and V.

enum { HEAD, TOP, HANDS, LEGS, FEET, EYES, HAIR }
enum { P1, P2, P3, P4, BAO }

const SAVE_PATH := "user://character_editor.cfg"
const MAX_SAVE_BYTES := 65536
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
const COSTUMES := ["masks", "tops", "hands", "legs", "feet", "masks", "hats"]
const TAB_NAMES := ["Head", "Top", "Hand", "Legs", "Foot", "Eyes", "Hair"]
## Grid angles of the parts that the original turns away from the common view.
const ICON_TURN := {
	TOP: {4: Vector3(.08, -.85, 0), 5: Vector3(.08, -.62, 0), 6: Vector3(.08, -.7, 0),
		10: Vector3(.08, -.7, 0), 11: Vector3(.08, -.7, 0), 17: Vector3(.08, -.62, 0)},
	EYES: {7: Vector3(.09, .60, 0)},
	HAIR: {1: Vector3(.12, 3.2, 0), 4: Vector3(.12, -1.15, -.5), 5: Vector3(.58, 0, .42),
		7: Vector3(.17, -.36, .03), 10: Vector3(.05, -.36, -.03), 13: Vector3(.10, -.36, -.36),
		14: Vector3.ZERO, 18: Vector3(.12, -.36, .02)},
}
## Largest icon in each tab, in pixels at 1280 by 720.
const ICON_BOX := [Vector2(106, 81), Vector2(100, 73), Vector2(88, 69), Vector2(62, 74), Vector2(90, 69),
	Vector2(94, 78), Vector2(98, 74)]
## The frog's flat fan is drawn larger than the other hands.
const ICON_SCALE := {HANDS: {8: 1.1}}
## The original's icons are darker than the worn part by a different amount each.
## One brightness each: a hue shift here would also tint skin and trim.
const ICON_SHADE := {
	EYES: {1: 1.27, 3: 1.51},
	FEET: {1: 0.92, 2: 1.07, 3: 0.82, 4: 0.72, 6: 0.90, 7: 0.81, 8: 0.91, 9: 0.83, 10: 0.81, 12: 0.99,
		14: 0.59},
	HAIR: {1: 1.24, 2: 1.44, 3: 1.15, 4: 0.88, 5: 1.20, 6: 1.41, 7: 1.15, 8: 0.91, 9: 0.93, 10: 0.80,
		11: 1.40, 18: 1.24},
	HANDS: {0: 1.09, 2: 1.07, 3: 1.09, 4: 0.90, 5: 1.07, 6: 0.94, 7: 1.09, 8: 1.25, 11: 0.70},
	LEGS: {1: 1.30, 2: 1.05, 3: 1.53, 4: 0.45, 5: 0.89, 6: 0.63, 7: 1.34, 8: 0.55, 9: 0.75, 10: 0.78,
		11: 0.83, 14: 1.01, 15: 1.01, 18: 1.15},
	TOP: {1: 1.03, 2: 1.07, 3: 1.45, 5: 0.85, 6: 0.78, 8: 0.80, 9: 1.04, 10: 0.85, 11: 0.79, 13: 1.32,
		15: 1.07, 17: 1.50, 18: 0.89, 23: 1.13},
}
## Icons whose pigment the original does not share with the worn part, as
## {surface: pigment}. The blue wrap is royal blue on the figure and navy in
## the grid: the tile has a median of #0e1239 and a pale collar (rACwTMDssIE
## 263.5 s, research/spec/frames/characters/editor_tops.jpg). One brightness
## for the whole icon gave the wrong hue and a dark collar, and it followed
## every change of the worn fabric.
const ICON_TINT := {TOP: {4: {"Jacket": "151a4b"}}}
static var _library := {}
const TOP_TINT := {1: "ac744c", 3: "4e2e1e", 5: "e8e2e2", 8: "c18a33", 9: "241c20",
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
	if not path.is_empty() and FileAccess.file_exists(path):
		var probe := FileAccess.open(path, FileAccess.READ)
		if not probe or probe.get_length() > MAX_SAVE_BYTES or file.load(path) != OK:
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


# Load only the file that holds the requested tab. The scenes keep the meshes alive.
static func _costume(category: int, index: int) -> Dictionary:
	var file: String = COSTUMES[category]
	if not _library.has(file):
		var pieces := {}
		_library[file] = pieces
		var scene := (load("res://assets/characters/costume/%s.glb" % file) as PackedScene).instantiate()
		for group: Node in scene.find_children("*__*", "", true, false):
			if group is MeshInstance3D:
				continue
			var meshes := []
			for mesh: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
				# Blender numbers repeated names (Wrap.001). Both sides use the plain one.
				var label := String(mesh.name).rstrip("0123456789").trim_suffix("_")
				meshes.append([label, mesh.mesh, mesh.transform])
			var key := group.name.get_slice("__", 0)
			if not pieces.has(key):
				pieces[key] = {}
			pieces[key][group.name.get_slice("__", 1)] = meshes
		scene.free()
	return _library[file].get("%s_%02d" % [TAB_NAMES[category], index], {})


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
		if not source: # Match costumes carry their finish on the instance.
			source = mesh.get_active_material(0) as StandardMaterial3D
		if not source:
			source = StandardMaterial3D.new()
		# Blender numbers the second side (Ankle bronze.001).
		if materials.is_empty() or source.resource_name.get_slice(".", 0) in materials:
			var finish := source.duplicate() as StandardMaterial3D
			finish.albedo_color = Color(tint)
			mesh.material_override = finish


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
		var part := piece(category, index, "L", base)
		if category == TOP:
			# The original's icons stop at the collar.
			for neck: Node in part.find_children("*Neck*", "MeshInstance3D", false, false):
				neck.free()
		var tints: Dictionary = ICON_TINT.get(category, {}).get(index, {})
		for surface: String in tints:
			_paint(part, tints[surface], [surface])
		return part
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
	# Bare knees take P3's joints, the slimmest on the shared skeleton.
	var donor: int = [P1, P2, P3, P1, P4, P4, P2, BAO, P3, P3, P2, P2, -1, P3, P1, P4, P3, -1, P3][index]
	var legs := _segment(donor, "Pelvis")
	for joint in ["Torso", "FootL", "FootR"]:
		_socket(legs.find_child(joint, true, false))
	if LEG_TINT.has(index):
		_paint(legs, LEG_TINT[index], ["Trousers", "Jacket", "Ivory trousers", "Band"])
	# The grey skirt is worn over black leggings.
	if index == 18:
		_paint(legs, "18161b", ["Trousers"])
	if index == 2:
		_paint(legs, "6b3a4c", ["Trousers"])
	if index in [2, 13, 18]:
		_paint(legs, "c9c0c4", ["Ankle bronze"])
	return legs


static func _hand(index: int, side: String, base: int) -> Node3D:
	var donor: int = [BAO if base == BAO else P1, P3, P1, P1, P1, P1, P1, P1, P1, -1, -1, P1][index]
	var hand := _segment(donor, "Hand" + side)
	var tint := {1: "c6bcc4", 2: "8f5c2c", 3: "151114", 4: "a87650", 5: "80604f", 6: "7a5238", 7: "251a2b", 8: "527a22", 11: "84503e"}
	if tint.has(index):
		_paint(hand, tint[index])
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
