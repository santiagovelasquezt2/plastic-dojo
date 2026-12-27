extends RefCounted
## Best scores, fists and statistics per Challenges row. Keep the file small and
## tolerant: anything malformed falls back to an empty row, never to an error.

const SAVE_PATH := "user://challenges.cfg"
const ROWS := 9
const VERSION := 1
const MAX_BYTES := 65536


## Headless runs must not read or replace the local player's records. Tests
## that cover saving pass their own path.
static func resolve(path: String) -> String:
	return "" if DisplayServer.get_name() == "headless" and path == SAVE_PATH else path


static func read(path: String) -> Dictionary:
	var data := {records = {}, awards = {}, statistics = {}}
	path = resolve(path)
	if path.is_empty() or not FileAccess.file_exists(path):
		return data
	var probe := FileAccess.open(path, FileAccess.READ)
	if not probe or probe.get_length() > MAX_BYTES:
		push_warning("Challenge records could not be read. Starting with an empty list.")
		return data
	probe.close()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		push_warning("Challenge records could not be read. Starting with an empty list.")
		return data
	for row in ROWS:
		var section := "row_%d" % row
		var points: Variant = file.get_value(section, "record", 0)
		var tier: Variant = file.get_value(section, "medal", 0)
		var rows: Variant = file.get_value(section, "statistics", {})
		if points is int and points > 0:
			data.records[row] = points
		if tier is int and tier > 0:
			data.awards[row] = clampi(tier, 0, 4)
		if rows is Dictionary and not rows.is_empty():
			data.statistics[row] = rows
	return data


## Write beside the old file and swap, so a crash cannot lose earlier medals.
static func write(path: String, records: Dictionary, awards: Dictionary, statistics: Dictionary) -> Error:
	path = resolve(path)
	if path.is_empty():
		return OK
	var file := ConfigFile.new()
	file.set_value("save", "version", VERSION)
	for row in ROWS:
		var section := "row_%d" % row
		file.set_value(section, "record", int(records.get(row, 0)))
		file.set_value(section, "medal", int(awards.get(row, 0)))
		file.set_value(section, "statistics", statistics.get(row, {}))
	var target := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var pending := target + ".tmp"
	var error := file.save(pending)
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	if error != OK:
		push_warning("Challenge records could not be saved: %s" % error_string(error))
	return error


static func unlocked(row: int, awards: Dictionary) -> bool:
	return row == 0 or int(awards.get(row - 1, 0)) > 0
