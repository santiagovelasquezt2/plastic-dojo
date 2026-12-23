extends SceneTree
## Run Jolt at the requested cadence. Compare repeated outcomes within that
## cadence only. The simulation suite compares cross-rate controller logs.
const MAIN = preload("res://scenes/main.tscn")
const MATCH = preload("res://scenes/matches/glade_match.tscn")
const STAGES := ["glade", "village", "city_park", "windmill", "lion_temple"]
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
var hz: int
var cases := 0
var failures := 0
var totals := [0, 0, 0, 0]
var winners := [0, 0, 0]
var states := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[BOT] FAIL ", label)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120] and root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "fixed FPS and Jolt")
	await physics_frame
	await _ownership()
	await _weapon("gold_pot", &"Throw prop")
	await _weapon("staff", &"Sweep")
	var first := await _round(0, 0)
	var replay := await _round(0, 0)
	_check(first == replay, "repeated match outcome %d vs %d" % [first, replay])
	for game in MODES.size():
		for seed_index in 10:
			if game == 0 and seed_index == 0:
				continue
			await _round(game, seed_index)
	print("[BOT] %d Hz points=%s winners (tie/P1/P2)=%s states=%s" % [hz, totals, winners, states.keys()])
	for game in MODES.size():
		_check(totals[game] > 0, "no score in " + MODES[game])
	_check(winners[1] > 0 and winners[2] > 0, "both seats must win")
	if not failures:
		print("[BOT] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _ownership() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	await process_frame
	var two_pads := Input.get_connected_joypads().size() >= 2
	_check(host.bot_seats == ([] if two_pads else [1]), "fill P2 only without a second pad")
	if two_pads:
		host.bot_seats.assign([1])
	host.bot_difficulty[1] = 3
	for launch in 2:
		host._start_match("Glade", "Capture the Fish", false, 30, 0, false)
		var arena := host.get_node("GladeMatch")
		for frame in 8:
			await physics_frame
		_check(arena.bot_enabled and arena._brains.keys() == [1] and arena._brains[1].difficulty == 3,
				"preserve human P1 and Expert P2 on launch %d" % launch)
		arena._finish()
		await process_frame
		await process_frame
	host.free()


func _weapon(item: String, expected: StringName) -> void:
	var arena := MATCH.instantiate()
	# Seed zero elects to seek the nearby item. Other seeds can pass it.
	arena.bot_seed = 0
	arena.bot_seats.assign([1])
	arena.bot_difficulty.assign([1, 4])
	root.add_child(arena)
	var prop: WeaponProp = load("res://scenes/props/%s.tscn" % item).instantiate()
	prop.position = arena.fighters[1].position + Vector3(.56, .35, 0)
	arena.add_child(prop)
	var picked := false
	var used := false
	for frame in 4 * hz:
		await physics_frame
		if is_instance_valid(prop) and prop.holder == arena.fighters[1]:
			picked = true
		if arena._brains.has(1) and arena._brains[1].state == expected:
			if expected == &"Sweep":
				used = arena._brains[1].sweep != Vector2.ZERO
			else:
				used = arena.fighters[1].action == &"throw" and not arena.fighters[1].held_prop
			if used:
				break
	_check(picked and used, "pick up and use " + item)
	arena.free()


func _round(game: int, seed_index: int) -> int:
	var arena := MATCH.instantiate()
	var stage: String = STAGES[seed_index % STAGES.size()]
	if stage != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.mode_name = MODES[game]
	arena.seconds = 5
	arena.damage_scoring = game == 0
	arena.bot_seed = seed_index
	arena.bot_seats.assign([0, 1])
	arena.bot_difficulty.assign([seed_index % 5, (seed_index * 3 + 2) % 5])
	root.add_child(arena)
	var label := "%s %s seed %d" % [stage, MODES[game], seed_index]
	var idle := [0, 0]
	var positions := [arena.fighters[0].pelvis.global_position, arena.fighters[1].pelvis.global_position]
	var hp := [100, 100]
	var samples := []
	var worst := 0
	for frame in hz * (arena.seconds + 1):
		await physics_frame
		if arena.mode.winner >= 0:
			break
		for i in 2:
			var fighter: ActiveRagdollFighter = arena.fighters[i]
			var pos := fighter.pelvis.global_position
			if arena._reset_delay > 0 or pos.distance_to(positions[i]) >= .28 or fighter.health != hp[i] or fighter.free_pose:
				positions[i] = pos
				hp[i] = fighter.health
				idle[i] = 0
			else:
				idle[i] += 1
			worst = maxi(worst, idle[i])
			if arena._brains.has(i):
				states[arena._brains[i].state] = true
			if frame % hz == hz - 1:
				samples.append([fighter.health, roundi(pos.x * 10), roundi(pos.y * 10)])
	var winner: int = arena.mode.winner
	var points: PackedInt32Array = arena.mode.scores
	print("[BOT] ", label, " ", points, " idle=", snappedf(float(worst) / hz, .01))
	_check(winner in [0, 1, 2], label + " timer")
	_check(worst < 3 * hz, label + " no movement or damage for 3 s")
	_check(maxi(points[0], points[1]) <= 50, label + " implausible score")
	totals[game] += points[0] + points[1]
	if winner >= 0:
		winners[winner] += 1
	cases += 1
	var outcome := hash([samples, points, winner])
	arena.free()
	return outcome
