extends SceneTree
## SP-2 (prototype bot defence) and SP-3 (spawn protection only) tests.
## Runs in both 60 Hz and 120 Hz via check.sh. Does not test or assume any
## UNKNOWN-MEASURE down/get-up protection or BORROWED-DROP bot memory.
const Brain = preload("res://scripts/ai/bot_brain.gd")
const Profiles = preload("res://scripts/ai/bot_profiles.gd")
const Sim = preload("res://scripts/ai/bot_sim.gd")
const MATCH = preload("res://scenes/matches/glade_match.tscn")
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const STAFF = preload("res://scenes/props/staff.tscn")
const CLAY_POT = preload("res://scenes/props/clay_pot.tscn")

var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, extra = null) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[SP23] FAIL ", label, " ", "" if extra == null else str(extra))


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_test_tier_block_reactions()
	_test_no_forced_post_guard_gap()
	_test_block_range_and_ranged_threats()
	_test_guard_direction_tracks_side_switch()
	_test_guard_bypass_aim()
	_test_edge_safety_over_guard()
	_test_hazard_and_objective_priority_over_block()
	_test_stale_reactions_pruned_on_threat_end()
	_test_facing_away_not_incoming()
	_test_no_habit_memory_ramp()
	_test_mash_bot_sim_per_tier()
	await _test_live_mash_bot_blocks()
	await _test_spawn_protection_live(hz)
	await _test_downed_still_vulnerable(hz)
	if not failures:
		print("[SP23] PASS %d cases (%d Hz)" % [cases, hz])
	quit(1 if failures else 0)


func _world(pawn: Sim.Pawn, foe: Sim.Pawn, platforms := [Vector3(-6, 6, 0)], bounds := Vector2(-6, 6)) -> Dictionary:
	return {fighters=[pawn.observe(), foe.observe()], props=[], hazards=[],
		platforms=platforms, bounds=bounds, mode="Deathmatch", goal={}}


# Verify every tier's block reaction falls strictly inside its prototype range
# and spans both ends across seeded trials (Hard/Expert/Master Bao reach 0.0 s).
func _test_tier_block_reactions() -> void:
	for tier in 5:
		var prof := Profiles.get_profile(tier)
		var lo := roundi(prof.block.x * Brain.RATE)
		var hi_bound := roundi(prof.block.y * Brain.RATE)
		var hi_reach := roundi(prof.block.y * Brain.RATE - 1e-4)
		var seen := {}
		for seed_i in 240:
			var pawn := Sim.Pawn.new(0, 0, 0.0)
			var foe := Sim.Pawn.new(1, 1, 1.0)
			var quiet := _world(pawn, foe)
			foe.action = &"heavy_punch"
			var threat := _world(pawn, foe)
			var brain := Brain.new(seed_i, tier, 0, 0)
			var blocked_at := -1
			for tick in range(-20, 20):
				brain.think(Sim.DT, pawn, quiet if tick < 0 else threat)
				if brain.button == &"guard":
					blocked_at = tick
					break
			_check(blocked_at >= lo and blocked_at <= hi_bound,
				"%s block reaction %d not in [%d,%d]" % [Profiles.NAMES[tier], blocked_at, lo, hi_bound])
			seen[blocked_at] = true
		_check(seen.has(lo) and seen.has(hi_reach),
			"%s did not span prototype range [%d,%d]" % [Profiles.NAMES[tier], lo, hi_reach], seen.keys())
		if tier >= Profiles.Tier.HARD:
			_check(seen.has(0), "%s must allow 0.0 s block reaction" % Profiles.NAMES[tier])


# Old code forced a 9-decision (0.30 s) post-guard no-re-guard gap.
# Warm up the observation queue and hold strike 1 long enough for every Hard
# draw (0..10 decisions) to block; verify guard releases on quiet tick 16 and
# re-guards in < 9 decisions when strike 2 begins.
func _test_no_forced_post_guard_gap() -> void:
	var min_gap := 999
	var blocked_first := 0
	for seed_i in 120:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 1.0)
		var brain := Brain.new(seed_i, Profiles.Tier.HARD, 0, 0)
		var quiet_world := _world(pawn, foe)
		for warm in 12:
			brain.think(Sim.DT, pawn, quiet_world)
		var released_at := -1
		var reguarded_at := -1
		for tick in 36:
			if tick >= 0 and tick < 16:
				foe.action = &"heavy_punch"
				foe.frame = tick * 2
			elif tick == 16:
				foe.action = &""
				foe.frame = 0
			else:
				foe.action = &"heavy_punch"
				foe.frame = (tick - 17) * 2
			var view := _world(pawn, foe)
			brain.think(Sim.DT, pawn, view)
			if brain.button == &"guard":
				pawn.action = &"guard"
				pawn.frame = 3
				if released_at < 0:
					blocked_first += 1
				elif reguarded_at < 0:
					reguarded_at = tick
					break
			elif brain.release:
				pawn.action = &""
				pawn.frame = 0
				if released_at < 0:
					released_at = tick
		if released_at >= 0 and reguarded_at >= 0:
			min_gap = mini(min_gap, reguarded_at - released_at)
		_check(released_at == 16, "guard should release on quiet decision 16", [seed_i, released_at])
	_check(blocked_first == 120, "all Hard seeds must guard strike 1 before quiet tick 16", blocked_first)
	_check(min_gap < 9 and min_gap <= 2, "forced 0.30 s post-guard gap still present", min_gap)


func _test_block_range_and_ranged_threats() -> void:
	# Melee punch at 4.5 m triggers guard (inside 5.0 m BLOCK_START).
	var guard_in := false
	for seed_i in 32:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 4.5)
		foe.action = &"punch"
		var brain := Brain.new(seed_i, Profiles.Tier.HARD, 0, 0)
		for tick in 14:
			brain.think(Sim.DT, pawn, _world(pawn, foe))
			if brain.button == &"guard":
				guard_in = true
				break
	_check(guard_in, "should start blocking melee threat at 4.5 m")
	# Melee punch at 5.5 m must NOT trigger guard.
	var guard_out := false
	for seed_i in 32:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 5.5)
		foe.action = &"punch"
		var brain := Brain.new(seed_i, Profiles.Tier.HARD, 0, 0)
		for tick in 14:
			brain.think(Sim.DT, pawn, _world(pawn, foe))
			if brain.button == &"guard":
				guard_out = true
				break
	_check(not guard_out, "should not block non-ranged melee threat at 5.5 m")
	# Ranged lightning_ball at 7.0 m MUST trigger guard.
	var guard_ranged := false
	for seed_i in 32:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 7.0)
		foe.action = &"lightning_ball"
		var brain := Brain.new(seed_i, Profiles.Tier.HARD, 0, 0)
		for tick in 14:
			brain.think(Sim.DT, pawn, _world(pawn, foe, [Vector3(-9, 9, 0)], Vector2(-9, 9)))
			if brain.button == &"guard":
				guard_ranged = true
				break
	_check(guard_ranged, "should block ranged lightning_ball at 7.0 m")


# Prototype timeBetweenBlockUpdates = 0.0: guard aim tracks threat every decision.
func _test_guard_direction_tracks_side_switch() -> void:
	var pawn := Sim.Pawn.new(0, 0, 0.0)
	var foe := Sim.Pawn.new(1, 1, 1.5)
	foe.action = &"heavy_punch"
	var brain := Brain.new(0, Profiles.Tier.MASTER_BAO, 0, 0)
	var saw_right := false
	var saw_left := false
	for tick in 20:
		if tick >= 10:
			foe.pos = Vector2(-1.5, Sim.FLOOR)
			foe.facing = 1
		brain.think(Sim.DT, pawn, _world(pawn, foe))
		if brain.button == &"guard":
			pawn.action = &"guard"
			pawn.frame = 3
		if pawn.action == &"guard":
			if tick < 10 and brain.aim.x > .8:
				saw_right = true
			elif tick >= 10 and brain.aim.x < -.8:
				saw_left = true
	_check(saw_right and saw_left, "guard direction must update every decision on side switch")


# Prototype guard-bypass aim steers opposite opponent's high/low guard angle.
# Use Easy at dx=1.05 m (inside Easy's 1.14 m attack band, outside 0.98 m grab).
func _test_guard_bypass_aim() -> void:
	var low_ok := 0
	var low_total := 0
	var high_ok := 0
	var high_total := 0
	var neutral_high := 0
	var neutral_low := 0
	for seed_i in 120:
		for guard_y in [0.7, -0.7, 0.0]:
			var pawn := Sim.Pawn.new(0, 0, 0.0)
			var foe := Sim.Pawn.new(1, 1, 1.05)
			foe.action = &"guard"
			foe.frame = 4
			foe.direction = Vector2(-1.0, guard_y).normalized()
			var brain := Brain.new(seed_i, Profiles.Tier.EASY, 0, 0)
			brain._attack_at = 0
			var quiet_world := _world(pawn, foe)
			for warm in 24:
				brain.think(Sim.DT, pawn, quiet_world)
			brain._attack_at = 0
			for tick in 10:
				brain.think(Sim.DT, pawn, quiet_world)
				if brain.button in [&"punch", &"kick", &"heavy_punch", &"heavy_kick"]:
					if guard_y > 0:
						low_total += 1
						if brain.aim.y < -0.05:
							low_ok += 1
					elif guard_y < 0:
						high_total += 1
						if brain.aim.y > 0.05:
							high_ok += 1
					else:
						if brain.aim.y > 0:
							neutral_high += 1
						else:
							neutral_low += 1
					break
	# Easy adds up to ~0.49 rad scatter; check clear majority bypasses opposite.
	_check(low_total >= 40 and low_ok >= roundi(low_total * 0.90),
		"must aim low against high guard", [low_ok, low_total])
	_check(high_total >= 40 and high_ok >= roundi(high_total * 0.90),
		"must aim high against low guard", [high_ok, high_total])
	var neutral_total := neutral_high + neutral_low
	var low_share := float(neutral_low) / maxf(1, neutral_total)
	_check(neutral_total >= 40 and low_share > 0.25 and low_share < 0.80,
		"must mix high/low bypass near 1.2/2.3 torso/head ratio", [neutral_high, neutral_low])


func _test_edge_safety_over_guard() -> void:
	var pawn := Sim.Pawn.new(0, 0, 6.2)
	pawn.vel = Vector2(1.0, -2.0)
	pawn.air = true
	var foe := Sim.Pawn.new(1, 1, 4.5)
	foe.action = &"heavy_punch"
	var brain := Brain.new(0, Profiles.Tier.MASTER_BAO, 0, 0)
	var guarded := false
	var recovered := false
	for tick in 10:
		brain.think(Sim.DT, pawn, _world(pawn, foe))
		if brain.button == &"guard":
			guarded = true
		if brain.state == &"Recover" and brain.move < 0:
			recovered = true
	_check(not guarded and recovered, "must prioritize edge recovery over blocking")


func _test_hazard_and_objective_priority_over_block() -> void:
	# Unblockable hazard near feet must trigger evasion instead of guard.
	var pawn := Sim.Pawn.new(0, 0, 0.0)
	var foe := Sim.Pawn.new(1, 1, 2.0)
	foe.action = &"heavy_punch"
	var view := _world(pawn, foe)
	view.hazards = [Vector2(0.5, 0.8)]
	var brain := Brain.new(0, Profiles.Tier.MASTER_BAO, 0, 0)
	var evaded := false
	var guarded := false
	for tick in 8:
		brain.think(Sim.DT, pawn, view)
		if brain.button == &"guard":
			guarded = true
		if brain.state == &"Evade hazard":
			evaded = true
	_check(evaded and not guarded, "hazard evasion must win over blocking", [evaded, guarded])
	# Objective carrier ignores guard (fighter silently drops guard while holding_prop).
	var carrier := Sim.Pawn.new(0, 0, 0.0)
	carrier.objective = true
	var foe2 := Sim.Pawn.new(1, 1, 2.0)
	foe2.action = &"heavy_punch"
	var cview := _world(carrier, foe2)
	cview.mode = "Dodgeball"
	cview.goal = {pos=carrier.pos, vel=Vector2.ZERO, carrier=0, armed=false}
	var cbrain := Brain.new(0, Profiles.Tier.MASTER_BAO, 0, 0)
	var carrier_guarded := false
	var carrier_threw := false
	for tick in 8:
		cbrain.think(Sim.DT, carrier, cview)
		if cbrain.button == &"guard":
			carrier_guarded = true
		if cbrain.state == &"Throw ball":
			carrier_threw = true
	_check(carrier_threw and not carrier_guarded,
		"objective carrier must throw instead of paralyzed guard", [carrier_threw, carrier_guarded])


# Easy bot knocked down during strike 1 must NOT keep a stale due reaction
# and phantom-block strike 2 at 0 ms after standing up.
func _test_stale_reactions_pruned_on_threat_end() -> void:
	for seed_i in 60:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 1.0)
		var brain := Brain.new(seed_i, Profiles.Tier.EASY, 0, 0)
		# Strike 1 while bot is knocked down (reaction queued, cannot guard yet).
		pawn.stun = 10
		foe.action = &"heavy_punch"
		for t in 14:
			foe.frame = t * 2
			brain.think(Sim.DT, pawn, _world(pawn, foe))
		# Quiet frame ends strike 1: _strikes AND _reactions must both be purged.
		foe.action = &""
		foe.frame = 0
		brain.think(Sim.DT, pawn, _world(pawn, foe))
		_check(brain._reactions.is_empty() and brain._strikes.is_empty(),
			"expired strike must purge stale reactions", [brain._reactions, brain._strikes])
		# Bot recovers just as strike 2 begins -> must respect Easy >= 3 tick floor.
		pawn.stun = 0
		foe.action = &"heavy_punch"
		foe.frame = 0
		brain.think(Sim.DT, pawn, _world(pawn, foe))
		_check(brain.button != &"guard", "Easy must not phantom-block strike 2 on tick 0")


func _test_facing_away_not_incoming() -> void:
	var pawn := Sim.Pawn.new(0, 0, 0.0)
	var foe := Sim.Pawn.new(1, 1, 1.2)
	foe.facing = 1 # facing away from pawn (to the right)
	foe.action = &"heavy_punch"
	var brain := Brain.new(0, Profiles.Tier.MASTER_BAO, 0, 0)
	var guarded := false
	for tick in 12:
		brain.think(Sim.DT, pawn, _world(pawn, foe))
		if brain.button == &"guard":
			guarded = true
	_check(not guarded, "opponent facing away must not trigger guard")


# Ensure no BOT-1 habit memory / resentment probability ramp exists:
# the 8th isolated strike draws the same reaction distribution as the 1st.
func _test_no_habit_memory_ramp() -> void:
	var first_delays := []
	var late_delays := []
	for seed_i in 100:
		var pawn := Sim.Pawn.new(0, 0, 0.0)
		var foe := Sim.Pawn.new(1, 1, 1.0)
		var brain := Brain.new(seed_i, Profiles.Tier.EASY, 0, 0)
		# Keep the bot in clean idle state between isolated strikes so we
		# measure pure block reaction delay (not its own attack commitments).
		var quiet_world := _world(pawn, foe)
		for warm in 24:
			brain.think(Sim.DT, pawn, quiet_world)
		for strike_idx in 8:
			var react := -1
			pawn.action = &""
			pawn.frame = 0
			brain._attack_at = brain.decisions + 50
			for local_t in 18:
				var quiet := local_t >= 14
				foe.action = &"" if quiet else &"heavy_punch"
				foe.frame = 0 if quiet else local_t * 2
				brain.think(Sim.DT, pawn, _world(pawn, foe))
				if brain.button == &"guard" and react < 0:
					react = local_t
					pawn.action = &"guard"
					pawn.frame = 3
				elif brain.release:
					pawn.action = &""
					pawn.frame = 0
			if react >= 0:
				if strike_idx == 0:
					first_delays.append(react)
				elif strike_idx == 7:
					late_delays.append(react)
	var mean_a := 0.0
	for v in first_delays: mean_a += v
	mean_a /= maxf(1, first_delays.size())
	var mean_b := 0.0
	for v in late_delays: mean_b += v
	mean_b /= maxf(1, late_delays.size())
	_check(first_delays.size() > 80 and late_delays.size() > 80, "enough samples for habit check",
		[first_delays.size(), late_delays.size()])
	_check(absf(mean_a - mean_b) < 1.5, "reaction shifted over repeated strikes (memory?)", [mean_a, mean_b])


# Mash-bot test in BotSim across all 5 tiers: repeated punches every ~20 F60
# (realistic spam) must be blocked more reliably at higher tiers.
func _test_mash_bot_sim_per_tier() -> void:
	var blocked_counts := []
	for tier in 5:
		var blocks := 0
		var hits := 0
		for seed_i in 60:
			var sim := Sim.new(seed_i, [Profiles.Tier.EASY, tier])
			var masher := sim.actors[0]
			var defender := sim.actors[1]
			masher.pos = Vector2(-0.82, Sim.FLOOR)
			defender.pos = Vector2(0.0, Sim.FLOOR)
			masher.facing = 1
			defender.facing = -1
			var brain := Brain.new(seed_i, tier, 1, -1)
			var last_hp := defender.hp
			for tick in 180:
				if masher.action == &"" and masher.stun == 0:
					masher.press(&"punch", Vector2.RIGHT, false)
				var view := {
					fighters=[masher.observe(), defender.observe()],
					props=[], hazards=[],
					platforms=[Vector3(-Sim.EDGE, Sim.EDGE, 0)],
					bounds=Vector2(-Sim.EDGE, Sim.EDGE),
					mode="Deathmatch", goal={}
				}
				brain.think(Sim.DT, defender, view)
				if defender.action == &"guard":
					blocks += 1
				sim._step()
				if defender.hp < last_hp:
					hits += 1
					last_hp = defender.hp
				if defender.hp <= 0:
					break
		blocked_counts.append(blocks)
		_check(blocks > 100, "%s did not guard against masher in sim" % Profiles.NAMES[tier],
			[blocks, hits])
	print("[SP23] sim masher guard ticks by tier=", blocked_counts)
	_check(blocked_counts[4] >= blocked_counts[0],
		"Master Bao must guard at least as much as Easy vs masher", blocked_counts)


# Live Jolt mash-bot check: place a masher at clean melee range (no walk-through
# crossover) throwing heavy punches (longer startup than light jab so reaction
# window is observable without hitstun lock), and verify real block/parry cues.
func _test_live_mash_bot_blocks() -> void:
	var tier_guard_ticks := {}
	for tier in [Profiles.Tier.EASY, Profiles.Tier.HARD, Profiles.Tier.MASTER_BAO]:
		var total_def := 0
		var total_parries := 0
		var total_blocks := 0
		var total_guard_ticks := 0
		var hz := Engine.physics_ticks_per_second
		for seed_i in [1, 7, 13]:
			var arena := MATCH.instantiate()
			arena.bot_seed = seed_i
			arena.bot_seats.assign([1])
			arena.bot_difficulty.assign([0, tier])
			root.add_child(arena)
			await physics_frame
			await physics_frame
			var masher: Fighter = arena.fighters[0]
			var defender: Fighter = arena.fighters[1]
			var counts := [0, 0]
			defender.combat_cue.connect(func(cue: StringName, _pos: Vector3) -> void:
				if cue == &"block": counts[0] += 1
				elif cue == &"parry": counts[1] += 1)
			for tick in 3 * hz:
				if defender.action == &"guard":
					total_guard_ticks += 1
				var dx := defender.pelvis.global_position.x - masher.pelvis.global_position.x
				# Hold realistic melee spacing (~0.90 m) instead of overlapping.
				masher.set_move(signf(dx) if absf(dx) > 0.90 else 0.0, false)
				masher.set_aim(Vector2(signf(dx), 0))
				if absf(dx) < 1.15 and masher.action == &"" and tick % maxi(1, hz / 10) == 0:
					masher.press(&"heavy_punch", Vector2(signf(dx), 0), false)
				await physics_frame
			total_blocks += counts[0]
			total_parries += counts[1]
			total_def += counts[0] + counts[1]
			arena.free()
			await process_frame
		tier_guard_ticks[tier] = total_guard_ticks
		print("[SP23] live masher vs %s (3 seeds): blocks=%d parries=%d guard_ticks=%d" %
			[Profiles.NAMES[tier], total_blocks, total_parries, total_guard_ticks])
		if tier >= Profiles.Tier.HARD:
			_check(total_guard_ticks > roundi(0.25 * hz),
				"live %s bot did not raise guard against heavy punch spam" % Profiles.NAMES[tier],
				[total_guard_ticks, hz])
			_check(total_def >= 1,
				"live %s bot did not block/parry any heavy punch spam across 3 seeds" % Profiles.NAMES[tier],
				[total_blocks, total_parries, total_guard_ticks])
	_check(tier_guard_ticks[Profiles.Tier.HARD] >= tier_guard_ticks[Profiles.Tier.EASY]
		and tier_guard_ticks[Profiles.Tier.MASTER_BAO] >= tier_guard_ticks[Profiles.Tier.HARD],
		"live guard ticks should increase from Easy -> Hard -> Master Bao", tier_guard_ticks)
	# Also verify Easy raises guard in live Jolt when given room (no instant KO launch).
	var hz := Engine.physics_ticks_per_second
	var arena := MATCH.instantiate()
	arena.bot_seed = 7
	arena.bot_seats.assign([1])
	arena.bot_difficulty.assign([0, Profiles.Tier.EASY])
	root.add_child(arena)
	await physics_frame
	await physics_frame
	var masher: Fighter = arena.fighters[0]
	var defender: Fighter = arena.fighters[1]
	var easy_guard_ticks := 0
	for tick in roundi(1.5 * hz):
		if defender.action == &"guard":
			easy_guard_ticks += 1
		var dx := defender.pelvis.global_position.x - masher.pelvis.global_position.x
		masher.set_move(0.0, false)
		masher.set_aim(Vector2(signf(dx), 0))
		if masher.action == &"":
			masher.press(&"heavy_punch", Vector2(signf(dx), 0), false)
		await physics_frame
	print("[SP23] live spaced threat vs Easy: guard_ticks=%d" % easy_guard_ticks)
	_check(easy_guard_ticks >= roundi(0.15 * hz), "live Easy bot must hold guard against spaced threat inside 5 m",
		[easy_guard_ticks, hz])
	arena.free()
	await process_frame


func _place_flush(a: Fighter, b: Fighter) -> void:
	var shift: Vector3 = (b.pelvis.global_position + Vector3(-0.62, 0, 0)) - a.pelvis.global_position
	for part: RigidBody3D in a._parts:
		part.global_position += shift
		part.linear_velocity = Vector3.ZERO
	a.reset_physics_interpolation()


# SP-3: spawn protection lasts 1.5 s (<= 2.30 s reference bound), blocks hits
# while active, survives movement/guard, ends on expiry, and ends immediately
# when the protected fighter starts an attack, grab, or weapon swing.
func _test_spawn_protection_live(hz: int) -> void:
	_check(Fighter.SPAWN_SHIELD > 0.0 and Fighter.SPAWN_SHIELD <= 2.30,
		"SPAWN_SHIELD must stay within reference <=2.30 s bound", Fighter.SPAWN_SHIELD)
	var arena := MATCH.instantiate()
	arena.bot_seats.assign([])
	root.add_child(arena)
	await physics_frame
	await physics_frame
	# Trigger real KO -> respawn in GladeMatch.
	arena.fighters[1].health = 0
	for tick in roundi(3.5 * hz):
		await physics_frame
		if arena.fighters[1].spawn_shield > 0.0:
			break
	var a: Fighter = arena.fighters[0]
	var b: Fighter = arena.fighters[1]
	_check(b.spawn_shield > 0.0 and a.spawn_shield == 0.0,
		"respawn grants spawn shield only to KO'd fighter, not un-KO'd survivor",
		[a.spawn_shield, b.spawn_shield])
	# Hit during shield from another fighter must return false and deal 0 damage.
	var hp_before := b.health
	var landed := b.receive_hit(a, 20, Vector3.RIGHT * 5.0, true, false, Fighter.HitTier.LIGHT)
	_check(not landed and b.health == hp_before, "spawn shield must block damage and knockback")
	# Unblockable enemy hit (e.g. dodgeball/throw) must also be blocked.
	landed = b.receive_hit(a, 20, Vector3.RIGHT * 5.0, false, false, Fighter.HitTier.LIGHT)
	_check(not landed and b.health == hp_before, "spawn shield must block unblockable enemy hit")
	# Shielded fighter cannot be grabbed by an opponent (move rigid bodies flush).
	# A refill drops in from above, so let it land first.
	for tick in hz:
		if b.grounded:
			break
		await physics_frame
	_check(b.grounded and b.spawn_shield > 0.0, "refill lands with its shield up", b.spawn_shield)
	_place_flush(a, b)
	a._interrupt()
	b._interrupt()
	var grab_dir := Vector2.RIGHT
	a.press(&"grab", grab_dir, false)
	for tick in maxi(6, hz / 4):
		await physics_frame
	_check(not is_instance_valid(b.held_by) and not is_instance_valid(a.carrying),
		"spawn shield must prevent enemy grab latch")
	# Confirm the same grab fixture WOULD latch once spawn shield expires/clears.
	b.spawn_shield = 0.0
	_place_flush(a, b)
	a._interrupt()
	a.press(&"grab", grab_dir, false)
	for tick in maxi(6, hz / 4):
		await physics_frame
		if is_instance_valid(a.carrying):
			break
	_check(a.carrying == b and b.held_by == a, "unshielded grab fixture must latch",
		[a.carrying, b.held_by, a.pelvis.global_position.distance_to(b.pelvis.global_position)])
	a._drop()
	a._interrupt()
	b._interrupt()
	b.grant_spawn_shield()
	# Non-attack actions (guard, move) keep spawn shield active.
	b.set_move(1.0, false)
	b.press(&"guard", Vector2.LEFT, true)
	await physics_frame
	await physics_frame
	_check(b.spawn_shield > 0.0, "guard/move must preserve spawn shield")
	b.release_action()
	# Wait out remaining shield duration; hits must land normally afterward.
	var wait_ticks := ceili((b.spawn_shield + 0.1) * hz)
	for tick in wait_ticks:
		await physics_frame
	_check(b.spawn_shield == 0.0, "spawn shield must expire after timeout")
	landed = b.receive_hit(a, 10, Vector3.RIGHT * 2.0, true, false, Fighter.HitTier.LIGHT)
	_check(landed and b.health == hp_before - 10, "hits must land after spawn shield expires")
	# Early cancel on punch (clear prior hitstun so punch actually starts).
	b.grant_spawn_shield()
	_check(b.spawn_shield == Fighter.SPAWN_SHIELD, "grant_spawn_shield resets timer")
	b.health = 100
	b._interrupt()
	await physics_frame
	b.press(&"punch", Vector2.LEFT, false)
	await physics_frame
	_check(b.spawn_shield == 0.0, "punch must immediately end spawn shield")
	landed = b.receive_hit(a, 8, Vector3.RIGHT * 2.0, true, false, Fighter.HitTier.LIGHT)
	_check(landed and b.health == 92, "hits land immediately after attacking cancels shield")
	# Early cancel on grab.
	b.grant_spawn_shield()
	b.health = 100
	b._interrupt()
	await physics_frame
	b.press(&"grab", Vector2.LEFT, false)
	await physics_frame
	_check(b.spawn_shield == 0.0, "grab must immediately end spawn shield")
	# Early cancel on melee weapon swing; non-melee prop right-stick input keeps shield.
	b.grant_spawn_shield()
	b._interrupt()
	var pot: WeaponProp = CLAY_POT.instantiate()
	pot.position = b.pelvis.global_position
	arena.add_child(pot)
	await physics_frame
	pot.pickup(b)
	b.swing_prop(Vector2.RIGHT, true)
	_check(b.spawn_shield > 0.0, "right-stick input on non-melee pot must preserve spawn shield")
	pot.drop()
	var staff: WeaponProp = STAFF.instantiate()
	staff.position = b.pelvis.global_position
	arena.add_child(staff)
	await physics_frame
	staff.pickup(b)
	_check(b.spawn_shield > 0.0, "picking up a prop alone keeps shield")
	b.swing_prop(Vector2.RIGHT, true)
	_check(b.spawn_shield == 0.0, "swinging a melee weapon must immediately end spawn shield")
	# Stage kill-plane/hazard self-hits (source == self) still bypass spawn shield.
	b.grant_spawn_shield()
	var hp_hazard := b.health
	landed = b.receive_hit(b, hp_hazard, Vector3.ZERO, false)
	_check(landed and b.health == 0, "stage kill plane/hazard (source == self) must bypass spawn shield")
	arena.free()
	await process_frame


# Confirm UNKNOWN-MEASURE rule respected: no down/get-up protection was added.
func _test_downed_still_vulnerable(hz: int) -> void:
	var arena := MATCH.instantiate()
	arena.bot_seats.assign([])
	root.add_child(arena)
	await physics_frame
	var a: Fighter = arena.fighters[0]
	var b: Fighter = arena.fighters[1]
	b.receive_hit(a, 10, Vector3.RIGHT * 4.0, false, true, Fighter.HitTier.SWEEP_KNOCKDOWN)
	for tick in maxi(2, hz / 12):
		await physics_frame
	_check(b.knocked_down and b.spawn_shield == 0.0, "fixture fighter is knocked down without spawn shield")
	var hp_before := b.health
	var landed := b.receive_hit(a, 6, Vector3.RIGHT * 1.5, false, false, Fighter.HitTier.LIGHT)
	_check(landed and b.health == hp_before - 6, "downed fighter must remain vulnerable (UNKNOWN-MEASURE)")
	arena.free()
	await process_frame
