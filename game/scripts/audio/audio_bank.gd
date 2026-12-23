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
@export_range(-60.0, 0.0) var volume_db := -8.0
@export var bus: StringName = &"Master"
var _voices: Array[AudioStreamPlayer] = []
var _last_id := 0


func play(cue: StringName, gain_db := 0.0) -> int:
	if not CUES.has(cue):
		return 0
	var voice: AudioStreamPlayer
	for candidate in _voices:
		if not candidate.playing:
			voice = candidate
			break
	if voice:
		_voices.erase(voice)
	else:
		if _voices.size() == MAX_VOICES:
			voice = _voices.pop_front()
			voice.stop()
		else:
			voice = AudioStreamPlayer.new()
			add_child(voice)
	_voices.append(voice)
	voice.stream = CUES[cue]
	voice.bus = bus
	voice.volume_db = minf(0, volume_db + gain_db)
	_last_id += 1
	voice.set_meta(&"play_id", _last_id)
	# Fixed-FPS headless runs can exit before the dummy mixer consumes its queue.
	if AudioServer.get_driver_name() != "Dummy":
		voice.play()
	return _last_id


func stop(play_id: int) -> void:
	for voice in _voices:
		if voice.get_meta(&"play_id") == play_id:
			voice.stop()
			return


func stop_all() -> void:
	for voice in _voices:
		voice.stop()
