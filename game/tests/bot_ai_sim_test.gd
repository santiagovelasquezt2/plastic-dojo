extends SceneTree

const Sim = preload("res://scripts/ai/bot_sim.gd")
const Profiles = preload("res://scripts/ai/bot_profiles.gd")
const MODES := ["Deathmatch", "Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
const PAIRS := 200
# Broad regression envelopes for this model, not measured console probabilities.
# Each row gives completed strikes/second, idle share, shield share, miss share.
# Shield shares reflect SP-2 prototype reaction-based guarding (5 m trigger,
# no forced 0.30 s post-guard gap, continuous hold while threat is live).
const BANDS := [
	[Vector2(.34, .66), Vector2(.26, .46), Vector2(.08, .25), Vector2(.20, .45)],
	[Vector2(.45, .80), Vector2(.19, .38), Vector2(.08, .25), Vector2(.14, .38)],
	[Vector2(.58, .95), Vector2(.11, .29), Vector2(.07, .22), Vector2(.10, .32)],
	[Vector2(.80, 1.02), Vector2(.08, .25), Vector2(.07, .20), Vector2(.08, .27)],
	[Vector2(.91, 1.15), Vector2(.05, .20), Vector2(.06, .19), Vector2(.06, .25)],
]
# Regression limits for the two extensions, independent of the profile values.
# Each win band uses the lower opponent's index. Ties never count as wins.
const TOP_TIERS := {
	Profiles.Tier.EXPERT: {delay=Vector2i(4, 5), win=[
		Vector2(.85, .99), Vector2(.70, .92), Vector2(.52, .75)]},
	Profiles.Tier.MASTER_BAO: {delay=Vector2i(3, 4), win=[
		Vector2(.85, .99), Vector2(.78, .97), Vector2(.68, .90), Vector2(.52, .75)]},
}
var metrics := []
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
	_controls()
	for tier in TOP_TIERS:
		_power_choices(tier)
		_guard_responses(tier)
	_repeat()
	for tier in 5:
		metrics.append({samples=0, idle_ticks=0, strikes=0, whiffs=0, guard_ticks=0,
			longest_guard=0, delays={}, actions={}})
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
		var mean_damage: float = scores[level] / float(4 * PAIRS)
		_check(mean_damage >= 5 and mean_damage <= 100, "duel damage " + Profiles.NAMES[level])
		if level > 0:
			_check(wins[level] > wins[level - 1], "tier wins " + Profiles.NAMES[level])
	_behaviour()
	_check(suicides == 0, "unforced fall")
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
			var m: Dictionary = metrics[levels[a.seat]]
			for key in ["samples", "idle_ticks", "guard_ticks", "strikes", "whiffs"]:
				m[key] += a.get(key)
			m.longest_guard = maxi(m.longest_guard, a.longest_guard)
			m.delays[a.first_response] = m.delays.get(a.first_response, 0) + 1
			for key in a.actions:
				m.actions[key] = m.actions.get(key, 0) + a.actions[key]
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
	_check(won + ties < PAIRS, label + " lower tier never won")
	if high in TOP_TIERS:
		var band: Vector2 = TOP_TIERS[high].win[low]
		var rate := won / float(PAIRS)
		_check(rate >= band.x and rate <= band.y, label + " outside win band")
		_check(PAIRS - won - ties >= 3, label + " fewer than three outright upsets")


func _behaviour() -> void:
	# The same 800 six-second duels per tier feed the win-rate assertions.
	# Measure completed windows, not button presses (which include buffers).
	var last_rate := 0.0
	for tier in 5:
		var m: Dictionary = metrics[tier]
		var label: String = Profiles.NAMES[tier]
		var seconds: float = m.samples / 30.0
		var rate: float = m.strikes / seconds
		var idle: float = m.idle_ticks / float(m.samples)
		var guard: float = m.guard_ticks / float(m.samples)
		var whiff: float = m.whiffs / float(maxi(m.strikes, 1))
		var powers := 0
		for key in [&"firefly", &"slam", &"lightning_ball", &"meditate"]:
			powers += m.actions.get(key, 0)
		print("[BOT] %s strikes/s=%.3f idle=%.3f guard=%.3f miss=%.3f powers/s=%.3f" %
				[label, rate, idle, guard, whiff, powers / seconds], " reaction ticks=", m.delays,
				" actions=", m.actions, " max guard=", m.longest_guard)
		var values := [rate, idle, guard, whiff]
		for i in values.size():
			var band: Vector2 = BANDS[tier][i]
			_check(values[i] >= band.x and values[i] <= band.y,
				label + " outside " + ["cadence", "idle", "guard", "miss"][i] + " band")
		_check(rate > last_rate, label + " attack cadence")
		last_rate = rate
		# BotSim omits _guard_hp, so guarding through a 41-decision slam plus
		# chained strikes can reach ~75 decisions before the threat ends.
		_check(m.longest_guard <= 90, label + " held guard unreasonably long")
		_check(powers > 0 and powers < seconds * .12, label + " Chi use")
		if tier in TOP_TIERS:
			# The short duels start at one orb. Higher guard frequency also
			# draws more Slam checks against guarded opponents, leaving fewer
			# idle openings for Firefly in 6 s duels.
			_check(powers / seconds >= .002 and powers / seconds <= .025, label + " Chi cadence")
			_check(m.actions.get(&"slam", 0) >= 4, label + " too few slam")
			_check(m.actions.get(&"firefly", 0) >= 1, label + " too few firefly")
			var delays: Vector2i = TOP_TIERS[tier].delay
			for ticks in range(delays.x, delays.y + 1):
				_check(m.delays.get(ticks, 0) >= PAIRS, label + " too few responses at %d ticks" % ticks)
			_check(m.delays.size() == 2, label + " unexpected response bin")
		for key in Sim.STRIKES + [&"grab", &"throw", &"taunt", &"jump"]:
			_check(m.actions.get(key, 0) > 0, label + " missing " + key)
		var latency: float = Profiles.LEVELS[tier].reaction * 30
		_check(m.delays.size() > 1, label + " no reaction jitter")
		for delay in m.delays:
			_check(delay >= roundi(.88 * latency) and delay <= roundi(1.12 * latency), label + " reaction outlier")


func _repeat() -> void:
	for rules in MODES.size():
		for levels in [[0, 1, 2, 3], [3, 4, 0, 2]]:
			var hashes := []
			for hz in [60, 60, 120]:
				var sim := Sim.new(81, levels, MODES[rules], rules == 1)
				sim.run(150, hz, true)
				hashes.append(sim.digest)
				_count(sim)
			_check(hashes[0] != 0 and hashes[0] == hashes[1] and hashes[0] == hashes[2],
				"action digests differ %s %s %s" % [MODES[rules], levels, hashes])


# Same first opportunity, varied seed. A favourable setup should produce
# both commitments and passes, even on Master Bao.
func _power_choices(tier: int) -> void:
	for probe in [[&"slam", .7], [&"firefly", 3.0], [&"lightning_ball", 5.0]]:
		var chosen := 0
		var foe := {guarding=probe[0] == &"slam"}
		for seed_index in 128:
			var brain := _sample({chi=2}, foe, probe[1], {}, seed_index, tier)
			if brain.button == probe[0]:
				chosen += 1
			var dry := _sample({chi=0}, foe, probe[1], {}, seed_index, tier)
			_check(dry.button not in [&"slam", &"firefly", &"lightning_ball", &"meditate"], "empty Chi")
		var label := "%s %s" % [Profiles.NAMES[tier], probe[0]]
		print("[BOT] ", label, " first choices=", chosen, "/128")
		_check(chosen >= 20 and chosen <= 58, label + " outside choice band")
		cases += 1


# Test prototype live perception after the opening wait: hold positions
# fixed so the only new cue is the distant ball windup. SP-2 reacts to every
# live threat within its tier's prototype block reaction window.
func _guard_responses(tier: int) -> void:
	var block_range: Vector2 = Profiles.LEVELS[tier].block
	var lo := roundi(block_range.x * 30)
	var hi := roundi(block_range.y * 30)
	var blocks := 0
	var times := {}
	for seed_index in 128:
		var pawn := Sim.Pawn.new(0, 0, 0)
		var foe := Sim.Pawn.new(1, 1, 5)
		var quiet := {fighters=[pawn.observe(), foe.observe()], props=[], hazards=[],
			platforms=[Vector3(-6, 6, 0)], bounds=Vector2(-6, 6), mode="Deathmatch", goal={}}
		foe.action = &"lightning_ball"
		var threat := quiet.duplicate()
		threat.fighters = [pawn.observe(), foe.observe()]
		var brain := Sim.Brain.new(seed_index, tier, 0, 0)
		for tick in range(-30, 14):
			brain.think(Sim.DT, pawn, quiet if tick < 0 else threat)
			if brain.button == &"guard":
				_check(tick >= lo and tick <= hi, "mid-round guard delay %d not in [%d,%d]" % [tick, lo, hi])
				times[tick] = times.get(tick, 0) + 1
				blocks += 1
				break
	var label: String = Profiles.NAMES[tier]
	print("[BOT] ", label, " guards vs ranged windup=", blocks, "/128 delay ticks=", times)
	_check(times.size() >= hi - lo and blocks == 128, label + " prototype block reaction responses")
	cases += 1


# Controlled observations exercise inputs which can be rare in short rounds.
func _sample(own: Dictionary, foe: Dictionary, gap := .7, extras := {}, seed_value := 0,
		tier := Profiles.Tier.MASTER_BAO) -> Sim.Brain:
	var pawn := Sim.Pawn.new(0, 0, 0)
	var rows := [pawn.observe(), Sim.Pawn.new(1, 1, gap).observe()]
	rows[0].merge(own, true)
	rows[1].merge(foe, true)
	var view := {fighters=rows, props=[], hazards=[], platforms=[Vector3(-6, 6, 0)],
		bounds=Vector2(-6, 6), mode="Deathmatch", goal={}}
	view.merge(extras, true)
	var brain := Sim.Brain.new(seed_value, tier, 0, 0)
	for frame in 8:
		brain.think(1.0 / 30, pawn, view)
		if brain.state != &"Observe":
			break
	return brain


func _controls() -> void:
	var guarded := false
	var early_blocks := 0
	var chains := {}
	for seed_value in 100:
		var rush := _sample({}, {vel=Vector2(-4, 0)}, 2.3, {}, seed_value)
		if rush.button == &"guard":
			early_blocks += 1
		var guard := _sample({}, {action=&"kick"}, 1.3, {}, seed_value)
		if guard.button == &"guard":
			guarded = true
			_check(guard.decisions in [4, 5], "premature or late guard")
		var hit := _sample({}, {}, .71, {}, seed_value)
		if not hit.chain.is_empty():
			chains[hit.chain] = true
			_check(hit.button == Sim.Brain.CHAINS[hit.chain][0], "wrong chain opener")
		var fall := _sample({pos=Vector2(6.2, .5), vel=Vector2(1, -3), airborne=true}, {}, 1.0, {}, seed_value)
		_check(fall.button != &"jump", "no jump in free fall")
		_check(fall.move < 0, "steer away from drop")
	_check(early_blocks in range(12, 55), "occasional anticipatory guard")
	_check(guarded and chains.size() == 6, "coverage of guard and six openers")
	var recovering := _sample({knocked_down=true}, {})
	_check(recovering.button == &"" and recovering.state == &"Get up", "respect knockdown")
	var grapple := _sample({carrying=true, pos=Vector2(-2, .8)}, {})
	_check(grapple.button == &"punch" and grapple.aim.x < 0, "throw toward nearest edge")
	var ally := _sample({}, {team=0})
	_check(ally.target == -1 and ally.button == &"", "ignore only ally")
	var hazard := _sample({}, {}, 2.0, {hazards=[Vector2(.6, .8)]})
	_check(hazard.button == &"jump" and hazard.move < 0, "dodge hazard")
	for item in [&"staff", &"nunchaku", &"fish"]:
		var armed := _sample({weapon=item}, {})
		_check(armed.sweep.x > 0 and armed.button == &"", "swing " + item)
	for item in [&"gold_pot", &"clay_pot", &"shuriken"]:
		var armed := _sample({weapon=item}, {}, 3.5)
		_check(armed.button == &"punch" and armed.aim.x > 0, "throw " + item)
	var heal := _sample({health=20, chi=1}, {}, 5.0)
	_check(heal.button == &"meditate", "heal at distance")
	var dash := _sample({airborne=true, pos=Vector2(-6.4, -.6), vel=Vector2(0, -1)}, {})
	_check(dash.button == &"firefly" and dash.aim.x > 0, "recover below deck")
	var spent := _sample({airborne=true, pos=Vector2(-6.4, -.6), vel=Vector2(0, -1), chi=0}, {})
	_check(spent.button == &"" and spent.move > 0, "no Chi: steer back, press nothing")
