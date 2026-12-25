extends SceneTree
## Adversarial audio and voice polyphony soak.
## Run via ./play.sh --headless --fixed-fps 60|120 --script res://tests/qa_audio_voice_soak_test.gd
## Each run drives both 60 Hz and 120 Hz physics on real physics frames.

const SfxBank := preload("res://scripts/audio/audio_bank.gd")
const Voice := preload("res://scripts/audio/voice_bank.gd")
const Director := preload("res://scripts/audio/music_director.gd")
const CombatSound := preload("res://scripts/audio/combat_sound.gd")
const ArenaObserver := preload("res://scripts/audio/arena_voices.gd")
const VFX := preload("res://scenes/vfx/combat_vfx.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")

const TICKS := 120
## One loop bed for each of the eight stages can overlap during crossfades.
const STAGES := ["Glade", "StaringForest", "WhaleRestaurant", "CityPark", "Windmill",
		"NinjaHideout", "Village", "LionTemple"]
const CUE_KINDS := [&"punch", &"kick", &"hit", &"whoosh", &"block", &"parry", &"grab",
		&"wall_slam", &"dust", &"recovery_ring", &"chi_pulse", &"chi_charge", &"slam",
		&"firefly_burst", &"lightning_explosion", &"ko"]
const TRACK_KINDS := [&"charge", &"chi_aura", &"lightning_ball", &"firefly"]
const SCREENS := [&"title", &"mode_select", &"editor", &"match", &"results", &"loading",
		&"pause", &"survival", &"sharpshooter", &"xmb", &"not_a_screen"]


class Trap:
	extends Logger
	var lines: PackedStringArray = []
	var lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, _type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		lock.lock()
		lines.append("%s:%d %s %s %s" % [file, line, function, code, rationale])
		lock.unlock()


var trap := Trap.new()
var rng := RandomNumberGenerator.new()
var failed := {}
var checks := 0
var hz := 120
var voices: Voice
var sfx_keys: Array = []
var voice_keys: Array = []
var voice_pool_limit := 0
var accepted_sfx := 0
var requested := 0
var started_voices := 0
var peak := {sfx = 0, voice = 0, players = 0}


func _initialize() -> void:
	OS.add_logger(trap)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	# Report each broken invariant once. A soak can trip one every tick.
	if not ok and not failed.has(what):
		failed[what] = true
		printerr("[AUDIO_SOAK] FAIL %s (%d Hz)" % [what, hz])


func _run() -> void:
	await process_frame
	voices = root.get_node("Voices") as Voice
	voices.event_started.connect(func(_id, _ticket, _take): started_voices += 1)
	for limit in Voice.LIMIT.values():
		voice_pool_limit += limit
	voice_pool_limit += STAGES.size()
	_load_keys()
	# Keep every decoded voice clip resident so later object counts compare.
	for key in voice_keys:
		for take in int(voices.manifest[key].takes):
			_check(voices.stream_for(key, take) != null, "voice stream " + key)
	var objects: Array[int] = []
	for rate in [60, 120, 60]:
		hz = rate
		Engine.physics_ticks_per_second = rate
		rng.seed = 0x50414B
		var before := _snapshot()
		var sfx_before := accepted_sfx
		var voice_before := started_voices
		var asked_before := requested
		await _same_tick_burst()
		await _bank_storm()
		await _music_storm()
		await _arena_storm()
		await _playback_churn()
		await _quiesce()
		_compare(before, _snapshot())
		objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		_check(requested - asked_before >= 200, "at least 200 triggers")
		_check(accepted_sfx - sfx_before >= 200, "at least 200 accepted SFX")
		_check(started_voices - voice_before >= 50, "at least 50 started voices")
		print("[AUDIO_SOAK] %d Hz: %d triggers, %d SFX accepted, %d voices started" % [rate,
				requested - asked_before, accepted_sfx - sfx_before, started_voices - voice_before])
	print("[AUDIO_SOAK] live objects after each pass: ", objects)
	# The first pass fills engine and script caches. Later passes must not grow.
	_check(objects[2] <= objects[1], "no object growth between passes")
	_check(trap.lines.is_empty(), "no engine errors or warnings")
	for line in trap.lines.slice(0, 10):
		printerr("[AUDIO_SOAK] captured ", line)
	OS.remove_logger(trap)
	if failed.is_empty():
		print("[AUDIO_SOAK] peaks: %d SFX slots, %d voice players, %d players in tree; %d checks PASS"
				% [peak.sfx, peak.voice, peak.players, checks])
		quit()
	else:
		quit(1)


func _load_keys() -> void:
	var probe := SfxBank.new()
	root.add_child(probe)
	sfx_keys = SfxBank.manifest.keys() + SfxBank.foley.keys()
	probe.free()
	voice_keys = voices.manifest.keys()
	_check(sfx_keys.size() > 40 and voice_keys.size() >= 110, "manifests loaded")


# --- invariants ---------------------------------------------------------

func _buses() -> Array:
	var out := []
	for i in AudioServer.bus_count:
		out.append([AudioServer.get_bus_name(i), AudioServer.get_bus_send(i),
				AudioServer.get_bus_effect_count(i), AudioServer.get_bus_volume_db(i),
				AudioServer.is_bus_mute(i), AudioServer.is_bus_solo(i),
				AudioServer.is_bus_bypassing_effects(i)])
	return out


func _players(node: Node, out: Array) -> Array:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		out.append(node)
	for child in node.get_children():
		_players(child, out)
	return out


func _snapshot() -> Dictionary:
	return {
		buses = _buses(),
		root_children = root.get_child_count(),
		orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		listeners = node_added.get_connections().size(),
		started = voices.event_started.get_connections().size(),
		ducks = voices.duck_requested.get_connections().size(),
	}


func _compare(before: Dictionary, after: Dictionary) -> void:
	for key in before:
		_check(before[key] == after[key], "teardown restores " + key)


func _check_sfx(bank: SfxBank) -> void:
	var tokens := {}
	var live := 0
	_check(bank.get_child_count() <= SfxBank.MAX_VOICES, "SFX player pool bound")
	_check(bank._voices.size() == bank.get_child_count(), "SFX slot list matches children")
	for slot in bank._voices:
		if not slot.token:
			_check(not slot.playing, "idle SFX slot is silent")
			continue
		live += 1
		_check(not tokens.has(slot.token), "unique SFX play IDs")
		tokens[slot.token] = true
		_check(slot.stream != null and slot.stream.get_length() > 0, "SFX stream is not null")
		_check(AudioServer.get_bus_index(slot.bus) >= 0 and slot.bus in [&"Master", SfxBank.ROOM],
				"SFX bus exists")
		_check(is_finite(slot.volume_db) and slot.volume_db <= 0, "SFX gain is finite, no boost")
		_check(is_finite(slot.pitch_scale) and slot.pitch_scale > 0, "SFX pitch is valid")
	_check(live <= SfxBank.MAX_VOICES, "SFX polyphony bound")
	peak.sfx = maxi(peak.sfx, live)


func _check_voices() -> void:
	var owned := {}
	var groups := {}
	for ticket in voices._active:
		var request: Dictionary = voices._active[ticket]
		var player: AudioStreamPlayer = request.player
		_check(not owned.has(player), "one voice per player")
		owned[player] = true
		groups[request.group] = groups.get(request.group, 0) + 1
		_check(player.stream != null, "voice stream is not null")
		_check(AudioServer.get_bus_index(player.bus) >= 0, "voice bus exists")
		_check(is_finite(player.volume_db) and player.volume_db <= 0, "voice gain is finite, no boost")
	for group in groups:
		_check(groups[group] <= Voice.LIMIT[group], "voice group cap " + group)
	for bed in voices._beds.values():
		_check(not owned.has(bed.player), "ambience bed has its own player")
		owned[bed.player] = true
		_check(bed.player.stream != null and is_finite(bed.player.volume_db), "ambience bed valid")
	for player in voices._players:
		_check(owned.has(player) or (player.stream == null and not player.playing),
				"idle voice player released")
	_check(voices._players.size() <= voice_pool_limit, "voice player pool bound")
	_check(voices.get_child_count() == voices._players.size(), "voice pool matches children")
	peak.voice = maxi(peak.voice, voices._players.size())


func _check_all(banks: Array, directors: Array) -> void:
	var room_users := 0
	for bank: SfxBank in banks:
		_check_sfx(bank)
		room_users += int(bank._using_room)
	_check_voices()
	_check(SfxBank._room_users == room_users, "room bus reference count")
	var index := AudioServer.get_bus_index(SfxBank.ROOM)
	_check((index >= 0) == (room_users > 0), "room bus lives only while used")
	if index >= 0:
		_check(AudioServer.get_bus_effect_count(index) == 1, "one room effect")
	var names := {}
	for i in AudioServer.bus_count:
		names[AudioServer.get_bus_name(i)] = true
	_check(names.size() == AudioServer.bus_count and names.size() <= 3, "no duplicate buses")
	for director: Director in directors:
		_check_music(director)
	var count := _players(root, []).size()
	_check(count <= banks.size() * SfxBank.MAX_VOICES + directors.size() * 2 + voice_pool_limit,
			"total AudioStreamPlayer bound")
	peak.players = maxi(peak.players, count)


func _check_music(director: Director) -> void:
	_check(director.get_child_count() == 2, "music uses exactly two players")
	var found: bool = director.current_cue == &""
	for player: AudioStreamPlayer in director.get_children():
		_check(is_finite(player.volume_db) and player.volume_db >= -80.0
				and player.volume_db <= 0, "music gain stays in range")
		if player.stream and player.stream.resource_path.get_file().get_basename() \
				== String(director.current_cue):
			found = true
	_check(found, "current music cue has a loaded stream")


# --- triggers -----------------------------------------------------------

func _point() -> Vector3:
	return Vector3(rng.randf_range(-12, 12), rng.randf_range(-2, 5), rng.randf_range(-3, 3))


func _sfx(bank: SfxBank) -> int:
	requested += 1
	var ctx := {source = requested, position = _point(), intensity = rng.randf_range(-.5, 1.5)}
	if rng.randf() < .25:
		ctx.delay_ms = rng.randf_range(0, 250)
	var id := 0
	match rng.randi_range(0, 9):
		0:
			id = bank.play(SfxBank.CUES.keys()[rng.randi_range(0, SfxBank.CUES.size() - 1)], -3)
		1:
			id = bank.play_kick_swing(ctx, rng.randf_range(0, 400))
		2:
			id = bank.play_throw_air(ctx, rng.randf_range(0, 400))
		3:
			id = bank.play_heavy_swing(ctx, rng.randf_range(0, 400))
		_:
			id = bank.play_event(sfx_keys[rng.randi_range(0, sfx_keys.size() - 1)], ctx)
			# Voice-routed rows return a VoiceBank ticket, not an SFX play ID.
	if id > 0:
		accepted_sfx += 1
	return id


func _voice(host: Node = null) -> int:
	requested += 1
	var ctx := {fighter = rng.randi_range(-1, 3), priority = rng.randi_range(0, 5),
			colour = [0, "green", Color.BLUE, -7, 99][rng.randi_range(0, 4)]}
	if rng.randf() < .6:
		ctx.delay_ms = [0.0, 0.0, 40.0, 900.0][rng.randi_range(0, 3)]
	if host:
		ctx.owner = host
	return voices.play_event(voice_keys[rng.randi_range(0, voice_keys.size() - 1)], ctx)


# --- phases -------------------------------------------------------------

## Everything lands before a single mixer tick can retire a voice.
func _same_tick_burst() -> void:
	var bank := SfxBank.new()
	root.add_child(bank)
	for i in 300:
		requested += 1
		if bank.play_event(&"punch_light", {source = i, priority = 5}) > 0:
			accepted_sfx += 1
	_check(bank._voices.size() == SfxBank.MAX_VOICES, "burst fills exactly 16 slots")
	var high: Array = bank._voices.map(func(slot): return slot.token)
	_check(bank.play_event(&"punch_light", {source = 900, priority = 0}) == 0
			and bank.play(&"menu_click") == 0, "low priority cannot steal")
	_check(bank._voices.map(func(slot): return slot.token) == high, "rejected calls change nothing")
	for id in [0, -1, 999999]:
		bank.stop(id)
	_check(bank.play(&"missing") == 0 and bank.play_event(&"missing") == 0, "unknown SFX rejected")
	for key in voice_keys:
		requested += 1
		voices.play_event(key, {delay_ms = 0, fighter = requested % 4, priority = 1})
	_check_all([bank], [])
	bank.stop_all()
	_check(bank._voices.all(func(slot): return slot.token == 0 and not slot.pending),
			"stop_all clears every SFX slot")
	voices.stop_all()
	_check(voices._active.is_empty() and voices._pending.is_empty() and voices._beds.is_empty(),
			"stop_all clears every voice")
	bank.free()
	await physics_frame


## Two combat mixers and the shared voice bank, with cancels, mode switches,
## owners that die before their delayed line, and a teardown mid-storm.
func _bank_storm() -> void:
	var hosts: Array[Node3D] = []
	var banks: Array[SfxBank] = []
	var effects: Array = []
	for i in 2:
		var host := Node3D.new()
		var vfx := VFX.instantiate()
		host.add_child(vfx)
		root.add_child(host)
		hosts.append(host)
		effects.append(vfx)
		banks.append(vfx.audio)
	var speaker := Node.new()
	root.add_child(speaker)
	var held: Array[int] = []
	var lines: Array[int] = []
	for tick in TICKS:
		for i in 2:
			var sounds: CombatSound = effects[i].sounds
			for n in 3:
				var id := _sfx(banks[i])
				if id:
					held.append(id)
			requested += 3
			sounds.cue(CUE_KINDS[(tick + i) % CUE_KINDS.size()], _point())
			sounds.cue(CUE_KINDS[rng.randi_range(0, CUE_KINDS.size() - 1)], _point())
			held.append(sounds.track(TRACK_KINDS[tick % TRACK_KINDS.size()], _point(), speaker))
		for n in 3:
			lines.append(_voice(speaker if n == 0 else null))
		while held.size() > 12:
			banks[tick % 2].stop(held.pop_front())
		if lines.size() > 8:
			voices.stop(lines.pop_front())
		if tick % 7 == 0:
			voices.start_ambience(STAGES[rng.randi_range(0, STAGES.size() - 1)], speaker)
		if tick % 23 == 5:
			voices.stop_ambience(tick % 2 == 0)
		if tick % 31 == 30:
			effects[tick % 2].clear()
		if tick == 47:
			voices.stop_all()
		if tick % 19 == 18:
			voices.freeze_hums()
			voices.results(rng.randi_range(-1, 5))
			voices.ready_voice(rng.randi_range(-4, 9))
			voices.award(rng.randi_range(-1, 5))
		if tick % 29 == 28:
			# The owner of pending lines vanishes mid-delay.
			voices.play_event(&"round.winner_hit", {delay_ms = 50, owner = speaker, priority = 5})
			speaker.free()
			speaker = Node.new()
			root.add_child(speaker)
		if tick == 70:
			paused = true
		if tick == 80:
			paused = false
		_check_all(banks, [])
		await physics_frame
	for i in 16:
		_sfx(banks[0])
		_voice(speaker)
	var refs: Array[WeakRef] = []
	for player in _players(hosts[0], []) + _players(hosts[1], []):
		refs.append(weakref(player))
	_check(not refs.is_empty(), "storm created SFX players")
	# One freed immediately and one queued, with sounds still scheduled.
	hosts[0].free()
	hosts[1].queue_free()
	speaker.free()
	await process_frame
	await process_frame
	_check(refs.all(func(ref): return ref.get_ref() == null), "SFX players freed with their host")
	voices.stop_all()
	_check_all([], [])


func _music_storm() -> void:
	var director := Director.new()
	root.add_child(director)
	for tick in TICKS:
		for n in 3:
			requested += 1
			var screen: StringName = SCREENS[rng.randi_range(0, SCREENS.size() - 1)]
			director.set_context(screen, STAGES[rng.randi_range(0, STAGES.size() - 1)], tick)
			director.duck(rng.randf_range(-90, 3), rng.randf_range(-1, .05), rng.randf_range(-1, .6))
		if tick % 11 == 10:
			director.play_challenge(rng.randi_range(-2, 11))
		if tick % 37 == 36:
			director.stop()
		if tick % 13 == 0:
			voices.play_event(&"round.winner_hit", {delay_ms = 0, priority = 5})
		_check_all([], [director])
		await physics_frame
	director.set_context(&"title")
	director.duck(-9)
	for frame in 4 * maxi(hz, 60):
		await process_frame
		if not director.is_processing():
			break
	var loaded := director.get_children().filter(func(player): return player.stream != null)
	_check(loaded.size() == 1 and director.current_cue == &"menu", "music settles on one stream")
	_check(not director.is_processing()
			and is_equal_approx(loaded[0].volume_db if loaded else 0.0, director.volume_db),
			"fade and duck finish")
	# Teardown in the middle of a crossfade and a duck.
	director.set_context(&"editor")
	director.duck(-12)
	await process_frame
	var refs: Array = director.get_children().map(func(player): return weakref(player))
	director.free()
	voices.stop_all()
	await process_frame
	_check(refs.all(func(ref): return ref.get_ref() == null), "music players freed")
	_check(voices.duck_requested.get_connections().is_empty(), "director leaves no voice connection")


## Real fighters, CombatSound, ArenaVoices and props. The second match is
## created in the same tick the first one is destroyed.
func _arena_storm() -> void:
	var spoken := voices.spoken_calls
	voices.spoken_calls = true
	var director := Director.new()
	root.add_child(director)
	for round_index in 2:
		var scene := MATCH.instantiate()
		scene.bot_enabled = true
		root.add_child(scene)
		director.play_match(&"Glade", round_index)
		var observer: ArenaObserver
		for child in scene.vfx.get_children():
			if child is ArenaObserver:
				observer = child
		_check(observer != null, "arena voice observer attached")
		var bank: SfxBank = scene.vfx.audio
		var props := get_nodes_in_group(&"weapon_props").filter(
				func(prop): return scene.is_ancestor_of(prop))
		for tick in TICKS / 2:
			for i in scene.fighters.size():
				var fighter = scene.fighters[i]
				var other = scene.fighters[(i + 1) % scene.fighters.size()]
				requested += 4
				fighter.combat_cue.emit(CUE_KINDS[(tick + i) % CUE_KINDS.size()], _point())
				fighter.audio_cue.emit([&"jump", &"throw_release"][tick % 2], _point())
				fighter.impact.emit((tick + i) % 13 == 0)
				fighter.damaged_by.emit(fighter if tick % 2 else other, rng.randi_range(0, 40))
				_sfx(bank)
				# Show the observer an action for one call only, so the fighter's
				# own state machine never sees the forced value.
				var real: StringName = fighter.action
				fighter.action = [&"heavy_punch", &"slam", &"firefly", &"taunt", &"victory",
						&"meditate", &"throw"][(tick / 3 + i) % 7]
				observer._physics_process(1.0 / hz)
				fighter.action = real
			if not props.is_empty():
				var prop = props[tick % props.size()]
				requested += 1
				prop.combat_cue.emit([&"grab", &"whoosh", &"hit", &"plastic_clack"][tick % 4], _point())
			_voice(scene)
			if tick == TICKS / 3:
				scene.mode.round_ended.emit(1 + round_index)
			_check_all([bank], [director])
			await physics_frame
		# Make sure teardown has something live and something still waiting.
		bank.play_event(&"ko_rays", {source = -1, delay_ms = 500, priority = 5})
		voices.play_event(&"round.winner_hit", {delay_ms = 3000, owner = scene, priority = 5})
		voices.start_ambience("Glade", scene)
		var refs: Array = _players(scene, []).map(func(player): return weakref(player))
		_check(not refs.is_empty(), "match created SFX players")
		scene.free()
		_check(refs.all(func(ref): return ref.get_ref() == null), "match players freed")
		_check(voices._stage == "", "match releases its ambience")
		_check(SfxBank._room_users == 0, "match releases the room bus")
	director.free()
	# Lines owned by a destroyed match must be dropped when they come due.
	for tick in 4 * hz:
		if voices._pending.is_empty():
			break
		await physics_frame
	_check(voices._pending.is_empty(), "no line waits for a destroyed match")
	for request in voices._active.values():
		_check(typeof(request.owner) == TYPE_NIL or is_instance_valid(request.owner),
				"no voice keeps a destroyed owner")
	voices.spoken_calls = spoken
	voices.stop_all()


## The headless driver skips play(). Force it on for the shared bank so that
## start, steal and stop run against real playback objects.
func _playback_churn() -> void:
	var dummy := voices._dummy
	voices._dummy = false
	for tick in TICKS / 2:
		for n in 4:
			_voice()
		if tick % 5 == 0:
			voices.start_ambience(STAGES[tick % STAGES.size()])
		if tick % 17 == 16:
			voices.stop_all()
		_check_voices()
		await physics_frame
	voices.stop_all()
	_check_voices()
	voices._dummy = dummy
	# The audio thread drops stopped playbacks on its own wall-clock cycle.
	OS.delay_msec(100)
	await process_frame
	await process_frame


func _quiesce() -> void:
	paused = false
	voices.stop_all()
	await process_frame
	await process_frame
	_check(voices._active.is_empty() and voices._pending.is_empty() and voices._beds.is_empty()
			and voices._next.is_empty() and voices._stage == "", "voice bank is idle")
	_check(voices._players.all(func(player): return player.stream == null and not player.playing),
			"no voice player keeps a stream")
	_check(SfxBank._room_users == 0 and SfxBank._room_effect == null, "no room bus owner")
	_check_voices()
