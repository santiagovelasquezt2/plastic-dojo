class_name MusicDirector
extends Node
## Add one director to the persistent host. Call set_context() on screen
## changes, play_match() on the loaded arena and play_challenge() on the
## solo rules card. Pause and results leave the running transport untouched.
## Pass the same zero-based match counter on replay. No AudioBank dependency.

const MUSIC_PATH := "res://assets/audio/music/%s.ogg"
const STAGE_POOLS := {
	"glade": [&"tutorial", &"reeds", &"groove", &"twang"],
	"village": [&"twang", &"plucks"],
	"windmill": [&"reeds", &"twang", &"plucks", &"groove"],
	"whale_restaurant": [&"groove", &"plucks"],
	"lion_temple": [&"reeds", &"twang"],
	"staring_forest": [&"forest"],
	"ninja_hideout": [&"plucks"],
	"city_park": [&"reeds"],
}
# Index is the Tutorial/Challenges menu row, including the tutorial at zero.
const CHALLENGES := [
	"tutorial", "survival", "sharpshooter", "capture_the_fish", "acrobatics",
	"king_of_the_hill", "way_of_the_firefly", "cleaning_up", "kung_fu_juggling",
]
const SOLO_CUES := [
	&"tutorial", &"reeds", &"forest", &"groove", &"plucks",
	&"reeds", &"twang", &"plucks", &"twang",
]
const MENUS := [
	"title", "start", "menu", "main", "main_menu", "multiplayer", "challenges",
	"options", "mode", "level", "mode_select", "level_select", "mode_level_select",
	"settings", "fighter_select", "character_select", "select_character",
	"solo_challenges", "controller_menu", "controller_lobby", "controller_settings",
]

@export var bus: StringName = &"Master":
	set(value):
		bus = value
		for player in _players:
			player.bus = bus
@export_range(-60, 0) var volume_db := 0.0:
	set(value):
		volume_db = value
		if _active >= 0:
			_process(0.0)
var current_cue: StringName = &""
var _players: Array[AudioStreamPlayer] = []
var _active := -1
var _power := Vector2.ZERO
var _initial := Vector2.ZERO
var _fade_elapsed := 0.0
var _fade_seconds := 0.0
var _duck_db := 0.0
var _duck_start := 0.0
var _duck_target := 0.0
var _duck_time := 0.0
var _attack := 0.0
var _release := 0.0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for channel in ["A", "B"]:
		var player := AudioStreamPlayer.new()
		player.name = "Music" + channel
		add_child(player)
		_players.append(player)
	stop()
	# A bank can be an autoload, a sibling or part of a later arena.
	_connect_voice(get_node_or_null("/root/Voices"))
	_connect_voice(get_node_or_null("/root/VoiceBank"))
	_connect_voice(get_node_or_null("../VoiceBank"))
	get_tree().node_added.connect(_on_node_added)


func _connect_voice(bank: Node) -> void:
	if bank and bank.has_signal(&"duck_requested") and not bank.is_connected(&"duck_requested", _on_voice_duck):
		bank.connect(&"duck_requested", _on_voice_duck)


func _on_voice_duck(amount_db: float, attack: float, release: float) -> void:
	# Voices sends a positive depth. Older banks send a signed gain.
	duck(-absf(amount_db), attack, release)


func _on_node_added(node: Node) -> void:
	# Includes respawned solo opponents. Ignore signals in unrelated scenes.
	if node.name == &"VoiceBank" or node.name == &"Voices":
		if node.get_parent() == get_tree().root or get_parent().is_ancestor_of(node):
			_connect_voice(node)
	if node.has_signal(&"combat_cue") and get_parent().is_ancestor_of(node):
		if not node.is_connected(&"combat_cue", _on_impact):
			node.connect(&"combat_cue", _on_impact)


func _on_impact(kind: StringName, _point: Vector3) -> void:
	if kind in [&"hit", &"punch", &"kick", &"slam", &"ko", &"wall_slam", &"lightning_explosion", &"firefly_burst"]:
		duck(-2.0, 0.01, 0.10)


static func _key(value: StringName) -> String:
	return String(value).to_lower().replace(" ", "_")


## Pure selection. The stage name can be the UI label or the scene basename.
static func cue_for_stage(stage: StringName, match_counter: int) -> StringName:
	var key := _key(stage)
	if not STAGE_POOLS.has(key):
		return &""
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s/%d" % [key, match_counter]).hash()
	var pool: Array = STAGE_POOLS[key]
	return pool[rng.randi_range(0, pool.size() - 1)]


func play_match(stage: StringName, match_counter: int) -> StringName:
	return _transition(cue_for_stage(stage, match_counter), 0.22)


func play_challenge(row: int) -> StringName:
	if row < 0 or row >= SOLO_CUES.size():
		return &""
	return _transition(SOLO_CUES[row], 0.22)


## Returns the selected cue. Unknown screens return an empty name without
## interrupting playback. "loading" fades out the menu until the host calls
## play_match(). Skipping loading gives a direct menu-to-match crossfade.
func set_context(screen: StringName, stage: StringName = &"", match_counter := 0) -> StringName:
	var key := _key(screen)
	if key in MENUS:
		return _transition(&"menu", 0.85)
	match key:
		"editor", "character_editor", "xmb":
			return _transition(&"editor", 0.36)
		"match":
			return play_match(stage, match_counter)
		"results", "saving", "pause", "controls":
			return current_cue
		"loading":
			if current_cue != &"":
				_begin_fade(-1, 1.25)
				current_cue = &""
			return &""
	return play_challenge(CHALLENGES.find(key))


func _transition(cue: StringName, seconds: float) -> StringName:
	if cue == &"" or cue == current_cue:
		return cue
	var stream := load(MUSIC_PATH % cue) as AudioStreamOggVorbis
	if not stream:
		return &""
	# A third request during a fade takes the quieter channel. Start from
	# actual power so reversing an unfinished fade keeps the old music alive.
	var index := 0 if _power.x <= _power.y else 1
	for i in 2:
		if _players[i].stream == stream:
			index = i
			break
	var player := _players[index]
	if player.stream != stream:
		player.stop()
		player.stream = stream
		_power[index] = 0.0
		player.bus = bus
		player.volume_db = -80.0
		# Dummy's queue may not drain in fixed-FPS headless runs.
		if AudioServer.get_driver_name() != "Dummy":
			player.play()
	current_cue = cue
	_begin_fade(index, seconds if _power != Vector2.ZERO else 0.0)
	return cue


func _begin_fade(index: int, seconds: float) -> void:
	_active = index
	_initial = _power
	_fade_seconds = seconds
	_fade_elapsed = 0.0
	set_process(true)
	_process(0.0)


## One attenuation envelope for both channels. Pass negative dB, seconds.
## Re-trigger to extend a line. Small impacts cannot cancel a stronger duck.
func duck(amount_db := -9.0, attack_s := 0.025, release_s := 0.55) -> void:
	if current_cue == &"" or amount_db >= 0:
		return
	if amount_db > (_duck_target if _duck_time < _attack else _duck_db):
		return
	_duck_time = 0.0
	_duck_start = _duck_db
	_duck_target = maxf(-60.0, amount_db)
	_attack = maxf(0.0, attack_s)
	_release = maxf(0.0, release_s)
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	_fade_elapsed += delta
	_duck_time += delta
	if _duck_time < _attack:
		_duck_db = lerpf(_duck_start, _duck_target, _duck_time / _attack)
	elif _duck_time < _attack + _release:
		_duck_db = lerpf(_duck_target, 0.0, (_duck_time - _attack) / _release)
	else:
		_duck_db = 0.0
		_duck_target = 0.0
	var t := 1.0 if _fade_seconds <= 0 else minf(_fade_elapsed / _fade_seconds, 1.0)
	for i in 2:
		var player := _players[i]
		_power[i] = lerpf(_initial[i], 1.0 if i == _active else 0.0, t)
		if not player.stream:
			continue
		if t >= 1.0 and i != _active:
			player.stop()
			player.stream = null
			continue
		player.volume_db = maxf(-80.0, volume_db + _duck_db + linear_to_db(sqrt(_power[i])))
	if t >= 1.0 and _active < 0:
		stop()
	elif t >= 1.0 and _duck_target == 0.0:
		set_process(false)


func stop() -> void:
	set_process(false)
	for player in _players:
		player.stop()
		player.stream = null
	current_cue = &""
	_active = -1
	_power = Vector2.ZERO
	_duck_db = 0.0
	_duck_target = 0.0
	_attack = 0.0
	_release = 0.0


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	stop()
