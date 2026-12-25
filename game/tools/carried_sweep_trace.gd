## One carried sweep, traced. User args: rate side order. Prints the captive's tilt, spin and joints past their stop every 5 F60.
extends "res://tests/mo6_grab_throw_test.gd"
func _run() -> void:
	await process_frame
	var arg := OS.get_cmdline_user_args()
	hz = int(arg[0])
	var side := int(arg[1])
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(618)
	await _pair(side)
	a.press(&"grab", Vector2(side, 0))
	await _wait(12)
	for i in 190 * step:
		if i == 65 * step: a.set_move(side)
		if i == 90 * step: a.press(&"jump")
		if i == 98 * step: a.set_move(0)
		await physics_frame
	a.press(&"kick")
	for i in 100 * step:
		await physics_frame
		if (i + 1) % (5 * step) == 0:
			var axis: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
			var stops := ""
			for k in range(1, b._parts.size()):
				var c: RigidBody3D = b._parts[k]
				var p: RigidBody3D = b._parts[b._parents[k]]
				var bend := p.global_basis.x.signed_angle_to(c.global_basis.x, Vector3.BACK)
				if absf(bend) > c.limit - 0.02: stops += " %s(%d)" % [c.name, rad_to_deg(bend)]
			print("[TRACE] %d/%d t=%d clear=%.2f tilt=%d len=%.2f spin=%.1f diag=%s knocked=%s bend=%d |%s" % [hz, side, (i + 1) / step, _clearance(), rad_to_deg(Vector3.UP.signed_angle_to(axis, Vector3.BACK)) * side, axis.length(), b.pelvis.angular_velocity.z * side, a._diagonal_hold, b.knocked_down, rad_to_deg(a.bodies.Torso.rotation.z) * side, stops])
	print("[TRACE] PASS done")
	quit()
