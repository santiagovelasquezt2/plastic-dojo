## Carried sweeps measured from ground contact, mean of 12 (6 kick timings, 2 sides).
## tilt: belt-to-head angle, 0 upright, 90 head behind the carrier. dy, dx: captive's head from the carrier's head.
extends "res://tests/mo6_grab_throw_test.gd"
const AT := [-4, -2, 0, 2, 4, 6, 8, 10, 12, 16, 24, 60]
func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	var sums := {}
	var at4 := []
	for t in AT: sums[t] = Vector4.ZERO
	var contact := 0.0
	var spun := 0
	var sag := 0
	var low := -INF
	for late in 6:
		for side in [-1, 1]:
			seed(618)
			await _pair(side)
			a.press(&"grab", Vector2(side, 0))
			await _wait(110 + late * 7)
			a.press(&"kick")
			var rows := []
			var hit := -1
			var turned := 0.0
			var last := 0.0
			var floor_head := INF
			for i in 110 * step:
				await physics_frame
				if hit < 0 and a._swing_hit: hit = i
				var axis: Vector3 = b.bodies.Head.global_position - b.pelvis.global_position
				var tilt := Vector3.UP.signed_angle_to(axis, Vector3.BACK)
				var gap: Vector3 = b.bodies.Head.global_position - a.bodies.Head.global_position
				floor_head = minf(floor_head, b.bodies.Head.global_position.y)
				rows.append(Vector4(rad_to_deg(tilt) * side, gap.y, gap.x * side, b.pelvis.global_position.y - a.pelvis.global_position.y))
				if i >= 30 * step:
					turned += angle_difference(last, tilt)
					sag += int(_clearance() < .24)
				last = tilt
			contact += float(hit) / step / 12
			spun += int(absf(turned) > PI)
			low = maxf(low, floor_head)
			at4.append(snappedf(rows[hit + 4 * step].y, .01))
			for t in AT: sums[t] += rows[maxi(hit + t * step, 0)] / 12
	print("[PHASE] %d Hz contact=%.1f spun=%d sag=%d highest low head=%.2f" % [hz, contact, spun, sag / step, low])
	for t in AT:
		print("[PHASE] %+d tilt=%d dy=%.2f dx=%.2f belt_dy=%.2f" % [t, sums[t].x, sums[t].y, sums[t].z, sums[t].w])
	at4.sort()
	print("[PHASE] dy at +4, all sweeps: ", at4)
	print("[PHASE] PASS done")
	quit()
