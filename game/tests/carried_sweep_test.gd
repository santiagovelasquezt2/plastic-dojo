extends "res://tests/mo6_grab_throw_test.gd"
## After a carried sweep the captive comes back up and stays level over the carrier. It used to turn full
## circles there: a joint stop turned the captive's limbs without a reaction on the rest of the body.
## Six kick timings on both sides, because a single sweep can miss the fault. Before the fix 9 of 12 sweeps
## turned round at 60 Hz and 12 of 12 at 120 Hz.
## Reference bYC 14221-14227: 12 ticks after ground contact the captive's head is level with the carrier's.

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] Requires --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	var spun := 0
	var sagging := 0
	var rise := 0.0
	var early := 0.0
	for late in 6:
		for side in [-1, 1]:
			seed(618)
			await _pair(side)
			a.press(&"grab", Vector2(side, 0))
			await _wait(110 + late * 7)
			_check(a.carrying == b, "carried", [side, late])
			a.press(&"kick")
			var turned := 0.0
			var last := 0.0
			var hit := -1
			for i in 110 * step:
				await physics_frame
				_check(b.held_by == a, "grip kept", [side, late, i])
				if hit < 0 and a._swing_hit:
					hit = i
				if hit >= 0 and i == hit + 8 * step:
					early += (b.bodies.Head.global_position.y - a.bodies.Head.global_position.y) / 12
				if hit >= 0 and i == hit + 12 * step:
					rise += (b.bodies.Head.global_position.y - a.bodies.Head.global_position.y) / 12
				var axis: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
				var tilt := Vector3.UP.signed_angle_to(axis, Vector3.BACK)
				if i >= 30 * step:
					turned += angle_difference(last, tilt)
					sagging += int(_clearance() < .24)
				last = tilt
			_check(hit >= 0, "reaches the ground", [side, late])
			spun += int(absf(turned) > PI)
			_check(_clearance() > .24, "level at the end", [side, late, _clearance()])
	_check(spun == 0, "captive turns round", spun)
	# 80 ticks watched in each of 12 sweeps. Before: 121 at 60 Hz, 175 at 120 Hz.
	_check(sagging <= 5 * step, "captive sinks to the carrier's head, in ticks", sagging / step)
	# Mean of 12 sweeps. Before: about 0.45 m below at both rates.
	# At 8 ticks it is .3 m below there. It used to lie on the floor until then, .9 m below.
	_check(absf(early + .3) <= .25, "off the floor 8 ticks after contact", early)
	_check(absf(rise) <= .25, "head level with the carrier's 12 ticks after contact", rise)
	for mode in ["neutral", "walking", "forward", "again"]:
		await _settles(mode)
	lab.free()
	print("[CARRIED_SWEEP] %s %d Hz spun=%d sagging=%d rise=%.2f/%.2f assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, spun, sagging / step, early, rise, checks, failures])
	quit(int(failures > 0))


## The brace of the sweep fades about 50 ticks after the kick. A captive that then hung limp turned full circles
## at 60 Hz: in 24 of 28 neutral holds, 8 of 28 with a walking carrier. Watched for 200 ticks.
func _settles(mode: String) -> void:
	var spun := 0
	var sunk := 0
	var restless := 0
	for late in 5:
		for side in [-1, 1]:
			seed(618)
			await _pair(side)
			a.press(&"grab", Vector2.ZERO if mode == "neutral" else Vector2(side, 0))
			await _wait(80 + late * 6)
			if mode == "walking":
				a.set_move(side)
			await _wait(2)
			if mode == "again":
				a.press(&"kick")
				await _wait(60)
			_check(a.carrying == b, "carried", [mode, side, late])
			a.press(&"kick")
			var turned := 0.0
			var last := INF
			var fastest := 0.0
			for i in 200 * step:
				await physics_frame
				var axis: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
				var tilt := Vector3.UP.signed_angle_to(axis, Vector3.BACK)
				if is_finite(last):
					turned += angle_difference(last, tilt)
				last = tilt
				if i >= 28 * step:
					sunk += int(_clearance() < 0)
				if i >= 170 * step:
					fastest = maxf(fastest, absf(b.pelvis.angular_velocity.z))
			_check(b.held_by == a, "grip kept", [mode, side, late])
			spun += int(absf(turned) > 4)
			restless += int(fastest > 5)
	_check(spun == 0, "captive turns round after the sweep", [mode, spun])
	_check(sunk == 0, "captive sinks below the carrier's head, in frames", [mode, sunk])
	_check(restless == 0, "captive still spins 170 ticks after the kick", [mode, restless])
