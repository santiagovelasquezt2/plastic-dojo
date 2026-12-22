extends SceneTree
## The Dummy driver mixes in wall time even when simulation frames are fixed.

const NEW_SFX_CUES: Array[String] = [
	"fish_flop",
	"basket_score",
	"ball_boing",
	"unlock_chime",
]


func _initialize() -> void:
	_run.call_deferred()


func _validate_wav_pcm(cue_name: String) -> Dictionary:
	var path := SFXManager.AUDIO_DIR + cue_name + ".wav"
	var result := {
		"ok": false,
		"samples": 0,
		"peak": 0.0,
		"rms": 0.0,
		"reason": "",
	}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44:
		result["reason"] = "file missing or truncated"
		return result
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		result["reason"] = "invalid RIFF/WAVE header"
		return result
	var offset := 12
	var data_offset := -1
	var data_size := 0
	while offset + 8 <= bytes.size():
		var chunk_id := bytes.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size := bytes.decode_u32(offset + 4)
		offset += 8
		if chunk_id == "data":
			data_offset = offset
			data_size = mini(chunk_size, bytes.size() - offset)
			break
		offset += chunk_size + (chunk_size & 1)
	if data_offset < 0 or data_size < 2:
		result["reason"] = "empty PCM data chunk"
		return result
	var sample_count := data_size / 2
	var peak := 0.0
	var energy := 0.0
	for i in range(sample_count):
		var s := float(bytes.decode_s16(data_offset + i * 2)) / 32768.0
		if not is_finite(s):
			result["reason"] = "non-finite PCM sample"
			return result
		peak = maxf(peak, absf(s))
		energy += s * s
	var rms := sqrt(energy / float(sample_count))
	result["samples"] = sample_count
	result["peak"] = peak
	result["rms"] = rms
	var valid := sample_count > 0 and is_finite(peak) and is_finite(rms) and peak >= 0.20 and peak <= 0.98 and rms >= 0.02 and rms <= 0.65
	result["ok"] = valid
	if not valid:
		result["reason"] = "out-of-range stats (samples=%d peak=%.4f rms=%.4f)" % [sample_count, peak, rms]
	return result


func _wait_for_mix(capture: AudioEffectCapture, seconds: float) -> bool:
	var count := ceili(AudioServer.get_mix_rate() * seconds)
	var deadline := Time.get_ticks_msec() + 3000
	while capture.get_frames_available() < count:
		if Time.get_ticks_msec() >= deadline:
			printerr("[MIX] FAIL timed out waiting for ", count, " audio frames")
			return false
		OS.delay_msec(5)
		await process_frame
	return true


func _measure_cue_mix(capture: AudioEffectCapture, duration: float) -> Dictionary:
	capture.clear_buffer()
	var mixed := await _wait_for_mix(capture, duration)
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var energy := 0.0
	var finite_ok := true
	for frame in frames:
		if not is_finite(frame.x) or not is_finite(frame.y):
			finite_ok = false
			break
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		energy += frame.length_squared() * 0.5
	var rms := sqrt(energy / float(maxi(1, frames.size())))
	var ok := mixed and frames.size() > 0 and finite_ok and is_finite(rms) and peak > 0.015 and peak <= 0.98 and rms > 0.002 and rms <= 0.65
	return {
		"ok": ok,
		"frames": frames.size(),
		"peak": peak,
		"rms": rms,
		"finite": finite_ok,
	}


func _run() -> void:
	var sfx := SFXManager.new()
	root.add_child(sfx)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, capture)
	var missing := sfx._streams.size() != SFXManager.SFX_NAMES.size()
	sfx._rng.seed = 13
	for i in 4:
		for sound in ["gong_ko", "slam_boom", "punch", "plastic_clack"]:
			sfx.play_sfx(sound)
	var voices := sfx._players.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size()
	# Other fighters strike on nearby ticks, after the duplicate filter.
	var pitches := {}
	for i in 8:
		await physics_frame
		sfx.play_sfx("kick")
		sfx.play_sfx("punch")
		for p in sfx._players:
			if p.playing and p.stream == sfx._streams.get("kick"):
				pitches[p.pitch_scale] = true
	var mixed := await _wait_for_mix(capture, 0.45)
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var mix_finite := true
	for frame in frames:
		if not is_finite(frame.x) or not is_finite(frame.y):
			mix_finite = false
			break
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))

	# Validate organic pitch + volume jitter on rapid plastic_clack hits.
	sfx.stop_all()
	var clack_pitches := {}
	var clack_vols := {}
	var prev_clack_pitch := -1.0
	var clack_non_robotic := true
	for i in 6:
		await physics_frame
		sfx.play_sfx("plastic_clack")
		var last_player := sfx._players[(sfx._next_player_idx + SFXManager.POOL_SIZE - 1) % SFXManager.POOL_SIZE]
		clack_pitches[snappedf(last_player.pitch_scale, 0.0001)] = true
		clack_vols[snappedf(last_player.volume_db, 0.0001)] = true
		if prev_clack_pitch > 0.0 and absf(last_player.pitch_scale - prev_clack_pitch) < 0.02:
			clack_non_robotic = false
		prev_clack_pitch = last_player.pitch_scale
	var jitter_ok := clack_non_robotic and clack_pitches.size() >= 3 and clack_vols.size() >= 3

	# Validate PCM WAV integrity across the entire SFX bank (including all new cues).
	var wavs_ok := true
	for cue in SFXManager.SFX_NAMES:
		var pcm := _validate_wav_pcm(cue)
		if not bool(pcm["ok"]):
			wavs_ok = false
			printerr("[MIX] FAIL wav=", cue, " reason=", pcm["reason"])

	# Validate dedicated playback hooks + live mixer output for the new SFX cues.
	var new_cues_ok := true
	var cue_hooks: Array = [
		["fish_flop", func() -> void: sfx.play_fish_flop()],
		["basket_score", func() -> void: sfx.play_basket_score()],
		["ball_boing", func() -> void: sfx.play_ball_boing()],
		["unlock_chime", func() -> void: sfx.play_unlock_chime()],
	]
	for entry in cue_hooks:
		var cue_name: String = entry[0]
		var trigger: Callable = entry[1]
		sfx.stop_all()
		await physics_frame
		trigger.call()
		var active_player := sfx._players[(sfx._next_player_idx + SFXManager.POOL_SIZE - 1) % SFXManager.POOL_SIZE]
		var expected_stream: AudioStream = sfx._streams.get(cue_name, null) as AudioStream
		var stream_ok: bool = active_player.playing and active_player.stream == expected_stream
		var mix := await _measure_cue_mix(capture, 0.22)
		var cue_ok: bool = stream_ok and bool(mix["ok"])
		if not cue_ok:
			new_cues_ok = false
			printerr(
				"[MIX] FAIL cue=%s stream_ok=%s frames=%d peak=%.4f rms=%.4f finite=%s"
				% [cue_name, str(stream_ok), int(mix["frames"]), float(mix["peak"]), float(mix["rms"]), str(mix["finite"])]
			)
		else:
			print(
				"[MIX] cue=%s frames=%d peak=%.4f rms=%.4f"
				% [cue_name, int(mix["frames"]), float(mix["peak"]), float(mix["rms"])]
			)

	sfx.stop_all()
	sfx.play_sfx("gong_start")
	var gong := sfx._players[(sfx._next_player_idx + SFXManager.POOL_SIZE - 1) % SFXManager.POOL_SIZE]
	paused = true
	await process_frame
	sfx.play_sfx("menu_click")
	var click := sfx._players[(sfx._next_player_idx + SFXManager.POOL_SIZE - 1) % SFXManager.POOL_SIZE]
	var paused_ok := gong.stream_paused and not click.stream_paused and click.playing
	paused = false
	await process_frame
	paused_ok = paused_ok and not gong.stream_paused
	sfx.stop_all()
	var stale := sfx._players.any(func(player: AudioStreamPlayer) -> bool: return player.playing)
	var all_ok := (
		voices == 4
		and pitches.size() >= 2
		and jitter_ok
		and wavs_ok
		and new_cues_ok
		and paused_ok
		and not stale
		and not missing
		and mixed
		and mix_finite
		and peak >= 0.03
		and peak <= 0.98
	)
	print(
		"[MIX] frames=%d peak=%.4f missing=%s initial voices=%d pitches=%d clack_jitter=%s wavs=%s new_cues=%s pause=%s"
		% [frames.size(), peak, str(missing), voices, pitches.size(), str(jitter_ok), str(wavs_ok), str(new_cues_ok), str(paused_ok)]
	)
	if not all_ok:
		printerr("[MIX] FAIL summary")
	sfx.queue_free()
	capture.clear_buffer()
	var drained := await _wait_for_mix(capture, 0.12)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	quit(int(not all_ok or not drained))
