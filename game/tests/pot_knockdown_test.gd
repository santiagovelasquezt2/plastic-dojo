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
	for gap: float in [1.6, 2.6, 3.6]:
		for side: int in [-1, 1]:
			for down: float in [0.0, -0.3]:
				await _throw_at(gap, side, Vector2(side, down))
	lab.free()
	print("[POT_KNOCKDOWN] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _throw_at(gap: float, side: int, aim: Vector2) -> void:
	seed(618)
	await _pair(side, gap)
	var pot: WeaponProp = (load("res://scenes/props/clay_pot.tscn") as PackedScene).instantiate()
	lab.add_child(pot)
	pot.global_position = a.hand_position()
	_check(pot.pickup(a), "pickup")
	await _wait(40)
	var clock := [0]
	var ring := [-1]
	b.combat_cue.connect(func(id, _at):
		if id == &"recovery_ring" and ring[0] < 0:
			ring[0] = clock[0])
	a.press(&"throw", aim)
	var hit := -1
	var downed := false
	for i in 150 * step:
		clock[0] = i
		await physics_frame
		if hit < 0 and b.health < 100:
			hit = i
		downed = downed or b.knocked_down
	var where := [gap, side, aim]
	if aim.y < 0 and hit < 0:
		return # A low throw may break on the floor before it arrives.
	_check(hit >= 0 and b.health == 90, "hit once for 10", [where, b.health])
	_check(downed, "taken off its feet", where)
	var after := float(ring[0] - hit) / step
	_check(ring[0] >= 0 and after >= 25 and after <= 41, "recovery ring after the hit", [where, after])
	_check(b.grounded and not b.knocked_down, "stands again", where)
	print("[POT_KNOCKDOWN] %s hit=%d ring=+%.1f tier=%d" % [where, hit / step, after, b._hit_state])
