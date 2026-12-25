extends SceneTree
## Reference KO rule (cOZJkHw1MEw 6282-6464 four players, 5bfIZyc1oE0 4601-4781 duel):
## only the beaten fighter leaves. It lies where it fell for 3.0 s (Dodgeball
## 1.4 s), then drops in with full health and one orb. Everyone else plays on.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
var failures := 0
var hz := 120


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: Variant = "") -> void:
	if not ok:
		failures += 1
		printerr("[RESPAWN] FAIL ", label, " ", detail)


func _arena(count: int, mode_name: String) -> Node3D:
	var arena: Node3D = MATCH.instantiate()
	arena.player_count = count
	arena.mode_name = mode_name
	arena.bot_seats.assign([])
	root.add_child(arena)
	return arena


# Ticks from the KO until seat i is refilled, in 60 Hz units.
func _wait_refill(arena: Node3D, i: int) -> float:
	for tick in 4 * hz:
		await physics_frame
		if arena.fighters[i].health > 0:
			return (tick + 1) * 60.0 / hz
	return -1.0


func _personal(count: int, mode_name: String, expected: float) -> void:
	var label := "%s %dP" % [mode_name, count]
	var arena := _arena(count, mode_name)
	for tick in hz:
		await physics_frame
	var alive: Object = arena.fighters[0]
	var body: Object = arena.fighters[1]
	if count == 4: # Leave mark 3 free, away from the fight.
		_shift(arena.fighters[2], alive.pelvis.global_position.x - 1.2)
	alive.health = 63
	alive.chi = 3
	body.chi = 4
	var clock: float = arena.mode.remaining
	body.receive_hit(alive, 100, Vector3(3, 4, 0), false)
	alive.set_move(0)
	var start: Vector3 = alive.pelvis.global_position
	for tick in hz / 2:
		await physics_frame
	_check(arena.fighters[1] == body and body.health == 0, label + " body stays down")
	# The survivor still answers its controls during the wait.
	arena._press(0, &"jump", Vector2.ZERO)
	var peak := 0.0
	for tick in hz / 2:
		await physics_frame
		peak = maxf(peak, alive.pelvis.global_position.y - start.y)
	_check(peak > 1.0, label + " survivor can act", peak)
	# A press from the beaten seat does nothing and is not saved up.
	arena._queue_input(1, &"punch")
	await physics_frame
	await physics_frame
	_check(body.action == &"" and arena._pending_inputs[1].is_empty(), label + " beaten seat ignores input")
	var waited: float = await _wait_refill(arena, 1)
	waited += 60.0 + 2.0 * 60.0 / hz
	_check(absf(waited - expected) <= 2.0, label + " refill time", [waited, expected])
	_check(is_instance_valid(alive) and arena.fighters[0] == alive, label + " survivor is the same fighter")
	_check(alive.health == 63 and alive.chi == 3, label + " survivor keeps health and Chi", [alive.health, alive.chi])
	var fresh: Object = arena.fighters[1]
	_check(not is_instance_valid(body) and fresh.health == 100 and fresh.chi == 1, label + " full health, one orb",
			[fresh.health, fresh.chi])
	var own: Vector3 = arena._spawn_point(1)
	_check(absf(fresh.pelvis.global_position.x - own.x) > .5, label + " returns at another mark", fresh.pelvis.global_position)
	_check(fresh.pelvis.global_position.distance_to(alive.pelvis.global_position) > 1.7, label + " clear of the fight")
	_check(fresh.spawn_shield > 0 and alive.spawn_shield == 0, label + " only the refill is shielded")
	_check(absf(clock - arena.mode.remaining - waited / 60.0) < .06, label + " clock never stops",
			clock - arena.mode.remaining)
	_check(arena.mode.fighters[1] == fresh and arena.camera._fighters[1] == fresh, label + " mode and camera follow")
	for tick in 2 * hz:
		await physics_frame
	_check(fresh.grounded and not fresh.knocked_down and fresh.health == 100, label + " lands and stands")
	arena.free()
	await physics_frame


# Two KOs half a second apart come back half a second apart.
func _staggered() -> void:
	var arena := _arena(4, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	arena.fighters[1].receive_hit(arena.fighters[0], 100, Vector3.UP, false)
	for tick in hz / 2:
		await physics_frame
	arena.fighters[2].receive_hit(arena.fighters[0], 100, Vector3.UP, false)
	await physics_frame
	_check(arena.mode.scores[0] == 2, "both KOs score", arena.mode.scores)
	var at := [-1, -1]
	for tick in 4 * hz:
		await physics_frame
		for k in 2:
			if at[k] < 0 and arena.fighters[k + 1].health > 0:
				at[k] = tick
	_check(at[0] > 0 and absi(at[1] - at[0] - hz / 2) <= 2, "independent timers", at)
	arena.free()
	await physics_frame


# A captive's KO frees the hands that held it. The refill is a fresh body.
func _held() -> void:
	var arena := _arena(2, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	var a: Object = arena.fighters[0]
	var b: Object = arena.fighters[1]
	var shift: Vector3 = a.pelvis.global_position + Vector3(.62 * a.facing, 0, 0) - b.pelvis.global_position
	for part: RigidBody3D in b._parts:
		part.global_position += shift
	a.press(&"grab", Vector2(a.facing, 0), false)
	for tick in hz:
		await physics_frame
		if is_instance_valid(a.carrying):
			break
	_check(a.carrying == b, "fixture grab latched")
	b.health = 0
	_check(await _wait_refill(arena, 1) > 0, "captive refilled")
	for tick in hz / 2:
		await physics_frame
	_check(not is_instance_valid(a.carrying) and a.health == 100, "hands are free")
	a.press(&"jump")
	var top: float = a.pelvis.global_position.y
	for tick in hz / 2:
		await physics_frame
		top = maxf(top, a.pelvis.global_position.y)
	_check(top > 2.0, "holder can act again", top)
	arena.free()
	await physics_frame


func _shift(fighter: Object, x: float) -> void:
	var by := Vector3(x - fighter.pelvis.global_position.x, 0, 0)
	for part: RigidBody3D in fighter._parts:
		part.global_position += by


# Everyone stands on their own mark: no refill on top of a survivor.
func _crowded() -> void:
	var arena := _arena(4, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	arena.fighters[1].receive_hit(arena.fighters[0], 100, Vector3(3, 4, 0), false)
	_check(await _wait_refill(arena, 1) > 0, "crowded refilled")
	var at: Vector3 = arena.fighters[1].pelvis.global_position
	for i in [0, 2, 3]:
		_check(at.distance_to(arena.fighters[i].pelvis.global_position) > 1.7, "crowded refill clear of seat %d" % i, at)
	arena.free()
	await physics_frame


# Every mark is taken, the beaten fighter's own as well: take the roomiest.
func _all_marks_taken() -> void:
	var arena := _arena(4, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	var own: Vector3 = arena._spawn_point(1)
	arena.fighters[1].receive_hit(arena.fighters[0], 100, Vector3.UP, false)
	_shift(arena.fighters[2], own.x + .3)
	for tick in 5 * hz:
		if arena._respawn_ticks[1] == 1:
			break
		await physics_frame
	var best := 0.0
	for k in 4:
		best = maxf(best, arena._room_at(arena._spawn_point(k), 1))
	var picked: float = arena._room_at(arena._open_mark(1), 1)
	_check(picked >= minf(best, arena.CLEAR_ROOM) - .01, "refill takes a clear or the roomiest mark", [picked, best])
	arena.free()
	await physics_frame


# Both beaten on the same tick: each returns facing the middle of the stage.
func _double_ko() -> void:
	var arena := _arena(2, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	arena.fighters[0].health = 0
	arena.fighters[1].health = 0
	_check(await _wait_refill(arena, 0) > 0 and await _wait_refill(arena, 1) > 0, "double KO refilled")
	var middle: float = (arena._spawn_point(0).x + arena._spawn_point(1).x) * .5
	var first: Object = arena.fighters[0]
	_check(signf(middle - first.pelvis.global_position.x) == first.facing, "double KO faces the stage",
			[first.pelvis.global_position.x, middle, first.facing])
	arena.free()
	await physics_frame


# Survivors bunched together, refill far away: the lens widens, never cuts.
func _camera() -> void:
	var arena := _arena(4, "Deathmatch")
	for tick in hz / 2:
		await physics_frame
	var x: float = arena.fighters[0].pelvis.global_position.x
	# To the left: the deck ends just right of mark 1.
	_shift(arena.fighters[2], x - .9)
	_shift(arena.fighters[3], x - 1.8)
	arena.fighters[1].receive_hit(arena.fighters[0], 100, Vector3.UP, false)
	_check(await _wait_refill(arena, 1) > 0, "camera fixture refilled")
	for i in [0, 2, 3]:
		_check(arena.fighters[i].health > 0 and arena.fighters[i].pelvis.global_position.y > 0, "camera survivor %d on the stage" % i)
	var last: Vector3 = arena.camera.global_position
	var step := 0.0
	var from := last
	for tick in 2 * hz:
		await physics_frame
		var at: Vector3 = arena.camera.global_position
		step = maxf(step, at.distance_to(last) * hz / 60.0)
		last = at
	print("[RESPAWN] lens travel %.2f m, fastest %.3f m per 60 Hz tick" % [last.distance_to(from), step])
	_check(step < .45, "lens never cuts across a refill", step)
	arena.free()
	await physics_frame


# A duel and a full match on every stage: the shot is already open when the
# fighter returns (B 79.8 s, M 106.8-108.3 s), so nobody appears off screen.
func _in_picture(stage: String, count: int) -> void:
	var label := "%s %dP" % [stage, count]
	var arena: Node3D = MATCH.instantiate()
	if stage != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.player_count = count
	arena.mode_name = "Deathmatch"
	arena.bot_seats.assign([])
	root.add_child(arena)
	for tick in hz:
		await physics_frame
	arena.fighters[1].receive_hit(arena.fighters[0], 100, Vector3(3, 4, 0), false)
	_check(await _wait_refill(arena, 1) > 0, label + " refilled")
	var screen := root.get_visible_rect()
	var last: Vector3 = arena.camera.global_position
	var step := 0.0
	var lost := 0
	for tick in 2 * hz:
		for part: String in ["Pelvis", "Head"]:
			var body: Node3D = arena.fighters[1].pelvis if part == "Pelvis" else arena.fighters[1].bodies.Head
			if not screen.has_point(arena.camera.unproject_position(body.global_position)):
				lost += 1
		await physics_frame
		var at: Vector3 = arena.camera.global_position
		step = maxf(step, at.distance_to(last) * hz / 60.0)
		last = at
	_check(lost == 0, label + " refill in the picture from the first tick", lost)
	_check(step < .45, label + " lens never jumps on a refill", step)
	arena.free()
	await physics_frame


# The announced mark is final. "run": the survivor runs onto it during the last
# second. "clash": two fighters fall together while the same mark is the best for
# both. Each lands on its own announced mark, in the picture, without a lens jump.
func _announced(stage: String, kind: String) -> void:
	var label := "%s %s" % [stage, kind]
	var count := 2 if kind == "run" else 4
	var arena: Node3D = MATCH.instantiate()
	if stage != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.player_count = count
	arena.mode_name = "Deathmatch"
	arena.bot_seats.assign([])
	root.add_child(arena)
	for tick in hz:
		await physics_frame
	var beaten: Array = [1]
	if kind == "clash":
		beaten = _clash(arena)
		_check(beaten.size() == 2, label + " fixture found")
		if beaten.size() != 2:
			arena.free()
			await physics_frame
			return
		for tick in hz / 2:
			await physics_frame
	var standing: Array = range(count).filter(func(k: int) -> bool: return k not in beaten)
	for i: int in beaten:
		arena.fighters[i].receive_hit(arena.fighters[standing[0]], 100, Vector3.UP, false)
	var marks := {}
	var landed := {}
	var last: Vector3 = arena.camera.global_position
	var step := 0.0
	var lost := 0
	var crowded := false
	for tick in 5 * hz:
		if kind == "run" and marks.has(1) and not landed.has(1):
			var runner: Object = arena.fighters[0]
			var way: float = marks[1].x - runner.pelvis.global_position.x
			runner.set_move(signf(way) if absf(way) > .5 else 0.0, true)
		await physics_frame
		for i: int in arena._respawn_marks:
			if marks.has(i):
				_check(marks[i] == arena._respawn_marks[i], label + " mark never changes")
			marks[i] = arena._respawn_marks[i]
		for i: int in beaten:
			var fighter: Object = arena.fighters[i]
			if tick < hz or fighter.health <= 0:
				continue
			if not landed.has(i):
				landed[i] = tick
				_check(absf(fighter.pelvis.global_position.x - marks[i].x) < .3, label + " seat %d lands on its mark" % i,
						[fighter.pelvis.global_position, marks[i]])
				crowded = crowded or arena._room_at(marks[i], i) < arena.CLEAR_ROOM
			if not root.get_visible_rect().has_point(arena.camera.unproject_position(fighter.pelvis.global_position)):
				lost += 1
		var at: Vector3 = arena.camera.global_position
		if tick >= 2 * hz - 2:
			step = maxf(step, at.distance_to(last))
		last = at
	_check(landed.size() == beaten.size(), label + " refilled", landed)
	if marks.size() == 2:
		_check(marks[beaten[0]] != marks[beaten[1]], label + " two different marks", marks)
	if kind == "run" and stage == "glade":
		_check(crowded, label + " the runner reaches the mark")
	# A survivor far from the mark can meet the Lion or Windmill hazards instead.
	for i in count:
		if i in beaten or crowded:
			_check(arena.fighters[i].health == 100 and not arena.fighters[i].knocked_down, label + " seat %d not hurt by the landing" % i,
					[arena.fighters[i].health, arena.fighters[i].pelvis.global_position])
	# The limit of camera_stress_test: 36 m/s.
	_check(step <= 36.0 / hz, label + " lens never jumps", step)
	_check(lost == 0, label + " refill in the picture", lost)
	arena.free()
	await physics_frame


# Stand two survivors together where the other two seats would share a mark.
func _clash(arena: Node3D) -> Array:
	for a in 4:
		for b in range(a + 1, 4):
			var standing: Array = range(4).filter(func(k: int) -> bool: return k != a and k != b)
			for s in 4:
				var spot: Vector3 = arena._spawn_point(s) + Vector3.UP * .87
				var pick := []
				for i in [a, b]:
					var best := -1
					for k in 4:
						if k != i and (best < 0 or arena._spawn_point(k).distance_to(spot) > arena._spawn_point(best).distance_to(spot)):
							best = k
					pick.append(best)
				if pick[0] == pick[1]:
					for n in 2:
						var to := spot + Vector3(n * (-1.0 if spot.x > 0 else 1.0), 0, 0)
						var body: Object = arena.fighters[standing[n]]
						var by: Vector3 = to - body.pelvis.global_position
						for part: RigidBody3D in body._parts:
							part.global_position += by
					return [a, b]
	return []


# Time runs out while the leader is beaten, once by a hit, once by a ring-out,
# and once as the waiting partner of a winning team.
func _dead_winner(teams: bool, ring_out: bool) -> void:
	var label := "winner teams=%s ring_out=%s" % [teams, ring_out]
	var arena: Node3D = MATCH.instantiate()
	arena.player_count = 4 if teams else 2
	arena.team = teams
	arena.bot_seats.assign([])
	root.add_child(arena)
	for tick in hz / 2:
		await physics_frame
	arena.mode.scores[0] = 5
	var leader: Object = arena.fighters[0]
	if ring_out:
		for part: RigidBody3D in leader._parts:
			part.global_position += Vector3(40, -8, 0)
	else:
		leader.receive_hit(arena.fighters[1], 100, Vector3.UP, false)
	await physics_frame
	await physics_frame
	_check(leader.health == 0, label + " fixture")
	arena.mode.remaining = .2
	for tick in 2 * hz:
		await physics_frame
		if not is_instance_valid(arena) or arena._rays:
			break
	_check(arena.mode.winner == 1, label + " result", arena.mode.winner)
	_check(arena.mode.winners.size() == (2 if teams else 1), label + " winners", arena.mode.winners)
	for tick in hz:
		await physics_frame
	for player: int in arena.mode.winners:
		var winner: Object = arena.fighters[player - 1]
		_check(winner.health > 0 and winner.pelvis.global_position.y > -1.0 and winner.action == &"victory",
				label + " stands and celebrates", [player, winner.health, winner.pelvis.global_position, winner.action])
	_check(arena.camera.global_position.z < 25, label + " close shot", arena.camera.global_position)
	arena.free()
	await physics_frame


func _run() -> void:
	# Godot consumes --fixed-fps, so read the rate back from the frame time and
	# set the Jolt tick rate to match.
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		_check(false, "run with --fixed-fps 60 or 120", hz)
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await _personal(2, "Deathmatch", 180)
	await _personal(4, "Deathmatch", 180)
	await _personal(2, "Dodgeball", 84)
	await _staggered()
	await _held()
	await _crowded()
	await _all_marks_taken()
	await _double_ko()
	await _camera()
	for stage: String in ["glade", "windmill", "lion_temple", "ninja_hideout", "village", "city_park", "staring_forest", "whale_restaurant"]:
		for count: int in [2, 4]:
			await _in_picture(stage, count)
		await _announced(stage, "run")
		await _announced(stage, "clash")
	await _dead_winner(false, false)
	await _dead_winner(false, true)
	await _dead_winner(true, false)
	if failures == 0:
		print("[RESPAWN] PASS %d Hz" % hz)
	quit(1 if failures else 0)
