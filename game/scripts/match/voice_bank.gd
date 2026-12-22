extends Node
## Add one bank to the match. play_voice(&"hiyah_1", fighter.player_id)
## returns true only when the cue starts. Fighter slots are zero-based.

const CLIPS := {
	&"hiyah_1": preload("res://assets/audio/voice_hiyah_1.wav"),
	&"hiyah_2": preload("res://assets/audio/voice_hiyah_2.wav"),
	&"chi_yell": preload("res://assets/audio/voice_chi_yell.wav"),
	&"ko_groan": preload("res://assets/audio/voice_ko_groan.wav"),
	&"taunt_laugh": preload("res://assets/audio/voice_taunt_laugh.wav"),
	&"fish_slap": preload("res://assets/audio/voice_fish_slap.wav"),
}
const PITCH := [1.0, 0.84, 1.19, 0.92]
const FISH := 4
# Four voices plus one shared prop. Aligned PCM peaks sum to 0.873
# (5 * 0.22 * 26000 / 32768), leaving room for resampling.
const LEVEL := 0.22
const REST := 0.18

var _players: Array[AudioStreamPlayer] = []
var _remaining := PackedFloat32Array()
var _volume := 1.0
var _muted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_remaining.resize(FISH + 1)
	for slot in _remaining.size():
		var player := AudioStreamPlayer.new()
		player.name = "Fish" if slot == FISH else "VoiceP%d" % (slot + 1)
		player.pitch_scale = 1.0 if slot == FISH else PITCH[slot]
		player.volume_linear = LEVEL * _volume
		add_child(player)
		_players.append(player)


func _physics_process(delta: float) -> void:
	for slot in _remaining.size():
		_remaining[slot] = maxf(0, _remaining[slot] - delta)


func play_voice(cue: StringName, player_id: int) -> bool:
	if _muted or _players.is_empty() or not is_inside_tree() or not can_process():
		return false
	if player_id < 0 or player_id >= PITCH.size() or not CLIPS.has(cue):
		return false
	var slot := FISH if cue == &"fish_slap" else player_id
	var player := _players[slot]
	var clip: AudioStreamWAV = CLIPS[cue]
	# A knockout takes precedence over an attack or taunt, once.
	var interrupt := cue == &"ko_groan" and player.stream != clip
	if _remaining[slot] > 0 and not interrupt:
		return false
	player.stream = clip
	player.play()
	_remaining[slot] = clip.get_length() / player.pitch_scale + REST
	return true


func set_volume(normalized: float) -> void:
	_volume = clampf(normalized, 0, 1)
	for player in _players:
		player.volume_linear = LEVEL * _volume


func set_muted(muted: bool) -> void:
	_muted = muted
	if muted:
		stop_all()


func stop_all() -> void:
	_remaining.fill(0)
	for player in _players:
		player.stop()
