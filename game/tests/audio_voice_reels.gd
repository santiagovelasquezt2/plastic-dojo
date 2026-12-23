extends SceneTree
## Cue-only timing log for research/audio/voice_compare.py. No WAV input.
## Let VoiceBank choose takes, priorities, pitch and the actual dispatch tick.

const Bank := preload("res://scripts/audio/voice_bank.gd")
var starts := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var file := ProjectSettings.globalize_path("res://") + "../research/audio/events_voice_ui.json"
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(file))
	var reels := {
		"intro": ["4RphqKqOZOE", 4000, 8900,
			["intro.burble", "intro.trill", "intro.chatter", "round.go"]],
		"finish": ["sD5j8GSyq4k", 228250, 3850,
			["round.ko", "round.finish_cheer", "round.winner_hit"]],
		"menu": ["cOZJkHw1MEw", 33250, 5700,
			["menu.cursor", "menu.accept", "menu.fighter_cycle"]],
	}
	reels["calls"] = reels["finish"]
	for name in reels:
		var plan: Array = reels[name]
		var bank := Bank.new()
		root.add_child(bank)
		bank.set_physics_process(false)
		bank.event_started.connect(_log.bind(bank))
		var queue := []
		for event in catalog:
			if event.id not in plan[3]:
				continue
			for example in event.examples:
				if example.video != plan[0]:
					continue
				var stamp: PackedStringArray = example.time.split(":")
				var at := int(stamp[0])*60000 + roundi(float(stamp[1])*1000) - int(plan[1])
				if at >= 0 and at < plan[2]:
					queue.append([at, event.id])
					if event.id == "round.go":
						# Audition the requested optional MC against the gong.
						queue.append([at - 780, "call.round"])
						queue.append([at, "call.fight"])
					elif name == "calls":
						# Same timing as ArenaVoices after a final KO. The
						# captured cheer is 100 ms after the finish signal.
						if event.id == "round.ko":
							queue.append([at + 45, "call.ko"])
						elif event.id == "round.finish_cheer":
							queue.append([at + 940, "call.finish"])
							queue.append([at + 1790, "call.winner"])
		queue.sort_custom(func(a, b): return a[0] < b[0])
		starts = []
		while bank._clock < plan[2]:
			while queue and queue.front()[0] <= bank._clock:
				var cue: Array = queue.pop_front()
				bank.play_event(cue[1], {delay_ms = 0})
			bank._physics_process(1.0/120)
		print("REEL ", JSON.stringify({name = name, video = plan[0], start_ms = plan[1],
				length = plan[2], events = starts}))
		bank.free()
	quit()


func _log(id: StringName, ticket: int, take: int, bank: Bank) -> void:
	var player: AudioStreamPlayer = bank._active[ticket].player
	starts.append([roundi(bank._clock), id, take, player.pitch_scale, player.volume_db - bank.volume_db])
