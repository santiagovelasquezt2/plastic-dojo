extends SceneTree

const Sim = preload("res://scripts/ai/bot_sim.gd")
const Profiles = preload("res://scripts/ai/bot_profiles.gd")
const MODES := ["Deathmatch", "Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
const PAIRS := 200
var cases := 0
var failures := 0
var stalls := 0
var suicides := 0
var bot_count := 0
var bad_targets := 0
var scores := [0, 0, 0, 0, 0]
var wins := [0, 0, 0, 0, 0]
var points := [0, 0, 0, 0, 0]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[BOT] FAIL ", label)


func _run() -> void:
	_repeat()
	for higher in range(1, 5):
		for lower in higher:
			_duels(lower, higher)
	for level in 5:
		for rules in MODES.size():
			for seed_index in 48:
				var levels := [level, (seed_index + 1) % 5]
				if rules < 2:
					levels.append_array([(seed_index + 2) % 5, (seed_index + 3) % 5])
				var sim := Sim.new(seed_index, levels, MODES[rules], rules == 1)
				sim.run(135)
				_count(sim)
				for a in sim.actors:
					points[rules] += a.damage if rules < 2 else sim.points[a.seat]
	print("[BOT] wins=", wins, " damage=", scores, " mode totals=", points)
	print("[BOT] stalls=", stalls, " unforced falls=", suicides, "/", bot_count, " ally targets=", bad_targets)
	for level in 5:
		_check(points[level] > 0, "no progress " + MODES[level])
		_check(scores[level] > 0, "no damage " + Profiles.NAMES[level])
		if level > 0:
			_check(wins[level] > wins[level - 1], "tier wins " + Profiles.NAMES[level])
	_check(stalls == 0, "3 seconds without input while able to act")
	_check(suicides * 100 <= bot_count, "unforced fall rate above 1%")
	_check(bad_targets == 0, "attacked a teammate")
	if not failures:
		print("[BOT] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _count(sim: Sim) -> void:
	cases += 1
	stalls += sim.stalls
	suicides += sim.suicides
	bot_count += sim.actors.size()
	bad_targets += sim.bad_targets


func _duels(low: int, high: int) -> void:
	var won := 0
	var ties := 0
	for seed_index in PAIRS:
		var seat := seed_index % 2
		var levels := [high, low] if seat == 0 else [low, high]
		var sim := Sim.new(seed_index, levels)
		sim.run(180)
		_count(sim)
		for a in sim.actors:
			scores[levels[a.seat]] += a.damage
		var result: int = sim.actors[seat].hp - sim.actors[1 - seat].hp
		if result == 0:
			ties += 1
		elif result > 0:
			won += 1
			wins[high] += 1
		else:
			wins[low] += 1
	var label := "%s vs %s" % [Profiles.NAMES[high], Profiles.NAMES[low]]
	print("[BOT] ", label, " wins=", won, "/", PAIRS, " ties=", ties)
	var minimum := .8 if high == 3 and low == 0 else (.6 if high == 2 and low == 1 else .5)
	_check(won >= ceili(PAIRS * minimum), label + " win rate")


func _repeat() -> void:
	for rules in MODES.size():
		var hashes := []
		for hz in [60, 60, 120]:
			var sim := Sim.new(81, [0, 1, 2, 3], MODES[rules], rules == 1)
			sim.run(150, hz, true)
			hashes.append(sim.digest)
			_count(sim)
		_check(hashes[0] != 0 and hashes[0] == hashes[1] and hashes[0] == hashes[2],
			"action digests differ %s %s" % [MODES[rules], hashes])
