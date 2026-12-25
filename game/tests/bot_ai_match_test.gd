extends SceneTree
## Preserve the native 60 and 120 physics matrices. The hosted rematch
## always uses production 120 Hz Jolt at either presentation rate. Compare
## the two process digests with game/tools/check_bot_replays.sh.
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
var live_ticks := 0
var guard_ticks := 0
var idle_ticks := 0
var strikes := 0
var live_top := {
	BotProfiles.Tier.EXPERT: {ticks=0, strikes=0, guard=0, spends=0},
	BotProfiles.Tier.MASTER_BAO: {ticks=0, strikes=0, guard=0, spends=0},
}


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
	await _locked_seats()
	_observation_order()
	await _rematch([1, 0, 1, 2])
	await _rematch([1, 0, 3, 4])
	await _weapon("gold_pot", &"Throw prop")
	await _weapon("crate", &"Throw prop")
	await _weapon("staff", &"Sweep")
	var first := await _round(0, 0)
	var replay := await _round(0, 0)
	_check(first == replay, "per-tick state differs %s vs %s" % [first, replay])
	for game in MODES.size():
		for seed_index in 10:
			if game == 0 and seed_index == 0:
				continue
			await _round(game, seed_index)
	print("[BOT] %d Hz points=%s winners (tie/P1/P2)=%s states=%s" % [hz, totals, winners, states.keys()])
	for game in MODES.size():
		_check(totals[game] > 0, "no score in " + MODES[game])
	var cadence := float(strikes * hz) / live_ticks
	var guard := float(guard_ticks) / live_ticks
	var idle := float(idle_ticks) / live_ticks
	print("[BOT] live Deathmatch strikes/s=%.3f guard=%.3f idle=%.3f" % [cadence, guard, idle])
	_check(cadence > .10 and cadence < 2.5, "live attack cadence")
	_check(guard > 0 and guard < .25, "live brief cover")
	_check(idle > .02 and idle < .60, "live stance share")
	for state in [&"Chase fish", &"Carry fish", &"Shoot fish", &"Throw ball", &"Contest", &"Aerial"]:
		_check(states.has(state), "missing live decision " + state)
	_check(winners[1] > 0 and winners[2] > 0, "both seats must win")
	# In the matrix above all tier 4 Deathmatches are Lion Temple mirrors.
	# Add a flat approach with two orbs apiece and swap sides each round.
	for seed_index in 8:
		await _round(0, seed_index, [3, 4] if seed_index % 2 == 0 else [4, 3])
	for tier in live_top:
		var m: Dictionary = live_top[tier]
		var label: String = BotProfiles.NAMES[tier]
		var starts := float(m.strikes * hz) / maxi(1, m.ticks)
		var covered := float(m.guard) / maxi(1, m.ticks)
		print("[BOT] %s live strikes/s=%.3f guard=%.3f ticks=%d opening Chi=%d/8" %
				[label, starts, covered, m.ticks, m.spends])
		_check(m.ticks > 10 * hz and starts > .1 and starts < 1.8, label + " live cadence")
		_check(covered > 0 and covered < .18, label + " live guard")
		_check(m.spends in range(1, 7), label + " live opening Chi choices")
	if not failures:
		print("[BOT] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _ownership() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	await process_frame
	var two_pads: bool = host.menu.pads.pad_count() >= 2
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


func _locked_seats() -> void:
	var pads := root.get_node("Pads")
	for id in [3, 1, 2]:
		pads.simulate_connect(id, "Xbox", str(id))
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=4", "--seed=29"]))
	var arena := host.get_node("GladeMatch")
	_check(arena.bot_seats == [1, 2, 3], "seeded default depends on attached pads")
	await physics_frame
	await physics_frame
	pads.simulate_button(1, JOY_BUTTON_START, true)
	pads.simulate_button(1, JOY_BUTTON_START, false)
	for key in [KEY_B, KEY_ENTER]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		root.push_input(event)
		event.pressed = false
		root.push_input(event)
	await physics_frame
	_check(pads.seat_device(0) == -1 and arena.bot_seats == [1, 2, 3]
			and pads.keyboard_seats.is_empty(), "late pad, keyboard or toggle changed seeded roster")
	pads.join(2, 1)
	pads.simulate_button(2, JOY_BUTTON_START, true)
	pads.simulate_button(2, JOY_BUTTON_START, false)
	await physics_frame
	_check(not paused and arena.bot_seats == [1, 2, 3], "pad Start on bot seat must not pause locked match")
	pads.leave(1)
	host.free()
	for id in [3, 1, 2]:
		pads.simulate_disconnect(id)
	cases += 1


func _observation_order() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	var items := []
	for kind in ["gold_pot", "crate", "staff"]:
		var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		prop.position = Vector3(-1 if kind == "staff" else 1, .5, 0)
		arena.add_child(prop)
		items.append(prop)
	var hazards := []
	for x in [1, -1]:
		var body := AnimatableBody3D.new()
		body.collision_layer = 256
		var shape := CollisionShape3D.new()
		shape.position.x = x
		shape.shape = BoxShape3D.new()
		body.add_child(shape)
		arena.stage.add_child(body)
		hazards.append(body)
	var before := BotWorld.new(arena.stage).snapshot(arena, [])
	for item in items:
		arena.move_child(item, 0)
	for hazard in hazards:
		arena.stage.move_child(hazard, 0)
	var after := BotWorld.new(arena.stage).snapshot(arena, [])
	_check(before.props == after.props and before.props.size() == 3 and before.props[0].kind == &"staff"
			and before.props[1].kind == &"crate", "canonical item order, including equal positions")
	_check(before.hazards == after.hazards and before.hazards.size() >= 2
			and before.hazards.front().x <= before.hazards.back().x, "canonical hazard order")
	arena.free()
	cases += 1


func _sample(arena: Node) -> PackedByteArray:
	var state := [arena.mode.remaining, arena.mode.scores, arena.mode.winner, arena._reset_delay]
	for f: ActiveRagdollFighter in arena.fighters:
		state.append([f.health, f.chi, f.action, f.frame, f.knocked_down])
		for ball in f._projectiles:
			state.append([ball.position, ball.velocity])
	# Include all limbs, loose props, objective bodies and debris at full
	# engine precision. No instance IDs or generated node names.
	for body: RigidBody3D in arena.find_children("*", "RigidBody3D", true, false):
		state.append([body.global_transform, body.linear_velocity, body.angular_velocity])
	return var_to_bytes(state)


func _rematch(levels: Array) -> void:
	Engine.physics_ticks_per_second = 120
	var extended := levels.has(BotProfiles.Tier.MASTER_BAO)
	var host := MAIN.instantiate()
	root.add_child(host)
	var first: Array[PackedByteArray] = []
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for launch in 2:
		await physics_frame
		if launch == 0:
			host._debug_launch(PackedStringArray(["--players=4", "--bots=3,1,0,2", "--stage=Windmill",
				"--seconds=4", "--difficulty=%d,%d,%d,%d" % levels, "--seed=29"]))
		else:
			host._start_match("Windmill", "Deathmatch", false, 4, 0, false)
		var arena := host.get_node("GladeMatch")
		_check(arena.bot_seats == [0, 1, 2, 3] and arena.bot_difficulty == levels, "replay lineup")
		var delays := {}
		var mismatch := -1
		var saw_pot := false
		for tick in 481:
			if not saw_pot:
				for prop in get_nodes_in_group(WeaponProp.GROUP):
					if arena.is_ancestor_of(prop) and prop.kind == &"gold_pot":
						saw_pot = true
			var sample := _sample(arena)
			if extended:
				# Include unconsumed inputs too, in seat order. A dropped
				# command need not change any limb in the current tick.
				for seat in arena.bot_seats:
					if not arena._brains.has(seat):
						continue
					var brain: BotBrain = arena._brains[seat]
					if brain.state != &"Observe" and not delays.has(seat):
						delays[seat] = brain.decisions - 1
					sample.append_array(var_to_bytes([seat, brain.difficulty, brain.decisions, brain.state,
						brain.target, brain.move, brain.running, brain.aim, brain.button, brain.sweep,
						brain.pose, brain.release]))
			if launch == 0:
				first.append(sample)
				digest.update(sample)
			elif mismatch < 0 and sample != first[tick]:
				mismatch = tick
			if tick < 480:
				await physics_frame
		_check(saw_pot, "Windmill equipment missing from live replay")
		if extended:
			_check(delays.get(2) in [4, 5] and delays.get(3) in [3, 4], "live delays %s" % delays)
		_check(mismatch == -1, "rematch differs at physics tick %d" % mismatch)
		_check(arena.mode.winner >= 0, "replay reaches timer")
		arena._finish()
		await process_frame
		await process_frame
		cases += 1
	print("[BOT] ", "Expert/Bao " if extended else "", "replay 120Hz Jolt ", digest.finish().hex_encode())
	host.free()
	Engine.physics_ticks_per_second = hz
	await physics_frame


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


func _round(game: int, seed_index: int, duel := []) -> String:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	var stage: String = STAGES[seed_index % STAGES.size()] if duel.is_empty() else "glade"
	if stage != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.mode_name = MODES[game]
	arena.seconds = 5
	arena.damage_scoring = game == 0
	arena.bot_seed = seed_index
	arena.bot_seats.assign([0, 1])
	arena.bot_difficulty.assign([seed_index % 5, (seed_index * 3 + 2) % 5] if duel.is_empty() else duel)
	viewport.add_child(arena)
	var label := "%s %s seed %d" % [stage, MODES[game], seed_index]
	if not duel.is_empty():
		label += " %s" % [duel]
		for fighter in arena.fighters:
			fighter.chi = 2
	var idle := [0, 0]
	var positions := [arena.fighters[0].pelvis.global_position, arena.fighters[1].pelvis.global_position]
	var hp := [100, 100]
	var last_frames := [INF, INF]
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var worst := 0
	for frame in hz * (arena.seconds + 1):
		await physics_frame
		digest.update(_sample(arena))
		if arena.mode.winner >= 0:
			break
		# A KO wait is not play time. It used to be the arena reset.
		var waiting: bool = arena._reset_delay > 0 or arena._respawn_left[0] > 0 or arena._respawn_left[1] > 0
		for i in 2:
			var fighter: ActiveRagdollFighter = arena.fighters[i]
			var pos := fighter.pelvis.global_position
			if game == 0 and not waiting:
				live_ticks += 1
				var tier: int = arena.bot_difficulty[i]
				if tier in live_top:
					live_top[tier].ticks += 1
					if not duel.is_empty() and frame == hz / 2 and fighter.chi < 2:
						live_top[tier].spends += 1
				if fighter.action == &"guard":
					guard_ticks += 1
					if tier in live_top:
						live_top[tier].guard += 1
				if fighter.action == &"" and not fighter.knocked_down and not fighter.in_hitstun() \
						and absf(fighter.pelvis.linear_velocity.x) < .35:
					idle_ticks += 1
				if fighter.action in [&"kick", &"punch", &"heavy_kick", &"heavy_punch"]:
					if fighter.frame < last_frames[i]:
						strikes += 1
						if tier in live_top:
							live_top[tier].strikes += 1
					last_frames[i] = fighter.frame
				else:
					last_frames[i] = INF
			if waiting or pos.distance_to(positions[i]) >= .28 or fighter.health != hp[i] or fighter.free_pose:
				positions[i] = pos
				hp[i] = fighter.health
				idle[i] = 0
			else:
				idle[i] += 1
			worst = maxi(worst, idle[i])
			if arena._brains.has(i):
				states[arena._brains[i].state] = true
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
	viewport.free()
	return digest.finish().hex_encode()
