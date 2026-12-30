extends SceneTree
## The five drill challenges against the target score tables.
## Launch at --fixed-fps 60 and 120. One row can be
## run alone with -- --row=6

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const FireflyDrill := preload("res://scripts/challenges/drills/firefly_drill.gd")
const JugglingDrill := preload("res://scripts/challenges/drills/juggling_drill.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var rate := 60
var failures := 0
var solo


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("[DRILLS] FAIL %d Hz %s" % [rate, what])


func _seconds(time: float) -> void:
	for i in roundi(time * rate):
		await physics_frame


func _run() -> void:
	await process_frame
	rate = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = rate
	_ladders()
	var only := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--row="):
			only = int(argument.trim_prefix("--row="))
	var rows := {3: _fish, 5: _hill, 6: _firefly, 7: _cleaning, 8: _juggling}
	for row: int in rows:
		if only and row != only:
			continue
		solo = SOLO.instantiate()
		solo.save_path = ""
		root.add_child(solo)
		await physics_frame
		solo.start_challenge(row)
		solo.arena.player.team = 0
		await physics_frame
		var before := failures
		await rows[row].call()
		print("[DRILLS] row %d %d Hz, %d failures" % [row, rate, failures - before])
		solo.free()
		await physics_frame
	if failures:
		printerr("[DRILLS] FAIL %d checks at %d Hz" % [failures, rate])
	else:
		print("[DRILLS] PASS %d Hz" % rate)
	quit(int(failures > 0))


## Score totals read from the footage counters.
func _ladders() -> void:
	var total := 0
	for step in [[1, 75], [2, 165], [3, 270], [4, 390], [8, 1020]]:
		total = 0
		for n in range(1, step[0] + 1):
			total += FireflyDrill.points(n, 0)
		_check(total == step[1], "firefly chain %d totals %d, expected %d" % [step[0], total, step[1]])
	_check(FireflyDrill.points(40, 2) == 675 and FireflyDrill.points(40, 1) == 450, "late firefly steps 675 and 450")
	total = 8575 # J 1:56 -> 1:35, one unbroken chain
	var n := 0
	for target in [8600, 8650, 8750, 9000, 9500, 10200, 11000, 12000, 13300, 14800, 16550, 18550, 21050, 24050, 27550, 32050, 36550]:
		n += 1
		total += JugglingDrill.points(n)
		_check(total == target, "juggle hit %d totals %d, expected %d" % [n, total, target])


func _fish() -> void:
	var arena = solo.arena
	var player: Fighter = arena.player
	var mode = arena.mode
	_check(arena.fighters.size() <= 2 and solo.seconds_left > 299, "fish starts with one defender and 5:00")
	await _seconds(1.5)
	# The fish rests on the high right shelf, out of a floor jump's reach.
	var shelf: Vector3 = mode.prop.global_position
	_check(shelf.y > 6 and shelf.x > 5, "fish waits on the high right shelf: %s" % shelf)
	# Three goals: grab the fish, throw it down into the bowl.
	for goal in 3:
		var bowl: Vector3 = mode.basket.global_position
		# f7fM 78-83 s: a goal takes the fish away for 2.5 s, then it falls to its start.
		for i in 4 * rate:
			if not mode.fish_away():
				break
			await physics_frame
		_check(not mode.fish_away(), "the fish comes back after goal %d" % goal)
		for i in 4 * rate:
			player.health = 100
			if player.grounded and player.action == &"" and not player.knocked_down and not player.held_by and not player.in_hitstun():
				break
			await physics_frame
		# Defenders go for the fish too. A hit makes one let go.
		if mode.carrier > 0:
			var thief: Fighter = arena.fighters[mode.carrier]
			_check(thief.receive_hit(player, 1, Vector3(4, 3, 0), false), "a defender holding the fish can be hit")
			for i in ceili(.1 * rate):
				if mode.carrier < 0:
					break
				await physics_frame
			_check(mode.carrier < 0 and not thief.holding_prop, "a hit knocks the fish loose, carrier %d" % mode.carrier)
		mode.prop.global_position = player.pelvis.global_position
		_check(solo.drill.control(&"grab", true) and mode.carrier == 0 and player.holding_prop,
				"player picks the fish up: goal %d, carrier %d, action '%s', down %s, held %s, gap %.2f" % [goal + 1, mode.carrier, player.action,
				player.knocked_down, player.held_by != null, player.pelvis.global_position.distance_to(mode.prop.global_position)])
		var score: int = solo.score
		mode._release(Vector3.DOWN * 4, 0)
		mode.prop.global_position = bowl + Vector3.UP * .5
		mode.previous = mode.prop.global_position
		await _seconds(.6)
		_check(solo.score - score >= 500 and (solo.score - score - 500) % 3 == 0, "a goal pays 500: %d" % (solo.score - score))
		_check(solo.drill.fish == goal + 1, "goal counted once: %d" % solo.drill.fish)
		_check(mode.fish_away() and not mode.prop.visible, "the fish is away after goal %d" % (goal + 1))
		await _seconds(1)
		if not solo.active:
			_check(false, "fish run ended early, health %d" % arena.player.health)
			return
	await _seconds(3.0)
	_check(not mode.fish_away() and mode.prop.global_position.distance_to(shelf) < 1.0 or mode.carrier >= 0, "fish returns to the shelf")
	solo.seconds_left = 200
	await _seconds(.3)
	_check(arena.fighters.size() == 4, "three defenders by 3:49")


func _hill() -> void:
	var arena = solo.arena
	var player: Fighter = arena.player
	var mode = arena.mode
	var top: Vector3 = mode.zone.global_position
	# Keep the opponent out of the way and measure ten seconds alone.
	var away := func() -> void:
		var other: Fighter = arena.fighters[1]
		other.health = 100
		if absf(other.pelvis.global_position.x - top.x) < 4 or other.pelvis.global_position.y > 2.5:
			_shift(other, Vector3(top.x + 6.5, 1.2, 0))
	_shift(player, top + Vector3.UP * .9)
	await _seconds(.7)
	_check(mode.holder == 0, "player alone holds the hill")
	# Trigger and stick, as a player poses. Up, so the stick does not walk.
	var pads := root.get_node("Pads")
	pads.simulate_connect(0, "Xbox Wireless Controller")
	pads.join(0, 0)
	await _seconds(.2)
	var hits := [0]
	player.damaged_by.connect(func(_source: Fighter, _amount: int) -> void: hits[0] += 1)
	# Its AI also throws Lightning Balls and Fireflies from the far side.
	arena.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	for posed in [false, true]:
		if posed:
			pads.simulate_motion(0, JOY_AXIS_TRIGGER_LEFT, 1.0)
			pads.simulate_motion(0, JOY_AXIS_LEFT_Y, -1.0)
			await _seconds(.1)
			_check(player.free_pose, "trigger and stick pose on the hill")
		var start: int = solo.drill.king
		var spent := 0
		var lapses := {}
		var trail := []
		hits[0] = 0
		while spent < rate * 4:
			away.call()
			player.health = 100
			await physics_frame
			spent += 1
			if spent % rate == 0:
				trail.append(player.pelvis.global_position.snapped(Vector3.ONE * .01))
			if player.free_pose != posed or mode.holder != 0:
				var why := "pose %s action '%s' holder %d stun %s" % [player.free_pose, player.action, mode.holder, player.in_hitstun()]
				lapses[why] = lapses.get(why, 0) + 1
		var ticks: int = solo.drill.king - start
		var due := 20 if posed else 10
		_check(absi(ticks - due) <= 1, "4 s alone %s is %d King Points, got %d, lapses %s, hits %d, each second at %s, top %s" % ["posing" if posed else "standing", due, ticks, lapses, hits[0], trail, top])
		_check(hits[0] == 0, "nobody disturbs the hill")
		_check(absf(trail[-1].x - trail[0].x) < .35, "stands still on the hill, %s" % [trail])
	# A sideways stick poses the arms. It must not walk the player off the hill.
	pads.simulate_motion(0, JOY_AXIS_LEFT_Y, 0.0)
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1.0)
	_shift(player, top + Vector3.UP * .9)
	await _seconds(.4)
	var stood: float = player.pelvis.global_position.x
	for i in rate:
		away.call()
		player.health = 100
		await physics_frame
	var drift: float = absf(player.pelvis.global_position.x - stood)
	_check(player.free_pose and mode.holder == 0 and drift < .35, "posing sideways stays put, moved %.2f" % drift)
	pads.simulate_motion(0, JOY_AXIS_TRIGGER_LEFT, 0.0)
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 0.0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	_check(arena.command(key) == &"", "E poses on the hill, so it does not also throw a Firefly")
	pads.leave(0)
	pads.simulate_disconnect(0)
	_check(is_equal_approx(mode.points_per_second * mode.pose_multiplier, 5.0), "Free Pose doubles the rate")
	var score: int = solo.score
	var king: int = solo.drill.king
	arena.fighters[1].health = 0
	await physics_frame
	await physics_frame
	_check(solo.score - score - 20 * (solo.drill.king - king) == 100, "knockout pays 100")


func _shift(fighter: Fighter, to: Vector3) -> void:
	var by := to - fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += by
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO


## Fly from target to target with the real move, as W does.
func _firefly() -> void:
	var arena = solo.arena
	var player: Fighter = arena.player
	var drill = solo.drill
	_check(player.chi == 5 and drill.targets.discs.size() == 2, "five orbs and a pair of targets")
	await _seconds(2)
	for disc: Node3D in drill.targets.discs:
		var seen: Vector2 = arena.camera.unproject_position(disc.global_position) / arena.camera.get_viewport().get_visible_rect().size
		_check(Rect2(0, 0, 1, 1).has_point(seen), "opening target is in the picture: %s" % seen)
	arena.control(&"jump", true)
	await _seconds(.25)
	var flights := 0
	var longest := 0
	var chest := [Vector3.ZERO]
	var seen := {}
	# Each break shows its count over the player.
	var watch := func() -> void:
		for badge in arena.badges.tosses:
			if badge not in seen:
				_check(badge.count == 1 or seen and badge.count == seen.values().back() + 1, "%dx after %s" % [badge.count, seen.values()])
				_check(badge.origin.is_equal_approx(chest[0]), "%dx leaves the chest" % badge.count)
				seen[badge] = badge.count
	for i in 20 * rate:
		watch.call()
		chest[0] = player.bodies.Torso.global_position
		if drill.targets.discs.is_empty():
			await physics_frame
			continue
		var nearest: Node3D = drill.targets.discs[0]
		for disc: Node3D in drill.targets.discs:
			if disc.global_position.distance_to(player.pelvis.global_position) < nearest.global_position.distance_to(player.pelvis.global_position):
				nearest = disc
		var aim3: Vector3 = nearest.global_position - player.pelvis.global_position
		var aim := Vector2(aim3.x, aim3.y).normalized()
		if player.action == &"" and player.chi > 0:
			player.press(&"firefly", aim)
			flights += 1
		player.set_aim(aim)
		longest = maxi(longest, solo.combo)
		await physics_frame
	watch.call()
	var broken: int = drill.broken[0] + drill.broken[1] + drill.broken[2]
	_check(seen.size() == broken, "one badge for each target: %s" % [seen.values()])
	print("[DRILLS] firefly: %d flights, %d breaks, best chain %d, score %d, chi %d" % [
			flights, broken, longest, solo.score, player.chi])
	_check(broken >= 5, "20 s of Firefly breaks targets: %d" % broken)
	_check(longest >= 2, "breaks can be chained in the air: %d" % longest)
	_check(solo.active, "firefly run stays live")


func _cleaning() -> void:
	var arena = solo.arena
	_check(solo.seconds_left > 479 and arena.fighters.size() <= 2, "cleaning starts with one opponent and 8:00")
	var totals: Array[int] = []
	for kill in 21:
		var slot := 0
		for i in rate * 4:
			await physics_frame
			arena.player.health = 100
			for s in range(1, arena.fighters.size()):
				if arena.fighters[s].health > 0:
					slot = s
			if slot:
				break
		if not slot:
			_check(false, "opponent %d never arrived" % (kill + 1))
			return
		var score: int = solo.score
		if kill == 0:
			# Over the cliff, not beaten down.
			_shift(arena.fighters[slot], Vector3(0, arena.fall_line - .5, 0))
		else:
			arena.fighters[slot].health = 0
		await physics_frame
		await physics_frame
		totals.append(solo.score - score)
		if kill == 0:
			await _seconds(1.7)
			_check(arena.fighters.size() == 3, "two opponents follow the first")
	_check(totals[0] == 100, "a ring-out pays 100: %d" % totals[0])
	_check(totals[14] >= 580 and totals[16] >= 740 and totals[19] >= 1600, "late wave bonuses %s" % [totals])
	# The player is not rescued from the cliff.
	_shift(arena.player, Vector3(arena.player.pelvis.global_position.x, arena.fall_line - 1, 0))
	await physics_frame
	await physics_frame
	_check(not solo.active and arena.hud.results, "falling off the cliff ends the run")


func _juggling() -> void:
	var arena = solo.arena
	var drill = solo.drill
	var player: Fighter = arena.player
	var badges = arena.badges
	await _seconds(1)
	_check(solo.score == 0 and solo.combo == 0, "nothing scored at rest")
	drill.frog.receive_hit(player, 3, Vector3(0, 9, 0), false)
	_check(solo.score == 0 and badges.tosses.is_empty(), "a hit on the ground does not score")
	await _seconds(.25)
	var expected := 0
	for hit in 6:
		drill.frog.receive_hit(player, 3, Vector3(0, 8, 0), false)
		expected += JugglingDrill.points(hit + 1)
		_check(solo.combo == hit + 1 and solo.score == expected, "air hit %d: combo %d score %d" % [hit + 1, solo.combo, solo.score])
		var badge = badges.tosses.back()
		_check(badge and badge.count == hit + 1 and badge.origin == drill.frog.bodies.Torso.global_position,
				"%dx leaves the frog" % (hit + 1))
		await _seconds(.2)
	_check(solo.score == 1625, "six air hits total 1625: %d" % solo.score)
	# One 0x where the frog comes down, and no second one.
	var resets := {}
	for i in roundi(4 * rate):
		await physics_frame
		for badge in badges.tosses:
			if badge.count == 0 and badge not in resets:
				_check(not drill.frog.aloft(), "no 0x before he lands")
				resets[badge] = badge.origin.distance_to(drill.frog.bodies.Torso.global_position)
	_check(solo.combo == 0, "landing resets the chain")
	_check(resets.size() == 1 and resets.values()[0] < .5, "one 0x out of his chest: %s" % [resets.values()])
	_check(drill.frog.health == 100 and solo.active, "the frog cannot be knocked out")
	player.chi = 0
	await _seconds(2.6)
	_check(player.chi == 5, "orbs refill: %d" % player.chi)
	_shift(drill.frog, Vector3(0, arena.fall_line - 1, 0))
	await _seconds(.3)
	_check(drill.frog.pelvis.global_position.y > -2, "a lost frog comes back")
