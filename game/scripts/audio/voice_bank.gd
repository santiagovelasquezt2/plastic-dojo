class_name VoiceBank
extends Node
## One shared mixer. A match disables its children during the winner hold,
## so the cue clock and the ambience crossfade live outside the match.

signal duck_requested(amount_db: float, attack: float, release: float)
signal event_started(id: StringName, ticket: int, take: int)

const ROOT := "res://assets/audio/"
const ROOM_BUS := &"Dojo Voice Reflections"
const LIMIT := {"character": 4, "announcer": 1, "ui": 6, "sting": 3, "crowd": 2, "ambience": 2}
const FADE := 0.55
const HUM_BEGIN := 7938
const MEDALS := ["no_medal", "bronze", "silver", "gold", "plastic"]

@export var volume_db := -6.5
## Keep stage ambience beds quiet and delicate under loud screams/hits.
const BED_TRIM_DB := -1.5
@export var bus: StringName = &"Master"
# The footage has no confirmed spoken countdown, in-match MC or medal names.
@export var spoken_calls := false
var manifest := {}
var _rng := RandomNumberGenerator.new()
var _last := {}
var _next := {}
var _cache := {}
var _players: Array[AudioStreamPlayer] = []
var _active := {}
var _pending: Array[Dictionary] = []
var _beds := {}
var _stage := ""
var _serial := 0
var _bed_owner: Node
var _clock := 0.0
var _dummy := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"voice_bank")
	_dummy = AudioServer.get_driver_name() == "Dummy" and Engine.get_write_movie_path().is_empty()
	_setup_room()
	_rng.seed = 0x514F4943
	var data = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "voice/voice_manifest.json"))
	if data is Dictionary:
		manifest = data
	spoken_calls = spoken_calls or "--spoken-calls" in OS.get_cmdline_user_args()


func _setup_room() -> void:
	# The assets carry the diffuse mono return. Add just the two side
	# walls at playback so the direct sound and its onset stay centered.
	if bus != &"Master" or AudioServer.get_bus_index(ROOM_BUS) >= 0:
		return
	var side := AudioEffectDelay.new()
	side.dry = 1.0
	side.tap1_active = true
	side.tap1_delay_ms = 9.3
	side.tap1_level_db = -25.0
	side.tap1_pan = -0.83
	side.tap2_active = true
	side.tap2_delay_ms = 16.7
	side.tap2_level_db = -26.0
	side.tap2_pan = 0.83
	side.feedback_active = false
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, ROOM_BUS)
	AudioServer.set_bus_send(index, &"Master")
	AudioServer.add_bus_effect(index, side)


static func cue(id: StringName, ctx := {}) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		var bank := tree.root.get_node_or_null("Voices")
		if bank:
			return bank.play_event(id, ctx)
	return 0


func stream_for(id: StringName, take := 0) -> AudioStream:
	var entry: Dictionary = manifest.get(String(id), {})
	if entry.is_empty() or take < 0 or take >= int(entry.takes):
		return null
	var path: String = ROOT + entry.files[take]
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var clip := load(path) as AudioStream
	if not clip:
		return null
	if not entry.parts[take].is_empty() or entry.loop:
		clip = clip.duplicate()
	if clip is AudioStreamWAV:
		var pcm: PackedByteArray = clip.data
		for part in entry.parts[take]:
			var next := load(ROOT + part) as AudioStreamWAV
			if not next:
				return null
			pcm.append_array(next.data)
		if not entry.parts[take].is_empty():
			clip.data = pcm
		if entry.loop:
			clip.loop_begin = HUM_BEGIN
			clip.loop_end = pcm.size() >> 1
			clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif clip is AudioStreamOggVorbis:
		clip.loop = entry.loop
	_cache[path] = clip
	return clip


func _take(key: String, count: int) -> int:
	var last: int = _last.get(key, -1)
	if count <= 1:
		return 0
	var take := _rng.randi_range(0, count - (2 if last >= 0 else 1))
	if last >= 0 and take >= last:
		take += 1
	_last[key] = take
	return take


func _colour_index(value: Variant, seat: int) -> int:
	if value is int or value is float:
		return int(value)
	if value is Color:
		return roundi(value.h * 4)
	if value is String or value is StringName:
		var index := ["red", "blue", "green", "yellow"].find(String(value).to_lower())
		if index >= 0:
			return index
	return maxi(seat, 0)


## ctx may provide fighter (zero based), colour, priority, gain_db, delay_ms
## (overrides the measured offset) and owner (cancel if the scene exits).
## A positive ticket may still be preempted before its scheduled start.
func play_event(id: Variant, ctx: Variant = {}) -> int:
	if not (id is String or id is StringName) or not ctx is Dictionary:
		return 0
	var key := String(id)
	var entry: Dictionary = manifest.get(key, {})
	if entry.is_empty() or not is_inside_tree():
		return 0
	var actor := int(ctx.get("fighter", -1))
	var gate := key + "/" + str(actor) if entry.group == "character" else key
	if _clock + .00001 < _next.get(gate, 0.0):
		return 0
	var delay := maxf(0, ctx.get("delay_ms", entry.onset_offset_ms))
	var priority := int(ctx.get("priority", 1))
	var host = ctx.get("owner")
	if not _live(host):
		return 0
	_serial += 1
	var gain := float(ctx.get("gain_db", 0))
	if key == "score.bar" and _clock - _next.get(gate, -INF) < 280:
		gain -= 2
	var request := {"key": key, "group": entry.group, "actor": actor,
			"colour": _colour_index(ctx.get("colour"), actor), "priority": priority,
			"gain": gain, "at": _clock + delay,
			"owner": host, "ticket": _serial}
	_next[gate] = _clock + entry.retrigger_ms
	if delay > 0:
		_pending.append(request)
	elif not _start(request):
		_next.erase(gate)
		return 0
	return request.ticket


func _live(host: Variant) -> bool:
	return typeof(host) == TYPE_NIL or (typeof(host) == TYPE_OBJECT and
			is_instance_valid(host) and host is Node and host.is_inside_tree())


func has_ticket(ticket: int) -> bool:
	if ticket <= 0:
		return false
	if _active.has(ticket):
		return true
	for request in _pending:
		if request.ticket == ticket:
			return true
	return false


func _start(r: Dictionary) -> bool:
	var count := 0
	var lowest := -1
	for ticket in _active:
		var other: Dictionary = _active[ticket]
		if other.group != r.group:
			continue
		count += 1
		if r.group == "character" and r.actor >= 0 and other.actor == r.actor:
			lowest = ticket
			count = LIMIT.character
			break
		if lowest < 0 or other.priority < _active[lowest].priority:
			lowest = ticket
	if count >= LIMIT[r.group] and _active[lowest].priority > r.priority:
		return false
	var entry: Dictionary = manifest[r.key]
	var take := _take(r.key, int(entry.takes))
	var clip := stream_for(r.key, take)
	if not clip:
		return false
	if count >= LIMIT[r.group]:
		_release(lowest)
	var player := _acquire()
	player.stream = clip
	player.pitch_scale = entry.variants[posmod(r.colour, entry.variants.size())]
	player.volume_db = minf(0, volume_db + r.gain)
	player.bus = ROOM_BUS if bus == &"Master" and not entry.loop else bus
	r.player = player
	r.end = INF if entry.loop else _clock + clip.get_length() * 1000 / player.pitch_scale
	_active[r.ticket] = r
	if not _dummy:
		player.play()
	if r.group == "announcer" or r.key in ["voice.fall", "round.winner_hit"]:
		duck_requested.emit(2.0, .010, .180)
	event_started.emit(r.key, r.ticket, take)
	return true


func _acquire() -> AudioStreamPlayer:
	for player in _players:
		if player.stream == null:
			return player
	var player := AudioStreamPlayer.new()
	add_child(player)
	_players.append(player)
	return player


func _release(ticket: int) -> void:
	var player: AudioStreamPlayer = _active[ticket].player
	player.stop()
	player.stream_paused = false
	player.stream = null
	_active.erase(ticket)


func stop(ticket: int) -> void:
	if _active.has(ticket):
		var r: Dictionary = _active[ticket]
		if r.key == "effort.hum":
			r.end = minf(r.end, _clock + 80)
			r.priority = 0
		else:
			_release(ticket)
	else:
		for r in _pending:
			if r.ticket == ticket:
				_pending.erase(r)
				break


func stop_all() -> void:
	_pending.clear()
	for ticket in _active.keys():
		_release(ticket)
	_next.clear()
	stop_ambience(true)


func start_ambience(stage: String, host: Node = null) -> void:
	var key := "bed." + stage.to_snake_case().replace(" ", "_")
	if not manifest.has(key) or not manifest[key].loop:
		return
	_bed_owner = host
	if key == _stage:
		return
	var stream := stream_for(key)
	if not stream:
		return
	_stage = key
	if _beds.has(key):
		return
	var player := _acquire()
	player.stream = stream
	player.bus = bus
	player.pitch_scale = 1
	player.volume_db = -80
	_beds[key] = {"player": player, "level": 0.0}
	if not _dummy:
		player.play()


func stop_ambience(immediate := false, host: Node = null) -> void:
	if host != null and _bed_owner != host:
		return
	_bed_owner = null
	_stage = ""
	if immediate:
		_fade(1)


func _fade(step: float) -> void:
	for key in _beds.keys():
		var bed: Dictionary = _beds[key]
		bed.level = move_toward(bed.level, 1 if key == _stage else 0, step)
		bed.player.volume_db = volume_db + BED_TRIM_DB + linear_to_db(maxf(.0001, sin(bed.level * PI/2)))
		if bed.level <= 0:
			bed.player.stop()
			bed.player.stream = null
			_beds.erase(key)


func _physics_process(dt: float) -> void:
	_clock += dt * 1000
	if not _beds.is_empty():
		_fade(dt / FADE)
	for ticket in _active.keys():
		var r: Dictionary = _active[ticket]
		if not _live(r.owner):
			_release(ticket)
		elif r.end <= _clock or (not _dummy and not r.player.playing):
			_release(ticket)
		elif r.key == "effort.hum":
			r.player.stream_paused = get_tree().paused
			if r.end < INF:
				r.player.volume_db = volume_db + r.gain + linear_to_db((r.end - _clock) / 80.0)
	while not _pending.is_empty():
		var first := -1
		for i in _pending.size():
			if _pending[i].at <= _clock + .00001:
				first = i
				break
		if first < 0:
			break
		var r: Dictionary = _pending.pop_at(first)
		if _live(r.owner):
			_start(r)


func freeze_hums() -> void:
	for ticket in _active.keys():
		if _active[ticket].key == "effort.hum":
			stop(ticket)


func announce(word: String, delay_ms := 0, priority := 1, host: Node = null) -> int:
	if spoken_calls:
		return play_event("call." + word, {delay_ms = delay_ms, priority = priority, owner = host})
	return 0


func award(tier: int) -> void:
	if tier > 0 and tier < MEDALS.size():
		play_event("reward." + MEDALS[tier])
		announce(MEDALS[tier], 185)


func results(tier: int) -> void:
	if tier > 0 and tier < MEDALS.size():
		play_event("results." + MEDALS[tier])
	play_event(&"results.rattle")


func ready_voice(seat: int) -> void:
	play_event(&"menu.ready")
	var calls := ["voice.yeah", "voice.ready_roar", "voice.ready_giggle", "voice.ready_laugh"]
	play_event(calls[posmod(seat, 4)], {fighter = seat})
