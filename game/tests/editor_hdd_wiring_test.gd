extends SceneTree
## Boots main.tscn, opens the real Character Editor and follows custom
## fighters through the HDD slots.

const MAIN := preload("res://scenes/main.tscn")
const EDITOR := "res://scenes/ui/character_editor.tscn"
const Editor := preload("res://scripts/ui/character_editor.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")
const Slots := preload("res://scripts/ui/editor_hdd_slots.gd")

var failures := 0
var base := OS.get_temp_dir().path_join("test_hdd_wiring_%d" % OS.get_process_id())
var main: Node
var errors: Array[Error] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("[HDD_WIRING] FAIL ", label)
		failures += 1


func _wipe(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if not dir:
		return
	dir.include_hidden = true
	for child in dir.get_directories():
		_wipe(folder.path_join(child))
	for file_name in dir.get_files():
		DirAccess.remove_absolute(folder.path_join(file_name))
	DirAccess.remove_absolute(folder)


func _press(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _open() -> Editor:
	main.menu.controllers.open_scene.emit(EDITOR)
	var editor := main.get_node("CharacterEditor") as Editor
	editor.save_failed.connect(func(error: Error) -> void: errors.append(error))
	await physics_frame
	return editor


# Circle on the slot list leaves the screen, and main frees it.
func _close(editor: Editor) -> void:
	_check(editor.page == Editor.Page.SLOTS, "close from slot list")
	_press(JOY_BUTTON_A)
	await process_frame
	await process_frame
	_check(not main.has_node("CharacterEditor"), "editor closed")


func _go_to(editor: Editor, index: int) -> void:
	for i in 5:
		if editor.slot == index:
			break
		_press(JOY_BUTTON_DPAD_DOWN)
	_check(editor.slot == index, "reach slot %d" % index)


# Select the slot, skip its flash, change one part and take Save and Exit.
func _edit_and_save(editor: Editor, category: int, part: int) -> void:
	_press(JOY_BUTTON_B)
	_press(JOY_BUTTON_B)
	_check(editor.page == Editor.Page.PARTS, "open slot")
	for i in category:
		_press(JOY_BUTTON_RIGHT_SHOULDER)
	_check(editor.equip(part), "equip")
	_press(JOY_BUTTON_A)
	_check(editor.page == Editor.Page.EXIT, "exit dialog")
	_press(JOY_BUTTON_B)


func _cycle(path: String) -> void:
	main = MAIN.instantiate()
	main.editor_save_path = path
	root.add_child(main)
	await physics_frame

	# Save every visible slot, each with a different pair of legs.
	var editor: Editor = await _open()
	var store := editor.hdd_slots()
	_check(store.directory == path + ".hdd", "isolated HDD folder")
	var expected: Array = []
	for index in 5:
		_go_to(editor, index)
		var outfit: Array = Parts.PRESETS[index].duplicate()
		outfit[Parts.LEGS] = index + 7
		_edit_and_save(editor, Parts.LEGS, index + 7)
		expected.append(outfit)
		_check(editor.page == Editor.Page.SLOTS and editor.parts == outfit, "saved %d" % index)
		var found := store.load_slot(index)
		_check(found["status"] == "ok" and Slots.to_parts(found["record"]) == outfit, "HDD file %d" % index)
		# cOZJkHw1MEw 515 s: the list has fixed labels and no name entry.
		_check(found["record"].keys() == ["parts", "timestamp"], "slot %d holds the worn parts only" % index)
		await physics_frame
	_check(Array(Parts.read_slots(path)) == expected, "selector and match copy")
	await _close(editor)

	# Without the older file, a new editor must still show the HDD outfits.
	DirAccess.remove_absolute(path)
	editor = await _open()
	for index in 5:
		_go_to(editor, index)
		_check(editor.parts == expected[index], "loaded from HDD %d" % index)

	# A save rebuilds the older file. A slot that an earlier build wrote with
	# a name and colour swatches keeps its parts and loses the rest: the
	# reference editor has no name entry and no colour tab (cOZJkHw1MEw 515 s
	# and 523 s).
	_go_to(editor, 2)
	var older: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.slot_path(2)))
	older["name"] = "Old Crane"
	older["colors"] = {"skin": "#c98f62", "primary": "#2957b5", "secondary": "#b9a9c4", "accent": "#123456"}
	var fixture := FileAccess.open(store.slot_path(2), FileAccess.WRITE)
	fixture.store_string(JSON.stringify(older))
	fixture.close()
	editor.load_preset(2)
	_check(editor.parts == expected[2], "older slot file loads")
	expected[2][Parts.FEET] = 4
	_edit_and_save(editor, Parts.FEET, 4)
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.slot_path(2)))
	var keys := stored.keys()
	keys.sort()
	_check(keys == ["parts", "slot", "timestamp", "version"], "saved file holds parts only: %s" % [keys])
	_check(Slots.to_parts(store.load_slot(2)["record"]) == expected[2], "parts kept through the rewrite")
	_check(Array(Parts.read_slots(path)) == expected, "older file rebuilt")

	# Leaving without saving must not write.
	var before := FileAccess.get_file_as_bytes(store.slot_path(2))
	_press(JOY_BUTTON_B)
	_press(JOY_BUTTON_B)
	editor.equip(0)
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_DPAD_DOWN)
	_press(JOY_BUTTON_B)
	_check(editor.page == Editor.Page.SLOTS and editor.parts == expected[2], "discard")
	_check(FileAccess.get_file_as_bytes(store.slot_path(2)) == before, "discard writes nothing")

	# A truncated slot file comes back from its backup.
	var broken := FileAccess.open(store.slot_path(2), FileAccess.WRITE)
	broken.store_buffer(before.slice(0, 30))
	broken.close()
	editor.load_preset(2)
	_check(editor.parts == expected[2], "backup recovery in editor")
	_check(FileAccess.get_file_as_bytes(store.slot_path(2)) == before, "slot repaired")

	# A failed HDD write reports an error and keeps both files.
	DirAccess.make_dir_recursive_absolute(store.slot_path(2) + ".tmp")
	var copy := FileAccess.get_file_as_bytes(path)
	errors.clear()
	editor.parts[Parts.FEET] = 5
	_check(editor.save_preset() != OK and errors.size() == 1, "failure reported")
	_check(FileAccess.get_file_as_bytes(path) == copy
		and FileAccess.get_file_as_bytes(store.slot_path(2)) == before, "failure keeps files")
	_check(not FileAccess.file_exists(path + ".tmp"), "no staged file left")
	DirAccess.remove_absolute(store.slot_path(2) + ".tmp")
	editor.load_preset(2)
	await _close(editor)
	main.free()
	await process_frame


# Outfits saved before HDD slots existed still load and survive a save.
func _legacy(path: String) -> void:
	var old: Array = [5, 8, 3, 7, 11, 3, 0]
	var file := ConfigFile.new()
	file.set_value("custom", "1", old)
	_check(file.save(path) == OK, "old file fixture")
	main = MAIN.instantiate()
	main.editor_save_path = path
	root.add_child(main)
	await physics_frame
	var editor: Editor = await _open()
	_go_to(editor, 1)
	_check(editor.parts == old, "old outfit loads")
	_check(editor.hdd_slots().load_slot(1)["status"] == "empty", "loading does not write")
	_go_to(editor, 3)
	_edit_and_save(editor, Parts.FEET, 4)
	_check(Parts.read_slots(path)[1] == old, "old outfit survives another save")
	_go_to(editor, 1)
	_press(JOY_BUTTON_B)
	_press(JOY_BUTTON_B)
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_B)
	var found := editor.hdd_slots().load_slot(1)
	_check(found["status"] == "ok" and Slots.to_parts(found["record"]) == old, "old outfit moves to HDD")
	await _close(editor)
	main.free()
	await process_frame


func _run() -> void:
	_wipe(base)
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		var folder := base.path_join(str(rate))
		DirAccess.make_dir_recursive_absolute(folder)
		await physics_frame
		await _cycle(folder.path_join("editor.cfg"))
		await _legacy(folder.path_join("old.cfg"))
		print("[HDD_WIRING] Checked %d Hz" % rate)
	_wipe(base)
	_check(not DirAccess.dir_exists_absolute(base), "temporary cleanup")
	if failures == 0:
		print("[HDD_WIRING] PASS")
	quit(1 if failures else 0)
