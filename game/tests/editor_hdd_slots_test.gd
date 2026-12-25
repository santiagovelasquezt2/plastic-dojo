extends SceneTree
## Reference sources for the slot format (https://www.youtube.com/watch?v=cOZJkHw1MEw):
## 515 s lists five fixed entries, "Custom 1*" to "Custom 5", with Back and
## Select as the only controls. 523 s shows the part strip, which has seven
## tabs and no colour tab. A slot thus holds the worn parts only: this suite
## had eight slots, names and four colour swatches before that correction.

const Slots := preload("res://scripts/ui/editor_hdd_slots.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")

var failures := 0
var base := OS.get_temp_dir().path_join("test_editor_hdd_%d" % OS.get_process_id())
var now := 1000


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("[EDITOR_HDD] FAIL ", label)
		failures += 1


func _store(folder: String) -> Slots:
	var store := Slots.new(folder)
	store.clock = func() -> int: return now
	return store


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func _put(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _wipe(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if not dir:
		return
	dir.include_hidden = true
	for child in dir.get_directories():
		_wipe(folder.path_join(child))
	for name in dir.get_files():
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _outfit(index: int) -> Dictionary:
	var record := Slots.preset(index % 4)
	record["parts"]["legs"] = index
	return record


func _json(path: String) -> Dictionary:
	return JSON.parse_string(_bytes(path).get_string_from_utf8())


func _test_catalog() -> void:
	var store := _store(base.path_join("catalog"))
	_check(Slots.SLOT_COUNT == 5 and Slots.SLOT_COUNT == Parts.PRESETS.size(), "five slots")
	for category in Parts.GRID.size():
		for id in range(-1, Parts.GRID[category].size() + 1):
			var listed := Parts.available(category, id)
			var found := false
			for field in Slots.FIELDS:
				if Slots.CATEGORY[field] == category and Slots.is_known(field, id):
					found = true
					_check(Slots.part_name(field, id) == Parts.GRID[category][id], "part name")
			_check(found == listed, "catalog coverage %d/%d" % [category, id])
	_check(not Slots.is_known("wings", 0) and Slots.part_name("head", 99) == "", "unknown part")
	for field in Slots.LOCKS:
		for id: int in Slots.LOCKS[field]:
			_check(Slots.is_known(field, id), "lock names a real part")
	for field in Slots.FIELDS:
		_check(store.is_unlocked(field, Slots.default_parts()[field]), "default unlocked " + field)
	for eyes in [0, 1, 2, 3, 7]:
		var parts := [0, 0, 0, 3, 0, eyes, 1]
		_check(Slots.to_parts({"parts": Slots.from_parts(parts)}) == parts, "eyes round trip %d" % eyes)
	_check(Slots.from_parts([99]) == Slots.default_parts(), "bad part array")
	for i in Parts.PRESETS.size():
		_check(Slots.to_parts(Slots.preset(i)) == Parts.PRESETS[i], "preset parts %d" % i)
	_check(Slots.preset(-1).is_empty() and Slots.preset(5).is_empty(), "preset range")


func _test_lifecycle(folder: String) -> void:
	var store := _store(folder)
	store.unlock_all()
	now = 1000
	for i in 5:
		var fresh := store.load_slot(i)
		_check(fresh["status"] == "empty", "empty slot")
		# Until the first save, slot N shows stock costume N.
		_check(Slots.to_parts(fresh["record"]) == Parts.PRESETS[i], "empty slot costume")
		_check(fresh["issues"].is_empty(), "empty slot is clean")
		_check(fresh["record"].keys() == ["parts", "timestamp"], "a slot holds the worn parts only")
		_check(store.delete_slot(i) == ERR_DOES_NOT_EXIST, "delete empty")
	_check(not DirAccess.dir_exists_absolute(folder), "reading writes nothing")
	for i in 5:
		now = 1000 + i
		var saved := store.save_slot(i, _outfit(i))
		_check(saved["error"] == OK and saved["issues"].is_empty(), "save %d" % i)
		var keys := _json(store.slot_path(i)).keys()
		keys.sort()
		_check(keys == ["parts", "slot", "timestamp", "version"], "file holds no name or swatch: %s" % [keys])
		_check('"legs": %d,' % i in _bytes(store.slot_path(i)).get_string_from_utf8(), "part IDs are integers")
	var reopened := _store(folder)
	reopened.unlock_all()
	var all := reopened.list_slots()
	_check(all.size() == 5, "list size")
	for i in 5:
		var expected := _outfit(i)
		expected["timestamp"] = 1000 + i
		_check(all[i]["status"] == "ok" and all[i]["record"] == expected, "persisted %d" % i)
		_check(_bytes(reopened.slot_path(i)) == _bytes(reopened.backup_path(i)), "backup mirrors")
	now = 2000
	for i in 5:
		var other := _outfit((i + 1) % 5)
		_check(store.save_slot(i, other)["error"] == OK, "overwrite %d" % i)
		var loaded: Dictionary = store.load_slot(i)["record"]
		_check(loaded["parts"] == other["parts"] and loaded["timestamp"] == 2000, "overwritten %d" % i)
	# The reference list ends at Custom 5. A file of the former slots 6 to 8 is
	# not a slot: it is not listed, not read and not changed.
	var former := _bytes(store.slot_path(0))
	for bad in [5, 6, 7]:
		_put(store.slot_path(bad), former)
	_check(store.list_slots().size() == 5, "former slots are not listed")
	for i in 5:
		_check(store.delete_slot(i) == OK, "delete %d" % i)
		_check(store.load_slot(i)["status"] == "empty", "deleted slot empty")
		_check(not FileAccess.file_exists(store.backup_path(i)), "backup deleted")
		for other in range(i + 1, 5):
			_check(store.load_slot(other)["status"] == "ok", "delete is isolated")
	for bad in [-1, 5, 6, 7, 8]:
		_check(store.load_slot(bad)["status"] == "invalid", "load range")
		_check(store.save_slot(bad, _outfit(0))["error"] == ERR_PARAMETER_RANGE_ERROR, "save range")
		_check(store.delete_slot(bad) == ERR_PARAMETER_RANGE_ERROR, "delete range")
		_check(store.clone_preset(0, bad)["error"] == ERR_PARAMETER_RANGE_ERROR, "clone range")
	for bad in [5, 6, 7]:
		_check(_bytes(store.slot_path(bad)) == former, "former slot file %d left alone" % bad)


func _test_unlocks() -> void:
	var store := _store(base.path_join("unlocks"))
	_check(not store.unlock("cheat") and store.unlocks.is_empty(), "unknown flag")
	for field: String in Slots.LOCKS:
		for id: int in Slots.LOCKS[field]:
			var flag: String = Slots.LOCKS[field][id]
			store.unlocks.clear()
			var record := Slots.preset(0)
			record["parts"][field] = id
			if field == "mask":
				record["parts"]["accessories"] = 0
			var denied := store.save_slot(0, record)
			_check(not store.is_unlocked(field, id), "locked " + flag)
			_check(denied["error"] == OK and "locked:" + field in denied["issues"], "gate report " + flag)
			_check(denied["record"]["parts"][field] == Slots.default_parts()[field], "gate default " + flag)
			_check(store.unlock(flag) and store.is_unlocked(field, id), "grant " + flag)
			var allowed := store.save_slot(0, record)
			_check(allowed["issues"].is_empty() and allowed["record"]["parts"][field] == id, "allowed " + flag)

	# A locked profile must not destroy parts that another profile saved.
	store.unlock_all()
	store.clone_preset(4, 1)
	var original := _bytes(store.slot_path(1))
	store.unlocks.clear()
	var gated := store.load_slot(1)
	_check(gated["record"]["parts"]["head"] == 0 and "locked:head" in gated["issues"], "gated load")
	_check(_bytes(store.slot_path(1)) == original, "gated load keeps file")
	store.unlock_all()
	_check(store.load_slot(1)["record"]["parts"]["head"] == 5, "locked part survives a gated load")

	store.unlocks.clear()
	var bao := store.clone_preset(4, 2)
	_check(bao["error"] == OK and bao["record"]["parts"]["head"] == 0, "locked preset clone")


func _test_presets() -> void:
	var store := _store(base.path_join("presets"))
	store.unlock_all()
	for slot in 5:
		var which := (slot + 2) % 5
		var cloned := store.clone_preset(which, slot)
		_check(cloned["error"] == OK and cloned["issues"].is_empty(), "clone %d" % slot)
		_check(Slots.to_parts(store.load_slot(slot)["record"]) == Parts.PRESETS[which], "clone parts")
		cloned["record"]["parts"]["legs"] = 27
		_check(Slots.to_parts(Slots.preset(which)) == Parts.PRESETS[which], "preset not aliased")
		_check(Slots.preset(which).keys() == ["parts", "timestamp"], "preset holds the worn parts only")
	for bad in [-1, 5]:
		_check(store.clone_preset(bad, 0)["error"] == ERR_PARAMETER_RANGE_ERROR, "bad preset")
	# Every costume that leaves the store must be buildable.
	for slot in 5:
		var parts := Slots.to_parts(store.load_slot(slot)["record"])
		_check(Parts.valid(parts), "catalog accepts %d" % slot)
		var fighter := Parts.assemble(parts, slot)
		_check(fighter.has_node("Pelvis/Torso/Head"), "assembles %d" % slot)
		fighter.free()


func _test_validation() -> void:
	var store := _store(base.path_join("validation"))
	var hostile := {"version": 1, "name": 7, "timestamp": -5,
		"parts": {"head": 10, "hat": 2.5, "mask": "1", "torso": 1000000, "arms": true,
			"legs": -1, "feet": null, "wings": 3},
		"colors": {"skin": "#ABCDEF", "primary": "red", "secondary": "#12345g", "accent": 5}}
	_put(store.slot_path(0), JSON.stringify(hostile).to_utf8_buffer())
	var result := store.load_slot(0)
	var record: Dictionary = result["record"]
	_check(result["status"] == "ok", "bad values are not corruption")
	_check(record["parts"] == Slots.default_parts(), "bad IDs give defaults")
	for field in Slots.FIELDS:
		_check("unknown:" + field in result["issues"], "report " + field)
	_check(record["timestamp"] == 0 and "timestamp" in result["issues"], "time default")
	# The name and swatches of an older file are not part of a slot.
	_check(record.keys() == ["parts", "timestamp"], "older keys are not read: %s" % [record.keys()])
	for issue in result["issues"]:
		_check(issue == "timestamp" or issue.begins_with("unknown:"), "no name or swatch report: " + issue)
	# A slot written with a name and swatches keeps its parts. The next save drops the rest.
	var older := {"version": 1, "slot": 3, "name": "Old Crane", "timestamp": 77,
		"parts": Slots.from_parts(Parts.PRESETS[2]),
		"colors": {"skin": "#c98f62", "primary": "#2957b5", "secondary": "#b9a9c4", "accent": "#ac9b4f"}}
	_put(store.slot_path(3), JSON.stringify(older).to_utf8_buffer())
	var kept := store.load_slot(3)
	_check(kept["status"] == "ok" and kept["issues"].is_empty(), "older file loads clean")
	_check(kept["record"] == {"parts": Slots.from_parts(Parts.PRESETS[2]), "timestamp": 77}, "older file parts")
	_check(_json(store.slot_path(3)).has("name"), "loading does not rewrite the older file")
	_check(store.save_slot(3, kept["record"])["error"] == OK, "save over the older file")
	var rewritten := _json(store.slot_path(3))
	_check(not rewritten.has("name") and not rewritten.has("colors"), "next save drops name and swatches")
	_check(Slots.to_parts(store.load_slot(3)["record"]) == Parts.PRESETS[2], "parts survive the rewrite")
	var both := Slots.preset(0)
	both["parts"]["mask"] = 1
	both["parts"]["accessories"] = 3
	var saved := store.save_slot(1, both)
	_check(saved["record"]["parts"]["mask"] == 1 and saved["record"]["parts"]["accessories"] == 0
		and "conflict:accessories" in saved["issues"], "one face item")
	var nothing := store.save_slot(2, {})
	_check(nothing["error"] == OK and nothing["record"]["parts"] == Slots.default_parts(), "empty record")


func _test_recovery() -> void:
	var store := _store(base.path_join("recovery"))
	store.unlock_all()
	now = 4000
	var record := _outfit(3)
	store.save_slot(0, record)
	var main := store.slot_path(0)
	var backup := store.backup_path(0)
	# An older file can hold a name with multi-byte characters.
	var legacy := _json(main)
	legacy["name"] = "Táng 龍"
	for field: String in legacy["parts"]:
		legacy["parts"][field] = int(legacy["parts"][field])
	var good := (JSON.stringify(legacy, "\t") + "\n").to_utf8_buffer()
	_put(main, good)
	_put(backup, good)
	var expected: Dictionary = store.load_slot(0)["record"]
	_check(expected["parts"] == record["parts"] and good.size() > good.get_string_from_utf8().length(),
		"multi-byte fixture")

	# Cut at every byte, which includes the middle of a UTF-8 character.
	for length in good.size() - 1:
		_put(main, good.slice(0, length))
		var result := store.load_slot(0)
		if result["status"] != "recovered" or result["record"] != expected or _bytes(main) != good:
			_check(false, "truncated at %d" % length)
			break
	var zeros := PackedByteArray()
	zeros.resize(good.size())
	var huge := good.duplicate()
	huge.resize(Slots.MAX_BYTES + 1)
	huge.fill(32)
	var garbage: Array[PackedByteArray] = [zeros, huge, PackedByteArray([0xff, 0xfe, 0x00]),
		PackedByteArray([0xed, 0xa0, 0x80]), "{nope".to_utf8_buffer(), "[1,2]".to_utf8_buffer(),
		"null".to_utf8_buffer(), "{}".to_utf8_buffer(), '{"version":1,"parts":[]}'.to_utf8_buffer(),
		'{"version":9,"parts":{}}'.to_utf8_buffer()]
	for i in garbage.size():
		_put(main, garbage[i])
		var result := store.load_slot(0)
		_check(result["status"] == "recovered" and result["record"] == expected, "malformed %d" % i)
		_check(store.load_slot(0)["status"] == "ok", "repaired %d" % i)

	DirAccess.remove_absolute(main)
	_check(store.load_slot(0)["status"] == "recovered" and _bytes(main) == good, "missing primary")
	_put(backup, "{".to_utf8_buffer())
	_check(store.load_slot(0)["status"] == "ok", "bad backup, good primary")
	_put(main, "{".to_utf8_buffer())
	var lost := store.load_slot(0)
	_check(lost["status"] == "corrupt" and Slots.to_parts(lost["record"]) == Parts.PRESETS[0], "both bad")
	_check(_bytes(main) == "{".to_utf8_buffer(), "corrupt file left for inspection")
	_check(store.save_slot(0, record)["error"] == OK and store.load_slot(0)["status"] == "ok", "save over corrupt")
	_put(main, "{".to_utf8_buffer())
	_check(store.delete_slot(0) == OK and store.load_slot(0)["status"] == "empty", "delete corrupt")

	# A crash before the rename leaves only a temporary file.
	_put(main + ".tmp", good)
	_check(store.load_slot(0)["status"] == "empty", "uncommitted save ignored")
	_check(store.delete_slot(0) == ERR_DOES_NOT_EXIST and not FileAccess.file_exists(main + ".tmp"),
		"stale temporary removed")

	# A write that fails must leave the last save complete.
	store.save_slot(0, record)
	var kept := _bytes(main)
	DirAccess.make_dir_recursive_absolute(main + ".tmp")
	now = 5000
	_check(store.save_slot(0, _outfit(1))["error"] != OK, "failed write reported")
	_check(_bytes(main) == kept and _bytes(backup) == kept, "failed write keeps save")
	DirAccess.remove_absolute(main + ".tmp")
	DirAccess.make_dir_recursive_absolute(backup + ".tmp")
	_check(store.save_slot(0, _outfit(1))["error"] == OK, "backup failure still saves")
	_check(store.load_slot(0)["record"]["parts"] == _outfit(1)["parts"], "new save readable")
	_check(_bytes(backup) == kept, "older backup remains")
	DirAccess.remove_absolute(backup + ".tmp")


# The same script of operations must give the same bytes at both tick rates.
func _replay(folder: String) -> Array[PackedByteArray]:
	var store := _store(folder)
	store.unlock_all()
	now = 6000
	for i in 5:
		store.clone_preset(i, i)
		await physics_frame
		now += 1
		store.save_slot(i, _outfit(i))
		await physics_frame
	store.save_slot(2, _outfit(4))
	store.delete_slot(3)
	var files: Array[PackedByteArray] = []
	for i in 5:
		files.append(_bytes(store.slot_path(i)) if i != 3 else PackedByteArray())
	_check(files[0].size() > 0 and files[2] != files[1], "replay wrote the slots")
	return files


func _run() -> void:
	_wipe(base)
	var runs := []
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		var folder := base.path_join(str(rate))
		_test_catalog()
		_test_lifecycle(folder.path_join("lifecycle"))
		_test_unlocks()
		_test_presets()
		_test_validation()
		_test_recovery()
		runs.append(await _replay(folder.path_join("replay")))
		_wipe(base)
		_check(not DirAccess.dir_exists_absolute(base), "temporary cleanup")
		print("[EDITOR_HDD] Checked %d Hz" % rate)
	_check(runs[0] == runs[1], "identical files at 60 and 120 Hz")
	if failures == 0:
		print("[EDITOR_HDD] PASS")
	quit(1 if failures else 0)
