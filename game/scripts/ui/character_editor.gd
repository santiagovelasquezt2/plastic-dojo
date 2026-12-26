extends Control
## Standalone browser. The host can open the HDD list with show_slots().
## Q/E or L1/R1 change tabs. A/D or the right stick turn the figure while held.
## The slot screen has two controls only, Back and Select (cOZJkHw1MEw 515 s).

signal back_requested
signal preset_saved(slot: int, parts: Array)
signal save_failed(error: Error)

enum Page { PARTS, SLOTS, EXIT, REWARDS }

const Parts := preload("res://scripts/ui/editor_parts.gd")
const Slots := preload("res://scripts/ui/editor_hdd_slots.gd")
const FACE_PRINTS := {
	0: preload("res://scenes/ui/portrait_0.png"),
	1: preload("res://scenes/ui/portrait_1.png"),
	2: preload("res://scenes/ui/portrait_2.png"),
	3: preload("res://scenes/ui/portrait_3.png"),
	4: preload("res://scenes/ui/portrait_4.png"),
}
const VINYL := preload("res://scenes/ui/editor_vinyl.gdshader")
const ART := preload("res://scenes/ui/editor.png")
const CONTROLS := preload("res://scenes/ui/controls.png")
const TABS := preload("res://scenes/ui/tabs.png")
const WORDS := preload("res://scenes/ui/editor_words.png")
const REWARD_ART := preload("res://scenes/ui/rewards.png")
const SIZE := Vector2(1280, 720)
const CASE := preload("res://scenes/ui/case.png")
const REWARDS := [
	["Master Bao Action Figure", "Master Bao Fishing Garb", "Master Bao's Finery"],
	["Blue Ninja Gear", "Master Kaito Black Outfit", "White Ninja Gear"],
]
const REWARD_PARTS := [[0, 5], [1, 8], [1, 9], [0, 7], [], []]
# The original spaces its footer prompts in fixed columns. Left edge of each
# glyph at 1280 x 720: slots cOZJkHw1MEw 515 s, parts 523 s (rACwTMDssIE 263 s
# has the same columns with Cross and Circle exchanged).
const FOOTER := 36.0
# The two cropped busts beside the slot list (cOZJkHw1MEw 515 s): outfit, yaw,
# head pitch, the centre of the head at 1280 x 720, then the scale in screen
# pixels for each metre (the case figure on the same page has 196).
const BUSTS := [
	[[0, 0, 0, 0, 0, 0, 1], .30, .10, Vector2(150, 231), 760.0],
	[[2, 13, 2, 3, 0, 0, 3], -.38, -.12, Vector2(1163, 251), 800.0],
]
# The slot page shows the top of the thumbnail viewport at one scale on both axes.
const BUST_VIEW := Rect2(61, 114, 1148, 506)
const SLOT_PROMPTS := [[496, "cancel", "Back"], [726, "confirm", "Select"]]
const PART_PROMPTS := [[49, "previous", "Previous"], [319, "next", "Next"], [603, "confirm", "Select"],
	[808, "cancel", "Back"], [1012, "rewards", "Rewards"]]

# research/motion/menu_editor_poses/keyposes.json, ticks 0, 65 and 101.
# Root XY (m), head/spine roll, then anatomical R/L in degrees. Each side
# stores pitch/roll for upper arm, forearm (also wrist), thigh and shin,
# then toe pitch/yaw. All omitted axes are zero. See menu_editor_poses_test.
const STANDING := [Vector2(0.0, 0.8093), 0.0, -1.4,
	[Vector2(0.0, -15.3), Vector2(0.0, -7.1), Vector2(0.0, -4.9), Vector2(0.0, -2.3), Vector2(0.0, -15.0)],
	[Vector2(0.0, 13.6), Vector2(0.0, 5.6), Vector2(0.0, 5.7), Vector2(0.0, 0.8), Vector2(0.0, 15.0)],
]
const CONFIRMED := [Vector2(-0.0326, 0.7907), -18.7, -11.1,
	[Vector2(-68.0, -119.7), Vector2(-66.0, -129.5), Vector2(-55.0, -131.7), Vector2(15.0, 17.1), Vector2(12.0, 58.0)],
	[Vector2(-50.0, 49.9), Vector2(-47.0, 123.7), Vector2(-14.0, -4.9), Vector2(8.0, -6.9), Vector2(0.0, 68.0)],
]
const INSPECT := [Vector2(0.0, 0.7982), 0.9, 0.0,
	[Vector2(0.0, -15.9), Vector2(0.0, -7.7), Vector2(0.0, -3.4), Vector2(0.0, -6.2), Vector2(0.0, -10.0)],
	[Vector2(0.0, 15.9), Vector2(0.0, 13.1), Vector2(0.0, 4.2), Vector2(0.0, 4.5), Vector2(0.0, 10.0)],
]
# The figure turns while the player holds a direction and comes back to the
# front on release. research/motion/menu_editor_poses (cOZJkHw1MEw 563.50 to
# 566.83 s, ticks 101 to 301) measures three eased approaches with one time
# constant: to +52 degrees, to -57 degrees, then to the front. rACwTMDssIE
# 303 s shows the same turned view. The figure faces the front on the other
# frames of this page (cOZJkHw1MEw 520, 523, 543 and 563 s, rACwTMDssIE 263 to
# 343 s), so the page has no turn of its own. Fit of the samples: 1.4 degrees
# RMS for the two values below.
const TURN_LIMIT := deg_to_rad(58.0)
const TURN_TIME := .195 # Seconds for 63 % of an approach.

const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")

const Prompts := preload("res://scripts/ui/controller_prompts.gd")
# Historical standalone cards also accept unregistered synthetic buttons.
# Real devices and every displayed prompt use the router convention.
var circle_selects := true:
	get: return pads.swap_confirm_back if pads and pads.has_pads() else circle_selects

@export var save_path := Parts.SAVE_PATH
@export var start_in_slots := false
## Additional locks from the host save. The stand-alone browser exposes the full catalog.
@export var locked_heads := PackedInt32Array()
var page := Page.PARTS
var category := Parts.HEAD
var cursor := 0
var slot := 0
var parts: Array
var fighter: Node3D
var _scroll := 0
var _exit_choice := 1
var _fade := 0.0
var _preview_tick := 0.0
var _bold := FontVariation.new()
var _file := ConfigFile.new()
var _focus := StyleBoxFlat.new()
var _rail := StyleBoxFlat.new()
var _inset := StyleBoxFlat.new()

@onready var _preview: SubViewport = $Preview
@onready var _tiles: SubViewport = $Tiles
@onready var _turntable: Node3D = $Preview / Turntable
@onready var _items: Node3D = $Tiles / Items
@onready var _dialog: Control = $Dialog


func _ready() -> void:
	# A viewport does not inherit the interpolation mode of its parent: its own
	# mode is "on". The figure and the icons would thus stay interpolated, and
	# the one render that follows a pose or a turn would show the transforms of
	# the frame before (the pose before). selection_preview.gd sets the same.
	_preview.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_tiles.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	Prompts.TV.fit(self)
	pads.prompts_changed.connect(queue_redraw)
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.88
	_bold.spacing_glyph = 1
	for style in [_focus, _rail]:
		style.draw_center = false
		style.set_corner_radius_all(12)
		style.set_border_width_all(3)
		style.border_color = Color.WHITE
	_rail.border_color = Color("ffffad")
	_focus.set_border_width_all(8)
	_focus.border_color = Color("e50e73")
	_focus.shadow_color = Color("b8004060")
	_focus.shadow_size = 3
	_inset.set_corner_radius_all(24)
	_inset.set_border_width_all(4)
	_inset.border_color = Color.WHITE
	_inset.bg_color = Color("fff800")
	_inset.shadow_size = 7
	_inset.shadow_offset = Vector2(4, 5)
	_inset.shadow_color = Color(.36, .14, 0, .46)
	_dialog.draw.connect(_draw_dialog)
	# The case is centered at x=1008. Place the axis at the study's x=1005.
	_turntable.position.x = -3.0 * ($Preview/Camera as Camera3D).size / 486.0
	for light in ["Key", "Fill", "Rim"]:
		_tiles.add_child(_preview.get_node(light).duplicate())
	var camera := $Preview / Camera.duplicate() as Camera3D
	camera.size = 432
	camera.position = Vector3(0, 0, 500)
	camera.far = 1000
	_tiles.add_child(camera)
	$Grid.texture = _tiles.get_texture()
	if FileAccess.file_exists(save_path):
		var probe := FileAccess.open(save_path, FileAccess.READ)
		if probe and probe.get_length() <= Slots.MAX_BYTES and _file.load(save_path) == OK:
			var last: Variant = _file.get_value("editor", "slot", 0)
			if last is int and last >= 0 and last < Parts.PRESETS.size():
				slot = last
	load_preset(slot)
	if start_in_slots:
		show_slots()


# The HDD slots hold the custom fighters. The older file at save_path stays as
# a copy, because the selector and the match read it. Another save_path gets
# its own HDD folder, so tools and tests do not touch the player's slots.
func hdd_slots() -> Slots:
	var store := Slots.new(Slots.SAVE_DIR if save_path == Parts.SAVE_PATH else save_path + ".hdd")
	store.unlock_all() # This screen gates equipping with locked_heads.
	return store


# An HDD slot wins. The older file supplies outfits saved before HDD slots.
func _saved_parts(index: int) -> Variant:
	var found := hdd_slots().load_slot(index)
	if found["status"] in ["ok", "recovered"]:
		return Slots.to_parts(found["record"])
	return _file.get_value("custom", str(index), [])


func load_preset(index: int) -> void:
	if index < 0 or index >= Parts.PRESETS.size():
		return
	slot = index
	var saved: Variant = _saved_parts(slot)
	parts = saved.duplicate() if Parts.valid(saved) else Parts.PRESETS[slot].duplicate()
	_preview_tick = 0.0
	_turntable.rotation.y = 0
	_refresh_fighter(false)
	if page != Page.SLOTS:
		_browse()


func save_preset() -> Error:
	if not Parts.valid(parts):
		return ERR_INVALID_DATA
	var next := ConfigFile.new()
	for i in Parts.PRESETS.size():
		var data: Variant = parts.duplicate() if i == slot else _saved_parts(i)
		if Parts.valid(data):
			next.set_value("custom", str(i), data)
	next.set_value("editor", "slot", slot)
	# Stage the copy, write the HDD slot, then replace the copy. A failure
	# keeps the other slots and the last complete files.
	var target := ProjectSettings.globalize_path(save_path)
	var pending := target + ".tmp"
	var error := next.save(pending)
	if error == OK:
		error = hdd_slots().save_slot(slot, {"parts": Slots.from_parts(parts)})["error"]
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	if error != OK:
		save_failed.emit(error)
		return error
	_file = next
	preset_saved.emit(slot, parts.duplicate())
	return OK


func _available(tab: int, index: int) -> bool:
	return Parts.available(tab, index) and (tab != Parts.HEAD or index not in locked_heads)


# Apply the studio only to instances in the editor. Tinted variants, fabric
# prints and attachments supply their source through the material override.
func _studio(model: Node3D, portrait := false, head_index := -1, shade := 1.0) -> void:
	if head_index in [6, 7]:
		head_index = 4 # The three mask colors share one face.
	var finishes := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var face_print := mesh.name == &"PaintedFace" and FACE_PRINTS.has(head_index)
		# Vertex colors hold occlusion, not pigment. Tinted parts need this
		# shader too: the stock material would multiply the bake into them.
		var source := mesh.get_active_material(0) as StandardMaterial3D
		if not source:
			continue
		if not finishes.has(source):
			var finish := ShaderMaterial.new()
			finish.shader = VINYL
			var pigment := source.albedo_color
			# Dyed variants already carry the color sampled from the original.
			match source.resource_name if source != mesh.material_override else "":
				"Hair", "HairHigh":
					pigment = Color("0c0c16")
				"Jacket", "Trousers", "Joint":
					if pigment.v < .16:
						pigment = Color("18181f")
				"Mitt", "HandSkin", "Vinyl", "Expression":
					pigment = pigment.lerp(Color(pigment.v, pigment.v, pigment.v), .18)
			finish.set_shader_parameter("pigment", Color(pigment.r * shade, pigment.g * shade, pigment.b * shade))
			finish.set_shader_parameter("loose_part", portrait and head_index < 0)
			finish.set_shader_parameter("portrait", portrait)
			finish.set_shader_parameter("gloss", clampf(1.55 - 2.45 * source.roughness, .12, .68))
			if face_print:
				finish.set_shader_parameter("artwork", FACE_PRINTS[head_index])
				finish.set_shader_parameter("bare_head", portrait)
			elif source.albedo_texture:
				finish.set_shader_parameter("artwork", source.albedo_texture)
				finish.set_shader_parameter("artwork_scale", Vector2(source.uv1_scale.x, source.uv1_scale.y))
			finishes[source] = finish
		mesh.material_override = finishes[source]


func _refresh_fighter(fade: bool) -> void:
	if is_instance_valid(fighter):
		fighter.free()
	fighter = Parts.assemble(parts, slot)
	_studio(fighter, false, parts[Parts.HEAD])
	_turntable.add_child(fighter)
	_pose(STANDING if page == Page.SLOTS else INSPECT)
	_fade = .42 if fade else 0.0
	queue_redraw()


func equip(index: int) -> bool:
	if page != Page.PARTS or not _available(category, index):
		return false
	parts[category] = index
	_refresh_fighter(true)
	VoiceBank.cue(&"editor.apply")
	return true


# Align the actual socket vector with the measured link. The donor rigs
# have different offsets even when their joint rotations are all zero.
func _link(rig: Node3D, joint: Node3D, tip: Node3D, angles: Vector2) -> void:
	var frame := rig.global_basis * Basis(Vector3.BACK, deg_to_rad(angles.y)) \
			* Basis(Vector3.RIGHT, deg_to_rad(angles.x))
	joint.global_basis = frame * Basis(Quaternion(tip.position.normalized(), Vector3.DOWN))


func _pose(pose: Array, rig := fighter) -> void:
	var pelvis := rig.get_node("Pelvis") as Node3D
	var torso := pelvis.get_node("Torso") as Node3D
	var head := torso.get_node("Head") as Node3D
	var root: Vector2 = pose[0]
	pelvis.position = Vector3(root.x, root.y, 0)
	torso.basis = Basis(Vector3.BACK, deg_to_rad(pose[2]))
	head.global_basis = rig.global_basis * Basis(Vector3.BACK, deg_to_rad(pose[1]))
	for side in ["R", "L"]:
		var angles: Array = pose[3 if side == "R" else 4]
		var arm := torso.get_node("UpperArm" + side) as Node3D
		var forearm := arm.get_node("LowerArm" + side) as Node3D
		var hand := forearm.get_node("Hand" + side) as Node3D
		_link(rig, arm, forearm, angles[0])
		_link(rig, forearm, hand, angles[1])
		hand.basis = Basis.IDENTITY # Wrist follows the forearm, including its socket offset.
		var thigh := pelvis.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		_link(rig, thigh, shin, angles[2])
		_link(rig, shin, foot, angles[3])
		foot.global_basis = rig.global_basis * Basis(Vector3.UP, deg_to_rad(angles[4].y)) \
				* Basis(Vector3.RIGHT, deg_to_rad(angles[4].x))
	if rig != fighter:
		return
	# The left foot supports all three poses. Register its sole to the case
	# floor, including when the player mixes legs and shoes from different rigs.
	var sole := INF
	var support := pelvis.get_node("ThighL/ShinL/FootL")
	for mesh: MeshInstance3D in support.find_children("*", "MeshInstance3D", true, false):
		sole = minf(sole, (mesh.global_transform * mesh.get_aabb()).position.y)
	fighter.position.y -= sole
	_preview.render_target_update_mode = SubViewport.UPDATE_ONCE


## Yaw of the figure in the case, in radians. Positive faces screen right.
func preview_turn() -> float:
	return _turntable.rotation.y


## The held turn direction, -1 (left) to 1 (right): A/D on the keyboard and the
## right stick of each seated pad, with the dead zone and curve of the router.
func turn_input() -> float:
	var input := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	for seat in Router.Actions.SEATS:
		input += pads.get_sweep(seat).x
	return clampf(input, -1.0, 1.0)


func _process(delta: float) -> void:
	if _fade > 0:
		_fade = maxf(0, _fade - delta * (4.0 if page == Page.SLOTS else 1.45))
		queue_redraw()
	if not is_visible_in_tree():
		return
	if page == Page.SLOTS and _preview_tick >= 64.0:
		# Select starts the flash. Keep the old pose for one whole source tick.
		var previous := _preview_tick
		_preview_tick += delta * 60.0
		if previous < 65.0 and _preview_tick >= 65.0:
			_pose(CONFIRMED)
		if _preview_tick >= 101.0:
			_browse()
		return
	if page != Page.PARTS:
		return
	var target := turn_input() * TURN_LIMIT
	var yaw := lerpf(target, _turntable.rotation.y, exp(-delta / TURN_TIME))
	if absf(yaw - target) < .0002:
		yaw = target
	if yaw != _turntable.rotation.y:
		_turntable.rotation.y = yaw
		_preview.render_target_update_mode = SubViewport.UPDATE_ONCE


func _browse() -> void:
	if page == Page.SLOTS:
		_fade = 0.0
		_pose(INSPECT)
	page = Page.PARTS
	_dialog.hide()
	$Grid.show()
	category = Parts.HEAD
	change_category(0)


func change_category(step: int) -> void:
	if page != Page.PARTS:
		return
	category = posmod(category + step, Parts.GRID.size())
	cursor = 0
	_scroll = 0
	_thumbnails()


func _row(index: int) -> int:
	return floori(index / 4.0)


## Travel of the scroll thumb, 0 at the top to 1 at the bottom. The original
## moves it by the focused row, not by the tile: rACwTMDssIE 283 s and 323 s
## show rows 2 and 4 of the seven rows of legs at 1/6 and 3/6 of the travel,
## and 263 s shows the last row of heads at the bottom.
func scroll_thumb() -> float:
	return float(_row(cursor)) / maxi(1, _row(Parts.GRID[category].size() - 1))


func move_cursor(dx: int, dy: int) -> void:
	match page:
		Page.SLOTS:
			load_preset(posmod(slot + dy, Parts.PRESETS.size()))
		Page.EXIT:
			_exit_choice = posmod(_exit_choice + dy, 3)
			_dialog.queue_redraw()
		Page.PARTS:
			var count: int = Parts.GRID[category].size()
			var row := posmod(_row(cursor) + dy, _row(count - 1) + 1)
			cursor = row * 4 + posmod(cursor % 4 + dx, mini(4, count - row * 4))
			var first := clampi(_scroll, row - 2, row)
			if first != _scroll:
				_scroll = first
				_thumbnails()
	queue_redraw()


func accept() -> void:
	match page:
		Page.PARTS:
			equip(cursor)
		Page.SLOTS:
			VoiceBank.cue(&"menu.accept")
			if _preview_tick >= 64.0:
				_browse()
			else:
				_preview_tick = 64.0
				_fade = 1.0
				queue_redraw()
		Page.EXIT:
			match _exit_choice:
				0:
					back()
				1:
					if save_preset() == OK:
						VoiceBank.cue(&"editor.save")
						show_slots()
				2:
					show_slots()


func back() -> void:
	VoiceBank.cue(&"menu.back")
	match page:
		Page.PARTS:
			page = Page.EXIT
			_exit_choice = 1
			_dialog.show()
			_dialog.queue_redraw()
		Page.EXIT:
			_dialog.hide()
			page = Page.PARTS
		Page.SLOTS:
			back_requested.emit()
		Page.REWARDS:
			page = Page.PARTS
			$Grid.show()
			_thumbnails()


func _clear_tiles() -> void:
	for node in _items.get_children():
		node.free()
	_tiles.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func show_slots() -> void:
	page = Page.SLOTS
	_dialog.hide()
	$Grid.hide()
	load_preset(slot)
	_clear_tiles()
	var camera := _tiles.get_camera_3d()
	var view := Vector2(_tiles.size)
	var pixel := BUST_VIEW.size.x / view.x * view.y / camera.size # Screen pixels for each unit.
	for entry: Array in BUSTS:
		var bust := Parts.assemble(entry[0], 0)
		# Without the studio finish the stock material shows the occlusion bake as paint.
		_studio(bust, false, entry[0][Parts.HEAD])
		_items.add_child(bust)
		bust.basis = Basis(Vector3.UP, entry[1]).scaled(Vector3.ONE * entry[4] / pixel)
		_pose(STANDING, bust)
		var head := bust.get_node("Pelvis/Torso/Head") as Node3D
		head.global_basis = bust.global_basis * Basis(Vector3.RIGHT, entry[2])
		var face := head.get_node("PaintedFace") as MeshInstance3D
		var centre := (face.global_transform * face.get_aabb()).get_center()
		var target: Vector2 = (entry[3] - BUST_VIEW.position) / pixel
		bust.position += Vector3(target.x - view.aspect() * camera.size * .5,
				camera.size * .5 - target.y, 0) - Vector3(centre.x, centre.y, 0)


func show_rewards() -> void:
	if page != Page.PARTS:
		return
	page = Page.REWARDS
	$Grid.hide()
	_thumbnails()


# Exact bounds of a turned part. A rotated AABB is loose and shrinks the icon.
var _extents := {}
func _extent(mesh: MeshInstance3D) -> AABB:
	var key := [mesh.mesh, mesh.global_transform]
	if not _extents.has(key):
		var low := Vector3.INF
		var high := -Vector3.INF
		for surface in mesh.mesh.get_surface_count():
			for point: Vector3 in mesh.global_transform * (mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				low = low.min(point)
				high = high.max(point)
		_extents[key] = AABB(low, high - low)
	return _extents[key]


# Frame a single part in a cell of one shared, on-demand 3D viewport.
func _thumbnails() -> void:
	_clear_tiles()
	for i in 12:
		var tab := category
		var index := i + 4 * _scroll
		if page == Page.REWARDS:
			if i >= REWARD_PARTS.size() or REWARD_PARTS[i].is_empty():
				continue
			tab = REWARD_PARTS[i][0]
			index = REWARD_PARTS[i][1]
		if (page == Page.PARTS and not _available(tab, index)) or (index == 0 and tab >= Parts.EYES):
			continue
		var item := Parts.icon(tab, index, slot)
		if tab == Parts.HEAD:
			item.get_node("NeckBall").free()
			if page == Page.REWARDS and index == 7:
				item.add_child(Parts.piece(Parts.HAIR, 5))
		_studio(item, true, index if tab == Parts.HEAD else -1, Parts.ICON_SHADE.get(tab, {}).get(index, 1.0))
		_items.add_child(item)
		item.position = Vector3.ZERO
		item.rotation = Parts.ICON_TURN.get(tab, {}).get(index, [Vector3(.07, -.36, 0), Vector3(.08, .28, 0), Vector3(.35, .35, -.68),
			Vector3(.08, .28, 0), Vector3(.18, -1, 0), Vector3(.09, -.26, 0), Vector3(.21, -.36, .14)][tab])
		var bounds := AABB()
		for mesh: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
			var box := mesh.global_transform * mesh.get_aabb() if tab == Parts.HEAD else _extent(mesh)
			bounds = bounds.merge(box) if bounds.has_volume() else box
		var box_size: Vector2 = Parts.ICON_BOX[tab]
		var factor := minf(box_size.x / bounds.size.x, box_size.y / bounds.size.y)
		factor *= Parts.ICON_SCALE.get(tab, {}).get(index, 1.0)
		var fit := Vector3.ONE * factor
		if tab == Parts.TOP:
			fit.x *= .9
		if tab == Parts.HEAD:
			fit.x = minf(factor, 68.0 / bounds.size.x)
		item.transform = item.transform.scaled(fit)
		item.position = Vector3((i % 4 - 1.5) * 153, (1 - _row(i)) * 144, 0) - bounds.get_center() * fit


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var action := pads.ui_action(event)
	if event is InputEventJoypadButton and not pads.has_pads():
		action = pads.ui_action(event, circle_selects)
	if action == &"ui_previous":
		change_category(-1)
	elif action == &"ui_next":
		change_category(1)
	elif action == &"ui_rewards":
		show_rewards()
	elif action == &"ui_up":
		move_cursor(0, -1)
	elif action == &"ui_down":
		move_cursor(0, 1)
	elif action == &"ui_left":
		move_cursor(-1, 0)
	elif action == &"ui_right":
		move_cursor(1, 0)
	elif action == &"ui_accept":
		accept()
	elif action == &"ui_cancel":
		back()
	else:
		return
	if action not in [&"ui_accept", &"ui_cancel"]:
		VoiceBank.cue(&"editor.slot" if page == Page.SLOTS else &"editor.move")
	get_viewport().set_input_as_handled()


func _stamp(texture: Texture2D, source: Rect2, x: float, y: float) -> void:
	draw_texture_rect_region(texture, Rect2(Vector2(x, y), source.size), source)


func _text(label: String, x: int, y: int, height := 23) -> void:
	draw_string(_bold, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Color("130100"))


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / SIZE)
	draw_rect(Prompts.TV.BLEED, Color.WHITE)
	draw_texture(ART, Vector2.ZERO)
	match page:
		Page.SLOTS:
			_draw_slots()
		Page.REWARDS:
			_draw_rewards()
		_:
			_draw_parts()


## The prompts under the current page as [left edge, button glyph, label].
## The exit choices keep the parts row under the wash (cOZJkHw1MEw 574 s).
func footer() -> Array:
	var columns: Array = SLOT_PROMPTS if page == Page.SLOTS else PART_PROMPTS
	return columns.map(func(entry: Array) -> Array: return [entry[0], Prompts.button(pads, entry[1]), entry[2]])


# One prompt per column. Keyboard legends are wider than the columns, so
# they keep the centred row.
func _draw_footer() -> void:
	var kind := Prompts.kind_for(pads)
	if kind == &"keyboard":
		var row := footer().map(func(entry: Array) -> Array: return entry.slice(1))
		Prompts.prompt(self, kind, row, Vector2(640, 675), 1160, FOOTER)
		return
	for entry: Array in footer():
		var item := [entry.slice(1)]
		var width := Prompts.TV.prompt_rect(kind, item, Vector2.ZERO, 1160, FOOTER).size.x
		Prompts.prompt(self, kind, item, Vector2(entry[0] + width * .5, 675), 1160, FOOTER)


func _draw_case(x: float, y: float, factor: float) -> void:
	var at := Vector2(x, y)
	draw_texture_rect(CASE, Rect2(at, CASE.get_size() * factor), false)
	var interior := Rect2(at + Vector2(31, 20) * factor, Vector2(314, 486) * factor)
	draw_texture_rect(_preview.get_texture(), interior, false, Color(1, 1, 1, 1 - _fade))
	if _fade > 0:
		draw_rect(interior, Color(.75, .9, 1, _fade))


func _draw_parts() -> void:
	_draw_case(820, 102, 1)
	draw_style_box(_rail, Rect2(96, 103, 631, 78))
	draw_line(Vector2(106, 106), Vector2(718, 106), Color("fbb300"), 3)
	for i in 7:
		var bank := 200 if i >= 4 else 0
		_stamp(TABS, Rect2(i % 4 * 110, bank + (100 if category == i else 0), 110, 100), 87 + i * 91, 94)
	var line := Color("bb7603", .66)
	for i in 5:
		var x := 100 if i == 0 else (726 if i == 4 else 110 + 153 * i)
		draw_dashed_line(Vector2(x, 201), Vector2(x, 605), line, 1.5, 2.6)
	for y in [193, 330, 478, 613]:
		var inset := 108 if y == 193 or y == 613 else 133
		draw_dashed_line(Vector2(inset, y), Vector2(826 - inset, y), line, 1.5, 2.6)
	for i in 12:
		var x := 183 + 153 * (i % 4)
		var y := 259 + 144 * _row(i)
		var index := 4 * _scroll + i
		if index >= Parts.GRID[category].size():
			break
		if not _available(category, index):
			_stamp(CONTROLS, Rect2(0, 0, 134, 116), x - 67, y - 58)
		elif index == 0 and category >= Parts.EYES:
			_stamp(CONTROLS, Rect2(138, 0, 134, 116), x - 67, y - 58)
		if cursor == index:
			draw_style_box(_focus, Rect2(x - 66, y - 55, 132, 111))
	for s in [-1, 1]:
		var y: int = 400 + 210 * s
		var triangle := PackedVector2Array([Vector2(768, y + 13 * s), Vector2(753, y - 10 * s), Vector2(783, y - 10 * s)])
		draw_colored_polygon(triangle, Color("b8003f"))
		triangle.append(triangle[0])
		draw_polyline(triangle, Color.WHITE, 2, true)
	draw_rect(Rect2(757, 219, 19, 358), Color("fffa12"))
	draw_style_box(_rail, Rect2(756, 211, 22, 376))
	_stamp(WORDS, Rect2(157, 0, 39, 70), 750, 202 + 320 * scroll_thumb())
	_draw_footer()


func _draw_slots() -> void:
	var shown := Vector2(_tiles.size.x, _tiles.size.x / BUST_VIEW.size.aspect())
	draw_texture_rect_region(_tiles.get_texture(), BUST_VIEW, Rect2(Vector2.ZERO, shown))
	_text("Select Character on HDD", 502, 187, 21) # 277 px wide at cOZJkHw1MEw 515 s.
	draw_style_box(_inset, Rect2(268, 204, 726, 384))
	for i in 5:
		var row := 70 + (90 if i >= 3 else 0)
		var cell := Rect2(i % 3 * 134, row + (48 if slot == i else 0), 126, 42)
		_stamp(WORDS, cell, 383 if i == 0 else 391, 282 + 44 * i)
	_stamp(WORDS, Rect2(265, 0, 222, 42), 335, 512)
	var arrow := PackedVector2Array([Vector2(608, 354), Vector2(630, 354), Vector2(657, 392),
		Vector2(630, 431), Vector2(608, 431), Vector2(634, 392), Vector2(608, 354)])
	draw_colored_polygon(arrow, Color("af002c"))
	draw_polyline(arrow, Color.WHITE, 2, true)
	_draw_case(676, 248, .56)
	_draw_footer()


func _draw_rewards() -> void:
	draw_rect(Rect2(495, 30, 286, 57), Color("fff500"))
	_stamp(WORDS, Rect2(0, 6, 151, 60), 567, 26)
	for i in 6:
		var col := floori(i / 3.0)
		var row := i % 3
		var at := Vector2(90 + 564 * col, 112 + 170 * row)
		draw_texture_rect_region(REWARD_ART, Rect2(at, Vector2(546, 166)), Rect2(0, 278, 280, 132))
		draw_style_box(_rail, Rect2(at, Vector2(546, 166)))
		_stamp(REWARD_ART, Rect2(0, 92 * row + 46 * col, 278, 44), at.x + 16, at.y + 9)
		if REWARD_PARTS[i].is_empty():
			_stamp(CONTROLS, Rect2(0, 0, 134, 116), at.x + 9, at.y + 44)
		else:
			var cell := Rect2(306 * (i % 4), 288 * _row(i), 306, 288)
			draw_texture_rect_region(_tiles.get_texture(), Rect2(at + Vector2(14, 46), Vector2(124, 116)), cell)
		_text(REWARDS[col][row], int(at.x) + 131, int(at.y) + 104, Prompts.TV.BODY)
	Prompts.draw(self, pads, &"rewards", Vector2(640, 674))


func _draw_dialog() -> void:
	_dialog.draw_set_transform(Vector2.ZERO, 0, size / SIZE)
	_dialog.draw_rect(Prompts.TV.BLEED, Color(1, 1, 1, .50))
	var box := Rect2(228, 196, 824, 330)
	_dialog.draw_texture_rect_region(REWARD_ART, box, Rect2(0, 278, 280, 132))
	_dialog.draw_style_box(_rail, box.grow(-8))
	for i in 3:
		var src := Rect2(i % 2 * 244, 250 + (92 if i == 2 else 0) + (48 if _exit_choice == i else 0), 236, 44)
		_dialog.draw_texture_rect_region(WORDS, Rect2(Vector2(517, 261 + 72 * i), src.size), src)
