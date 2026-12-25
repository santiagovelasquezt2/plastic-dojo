extends SceneTree

const Bank := preload("res://scripts/audio/voice_bank.gd")
const MATCH := preload("res://scenes/matches/glade_match.tscn")

var failed := false
var checks := 0
var events := []
var ducks := []
var hz := 120


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		printerr("[AUDIO_VOICE] FAIL ", what)
		failed = true


func _new_bank() -> Bank:
	var bank := Bank.new()
	root.add_child(bank)
	bank.set_physics_process(false)
	return bank


func _run() -> void:
	var bank := _new_bank()
	_assets(bank)
	_rotation(bank)
	_limits(bank)
	_loops(bank)
	bank.free()
	for rate in [60, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		_awards()
		events.clear()
		_arena()
		_crowd()
	_menus_and_solo()
	if failed:
		quit(1)
	else:
		print("[AUDIO_VOICE] 60 + 120 Hz, %d checks PASS" % checks)
		quit()


func _assets(bank: Bank) -> void:
	var file := ProjectSettings.globalize_path("res://") + "../research/audio/events_voice_ui.json"
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(file))
	_check(catalog is Array and catalog.size() == 110, "study count")
	for entry in catalog:
		_check(bank.manifest.has(entry.id), entry.id)
	var unique := {}
	for key in bank.manifest:
		var entry: Dictionary = bank.manifest[key]
		var stage_bed: bool = String(key).begins_with("bed.") and key not in ["bed.chirps", "bed.shared_trill"]
		_check(entry.loop == (stage_bed or key == "effort.hum"), key + " loop policy")
		_check(entry.id == key and entry.takes > 0 and entry.files.size() == entry.takes, key)
		for i in int(entry.takes):
			var clip := bank.stream_for(key, i)
			_check(clip != null and clip.get_length() > .04, key + " stream")
			_check(entry.lufs[i] > -75 and entry.lufs[i] < 0, key + " LUFS")
			if not clip or unique.has(clip):
				continue
			unique[clip] = true
			var peak := 0.0
			var expected_frames := int(entry.frames[i])
			_check(absf(44100 * clip.get_length() - expected_frames) < 2, key + " duration")
			if clip is AudioStreamWAV:
				_check(clip.mix_rate == 44100 and not clip.stereo and
						clip.format == AudioStreamWAV.FORMAT_16_BITS, key + " format")
				var data: PackedByteArray = clip.data
				for j in range(0, data.size(), 2):
					peak = maxf(peak, absi(data.decode_s16(j)) / 32768.0)
				if entry.loop:
					_check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and
							clip.loop_begin == 7938 and clip.loop_end * 2 == data.size(), "hum range")
					_check(absi(data.decode_s16((clip.loop_end-1)*2) -
							data.decode_s16(clip.loop_begin*2)) < 1024, "hum seam")
				else:
					_check(data.decode_s16(0) == 0 and data.decode_s16(data.size()-2) == 0,
							key + " PCM edges")
			elif clip is AudioStreamOggVorbis and not entry.loop:
				# The longer one-shots use mono Vorbis. Decode to completion
				# and verify the channel count, sample rate and stop point.
				_check(not clip.loop and entry.files[i].ends_with(".ogg"), key + " one-shot")
				_check(clip.packet_sequence.sampling_rate == 44100 and expected_frames > 22491,
						key + " Vorbis format")
				var decoder := clip.instantiate_playback()
				decoder.start()
				var mono := true
				var actual := 0
				var expected := roundi(clip.get_length() * AudioServer.get_mix_rate())
				for block in ceili((expected + 2048) / 1024.0):
					var mix := decoder.mix_audio(1, 1024)
					actual += mix.size()
					for sample in mix:
						mono = mono and is_equal_approx(sample.x, sample.y)
						peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
					if not decoder.is_playing():
						break
				_check(mono and not decoder.is_playing() and absi(actual-expected) < 2048,
						key + " mono Vorbis end")
				decoder.stop()
			else:
				_check(clip is AudioStreamOggVorbis and clip.loop, key + " Vorbis loop")
				var decoder := clip.instantiate_playback()
				decoder.start()
				for block in ceili((clip.get_length() + .1) * AudioServer.get_mix_rate() / 1024):
					var mix := decoder.mix_audio(1, 1024)
					for sample in mix:
						peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
				_check(decoder.is_playing(), key + " wrapped")
				decoder.stop()
			_check(peak > .001 and peak < .999, key + " silence/clipping")
	_check(bank.stream_for("promo.credit").get_length() > 3.3, "long phrase joined")
	# The studies found no spoken match call or medal name in reference play (audit C1).
	_check(not bank.manifest.keys().any(func(key): return String(key).begins_with("call.")),
			"no spoken call in the bank")
	_check(bank.stream_for("missing") == null and bank.play_event("missing") == 0, "unknown")
	_check(bank.stream_for("voice.ouch", -1) == null, "invalid take")
	_check(bank.play_event(null) == 0 and bank.play_event("round.go", null) == 0, "null-safe")
	_check(bank.play_event("menu.cursor", {owner = 32}) == 0, "invalid owner")
	var ticket := bank.play_event("voice.ready_roar", {colour = "green", delay_ms = 0})
	_check(is_equal_approx(bank._active[ticket].player.pitch_scale, 1.11), "colour pitch")
	var index := AudioServer.get_bus_index(Bank.ROOM_BUS)
	_check(index > 0 and bank._active[ticket].player.bus == Bank.ROOM_BUS, "one-shot room")
	if index > 0:
		_check(AudioServer.get_bus_effect_count(index) == 1, "one shared side return")
		var delay := AudioServer.get_bus_effect(index, 0) as AudioEffectDelay
		_check(delay != null and not delay.feedback_active and delay.dry == 1.0, "direct path")
		_check(delay != null and delay.tap1_active and delay.tap2_active and
				delay.tap1_pan < 0 and delay.tap2_pan > 0 and
				delay.tap1_delay_ms < delay.tap2_delay_ms and delay.tap2_delay_ms < 20 and
				maxf(delay.tap1_level_db, delay.tap2_level_db) <= -22, "quiet stereo reflections")
	bank.stop_all()
	print("[AUDIO_VOICE] ", bank.manifest.size(), " entries, ", unique.size(), " unique takes")


func _rotation(bank: Bank) -> void:
	var second := _new_bank()
	var seen := {}
	var last := -1
	for i in 32:
		var options := {fighter = 1, delay_ms = 0}
		var ticket := bank.play_event(&"voice.ouch", options)
		second.play_event(&"voice.ouch", options)
		var take: int = bank._last["voice.ouch"]
		_check(ticket > 0 and take != last, "immediate repeat")
		_check(take == second._last["voice.ouch"], "seeded sequence")
		_check(is_equal_approx(bank._active[ticket].player.pitch_scale, .89), "fighter pitch")
		_check(bank.play_event(&"voice.ouch", options) == 0, "retrigger")
		seen[take] = true
		last = take
		bank._physics_process(.25)
		second._physics_process(.25)
	_check(seen.size() == 3, "take coverage")
	second.free()
	bank.stop_all()


func _awards() -> void:
	var bank := _new_bank()
	var seen := {}
	var started := []
	bank.event_started.connect(func(key, ticket, _take):
		started.append(String(key))
		seen[bank._active[ticket].player.stream] = true)
	bank.award(0)
	bank.award(5)
	_check(started.is_empty(), "only medal tiers trigger an award")
	for tier in range(1, 5):
		bank.award(tier)
		bank.award(tier)
		for tick in roundi(.2 * hz):
			bank._physics_process(1.0 / hz)
	bank.play_event(&"reward.all_challenges")
	_check(started == ["reward.bronze", "reward.silver", "reward.gold", "reward.plastic",
			"reward.all_challenges"], "independent reward triggers and per-tier retrigger gate")
	_check(seen.size() == 5, "each reward uses its own decoded stream")
	for tick in 2 * hz:
		bank._physics_process(1.0 / hz)
	_check(bank._active.is_empty(), "reward tails release the sting slots")
	bank.free()


func _limits(bank: Bank) -> void:
	bank.duck_requested.connect(func(db, attack, release): ducks.append([db, attack, release]))
	# A full group refuses a lower priority and gives its oldest slot to a
	# higher one. The three sting slots show it. Reference has no spoken MC
	# (audit C1), so no one-voice announcer group is left to show it.
	var first := bank.play_event(&"round.go", {priority = 3, delay_ms = 0})
	bank.play_event(&"round.ko", {priority = 3, delay_ms = 0})
	bank.play_event(&"round.winner_roll", {priority = 3, delay_ms = 0})
	_check(bank._active.size() == 3, "sting cap filled")
	_check(bank.play_event(&"reward.bronze", {delay_ms = 0}) == 0, "lower priority")
	var second := bank.play_event(&"round.winner_hit", {priority = 4, delay_ms = 0})
	_check(second > first and bank._active.size() == 3 and bank._active.has(second)
			and not bank._active.has(first), "sting steal")
	_check(ducks.size() == 1 and ducks[0] == [2.0, .01, .18], "duck shape")
	bank.stop_all()
	for i in 5:
		bank.play_event(&"voice.oof", {fighter = i, delay_ms = 0})
	_check(bank._active.size() == 4, "character cap")
	var last := bank.play_event(&"voice.fall", {fighter = 2, delay_ms = 0, priority = 5})
	_check(bank._active.has(last) and bank._active.size() == 4, "character steal")
	_check(bank.play_event(&"voice.yeah", {fighter = 2, delay_ms = 0}) == 0, "KO protected")
	bank.stop_all()
	var ticket := bank.play_event(&"voice.ouch")
	bank._physics_process(.032)
	_check(not bank._active.has(ticket), "before hurt offset")
	bank._physics_process(.002)
	_check(bank._active.has(ticket), "after hurt offset")
	var host := Node.new()
	root.add_child(host)
	bank.play_event(&"round.winner_hit", {delay_ms = 200, owner = host})
	host.free()
	bank._physics_process(.25)
	_check(bank._active.size() == 1 and bank._pending.is_empty(), "stale callback")
	bank.stop_all()


func _loops(bank: Bank) -> void:
	var hum := bank.play_event(&"effort.hum")
	_check(bank._active[hum].player.bus == bank.bus, "hum bypasses one-shot room")
	bank._physics_process(5)
	_check(bank._active.has(hum), "sustained meditation")
	bank.stop(hum)
	bank._physics_process(.085)
	_check(bank._active.is_empty(), "meditation release")
	var size_before := bank._players.size()
	for i in 10:
		bank.start_ambience("WhaleRestaurant")
		_check(bank._beds[bank._stage].player.bus == bank.bus, "stereo bed bypasses room")
		bank._physics_process(.6)
		bank.start_ambience("Whale Restaurant")
		_check(bank._beds.size() == 1, "restart")
		bank.start_ambience("NinjaHideout")
		bank._physics_process(.275)
		_check(bank._beds.size() == 2, "crossfade")
		for bed in bank._beds.values():
			_check(absf(bed.level - .5) < .001, "mid fade")
		bank._physics_process(.30)
		_check(bank._beds.size() == 1, "retire previous bed")
		bank.stop_ambience()
		bank._physics_process(.6)
		_check(bank._beds.is_empty(), "retire final bed")
	_check(bank._players.size() <= maxi(2, size_before), "bounded pool")
	for player in bank._players:
		_check(not player.playing and player.stream == null, "no assigned player")


func _arena() -> void:
	var bank := root.get_node("Voices") as Bank
	bank.stop_all()
	var logger := func(key, _ticket, _take): events.append([key, bank._clock])
	bank.event_started.connect(logger)
	var scene := MATCH.instantiate()
	scene.bot_enabled = true
	root.add_child(scene)
	_check(bank._stage == "bed.glade", "stage binding")
	scene.hud.controller._take_over(1)
	for i in ceili(hz * .5):
		bank._physics_process(1.0/hz)
	scene.hud.controller._take_over(1) # Already human, even after the cue cooldown.
	var victim = scene.fighters[1]
	victim.impact.emit(false)
	for i in hz:
		bank._physics_process(1.0/hz)
	victim.impact.emit(true)
	victim.combat_cue.emit(&"ko", Vector3.ZERO)
	# One KO is one round sting plus the victim's cry. The SFX bank adds no
	# second KO layer (audit B9: cOZJkHw1MEw 3:14.7, 4RphqKqOZOE 0:36.1).
	var sfx: AudioBank = scene.vfx.audio
	_check(sfx._voices.is_empty(), "KO adds no SFX layer")
	scene.mode.round_ended.emit(1)
	for i in 3*hz:
		bank._physics_process(1.0/hz)
	var when := {}
	for event in events:
		_check(not when.has(event[0]), "duplicate " + event[0])
		when[event[0]] = event[1]
	for key in ["round.go", "menu.ready", "voice.ready_roar", "voice.ouch", "voice.fall",
			"round.ko", "round.finish_cheer", "round.winner_hit", "voice.yeah"]:
		_check(when.has(key), "match " + key)
	_check(absf(when.get("round.winner_hit", 0) - when.get("round.finish_cheer", 0) - 1400)
			< 1000.0/hz + .01, "finish spacing")
	# Reference matches have no spoken Round, Fight, KO, Finish or Winner call
	# (audit C1: cOZJkHw1MEw 1:11.8 gong only, 3:14.7 KO, 4:15.9 to 4:17.3 end).
	for key in when:
		_check(not String(key).begins_with("call.") and bank.manifest[key].group != "announcer",
				"no spoken match call " + key)
	bank.event_started.disconnect(logger)
	scene.free()
	bank._physics_process(.65)
	_check(bank._beds.is_empty() and bank._active.is_empty(), "match cleanup")


## Audit B10. The crowd answers a Chi Slam (tutorial Slam: rACwTMDssIE hit
## 3:13.28, cheer 3:13.59; hit 3:15.88, cheer 3:16.11). A launch or a sweep
## without a Slam gets none: the study has 6 probable cheers in about 5.5 h
## of video, and a cheer on each launch gave 16 in one 22 s match.
func _crowd() -> void:
	var bank := root.get_node("Voices") as Bank
	bank.stop_all()
	var cheers := []
	var logger := func(key, _ticket, _take):
		if key == &"crowd.big_hit":
			cheers.append(bank._clock)
	bank.event_started.connect(logger)
	var scene := MATCH.instantiate()
	scene.bot_enabled = true
	scene.player_count = 4
	root.add_child(scene)
	var attacker: ActiveRagdollFighter = scene.fighters[0]
	for fighter in scene.fighters:
		fighter.spawn_shield = 0.0
	# A busy exchange: 12 launches and sweeps in 6 s on three victims.
	for n in 12:
		attacker.action = [&"heavy_kick", &"heavy_punch", &"kick", &"throw"][n % 4]
		var tier: int = [ActiveRagdollFighter.HitTier.LAUNCH, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN][n % 2]
		var landed: bool = scene.fighters[1 + n % 3].receive_hit(attacker, 4, Vector3(2, 9, 0), false, false, tier)
		_check(landed, "launch %d landed" % n)
		for i in hz / 2:
			bank._physics_process(1.0 / hz)
	_check(cheers.is_empty(), "no crowd cheer for launches and sweeps")
	# One Chi Slam wave reaches all three on the same tick, as Fighter._wave() does.
	attacker.action = &"slam"
	attacker._charges = 2
	var at := bank._clock
	for i in range(1, 4):
		attacker._hit.append(scene.fighters[i])
		var landed: bool = scene.fighters[i].receive_hit(attacker, 10 * attacker._charges,
				Vector3(2, 5, 0) * ActiveRagdollFighter.H, true, false,
				ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
		_check(landed, "Slam wave landed on seat %d" % i)
	for i in hz:
		bank._physics_process(1.0 / hz)
	_check(cheers.size() == 1, "one crowd cheer for one Chi Slam")
	_check(cheers.size() == 1 and absf(cheers[0] - at - 270) < 1000.0 / hz + .01,
			"cheer 0.27 s after the Slam hit")
	# The Slam is over. The next launch is quiet again.
	attacker.action = &"kick"
	attacker._hit.clear()
	scene.fighters[1].receive_hit(attacker, 4, Vector3(2, 9, 0), false, false,
			ActiveRagdollFighter.HitTier.LAUNCH)
	for i in hz:
		bank._physics_process(1.0 / hz)
	_check(cheers.size() == 1, "no cheer after the Slam ends")
	bank.event_started.disconnect(logger)
	scene.free()
	bank._physics_process(.65)
	bank.stop_all()


func _menus_and_solo() -> void:
	var bank := root.get_node("Voices") as Bank
	bank.stop_all()
	var played := []
	var logger := func(key, _ticket, _take): played.append(String(key))
	bank.event_started.connect(logger)
	var menu: Node = load("res://scenes/ui/mode_level_select.tscn").instantiate()
	root.add_child(menu)
	menu.move_cursor(1)
	bank._physics_process(.1)
	menu.accept()
	bank._physics_process(.1)
	menu.back()
	menu.free()
	_check(played == ["menu.arena", "menu.accept", "menu.back"], "navigation and accept")
	var editor: Node = load("res://scenes/ui/character_editor.tscn").instantiate()
	root.add_child(editor)
	editor.equip(editor.cursor)
	_check(played.count("editor.apply") == 1, "editor apply")
	editor.free()
	var solo: Node = load("res://scenes/challenges/solo_challenges.tscn").instantiate()
	root.add_child(solo)
	solo.start_challenge(solo.Mode.SHARPSHOOTER)
	bank._physics_process(.14)
	_check(bank._stage == "bed.staring_forest", "solo stage")
	_check(played.has("challenge.release") and not played.has("round.go"), "solo opening")
	var sfx: AudioBank = solo.arena.vfx.audio
	for step in [1, 4]:
		sfx.stop_all()
		solo.combo = step - 1
		solo._shot = Node3D.new()
		solo.arena.add_child(solo._shot)
		solo._shot.global_position = solo.targets.discs.front().global_position
		solo._velocity = Vector3.RIGHT
		solo._sharpshooter(1.0 / hz)
		var hits := sfx._voices.filter(func(slot): return slot.token > 0)
		_check(hits.map(func(slot): return slot.event) == [&"star_hit", &"combo_ping"]
				and hits.back().take == step - 1, "target hit and one score step")
		_check(not played.has("score.target") and played.count("crowd.target") == int(step == 4),
				"fourth target cheer without a second ping")
	solo.arena._pause.pause()
	bank._physics_process(.1)
	solo.arena._pause.resume()
	bank._physics_process(.1)
	_check(played.has("pause.open") and played.has("pause.resume"), "pause cues")
	solo._award(5000)
	solo._award(200)
	solo._end()
	bank._physics_process(.3)
	_check(played.count("reward.bronze") == 1, "one threshold")
	_check(not played.any(func(key): return key.begins_with("call.")), "no spoken medal name")
	_check(played.has("results.rattle") and played.has("results.bronze"), "result accents")
	solo.start_challenge(solo.Mode.TUTORIAL)
	solo.tutorial.bao.impact.emit(false)
	bank._physics_process(.18)
	_check(bank._stage == "bed.glade" and played.has("bao.oh"), "tutorial and Bao")
	# The tutorial Slam on Master Bao is where reference shows the crowd cheer
	# (rACwTMDssIE 3:13.28 hit, 3:13.59 cheer).
	_check(not played.has("crowd.big_hit"), "no cheer for an ordinary hit on Bao")
	var student: ActiveRagdollFighter = solo.tutorial.player
	student.action = &"slam"
	student._hit.append(solo.tutorial.bao)
	solo.tutorial.bao.impact.emit(false)
	bank._physics_process(.3)
	_check(played.has("bao.slam") and played.count("crowd.big_hit") == 1,
			"tutorial Slam: Bao's cry and one crowd cheer")
	student.action = &""
	student._hit.clear()
	solo.free()
	bank.event_started.disconnect(logger)
	bank._physics_process(2)
	_check(bank._beds.is_empty() and bank._active.is_empty(), "solo cleanup")
