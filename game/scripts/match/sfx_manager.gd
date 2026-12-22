class_name SFXManager
extends Node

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
}

var music := preload("res://scripts/match/dojo_music.gd").new()
var _last_tick := {}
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


func set_muted(muted: bool) -> void:
	_muted = muted
	music.set_muted(muted)
	if muted:
		stop_all()


func stop_all() -> void:
	_last_tick.clear()
	for player in _players:
		player.stop()


func play_sfx(event_name: String, world_pos: Vector3 = Vector3.ZERO) -> void:
	if _muted or _players.is_empty():
		return
	var stream: AudioStream = _streams.get(event_name, null) as AudioStream
	if stream == null:
		return

	# Several limbs can announce the same impact during one physics step.
	var tick := Engine.get_physics_frames()
	if event_name != "menu_click" and _last_tick.get(event_name, -1) == tick:
		return
	if event_name in ["gong_start", "gong_ko", "lightning_boom", "slam_boom", "kick", "block"]:
		music.duck()
	_last_tick[event_name] = tick
	var player := _acquire_player()
	player.process_mode = Node.PROCESS_MODE_ALWAYS if event_name == "menu_click" else Node.PROCESS_MODE_PAUSABLE
	player.stream = stream
	var base_db: float = float(VOLUME_DB_MAP.get(event_name, -3.0))
	var dist_attenuation: float = clampf(absf(world_pos.x) * 0.08, 0.0, 2.5)
	player.volume_db = base_db - dist_attenuation - 6.0
	if event_name == "menu_click" or event_name == "gong_start" or event_name == "gong_ko":
		player.pitch_scale = 1.0
	else:
		player.pitch_scale = _rng.randf_range(0.93, 1.08)
	player.play()


func _acquire_player() -> AudioStreamPlayer:
	for i in range(_players.size()):
		var idx := (_next_player_idx + i) % _players.size()
		if not _players[idx].playing:
			_next_player_idx = (idx + 1) % _players.size()
			return _players[idx]
	var chosen := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	return chosen
