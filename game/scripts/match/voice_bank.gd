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
var _posing := [false, false, false, false]
var _swinging := [false, false, false, false]
var _fish: PartyBall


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


func watch_objective(objective: Node) -> void:
	_fish = null
	if objective == null or objective.mode != "kiteball":
		return
	_watch_fish(objective.ball)
	# The rules replace the fish after every goal or out-of-bounds throw.
	objective.child_entered_tree.connect(_watch_fish)


func _watch_fish(child: Node) -> void:
	if child is PartyBall:
		_fish = child
		_fish.body_entered.connect(_on_fish_contact)


func _on_fish_contact(body: Node) -> void:
	if _fish.holder == null and _fish.is_thrown and body.has_meta("fighter"):
		play_voice(&"fish_slap", 0)


func track_actions(fighters: Array[Node]) -> void:
	if _muted:
		return
	# Free Pose and right-stick swings have no start sound. Only voice the edge.
	for fighter in fighters:
		var f := fighter as RagdollFighter
		if f == null:
			continue
		var id := f.player_id
		var pose := f.state == RagdollFighter.FighterState.FREE_POSE
		var swing := f.get_held_weapon() != null and f._last_intent.right_stick.length() > 0.18
		if swing and not _swinging[id]:
			play_voice(&"hiyah_2", id)
		elif pose and not _posing[id]:
			play_voice(&"taunt_laugh", id)
		_posing[id] = pose
		_swinging[id] = swing


func on_event(event: String, pos: Vector3, source: Node) -> void:
	if _muted:
		return
	if source == null:
		# PartyRules sends goal chimes and hard ball bounces directly.
		if event in ["plastic_clack", "block"] or (event == "meditate_chime" and is_instance_valid(_fish)):
			play_voice(&"fish_slap", 0)
		return
	if source is WeaponBase and event in ["whoosh", "plastic_clack"]:
		var wielder: Node = source.holder
		if event == "whoosh" and wielder == null:
			wielder = source.last_thrower
		if wielder is RagdollFighter and wielder.is_alive:
			play_voice(&"hiyah_2", wielder.player_id)
		return
	var f := source as RagdollFighter
	if f == null or not f.is_alive:
		return
	match event:
		"whoosh":
			# Jumps, flips and ledge releases also whoosh.
			if f.state == RagdollFighter.FighterState.ATTACKING:
				play_voice(&"hiyah_2" if f._attack_is_kick else &"hiyah_1", f.player_id)
			elif f.state == RagdollFighter.FighterState.SWINGING and f._swing_kick_active:
				play_voice(&"hiyah_2", f.player_id)
		"punch", "kick":
			if is_instance_valid(_fish) and _fish.last_thrower == f \
					and pos.distance_to(_fish.global_position) <= PartyBall.RADIUS + 0.2:
				play_voice(&"fish_slap", f.player_id)
		"chi_charge":
			# Additional orbs in the same Lightning Ball also emit charge sounds.
			if f.chi_system.is_charging_slam() or f.chi_system.ball_level == 1:
				play_voice(&"chi_yell", f.player_id)
		"firefly_dash", "lightning_throw", "slam_boom":
			play_voice(&"chi_yell", f.player_id)
		"meditate_chime":
			if f.chi_system.is_meditating():
				play_voice(&"chi_yell", f.player_id)


func celebrate(fighters: Array[Node], winner: int, pairs: bool) -> void:
	for f in fighters:
		if f is RagdollFighter and f.is_alive and (f.team_id if pairs else f.player_id) == winner:
			_remaining[f.player_id] = 0
			play_voice(&"taunt_laugh", f.player_id)


func play_voice(cue: StringName, player_id: int) -> bool:
	if _muted or _players.is_empty() or not is_inside_tree() or not can_process():
		return false
	if player_id < 0 or player_id >= PITCH.size() or not CLIPS.has(cue):
		return false
	var slot := FISH if cue == &"fish_slap" else player_id
	var player := _players[slot]
	var clip: AudioStreamWAV = CLIPS[cue]
	# A special can replace a regular shout. A KO takes precedence over both.
	var interrupt := cue == &"ko_groan" and player.stream != clip
	if cue == &"chi_yell" and player.stream != CLIPS[&"ko_groan"] and player.stream != clip:
		interrupt = true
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
	_posing.fill(false)
	_swinging.fill(false)
	for player in _players:
		player.stop()
