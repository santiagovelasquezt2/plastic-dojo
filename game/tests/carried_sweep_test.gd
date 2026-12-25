extends "res://tests/mo6_grab_throw_test.gd"
## After a carried sweep the captive comes back up and stays level over the carrier. It used to turn full
## circles there: a joint stop turned the captive's limbs without a reaction on the rest of the body.
## Six kick timings on both sides, because a single sweep can miss the fault. Before the fix 9 of 12 sweeps
## turned round at 60 Hz and 12 of 12 at 120 Hz. One is allowed: the start of a sweep is chaotic.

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
			for i in 110 * step:
				await physics_frame
				_check(b.held_by == a, "grip kept", [side, late, i])
				var axis: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
				var tilt := Vector3.UP.signed_angle_to(axis, Vector3.BACK)
				if i >= 30 * step:
					turned += angle_difference(last, tilt)
					sagging += int(_clearance() < .24)
				last = tilt
			spun += int(absf(turned) > PI)
			_check(_clearance() > .24, "level at the end", [side, late, _clearance()])
	_check(spun <= 1, "captive turns round", spun)
	# 80 ticks watched in each of 12 sweeps. Before: 121 at 60 Hz, 175 at 120 Hz.
	_check(sagging <= 40 * step, "captive sinks to the carrier's head, in ticks", sagging / step)
	lab.free()
	print("[CARRIED_SWEEP] %s %d Hz spun=%d sagging=%d assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, spun, sagging / step, checks, failures])
	quit(int(failures > 0))
