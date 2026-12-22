extends Node
## Spring Steps. Run both arrangements on the same beat so a round can
## start or end anywhere in the phrase without restarting the melody.

const MENU := preload("res://assets/audio/dojo_menu.wav")
const MATCH := preload("res://assets/audio/dojo_match.wav")
const MENU_LEVEL := 0.16
const MATCH_LEVEL := 0.13
const CROSSFADE := 0.42
const DUCK_HOLD := 0.16
const DUCK_LEVEL := 0.30

var _menu := AudioStreamPlayer.new()
var _match := AudioStreamPlayer.new()
var _in_match := false
var _blend := 0.0
var _volume := 1.0
var _muted := false
var _duck_left := 0.0
var _gain := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_menu.name = "Menu"
	_match.name = "Match"
	_menu.stream = MENU
	_match.stream = MATCH
	add_child(_menu)
	add_child(_match)
	_blend = float(_in_match)
	_update_levels()
	# Headless simulations can close before Dummy drains an infinite stream.
	# The mixer probe explicitly starts both loops on that driver.
	if AudioServer.get_driver_name() != "Dummy":
		start()


func start() -> void:
	if not _menu.playing:
		_menu.play()
		_match.play()
	set_process(_duck_left > 0)


func set_playing_match(active: bool) -> void:
	if not active:
		set_countdown(INF)
	if _in_match == active:
		return
	_in_match = active
	set_process(true)


func set_countdown(seconds: float) -> void:
	# Sweep both decks together from 120 to 132 BPM in the last 15 s.
	var tempo := 1.0 + 0.1 * clampf(1.0 - seconds / 15.0, 0.0, 1.0)
	_menu.pitch_scale = tempo
	_match.pitch_scale = tempo


func set_volume(normalized: float) -> void:
	_volume = clampf(normalized, 0, 1)
	_update_levels()


func set_muted(muted: bool) -> void:
	_muted = muted
	_update_levels()


func duck() -> void:
	# Repeated impacts extend the dip without multiplying attenuation.
	_duck_left = DUCK_HOLD
	_gain = DUCK_LEVEL
	_update_levels()
	set_process(true)


func _process(delta: float) -> void:
	_blend = move_toward(_blend, float(_in_match), delta / CROSSFADE)
	_duck_left = maxf(0, _duck_left - delta)
	if _duck_left == 0:
		_gain = move_toward(_gain, 1, delta * 1.8)
	_update_levels()
	if _gain == 1 and _blend == float(_in_match):
		set_process(false)


func _update_levels() -> void:
	var level := 0.0 if _muted else _volume * _gain
	_menu.volume_linear = MENU_LEVEL * level * (1.0 - _blend)
	_match.volume_linear = MATCH_LEVEL * level * _blend
