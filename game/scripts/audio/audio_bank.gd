class_name AudioBank
extends Node
## Shared-screen mix. Gains relative to each other are baked into the PCM.
## Voices are reused. Stop a tracked cue only while its play ID still matches.

const CUES := {
	&"plastic_clack": preload("res://assets/audio/plastic_clack.wav"),
	&"punch": preload("res://assets/audio/punch.wav"),
	&"kick": preload("res://assets/audio/kick.wav"),
	&"whoosh": preload("res://assets/audio/whoosh.wav"),
	&"block": preload("res://assets/audio/block.wav"),
	&"grab": preload("res://assets/audio/grab.wav"),
	&"slam_boom": preload("res://assets/audio/slam_boom.wav"),
	&"chi_charge": preload("res://assets/audio/chi_charge.wav"),
	&"lightning_zap": preload("res://assets/audio/lightning_zap.wav"),
	&"firefly_dash": preload("res://assets/audio/firefly_dash.wav"),
	&"gong_start": preload("res://assets/audio/gong_start.wav"),
	&"gong_ko": preload("res://assets/audio/gong_ko.wav"),
	&"menu_click": preload("res://assets/audio/menu_click.wav"),
}
const MAX_VOICES := 16
@export_range(-60.0, 0.0) var volume_db := -1.5
@export var bus: StringName = &"Master"
@export var audition_reserved := false
const DIRECTORY := "res://assets/audio/sfx/"
const SEED := 0xD0A0
const KICK_LEAD_MS := 90.0
const THROW_LEAD_MS := 86.0
const HEAVY_LEAD_MS := 66.0
const ROOM := &"Dojo SFX room"
# Exact external keys from events_voice_ui.json. Avoid sending unrelated names
# to optional nodes or making this bank depend on another lane's assets.
const VOICE_KEYS := [
	"promo.credit", "promo.claim", "promo.echo", "promo.challenge", "promo.elastic", "promo.laugh",
	"promo.duel", "promo.charge", "promo.chi", "promo.motion", "promo.customize", "promo.aside",
	"promo.players", "promo.title", "menu.cursor", "menu.accept", "menu.arena", "menu.mode_focus",
	"menu.fighter_cycle", "menu.ready", "menu.launch", "menu.back", "menu.mode_cycle",
	"menu.online_prompt", "editor.move", "editor.apply", "editor.slot", "editor.save", "pause.open",
	"pause.resume", "pause.end", "post.stats", "post.retry_menu", "post.save", "lesson.page",
	"lesson.show", "challenge.page", "challenge.release", "score.bar", "score.target",
	"score.return", "score.fish", "timer.last_ten", "reward.bronze", "reward.silver", "reward.gold",
	"reward.plastic", "reward.all_challenges", "results.bronze", "results.silver",
	"results.plastic", "results.no_medal", "results.rattle", "round.reveal", "round.go", "round.ko",
	"round.finish_cheer", "round.winner_hit", "round.winner_roll", "crowd.big_hit", "crowd.target",
	"intro.burble", "intro.trill", "intro.chatter", "intro.rising_vowel", "intro.hip", "intro.bao",
	"intro.mask_growl", "intro.falsetto", "intro.nasal", "intro.quiet", "voice.yeah",
	"voice.ready_roar", "voice.ready_giggle", "voice.ready_laugh", "voice.ouch", "voice.ow_high",
	"voice.oof", "voice.ha_pair", "voice.fall", "voice.squeal", "voice.whee", "bao.pot_short",
	"bao.oh", "bao.yow", "bao.grunt", "bao.throw_fall", "bao.strain", "bao.slam",
	"effort.hum", "effort.ninja_launch", "effort.ninja_short", "win.tang_rise", "win.tang_reply",
	"win.mask_babble", "win.mask_roar", "win.mask_high", "bed.glade", "bed.staring_forest",
	"bed.whale_restaurant", "bed.city_park", "bed.windmill", "bed.ninja_hideout", "bed.village",
	"bed.lion_temple", "bed.chirps", "bed.shared_trill", "hazard.sails", "hazard.pendulum",
	"hazard.wheel"
]


class Slot extends AudioStreamPlayer2D:
	var token := 0
	var priority := 0
	var due := 0.0
	var until := 0.0
	var pending := false
	var event: StringName
	var take := -1
	var pan := 0.0


static var manifest: Dictionary = {}
## Procedural kung-fu foley (AU-1/AU-2). Kept apart from the 113 studied events.
static var foley: Dictionary = {}
static var _room_users := 0
static var _room_effect: AudioEffectDelay
var _using_room := false
var _voices: Array[Slot] = []
var _last_id := 0
var _clock := 0.0
var _cooldown := {}
var _last := {}
var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = SEED
	if manifest.is_empty():
		manifest = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "sfx_manifest.json"))
	if foley.is_empty():
		foley = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "foley/foley_manifest.json"))
	set_physics_process(false)


# The dry mono sound is already panned by its player. Two quiet reflections
# after panning give it width without using up more of the 16 voice slots.
func _sfx_bus() -> StringName:
	if bus != &"Master":
		return bus
	if not _using_room:
		if AudioServer.get_bus_index(ROOM) < 0:
			var index := AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index, ROOM)
			AudioServer.set_bus_send(index, &"Master")
			_room_effect = AudioEffectDelay.new()
			_room_effect.tap1_delay_ms = 10.5
			_room_effect.tap1_level_db = -25
			_room_effect.tap1_pan = -.8
			_room_effect.tap2_delay_ms = 18.5
			_room_effect.tap2_level_db = -27
			_room_effect.tap2_pan = .8
			_room_effect.feedback_active = false
			AudioServer.add_bus_effect(index, _room_effect)
		_room_users += 1
		_using_room = true
	return ROOM


func _exit_tree() -> void:
	if not _using_room:
		return
	_using_room = false
	_room_users -= 1
	if _room_users == 0 and _room_effect:
		var index := AudioServer.get_bus_index(ROOM)
		if index > 0 and AudioServer.get_bus_effect_count(index) == 1 \
				and AudioServer.get_bus_effect(index, 0) == _room_effect:
			AudioServer.remove_bus(index)
		_room_effect = null


# Legacy callers get the exact preloaded resource, including its original rate.
func play(cue: StringName, gain_db := 0.0) -> int:
	if not CUES.has(cue):
		return 0
	var voice := _allocate(3)
	if not voice:
		return 0
	return _schedule(voice, cue, CUES[cue], 0, gain_db, 1, 0, bus)


func _voice_event(event: StringName, ctx: Dictionary) -> int:
	var node := get_node_or_null("VoiceBank")
	if not node:
		node = get_node_or_null("../VoiceBank")
	if not node:
		node = get_node_or_null("../../VoiceBank")
	if not node:
		node = get_node_or_null("/root/VoiceBank")
	if not node:
		node = get_tree().get_first_node_in_group(&"voice_bank")
	if node and node.has_method(&"play_event"):
		var result: Variant = node.call(&"play_event", event, ctx)
		if result is int:
			return result
	return 0


# 'position' is a world point. Project to the shared picture so a camera
# following the fighters doesn't leave their sound at the edge of the stage.
func spatial(point: Vector3) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	var horizontal := point.x / 9.0
	var distance := point.length()
	if camera and not camera.is_position_behind(point):
		horizontal = 2.0 * camera.unproject_position(point).x / get_viewport().get_visible_rect().size.x - 1
		distance = camera.global_position.distance_to(point) - 8
	return Vector2(clampf(horizontal, -1, 1) * .56, -clampf(distance * .15, 0, 3))


func _choose(event: StringName, row: Dictionary, ctx: Dictionary) -> int:
	var count := int(row.takes)
	if event == &"combo_ping" and ctx.has("step"):
		return clampi(ctx.step - 1, 0, count - 1)
	if count == 1:
		return 0
	var previous: int = _last.get(event, -1)
	var choices: Array[int] = []
	for i in count:
		if i != previous:
			choices.append(i)
	var take := choices[_rng.randi_range(0, choices.size()-1)]
	# Two-way draw favours brighter attacks on hard impacts.
	if ctx.has("intensity") and count > 2 and event != &"combo_ping":
		var other := choices[_rng.randi_range(0, choices.size()-1)]
		var brighter: bool = row.variants[other].brightness > row.variants[take].brightness
		if brighter == (_rng.randf() < ctx.intensity):
			take = other
	_last[event] = take
	return take


func _stream(row: Dictionary, take: int) -> AudioStreamWAV:
	var file: String = row.files[take]
	if not _streams.has(file):
		var wav := load(DIRECTORY + file) as AudioStreamWAV
		if row.has("loop_begin"):
			wav = wav.duplicate()
			wav.loop_begin = int(row.loop_begin)
			wav.loop_end = wav.data.size() >> 1
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_streams[file] = wav
	return _streams[file]


## Start air at wind-up. A whiff still moves air, but never plays the hit.
func play_kick_swing(ctx: Dictionary, startup_ms: float) -> int:
	var air := ctx.duplicate()
	air.offset_ms = maxf(0, startup_ms - KICK_LEAD_MS)
	air.gain_db = float(ctx.get("gain_db", 0)) - 11
	return play_event(&"whip_wuff", air)


## The air belongs to the moving body. A surprise wall collision or KO
## must never wait for a wind-up. Only timed playback knows the flight time.
func play_throw_air(ctx: Dictionary, flight_ms := 0.0) -> int:
	var air := ctx.duplicate()
	air.offset_ms = maxf(0, flight_ms - THROW_LEAD_MS)
	air.gain_db = float(ctx.get("gain_db", 0)) - 25
	air.air_rate = .77
	return play_event(&"whip_wuff", air)


func play_heavy_swing(ctx: Dictionary, startup_ms: float) -> int:
	var air := ctx.duplicate()
	air.offset_ms = maxf(0, startup_ms - HEAVY_LEAD_MS)
	air.gain_db = float(ctx.get("gain_db", 0)) + 4
	return play_event(&"swing_pop", air)


func play_event(event_id: StringName, ctx := {}) -> int:
	if not manifest.has(event_id) and not foley.has(event_id):
		if event_id in VOICE_KEYS:
			return _voice_event(event_id, ctx)
		return 0
	var row: Dictionary = manifest[event_id] if manifest.has(event_id) else foley[event_id]
	if row.has("voice_id"):
		return _voice_event(row.voice_id, ctx)
	if row.muted and not audition_reserved:
		return 0
	var key := [event_id, ctx.get("source", 0)]
	if _clock < _cooldown.get(key, 0.0):
		return 0
	var priority := int(ctx.get("priority", row.priority))
	var voice := _allocate(priority)
	if not voice:
		return 0
	_cooldown[key] = _clock + float(row.retrigger_ms)
	var take := _choose(event_id, row, ctx)
	var jitter := float(row.jitter_cents)
	var pitch := pow(2, _rng.randf_range(-jitter, jitter) / 1200.0)
	if event_id == &"whip_wuff":
		pitch *= float(ctx.get("air_rate", 1))
	var vol_jitter := float(row.get("vol_jitter_db", 0.0))
	var db_jitter := _rng.randf_range(-vol_jitter, vol_jitter) if vol_jitter > 0.0 else 0.0
	var stage := spatial(ctx.position) if ctx.has("position") else Vector2.ZERO
	var intensity := clampf(ctx.get("intensity", 1.0), 0.0, 1.0)
	var gain := stage.y + float(ctx.get("gain_db", 0)) + lerpf(-14, 0, sqrt(intensity)) + db_jitter
	# A predictable future picture may be supplied by the caller. Otherwise
	# the earliest safe start for a negative offset is the contact itself.
	var edge := float(ctx.get("offset_ms", row.onset_offset_ms))
	# The fracture and arc files begin with the narrow snap before the
	# measured broadband edge. Apply this once, including for timed replays.
	var ms := maxf(0, float(ctx.get("delay_ms", 0)) + edge - float(row.get("lead_ms", 0)))
	voice.take = take
	return _schedule(voice, event_id, _stream(row, take), ms, gain, pitch, stage.x, _sfx_bus())


func _allocate(priority: int) -> Slot:
	var voice: Slot
	for candidate in _voices:
		if candidate.token == 0:
			voice = candidate
			break
	if not voice and _voices.size() < MAX_VOICES:
		voice = Slot.new()
		voice.attenuation = 0
		voice.max_distance = 100000
		add_child(voice)
	if not voice:
		# Oldest of the lowest priority class. Delayed sounds count too.
		for candidate in _voices:
			if candidate.priority <= priority and (not voice or candidate.priority < voice.priority):
				voice = candidate
		if not voice:
			return null
		voice.stop()
	_voices.erase(voice)
	_voices.append(voice)
	voice.priority = priority
	voice.take = -1
	return voice


func _schedule(voice: Slot, event: StringName, stream: AudioStreamWAV,
		ms: float, gain: float, pitch: float, pan: float, destination: StringName) -> int:
	voice.event = event
	voice.stream = stream
	voice.bus = destination
	voice.pan = pan
	voice.pitch_scale = pitch
	voice.volume_db = minf(0, volume_db + gain)
	_last_id += 1
	voice.token = _last_id
	voice.due = _clock + ms
	voice.pending = ms > 0
	voice.until = INF if stream.loop_mode else voice.due + 1000 * stream.get_length() / pitch
	if not voice.pending:
		_start(voice)
	set_physics_process(true)
	return voice.token


func _start(voice: Slot) -> void:
	voice.pending = false
	var center := get_viewport().get_visible_rect().size * .5
	voice.position = get_viewport().get_canvas_transform().affine_inverse() * Vector2(
			center.x * (1.0 + voice.pan), center.y)
	# Keep the same virtual lifetimes and stealing under the Dummy driver.
	if AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty():
		voice.play()


func _physics_process(delta: float) -> void:
	_clock += 1000.0 * delta
	for key in _cooldown.keys():
		if _cooldown[key] <= _clock:
			_cooldown.erase(key)
	var active := false
	for voice in _voices:
		if not voice.token:
			continue
		if voice.pending and voice.due <= _clock:
			_start(voice)
		if _clock >= voice.until and not voice.playing:
			voice.token = 0
		else:
			active = true
	if not active and _cooldown.is_empty():
		set_physics_process(false)


func stop(play_id: int) -> void:
	if play_id <= 0:
		return
	for voice in _voices:
		if voice.token == play_id:
			voice.token = 0
			voice.pending = false
			voice.stop()
			return


func stop_all() -> void:
	for voice in _voices:
		voice.token = 0
		voice.pending = false
		voice.stop()
	_cooldown.clear()
	_last.clear()
	_rng.seed = SEED
	set_physics_process(false)
