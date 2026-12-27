extends "res://tests/mo6_grab_throw_test.gd"
## A clay pot thrown by button takes a standing fighter off its feet, as in all three clear reference throws
## (rACwTMDssIE 3801, 3904, 4019). The green ring follows 30-36 F60 after the flash there; 25-41 is allowed here.
## It used to leave a grounded target standing with a short recoil.

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] Requires --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	# Gap, aim and whether the pot reaches the knees. The same list at both rates: near the
	# cut a throw used to trip at one rate and give a back-fall at the other.
	# Measured again after the carry pose began to let go of the pot lower: aims that fell just
	# short of the floor before now break on it.
	for throw in [[1.6, 0.0, false], [1.6, -0.3, false], [2.0, -0.4, false], [2.6, 0.0, false], [2.6, -0.2, false],
			[2.0, -0.6, true], [2.6, -0.3, true], [2.6, -0.4, true], [3.6, -0.2, true], [3.6, 0.0, false]]:
		for side: int in [-1, 1]:
			await _throw_at(throw[0], side, Vector2(side, throw[1]), throw[2])
	for down: float in [0.0, -0.4]:
		await _beaten(Vector2(1, down))
	await _broken_guard()
	lab.free()
	print("[POT_KNOCKDOWN] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _arm(gap: float, side: int) -> void:
	seed(618)
	await _pair(side, gap)
	var pot: WeaponProp = (load("res://scenes/props/clay_pot.tscn") as PackedScene).instantiate()
	lab.add_child(pot)
	pot.global_position = a.hand_position()
	_check(pot.pickup(a), "pickup")
	await _wait(40)


## A pot that beats its target knocks it away, wherever it hits.
func _beaten(aim: Vector2) -> void:
	await _arm(2.6, 1)
	b.health = 10
	var from := b.pelvis.global_position.x
	a.press(&"throw", aim)
	await _wait(60)
	_check(b.health == 0 and b.pelvis.global_position.x - from > 1, "beaten target flies away", [aim, b.pelvis.global_position.x - from])


## A pot that breaks a guard staggers, like every other strike.
func _broken_guard() -> void:
	await _arm(2.0, 1)
	b.press(&"guard", Vector2.ZERO, true)
	await _wait(20)
	b._guard_hp = 8
	a.press(&"throw", Vector2.RIGHT)
	var downed := false
	for i in 60 * step:
		await physics_frame
		downed = downed or b.knocked_down
	_check(b.health == 90 and not downed, "broken guard staggers", [b.health, downed])


func _throw_at(gap: float, side: int, aim: Vector2, trips: bool) -> void:
	await _arm(gap, side)
	var clock := [0]
	var ring := [-1]
	b.combat_cue.connect(func(id, _at):
		if id == &"recovery_ring" and ring[0] < 0:
			ring[0] = clock[0])
	a.press(&"throw", aim)
	var hit := -1
	var downed := false
	var tripped := false
	for i in 150 * step:
		clock[0] = i
		await physics_frame
		if hit < 0 and b.health < 100:
			hit = i
			tripped = b._low_tumble
		downed = downed or b.knocked_down
	var where := [gap, side, aim]
	_check(hit >= 0 and b.health == 90, "hit once for 10", [where, b.health])
	_check(downed, "taken off its feet", where)
	_check(tripped == trips, "trips at the knees, falls back above them", where)
	var after := float(ring[0] - hit) / step
	_check(ring[0] >= 0 and after >= 25 and after <= 41, "recovery ring after the hit", [where, after])
	_check(b.grounded and not b.knocked_down, "stands again", where)
	print("[POT_KNOCKDOWN] %s hit=%d ring=+%.1f tier=%d" % [where, hit / step, after, b._hit_state])
