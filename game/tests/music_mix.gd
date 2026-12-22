extends SceneTree
## Run in real time. --fixed-fps outruns the mixer on the Dummy audio driver.
## godot --headless --audio-driver Dummy --path game --script res://tests/music_mix.gd

const Music := preload("res://scripts/match/dojo_music.gd")
var capture := AudioEffectCapture.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[MUSIC] FAIL ", label)


func _measure(label: String, duration: float) -> float:
	capture.clear_buffer()
	await create_timer(duration).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var energy := 0.0
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		energy += frame.length_squared() * 0.5
	var rms := sqrt(energy / maxi(1, frames.size()))
	print("[MUSIC] %s frames=%d peak=%.5f rms=%.5f" % [label, frames.size(), peak, rms])
	_check(frames.size() > 0 and peak < 0.99 and is_finite(rms), label + " valid mix")
	return peak


func _check_stream(clip: AudioStreamWAV) -> void:
	var bytes := clip.data
	_check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD, "forward loop")
	# The WAV import setting -1 resolves to the index of the last sample.
	_check(bytes.size() == 2 * 16 * clip.mix_rate and clip.loop_begin == 0 and clip.loop_end == 16 * clip.mix_rate - 1, "loop covers all eight bars")
	_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and not clip.stereo, "compact mono PCM")
	var seam := absi(bytes.decode_s16(0) - bytes.decode_s16(bytes.size() - 2)) / 32768.0
	print("[MUSIC] loop=", clip.resource_path, " end=", clip.loop_end, " seam=", seam)
	_check(seam < 0.04, "continuous loop seam")


func _run() -> void:
	_check_stream(Music.MENU)
	_check_stream(Music.MATCH)
	_check(Music.MENU.data != Music.MATCH.data, "distinct arrangements")
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, capture)
	var sfx := SFXManager.new()
	root.add_child(sfx)
	sfx._rng.seed = 27
	var music := sfx.music
	music.start()
	var menu_peak := await _measure("menu", 0.60)
	_check(menu_peak > 0.015 and menu_peak < 0.16, "menu audible under effects")
	music.set_playing_match(true)
	await create_timer(0.20).timeout
	_check(music._menu.volume_linear > 0 and music._match.volume_linear > 0, "crossfade in progress")
	await create_timer(0.30).timeout
	_check(is_zero_approx(music._menu.volume_linear), "match only")
	var match_peak := await _measure("match", 0.55)
	_check(match_peak > 0.015 and match_peak < 0.13, "match audible under effects")
	music.set_countdown(7.5)
	_check(is_equal_approx(music._match.pitch_scale, 1.05), "final seconds ramp")
	music.set_countdown(0)
	_check(is_equal_approx(music._match.pitch_scale, 1.1) and music._menu.pitch_scale == music._match.pitch_scale, "synchronized finale")
	_check(await _measure("finale", 0.32) > 0.015, "audible finale")
	music.set_countdown(180)
	_check(music._match.pitch_scale == 1.0, "restart tempo")
	var full := music._match.volume_linear
	music.set_volume(0.5)
	_check(is_equal_approx(music._match.volume_linear, full * 0.5), "volume")
	music.set_volume(2.0)
	_check(is_equal_approx(music._match.volume_linear, full), "volume cap")
	sfx.play_sfx("kick")
	sfx.play_sfx("block")
	_check(is_equal_approx(music._match.volume_linear, full * 0.3), "repeated impacts do not compound")
	var impact_peak := await _measure("impact", 0.65)
	_check(impact_peak > match_peak, "impact audible above music")
	_check(is_equal_approx(music._match.volume_linear, full), "level recovers after impact")
	sfx.set_muted(true)
	sfx.play_sfx("gong_start")
	music.set_volume(0.5)
	music.duck()
	music.set_playing_match(false)
	await create_timer(0.14).timeout
	_check(await _measure("mute", 0.55) < 0.0001, "mute survives mode and volume changes")
	sfx.set_muted(false)
	_check(is_equal_approx(music._menu.volume_linear, Music.MENU_LEVEL * 0.5), "unmute restores selected volume")
	paused = true
	await create_timer(0.14).timeout
	_check(music._menu.stream_paused and music._match.stream_paused, "both clips paused")
	_check(await _measure("pause", 0.22) < 0.0001, "pause silent")
	paused = false
	await process_frame
	for track in [music._menu, music._match]:
		track.seek(15.82)
	_check(await _measure("wrap", 0.55) > 0.01, "resume across loop point")
	_check(music._menu.playing and music._match.playing and music._menu.get_playback_position() < 1, "wrapped both clips")
	var skew := absf(music._menu.get_playback_position() - music._match.get_playback_position())
	_check(skew < 0.04, "arrangements synchronized")
	music.set_volume(0)
	await create_timer(0.14).timeout
	_check(await _measure("music off", 0.24) < 0.0001, "music slider reaches silence")
	sfx.play_sfx("menu_click")
	_check(await _measure("click only", 0.25) > 0.03, "effects remain audible with music off")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	sfx.queue_free()
	await create_timer(0.12).timeout
	print("[MUSIC] skew=%.4f checks=%d failures=%d" % [skew, checks, failures])
	quit(int(failures > 0))
