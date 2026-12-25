extends "res://tests/mo6_grab_throw_test.gd"
## Limbs of a fighter knocked down by a clay pot, every 4 F60 from the hit. Measurements only.
## Hand height is along the trunk: 0 at the belt, 1 at the centre of the head. Reference rAC 3801-3829 and
## 4019-4047: no hand passes the chin (about 0.85) and both knees stay bent about 90 degrees.
##   ./play.sh --headless --fixed-fps 60 --script res://tools/pot_fall_trace.gd [-- --verbose]

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	for down: float in [0.0, -0.3]:
		for side: int in [-1, 1]:
			for away in [false, true]:
				await _fall(2.6, side, away, down)
	quit()


func _fall(gap: float, side: int, away: bool, down: float) -> void:
	seed(618)
	await _pair(side, gap)
	if away:
		b.facing = side
		await _wait(30)
	var pot: WeaponProp = (load("res://scenes/props/clay_pot.tscn") as PackedScene).instantiate()
	lab.add_child(pot)
	pot.global_position = a.hand_position()
	pot.pickup(a)
	await _wait(40)
	a.press(&"throw", Vector2(side, down))
	var hit := -1
	var low := false
	var top := -INF
	var straight := 180.0
	var over := 0
	for i in 150 * step:
		await physics_frame
		if hit < 0 and b.health < 100:
			hit = i
			low = b._low_tumble
		if hit < 0 or i > hit + 28 * step:
			continue
		var belt := b.pelvis.global_position
		var axis := b.bodies.Head.global_position - belt
		var hands: Array[float] = []
		var knees: Array[float] = []
		for s: String in ["L", "R"]:
			var fore: Node3D = b.bodies["LowerArm" + s]
			var hand := fore.global_position - fore.global_basis.y * .16
			hands.append((hand - belt).dot(axis) / axis.length_squared())
			knees.append(absf(rad_to_deg(angle_difference(b.bodies["Thigh" + s].rotation.z, b.bodies["Shin" + s].rotation.z))))
		top = maxf(top, maxf(hands[0], hands[1]))
		over += int(maxf(hands[0], hands[1]) > .85)
		if i >= hit + 8 * step:
			straight = minf(straight, minf(knees[0], knees[1]))
		if (i - hit) % (4 * step) == 0 and "--verbose" in OS.get_cmdline_user_args():
			print("  +%d tilt=%.0f hands=%.2f %.2f knees=%.0f %.0f" % [(i - hit) / step,
				rad_to_deg(Vector3.UP.signed_angle_to(axis, Vector3.BACK)) * side, hands[0], hands[1], knees[0], knees[1]] + _arms())
	print("[POT_FALL] %d Hz down=%.1f side=%d away=%s low=%s top hand=%.2f, above chin %d F60, least knee bend from +8 %.0f" % [
		hz, down, side, away, low, top, over / step, straight])


## Upper and lower arm joint angles, in the facing frame, and what the motors ask for.
func _arms() -> String:
	var text := "  arms"
	var goals: Array = b._motion.targets() if b._motion else []
	for i: int in [3, 4, 7, 8]:
		var angle := rad_to_deg(angle_difference(b._parts[b._parents[i]].rotation.z, b._parts[i].rotation.z)) * b.facing
		text += " %.0f" % angle
		if goals:
			var k: int = i if b.facing > 0 else (i + 4 if i < 7 else i - 4)
			text += "/%.0f" % (goals[k] - goals[b.Motion.PARENT[k]])
	return text + " knocked=%s facing=%d" % [b.knocked_down, b.facing]
