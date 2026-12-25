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
		var pin := head.get_node("Headwear/PinTip") as Node3D
		var initial := pin.global_basis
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
		_press(JOY_BUTTON_Y)
		_check(editor.page == Editor.Page.SLOTS and editor.parts == [5, 8, 0, 7, 11, 0, 0],
				"Triangle does not reset a slot")
		editor.accept()
		editor.accept()
		editor.load_preset(4)
		_press(JOY_BUTTON_X)
		_check(editor.page == Editor.Page.REWARDS, "rewards")
		await process_frame
		editor.back()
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
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "temporary save cleanup")
		print("[CHARACTER_EDITOR] Checked %d Hz" % rate)
	if failures == 0:
		print("[CHARACTER_EDITOR] PASS")
	quit(1 if failures else 0)
