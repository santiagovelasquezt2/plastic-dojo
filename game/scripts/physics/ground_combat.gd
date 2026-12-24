extends RefCounted
## World bearings in degrees, facing right. Upper and lower limb angles
## are measured from the hanging limb. Positive trunk rotation leans back.
## Times are 60 Hz capture ticks. The fighter mirrors and limits the hinges.

enum Flight { FREE, POP, LOFT }


## Ease exponent of the prone rise clock (1 = real time).
const PRONE_RISE_EASE := 2.4

static func guard(aim: float, held: bool) -> Array[float]:
	# T 190.91. The lead hand sits a palm above the rear wrist. Keep
	# the bow stance while both shoulders follow the stick over the hat.
	var up := smoothstep(0, 85, aim)
	var low := minf(aim, 0) * .82
	if not held:
		return [-15, -48, -34, 42, 154, -48, -65, 58, 178, 89, -9]
	return [-3, -6, -2, 74 + up * 80 + low, 90 + up * 88 + low,
		-40, -57, 67 + up * 83 + low, 119 + up * 50 + low, 87, -4]


static func punch(t: float, aim: float, cross: bool) -> Array[float]:
	var reach := smoothstep(0, 3 if cross else 5, t)
	var settle := smoothstep(15, 22, t)
	var drive := reach * (1 - settle)
	var pitch := lerpf(5, -30 if cross else -23, drive)
	var upper := lerpf(24, (88 if cross else 109) + aim, drive)
	var lower := lerpf(131, (94 if cross else 98) + aim, drive)
	var back := lerpf(32, -21, drive)
	var wrist := lerpf(121, 70, drive)
	return [pitch * .38, pitch, pitch * .55, upper if cross else back, lower if cross else wrist,
		-12 - 19 * drive, -33 - 10 * drive, back if cross else upper, wrist if cross else lower,
		42 + 32 * drive, -18 + 17 * drive]


static func heavy_punch(t: float, aim: float) -> Array[float]:
	var goals := punch(t, aim, false)
	# T 2672–2682. The far arm passes the withdrawing hand as the
	# back foot steps in. Only the first fist carries the hit window.
	var transfer := smoothstep(15, 21, t)
	var reach := smoothstep(13, 19, t) * (1 - smoothstep(24, 29, t))
	goals[1] += 8 * reach
	goals[3] = lerpf(goals[3], 93, reach)
	goals[4] = lerpf(goals[4], 101, reach)
	goals[5] = lerpf(goals[5], 45, transfer)
	goals[6] = lerpf(goals[6], -51, transfer)
	var withdraw := smoothstep(15, 20, t)
	goals[7] = lerpf(goals[7], -66, withdraw)
	goals[8] = lerpf(goals[8], -18, withdraw)
	goals[9] = lerpf(goals[9], 10, transfer)
	goals[10] = lerpf(goals[10], -14, transfer)
	return goals


static func uppercut(t: float, aim: float) -> Array[float]:
	# Reach through the ribs before straightening the elbow above the brim.
	var lift := smoothstep(2, 8, t)
	var guard_return := smoothstep(10, 20, t)
	var pitch := -31 + 45 * lift - 19 * guard_return
	return [pitch * .38, pitch, -16 + 24 * lift - 9 * guard_return,
		-28 + 52 * guard_return, 13 + 117 * guard_return, -27 + 32 * lift,
		-51 + 35 * lift, 68 + 96 * lift - 122 * guard_return + aim,
		82 + 92 * lift - 48 * guard_return + aim, 90 - 70 * lift + 24 * guard_return, -12]


static func pass_under(t: float) -> Array[float]:
	# T 6630–6686. In the running follow-through the feet lead the
	# shoulders under the instructor. Fold across the belt to stand.
	var tip := smoothstep(7, 24, t)
	var fold := smoothstep(26, 40, t)
	var plant := smoothstep(39, 51, t)
	var pitch := 14 + 69 * tip - 108 * fold + 18 * plant
	var tuck := tip * (1 - fold)
	return [pitch * .58, pitch, pitch - 16 * tuck,
		-18 + 102 * tip - 65 * fold, 20 + 138 * tip - 37 * fold,
		8 + 122 * tip - 192 * fold + 56 * plant, -19 + 67 * tip - 142 * fold + 64 * plant,
		161 - 48 * tip - 76 * fold, 172 - 36 * tip - 17 * fold,
		25 + 120 * tip - 56 * fold - 41 * plant, -12 + 68 * tip + 18 * fold - 83 * plant]


static func intercept(t: float, aim: float, cross: bool) -> Array[float]:
	# T 6709–6726. Bring the lead boot up under the low cross. As the
	# opposite hand takes over, fold that knee back under the belt.
	var goals := punch(t - 6 if cross else t, aim - 27 if cross else aim, cross)
	var through := t if cross else t + 20
	var reach := smoothstep(11, 14, through) * (1 - smoothstep(18, 23, through))
	goals[0] = lerpf(goals[0], 12, reach)
	goals[1] = lerpf(goals[1], 28, reach)
	goals[2] = lerpf(goals[2], 9, reach)
	goals[5] = lerpf(goals[5], -22, reach)
	goals[6] = lerpf(goals[6], -55, reach)
	goals[9] = lerpf(goals[9], 134, reach)
	goals[10] = lerpf(goals[10], 130, reach)
	return goals


static func kick(t: float, aim: float, rear: bool) -> Array[float]:
	# T 112.36. The shoe passes horizontal first. Keep the hand behind
	# the hip through the hold, then draw in the knee before standing.
	var drive := smoothstep(0, 3, t)
	var rise := smoothstep(3, 7, t)
	var retract := smoothstep(12, 18, t)
	var pitch := (42 * drive + rise) * (1 - retract)
	var thigh := lerpf(64 + 37 * drive + 11 * rise + aim, 52, retract)
	var shin := lerpf(-38 + 128 * drive + 19 * rise + aim, -32, retract)
	var pivot := 51 - 36 * retract
	var sole := -48 + 18 * retract
	return [pitch * .38, pitch, pitch * .21, -28 + 52 * retract, -19 + 145 * retract,
		thigh if rear else pivot, shin if rear else sole, 98 - 63 * retract, 117 + 9 * retract,
		pivot if rear else thigh, sole if rear else shin]


static func flinch(t: float) -> Array[float]:
	# A high contact snaps the head after the shoulders, without taking
	# either knee out of the stance or driving the hands through the body.
	var recoil := smoothstep(0, 3, t) * (1 - smoothstep(8, 19, t))
	var nod := smoothstep(1, 5, t) * (1 - smoothstep(9, 18, t))
	return [6 * recoil, 22 * recoil, 32 * nod, 19 - 13 * recoil, 118 - 18 * recoil,
		5, -25, 43 - 14 * recoil, 124 - 16 * recoil, 35, -8]


static func flight(t: float, loft: bool) -> Array[float]:
	# Fold around the centre of mass. The short pop rolls crown first.
	# The long arc opens the hips before the support probe reaches a deck.
	var fold := smoothstep(0, 13, t)
	var roll := smoothstep(6, 46, t)
	var pitch := -152 * roll
	if loft:
		pitch = 67 * smoothstep(2, 27, t) * (1 - smoothstep(31, 61, t))
	var curl := fold * (1 - smoothstep(28, 52, t)) if loft else fold
	var hip := pitch + 14 * curl
	return [hip, pitch, pitch - 19 * curl, pitch + 22, pitch + 101,
		hip + 18 + 32 * curl, hip - 18 - 16 * curl, pitch + 47, pitch + 132,
		hip + 35 + 41 * curl, hip - 6 - 14 * curl]


static func rise(t: float, prone: bool, turned := false) -> Array[float]:
	# Absolute angles. In S the hips lift fast in a quadruped push-up through
	# a split-foot crouch, then unfold into the grounded forward lunge/run.
	if prone:
		if turned:
			var stride := smoothstep(23, 29, t)
			var pitch := lerpf(-4.0, -13.0, stride)
			return [pitch * .45, pitch, pitch * .35,
				lerpf(6.0, -24.0, stride), lerpf(104.0, 28.0, stride),
				lerpf(-6.0, -22.0, stride), lerpf(-42.0, -56.0, stride),
				lerpf(36.0, 68.0, stride), lerpf(126.0, 114.0, stride),
				lerpf(22.0, 44.0, stride), lerpf(-18.0, -6.0, stride)]
		# Reference (sD5j8GSyq4k 9269-9283, getup_prone/study.md) lies flat until the
		# right shoe loads, then snaps the trunk 85 -> 9 deg in ~12 ticks, then spends
		# the rest of the clip in the stride. Front-load the push-up/crouch with an
		# ease-out clock that rejoins real time at t=23, where the turned stride starts.
		var tw := 23.0 * (1.0 - pow(1.0 - clampf(t / 23.0, 0.0, 1.0), PRONE_RISE_EASE)) if t < 23.0 else t
		# Trunk and arms ride the fast clock; hips/shins keep the real clock so the
		# split-foot tuck still reads at t10.
		var push_up := smoothstep(1, 10, t)
		var crouch := smoothstep(8, 21, t)
		var tuck := smoothstep(7, 19, t)
		var t_push := smoothstep(1, 10, tw)
		var t_crouch := smoothstep(8, 21, tw)
		var pitch := -88.0 + 25.0 * t_push + 59.0 * t_crouch + 12.0 * t_push * (1.0 - t_crouch)
		var head := pitch + 24.0 * (1.0 - t_crouch)
		var rear_u := lerpf(24.0, 6.0, t_crouch) - 10.0 * t_push * (1.0 - t_crouch)
		var rear_l := lerpf(6.0, 104.0, t_crouch) + 22.0 * t_push * (1.0 - t_crouch)
		var lead_u := lerpf(58.0, 36.0, t_crouch) + 2.0 * t_push * (1.0 - t_crouch)
		var lead_l := lerpf(32.0, 126.0, t_crouch) + 14.0 * t_push * (1.0 - t_crouch)
		var rear_hip := -32.0 + 112.0 * push_up - 58.0 * crouch
		var rear_shin := rear_hip - lerpf(96.0, 42.0, crouch)
		var lead_hip := -56.0 + 48.0 * tuck + 14.0 * crouch
		var lead_shin := lead_hip - lerpf(90.0, 38.0, crouch)
		return [pitch * .72, pitch, head, rear_u, rear_l,
			rear_hip, rear_shin, lead_u, lead_l, lead_hip, lead_shin]
	# T 63.92. Keep elbows open as hips lift to crest near t=12-13, turn over
	# near-vertical staggered feet, and carry forward lean ~7 ticks after crest.
	if turned:
		var lean_in := smoothstep(13, 21, t) * (1.0 - smoothstep(22, 28, t))
		var guard_settle := smoothstep(13, 22, t)
		var pitch := -2.0 - 15.0 * lean_in
		var head := pitch * .45 + 3.0 * (1.0 - guard_settle)
		return [pitch * .5, pitch, head,
			lerpf(12.0, -4.0, guard_settle), lerpf(118.0, 124.0, guard_settle),
			lerpf(-8.0, -4.0, guard_settle), lerpf(-28.0, -20.0, guard_settle),
			lerpf(36.0, 32.0, guard_settle), lerpf(132.0, 134.0, guard_settle),
			lerpf(16.0, 18.0, guard_settle), lerpf(-10.0, -4.0, guard_settle)]
	var roll := smoothstep(1, 10, t)
	var plant := smoothstep(2, 10, t)
	var pitch := 82.0 - 80.0 * roll
	# T 13990-14040 (keyposes): one knee stays curled ~100-109 deg through
	# tick ~14 (hip barely opens, -98 -> -89) while the other foot plants, then
	# it unfolds (87 @16, 54 @20, 46 @23). Hold the lead leg tucked, then open it.
	var unfold := smoothstep(12, 23, t)
	var lead_hip := lerpf(lerpf(128.0, 96.0, smoothstep(0, 12, t)), 16.0, unfold)
	var lead_knee := lerpf(104.0, 26.0, unfold)
	return [pitch * .72, pitch, pitch - 18.0 * (1.0 - roll),
		72.0 - 60.0 * plant, 138.0 - 20.0 * plant,
		106.0 - 114.0 * plant, 20.0 - 48.0 * plant,
		100.0 - 64.0 * plant, 156.0 - 24.0 * plant,
		lead_hip, lead_hip - lead_knee]
