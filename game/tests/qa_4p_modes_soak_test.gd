extends SceneTree
## Adversarial four-seat rules and scoring soak for all four modes.
## 1. Bench: the match script is stopped and the test owns every mode tick,
##    so windows, ties and last-tick events are exact at 60 and 120 Hz.
## 2. Live: the real match loop does KO, reset, expiry, reveal and exit.
## 3. Bots: four CPU seats, scoreboard invariants on every tick.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
const TEAMS := [0, 1, 0, 1]

var hz := 60
var dt := 1.0 / 60
var checks := 0
var failures := 0
var context := ""
var endings := 0
var bot_points := 0
var bot_kos := 0
var probe: Probe


class Probe extends Node:
	## Runs after the match has scored and redrawn the HUD for this tick.
	signal stepped

	func _physics_process(_dt: float) -> void:
		stepped.emit()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 30:
			printerr("[QA4P] FAIL %d Hz %s: %s" % [hz, context, label])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	dt = 1.0 / hz
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120], "supported physics rate")
	probe = Probe.new()
	probe.process_physics_priority = 1000
	root.add_child(probe)
	await physics_frame
	# Warm resource and voice caches before the leak baseline.
	for mode_name: String in MODES:
		var warm := await _bench(mode_name)
		await _drop(warm)
	var nodes := _node_count()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)

	await _deathmatch_ffa()
	await _deathmatch_damage()
	await _deathmatch_teams()
	await _hill_ffa()
	await _hill_teams()
	await _fish()
	await _dodgeball()
	await _tie_table()
	for mode_name: String in MODES:
		await _live(mode_name)
	for mode_name: String in MODES:
		for team: bool in [false, true]:
			await _soak(mode_name, team)

	context = "cleanup"
	for i in 2 * hz:
		if get_processed_tweens().is_empty():
			break
		await physics_frame
	await process_frame
	await process_frame
	_check(bot_points > 0 and bot_kos > 0, "bot soak exercised scoring (%d points, %d KO ticks)" % [bot_points, bot_kos])
	_check(_node_count() <= nodes, "leaked nodes %d -> %d" % [nodes, _node_count()])
	var bank := root.get_node("Voices")
	var voice_limit := 0
	for channel: int in bank.LIMIT.values():
		voice_limit += channel
	_check(bank.get_child_count() <= voice_limit, "voice pool %d over its %d channels" % [bank.get_child_count(), voice_limit])
	probe.free()
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "orphan nodes")
	_check(get_processed_tweens().is_empty(), "leaked tweens")
	if not failures:
		print("[QA4P] PASS %d Hz, %d checks, %d bot points, %d bot KO ticks" % [hz, checks, bot_points, bot_kos])
	quit(int(failures > 0))


# --- shared helpers ---------------------------------------------------------

## Nodes outside the shared voice mixer, which pools its players on demand.
func _node_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - root.get_node("Voices").get_child_count()

func _arena(mode_name: String, team := false, seconds := 60, limit := 0, damage := false,
		bots: Array[int] = []) -> Arena:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = 4
	arena.mode_name = mode_name
	arena.team = team
	arena.seconds = seconds
	arena.score_limit = limit
	arena.damage_scoring = damage
	arena.bot_seats.assign(bots)
	arena.bot_difficulty.assign([1, 2, 3, 4])
	arena.bot_seed = 11
	endings = 0
	root.add_child(arena)
	arena.mode.round_ended.connect(func(_w: int) -> void: endings += 1)
	return arena


func _bench(mode_name: String, team := false, seconds := 60, limit := 0, damage := false) -> Arena:
	var arena := _arena(mode_name, team, seconds, limit, damage)
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	return arena


func _drop(arena: Arena) -> void:
	arena.free()
	await process_frame


func _tick(arena: Arena, count := 1, resetting := false) -> bool:
	var ko := false
	for i in count:
		ko = arena.mode.tick(dt, resetting) or ko
	_audit(arena)
	return ko


func _hit(arena: Arena, attacker: int, victim: int, amount := 100) -> bool:
	var target := arena.fighters[victim]
	target.spawn_shield = 0
	return target.receive_hit(arena.fighters[attacker], amount, Vector3.UP, false)


func _scores(arena: Arena) -> Array:
	return Array(arena.mode.scores)


func _expect(arena: Arena, expected: Array, label: String) -> void:
	_check(_scores(arena) == expected, "%s: scores %s, expected %s" % [label, _scores(arena), expected])


## Fresh fighters and round state. Scores and the clock stay.
func _new_round(arena: Arena) -> void:
	var before := _scores(arena)
	var clock: int = arena.mode._remaining_ticks
	var old := arena.fighters.duplicate()
	arena._spawn_pair()
	_clean(arena, "round reset")
	for fighter: Variant in old:
		_check(not is_instance_valid(fighter), "old fighter freed")
	_check(_scores(arena) == before and arena.mode._remaining_ticks == clock, "reset keeps scores and clock")
	await physics_frame
	await physics_frame


func _clean(arena: Arena, label: String) -> void:
	var mode: Node = arena.mode
	_check(arena.fighters.size() == 4, label + " four fighters")
	for i in 4:
		var fighter := arena.fighters[i]
		_check(fighter.health == 100 and not fighter.holding_prop and not fighter.knocked_down
				and fighter.team == (mode.teams[i] if not mode.teams.is_empty() else -1), label + " fighter %d" % i)
		_check(mode._last_attacker[i] == -1 and mode._credit_left[i] == 0 and mode._hit_damage[i] == 0,
				label + " no stale credit %d" % i)
		_check(fighter.damaged_by.is_connected(mode._hit), label + " damage wired %d" % i)
	if &"holder" in mode:
		_check(mode.holder == -1 and mode._fraction == 0.0, label + " hill empty")
	if &"prop" in mode:
		_check(mode.carrier == -1 and mode.thrower == -1 and not mode.prop.freeze
				and mode.prop.global_position.distance_to(mode.origin) < .01, label + " prop home")


## Independent result oracle, run on every bench and soak tick.
func _audit(arena: Arena) -> void:
	var mode: Node = arena.mode
	var teams: Array = mode.teams
	var totals: Array[int] = []
	var groups: Array[int] = []
	for i in 4:
		_check(mode.scores[i] >= 0, "negative score seat %d" % i)
		groups.append(i if teams.is_empty() else int(teams[i]))
	for i in 4:
		var total := 0
		for j in 4:
			if groups[j] == groups[i]:
				total += mode.scores[j]
		totals.append(total)
		_check(mode.score_for(i) == total, "score_for seat %d" % i)
	if mode.winner < 0:
		_check(mode.winners.is_empty() and endings == 0, "no result while in play")
		_check(mode.remaining > 0 and (mode.limit <= 0 or totals.max() < mode.limit), "round should have ended")
		return
	var best: int = totals.max()
	var leaders := {}
	var expected: Array[int] = []
	for i in 4:
		if totals[i] == best:
			leaders[groups[i]] = true
			expected.append(i + 1)
		var above := {}
		for j in 4:
			if totals[j] > totals[i]:
				above[groups[j]] = true
		_check(mode.ranks[i] == above.size() + 1, "rank seat %d is %d" % [i, mode.ranks[i]])
	if leaders.size() > 1:
		expected.clear()
	_check(mode.winners == expected, "winners %s, expected %s" % [mode.winners, expected])
	_check(mode.winner == (0 if expected.is_empty() else expected[0]), "winner %d" % mode.winner)
	_check(endings == 1, "round_ended count %d" % endings)
	_check(mode.remaining == 0 or (mode.limit > 0 and best >= mode.limit), "ended early")


func _frozen(arena: Arena, label: String) -> void:
	var before := _scores(arena)
	var result: int = arena.mode.winner
	_hit(arena, 0, 1)
	_hit(arena, 3, 2)
	_check(not _tick(arena, 3) and _scores(arena) == before and arena.mode.winner == result
			and endings == 1, label + " frozen after the result")


# --- bench: deathmatch ------------------------------------------------------

func _deathmatch_ffa() -> void:
	context = "deathmatch ffa"
	var arena := await _bench("Deathmatch")
	_hit(arena, 0, 1)
	_hit(arena, 2, 3)
	_check(_tick(arena), "double KO reported")
	_expect(arena, [1, 0, 1, 0], "two KOs on one tick")
	_check(not _tick(arena, 3, true), "no repeat KO")
	_expect(arena, [1, 0, 1, 0], "dead fighters score once")

	await _new_round(arena)
	_hit(arena, 0, 1)
	_hit(arena, 1, 0)
	_tick(arena)
	_expect(arena, [2, 1, 1, 0], "mutual KO pays both")

	await _new_round(arena)
	arena.fighters[0].health = 0
	arena.fighters[3].health = 0
	_tick(arena)
	_expect(arena, [1, 1, 1, 0], "self KO costs one and stops at zero")

	await _new_round(arena)
	_hit(arena, 1, 2)
	_tick(arena)
	_expect(arena, [1, 2, 1, 0], "single KO")
	# Kill credit lasts two seconds of simulation, to the tick.
	for late: int in [0, 1]:
		await _new_round(arena)
		var before := _scores(arena)
		_hit(arena, 2, 3, 10)
		_tick(arena, 2 * hz - 1 + late)
		arena.fighters[3].health = 0
		_tick(arena)
		if late:
			before[3] = maxi(0, before[3] - 1)
		else:
			before[2] += 1
		_expect(arena, before, "credit window, late=%d" % late)

	await _new_round(arena)
	var start := _scores(arena)
	# The last hit owns the KO.
	_hit(arena, 0, 3, 10)
	_hit(arena, 1, 3, 10)
	arena.fighters[3].health = 0
	_tick(arena)
	start[1] += 1
	_expect(arena, start, "last hit takes credit")

	await _new_round(arena)
	start = _scores(arena)
	_hit(arena, 3, 0, 10)
	for seat: int in [0, 2]:
		arena.fighters[seat].pelvis.global_position.y = -3 * Fighter.H
	arena.fighters[0].knocked_down = true
	_tick(arena)
	start[3] += 1
	start[2] = maxi(0, start[2] - 1)
	_expect(arena, start, "launched ring out and own fall")
	_check(arena.fighters[0].health == 0 and arena.fighters[2].health == 0, "ring out is lethal")

	await _new_round(arena)
	start = _scores(arena)
	var clock: int = arena.mode._remaining_ticks
	_hit(arena, 0, 1)
	_check(not _tick(arena, 1, true), "no KO during a reset")
	_expect(arena, start, "reset delay does not score")
	_check(arena.mode._remaining_ticks == clock - 1, "clock runs during a reset")
	await _drop(arena)

	# Partial tie at the clock, with the levelling KO on the very last tick.
	arena = await _bench("Deathmatch", false, 2)
	_hit(arena, 0, 1)
	_tick(arena)
	await _new_round(arena)
	_tick(arena, 2 * hz - 2)
	_check(arena.mode.winner == -1 and arena.mode._remaining_ticks == 1, "one tick left")
	_hit(arena, 2, 3)
	_tick(arena)
	_expect(arena, [1, 0, 1, 0], "last tick KO counts")
	_check(arena.mode.winner == 0 and Array(arena.mode.ranks) == [1, 3, 1, 3], "two-way tie")
	_frozen(arena, "tie")
	await _drop(arena)

	# Two seats reach the limit together: seat order must not decide it.
	for order: Array in [[[0, 1], [2, 3]], [[2, 3], [0, 1]]]:
		arena = await _bench("Deathmatch", false, 60, 1)
		for pair: Array in order:
			_hit(arena, pair[0], pair[1])
		_tick(arena)
		_check(arena.mode.winner == 0 and arena.mode.remaining > 0, "limit tie %s" % [order])
		await _drop(arena)

	arena = await _bench("Deathmatch", false, 60, 2)
	_hit(arena, 3, 0)
	_hit(arena, 3, 1)
	_tick(arena)
	_check(arena.mode.winner == 4, "seat 4 wins on the limit")
	_frozen(arena, "limit")
	await _drop(arena)


func _deathmatch_damage() -> void:
	context = "deathmatch damage"
	var arena := await _bench("Deathmatch", false, 60, 0, true)
	_hit(arena, 0, 3, 6)
	_hit(arena, 1, 3, 7)
	_tick(arena)
	_expect(arena, [0, 0, 0, 0], "partial tens belong to each attacker")
	await _new_round(arena)
	_hit(arena, 0, 2, 6)
	_hit(arena, 1, 2, 3)
	_tick(arena)
	_expect(arena, [1, 1, 0, 0], "tens carry over a round reset")

	await _new_round(arena)
	_hit(arena, 2, 1, 5)
	arena.fighters[1].health -= 15
	_tick(arena)
	_expect(arena, [1, 1, 2, 0], "indirect damage follows the last attacker")

	await _new_round(arena)
	_hit(arena, 3, 0)
	_tick(arena)
	_expect(arena, [1, 1, 2, 13], "damage plus KO bonus")
	await _new_round(arena)
	arena.fighters[3].health = 0
	_tick(arena)
	_expect(arena, [1, 1, 2, 12], "self KO")
	arena.mode.remaining = dt
	_tick(arena)
	_check(arena.mode.winner == 4, "damage winner")
	await _drop(arena)


func _deathmatch_teams() -> void:
	context = "deathmatch teams"
	var arena := await _bench("Deathmatch", true)
	_check(arena.mode.teams == TEAMS, "pairs P1+P3 and P2+P4")
	_check(not _hit(arena, 0, 2) and arena.fighters[2].health == 100, "no friendly damage")
	_hit(arena, 0, 1)
	_hit(arena, 3, 2)
	_tick(arena)
	_expect(arena, [1, 0, 0, 1], "one KO each team")
	arena.mode.remaining = dt
	_tick(arena)
	_check(arena.mode.winner == 0 and arena.mode.winners.is_empty()
			and Array(arena.mode.ranks) == [1, 1, 1, 1], "team tie")
	await _drop(arena)

	# The limit counts the team total.
	arena = await _bench("Deathmatch", true, 60, 2)
	_hit(arena, 1, 0)
	_hit(arena, 3, 2)
	_tick(arena)
	_check(arena.mode.winner == 2 and arena.mode.winners == [2, 4]
			and Array(arena.mode.ranks) == [2, 1, 2, 1], "team limit win")
	_frozen(arena, "team")
	await _drop(arena)


# --- bench: king of the hill ------------------------------------------------

## Put the listed seats on the hill and all others clear of it, in the air.
func _stand(arena: Arena, seats: Array, posing: Array = []) -> void:
	var zone: Node3D = arena.mode.zone
	for i in 4:
		var fighter := arena.fighters[i]
		var on := i in seats
		fighter.grounded = on
		fighter.knocked_down = false
		fighter.free_pose = i in posing
		var x: float = (i - 1.5) * zone.width * .2 if on else zone.width * 2.0 + i
		fighter.pelvis.global_position = zone.to_global(Vector3(x, .795, 0))


func _hill_ffa() -> void:
	context = "hill ffa"
	var arena := await _bench("King of the Hill")
	var mode: Node = arena.mode
	_stand(arena, [0])
	_tick(arena, 2 * hz)
	_check(mode.holder == 0, "sole holder")
	_expect(arena, [5, 0, 0, 0], "2.5 points a second")
	_stand(arena, [1], [1])
	_tick(arena, 2 * hz)
	_expect(arena, [5, 10, 0, 0], "free pose doubles")
	for crowd: Array in [[0, 1], [2, 3], [0, 1, 2, 3], [0, 3]]:
		_stand(arena, crowd, crowd)
		_tick(arena, hz)
		_check(mode.holder == -1, "contested %s" % [crowd])
	_expect(arena, [5, 10, 0, 0], "contest pays nobody")

	# A broken hold must not bank its fraction.
	for i in 4:
		_stand(arena, [2])
		_tick(arena, hz / 5)
		_stand(arena, [2, 3])
		_tick(arena)
	_expect(arena, [5, 10, 0, 0], "fraction cleared by contest")

	for spoiler: String in ["airborne", "down", "held", "dead"]:
		_stand(arena, [2, 3])
		var other := arena.fighters[3]
		match spoiler:
			"airborne": other.grounded = false
			"down": other.knocked_down = true
			"held": other.held_by = arena.fighters[0]
			"dead": other.health = 0
		# Resolve ownership only, so the dead case is not scored as a KO.
		mode.play(dt)
		_check(mode.holder == 2, spoiler + " fighter cannot contest")
		other.held_by = null
		other.health = 100
	_stand(arena, [])
	_tick(arena)
	_check(mode.holder == -1, "empty hill")

	await _new_round(arena)
	mode.scores = PackedInt32Array([4, 10, 12, 0])
	_hit(arena, 0, 1)
	_hit(arena, 3, 2)
	_tick(arena)
	_expect(arena, [6, 8, 10, 2], "KO steals a fifth")
	await _new_round(arena)
	_hit(arena, 1, 0)
	_hit(arena, 0, 1)
	_tick(arena)
	_check(mode.scores[0] + mode.scores[1] + mode.scores[2] + mode.scores[3] == 26, "steals conserve points")
	await _new_round(arena)
	var before := _scores(arena)
	arena.fighters[2].health = 0
	_tick(arena)
	_expect(arena, before, "own fall costs nothing on the hill")
	await _drop(arena)

	# The same clock gives the same total at either rate.
	arena = await _bench("King of the Hill", false, 3)
	_stand(arena, [1])
	_tick(arena, 3 * hz)
	_expect(arena, [0, 7, 0, 0], "three second hold")
	_check(arena.mode.winner == 2, "hill winner at expiry")
	_frozen(arena, "hill")
	await _drop(arena)

	# Equal holds tie at the clock.
	arena = await _bench("King of the Hill", false, 4)
	_stand(arena, [0])
	_tick(arena, 2 * hz)
	_stand(arena, [3])
	_tick(arena, 2 * hz)
	_expect(arena, [5, 0, 0, 5], "equal holds")
	_check(arena.mode.winner == 0, "hill tie")
	await _drop(arena)


func _hill_teams() -> void:
	context = "hill teams"
	var arena := await _bench("King of the Hill", true)
	var mode: Node = arena.mode
	_stand(arena, [0, 2])
	_tick(arena, 2 * hz)
	_check(arena.mode.score_for(0) == 5 and mode.score_for(2) == 5, "one stream for two teammates")
	_stand(arena, [0, 2], [2])
	_tick(arena, 2 * hz)
	_check(mode.holder == 2 and mode.score_for(0) == 15, "either teammate's pose doubles once")
	_stand(arena, [0, 1, 2])
	_tick(arena, hz)
	_check(mode.holder == -1 and mode.score_for(0) == 15 and mode.score_for(1) == 0, "opponent contests a pair")
	# Handing over inside a team keeps the fraction.
	_stand(arena, [1])
	_tick(arena, hz / 5)
	_stand(arena, [3])
	_tick(arena, hz / 5)
	_check(mode.score_for(1) == 1, "team hand-over keeps the fraction")
	mode.remaining = dt
	_stand(arena, [])
	_tick(arena)
	_check(mode.winners == [1, 3], "team hill winners")
	await _drop(arena)


# --- bench: capture the fish ------------------------------------------------

func _grab(arena: Arena, seat: int) -> bool:
	var fighter := arena.fighters[seat]
	if arena.mode.carrier != seat:
		arena.mode.prop.global_position = fighter.pelvis.global_position + Vector3.UP * .2
	return arena.mode.handle_input(seat, &"grab", Vector2.ZERO)


## Sweep the live fish through the basket frame, then run one mode tick.
func _sweep_basket(arena: Arena, from: Vector3, to: Vector3) -> void:
	var basket: Node3D = arena.mode.basket
	arena.mode.previous = basket.to_global(from)
	arena.mode.prop.global_position = basket.to_global(to)
	_tick(arena)


func _dunk(arena: Arena, seat: int) -> void:
	# Reference takes the fish out of play after a goal: it is gone for 2.5 s and
	# then falls back from the sky (f7fM3VLyGVg frames 2351-2466, 2751-2867).
	if arena.mode.fish_away():
		_check(not _grab(arena, seat) and arena.mode.carrier == -1, "no grab while the fish is away")
		for i in 4 * hz:
			if not arena.mode.fish_away():
				break
			_tick(arena)
		_check(not arena.mode.fish_away(), "the fish comes back after a goal")
	_check(_grab(arena, seat), "seat %d grabs the fish" % seat)
	_check(_grab(arena, seat) and arena.mode.thrower == seat, "deliberate drop keeps credit")
	_sweep_basket(arena, Vector3(0, .3, 0), Vector3(0, -.3, 0))


func _fish() -> void:
	context = "fish ffa"
	var arena := await _bench("Capture the Fish")
	var mode: Node = arena.mode
	_check(_grab(arena, 0), "first grab wins")
	for seat: int in [1, 2, 3]:
		_check(not _grab(arena, seat) and mode.carrier == 0, "no double carry by seat %d" % seat)
	mode.reset_prop()
	_check(not arena.fighters[0].holding_prop, "reset frees the carrier's hand")
	for seat in 4:
		_dunk(arena, seat)
		_check(mode.scores[seat] == 10 and mode.thrower == -1 and mode.carrier == -1
				and mode.prop.global_position.distance_to(mode.origin) < .01, "dunk %d scores and resets" % seat)
		_sweep_basket(arena, Vector3(0, .3, 0), Vector3(0, -.3, 0))
	_expect(arena, [10, 10, 10, 10], "a dunk scores once")

	var misses := {
		"upward": [Vector3(0, -.3, 0), Vector3(0, .3, 0)],
		"wide": [Vector3(mode.basket.radius + .1, .3, 0), Vector3(mode.basket.radius + .1, -.3, 0)],
		"short": [Vector3(0, .9, 0), Vector3(0, .1, 0)],
	}
	for miss: String in misses:
		_grab(arena, 1)
		_grab(arena, 1)
		_sweep_basket(arena, misses[miss][0], misses[miss][1])
		_expect(arena, [10, 10, 10, 10], miss + " shot")
		mode.reset_prop()

	_grab(arena, 2)
	_hit(arena, 3, 2, 10)
	_tick(arena)
	_check(mode.carrier == -1 and mode.thrower == -1 and not arena.fighters[2].holding_prop, "hit knocks the fish loose")
	_sweep_basket(arena, Vector3(0, .3, 0), Vector3(0, -.3, 0))
	_expect(arena, [10, 10, 10, 10], "a fumble earns nothing")

	await _new_round(arena)
	_grab(arena, 2)
	_hit(arena, 0, 2)
	_tick(arena)
	_check(mode.carrier == -1, "KO releases the fish")
	# f7fM3VLyGVg research frames 0007 to 0009 and 0013: a KO takes P2 from 10
	# to 13. gYKXwta95RE 318 s shows 33.
	_expect(arena, [13, 10, 10, 10], "a KO is worth 3 in fish")
	_grab(arena, 1)
	await _new_round(arena)

	# A dunk on the last tick beats the clock and takes the lead.
	mode.remaining = 1.0
	_tick(arena, hz - 1)
	_dunk(arena, 2)
	_expect(arena, [13, 10, 20, 10], "buzzer dunk")
	_check(mode.winner == 3 and mode.remaining == 0 and Array(mode.ranks) == [2, 3, 1, 3], "buzzer winner")
	_frozen(arena, "fish")
	await _drop(arena)

	context = "fish teams"
	arena = await _bench("Capture the Fish", true)
	_dunk(arena, 0)
	_dunk(arena, 1)
	_dunk(arena, 2)
	_dunk(arena, 3)
	arena.mode.remaining = dt
	_tick(arena)
	_check(arena.mode.winner == 0 and arena.mode.score_for(0) == 20 and arena.mode.score_for(1) == 20, "team dunk tie")
	await _drop(arena)

	arena = await _bench("Capture the Fish", true, 60, 20)
	_dunk(arena, 3)
	_check(arena.mode.winner == -1, "half way to the team limit")
	_dunk(arena, 1)
	_check(arena.mode.winner == 2 and arena.mode.winners == [2, 4], "two teammates reach the limit")
	await _drop(arena)


# --- bench: dodgeball -------------------------------------------------------

func _throw(arena: Arena, seat: int) -> void:
	_check(_grab(arena, seat), "seat %d picks up the ball" % seat)
	arena.fighters[seat].prop_thrown.emit(Vector3.RIGHT)
	_check(arena.mode.thrower == seat and arena.mode.is_armed() and arena.mode.carrier == -1, "ball is live")


## Carry the live ball across one fighter for one tick.
func _cross(arena: Arena, target: int) -> bool:
	var fighter := arena.fighters[target]
	fighter.spawn_shield = 0
	var at := fighter.pelvis.global_position
	var side := Vector3.RIGHT * signf(arena.mode.prop.linear_velocity.x) * .3
	arena.mode.previous = at - side
	arena.mode.prop.global_position = at + side
	return _tick(arena)


func _dodgeball() -> void:
	context = "dodgeball ffa"
	var arena := await _bench("Dodgeball")
	var mode: Node = arena.mode
	_throw(arena, 0)
	_check(_cross(arena, 1) and arena.fighters[1].health == 0, "ball eliminates")
	_expect(arena, [5, 0, 0, 0], "ball KO is five")
	_check(not _cross(arena, 1), "a dead fighter cannot be hit twice")
	_expect(arena, [5, 0, 0, 0], "no second award")

	# One long sweep takes two fighters on the same tick.
	await _new_round(arena)
	_throw(arena, 0)
	var first := arena.fighters[1]
	var second := arena.fighters[2]
	first.spawn_shield = 0
	second.spawn_shield = 0
	mode.previous = second.pelvis.global_position
	mode.prop.global_position = first.pelvis.global_position
	_tick(arena)
	_check(first.health == 0 and second.health == 0 and arena.fighters[0].health == 100, "double ball hit")
	_expect(arena, [15, 0, 0, 0], "two ball KOs on one tick")
	mode.scores = PackedInt32Array([10, 0, 0, 0])

	await _new_round(arena)
	_throw(arena, 1)
	_hit(arena, 2, 3)
	_cross(arena, 0)
	_expect(arena, [10, 5, 1, 0], "ball KO and melee KO on one tick")

	# Your own ball costs five, not below zero: J9Au 70 s, 10 to 5; GDZt 120 s, 95 to 90.
	mode.scores = PackedInt32Array([10, 5, 11, 0])
	await _new_round(arena)
	_throw(arena, 2)
	mode.prop.linear_velocity.x = -mode.prop.linear_velocity.x
	# Melee credit on the thrower must not turn the own goal into a point.
	_hit(arena, 1, 2, 10)
	_cross(arena, 2)
	_check(arena.fighters[2].health == 0, "a rebound can hit the thrower")
	_expect(arena, [10, 5, 6, 0], "own rebound costs the thrower five and pays nobody")

	mode.scores = PackedInt32Array([10, 5, 1, 0])
	await _new_round(arena)
	_throw(arena, 2)
	mode.prop.linear_velocity.x = -mode.prop.linear_velocity.x
	_cross(arena, 2)
	_expect(arena, [10, 5, 0, 0], "own rebound stops at zero")

	await _new_round(arena)
	_throw(arena, 0)
	var guard := arena.fighters[3]
	guard.action = &"guard"
	guard.frame = 3
	guard.facing = -int(signf(mode.prop.linear_velocity.x))
	_cross(arena, 3)
	_check(guard.health == 100 and mode.thrower == 3, "guard takes possession")
	_cross(arena, 0)
	_check(arena.fighters[0].health == 0, "returned ball hits")
	_expect(arena, [10, 5, 0, 5], "guarding seat scores the return")

	await _new_round(arena)
	_throw(arena, 0)
	mode.prop.linear_velocity = Vector3.RIGHT * 2.9
	_cross(arena, 1)
	_check(mode.thrower == -1 and arena.fighters[1].health == 100, "slow ball is harmless")

	# Last tick ball KO, levelling seats 1 and 2 for a tie.
	await _new_round(arena)
	mode.scores = PackedInt32Array([10, 5, 1, 5])
	mode.remaining = dt
	_throw(arena, 1)
	_cross(arena, 2)
	_expect(arena, [10, 10, 1, 5], "buzzer ball KO")
	_check(mode.winner == 0 and Array(mode.ranks) == [1, 1, 4, 3], "dodgeball tie")
	_frozen(arena, "dodgeball")
	await _drop(arena)

	context = "dodgeball teams"
	arena = await _bench("Dodgeball", true, 60, 10)
	_throw(arena, 1)
	_cross(arena, 3)
	_check(arena.fighters[3].health == 100, "ball passes a teammate")
	_cross(arena, 0)
	_check(arena.mode.winner == -1, "five of ten")
	await _new_round(arena)
	_throw(arena, 3)
	_cross(arena, 2)
	_check(arena.mode.winner == 2 and arena.mode.winners == [2, 4], "team ball limit")
	await _drop(arena)


## Every tie shape of four seats, free-for-all and teams, at the buzzer.
func _tie_table() -> void:
	context = "tie table"
	var arena := await _bench("Deathmatch")
	var mode: Node = arena.mode
	for team: bool in [false, true]:
		mode.teams.assign(TEAMS if team else [])
		for code in 81:
			mode.scores = PackedInt32Array([code % 3, code / 3 % 3, code / 9 % 3, code / 27])
			mode.winner = -1
			mode.winners.clear()
			mode.remaining = dt
			endings = 0
			_tick(arena)
	await _drop(arena)


# --- live match loop --------------------------------------------------------

func _live(mode_name: String) -> void:
	context = "live " + mode_name
	var arena: Arena = MATCH.instantiate()
	arena.player_count = 4
	arena.mode_name = mode_name
	arena.seconds = 30
	var finished := [0]
	arena.finished.connect(func() -> void: finished[0] += 1)
	endings = 0
	root.add_child(arena)
	arena.mode.round_ended.connect(func(_w: int) -> void: endings += 1)
	var mode: Node = arena.mode
	for i in hz:
		await physics_frame

	match mode_name:
		"Deathmatch":
			_hit(arena, 0, 1)
			_hit(arena, 2, 3)
			await physics_frame
			await physics_frame
			_expect(arena, [1, 0, 1, 0], "live double KO")
		"King of the Hill":
			# 4Rph 1-10 s: P3 starts on the upper deck, which is Glade's hill.
			_check(mode.holder == 2 and mode.scores[2] >= 2, "seat 3 opens on the hill and holds it")
		"Capture the Fish":
			_grab(arena, 0)
			_grab(arena, 0)
			mode.previous = mode.basket.to_global(Vector3(0, .25, 0))
			mode.prop.global_position = mode.previous
			mode.prop.linear_velocity = Vector3.DOWN * 4
			for i in hz:
				await physics_frame
				if mode.scores[0] > 0:
					break
			_expect(arena, [10, 0, 0, 0], "live dunk under physics")
		"Dodgeball":
			_grab(arena, 0)
			var from := arena.fighters[0].hand_position()
			var target := 1
			for i in [2, 3]:
				if arena.fighters[i].pelvis.global_position.distance_to(from) \
						< arena.fighters[target].pelvis.global_position.distance_to(from):
					target = i
			arena.fighters[0].prop_thrown.emit((arena.fighters[target].pelvis.global_position - from).normalized())
			for i in hz:
				await physics_frame
				if mode.scores[0] > 0:
					break
			_expect(arena, [5, 0, 0, 0], "live ball KO under physics")

	# A KO returns that seat alone in every mode, as reference does (4RphqKqOZOE
	# 33-38 s). Everyone still standing keeps playing.
	var scored := _scores(arena)
	var old: Fighter = arena.fighters[3]
	if old.health > 0:
		old.health = 0
		await physics_frame
		await physics_frame
		scored = _scores(arena)
	_check(arena._respawn_ticks[3] > 0 and arena._reset_delay == 0, "KO starts that seat's wait, not a reset")
	var standing := {}
	var health := {}
	for i in 3:
		if arena.fighters[i].health > 0:
			standing[i] = arena.fighters[i]
			health[i] = arena.fighters[i].health
	_check(standing.size() >= 2, "at least two are still standing")
	for i in 4 * hz:
		if arena._respawn_ticks.count(0) == 4:
			break
		await physics_frame
		# The ball is still live and can come back off a wall to its thrower. That costs him
		# five and his fighter (J9Au 70 s). Nothing else may knock anybody out here.
		for seat: int in standing.keys():
			if arena.fighters[seat].health <= 0:
				_check(mode_name == "Dodgeball" and seat in mode._self_hit_victims, "seat %d fell to his own ball" % seat)
				standing.erase(seat)
				scored[seat] = maxi(0, scored[seat] - 5)
	_check(arena._respawn_ticks.count(0) == 4 and not is_instance_valid(old), "KO'd fighter respawned")
	for i in 4:
		var fighter := arena.fighters[i]
		_check(fighter.health > 0 and not fighter.holding_prop, "live fighter, seat %d" % i)
		if i in standing:
			_check(fighter == standing[i], "standing seat %d is not replaced" % i)
			_check(fighter.health == health[i], "standing seat %d is not hurt by the KO" % i)
		else:
			_check(fighter.health == 100 and fighter.spawn_shield > 0, "fresh seat %d" % i)
	if &"prop" in mode:
		_check(mode.carrier == -1 and mode.thrower != 3, "KO'd seat keeps no claim on the prop")
		# Play went on, so the ball may still be rolling. It must go dead by itself.
		for i in 3 * hz:
			if mode.thrower == -1:
				break
			await physics_frame
		_check(mode.thrower == -1, "live prop goes dead")
	for i in 4:
		# The hill keeps paying whoever still holds it after the respawn.
		_check(mode.scores[i] >= scored[i] and (mode_name == "King of the Hill" or mode.scores[i] == scored[i]),
				"score survives the reset, seat %d" % i)
		_check(arena.hud.scores[i] == mode.score_for(i), "HUD score %d" % i)

	mode.remaining = .25
	for i in hz:
		await physics_frame
		if mode.winner >= 0:
			break
	_check(mode.winner >= 0 and mode.remaining == 0, "live expiry")
	_audit(arena)
	var final := _scores(arena)
	for i in 5 * hz:
		if finished[0]:
			break
		await physics_frame
	_check(arena.hud.result == mode.winner, "result revealed")
	_check(finished[0] == 1 and endings == 1 and _scores(arena) == final, "one exit, one result, frozen scores")
	await _drop(arena)


# --- bot soak ---------------------------------------------------------------

func _soak(mode_name: String, team: bool) -> void:
	context = "bots %s%s" % [mode_name, " teams" if team else ""]
	var arena := _arena(mode_name, team, 4, 0, mode_name == "Deathmatch" and team, [0, 1, 2, 3])
	var mode: Node = arena.mode
	var last := _scores(arena)
	var waiting := [false, false, false, false]
	var own_ball: Array = [] # seats that their own throw had hit by the last tick
	for tick in 5 * hz:
		await probe.stepped
		var now := _scores(arena)
		_audit(arena)
		var sum := 0
		var last_sum := 0
		for i in 4:
			var change: int = now[i] - last[i]
			sum += now[i]
			last_sum += last[i]
			bot_points += maxi(0, change)
			match mode_name:
				"Deathmatch":
					_check(change >= -1, "only a self KO may cost a point, got %d" % change)
				"Capture the Fish":
					# One goal at most a tick, and three for each rival knocked out.
					_check(change in [0, 3, 6, 9, 10, 13, 16, 19], "fish step %d" % change)
				"Dodgeball":
					var own: bool = i in own_ball or i in mode._self_hit_victims
					_check(change >= 0 or (change >= -5 and own and arena.fighters[i].health == 0),
							"ball score fell %d, own ball %s: only an own ball may cost five" % [change, own])
			_check(arena.hud.scores[i] == mode.score_for(i), "HUD score %d" % i)
			var fighter := arena.fighters[i]
			_check(fighter.pelvis.global_position.is_finite() and fighter.pelvis.linear_velocity.is_finite(), "finite body %d" % i)
		if mode_name == "King of the Hill":
			_check(sum >= last_sum, "hill total fell")
		if &"carrier" in mode:
			var hands := 0
			for fighter in arena.fighters:
				hands += int(fighter.holding_prop)
			if mode.winner < 0:
				_check(hands == int(mode.carrier >= 0), "carrier and hands disagree")
		for i in 4:
			var down: bool = arena._respawn_ticks[i] > 0
			bot_kos += int(down and not waiting[i] and mode.winner < 0)
			waiting[i] = down
		if mode_name == "Dodgeball":
			own_ball = mode._self_hit_victims.duplicate()
			for i: int in mode._ball_kills:
				if mode._ball_kills[i]:
					own_ball.append(i)
		last = now
		if mode.winner >= 0:
			break
	_check(mode.winner >= 0 and mode.remaining == 0 and endings == 1, "bot round reaches expiry")
	await _drop(arena)
