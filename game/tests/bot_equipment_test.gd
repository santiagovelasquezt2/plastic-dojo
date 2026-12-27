extends SceneTree
## Run twice at each fixed draw rate. As in the hosted replay the full match
## always uses 120 Hz Jolt. The controller probes also vary input substeps.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Gear := preload("res://scripts/ai/bot_pickups.gd")
const STAGES := ["glade", "village", "windmill", "whale_restaurant",
	"lion_temple", "staring_forest", "city_park", "ninja_hideout"]
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
# Select first-sighting attempts. The negative controls below also exercise
# seeds that walk past the very same pickup.
const SEEDS := [0, 5, 2, 3, 4]
# Use throwable items from the stage's supply. The separate physical
# weapon cases below also cover grips that are normally swung or eaten.
const THROWS := [&"noodles", &"shuriken", &"clay_pot", &"gold_pot", &"crate"]
var failures := 0
var cases := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[BOTEQ] FAIL ", label)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = 120
	await physics_frame
	_controls()
	await _weapons()
	for game in ["Capture the Fish", "Dodgeball"]:
		await _handoff(game)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for stage in STAGES.size():
		var level: PackedScene = load("res://scenes/stages/%s.tscn" % STAGES[stage])
		for game in MODES.size():
			var first := await _round(level, stage, game)
			var second := await _round(level, stage, game)
			_check(first == second, "replay %s %s" % [STAGES[stage], MODES[game]])
			digest.update(first)
			cases += 5
		print("[BOTEQ] ", STAGES[stage], " complete")
	print("[BOTEQ] replay 120Hz Jolt ", digest.finish().hex_encode())
	if not failures:
		print("[BOTEQ] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _floor(arena: Node3D, x: float) -> Vector3:
	# The middle of the Hideout lane is a one-way deck: the bridge.
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 1.2, 0),
			Vector3(x, -1.2, 0), ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM)
	return arena.get_world_3d().direct_space_state.intersect_ray(query).position


func _round(level: PackedScene, stage: int, game: int) -> PackedByteArray:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(level)
	arena.mode_name = MODES[game]
	arena.bot_seats.assign([0])
	viewport.add_child(arena)
	await physics_frame
	await physics_frame
	# Exercise the production spawner on the normal starting lineup.
	arena._pickups._ticks = 1
	await physics_frame
	var drops := arena.find_children("*", "RigidBody3D", true, false).filter(
			func(p): return p is WeaponProp and p.available() and p.get_parent() == arena)
	var label := "%s %s" % [STAGES[stage], MODES[game]]
	_check(drops.size() == 1, label + " shared drop")
	var pool: Array = Gear.POOLS[arena.stage.name]
	var throws := pool.filter(func(kind): return kind in THROWS)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for drop in drops:
		digest.update(var_to_bytes([drop.kind, drop.global_transform]))
		_check(drop.kind in pool, label + " arena drop")
		_check(game != 2 or drop.kind != &"fish", label + " duplicate fish")
		var contents := {&"clay_pot": &"noodles", &"gold_pot": &"shuriken", &"crate": &"nunchaku"}
		if drop.kind in contents:
			_check(drop.contents == Gear.ITEMS[contents[drop.kind]], label + " container contents")
		drop.free()
	# Reuse the stage, mode and hazards. Give each tier the same encounter
	# in the ground lane. Stay clear of the moving sail and pendulum.
	var x: float = [-3.5, -4.3, 7.0, -3.5, -8.8, 3.35, -3.5, -3.5][stage]
	var side := -signf(x)
	arena.stage.get_node("SpawnP1").global_position = _floor(arena, x)
	arena.stage.get_node("SpawnP2").global_position = _floor(arena, x + 3.5 * side)
	# Start the objective outside the rotating sail and pendulum sweeps.
	# An incoming ball must preempt a weapon throw (covered by _handoff).
	# The Staring Forest fish starts on the right ledge, out of this lane
	# (audit O7 and the objectives registry: inferred, no reference capture).
	if "prop" in arena.mode and arena.stage.name in [&"Windmill", &"LionTemple", &"StaringForest"]:
		arena.mode.origin = _floor(arena, x + 3.1 * side) + Vector3.UP * .45
	for tier in 5:
		var kind: StringName = throws[(game + tier) % throws.size()]
		arena.bot_seed = SEEDS[tier]
		arena.bot_difficulty[0] = tier
		arena._spawn_pair()
		# Settle the newly constructed limbs before the item arrives.
		arena.bot_seats.clear()
		for settle in 24:
			await physics_frame
		arena.bot_seats.assign([0])
		var f: ActiveRagdollFighter = arena.fighters[0]
		var item: WeaponProp = Gear.ITEMS[kind].instantiate()
		item.position = _floor(arena, x + .68 * side) + Vector3.UP * .37
		var launches: Array[Vector3] = []
		item.released.connect(func(velocity): launches.append(velocity))
		arena.add_child(item)
		var picked := false
		var used := false
		var safe := true
		var states := {}
		for tick in 210:
			await physics_frame
			if not arena._brains.has(0) or arena._reset_delay > 0:
				safe = false
				break
			var b: BotBrain = arena._brains[0]
			states[b.state] = true
			var hip := f.pelvis.global_position
			safe = safe and hip.y > -.65 and absf(hip.x - x) < 3 and f.health > 0 and not f.knocked_down \
					and not (f.held_prop and f.holding_prop)
			picked = picked or (is_instance_valid(item) and item.holder == f)
			# An incoming loose ball may cause a drop before the successful
			# launch. Count only an actual aimed release from this grip.
			used = picked and f.action == &"throw" and not f.held_prop and not launches.is_empty() \
					and launches.back().length() > 10 and launches.back().x * side > 0
			var sample := [b.state, b.move, b.running, b.button, b.aim, b.sweep,
				b.release, b.pose, launches, arena.mode.remaining, arena.mode.scores]
			for fighter in arena.fighters:
				sample.append([fighter.action, fighter.frame, fighter.health, fighter.holding_prop])
				for limb: RigidBody3D in fighter.bodies.values():
					sample.append([limb.global_transform, limb.linear_velocity, limb.angular_velocity])
			if is_instance_valid(item):
				sample.append([item.kind, item.global_transform, item.linear_velocity, item.angular_velocity])
			if "prop" in arena.mode:
				sample.append([arena.mode.carrier, arena.mode.prop.global_transform, arena.mode.prop.linear_velocity])
			digest.update(var_to_bytes(sample))
			if used:
				break
		_check(safe and picked and used, "%s tier %d %s safe=%s pickup=%s use=%s states=%s" %
				[label, tier, kind, safe, picked, used, states.keys()])
		if is_instance_valid(item):
			item.drop()
			item.free()
	viewport.free()
	return digest.finish()


# Feed the same geometry at both controller rates. All action samples use
# gameplay think(), including its delayed observations and seeded notice roll.
func _first(point: Vector2, changes := {}, seed_value := 4, hz := 120, own := {}) -> BotBrain:
	var pawn := BotSim.Pawn.new(0, -1, 0)
	var self_row := pawn.observe()
	self_row.merge(own, true)
	var world := {fighters=[self_row, BotSim.Pawn.new(1, -1, 4).observe()],
		mode="Deathmatch", goal={}, bounds=Vector2(-5, 5), platforms=[Vector3(-5, 5, 0)],
		hazards=[], props=[{pos=point, vel=Vector2.ZERO, kind=&"staff"}]}
	world.merge(changes, true)
	var brain := BotBrain.new(seed_value, 4, 0)
	for tick in range(hz):
		if brain.think(1.0 / hz, pawn, world) and brain.state != &"Observe":
			break
	return brain


func _controls() -> void:
	var seen := 0
	var nearby := Vector2(.65, .15)
	for n in 40:
		var a := _first(nearby, {}, n, 60)
		var b := _first(nearby, {}, n, 120)
		_check(a.decisions in [4, 5] and a.decisions == b.decisions and a.button == b.button
				and a.aim == b.aim and a.move == b.move, "delayed cross-rate input %d" % n)
		if a.state == &"Pick up":
			seen += 1
			_check(a.button == &"grab" and a.aim.y < -.3, "low grab")
		cases += 1
	_check(seen > 0 and seen < 40, "imperfect notice")
	var walk := _first(Vector2(2.3, .3))
	_check(walk.state == &"Pick up" and walk.move > 0, "walk to clear pickup")
	var jump := _first(Vector2(1, 2.8), {platforms=[Vector3(-5, 5, 0), Vector3(.1, 2, 2.6)]})
	_check(jump.state == &"Pick up" and jump.button == &"jump" and jump.aim.y > 0, "jump to deck")
	var lake := _first(Vector2(1, -1.35))
	var ledge := _first(Vector2(1.8, .1), {bounds=Vector2(-5, 2.05)})
	var hole := _first(Vector2(2.5, .1), {platforms=[Vector3(-5, .55, 0), Vector3(2, 5, 0)]})
	var blade := _first(Vector2(2.8, .2), {hazards=[Vector2(2, .85)]})
	for risk in [lake, ledge, hole, blade]:
		_check(risk.state != &"Pick up", "unsafe gear pursuit")
	var ball := {pos=Vector2(.9, .4), vel=Vector2.ZERO, carrier=-1, armed=false}
	var chase := _first(nearby, {mode="Dodgeball", goal=ball})
	var drop := _first(nearby, {mode="Dodgeball", goal=ball}, 4, 120, {weapon=&"staff"})
	_check(chase.state == &"Chase ball" and chase.button == &"grab" and drop.button == &"grab"
			and drop.sweep == Vector2.ZERO, "objective handoff")
	var pass_ball := _first(nearby, {mode="Dodgeball", goal=ball}, 4, 120, {objective=true})
	_check(pass_ball.state == &"Throw ball" and pass_ball.button == &"punch", "throw ball first")
	var incoming := {pos=Vector2(3, .8), vel=Vector2(-8, 0), carrier=-1, armed=true}
	var dodge := _first(nearby, {mode="Dodgeball", goal=incoming})
	_check(dodge.state != &"Pick up", "no pickup in front of a live ball")
	ball.basket = Vector2(0, 3)
	ball.side = false
	var score := _first(nearby, {mode="Capture the Fish", goal=ball}, 4, 120, {objective=true})
	_check(score.state == &"Shoot fish" and score.button == &"punch", "shoot fish first")
	ball.pos = Vector2(3, .8)
	ball.vel = Vector2(0, 8)
	var flight := _first(nearby, {mode="Capture the Fish", goal=ball})
	var detour := _first(Vector2(-1.5, .2), {mode="Capture the Fish", goal=ball})
	_check(flight.state == &"Pick up" and detour.state != &"Pick up", "stay on route during fish flight")
	var hill := _first(Vector2(-1.5, .2), {mode="King of the Hill", goal={pos=Vector2.ZERO, width=2.4}})
	_check(hill.state == &"Hold hill" and hill.pose, "stay on the hill")
	cases += 12
	var switches := 0
	for n in 8:
		if _switch_after_release(n, &"throw"):
			switches += 1
		_check(not _switch_after_release(n, &""), "leave fumbled equipment behind")
		cases += 1
	_check(switches > 0, "notice a second weapon after throwing")


# M 6118–6163. The pot and star are distinct loose items. Allow a new
# attempt within three quarters of a second when the first was thrown.
func _switch_after_release(seed_value: int, action: StringName) -> bool:
	var brain := BotBrain.new(seed_value, 2, 0)
	var pawn := BotSim.Pawn.new(0, -1, 0)
	var enemy := BotSim.Pawn.new(1, -1, 4)
	for tick in 23:
		pawn.weapon = &"clay_pot" if tick == 0 else &""
		pawn.action = action if tick < 9 else &""
		var world := {fighters=[pawn.observe(), enemy.observe()], mode="Deathmatch", goal={},
			bounds=Vector2(-5, 5), platforms=[Vector3(-5, 5, 0)], hazards=[],
			props=[{pos=Vector2(.65, .15), vel=Vector2.ZERO, kind=&"shuriken"}]}
		brain.think(1.0 / BotBrain.RATE, pawn, world)
		if brain.state == &"Pick up" and brain.button == &"grab":
			return true
	return false


# A real fighter on level pavement covers the long and articulated grips
# as well as both uses of the carton (the matrix throws it at full health).
func _weapons() -> void:
	var arena := MATCH.instantiate()
	arena.select_stage(preload("res://scenes/stages/city_park.tscn"))
	arena.bot_seed = SEEDS[2]
	arena.bot_difficulty[0] = 2
	root.add_child(arena)
	for kind in [&"staff", &"nunchaku", &"fish", &"noodles", &"clay_pot", &"gold_pot", &"crate"]:
		arena.bot_seats.clear()
		arena._spawn_pair()
		for settle in 24:
			await physics_frame
		arena.bot_seats.assign([0])
		var f: ActiveRagdollFighter = arena.fighters[0]
		var item: WeaponProp = Gear.ITEMS[kind].instantiate()
		item.position = f.position + Vector3(.5, .3, 0)
		if kind == &"noodles":
			f.health = 60
		arena.add_child(item)
		var held := false
		var used := false
		for tick in 285:
			await physics_frame
			var brain: BotBrain = arena._brains[0]
			if is_instance_valid(item) and item.holder == f:
				held = true
			match kind:
				&"noodles":
					used = f.health == 80 and not f.held_prop
				&"staff", &"nunchaku", &"fish":
					used = f.held_prop == item and brain.sweep != Vector2.ZERO and f._weapon_clock > 0
				_:
					used = f.action == &"throw" and is_instance_valid(item) and item._thrown
			if used:
				break
		_check(held and used, "physical pickup and use " + kind)
		if kind == &"staff" and held and used:
			f.receive_hit(arena.fighters[1], 8, Vector3(-3, 3, 0), false, false,
					ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
			_check(not f.held_prop and not item.holder, "knockdown frees the staff")
		if is_instance_valid(item):
			item.drop()
			item.free()
		cases += 1
	arena.free()


# Isolate the input hook. A held weapon and a loose objective can be
# simultaneously within reach, but the fighter only has one free hand.
func _handoff(game: String) -> void:
	var arena := MATCH.instantiate()
	arena.mode_name = game
	root.add_child(arena)
	var f: ActiveRagdollFighter = arena.fighters[0]
	var item: WeaponProp = Gear.ITEMS[&"staff"].instantiate()
	arena.add_child(item)
	_check(item.pickup(f), game + " handoff setup")
	arena.mode.prop.global_position = f.pelvis.global_position
	arena._press(0, &"grab", Vector2.DOWN)
	_check(not f.holding_prop and arena.mode.carrier == -1, game + " no dual grip")
	await physics_frame
	await physics_frame
	_check(not f.held_prop, game + " weapon released")
	arena.mode.prop.global_position = f.pelvis.global_position
	arena._press(0, &"grab", Vector2.DOWN)
	_check(f.holding_prop and arena.mode.carrier == 0, game + " free hand takes objective")
	arena.free()
	cases += 1
