extends SceneTree
## Export playback decisions for the offline comparisons. Input is event
## metadata only. Keep both the schedule and reference media outside res://.
const Bank := preload("res://scripts/audio/audio_bank.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var jobs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results := {}
	var bank := Bank.new()
	root.add_child(bank)
	for job in jobs:
		bank.stop_all()
		results[job] = []
		var clock := 0.0
		for cue in jobs[job]:
			var t := maxf(clock, cue.time_ms - 200)
			bank._physics_process((t - clock) / 1000)
			clock = t
			var ctx := {delay_ms = cue.time_ms - clock}
			if cue.has("step"):
				ctx.step = cue.step
			if cue.has("offset_ms"):
				ctx.offset_ms = cue.offset_ms
			if cue.id in ["kick_body", "kick_launch", "wall_slam", "ko_hit"]:
				var until_hit := float(ctx.delay_ms) + float(ctx.get("offset_ms", 0))
				var lead := 0
				match cue.id:
					"wall_slam":
						lead = bank.play_throw_air({}, until_hit)
					"ko_hit":
						lead = bank.play_heavy_swing({}, until_hit)
					_:
						lead = bank.play_kick_swing({}, until_hit)
				if not lead:
					push_error("Missing scheduled wind-up for " + cue.id)
					quit(1)
					return
				results[job].append(_entry(bank, clock))
			if not bank.play_event(cue.id, ctx):
				push_error("Missing scheduled take for " + cue.id)
				quit(1)
				return
			results[job].append(_entry(bank, clock))
	var output := FileAccess.open(args[1], FileAccess.WRITE)
	output.store_string(JSON.stringify(results, "  "))
	output.close()
	bank.free()
	print("[SCHEDULE] PASS ", results.size())
	quit()


func _entry(bank: Bank, clock: float) -> Dictionary:
	var slot: Bank.Slot = bank._voices.back()
	return {id = slot.event, at = clock + slot.due - bank._clock,
			file = Bank.manifest[slot.event].files[slot.take], rate = slot.pitch_scale,
			gain_db = slot.volume_db, loop = slot.stream.loop_begin}
