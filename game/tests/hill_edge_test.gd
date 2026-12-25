extends SceneTree
## The King of the Hill edge against 4FBm7_KmQbI 1207-1209 s: one colour turn
## takes 52 frames at 60 fps, white for most of it and green for about 11
## frames, the same whoever holds the hill.

const HILL := preload("res://scenes/modes/hill_zone.tscn")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, value: Variant = "") -> void:
	if not ok:
		failures += 1
		printerr("[HILL_EDGE] FAIL %d Hz %s %s" % [Engine.physics_ticks_per_second, what, value])


func _run() -> void:
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		var steps := roundi(52.0 / 60 * rate)
		var turns := []
		for seat in [-1, 0, 1, 2, 3]:
			var zone: Node3D = HILL.instantiate()
			root.add_child(zone)
			zone.set_physics_process(false)
			zone.set_holder(seat)
			var turn := []
			var white := 0
			var green := 0
			for i in steps + 1:
				zone._physics_process(1.0 / rate)
				var color: Color = zone.stripe.material_override.albedo_color
				turn.append(color)
				if i == steps:
					break
				white += int(minf(color.r, minf(color.g, color.b)) > .8)
				green += int(color.g > color.r + .1 and color.g > color.b + .1)
			_check(white > steps * .4, "the edge is mostly white", [seat, white, steps])
			_check(green > 0 and green < steps * .25, "the green is short", [seat, green, steps])
			_check(turn[0].is_equal_approx(turn[steps]) or absf(turn[0].g - turn[steps].g) < .02,
					"the turn repeats after 52 frames", [turn[0], turn[steps]])
			turns.append(turn)
			zone.free()
		for turn: Array in turns:
			_check(turn == turns[0], "no seat colours the edge")
	print("[HILL_EDGE] %s" % ("FAIL" if failures else "PASS"))
	quit(int(failures > 0))
