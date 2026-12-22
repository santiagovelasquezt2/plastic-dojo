class_name MatchManager
extends Node

signal match_started(mode: String)
signal match_ended(winner_id: int, rankings: Array)
signal hud_snapshot_updated(snapshot: Dictionary)
signal combo_popup(world_pos: Vector3, combo_count: int, color: Color)
signal pause_toggled(is_paused: bool)
signal status_message(text: String)

const PLAYER_COLORS: Array[Color] = [
	Color(0.184, 0.769, 0.310), # P1 Green #2FC44F
	Color(0.180, 0.525, 0.961), # P2 Blue #2E86F5
	Color(0.961, 0.780, 0.141), # P3 Yellow #F5C724
	Color(0.890, 0.224, 0.180), # P4 Red #E3392E
]

const SPAWN_POSITIONS: Array[Vector3] = [
	Vector3(-4.5, 1.3, 0.0),
	Vector3(4.5, 1.3, 0.0),
	Vector3(-1.5, 3.8, 0.0),
	Vector3(1.5, 3.8, 0.0),
]

const FIGHTER_SCENE_PATHS: Array[String] = [
	"res://scenes/fighter/ragdoll_fighter.tscn",
	"res://scenes/fighter/fighter.tscn",
]

const FIGHTER_SCRIPT_PATH := "res://scripts/physics/ragdoll_fighter.gd"
const INPUT_MANAGER_SCRIPT_PATH := "res://scripts/input/input_manager.gd"

const WEAPON_SCENES: Dictionary = {
	"staff": "res://scenes/weapons/staff.tscn",
	"nunchaku": "res://scenes/weapons/nunchaku.tscn",
	"shuriken": "res://scenes/weapons/shuriken.tscn",
	"clay_pot": "res://scenes/weapons/clay_pot.tscn",
	"weapon_crate": "res://scenes/weapons/weapon_crate.tscn",
	"noodle_box": "res://scenes/weapons/noodle_box.tscn",
	"chi_idol": "res://scenes/weapons/chi_idol.tscn",
}

const MATCH_DURATION_SEC: float = 180.0
const RESPAWN_DELAY_SEC: float = 3.0
const CRATE_DROP_INTERVAL_SEC: float = 14.0

enum MatchState { MENU, PLAYING, PAUSED, FINISHED }

var state: MatchState = MatchState.MENU
var current_mode: String = "deathmatch"
const PARTY := ["four_way", "beacon", "kiteball", "ricochet"]
const TEAM_COLORS := [Color("ff4936"), Color("368aff")]
# Seat order is stable for input. Only the team assignment and scoreboard move.
const PAIR_ORDERS := [[0, 2, 1, 3], [0, 3, 1, 2], [0, 1, 2, 3]]
const MODE_NAMES := {"deathmatch": "Deathmatch", "local_mp": "Deathmatch", "four_way": "Deathmatch",
	"beacon": "King of the Hill", "kiteball": "Capture the Fish", "ricochet": "Dodgeball"}
var teams := teams_for_pairing(0)
var pairing: int:
	get:
		return pairing_for_teams(teams)
	set(index):
		teams = teams_for_pairing(index)
var pairs := false
var rules: Node
var drill_index := 0
var club: RefCounted
var damage_scoring: bool = false
var ai_difficulty: int = 2 # 0=Dummy, 1=Easy, 2=Medium, 3=Hard
var time_remaining: float = MATCH_DURATION_SEC

var fighters: Array[Node] = []
var voice_bank := preload("res://scripts/match/voice_bank.gd").new()
var selecting_pad := -1
var _damage_accum: Dictionary = {}
var _respawn_timers: Dictionary = {}
var _spawned_props: Array[Node] = []
var _drop_timer: float = 6.0
var _hud_tick_accum: float = 0.0
var _rng := RandomNumberGenerator.new()

var _input_manager: Node = null
var _sfx_manager: SFXManager = null
var _camera: EntityFrameCamera = null
var _entities_root: Node3D = null


static func teams_for_pairing(index: int) -> Array:
	var roster := [0, 0, 0, 0]
	var order: Array = PAIR_ORDERS[index]
	roster[order[2]] = 1
	roster[order[3]] = 1
	return roster


static func pairing_for_teams(roster: Array) -> int:
	for index in PAIR_ORDERS.size():
		if teams_for_pairing(index) == roster:
			return index
	return -1  # Custom colors or an uneven team.


func _init() -> void:
	# A rules-only manager may be freed without ever entering the tree.
	voice_bank.name = "VoiceBank"
	add_child(voice_bank)


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS


func configure(entities_root: Node3D, camera: EntityFrameCamera, sfx_manager: SFXManager, input_manager: Node = null) -> void:
	_entities_root = entities_root
	_camera = camera
	if is_instance_valid(_sfx_manager):
		_sfx_manager.mute_changed.disconnect(voice_bank.set_muted)
	_sfx_manager = sfx_manager
	if _sfx_manager != null:
		_sfx_manager.mute_changed.connect(voice_bank.set_muted)
	voice_bank.set_muted(_sfx_manager == null or _sfx_manager.is_muted())
	_input_manager = input_manager
	_ensure_optional_helpers()


func _ensure_optional_helpers() -> void:
	if _input_manager == null and ResourceLoader.exists(INPUT_MANAGER_SCRIPT_PATH):
		var im_script := load(INPUT_MANAGER_SCRIPT_PATH) as Script
		if im_script != null:
			_input_manager = im_script.new()
			_input_manager.name = "InputManager"
			add_child(_input_manager)

	if _input_manager is InputManager:
		_input_manager.slot_disconnected.connect(_on_slot_disconnected)
		_input_manager.slot_connected.connect(_on_slot_connected)


func _on_slot_disconnected(slot: int) -> void:
	if slot >= fighters.size() or state not in [MatchState.PLAYING, MatchState.PAUSED]:
		return
	if fighters[slot].is_ai:
		return
	fighters[slot].release_controls()
	if (current_mode == "local_mp" or current_mode in PARTY):
		fighters[slot].is_ai = true
		status_message.emit("P%d disconnected. CPU playing until reconnect." % (slot + 1))


func _on_slot_connected(slot: int, device: String) -> void:
	if slot >= fighters.size() or state not in [MatchState.PLAYING, MatchState.PAUSED]:
		return
	if (current_mode == "local_mp" or current_mode in PARTY) or slot == 0:
		fighters[slot].release_controls()
		fighters[slot].is_ai = false
		status_message.emit("P%d connected (%s)" % [slot + 1, device])


func start_match(mode: String = "deathmatch", player_count: int = 2, rematch := false, team_play := false) -> void:
	pairs = team_play and mode in PARTY
	current_mode = mode
	state = MatchState.PLAYING
	get_tree().paused = false
	time_remaining = MATCH_DURATION_SEC
	_drop_timer = 5.0
	_hud_tick_accum = 0.0
	_damage_accum.clear()
	_respawn_timers.clear()

	if _camera != null:
		_camera.clear_spotlight()

	_clear_entities()

	if _input_manager is InputManager:
		if rematch:
			# Keep live device IDs and reserved slots across a Bluetooth reconnect.
			_input_manager.discard_menu_input()
		else:
			_input_manager.configure_players(mode == "local_mp" or mode in PARTY, selecting_pad, mode in PARTY, mode == "drill" and selecting_pad < 0)
	var total_slots := clampi(player_count, 2, 4)
	if mode in PARTY:
		total_slots = 4
	elif mode == "local_mp" and not rematch:
		total_slots = maxi(2, _detect_human_slots(4))
	elif mode == "sandbox":
		total_slots = 2

	for i in range(total_slots):
		var is_bot := _should_slot_be_ai(i, mode)
		var bot_level := 0 if (mode in ["sandbox", "drill"] and is_bot) else ai_difficulty
		_spawn_fighter(i, is_bot, bot_level)

	if mode == "drill":
		time_remaining = 60.0
		rules = load("res://scripts/match/solo_drills.gd").new()
		_entities_root.add_child(rules)
		rules.begin(self, drill_index)
	elif mode in ["beacon", "kiteball", "ricochet"]:
		rules = load("res://scripts/match/party_rules.gd").new()
		_entities_root.add_child(rules)
		rules.begin(self)

	voice_bank.watch_objective(rules.objective if mode == "drill" else rules)
	if _camera != null:
		if mode in ["kiteball", "ricochet"]:
			_camera.set_targets(fighters + rules.framing)
		else:
			_camera.set_targets(fighters)

	if _sfx_manager != null:
		_sfx_manager.music.set_playing_match(true)
		_sfx_manager.play_sfx("gong_start")

	match_started.emit(current_mode)
	_emit_hud_snapshot()


func restart_match() -> void:
	start_match(current_mode, maxi(2, fighters.size()), true, pairs)


func return_to_menu() -> void:
	state = MatchState.MENU
	if _sfx_manager != null:
		_sfx_manager.music.set_playing_match(false)
	get_tree().paused = false
	if _camera != null:
		_camera.clear_spotlight()
		_camera.set_targets([])
	_clear_entities()
	_emit_hud_snapshot()


func set_paused(paused: bool) -> void:
	if state != MatchState.PLAYING and state != MatchState.PAUSED:
		return
	state = MatchState.PAUSED if paused else MatchState.PLAYING
	get_tree().paused = paused
	if _input_manager is InputManager:
		_input_manager.discard_menu_input()
	pause_toggled.emit(paused)


func toggle_pause() -> void:
	if state == MatchState.PLAYING:
		set_paused(true)
	elif state == MatchState.PAUSED:
		set_paused(false)


func set_ai_difficulty(level: int) -> void:
	if current_mode == "drill":
		return
	ai_difficulty = clampi(level, 0, 3)
	for f in fighters:
		if is_instance_valid(f) and "is_ai" in f and bool(f.get("is_ai")):
			f.set("ai_level", ai_difficulty)
	var names := ["Dummy", "Easy", "Medium", "Hard"]
	status_message.emit("AI difficulty: %s" % names[ai_difficulty])


func cycle_ai_difficulty() -> int:
	set_ai_difficulty((ai_difficulty + 1) % 4)
	return ai_difficulty


func set_damage_scoring(enabled: bool) -> void:
	damage_scoring = enabled
	status_message.emit("Damage scoring: %s" % ("On" if enabled else "Off"))


func toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_F11:
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if key_ev.keycode == KEY_ESCAPE and (state == MatchState.PLAYING or state == MatchState.PAUSED):
			toggle_pause()
			get_viewport().set_input_as_handled()
			return
		if state == MatchState.PLAYING and current_mode == "sandbox":
			_handle_sandbox_key(key_ev.keycode)


func _handle_sandbox_key(keycode: Key) -> void:
	match keycode:
		KEY_1:
			spawn_prop("staff", Vector3(0.0, 5.5, 0.0))
			status_message.emit("Spawned Staff")
		KEY_2:
			spawn_prop("nunchaku", Vector3(0.0, 5.5, 0.0))
			status_message.emit("Spawned Nunchaku")
		KEY_3:
			spawn_prop("shuriken", Vector3(0.0, 5.5, 0.0))
			status_message.emit("Spawned Shuriken")
		KEY_4:
			var kind := "weapon_crate" if _rng.randf() < 0.5 else "clay_pot"
			spawn_prop(kind, Vector3(_rng.randf_range(-5.5, 5.5), 9.5, 0.0))
			status_message.emit("Dropped Crate or Pot")
		KEY_5:
			cycle_ai_difficulty()
		KEY_R:
			reset_all_fighters()
			status_message.emit("Reset fighters")


func reset_all_fighters() -> void:
	voice_bank.stop_all()
	_respawn_timers.clear()
	_damage_accum.clear()
	for i in range(fighters.size()):
		var f := fighters[i]
		if not is_instance_valid(f):
			continue
		var pos := SPAWN_POSITIONS[i % SPAWN_POSITIONS.size()]
		if f.has_method("reset_for_match"):
			f.call("reset_for_match", pos)
		elif f.has_method("respawn_at"):
			f.call("respawn_at", pos)
	if _sfx_manager != null:
		_sfx_manager.music.set_playing_match(true)
		_sfx_manager.play_sfx("gong_start")


func _physics_process(delta: float) -> void:
	if state != MatchState.PLAYING:
		return

	_drive_inputs(delta)
	if state != MatchState.PLAYING:
		return
	voice_bank.track_actions(fighters)
	_step_respawns(delta)
	if rules != null:
		rules.tick(delta)
	else:
		_step_prop_drops(delta)

	if current_mode != "sandbox":
		time_remaining = maxf(0.0, time_remaining - delta)
		if time_remaining <= 0.0:
			_finish_match()
			return

	_hud_tick_accum += delta
	if _hud_tick_accum >= 0.05:
		_hud_tick_accum = 0.0
		_emit_hud_snapshot()


func _drive_inputs(delta: float) -> void:
	if _input_manager != null and _input_manager.has_method("poll_inputs"):
		_input_manager.call("poll_inputs", delta)

	for i in range(fighters.size()):
		var f := fighters[i]
		if not is_instance_valid(f):
			continue
		var is_bot := bool(f.get("is_ai")) if ("is_ai" in f) else false
		var intent: Variant = null

		if is_bot and rules != null and current_mode != "drill":
			intent = rules.bot_intent(f, delta)
			if intent == null and current_mode == "ricochet":
				intent = f.bot_controller.compute_intent(f, delta)
		if not is_bot and _input_manager != null:
			if _input_manager.has_method("get_intent"):
				intent = _input_manager.call("get_intent", i)
			elif _input_manager.has_method("get_player_intent"):
				intent = _input_manager.call("get_player_intent", i)

		if intent != null:
			if "pause_pressed" in intent and bool(intent.get("pause_pressed")):
				toggle_pause()
				if intent.has_method("reset_edge_flags"):
					intent.call("reset_edge_flags")
				return
			if rules != null and current_mode != "drill":
				rules.charge_spare(f, intent)
			if f.has_method("apply_intent"):
				f.call("apply_intent", intent, delta)
			if intent.has_method("reset_edge_flags"):
				intent.call("reset_edge_flags")


# Fighters detect ring-outs, release held objects and credit recent attackers.
func _step_respawns(delta: float) -> void:
	var to_respawn: Array[int] = []
	for pid in _respawn_timers.keys():
		_respawn_timers[pid] = float(_respawn_timers[pid]) - delta
		if float(_respawn_timers[pid]) <= 0.0:
			to_respawn.append(int(pid))

	for pid in to_respawn:
		_respawn_timers.erase(pid)
		if pid >= 0 and pid < fighters.size() and is_instance_valid(fighters[pid]):
			var f := fighters[pid]
			var spawn_pos := SPAWN_POSITIONS[pid % SPAWN_POSITIONS.size()]
			if f.has_method("respawn_at"):
				f.call("respawn_at", spawn_pos)
			elif "is_alive" in f:
				f.set("is_alive", true)


func _step_prop_drops(delta: float) -> void:
	_drop_timer -= delta
	if _drop_timer > 0.0:
		return
	_drop_timer = CRATE_DROP_INTERVAL_SEC
	_prune_invalid_props()
	if _spawned_props.size() >= 6:
		return
	var drop_x := _rng.randf_range(-7.5, 8.5)
	var kind := "weapon_crate" if _rng.randf() < 0.6 else "clay_pot"
	spawn_prop(kind, Vector3(drop_x, 9.5, 0.0))


func spawn_prop(kind: String, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> Node:
	if _entities_root == null:
		return null
	var scene_path: String = String(WEAPON_SCENES.get(kind, ""))
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var prop := packed.instantiate()
	if prop == null:
		return null
	_entities_root.add_child(prop)
	if prop is Node3D:
		(prop as Node3D).global_position = Vector3(pos.x, pos.y, 0.0)
	if prop is RigidBody3D and vel != Vector3.ZERO:
		(prop as RigidBody3D).linear_velocity = Vector3(vel.x, vel.y, 0.0)
	if prop.has_signal("sfx_event"):
		prop.connect("sfx_event", _on_sfx_event.bind(prop))
	if prop.has_signal("spawn_requested"):
		prop.connect("spawn_requested", _on_spawn_requested)
	_spawned_props.append(prop)
	return prop


func _spawn_fighter(slot_id: int, is_bot: bool, bot_level: int) -> Node:
	if _entities_root == null:
		return null
	var fighter: Node = null
	for path in FIGHTER_SCENE_PATHS:
		if ResourceLoader.exists(path):
			var packed := load(path) as PackedScene
			if packed != null:
				fighter = packed.instantiate()
				break

	if fighter == null and ResourceLoader.exists(FIGHTER_SCRIPT_PATH):
		var script := load(FIGHTER_SCRIPT_PATH) as Script
		if script != null:
			fighter = script.new()

	if fighter == null:
		fighter = Node3D.new()
		fighter.set_meta("player_id", slot_id)

	fighter.name = "Fighter_P%d" % (slot_id + 1)
	_entities_root.add_child(fighter)

	var color := PLAYER_COLORS[slot_id % PLAYER_COLORS.size()]
	if club != null:
		fighter.club_parts = club.look(slot_id)
	if pairs:
		fighter.team_id = teams[slot_id]
		color = TEAM_COLORS[fighter.team_id]
	var spawn_pos := SPAWN_POSITIONS[slot_id % SPAWN_POSITIONS.size()]
	if fighter.has_method("setup"):
		fighter.call("setup", slot_id, color, spawn_pos, is_bot, bot_level)
		if fighter is RagdollFighter:
			fighter.add_child(preload("res://scripts/match/contact_shadow.gd").new())
	else:
		if fighter is Node3D:
			(fighter as Node3D).global_position = spawn_pos

	if fighter.has_signal("damaged"):
		fighter.connect("damaged", _on_fighter_damaged)
	if fighter.has_signal("ko_occurred"):
		fighter.connect("ko_occurred", _on_fighter_ko)
	if fighter.has_signal("juggle_hit"):
		fighter.connect("juggle_hit", _on_juggle_hit)
	if fighter.has_signal("sfx_event"):
		fighter.connect("sfx_event", _on_sfx_event.bind(fighter))
	if fighter.has_signal("spawn_requested"):
		fighter.connect("spawn_requested", _on_spawn_requested)

	fighters.append(fighter)
	return fighter


func award(fighter: Node, points: int) -> void:
	if state != MatchState.PLAYING or fighter not in fighters:
		return
	for member in fighters:
		if member == fighter or (pairs and member.team_id == fighter.team_id):
			member.score += points


func _on_fighter_damaged(victim: Node, amount: float, attacker: Node) -> void:
	if state != MatchState.PLAYING or victim not in fighters or amount <= 0.0:
		return
	if _camera != null and amount >= 12.0:
		_camera.add_shake(clampf(amount * 0.015, 0.12, 0.55))

	if rules == null and damage_scoring and attacker != victim and attacker in fighters and not victim.is_ally(attacker):
		var aid: int = attacker.team_id if pairs else attacker.player_id
		var acc: float = float(_damage_accum.get(aid, 0.0)) + amount
		# Fractional blast falloff can leave a full 10 HP a few ulps short.
		var pts := floori((acc + 1e-9) / 10.0)
		_damage_accum[aid] = maxf(0.0, acc - float(pts) * 10.0)
		if pts > 0 and "score" in attacker:
			award(attacker, pts)


func _on_fighter_ko(victim: Node, attacker: Node, _cause: String) -> void:
	if state != MatchState.PLAYING or victim not in fighters:
		return
	var vid := int(victim.get("player_id"))
	if _respawn_timers.has(vid):
		return
	_respawn_timers[vid] = RESPAWN_DELAY_SEC
	voice_bank.play_voice(&"ko_groan", vid)
	if _cause.begins_with("ricochet"):
		voice_bank.play_voice(&"fish_slap", vid)

	if attacker != victim and attacker in fighters and not victim.is_ally(attacker):
		if rules == null:
			award(attacker, 3 if damage_scoring else 1)
		elif current_mode == "ricochet" and _cause.begins_with("ricochet"):
			award(attacker, 1)

	if _camera != null:
		_camera.add_shake(0.45)
	_emit_hud_snapshot()


func _on_juggle_hit(attacker: Node, victim: Node, combo_count: int) -> void:
	if combo_count < 2 or victim == null or not is_instance_valid(victim):
		return
	var color := Color(1.0, 0.85, 0.2)
	if attacker != null and is_instance_valid(attacker) and "player_color" in attacker:
		color = Color(attacker.get("player_color"))
	combo_popup.emit(_get_fighter_focus(victim) + Vector3(0.0, 0.9, 0.0), combo_count, color)


func _on_sfx_event(event_name: String, world_pos: Vector3, source: Node = null) -> void:
	if state == MatchState.PLAYING:
		voice_bank.on_event(event_name, world_pos, source)
	if _sfx_manager != null:
		_sfx_manager.play_sfx(event_name, world_pos)
	if _camera != null and (event_name == "slam_boom" or event_name == "lightning_boom"):
		_camera.add_shake(0.55)


func _on_spawn_requested(kind: String, pos: Vector3, vel: Vector3) -> void:
	spawn_prop(kind, pos, vel)


func _finish_match() -> void:
	state = MatchState.FINISHED
	_entities_root.process_mode = Node.PROCESS_MODE_DISABLED
	_emit_hud_snapshot()
	var rankings := _build_rankings()
	var winner_id: int = -1 # Draws have no single spotlight target.
	var winner_node: Node = null
	if rankings.size() == 1 or (rankings.size() > 1 and rankings[1].rank != 1):
		winner_id = int(rankings[0]["player_id"])
		voice_bank.celebrate(fighters, winner_id, pairs)
		for f in fighters:
			if not pairs and is_instance_valid(f) and "player_id" in f and int(f.get("player_id")) == winner_id:
				winner_node = f
				break
	if winner_node is RagdollFighter and winner_node.is_alive:
		winner_node.celebrate()
	if _camera != null and winner_node != null and winner_node.is_alive:
		_camera.set_spotlight_target(winner_node)
	if _sfx_manager != null:
		_sfx_manager.play_sfx("gong_ko")
	match_ended.emit(winner_id, rankings)


func _build_rankings() -> Array:
	var rows: Array = []
	for i in range(fighters.size()):
		var f := fighters[i]
		if not is_instance_valid(f):
			continue
		var pid: int = int(f.get("player_id")) if ("player_id" in f) else i
		var score_val: int = int(f.get("score")) if ("score" in f) else 0
		var col: Color = Color(f.get("player_color")) if ("player_color" in f) else PLAYER_COLORS[pid % 4]
		var is_bot: bool = bool(f.get("is_ai")) if ("is_ai" in f) else false
		var label := "Player %d" % (pid + 1)
		if pairs:
			pid = f.team_id
			if teams.find(pid) != i:
				continue
			var roster := PackedStringArray()
			for slot in teams.size():
				if teams[slot] == pid:
					roster.append("P%d" % (slot + 1))
			label = ["Red  ", "Blue  "][pid] + " + ".join(roster)
		rows.append({
			"player_id": pid,
			"name": label,
			"pair": pairs,
			"score": score_val,
			"color": col,
			"is_ai": is_bot and not pairs,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.score == b.score:
			return a.player_id < b.player_id
		return int(a["score"]) > int(b["score"])
	)
	for i in rows.size():
		var tied: bool = i > 0 and rows[i].score == rows[i - 1].score
		rows[i].rank = rows[i - 1].rank if tied else i + 1
	return rows


func _emit_hud_snapshot() -> void:
	if _sfx_manager != null:
		var timed := current_mode != "sandbox" and state == MatchState.PLAYING
		_sfx_manager.music.set_countdown(time_remaining if timed else INF)
	var panels: Array = []
	var top_score: int = 0
	for f in fighters:
		if is_instance_valid(f) and "score" in f:
			top_score = maxi(top_score, int(f.get("score")))

	for i in range(fighters.size()):
		var f := fighters[i]
		if not is_instance_valid(f):
			continue
		var pid: int = int(f.get("player_id")) if ("player_id" in f) else i
		var hp: float = float(f.get("health")) if ("health" in f) else 100.0
		var chi_val: float = float(f.get("chi")) if ("chi" in f) else 0.0
		var score_val: int = int(f.get("score")) if ("score" in f) else 0
		var alive: bool = bool(f.get("is_alive")) if ("is_alive" in f) else true
		var is_bot: bool = bool(f.get("is_ai")) if ("is_ai" in f) else false
		var col: Color = Color(f.get("player_color")) if ("player_color" in f) else PLAYER_COLORS[pid % 4]
		var head_pos := _get_fighter_head(f)

		if current_mode == "drill" and i > 0:
			continue
		panels.append({
			"player_id": pid,
			"team": f.team_id if pairs else -1,
			"label": "P%d" % (pid + 1),
			"is_ai": is_bot,
			"color": col,
			"hp": hp,
			"max_hp": 100.0,
			"chi": chi_val,
			"score": score_val,
			"is_leader": top_score > 0 and score_val == top_score,
			"is_alive": alive,
			"head_pos": head_pos,
			"fighter": f,
		})

	if pairs:
		panels.sort_custom(func(a, b): return a.team < b.team or (a.team == b.team and a.player_id < b.player_id))
	hud_snapshot_updated.emit({
		"pairs": pairs,
		"mode": current_mode,
		"hint": rules.hint() if current_mode == "drill" and rules != null else "",
		"time_remaining": time_remaining,
		"panels": panels,
		"active": state == MatchState.PLAYING or state == MatchState.PAUSED,
	})


func _should_slot_be_ai(slot_id: int, mode: String) -> bool:
	if mode == "local_mp" or mode in PARTY:
		if _input_manager is InputManager:
			return not _input_manager.is_slot_connected(slot_id)
		return slot_id > Input.get_connected_joypads().size()
	return slot_id != 0


func _detect_human_slots(max_slots: int) -> int:
	if _input_manager is InputManager:
		return clampi(_input_manager.get_connected_human_slots().size(), 2, max_slots)
	var pads := Input.get_connected_joypads().size()
	return clampi(1 + pads, 2, max_slots)


func _get_fighter_focus(f: Node) -> Vector3:
	if f.has_method("get_focus_position"):
		return f.call("get_focus_position")
	if f is Node3D:
		return (f as Node3D).global_position
	return Vector3.ZERO


func _get_fighter_head(f: Node) -> Vector3:
	if f.has_method("get_head_position"):
		return f.call("get_head_position")
	return _get_fighter_focus(f) + Vector3(0.0, 0.9, 0.0)


func _clear_entities() -> void:
	voice_bank.stop_all()
	rules = null
	if _sfx_manager != null:
		_sfx_manager.stop_all()
	# Projectiles and short-lived effects also live here, outside the prop list.
	# Detach synchronously so a same-frame restart sees only the new fighters.
	if _entities_root != null:
		for entity in _entities_root.get_children():
			_entities_root.remove_child(entity)
			entity.queue_free()
		_entities_root.process_mode = Node.PROCESS_MODE_INHERIT
	fighters.clear()
	_spawned_props.clear()


func _prune_invalid_props() -> void:
	var alive_props: Array[Node] = []
	for p in _spawned_props:
		if is_instance_valid(p):
			alive_props.append(p)
	_spawned_props = alive_props
