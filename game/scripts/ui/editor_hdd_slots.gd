extends RefCounted
## HDD save slots for custom fighters: five JSON files, each with a backup.
## Part IDs are the reference grid indices of editor_parts.gd (the catalog).
## The reference list has five fixed entries, "Custom 1*" to "Custom 5", with Back
## and Select as its only controls (cOZJkHw1MEw 515 s). The part strip has no
## colour tab (523 s). A slot thus holds the worn parts and nothing else.
##
## Reading never discards data: unknown or locked parts are replaced in the
## returned record only. The file keeps them until the next save() of that slot.

const Parts := preload("res://scripts/ui/editor_parts.gd")

const SLOT_COUNT := 5
const VERSION := 1
const MAX_BYTES := 65536
const SAVE_DIR := "user://editor_hdd"

const FIELDS: Array[String] = ["head", "hat", "mask", "torso", "arms", "legs", "feet", "accessories"]
const CATEGORY := {"head": Parts.HEAD, "hat": Parts.HAIR, "mask": Parts.EYES, "torso": Parts.TOP,
	"arms": Parts.HANDS, "legs": Parts.LEGS, "feet": Parts.FEET, "accessories": Parts.EYES}
## Reference has one "eyewear and face accessories" grid. It is split here, and
## only one of the two fields can be worn at a time (0 is the red X).
const MASKS: Array[int] = [0, 1, 2, 7] # none, eye mask, purple scowl, yellow
const ACCESSORIES: Array[int] = [0, 3] # none, shades

## field -> {part ID: unlock flag}. Only links that the spec or the existing
## Rewards page establish. Rewards with no identified part are not listed.
const LOCKS := {
	"head": {5: "tang_figure", 6: "mover_and_shaker", 7: "blue_ninja_gear"},
	"hat": {10: "ragdoll_apprentice"},
	"mask": {2: "ragdoll_expert"},
	"torso": {8: "tang_fishing_garb", 9: "tang_finery"},
	"arms": {11: "boxing_gloves"},
}

## Unlock flags the host has granted. Challenges and medals own the progress.
var unlocks := {}
## Returns Unix seconds. Replace it for deterministic saves.
var clock := func() -> int: return int(Time.get_unix_time_from_system())
var directory: String


func _init(save_directory := SAVE_DIR) -> void:
	directory = save_directory


static func all_unlock_flags() -> PackedStringArray:
	var flags := PackedStringArray()
	for field: String in LOCKS:
		for flag: String in LOCKS[field].values():
			flags.append(flag)
	return flags


func unlock(flag: String) -> bool:
	if flag not in all_unlock_flags():
		return false
	unlocks[flag] = true
	return true


func unlock_all() -> void:
	for flag in all_unlock_flags():
		unlocks[flag] = true


## True when the catalog holds this ID for this field. Locks are not checked.
static func is_known(field: String, id: int) -> bool:
	if not CATEGORY.has(field) or not Parts.available(CATEGORY[field], id):
		return false
	if field == "mask":
		return id in MASKS
	return field != "accessories" or id in ACCESSORIES


func is_unlocked(field: String, id: int) -> bool:
	if not is_known(field, id):
		return false
	var flag: String = LOCKS.get(field, {}).get(id, "")
	return flag == "" or unlocks.has(flag)


static func part_name(field: String, id: int) -> String:
	return Parts.GRID[CATEGORY[field]][id] if is_known(field, id) else ""


## Fighter 1's outfit, which has no locked part.
static func default_parts() -> Dictionary:
	return from_parts(Parts.PRESETS[0])


## Converts the seven-index array of editor_parts.gd to named fields.
static func from_parts(parts: Array) -> Dictionary:
	if not Parts.valid(parts):
		return default_parts()
	var result := {}
	for field in FIELDS:
		result[field] = parts[CATEGORY[field]]
	var eyes: int = parts[Parts.EYES]
	result["mask"] = eyes if eyes in MASKS else 0
	result["accessories"] = eyes if eyes in ACCESSORIES else 0
	return result


## The inverse, for Parts.assemble() and Parts.visual_rig().
static func to_parts(record: Dictionary) -> Array:
	var worn: Dictionary = record.get("parts", {})
	var result: Array = Parts.PRESETS[0].duplicate()
	for field in FIELDS:
		if field != "mask" and field != "accessories":
			result[CATEGORY[field]] = worn.get(field, result[CATEGORY[field]])
	var mask: int = worn.get("mask", 0)
	result[Parts.EYES] = mask if mask != 0 else worn.get("accessories", 0)
	return result


## A new record with a stock costume. Locked parts are kept. save() gates them.
static func preset(index: int) -> Dictionary:
	if index < 0 or index >= Parts.PRESETS.size():
		return {}
	return {"parts": from_parts(Parts.PRESETS[index]), "timestamp": 0}


## Returns {"record": a complete legal record, "issues": what was replaced}.
## Other keys, such as the name and swatches of older files, are not read.
func validate(data: Variant) -> Dictionary:
	var issues := PackedStringArray()
	var source: Dictionary = data if data is Dictionary else {}
	var worn: Variant = source.get("parts")
	if not worn is Dictionary:
		worn = {}
	var fallback := default_parts()
	var parts := {}
	for field in FIELDS:
		var id := _whole(worn.get(field))
		if id < 0 or not is_known(field, id):
			issues.append("unknown:" + field)
			id = fallback[field]
		elif not is_unlocked(field, id):
			issues.append("locked:" + field)
			id = fallback[field]
		parts[field] = id
	if parts["mask"] != 0 and parts["accessories"] != 0:
		issues.append("conflict:accessories")
		parts["accessories"] = 0

	var stamp := _whole(source.get("timestamp"))
	if stamp < 0:
		issues.append("timestamp")
		stamp = 0
	return {"record": {"parts": parts, "timestamp": stamp}, "issues": issues}


func slot_path(index: int) -> String:
	return directory.path_join("slot_%d.json" % index)


func backup_path(index: int) -> String:
	return slot_path(index) + ".bak"


## Returns {"status", "record", "issues"}. Status is "ok", "recovered" (the
## backup was used), "empty", "corrupt" or "invalid" (no such slot). "empty"
## and "corrupt" give a stock costume that is not yet on disk.
func load_slot(index: int) -> Dictionary:
	if not _in_range(index):
		return {"status": "invalid", "record": {}, "issues": PackedStringArray()}
	var found := _stored(index)
	var result := validate(preset(index) if found["data"] == null else found["data"])
	result["status"] = found["status"]
	return result


func list_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in SLOT_COUNT:
		result.append(load_slot(index))
	return result


## Creates or overwrites a slot. Illegal values are replaced, not saved.
## Returns {"error", "record" as written, "issues"}.
func save_slot(index: int, record: Dictionary) -> Dictionary:
	if not _in_range(index):
		return {"error": ERR_PARAMETER_RANGE_ERROR, "record": {}, "issues": PackedStringArray()}
	var stamped := record.duplicate(true)
	stamped["timestamp"] = clock.call()
	var result := validate(stamped)
	result["error"] = _write(index, result["record"])
	return result


## Copies a stock costume into a slot.
func clone_preset(preset_index: int, slot: int) -> Dictionary:
	var stock := preset(preset_index)
	if stock.is_empty():
		return {"error": ERR_PARAMETER_RANGE_ERROR, "record": {}, "issues": PackedStringArray()}
	return save_slot(slot, stock)


## Removes the slot and its backup. An empty slot gives ERR_DOES_NOT_EXIST.
func delete_slot(index: int) -> Error:
	if not _in_range(index):
		return ERR_PARAMETER_RANGE_ERROR
	var target := slot_path(index)
	var found := false
	# The primary goes last, so an interrupted delete cannot revive old data.
	for path: String in [target + ".tmp", backup_path(index) + ".tmp", backup_path(index), target]:
		if not FileAccess.file_exists(path):
			continue
		var error := DirAccess.remove_absolute(path)
		if error != OK:
			return error
		if not path.ends_with(".tmp"):
			found = true
	return OK if found else ERR_DOES_NOT_EXIST


func _in_range(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT


# Reads the primary, then the backup. A good backup repairs a bad primary.
func _stored(index: int) -> Dictionary:
	var main := slot_path(index)
	var backup := backup_path(index)
	var data: Variant = _read(main)
	if data != null:
		return {"status": "ok", "data": data}
	data = _read(backup)
	if data != null:
		# If the repair fails, the backup stays and the next load tries again.
		_replace_file(main, FileAccess.get_file_as_bytes(backup))
		return {"status": "recovered", "data": data}
	var present := FileAccess.file_exists(main) or FileAccess.file_exists(backup)
	return {"status": "corrupt" if present else "empty", "data": null}


# Returns the parsed slot, or null for a missing, truncated or malformed file.
# Nothing here prints an engine error on bad input.
static func _read(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > MAX_BYTES:
		return null
	var bytes := file.get_buffer(file.get_length())
	if not _is_utf8(bytes):
		return null
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return null
	var data: Dictionary = json.data
	if _whole(data.get("version")) != VERSION or not data.get("parts") is Dictionary:
		return null
	return data


func _write(index: int, record: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return error
	var data := record.duplicate(true)
	data["version"] = VERSION
	data["slot"] = index
	var bytes := (JSON.stringify(data, "\t") + "\n").to_utf8_buffer()
	error = _replace_file(slot_path(index), bytes)
	if error != OK:
		return error
	# The save is now durable. If this copy fails, the previous backup remains.
	_replace_file(backup_path(index), bytes)
	return OK


# Writes beside the target, reads it back, then renames over the target.
static func _replace_file(target: String, bytes: PackedByteArray) -> Error:
	var pending := target + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK and FileAccess.get_file_as_bytes(pending) != bytes:
		error = ERR_FILE_CANT_WRITE
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK:
		DirAccess.remove_absolute(pending)
	return error


# A non-negative whole number (JSON gives floats), or -1.
static func _whole(value: Variant) -> int:
	if value is int:
		return value if value >= 0 else -1
	if value is float and value >= 0 and value <= 9007199254740992.0 and value == floorf(value):
		return int(value)
	return -1


# Godot prints errors when it decodes bad UTF-8 or NUL, so check first.
static func _is_utf8(bytes: PackedByteArray) -> bool:
	var i := 0
	while i < bytes.size():
		var lead := bytes[i]
		var extra := 0
		var low := 0x80
		var high := 0xBF
		if lead == 0:
			return false
		elif lead >= 0x80:
			if lead >= 0xC2 and lead <= 0xDF:
				extra = 1
			elif lead >= 0xE0 and lead <= 0xEF:
				extra = 2
				if lead == 0xE0:
					low = 0xA0
				elif lead == 0xED:
					high = 0x9F
			elif lead >= 0xF0 and lead <= 0xF4:
				extra = 3
				if lead == 0xF0:
					low = 0x90
				elif lead == 0xF4:
					high = 0x8F
			else:
				return false
		if i + extra >= bytes.size():
			return false
		for k in range(1, extra + 1):
			var next := bytes[i + k]
			if next < (low if k == 1 else 0x80) or next > (high if k == 1 else 0xBF):
				return false
		i += extra + 1
	return true
