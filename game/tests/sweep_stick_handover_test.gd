extends "res://tests/stick_grab_test.gd"
## The kick sweep (physics lane) and the stick hold (stick-arms lane) drive the same captive. Each is tested
## alone in carried_sweep_test and stick_grab_test. Here one follows the other on one grip, both sides:
## a stick hold after a sweep must be as steady as a fresh one, and a sweep out of a stick hold must still
## reach the ground and end without turning the captive round. Limits are the ones those two tests use.

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] Requires --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	for side in [1, -1]:
		for d: Vector2 in [Vector2(0, 1), Vector2.RIGHT, Vector2.LEFT]:
			await _hold_after_sweep(side, d)
			for keep in [true, false]:
				await _sweep_out_of_hold(side, d, keep)
	print("[SWEEP_STICK] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	lab.free()
	quit(int(failures > 0))


## Total turn of the held body over the given time, radians.
func _turning(seconds: float) -> float:
	var s := {"turn": 0.0, "last": b.bodies.Head.global_position - b.pelvis.global_position}
	await _go(seconds, func(_i):
		var line: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
		s.turn += Vector2(s.last.x, s.last.y).angle_to(Vector2(line.x, line.y))
		s.last = line
		_check(a.carrying == b and b.held_by == a and _finite(), "grip kept"))
	return s.turn


func _sweep(label: Array) -> void:
	a.press(&"kick")
	var s := {"hit": false}
	await _go(.6, func(_i): s.hit = s.hit or a._swing_hit)
	_check(s.hit, "sweep reaches the ground", label)
	_check(a.carrying == b, "sweep keeps the grip", label)


func _hold_after_sweep(side: int, d: Vector2) -> void:
	await _grab(side)
	await _go(.8)
	await _sweep([side, d])
	rs = d
	await _go(.8)
	var turn := await _turning(1.0)
	var rel := _rel()
	var error := rad_to_deg(angle_difference(d.angle(), rel.angle()))
	_note("hold after sweep side=%d rs=%s error=%.1f radius=%.2f turned=%.1f" % [side, d, error, rel.length(), rad_to_deg(turn)])
	_check(absf(error) <= 20.0, "load bearing follows stick", [side, d, error])
	_check(rel.length() >= .55 and rel.length() <= 1.05, "load radius", [side, d, rel.length()])
	_check(absf(turn) <= deg_to_rad(45), "no somersault at a steady stick", [side, d, rad_to_deg(turn)])


func _sweep_out_of_hold(side: int, d: Vector2, keep: bool) -> void:
	await _grab(side)
	rs = d
	await _go(.8)
	if not keep:
		rs = Vector2.ZERO
	await _sweep([side, d, keep])
	rs = Vector2.ZERO
	await _go(.4)
	var turn := await _turning(1.0)
	_note("sweep out of hold side=%d rs=%s keep=%s turned=%.1f" % [side, d, keep, rad_to_deg(turn)])
	_check(absf(turn) <= PI, "captive turns round", [side, d, keep, rad_to_deg(turn)])
	_check(b.bodies.Head.global_position.y > a.pelvis.global_position.y, "carried overhead again", [side, d, keep])
