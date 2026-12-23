extends SceneTree
## Run via ./play.sh --headless --fixed-fps 120 --script res://tests/audio_music_test.gd

const Director := preload("res://scripts/audio/music_director.gd")
const FOLDER := "res://assets/audio/music/"
const CUES := ["menu", "editor", "tutorial", "reeds", "forest", "twang", "plucks", "groove"]
const STAGES := {
	"Glade": ["tutorial", "reeds", "groove", "twang"],
	"Village": ["twang", "plucks"],
	"Windmill": ["reeds", "twang", "plucks", "groove"],
	"Whale Restaurant": ["groove", "plucks"],
	"Lion Temple": ["reeds", "twang"],
	"Staring Forest": ["forest"],
	"Ninja Hideout": ["plucks"],
	"City Park": ["reeds"],
}
const CHALLENGES := {
	"Tutorial": "tutorial", "Survival": "reeds", "Sharpshooter": "forest",
	"Capture the Fish": "groove", "Acrobatics": "plucks", "King of the Hill": "reeds",
	"Way of the Firefly": "twang", "Cleaning Up": "plucks", "Kung Fu Juggling": "twang",
}
var failed := false


class VoiceProbe:
	extends Node
	signal duck_requested(amount_db: float, attack_s: float, release_s: float)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("[AUDIO_MUSIC] FAIL ", message)


func _run() -> void:
	_check_files()
	_check_routing()
	await _check_host()
	if not failed:
		print("[AUDIO_MUSIC] 8 decoded loops, 8 stages, 9 solo rows, real host and A/B lifecycle PASS")
	quit(1 if failed else 0)


func _check_files() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "music_manifest.json"))
	_check(manifest is Dictionary and manifest.get("sample_rate") == 44100
			and manifest.get("cues") is Array, "music manifest")
	if failed:
		return
	var seen := []
	var bytes := 0
	for row in manifest.cues:
		var cue := String(row.cue)
		_check(cue in CUES and cue not in seen and row.source_study_id == cue, cue + " identity")
		seen.append(cue)
		var path := FOLDER + cue + ".ogg"
		_check(row.file == cue + ".ogg" and ResourceLoader.exists(path), cue + " file")
		var stream := load(path) as AudioStreamOggVorbis
		_check(stream != null, cue + " import")
		if not stream:
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		_check(file != null and file.get_length() < 6000000, cue + " byte budget")
		if file:
			bytes += file.get_length()
		_check(stream.loop and stream.loop_offset == 0, cue + " loop import flags")
		_check(stream.packet_sequence.sampling_rate == 44100, cue + " sample rate")
		var frames := int(row.frames)
		_check(absf(stream.get_length()*44100 - frames) <= 1.0
				and absf(row.loop_seconds*44100 - frames) <= 1.0
				and roundi(row.bars*240.0*44100/row.bpm) == frames, cue + " loop length")
		var values := _meter(stream, frames)
		_check(values.x > 0.05 and values.x < 0.99 and absf(values.x - row.peak) < 0.005,
				cue + " sample peak")
		_check(values.y >= -23 and values.y <= -12 and absf(values.y - row.lufs) < 0.08,
				cue + " integrated LUFS")
		print("[AUDIO_MUSIC] %s  %d frames  %.4f peak  %.2f LUFS" % [cue, frames, values.x, values.y])
	_check(seen.size() == CUES.size() and bytes < 25000000, "complete soundtrack and byte budget")


# Meter the decoded stream directly, including under the Dummy driver.
# Two cascaded K-weighting biquads use pyloudnorm's default 44.1 kHz
# coefficients. Integrate overlapping 400 ms blocks with absolute and
# relative gates (BS.1770). One Vector2 carries both channels.
func _meter(stream: AudioStreamOggVorbis, frames: int) -> Vector2:
	var playback := stream.instantiate_playback()
	playback.start()
	var peak := 0.0
	var s1 := Vector2.ZERO
	var s2 := Vector2.ZERO
	var h1 := Vector2.ZERO
	var h2 := Vector2.ZERO
	var energies := PackedFloat64Array()
	var blocks := PackedFloat64Array()
	var left := frames
	var speed := AudioServer.get_mix_rate()/44100.0
	var beginning := PackedVector2Array()
	while left > 0:
		var size := mini(left, 4410)
		var buffer := playback.mix_audio(speed, size)
		if buffer.size() != size:
			playback.stop()
			return Vector2(1, 0)
		if left == frames:
			beginning = buffer.slice(8, 264)
		var total := 0.0
		for sample: Vector2 in buffer:
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
			var shelf := sample * 1.53090959 + s1
			s1 = sample * -2.65116903 + shelf * 1.66375011 + s2
			s2 = sample * 1.16916686 - shelf * 0.71265753
			var hp := shelf * 0.99460781 + h1
			h1 = shelf * -1.98921562 + hp * 1.98920104 + h2
			h2 = shelf * 0.99460781 - hp * 0.98923020
			total += hp.length_squared()
		energies.append(total)
		if energies.size() >= 4 and size >= 2205:
			blocks.append((energies[-4]+energies[-3]+energies[-2]+energies[-1])/17640.0)
		left -= size
	# Skip the resampler's initial history. The next pass must produce
	# exactly the same prefix at the declared frame, with no codec padding.
	var repeated := playback.mix_audio(speed, 264)
	_check(playback.get_loop_count() == 1 and repeated.slice(8) == beginning,
			stream.resource_path + " gapless wrap")
	playback.stop()
	var gate := pow(10.0, (-70.0 + .691)/10.0)
	var average := 0.0
	for pass_id in 2:
		var count := 0
		var sum := 0.0
		for energy in blocks:
			if energy > gate:
				sum += energy
				count += 1
		average = sum / maxi(1, count)
		gate = maxf(gate, average * 0.1)
	return Vector2(peak, -0.691 + linear_to_db(sqrt(average)))


func _check_routing() -> void:
	var director := Director.new()
	root.add_child(director)
	_check(director.get_child_count() == 2, "one pair")
	var a := director.get_child(0) as AudioStreamPlayer
	var b := director.get_child(1) as AudioStreamPlayer
	var ref_a: WeakRef = weakref(a)
	var ref_b: WeakRef = weakref(b)
	for screen in ["Title", "Start", "Main", "Main Menu", "Menu", "Multiplayer", "Mode",
			"Level", "Level Select", "Mode Select", "Mode Level Select", "Settings", "Options",
			"Character Select", "Select Character", "Fighter Select", "Challenges", "Solo Challenges",
			"Controller Menu", "Controller Lobby", "Controller Settings"]:
		_check(director.set_context(screen) == &"menu" and a.stream and not b.stream, screen)
	_check(director.set_context(&"Character Editor") == &"editor", "editor cue")
	director._process(.18)
	_check(a.stream and b.stream and absf(a.volume_db - b.volume_db) < .01, "crossfade midpoint")
	director.set_context(&"menu")
	director._process(1.0)
	_check(a.stream and not b.stream, "reverse fade")
	director.set_context(&"loading")
	director._process(1.3)
	_check(not a.stream and not b.stream, "loading gap")
	_check(director.set_context(&"xmb") == &"editor", "preview")
	director.stop()
	for stage in STAGES:
		var found := []
		for counter in 80:
			var cue := Director.cue_for_stage(stage, counter)
			var key := String(stage).to_lower().replace(" ", "_")
			_check(cue == Director.cue_for_stage(key, counter), stage + " deterministic draw")
			_check(String(cue) in STAGES[stage], stage + " pool")
			if cue not in found:
				found.append(cue)
		_check(found.size() == STAGES[stage].size(), stage + " complete pool")
		var music := director.set_context(&"match", stage, 5)
		_check(music == Director.cue_for_stage(stage, 5), stage + " match")
		director._process(.3)
		var streams := [a.stream, b.stream]
		for screen in ["pause", "controls", "results", "saving"]:
			_check(director.set_context(screen) == music and [a.stream, b.stream] == streams,
					stage + " continued through " + screen)
	var row := 0
	for challenge in CHALLENGES:
		_check(director.set_context(challenge) == CHALLENGES[challenge], challenge)
		_check(director.play_challenge(row) == CHALLENGES[challenge], "row %d" % row)
		row += 1
	_check(director.play_match(&"unknown", 1) == &"" and director.play_challenge(9) == &""
			and director.current_cue == &"twang", "ignore invalid requests")
	director.stop()
	director.play_match(&"City Park", 0)
	_check(not director.is_processing(), "no idle volume updates")
	director.volume_db = -4
	_check(is_equal_approx(a.volume_db, -4), "live music level")
	director.volume_db = 0
	director.duck()
	_check(director.is_processing(), "voice duck starts processing")
	director._process(.025)
	_check(is_equal_approx(a.volume_db, -9), "default voice duck")
	director.duck(-2, .01, .08)
	director._process(.275)
	_check(is_equal_approx(a.volume_db, -4.5), "impact preserves stronger voice duck")
	director._process(.3)
	_check(is_equal_approx(a.volume_db, 0), "duck recovers")
	director.duck(-3, 0, .12)
	_check(is_equal_approx(a.volume_db, -3), "instant impact")
	director.stop()
	_check(not a.playing and not b.playing and not a.stream and not b.stream
			and director.current_cue == &"" and director.get_child_count() == 2, "stop and reuse")
	director.set_context(&"menu")
	director.play_match(&"Glade", 1)
	director.free()
	_check(not ref_a.get_ref() and not ref_b.get_ref(), "no leaked players mid-fade")


func _check_host() -> void:
	var host = load("res://scenes/main.tscn").instantiate()
	var sibling := VoiceProbe.new()
	sibling.name = "VoiceBank"
	host.add_child(sibling)
	var watchers := node_added.get_connections().size()
	root.add_child(host)
	var music: Director = host.get_node("MusicDirector")
	var a: WeakRef = weakref(music.get_child(0))
	var b: WeakRef = weakref(music.get_child(1))
	_check(music.current_cue == &"menu", "boot to multiplayer menu")
	var voices := root.get_node("Voices") as VoiceBank
	var ticket := voices.play_event(&"voice.fall", {delay_ms = 0})
	music._process(.01)
	_check(ticket > 0 and is_equal_approx(music._duck_db, -2), "Voices autoload duck")
	voices.stop(ticket)
	music._process(.18)
	_check(is_zero_approx(music._duck_db), "Voices autoload release")
	sibling.duck_requested.emit(-7, 0, .35)
	_check(is_equal_approx(music._duck_db, -7), "existing VoiceBank")
	music._process(.4)
	sibling.free()
	host.menu.controllers.open_scene.emit("res://scenes/ui/character_editor.tscn")
	_check(music.current_cue == &"editor", "editor slots")
	host.get_node("CharacterEditor").back_requested.emit()
	_check(music.current_cue == &"menu", "leave editor")
	await process_frame
	host.menu.controllers.open_scene.emit("res://scenes/challenges/solo_challenges.tscn")
	var solo = host.get_node("SoloChallenges")
	_check(music.current_cue == &"menu", "solo list")
	for row in [0, 1, 2, 4]:
		solo.start_challenge(row)
		_check(music.current_cue == Director.SOLO_CUES[row], "host solo row %d" % row)
		if row == 1:
			solo.arena.replace_enemy()
			solo.arena.fighters[1].combat_cue.emit(&"kick", Vector3.ZERO)
			music._process(.01)
			_check(is_zero_approx(music._duck_db), "replacement opponent hit does not duck music (AU-3)")
			music._process(.2)
		if row != 0:
			solo._end()
			_check(music.current_cue == Director.SOLO_CUES[row], "solo results")
		solo.show_menu()
		_check(music.current_cue == &"menu", "back to challenges")
		await process_frame
	solo.finished.emit()
	await process_frame
	for round_id in 2:
		host.menu.confirmed.emit("Glade", "Deathmatch", false, 60, 0, false)
		var arena = host.get_node("GladeMatch")
		var cue := Director.cue_for_stage("Glade", round_id)
		_check(music.current_cue == cue, "match draw %d" % round_id)
		music._process(1.0)
		var channel := music.get_child(music._active) as AudioStreamPlayer
		# Reference AU-3: no ducking on regular combat hits; announcer/KO/winner voice cues still duck.
		arena.fighters[0].combat_cue.emit(&"hit", Vector3.ZERO)
		music._process(.01)
		_check(is_equal_approx(channel.volume_db, music.volume_db) and is_zero_approx(music._duck_db),
				"fighter hit does not duck music (AU-3)")
		var bank := VoiceProbe.new()
		bank.name = "VoiceBank"
		arena.add_child(bank)
		bank.duck_requested.emit(-9, .025, .55)
		music._process(.025)
		_check(is_equal_approx(channel.volume_db, music.volume_db - 9), "late VoiceBank")
		arena.mode.round_ended.emit(1)
		_check(music.current_cue == cue and channel.stream != null, "winner keeps music")
		arena.finished.emit()
		_check(music.current_cue == &"menu" and music.get_child_count() == 2, "pair reused")
		await process_frame
	host.free()
	await process_frame
	_check(not a.get_ref() and not b.get_ref() and node_added.get_connections().size() == watchers,
			"host releases both channels and tree listeners")
