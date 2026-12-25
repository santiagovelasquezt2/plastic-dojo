## After a carried sweep the captive could turn full circles (fixed Dec 25). Prints its height over the carrier every 5 F60.
extends "res://tests/mo6_grab_throw_test.gd"
func _run() -> void:
	await process_frame
	for rate in [60, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		step = hz / 60
		for order in 2:
			seed(618)
			for side in ([-1, 1] if order == 0 else [1, -1]):
				await _pair(side)
				a.press(&"grab", Vector2(side, 0))
				await _wait(12)
				for i in 190 * step:
					if i == 65 * step: a.set_move(side)
					if i == 90 * step: a.press(&"jump")
					if i == 98 * step: a.set_move(0)
					await physics_frame
				var line := "pre %.2f |" % _clearance()
				a.press(&"kick")
				for i in 90 * step:
					await physics_frame
					if (i + 1) % (5 * step) == 0:
						line += " %d:%.2f/%d%s" % [(i + 1) / step, _clearance(), a._held_swing, "" if b.held_by == a else "X"]
				print("[PROBE] hz=%d order=%d side=%d ax=%.2f %s" % [hz, order, side, a.pelvis.global_position.x, line])
	print("[PROBE] PASS done")
	quit()
