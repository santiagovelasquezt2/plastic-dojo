extends SceneTree
## ./play.sh --headless --fixed-fps 60 --script res://tests/voice_audio_test.gd
## Repeat at 120. Dummy mixes in wall time even with a fixed simulation step.

const Bank := preload("res://scripts/match/voice_bank.gd")
const CUES := [&"hiyah_1", &"hiyah_2", &"chi_yell", &"ko_groan", &"taunt_laugh", &"fish_slap"]
var bank := Bank.new()
var capture := AudioEffectCapture.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[VOICE] FAIL ", label)


func _measure(label: String, seconds: float) -> float:
	capture.clear_buffer()
	var count := ceili(AudioServer.get_mix_rate() * seconds)
	var deadline := Time.get_ticks_msec() + 3000
	while capture.get_frames_available() < count and Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await process_frame
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	print("[VOICE] %s frames=%d peak=%.5f" % [label, frames.size(), peak])
	_check(frames.size() >= count and is_finite(peak) and peak < 0.99, label + " capture")
	return peak


func _check_clip(cue: StringName) -> void:
	var clip := load("res://assets/audio/voice_%s.wav" % cue) as AudioStreamWAV
	_check(clip != null and Bank.CLIPS.get(cue) == clip, "%s loaded" % cue)
	if clip == null:
		return
	_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and not clip.stereo, "%s mono PCM" % cue)
	_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s one shot" % cue)
	var pcm := clip.data
	var peak := 0
	for i in range(0, pcm.size(), 2):
		peak = maxi(peak, absi(pcm.decode_s16(i)))
	_check(peak > 20000 and peak <= 26000, "%s source headroom" % cue)
	_check(pcm.decode_s16(0) == 0 and pcm.decode_s16(pcm.size() - 2) == 0, "%s quiet edges" % cue)
	bank.stop_all()
	_check(bank.play_voice(cue, 0), "%s plays" % cue)
	var level := await _measure(cue, clip.get_length() + 0.10)
	_check(level > 0.05 and level < 0.19, "%s audible within budget" % cue)
	_check(not bank._players.any(func(p): return p.playing), "%s finishes" % cue)


func _check_cooldowns() -> void:
	bank.stop_all()
	_check(not bank.play_voice(&"missing", 0), "unknown cue")
	_check(not bank.play_voice(&"chi_yell", -1) and not bank.play_voice(&"chi_yell", 4), "invalid slots")
	_check(bank.play_voice(&"hiyah_1", 0), "first attack")
	var accepted := 0
	for tick in 30:
		for cue in [&"hiyah_1", &"hiyah_2", &"taunt_laugh"]:
			accepted += int(bank.play_voice(cue, 0))
		await physics_frame
	_check(accepted == 0, "same and adjacent tick spam across cues")
	_check(bank.play_voice(&"hiyah_1", 1), "independent slot")
	for tick in 32:
		await physics_frame
	_check(bank.play_voice(&"hiyah_2", 0), "cooldown expires")
	_check(bank.play_voice(&"ko_groan", 0), "KO interrupts attack")
	_check(not bank.play_voice(&"ko_groan", 0), "duplicate KO blocked")
	_check(bank.play_voice(&"fish_slap", 0) and not bank.play_voice(&"fish_slap", 1), "one shared slap")
	bank.stop_all()


func _check_overlap() -> void:
	bank.set_volume(0.5)
	var half := bank._players[0].volume_linear
	bank.set_volume(1.5)
	var pitches := {}
	var budget := 0.0
	for slot in 4:
		_check(bank.play_voice(&"chi_yell", slot), "simultaneous yell %d" % slot)
		var player := bank._players[slot]
		pitches[player.pitch_scale] = true
		_check(player.playing and player.stream == Bank.CLIPS[&"chi_yell"], "slot %d active" % slot)
	_check(pitches.size() == 4, "four distinct pitches")
	_check(bank.play_voice(&"fish_slap", 0), "prop overlaps four voices")
	for player in bank._players:
		_check(is_equal_approx(player.volume_linear, 2 * half), "volume clamps at full")
		budget += player.volume_linear * 26000.0 / 32768
	_check(budget < 0.88, "aligned peaks leave headroom")
	_check(await _measure("five channels", 0.15) > 0.10, "overlap audible")
	paused = true
	var left := bank._remaining[0]
	await _measure("pause fade", 0.10)
	_check(bank._players.all(func(p): return p.stream_paused), "all pausable")
	_check(not bank.play_voice(&"ko_groan", 0), "no events while paused")
	_check(await _measure("paused", 0.12) < 0.0001, "pause silence")
	_check(bank._remaining[0] == left, "cooldown frozen")
	paused = false
	_check(await _measure("resumed", 0.18) > 0.06, "resume audible")
	bank.set_muted(true)
	_check(not bank.play_voice(&"ko_groan", 0), "mute rejects new voices")
	_check(not bank._players.any(func(p): return p.playing), "mute stops active voices")
	await _measure("mute fade", 0.10)
	_check(await _measure("muted", 0.12) < 0.0001, "mute silence")
	bank.set_muted(false)
	_check(bank.play_voice(&"chi_yell", 0), "restart clears cooldown")
	bank.stop_all()


func _check_match_mix() -> void:
	# Measure the final output with the existing music, impacts and limiter.
	capture = AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, capture)
	var sfx := SFXManager.new()
	sfx.music.set_playing_match(true)
	root.add_child(sfx)
	sfx.music.start()
	sfx._rng.seed = 13
	for slot in 4:
		_check(bank.play_voice(CUES[slot], slot), "match voice %d" % slot)
	_check(bank.play_voice(&"fish_slap", 0), "match fish")
	for sound in ["gong_ko", "slam_boom", "punch", "plastic_clack", "kick"]:
		sfx.play_sfx(sound)
	var peak := await _measure("match with music and impacts", 0.48)
	_check(peak > 0.25 and peak < 0.90, "Master output under full load")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	sfx.stop_all()
	sfx.queue_free()
	bank.stop_all()


func _expect_voice(live: Bank, slot: int, cue: StringName) -> void:
	var player := live._players[slot]
	_check(player.playing and player.stream == Bank.CLIPS[cue], "live %s %s" % [player.name, cue])


func _check_live_match() -> void:
	const DT := 1.0 / 120
	var main: PlasticDojoMain = preload("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.start_game_mode("kiteball", 4)
	main.sfx_manager.music.start()
	var game := main.match_manager
	var live := game.voice_bank
	var a: RagdollFighter = game.fighters[0]
	var b: RagdollFighter = game.fighters[1]
	var c: RagdollFighter = game.fighters[2]
	var d: RagdollFighter = game.fighters[3]
	for fighter in game.fighters:
		fighter.is_ai = false
	AudioServer.add_bus_effect(0, capture)

	var punch := InputIntent.new()
	punch.punch_pressed = true
	a.apply_intent(punch, DT)
	var kick := InputIntent.new()
	kick.kick_pressed = true
	b.apply_intent(kick, DT)
	var charge := InputIntent.new()
	charge.chi_mod_held = true
	c.apply_intent(charge, DT)
	var staff := game.spawn_prop("staff", d._get_right_hand_tip()) as WeaponBase
	d._held_weapon = staff
	staff.on_picked_up(d, d._lower_arm_r)
	d.apply_intent(punch, DT)
	_check(staff.is_thrown and staff.last_thrower == d, "live staff throw")
	_expect_voice(live, 0, &"hiyah_1")
	_expect_voice(live, 1, &"hiyah_2")
	_expect_voice(live, 2, &"chi_yell")
	_expect_voice(live, 3, &"hiyah_2")

	var fish: PartyBall = game.rules.ball
	fish.on_thrown(a, Vector3.DOWN * 10)
	game.rules.previous = Vector3(game.rules.GOAL, 2, 0)
	fish.global_position = Vector3(game.rules.GOAL, 1, 0)
	game.rules.tick(DT)
	_check(a.score == 2, "live fish dunk")
	_expect_voice(live, Bank.FISH, &"fish_slap")
	var peak := await _measure("live match", 0.06)
	_check(peak > 0.05 and peak < 0.90, "live mix audible within limiter ceiling")

	game.set_paused(true)
	var left := live._remaining.duplicate()
	a.sfx_event.emit("firefly_dash", a.get_focus_position())
	await _measure("live pause fade", 0.10)
	_check(live._players.all(func(p): return p.stream_paused), "match pauses voices")
	_check(await _measure("live paused", 0.08) < 0.0001, "live match silent")
	_check(left == live._remaining, "paused match ignores cues and freezes cooldowns")
	game.set_paused(false)
	_check(await _measure("live resumed", 0.10) > 0.03, "match resumes playback")
	_check(live._remaining[2] < left[2] and not live._players[2].stream_paused, "Chi resumes")
	# The goal removes the first fish. Hit P2 with its replacement before it bounces.
	for i in 100:
		if is_instance_valid(game.rules.ball) and not game.rules.ball.is_queued_for_deletion():
			break
		await physics_frame
	fish = game.rules.ball
	_check(live._remaining[Bank.FISH] == 0, "goal slap expired before next throw")
	fish.global_position = b._torso.global_position + Vector3.LEFT
	fish.on_thrown(a, Vector3.RIGHT * 17.5)
	for i in 12:
		await physics_frame
	_expect_voice(live, Bank.FISH, &"fish_slap")
	_check(live._remaining[Bank.FISH] > 0, "re-served fish hits fighter")
	b._invuln_timer = 0
	b.receive_hit(100, Vector3.ZERO, a, true)
	_expect_voice(live, 1, &"ko_groan")
	game.time_remaining = DT * 0.5
	await physics_frame
	await physics_frame
	_check(game.state == MatchManager.MatchState.FINISHED, "match clock expired")
	_expect_voice(live, 0, &"taunt_laugh")

	game.restart_match()
	_check(not live._players.any(func(p): return p.playing), "rematch clears voices")
	_check(live.play_voice(&"chi_yell", 1), "voice starts before SFX mute")
	main.sfx_manager.set_muted(true)
	_check(not live._players.any(func(p): return p.playing), "SFX mute stops active voices")
	_check(not live.play_voice(&"chi_yell", 1), "SFX mute blocks new voices")
	main.sfx_manager.set_muted(false)
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for i in 3:
		await physics_frame
	_expect_voice(live, 0, &"taunt_laugh")
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()

	main.start_game_mode("ricochet", 4, true)
	for fighter in game.fighters:
		fighter.is_ai = false
	a = game.fighters[0]
	b = game.fighters[1]
	b._invuln_timer = 0
	var ball: PartyBall = game.rules.ball
	ball.global_position = b._torso.global_position + Vector3.LEFT
	ball.on_thrown(a, Vector3.RIGHT * 17.5)
	for i in 12:
		await physics_frame
	_check(a.score == 1 and not b.is_alive, "live dodgeball KO")
	_expect_voice(live, Bank.FISH, &"fish_slap")
	_expect_voice(live, 1, &"ko_groan")
	game._finish_match()
	_expect_voice(live, 0, &"taunt_laugh")
	_expect_voice(live, 2, &"taunt_laugh")
	_check(not live._players[3].playing, "losing team does not celebrate")
	main.show_title_screen()
	_check(not live._players.any(func(p): return p.playing), "menu clears voices")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	main.queue_free()
	await process_frame


func _run() -> void:
	var manager := MatchManager.new()
	var owned_bank := manager.voice_bank
	manager.free()
	_check(not is_instance_valid(owned_bank), "off-tree manager frees its voice bank")
	root.add_child(bank)
	capture.buffer_length = 2.0
	# Capture before the Master limiter so it cannot hide excessive voice gain.
	AudioServer.add_bus_effect(0, capture, 0)
	for cue in CUES:
		await _check_clip(cue)
	await _check_cooldowns()
	await _check_overlap()
	AudioServer.remove_bus_effect(0, 0)
	await _check_match_mix()
	bank.queue_free()
	await process_frame
	await _check_live_match()
	OS.delay_msec(120)
	print("[VOICE] checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
