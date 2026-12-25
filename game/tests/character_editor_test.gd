extends SceneTree

const SCENE := preload("res://scenes/ui/character_editor.tscn")
const Editor := preload("res://scripts/ui/character_editor.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")

var failures := 0
var path := OS.get_temp_dir().path_join("test_editor_%d.cfg" % OS.get_process_id())


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("[CHARACTER_EDITOR] FAIL ", label)
		failures += 1


func _open() -> Editor:
	var editor := SCENE.instantiate() as Editor
	editor.save_path = path
	root.add_child(editor)
	return editor


func _press(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


# The prompts the screen draws under the current page, left to right.
func _footer(editor: Editor) -> String:
	var row := PackedStringArray()
	for entry: Array in editor.footer():
		row.append("%d %s %s" % [entry[0], entry[1], entry[2]])
	return "|".join(row)


# cOZJkHw1MEw 515 s: a large cropped bust on each side of the slot list. The
# left head is centred near (150, 231) and the right near (1163, 251) at
# 1280 x 720, and each face is some 150 px wide. The bounding box of the
# turned head mesh is then about 300 px wide (the former full figures: 70).
func _check_busts(editor: Editor) -> void:
	var items := editor.get_node("Tiles/Items")
	_check(items.get_child_count() == 2, "two busts beside the slot list")
	var view := editor.get_node("Tiles") as SubViewport
	var camera := view.get_camera_3d()
	var shown := Editor.BUST_VIEW.size.x / view.size.x # The page draws the top of this viewport.
	for i in items.get_child_count():
		var bust := items.get_child(i) as Node3D
		var face := bust.get_node("Pelvis/Torso/Head/PaintedFace") as MeshInstance3D
		var box := face.global_transform * face.get_aabb()
		var centre := camera.unproject_position(box.get_center()) * shown + Editor.BUST_VIEW.position
		_check(centre.distance_to([Vector2(150, 231), Vector2(1163, 251)][i]) < 3, "bust %d head at %s" % [i, centre])
		var low := camera.unproject_position(box.position) * shown
		var high := camera.unproject_position(box.end) * shown
		_check(absf(high.x - low.x) > 250 and absf(high.x - low.x) < 340, "bust %d head box width %.0f" % [i, absf(high.x - low.x)])
		var feet := camera.unproject_position(bust.global_position).y * shown + Editor.BUST_VIEW.position.y
		_check(feet > Editor.BUST_VIEW.end.y + 200, "bust %d is cropped above the waist" % i)
		# The stock material shows the occlusion bake as red and yellow paint.
		for mesh: MeshInstance3D in bust.find_children("*", "MeshInstance3D", true, false):
			if mesh.get_active_material(0):
				_check(mesh.material_override is ShaderMaterial, "bust %d studio finish on %s" % [i, mesh.name])


# The blue wrap is royal blue on the figure and navy in the grid. The tile
# has a median of #0e1239 (hue 234 degrees) with a pale collar at
# rACwTMDssIE 263.5 s (research/spec/frames/characters/editor_tops.jpg, row
# 2, column 1). The icon pigment must not follow the worn fabric.
func _check_blue_wrap_icon(editor: Editor) -> void:
	editor.change_category(Parts.TOP - editor.category)
	var navy := Color("0e1239")
	var icon := editor.get_node("Tiles/Items").get_child(4) as Node3D
	var worn := Parts.piece(Parts.TOP, 4)
	var cloth := 0
	for mesh: MeshInstance3D in icon.find_children("*", "MeshInstance3D", true, false):
		var pigment: Color = mesh.material_override.get_shader_parameter("pigment")
		var twin := worn.find_child(mesh.name, true, false) as MeshInstance3D
		var fabric := (twin.get_active_material(0) as StandardMaterial3D)
		if fabric.resource_name != "Jacket":
			# Collar, belt and lining keep the brightness of the worn part.
			_check(pigment.v > fabric.albedo_color.v * .75, "wrap icon trim is not darkened: " + mesh.name)
			continue
		cloth += 1
		_check(fabric.albedo_color.b > .6 and twin.material_override == null, "worn wrap keeps the fighter fabric")
		_check(absf(pigment.h - navy.h) < .02 and pigment.v < .34 and pigment.v > .18,
			"wrap icon is navy on %s: %s" % [mesh.name, pigment.to_html(false)])
		_check(pigment.is_equal_approx(Color(Parts.ICON_TINT[Parts.TOP][4]["Jacket"])), "wrap icon has its own pigment")
	_check(cloth >= 10, "wrap icon cloth surfaces: %d" % cloth)
	worn.free()
	editor.change_category(Parts.HEAD - editor.category)


# The scroll thumb follows the focused row (rACwTMDssIE): the top of the pill
# is at y 224 on rows 1 (303 s, 343 s), 277 on row 2 of 7 (283 s), 380 on row
# 4 of 7 (323 s) and 536 on the last row of heads (263 s). That is 1/6, 3/6
# and 6/6 of the 312 px travel. A move inside one row leaves it in position
# (cOZJkHw1MEw 523 s and 543 s: tiles 3 and 1 of row 1, the same thumb).
func _check_scroll_thumb(editor: Editor) -> void:
	editor.change_category(Parts.LEGS - editor.category)
	var rows := ceili(Parts.GRID[Parts.LEGS].size() / 4.0)
	_check(rows == 7 and editor.scroll_thumb() == 0.0, "thumb at the top on row 1")
	for column in 3:
		editor.move_cursor(1, 0)
		_check(editor.scroll_thumb() == 0.0, "thumb does not move inside a row")
	for row in range(1, rows):
		editor.move_cursor(0, 1)
		_check(is_equal_approx(editor.scroll_thumb(), row / 6.0), "thumb on legs row %d: %.3f" % [row + 1, editor.scroll_thumb()])
	_check(absf(224 + 312 * 1 / 6.0 - 277) < 2 and absf(224 + 312 * 3 / 6.0 - 380) < 2, "reference thumb samples")
	editor.change_category(Parts.HEAD - editor.category)
	editor.move_cursor(0, -1)
	_check(editor.scroll_thumb() == 1.0, "thumb at the bottom on the last row of heads")
	editor.move_cursor(0, 1)
	_check(editor.scroll_thumb() == 0.0, "thumb returns to the top")


# Footer rows as the reference frames show them: the left edge of each glyph at
# 1280 x 720, the glyph and the label. cOZJkHw1MEw (Circle selects) shows the
# slot row at 515 s, the parts row at 523 s and the same parts row under the
# exit choices at 574 s. rACwTMDssIE 263 s (Cross selects) has the same
# columns and labels with the two glyphs exchanged.
func _check_footers() -> void:
	var pads := root.get_node("Pads")
	pads.simulate_connect(0, "DualSense")
	pads.simulate_button(0, JOY_BUTTON_DPAD_UP, true) # The last device used sets the glyph family.
	pads.simulate_button(0, JOY_BUTTON_DPAD_UP, false)
	var editor := _open()
	editor.show_slots()
	for circle in [true, false]:
		pads.swap_confirm_back = circle
		var select := "east" if circle else "south"
		var cancel := "south" if circle else "east"
		_check(editor.page == Editor.Page.SLOTS, "footer: slot page")
		var slots := "496 %s Back|726 %s Select" % [cancel, select]
		_check(_footer(editor) == slots, "slot footer: " + _footer(editor))
		editor.accept()
		editor.accept()
		var parts := "49 l1 Previous|319 r1 Next|603 %s Select|808 %s Back|1012 west Rewards" % [select, cancel]
		_check(editor.page == Editor.Page.PARTS and _footer(editor) == parts, "parts footer: " + _footer(editor))
		editor.back()
		_check(editor.page == Editor.Page.EXIT and _footer(editor) == parts, "exit keeps the parts footer: " + _footer(editor))
		editor.move_cursor(0, 1) # Exit without saving.
		editor.accept()
	editor.free()
	pads.swap_confirm_back = false
	pads.leave(0)
	pads.simulate_disconnect(0)


# Waits, for 10 s at most, until the figure in the case faces the front.
func _front(editor: Editor) -> void:
	for i in 600:
		if editor.preview_turn() == 0.0:
			return
		await process_frame


# The editor draws its two 3D views once for each pose, turn or new grid. An
# interpolated node is drawn at the transform of the frame before, so the
# case showed the pose of the step before: the confirmed pose stayed on the
# parts page. A viewport has its own interpolation mode, so the mode of the
# editor root does not reach the figure, the busts and the icons.
func _check_drawn_now(editor: Editor, label: String) -> void:
	var views := 0
	var late := 0
	for holder: Node in [editor.get_node("Preview/Turntable"), editor.get_node("Tiles/Items")]:
		var nodes := holder.find_children("*", "Node3D", true, false)
		views += int(not nodes.is_empty())
		for node: Node in nodes + [holder]:
			late += int(node.is_physics_interpolated())
	_check(views == 2 and late == 0, "%s: %d interpolated nodes in %d views" % [label, late, views])


func _check_framing(editor: Editor) -> void:
	var camera := editor.get_node("Preview").get_camera_3d() as Camera3D
	var bounds := AABB()
	for mesh: MeshInstance3D in editor.fighter.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	var sole := camera.unproject_position(bounds.position) * .5 + Vector2(851, 122)
	var crown := camera.unproject_position(bounds.end) * .5 + Vector2(851, 122)
	_check(sole.distance_to(Vector2(924, 572)) < 5, "sole position in 11-editor")
	_check(crown.distance_to(Vector2(1090, 210)) < 6, "crown position in 11-editor")


func _run() -> void:
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		var editor := _open()
		_check(editor.parts == Parts.PRESETS[0], "default fighter")
		_check_framing(editor)
		_check_drawn_now(editor, "parts page")
		_press(JOY_BUTTON_LEFT_SHOULDER)
		_check(editor.category == Parts.HAIR, "first to last")
		_check(editor.equip(0), "remove P1 hair")
		var bare_head := editor.fighter.get_node("Pelvis/Torso/Head")
		for mesh: MeshInstance3D in bare_head.find_children("*", "MeshInstance3D", true, false):
			_check(mesh.mesh.surface_get_material(0).resource_name not in ["Hair", "HairHigh"],
				"stray P1 hair on bare head: " + mesh.name)
		_check(editor.equip(1), "restore P1 hair")
		_press(JOY_BUTTON_RIGHT_SHOULDER)
		_check(editor.category == Parts.HEAD, "last to first")
		editor.move_cursor(1, 1)
		_check(editor.cursor == 5 and editor.parts[0] == 0, "focus independent of equipped head")
		_press(JOY_BUTTON_B)
		_check(editor.fighter.has_node("Pelvis/Torso/Head/Beard"), "Bao head mounted")
		_check(editor.fighter.has_node("Pelvis/Torso/Head/Headwear/Crown"), "independent hair")
		_check(editor.fighter.has_node("Pelvis/Torso/Head/Headwear/Fringe"), "independent fringe")
		var before := editor.fighter
		_check(not editor.equip(10) and editor.fighter == before, "lock")
		_check(not editor.equip(-1) and not editor.equip(12), "outside grid")
		for i in 6:
			_press(JOY_BUTTON_RIGHT_SHOULDER)
			_check(editor.category == i + 1 and editor.cursor == 0, "tab navigation")
			_check(editor.equip([7, 6, 7, 3, 3, 2][i]), "part accepted")
			await physics_frame
		var rig := editor.fighter
		var head := rig.get_node("Pelvis/Torso/Head") as Node3D
		_check(head.has_node("Beard") and head.has_node("Eyewear/Lens")
			and head.has_node("Headwear/PinTip"), "Bao, shades and hairpins coexist")
		_check(rig.has_node("Pelvis/Torso/Closure"), "cream tunic")
		for side in ["L", "R"]:
			var hand := rig.find_child("Hand" + side, true, false) as Node3D
			_check(hand.has_node("Wrap") and hand.get_parent().name == "LowerArm" + side, "wraps")
			var thigh := rig.get_node("Pelvis/Thigh" + side)
			_check(thigh.find_child("KneeCuff*", false, false) != null, "Bao trousers")
			_check(thigh.get_node("Shin%s/Foot%s" % [side, side]).find_child("Strap*", false, false) != null, "strap")
		# A held right stick turns the figure and its attachments together
		# (cOZJkHw1MEw 563.5 to 566.8 s: hairpins, beard and gloves turn as one).
		var pin := head.get_node("Headwear/PinTip") as Node3D
		var initial := pin.global_basis
		var pads := root.get_node("Pads")
		pads.simulate_connect(4, "Xbox")
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, .5) # A new pad's axis starts from a part deflection.
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, 1.0)
		_check(editor.turn_input() == 0.0, "a pad with no seat does not turn the figure")
		var seat: int = pads.join(4) # The page reads the stick of a seated pad.
		_check(seat >= 0, "pad takes a seat")
		_check(editor.turn_input() == 1.0, "full deflection of a seated pad: %.3f" % editor.turn_input())
		for i in 20:
			await process_frame
		_check(editor.preview_turn() > .3 and editor.preview_turn() < Editor.TURN_LIMIT,
			"held stick turns the figure: %.3f" % editor.preview_turn())
		_check(pin.global_basis.is_equal_approx(Basis(Vector3.UP, editor.preview_turn()) * initial),
			"turntable rotates attachments")
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, 0.0)
		await _front(editor)
		_check(editor.preview_turn() == 0.0 and pin.global_basis.is_equal_approx(initial),
			"released stick returns the figure to the front")
		# A pad that is lost while its stick is held must not hold the turn.
		pads.simulate_motion(4, JOY_AXIS_RIGHT_X, -1.0)
		for i in 20:
			await process_frame
		_check(editor.preview_turn() < -.3, "held stick turns the figure left: %.3f" % editor.preview_turn())
		pads.simulate_disconnect(4)
		_check(editor.turn_input() == 0.0, "a lost pad releases the turn")
		await _front(editor)
		_check(editor.preview_turn() == 0.0 and pin.global_basis.is_equal_approx(initial),
			"the figure returns to the front after the loss of the pad")
		pads.leave(seat)
		# The attachments also follow a turn of the figure itself.
		editor.fighter.rotate_y(.65)
		await physics_frame
		_check(not pin.global_basis.is_equal_approx(initial), "turntable rotates attachments")
		editor.equip(0)
		_check(not editor.fighter.has_node("Pelvis/Torso/Head/Headwear"), "clear hat")
		editor.change_category(-1)
		editor.equip(0)
		_check(not editor.fighter.has_node("Pelvis/Torso/Head/Eyewear"), "clear glasses")
		editor.load_preset(4)
		_check(editor.fighter.has_node("Pelvis/Torso/Head/Beard"), "Bao preset")
		editor.change_category(1)
		editor.equip(8)
		# The dyed jacket is lit as (178, 158, 33) in the case at C 532 s.
		var torso := editor.fighter.get_node("Pelvis/Torso")
		_check(torso.has_node("Closure"), "ochre toggles")
		var jacket := torso.get_node("Jacket") as MeshInstance3D
		var dye: Image = jacket.material_override.get_shader_parameter("artwork").get_image()
		_check(jacket.material_override.get_shader_parameter("pigment") == Color.WHITE, "dye is not tinted")
		if dye.is_compressed():
			dye.decompress()
		dye.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		var mean := dye.get_pixel(0, 0)
		_check(absf(mean.h - .144) < .015 and mean.s > .65 and mean.v > .6, "ochre garment")
		editor.back()
		await process_frame
		_press(JOY_BUTTON_B)
		_check(editor.page == Editor.Page.SLOTS, "save and exit")
		await process_frame
		editor.free()

		editor = _open()
		_check(editor.slot == 4 and editor.parts == [5, 8, 0, 7, 11, 0, 0], "active slot survives reload")
		editor.show_slots()
		_check_busts(editor)
		_check_drawn_now(editor, "slot page")
		editor.accept()
		editor.accept()
		_check(editor.page == Editor.Page.PARTS, "slot opens")
		editor.equip(0)
		editor.back()
		editor.move_cursor(0, 1)
		editor.accept()
		_check(editor.parts[0] == 5, "discard restores slot")
		for i in 5:
			editor.move_cursor(0, 1)
			_check(editor.slot == i, "slot wrap")
			if i < 4:
				_check(editor.parts == Parts.PRESETS[i], "slot isolation")
		# The slot screen has Back and Select only (cOZJkHw1MEw 515 s, footer
		# "Cross Back, Circle Select"). Triangle, Square and the shoulder
		# buttons must leave the slot and its saved outfit alone.
		for button in [JOY_BUTTON_Y, JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			_press(button)
			_check(editor.page == Editor.Page.SLOTS and editor.slot == 4
				and editor.parts == [5, 8, 0, 7, 11, 0, 0], "slot screen ignores button %d" % button)
		_press(JOY_BUTTON_Y)
		_check(editor.page == Editor.Page.SLOTS and editor.parts == [5, 8, 0, 7, 11, 0, 0],
				"Triangle does not reset a slot")
		editor.accept() # Select starts the flash.
		editor.accept() # A second press skips to the parts.
		_check(editor.page == Editor.Page.PARTS and editor.parts == [5, 8, 0, 7, 11, 0, 0], "Select opens the saved outfit")
		editor.load_preset(4)
		_press(JOY_BUTTON_X)
		_check(editor.page == Editor.Page.REWARDS, "rewards")
		await process_frame
		editor.back()
		_check_scroll_thumb(editor)
		_check_blue_wrap_icon(editor)
		for tab in 7:
			for index in Parts.GRID[tab].size():
				if index > 0 and index % 4 == 0:
					editor.move_cursor(0, 1)
				_check(editor.equip(index) == (Parts.GRID[tab][index] != ""), "grid availability")
			editor.change_category(1)
			await process_frame
		editor.free()
		var corrupt := ConfigFile.new()
		corrupt.set_value("editor", "slot", 12)
		corrupt.set_value("custom", "0", [10, 0, 0, 0, 0, 0, 0])
		_check(corrupt.save(path) == OK, "invalid preset fixture")
		editor = _open()
		_check(editor.slot == 0 and editor.parts == Parts.PRESETS[0], "invalid preset fallback")
		editor.free()
		_check_footers()
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "temporary save cleanup")
		print("[CHARACTER_EDITOR] Checked %d Hz" % rate)
	if failures == 0:
		print("[CHARACTER_EDITOR] PASS")
	quit(1 if failures else 0)
