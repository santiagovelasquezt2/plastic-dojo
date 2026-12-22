extends SceneTree
## ./play.sh --headless --fixed-fps 60 --script res://tests/team_bot_matrix_test.gd [-- --long]
## Two scripted local seats, two live CPUs. Keep physics at 120 Hz at either display rate.

const MODES := ["four_way", "beacon", "kiteball", "ricochet"]
const HZ := 120
const IDLE_LIMIT := 10 * HZ

# Use the normal slot assignment, edge handling and match input loop without
# depending on which controllers happen to be plugged into the host.
class LocalSeats extends InputManager:
	var tick := 0

	func _connected_pads() -> Array[int]:
		return [2]

	func _classify_joypad(_id: int) -> String:
		return "xbox"

	func _read_device_serial(_id: int) -> String:
		return "matrix-pad"

	func update_slot_lightbar(_slot: int, _color: Color, _brightness := 1.0) -> void:
		pass

	func _poll_keyboard(slot: PlayerSlot) -> void:
		_play(slot, 1)

	func _poll_gamepad(slot: PlayerSlot, _delta: float) -> void:
		_play(slot, -1)

	func _play(slot: PlayerSlot, direction: int) -> void:
		var phase := tick + slot.slot_index * 17
		slot.intent.move.x = direction if tick < 70 else 0
		_apply_digital_buttons(slot, phase % 313 == 200, phase % 78 == 45,
			phase % 121 == 80, false, false, false, false)


var game := MatchManager.new()
var entities := Node3D.new()
var seats := LocalSeats.new()
var bodies: Array[RigidBody3D] = []
var label := ""
var failures := 0
var endings := 0
var winner := -2
var rows := []
var kos := Vector2i.ZERO
var goals := 0
var last_touch := -1
var seconds := 30
var rounds := 0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	# Also bound a suspended coroutine after an unexpected script error.
	if Engine.get_physics_frames() < MODES.size() * MatchManager.PAIR_ORDERS.size() * (seconds + 2) * HZ:
		return false
	printerr("[MATRIX] FAIL watchdog ", label)
	quit(2)
	return true


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("[MATRIX] FAIL ", label, " tick=", seats.tick, " ", message)
		failures += 1


func _on_ko(victim: Node, attacker: Node, cause: String) -> void:
	if attacker == victim or attacker not in game.fighters:
		return
	_check(attacker.team_id != victim.team_id, "friendly KO")
	if game.current_mode == "four_way" or (game.current_mode == "ricochet" and cause.begins_with("ricochet")):
		kos[attacker.team_id] += 1


func _fresh(mode: String, pairing: int) -> bool:
	endings = 0
	winner = -2
	rows = []
	kos = Vector2i.ZERO
	goals = 0
	last_touch = -1
	_check(game.state == MatchManager.MatchState.PLAYING and entities.can_process(), "inactive round")
	_check(game.pairs and game.pairing == pairing and game.current_mode == mode, "changed rules")
	_check(game.time_remaining == MatchManager.MATCH_DURATION_SEC, "clock reset")
	_check(game._respawn_timers.is_empty() and game._damage_accum.is_empty(), "stale timers or credit")
	_check(seats.get_slot_type(0) == "keyboard" and seats._slots[1].device_id == 2, "changed devices")
	_check(game.fighters.size() == 4 and get_nodes_in_group("fighters").size() == 4, "roster size")
	if game.fighters.size() != 4:
		return false
	var order: Array = MatchManager.PAIR_ORDERS[pairing]
	for i in 4:
		var f: RagdollFighter = game.fighters[order[i]]
		_check(f.player_id == order[i] and f.is_ai == (order[i] >= 2), "seat ownership")
		_check(f.team_id == (0 if i < 2 else 1) and f.is_ally(game.fighters[order[i ^ 1]]), "wrong ally")
		_check(f.is_alive and f.health == f.MAX_HEALTH and f.score == 0 and f.get_held_weapon() == null, "dirty fighter")
		_check(not f.get_ragdoll_bodies().is_empty(), "empty rig")
		f.ko_occurred.connect(_on_ko)
	_check(is_instance_valid(game.rules) == (mode != "four_way"), "objective missing or stale")
	if game.rules != null:
		var rules = game.rules
		_check(rules.mode == mode and rules.scores == 0 and rules.pad_owner == -1 and rules.credit == 0, "dirty objective")
		if mode in ["kiteball", "ricochet"]:
			_check(is_instance_valid(rules.ball) and rules.ball.holder == null and rules.ball.last_thrower == null
				and not rules.pass_ready and rules.cooldown == 0, "dirty serve")
	return true


func _totals(order: Array) -> Vector2i:
	return Vector2i(game.fighters[order[0]].score, game.fighters[order[2]].score)


func _sample(order: Array, previous: Vector2i) -> bool:
	for body in bodies:
		if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite():
			_check(false, "nonfinite body " + str(body.get_path()))
			return false
	for f: RagdollFighter in game.fighters:
		if not is_finite(f.health) or not is_finite(f.chi) or not f.get_focus_position().is_finite():
			_check(false, "nonfinite fighter P%d" % (f.player_id + 1))
			return false
	var scores := _totals(order)
	var delta := scores - previous
	_check(scores.x == game.fighters[order[1]].score and scores.y == game.fighters[order[3]].score, "split score")
	_check(delta.x >= 0 and delta.y >= 0, "score decreased")
	match game.current_mode:
		"four_way", "ricochet":
			_check(scores == kos, "score %s differs from credited KOs %s" % [scores, kos])
		"beacon":
			_check(scores.x + scores.y == game.rules.scores, "hill point count")
			if delta != Vector2i.ZERO:
				_check(delta.x + delta.y == 1 and game.rules.pad_owner == (0 if delta.x else 1), "hill owner")
		"kiteball":
			if delta != Vector2i.ZERO:
				goals += 1
				_check(delta.x + delta.y in [2, 3] and delta.x * delta.y == 0, "goal value")
				_check(last_touch in [0, 1] and delta[last_touch] > 0, "wrong scoring team")
				last_touch = -1
			_check(goals == game.rules.scores, "goal count")
	return true


func _result(scores: Vector2i) -> void:
	var expected := -1 if scores.x == scores.y else (0 if scores.x > scores.y else 1)
	_check(game.state == MatchManager.MatchState.FINISHED and game.time_remaining == 0, "clock did not finish")
	_check(endings == 1 and winner == expected, "winner %d expected %d endings=%d" % [winner, expected, endings])
	_check(rows.size() == 2, "missing rankings")
	for i in mini(2, rows.size()):
		var team := 1 - i if expected == 1 else i
		var rank := 1 if expected == -1 else i + 1
		_check(rows[i].pair and rows[i].player_id == team and rows[i].score == scores[team]
			and rows[i].rank == rank, "wrong ranking " + str(rows[i]))


func _log_stall(f: RagdollFighter) -> void:
	var details := "P%d state=%s pos=%s" % [f.player_id + 1,
		RagdollFighter.FighterState.keys()[f.state], f.get_focus_position()]
	if game.rules != null and is_instance_valid(game.rules.ball):
		var ball: PartyBall = game.rules.ball
		var holder := "loose" if ball.holder == null else "P%d" % (ball.holder.player_id + 1)
		details += " ball=%s holder=%s" % [ball.global_position, holder]
	printerr("[MATRIX] ", label, " tick=", seats.tick, " stalled ", details)


func _round(mode: String, pairing: int) -> void:
	var order: Array = MatchManager.PAIR_ORDERS[pairing]
	label = "%s P1+P%d" % [mode, order[1] + 1]
	var before := failures
	seed(861 + pairing)
	game._rng.seed = 72 + pairing
	game.pairing = pairing
	seats.tick = 0
	game.start_match(mode, 4, false, true)
	if not _fresh(mode, pairing):
		return
	game.time_remaining = seconds
	var scores := Vector2i.ZERO
	var anchors := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var idle := [0, 0, 0, 0]
	var dead := [0, 0, 0, 0]
	var max_idle := 0
	while game.state == MatchManager.MatchState.PLAYING and seats.tick < seconds * HZ + 4:
		await physics_frame
		seats.tick += 1
		if not _sample(order, scores):
			return
		var current := _totals(order)
		for f: RagdollFighter in game.fighters:
			var i := f.player_id
			dead[i] = 0 if f.is_alive else dead[i] + 1
			_check(dead[i] <= MatchManager.RESPAWN_DELAY_SEC * HZ + 2, "P%d missed respawn" % (i + 1))
			if not f.is_ai:
				continue
			# Holding the hill while earning points is intentional.
			var pos := f.get_focus_position()
			if not f.is_alive or pos.distance_to(anchors[i]) >= 0.2 or (mode == "beacon" and current[f.team_id] > scores[f.team_id]):
				anchors[i] = pos
				idle[i] = 0
			else:
				idle[i] += 1
				max_idle = maxi(max_idle, idle[i])
				if idle[i] == IDLE_LIMIT:
					_log_stall(f)
		scores = current
		if failures != before:
			return
	# Finish the round even after a stall to measure its duration and still
	# exercise the buzzer and both rematches.
	_check(max_idle < IDLE_LIMIT, "bot stalled for %d ticks" % max_idle)
	_check(abs(seats.tick - seconds * HZ) <= 2, "unexpected elapsed ticks")
	_check(scores.x + scores.y > 0, "no live points")
	_result(scores)
	print("[MATRIX] ", label, " ticks=", seats.tick, " score=", scores, " winner=", winner, " max_idle=", max_idle)
	game.award(game.fighters[0], 1)
	_check(_totals(order) == scores, "late award")

	# Exercise a positive draw and a decisive result even when Jolt contacts vary.
	for target in [Vector2i(2, 2), Vector2i(1, 3) if pairing == 1 else Vector2i(3, 1)]:
		var old := entities.get_children()
		seats.tick = 0
		game.restart_match()
		if not _fresh(mode, pairing):
			return
		game.award(game.fighters[order[1]], target.x)
		game.award(game.fighters[order[3]], target.y)
		game.time_remaining = 0.5 / HZ
		for step in 4:
			await physics_frame
		_check(old.all(func(node): return not is_instance_valid(node)), "retained prior entities")
		_check(_totals(order) == target, "teammate award")
		_result(target)
	rounds += 1


func _run() -> void:
	if "--long" in OS.get_cmdline_user_args():
		seconds = int(MatchManager.MATCH_DURATION_SEC)
	_check(Engine.physics_ticks_per_second == HZ, "physics rate")
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(entities)
	root.add_child(game)
	game.add_child(seats)
	game.configure(entities, null, null, seats)
	node_added.connect(func(node):
		if node is RigidBody3D:
			bodies.append(node)
	)
	node_removed.connect(func(node):
		# A strike can redirect an opponent's throw. Read the final touch
		# before the scored ball is freed, even if it was never carried.
		if node is PartyBall and not node.lethal:
			last_touch = node.last_thrower.team_id if is_instance_valid(node.last_thrower) else -1
		if node is RigidBody3D:
			bodies.erase(node)
	)
	game.match_ended.connect(func(id, rankings):
		endings += 1
		winner = id
		rows = rankings
	)
	for mode in MODES:
		for pairing in MatchManager.PAIR_ORDERS.size():
			await _round(mode, pairing)
			game.return_to_menu()
			await process_frame
			_check(game.state == MatchManager.MatchState.MENU and game.fighters.is_empty()
				and entities.get_child_count() == 0 and bodies.is_empty(), "menu cleanup")
	_check(rounds == MODES.size() * MatchManager.PAIR_ORDERS.size(), "incomplete matrix")
	print("[MATRIX] matches=", rounds, " rematches=", rounds * 2, " failures=", failures)
	quit(int(failures > 0))
