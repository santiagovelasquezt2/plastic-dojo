extends "res://tests/audio_music_test.gd"
## Check off-game OGG candidates before the per-cue listening gate.
## Pass the absolute candidate folder after --, then optional cue names.


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass the candidate folder after --")
		quit(1)
		return
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "music_manifest.json"))
	var bytes := 0
	var checked := 0
	for row in manifest.cues:
		var cue := String(row.cue)
		if args.size() > 1 and not cue in args.slice(1):
			continue
		var path := args[0].path_join(cue + ".ogg")
		var file := FileAccess.open(path, FileAccess.READ)
		_check(file != null and file.get_length() < 6000000, path + " byte budget")
		if not file:
			continue
		bytes += file.get_length()
		var candidate := AudioStreamOggVorbis.load_from_file(path)
		_check(candidate != null, path + " decode")
		if not candidate:
			continue
		candidate.loop = true
		var frames := int(row.frames)
		_check(candidate.packet_sequence.sampling_rate == 44100, cue + " sample rate")
		_check(absf(candidate.get_length()*44100 - frames) <= 1.0, cue + " duration")
		var values := _meter(candidate, frames)
		_check(values.x > 0.05 and values.x < 0.99, cue + " peak")
		_check(values.y >= -23 and values.y <= -12, cue + " LUFS")
		print("[AUDITION] %s  %d frames  %.4f peak  %.2f LUFS" % [cue, frames, values.x, values.y])
		checked += 1
	var expected := CUES.size() if args.size() == 1 else args.size()-1
	_check(bytes < 25000000 and checked == expected, "requested candidate set")
	if not failed:
		print("[AUDITION] %d loops, %d bytes, decoded level and seam PASS" % [checked, bytes])
	quit(1 if failed else 0)
