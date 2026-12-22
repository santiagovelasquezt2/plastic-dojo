class_name SFXManager
extends Node

signal mute_changed(muted: bool)

const AUDIO_DIR := "res://assets/audio/"
const POOL_SIZE := 16

const SFX_NAMES: Array[String] = [
	"foot_tap",
	"punch",
	"kick",
	"block",
	"whoosh",
	"plastic_clack",
	"pot_shatter",
	"crate_break",
	"chi_charge",
	"lightning_throw",
	"lightning_boom",
	"firefly_dash",
	"slam_boom",
	"meditate_chime",
	"gong_start",
	"gong_ko",
	"grab",
	"noodle_eat",
	"menu_click",
	"fish_flop",
	"basket_score",
	"ball_boing",
	"unlock_chime",
]

const VOLUME_DB_MAP: Dictionary = {
	"foot_tap": -13.0,
	"punch": -2.0,
	"kick": -1.5,
	"block": -3.0,
	"whoosh": -6.0,
	"plastic_clack": -5.0,
	"pot_shatter": -2.0,
	"crate_break": -2.0,
	"chi_charge": -4.0,
	"lightning_throw": -2.5,
	"lightning_boom": 0.0,
	"firefly_dash": -3.0,
	"slam_boom": 0.0,
	"meditate_chime": -4.5,
	"gong_start": -1.0,
	"gong_ko": -0.5,
	"grab": -4.0,
	"noodle_eat": -3.0,
	"menu_click": -5.0,
	"fish_flop": -3.5,
	"basket_score": -2.5,
	"ball_boing": -3.0,
	"unlock_chime": -2.0,
}

# Organic pitch bounds (min, max) per cue so rapid plastic foley never sounds robotic.
const PITCH_JITTER_MAP: Dictionary = {
	"foot_tap": Vector2(0.89, 1.13),
	"punch": Vector2(0.92, 1.09),
	"kick": Vector2(0.92, 1.08),
	"block": Vector2(0.92, 1.10),
	"whoosh": Vector2(0.90, 1.12),
	"plastic_clack": Vector2(0.88, 1.14),
	"pot_shatter": Vector2(0.93, 1.08),
	"crate_break": Vector2(0.93, 1.08),
	"chi_charge": Vector2(0.96, 1.05),
	"lightning_throw": Vector2(0.94, 1.07),
	"lightning_boom": Vector2(0.94, 1.06),
	"firefly_dash": Vector2(0.95, 1.07),
	"slam_boom": Vector2(0.94, 1.06),
	"meditate_chime": Vector2(0.98, 1.03),
	"gong_start": Vector2(1.0, 1.0),
	"gong_ko": Vector2(1.0, 1.0),
	"grab": Vector2(0.91, 1.11),
	"noodle_eat": Vector2(0.97, 1.04),
	"menu_click": Vector2(1.0, 1.0),
	"fish_flop": Vector2(0.90, 1.12),
	"basket_score": Vector2(0.985, 1.025),
	"ball_boing": Vector2(0.91, 1.12),
	"unlock_chime": Vector2(1.0, 1.0),
}

# Organic volume jitter (+/- dB) per cue to soften rapid repeated impacts.
const VOLUME_JITTER_DB_MAP: Dictionary = {
	"foot_tap": 1.2,
	"punch": 0.85,
	"kick": 0.85,
	"block": 0.9,
	"whoosh": 1.0,
	"plastic_clack": 1.25,
	"pot_shatter": 0.75,
	"crate_break": 0.75,
	"chi_charge": 0.4,
	"lightning_throw": 0.5,
	"lightning_boom": 0.35,
	"firefly_dash": 0.5,
	"slam_boom": 0.35,
	"meditate_chime": 0.35,
	"gong_start": 0.0,
	"gong_ko": 0.0,
	"grab": 0.9,
	"noodle_eat": 0.4,
	"menu_click": 0.0,
	"fish_flop": 1.0,
	"basket_score": 0.35,
	"ball_boing": 0.95,
	"unlock_chime": 0.0,
}

const DUCK_EVENTS: Array[String] = [
	"gong_start",
	"gong_ko",
	"lightning_boom",
	"slam_boom",
	"kick",
	"block",
	"basket_score",
	"unlock_chime",
]

const ALWAYS_PROCESS_EVENTS: Array[String] = [
	"menu_click",
	"unlock_chime",
]

const MIN_PITCH_SEPARATION := 0.025

var music := preload("res://scripts/match/dojo_music.gd").new()
var _last_tick := {}
var _last_pitch := {}
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _muted: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_streams()
	_create_player_pool()
	add_child(music)


func _load_streams() -> void:
	for sfx_name in SFX_NAMES:
		var path := AUDIO_DIR + sfx_name + ".wav"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[sfx_name] = stream


func _create_player_pool() -> void:
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.bus = "Master"
		add_child(player)
		_players.append(player)


func is_muted() -> bool:
	return _muted


func set_muted(muted: bool) -> void:
	_muted = muted
	music.set_muted(muted)
	if muted:
		stop_all()
	mute_changed.emit(muted)


func stop_all() -> void:
	_last_tick.clear()
	_last_pitch.clear()
	for player in _players:
		player.stop()


func play_fish_flop(world_pos: Vector3 = Vector3.ZERO) -> void:
	play_sfx("fish_flop", world_pos)


func play_basket_score(world_pos: Vector3 = Vector3.ZERO) -> void:
	play_sfx("basket_score", world_pos)


func play_ball_boing(world_pos: Vector3 = Vector3.ZERO) -> void:
	play_sfx("ball_boing", world_pos)


func play_unlock_chime(world_pos: Vector3 = Vector3.ZERO) -> void:
	play_sfx("unlock_chime", world_pos)


func play_sfx(event_name: String, world_pos: Vector3 = Vector3.ZERO) -> void:
	if _muted or _players.is_empty():
		return
	var stream: AudioStream = _streams.get(event_name, null) as AudioStream
	if stream == null:
		return

	# Several limbs can announce the same impact during one physics step.
	var tick := Engine.get_physics_frames()
	if event_name not in ALWAYS_PROCESS_EVENTS and _last_tick.get(event_name, -1) == tick:
		return
	if event_name in DUCK_EVENTS:
		music.duck()
	_last_tick[event_name] = tick
	var player := _acquire_player()
	player.process_mode = Node.PROCESS_MODE_ALWAYS if event_name in ALWAYS_PROCESS_EVENTS else Node.PROCESS_MODE_PAUSABLE
	player.stream = stream
	var base_db: float = float(VOLUME_DB_MAP.get(event_name, -3.0))
	var dist_attenuation: float = clampf(absf(world_pos.x) * 0.08, 0.0, 2.5)
	var vol_jitter_span: float = float(VOLUME_JITTER_DB_MAP.get(event_name, 0.6))
	var vol_jitter: float = _rng.randf_range(-vol_jitter_span, vol_jitter_span * 0.65) if vol_jitter_span > 0.0 else 0.0
	player.volume_db = base_db + vol_jitter - dist_attenuation - 6.0
	player.pitch_scale = _pick_organic_pitch(event_name)
	player.play()


func _pick_organic_pitch(event_name: String) -> float:
	var bounds: Vector2 = PITCH_JITTER_MAP.get(event_name, Vector2(0.93, 1.08))
	if is_equal_approx(bounds.x, bounds.y):
		return bounds.x
	var pitch: float = _rng.randf_range(bounds.x, bounds.y)
	if _last_pitch.has(event_name):
		var prev: float = float(_last_pitch[event_name])
		if absf(pitch - prev) < MIN_PITCH_SEPARATION:
			var span: float = bounds.y - bounds.x
			var offset: float = maxf(MIN_PITCH_SEPARATION, span * 0.35)
			pitch = prev + offset if prev + offset <= bounds.y else prev - offset
			pitch = clampf(pitch, bounds.x, bounds.y)
	_last_pitch[event_name] = pitch
	return pitch


func _acquire_player() -> AudioStreamPlayer:
	for i in range(_players.size()):
		var idx := (_next_player_idx + i) % _players.size()
		if not _players[idx].playing:
			_next_player_idx = (idx + 1) % _players.size()
			return _players[idx]
	var chosen := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	return chosen
