extends SceneTree
## Run in real time with the Dummy audio driver so the mixer can produce samples.
func _initialize() -> void:
	_run.call_deferred()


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
	var voices := sfx._players.filter(func(p): return p.playing).size()
	# Other fighters strike on nearby ticks, after the duplicate filter.
	var pitches := {}
	for i in 8:
		await physics_frame
		sfx.play_sfx("kick")
		sfx.play_sfx("punch")
		for p in sfx._players:
			if p.playing and p.stream == sfx._streams.get("kick"):
				pitches[p.pitch_scale] = true
	await create_timer(0.45).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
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
	print("[MIX] frames=", frames.size(), " peak=", peak, " missing=", missing, " initial voices=", voices, " pitches=", pitches.size(), " pause=", paused_ok)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	sfx.stop_all()
	var stale := sfx._players.any(func(player): return player.playing)
	sfx.queue_free()
	await create_timer(0.12).timeout
	quit(int(voices != 4 or pitches.size() < 2 or not paused_ok or stale or missing or peak < 0.03 or peak >= 0.99))
