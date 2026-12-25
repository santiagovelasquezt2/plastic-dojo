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
	HAIR: {1: Vector3(.12, 3.2, 0), 4: Vector3(.12, -1.15, -.5), 5: Vector3(.46, 0, .34),
		14: Vector3(.95, 3.05, 0)},
}
## Largest icon in each tab, in pixels at 1280 by 720.
const ICON_BOX := [Vector2(106, 81), Vector2(100, 71), Vector2(88, 70), Vector2(62, 70), Vector2(90, 67),
	Vector2(94, 74), Vector2(98, 70)]
## The original's icons are darker than the worn part by a different amount each.
const ICON_SHADE := {}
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
					meshes.append([mesh.name, mesh.mesh, mesh.transform])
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
		EYES: return _eyes(index)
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
		_paint(head, {2: "a98778", 8: "ceaa93", 9: "b6a0db"}[index], ["Expression", "Vinyl"])
	if index in [2, 9]:
		for s in [-1, 1]:
			_shape(head, "Moustache", "231718", Vector3(.035 * s, .091, .14),
				Vector3(.092, .027, .03)).rotation.z = -.25 * s
			if index == 9:
				_shape(head, "Beard", "271d2e", Vector3(.029 * s, .012, .125), Vector3(.05, .15, .044))
	return head


# The print has to follow the sleeves around the back during rotation.
static func _print_cloth(torso: Node3D, index: int) -> void:
	var tile := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
	var cloth := Color(TOP_TINT[index])
	var ink := Color("929adf" if index == 13 else "512d20")
	for y in 64:
		for x in 64:
			var uv := Vector2(x + .5, y + .5)
			var d := minf(uv.distance_to(Vector2(16, 16)), uv.distance_to(Vector2(48, 48)))
			tile.set_pixel(x, y, cloth.lerp(ink, 1.0 - smoothstep(11, 13, d)))
	tile.generate_mipmaps()
	var texture := ImageTexture.create_from_image(tile)
	for mesh: MeshInstance3D in torso.find_children("*", "MeshInstance3D", true, false):
		var finish := mesh.material_override as StandardMaterial3D
		if finish and finish.resource_name == "Jacket":
			finish.albedo_color = Color.WHITE
			finish.albedo_texture = texture
			finish.uv1_scale = Vector3(14, 5, 1) if mesh.get_parent() == torso else Vector3(6, 3, 1)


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
	if index in [1, 3, 15, 16]:
		for s in [-1, 1]:
			_shape(torso, "Chest", TOP_TINT[index], Vector3(s * .082, .235, .088), Vector3(.195, .14, .105))
	if index == 18:
		_shape(torso, "Shell", "80a24e", Vector3(0, .19, 0), Vector3(.54, .42, .39))
	if index in [13, 16]:
		_print_cloth(torso, index)
	if index in [5, 17]:
		_shape(torso, "Crest", "963d4c" if index == 5 else "ceb9d4",
			Vector3(.093, .24, .116), Vector3(.08, .08, .02))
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
	var tint := {1: "ddd1d5", 2: "70441f", 5: "80604f", 6: "b1a18c", 7: "724639", 8: "639527", 11: "942f18"}
	if tint.has(index):
		_paint(hand, tint[index])
	if index == 3:
		_shape(hand, "Cuff", "151016", Vector3(0, -.062, 0), Vector3(.143, .09, .14), .73)
	if index == 6:
		for i in 4:
			_shape(hand, "Wrap", "ddcdb0", Vector3(0, -.045 - i * .026, 0), Vector3(.138 + .018 * i, .029, .14 + .012 * i), .96)
	if index == 11:
		_shape(hand, "BoxingGlove", "942919", Vector3(0, -.174, 0), Vector3(.255, .27, .242))
		_shape(hand, "Thumb", "a73724", Vector3(-.11 if side == "L" else .11, -.14, .065), Vector3(.09, .14, .112))
	return hand


static func _foot(index: int, side: String) -> Node3D:
	var foot := _segment([P1, P2, P4, P3, BAO, P4, P4, P4, P4, P1, P1, BAO, P4, BAO, P1, P1][index], "Foot" + side)
	var tint := {0: "222333", 4: "7a4d30", 5: "181416", 6: "181e45", 7: "d8cdd2", 8: "a56633", 9: "393539",
		10: "3b609b", 12: "191420", 13: "518124", 14: "171642", 15: "131419"}
	if tint.has(index):
		_paint(foot, tint[index], ["Honey vinyl", "Shoe"])
	if index == 12:
		_shape(foot, "Boot", "211821", Vector3(0, .035, 0), Vector3(.14, .2, .15), 1.15)
	if index == 14:
		_shape(foot, "Trim", "ab1922", Vector3(0, -.065, .065), Vector3(.14, .038, .18))
	return foot


static func _eyes(index: int) -> Node3D:
	var eyes := Node3D.new()
	eyes.name = "Eyewear"
	if index in [1, 3]:
		for s in [-1, 1]:
			var center := Vector3(.072 * s, .161, .151)
			if index == 1:
				var rim := MeshInstance3D.new()
				var ring := TorusMesh.new()
				ring.inner_radius = .025
				ring.outer_radius = .081
				rim.mesh = ring
				rim.position = center
				rim.rotation.x = PI / 2
				rim.scale = Vector3(1, .45, .68)
				var finish := StandardMaterial3D.new()
				finish.albedo_color = Color("19161b")
				rim.material_override = finish
				eyes.add_child(rim)
			else:
				_shape(eyes, "Lens", "1d1013", center, Vector3(.134, .113, .04))
			_shape(eyes, "Arm", "171119", Vector3(.135 * s, .18, .075), Vector3(.018, .022, .18))
		_shape(eyes, "Bridge", "1b1317", Vector3(0, .176, .17), Vector3(.07, .028, .028))
	elif index in [2, 7]:
		var smile := index == 7
		_shape(eyes, "Mask", "e1ce36" if smile else "765494", Vector3(0, .161, .139), Vector3(.29, .38, .147))
		for s in [-1, 1]:
			var eye := _shape(eyes, "Eye", "24151c", Vector3(.06 * s, .173, .205), Vector3(.058, .014, .018))
			eye.rotation.z = (-.12 if smile else .54) * s
			var mouth := _shape(eyes, "Mouth", "98141a" if smile else "321d42",
				Vector3(.034 * s, .081, .2), Vector3(.084, .017, .018))
			mouth.rotation.z = (.42 if smile else -.42) * s
	return eyes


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
			for child: MeshInstance3D in hair.get_children():
				if child.name.begins_with("PinTip") or child.name.begins_with("Hairpin"):
					_paint(child, "b4aeae")
		if index in [8, 14]:
			_paint(hair, "bbb7ad" if index == 8 else "93243b", ["Hair", "HairHigh", "Blonde", "BlondeHigh"])
		return hair
	var hat := Node3D.new()
	hat.name = "Headwear"
	match index:
		3:
			_shape(hat, "Afro", "1c1519", Vector3(0, .328, -.035), Vector3(.57, .428, .51))
			for i in 24:
				var angle := i * TAU / 24
				_shape(hat, "Curl", "21191e", Vector3(.225 * cos(angle), .33 + .16 * sin(angle), -.018),
					Vector3(.129, .112, .29))
		6, 7, 13:
			var tint: String = {6: "17161c", 7: "422c1e", 13: "881e79"}[index]
			var width := .79 if index == 13 else .514
			_shape(hat, "Brim", tint, Vector3(0, .274, 0), Vector3(width, .025, width), 1)
			if index == 6:
				_shape(hat, "Crown", tint, Vector3(0, .318, 0), Vector3(.378, .28, .38))
			else:
				var height := .314 if index == 7 else .139
				_shape(hat, "Crown", tint, Vector3(0, .284 + height / 2, 0), Vector3(.353, height, .35), 1.05)
			_shape(hat, "Band", "c398a8" if index == 13 else "221718", Vector3(0, .31, 0), Vector3(.38, .046, .39), 1)
		9, 10, 11, 18:
			var tint: String = {9: "2f3386", 10: "714332", 11: "501a70", 18: "17121d"}[index]
			_shape(hat, "Hood", tint, Vector3(0, .227, -.054), Vector3(.395, .39, .335))
			for s in [-1, 1]:
				_shape(hat, "Flap", tint, Vector3(.153 * s, .13, 0), Vector3(.094, .298, .26))
				if index == 10:
					_shape(hat, "Ear", tint, Vector3(.166 * s, .38, 0), Vector3(.178, .164, .129))
					_shape(hat, "EarInset", "cfa898", Vector3(.166 * s, .38, .048), Vector3(.115, .104, .073))
				if index == 9:
					_shape(hat, "Ridge", "46437b", Vector3(.101 * s, .337, 0), Vector3(.068, .195, .35))
			if index == 11:
				_shape(hat, "Point", tint, Vector3(0, .439, 0), Vector3(.37, .219, .37), .025)
			if index == 18:
				for i in 9:
					_shape(hat, "Guard", "514654", Vector3(0, .05 + .026 * i, .169), Vector3(.309, .016, .021))
				_shape(hat, "Bar", "633039", Vector3(0, .156, .174), Vector3(.02, .29, .018))
	return hat
