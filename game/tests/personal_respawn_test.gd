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


func _run() -> void:
	# --fixed-fps sets the frame cadence only, so set the Jolt tick rate too.
	var arg := OS.get_cmdline_args().find("--fixed-fps")
	if arg >= 0:
		hz = int(OS.get_cmdline_args()[arg + 1])
	Engine.physics_ticks_per_second = hz
	await _personal(2, "Deathmatch", 180)
	await _personal(4, "Deathmatch", 180)
	await _personal(2, "Dodgeball", 84)
	await _staggered()
	await _held()
	if failures == 0:
		print("[RESPAWN] PASS %d Hz" % hz)
	quit(1 if failures else 0)
