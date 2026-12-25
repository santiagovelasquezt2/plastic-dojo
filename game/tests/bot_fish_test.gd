extends SceneTree
## Launch at both --fixed-fps rates. Live replays always use production Jolt.
## The controller matrix also changes input substeps, using the actual stage
## surfaces, hazard points, basket and spawn from each live match.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Fish := preload("res://scripts/modes/capture_the_fish_mode.gd")
const STAGES := ["glade", "village", "windmill", "whale_restaurant",
	"lion_temple", "staring_forest", "city_park", "ninja_hideout"]
const MODE := "Capture the Fish"
const HZ := 120
## Round lengths, one for each stage. A goal takes the fish away for 3.84 s
## (f7fM3VLyGVg frames 2351-2466 and 2751-2867), so a short round holds one
## goal. City Park gives the second goal of a round time. Staring Forest has
## the goal far from the fish.
const SECONDS := [4, 4, 6, 6, 6, 9, 6, 4]
## f7fM3VLyGVg research frames 0007 to 0009 and 0013: a KO gives 3 points.
const KO_POINTS := 3
var cases := 0
var failures := 0
var states := {}
var scored := [0, 0, 0, 0, 0]
var goals := [0, 0, 0, 0]
var digest := HashingContext.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures < 18:
			printerr("[BOTFISH] FAIL ", label)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = HZ
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	digest.start(HashingContext.HASH_SHA256)
	_safety()
	await _steal(0, &"grab")
	await _steal(2, &"kick")
	await _relay()
	await _water()
	for stage in STAGES.size():
		var level: PackedScene = load("res://scenes/stages/%s.tscn" % STAGES[stage])
		var total := 0
		for lineup in 4:
			var result := await _round(level, stage, lineup)
			total += result.points
			digest.update(result.hash)
			if stage == 0 and lineup == 3:
				var replay := await _round(level, stage, lineup, true)
				_check(result.hash == replay.hash, "fresh 2v2 replay differs")
		print("[BOTFISH] ", STAGES[stage], " points=", total)
		_check(total > 0, "no live goals on " + STAGES[stage])
	# Each difficulty also plays its own level. A goal takes the fish away
	# for 3.84 s, so a mixed round above holds one goal and the better seat
	# takes it: Easy got 2, 0 and 1 of them with three seed sets.
	var bench: PackedScene = load("res://scenes/stages/%s.tscn" % STAGES[0])
	for tier in 5:
		var result := await _round(bench, 0, 0, false, tier)
		digest.update(result.hash)
		_check(result.points > 0, "no live goal for difficulty %d against its own level" % tier)
	for key in [&"Chase fish", &"Carry fish", &"Shoot fish", &"Screen", &"Pass fish",
			&"Intercept", &"Evade hazard"]:
		_check(states.has(key), "missing live decision " + key)
	print("[BOTFISH] goals by tier ", scored, " by lineup ", goals)
	_check(0 not in scored, "no goals for a difficulty")
	_check(0 not in goals, "no goals for a live lineup")
	print("[BOTFISH] replay 120Hz Jolt ", digest.finish().hex_encode())
	if failures == 0:
		print("[BOTFISH] PASS %d cases" % cases)
	quit(1 if failures else 0)


## `tier` from 0 gives all seats that difficulty. The default is the mixed
## table of the lineup.
func _round(level: PackedScene, stage: int, lineup: int, replay := false, tier := -1) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(level)
	var n := mini(4, lineup + 2)
	arena.player_count = n
	arena.team = lineup == 3
	arena.bot_seats.assign(range(n))
	arena.bot_difficulty.assign([1, 0, 1, 2] if arena.team else
			[(stage + lineup) % 5, (stage + 3) % 5, lineup + 1, 4])
	arena.bot_seed = 29 if arena.team else 307 * stage + 59 * lineup + 11
	if tier >= 0:
		arena.bot_difficulty.assign([tier, tier, tier, tier])
		arena.bot_seed = 4001 + 97 * tier
	arena.mode_name = MODE
	arena.seconds = SECONDS[stage]
	viewport.add_child(arena)
	var m: Fish = arena.mode
	var label := "%s %dP team=%s seed=%d" % [STAGES[stage], n, arena.team, arena.bot_seed]
	if tier >= 0:
		label += " difficulty=%d" % tier
	elif lineup == 0:
		_controls(BotWorld.new(arena.stage).snapshot(arena, []), stage)
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var idle := [0, 0, 0, 0]
	var anchors := [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
	var expected := m.scores.duplicate()
	var paid := m.scores.duplicate()
	var alive := [true, true, true, true]
	var deaths := []
	var bad_credit := false
	var ally := false
	var worst := 0
	var held := 0
	var longest := 0
	var carrier := -1
	var unforced := false
	var last_hit := [-999, -999, -999, -999]
	var ticks := 0
	while m.winner < 0 and ticks <= HZ * arena.seconds:
		await physics_frame
		ticks += 1
		var sample := [m.remaining, m.scores, m.winner, arena._reset_delay, m.carrier, m.thrower,
				m.prop.global_transform, m.prop.linear_velocity, m.prop.angular_velocity]
		# Points come from a rim crossing (10, to the thrower) or from the KO
		# of another seat (3). KO points arrive with the death or one tick
		# later. No other change of score is permitted.
		for i in n:
			var dead: bool = arena.fighters[i].health <= 0
			if dead and alive[i]:
				deaths.append([i, ticks])
			alive[i] = not dead
		deaths = deaths.filter(func(death): return death[1] >= ticks - 2)
		for i in n:
			var extra: int = m.scores[i] - expected[i] - paid[i]
			while extra >= KO_POINTS:
				var victim := -1
				for death in deaths:
					if death[0] != i:
						victim = deaths.find(death)
						break
				if victim < 0:
					break
				deaths.remove_at(victim)
				paid[i] += KO_POINTS
				extra -= KO_POINTS
			bad_credit = bad_credit or extra != 0
		for i in n:
			var f: ActiveRagdollFighter = arena.fighters[i]
			var pos := f.pelvis.global_position
			if f.in_hitstun() or f.knocked_down or f.held_by:
				last_hit[i] = ticks
			if pos.y < -1.2 and ticks - last_hit[i] > 2 * HZ:
				unforced = true
			if arena._reset_delay > 0 or pos.distance_to(anchors[i]) > .28 or last_hit[i] == ticks:
				idle[i] = 0
				anchors[i] = pos
			else:
				idle[i] += 1
				worst = maxi(worst, idle[i])
			var total: int = m.scores[i] + (m.scores[(i + 2) % 4] if arena.team else 0)
			bad_credit = bad_credit or m.score_for(i) != total or arena.hud.scores[i] != total
			var b: BotBrain = arena._brains.get(i)
			if b:
				states[b.state] = true
				ally = ally or (arena.team and b.target >= 0 and b.target % 2 == i % 2)
				sample.append([b.state, b.target, b.button, b.move, b.running, b.aim, b.release, b.sweep])
			sample.append([f.health, f.action, f.frame, f.holding_prop, f.knocked_down])
			for limb: RigidBody3D in f.bodies.values():
				sample.append([limb.global_transform, limb.linear_velocity, limb.angular_velocity])
		trace.update(var_to_bytes(sample))
		held = held + 1 if carrier == m.carrier and carrier >= 0 else 0
		carrier = m.carrier
		longest = maxi(longest, held)
		# physics_frame precedes the match tick. Reconstruct credit from
		# the two measured centres before the mode can reset the body.
		if m.winner < 0 and arena._reset_delay == 0 and m.thrower >= 0 and carrier < 0:
			var a := m.basket.to_local(m.previous)
			var z := m.basket.to_local(m.prop.global_position)
			if a.y > 0 and z.y <= 0 and absf((a.y * z.x - z.y * a.x) / (a.y - z.y)) < m.basket.radius:
				expected[m.thrower] += 10
	# Count goals only. KO points are not goals.
	var points := 0
	for i in n:
		points += expected[i]
		if not replay:
			scored[arena.bot_difficulty[i]] += expected[i] / 10
	if not replay and tier < 0:
		goals[lineup] += points / 10
	print("[BOTFISH] ", label, " ", m.scores, " idle=", worst, " carry=", longest)
	_check(m.winner >= 0 and not bad_credit, label + " rim crossing, thrower or shared total")
	_check(not ally and not unforced, label + " ally target or unforced fall")
	_check(worst < HZ * 3 and longest < HZ * 5, label + " stalled")
	cases += 1
	viewport.free()
	return {points=points, hash=trace.finish()}


# Synthetic 1v1 and 2v1 side assignments exercise the controller too. Only
# four seats can enable teams in the live lobby. No simulated scores count.
func _controls(world: Dictionary, stage: int) -> void:
	var moves := {}
	for n in [2, 3, 4]:
		for team in [false, true]:
			for level in 5:
				var seed_value: int = 1777 * stage + 101 * n + 11 * level + int(team)
				var first := _sequence(world, n, team, level, seed_value, 60, moves)
				var second := _sequence(world, n, team, level, seed_value, 120, moves)
				_check(first == second and not first.is_empty(), "controller replay %d" % seed_value)
				digest.update(first)
				cases += 1
	_check(moves.has(&"grab") and (moves.has(&"kick") or moves.has(&"punch")), "steal variety")


func _sequence(view: Dictionary, n: int, teams: bool, tier: int, seed_value: int, hz: int, moves: Dictionary) -> PackedByteArray:
	var own := 0 if teams else -1
	var pawn := BotSim.Pawn.new(0, own, 0)
	var brain := BotBrain.new(seed_value, tier, 0, own)
	var samples := []
	var intercept := false
	var reclaimed := false
	var played := false
	var world := view.duplicate(true)
	world.fighters.clear()
	for i in n:
		var actor := BotSim.Pawn.new(i, i % 2 if teams else -1, [0, .81, -1.8, -2.8][i])
		world.fighters.append(actor.observe())
	# The opponent carries, loses possession next to P1, then P1 takes
	# the fish. New snapshots preserve the controller's reaction delay.
	for phase in 3:
		world = world.duplicate(true)
		world.goal.carrier = [1, -1, 0][phase]
		world.fighters[1].objective = phase == 0
		world.fighters[0].objective = phase == 2
		if phase == 1:
			world.goal.pos = Vector2(-.43, .32)
		for tick in range(24 * hz / BotBrain.RATE):
			if not brain.think(1.0 / hz, pawn, world):
				continue
			samples.append([brain.state, brain.target, brain.aim, brain.move, brain.running, brain.button])
			if phase == 0 and brain.state == &"Intercept" and brain.button in [&"grab", &"punch", &"kick"]:
				intercept = brain.target == 1
				moves[brain.button] = true
			if phase == 1 and brain.state == &"Chase fish" and brain.button == &"grab":
				reclaimed = true
			if phase == 2 and (brain.move != 0 or brain.button in [&"jump", &"punch"]):
				played = true
	_check(intercept and reclaimed and played, "steal, recover, carry or shoot %d" % seed_value)
	return var_to_bytes(samples)


func _safety() -> void:
	for tier in 5:
		var pawn := BotSim.Pawn.new(0, 0, 0)
		var world := {fighters=[pawn.observe(), BotSim.Pawn.new(1, 1, -2).observe(),
				BotSim.Pawn.new(2, 0, -4).observe()], props=[], hazards=[],
				platforms=[Vector3(-5, 5, 0)], bounds=Vector2(-5, 5), mode=MODE,
				goal={pos=Vector2(6, -1), carrier=-1, armed=false, vel=Vector2.ZERO,
						side=true, basket=Vector2(3, .8)}}
		world.fighters[0].pos.x = 4.8
		var brain := BotBrain.new(31, tier, 0, 0)
		for tick in 24:
			brain.think(1.0 / 30, pawn, world)
		_check(brain.state == &"Recover" and brain.move < 0, "turn away from water")
		world.fighters[0].pos.x = 0
		world.goal.pos = Vector2(-.3, .8)
		world.goal.vel = Vector2(15, 2)
		world.goal.thrower = 2
		brain = BotBrain.new(31, tier, 0, 0)
		for tick in 24:
			brain.think(1.0 / 30, pawn, world)
			_check(brain.button != &"grab", "leave teammate's shot alone")
		# A static obstruction and an unreachable basket. Force the
		# decision timers to run even though the pawn cannot advance.
		world.goal.carrier = 0
		world.goal.basket = Vector2(20, 8)
		world.fighters[0].objective = true
		brain = BotBrain.new(31, tier, 0, 0)
		var moved := false
		var cleared := false
		for tick in 150:
			brain.think(1.0 / 30, pawn, world)
			moved = moved or (brain.state == &"Reposition" and brain.button == &"jump")
			cleared = cleared or (brain.state == &"Clear fish" and brain.button == &"punch")
		_check(moved and cleared, "retry and release when boxed in")
		cases += 3


func _drill(viewport: SubViewport, seed_value: int, positions: Array):
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(preload("res://scenes/stages/village.tscn"))
	arena.player_count = positions.size()
	arena.team = positions.size() == 4
	arena.bot_seed = seed_value
	arena.bot_difficulty.assign([4, 0, 4, 2] if arena.team else [1, 4])
	arena.mode_name = MODE
	viewport.add_child(arena)
	await physics_frame
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for i in positions.size():
		var x: float = positions[i]
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(x, 1.5, 0), Vector3(x, -1, 0), ActiveRagdollFighter.WORLD))
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = floor_hit.position
	arena._spawn_pair()
	for tick in 32:
		await physics_frame
	return arena


func _steal(seed_value: int, opener: StringName) -> void:
	var viewport := SubViewport.new()
	var arena = await _drill(viewport, seed_value, [-.45, .45])
	var mode: Fish = arena.mode
	_check(mode.handle_input(0, &"grab", Vector2.ZERO), "rival has possession")
	arena.bot_seats.assign([1])
	var challenged := false
	var loose := false
	for tick in 180:
		await physics_frame
		var b: BotBrain = arena._brains[1]
		challenged = challenged or (b.state == &"Intercept" and b.button == opener)
		if challenged and mode.carrier == -1 and mode.thrower == -1:
			loose = true
		if mode.carrier == 1:
			break
	_check(loose and mode.carrier == 1 and mode.scores.count(0) == 2, "disarm and steal with " + opener)
	arena.fighters[1].health = 0
	await physics_frame
	# The KO clears the fish credit and gives the rival 3 points
	# (f7fM3VLyGVg research frames 0007 to 0009: 10 -> 13).
	_check(mode.carrier == -1 and mode.thrower == -1 and mode.scores == PackedInt32Array([KO_POINTS, 0]),
			"KO clears credit")
	var rival: ActiveRagdollFighter = arena.fighters[0]
	var last: Vector3 = mode.prop.global_position
	var fell := last
	var jump := 0.0
	for tick in 4 * HZ:
		await physics_frame
		jump = maxf(jump, mode.prop.global_position.distance_to(last))
		last = mode.prop.global_position
		if arena._bot_life > 0:
			break
	_check(arena._bot_life == 1 and mode.carrier == -1 and mode.thrower == -1
			and arena.fighters[0] == rival, "KO'd seat returns without possession")
	_check(jump < 20.0 / HZ, "the fish stays where it fell, step %.3f" % jump)
	_check(jump < .3 and absf(last.x - fell.x) < 2.0, "KO drops the fish in place, moved %.2f" % absf(last.x - fell.x))
	cases += 1
	viewport.free()


# A live two-CPU passing drill against two stationary rivals. P1 and P3
# need to complete both throws through normal controls. No mode calls.
func _relay() -> void:
	var viewport := SubViewport.new()
	var arena = await _drill(viewport, 2, [-.5, -6, 4.3, -3.5])
	arena.bot_seats.assign([0, 2])
	var mode: Fish = arena.mode
	var passed := false
	var caught := false
	var shot := false
	for tick in 210:
		await physics_frame
		if mode.thrower == 0 and arena._brains[0].state == &"Pass fish":
			states[arena._brains[0].state] = true
			passed = true
		if passed and mode.carrier == 2 and mode.thrower == -1:
			caught = true
		if caught and mode.thrower == 2:
			shot = true
		if mode.scores[2] > 0:
			break
	_check(shot and mode.scores == PackedInt32Array([0, 0, 10, 0]) and mode.score_for(0) == 10
			and mode.score_for(1) == 0, "P1 pass, P3 catch and goal, single team credit")
	cases += 1
	viewport.free()


func _water() -> void:
	var arena := MATCH.instantiate()
	arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
	arena.mode_name = MODE
	arena.bot_seats.assign([0, 1])
	root.add_child(arena)
	var mode: Fish = arena.mode
	mode.prop.global_position = Vector3(-10.6, .5, 0)
	var returned := false
	for tick in HZ:
		await physics_frame
		if mode.prop.global_position.distance_to(mode.origin) < .1:
			returned = true
			break
	_check(returned and mode.carrier == -1 and mode.thrower == -1 and mode.scores.count(0) == 2,
			"submerged fish returns to the shelf without credit")
	cases += 1
	arena.free()
