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
	# T 6576-6614. The jab squares up over a lifted back foot. The cross lunges
	# off a straight back leg with the chin down. The free fist stays at the jaw.
	var reach := smoothstep(0, 3 if cross else 5, t)
	var settle := smoothstep(15, 22, t)
	var drive := reach * (1 - settle)
	var pitch := lerpf(5, -26 if cross else -20, drive)
	var upper := lerpf(24, (93 if cross else 105) + aim, drive)
	var lower := lerpf(131, (100 if cross else 98) + aim, drive)
	var back := lerpf(32, -4, drive)
	var wrist := lerpf(121, 128, drive)
	return [pitch * .38, pitch, pitch * (1.5 if cross else 1.2), upper if cross else back, lower if cross else wrist,
		-12 - (32 if cross else 19) * drive, -33 - 10 * drive, back if cross else upper, wrist if cross else lower,
		42 + (18 if cross else 32) * drive, -18 + (17 if cross else -2) * drive]


static func heavy_punch(t: float, aim: float) -> Array[float]:
	var goals := punch(t, aim, false)
	# T 2656-2664. A wide split with the brim nearly on edge behind the fist.
	var lunge := smoothstep(0, 5, t) * (1 - smoothstep(14, 21, t))
	goals[2] -= 22 * lunge
	goals[5] = lerpf(goals[5], -48, lunge)
	goals[6] = lerpf(goals[6], -42, lunge)
	goals[10] = lerpf(goals[10], -27, lunge)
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
	# T 6545-6564. From a low crouch the fist goes dead vertical while the back
	# leg stays pinned far behind and the front knee rises. The brim tips back.
	var lift := smoothstep(1, 7, t)
	var guard_return := smoothstep(11, 21, t)
	var pitch := -31 + 45 * lift - 19 * guard_return
	return [pitch * .38, pitch, -30 + 72 * lift - 43 * guard_return,
		-28 + 52 * guard_return, 13 + 117 * guard_return, -58 + 10 * lift + 53 * guard_return,
		-62 + 16 * lift + 30 * guard_return, 68 + 114 * lift - 140 * guard_return + aim,
		82 + 103 * lift - 59 * guard_return + aim, 50 + 24 * lift - 30 * guard_return,
		-30 + 24 * lift - 6 * guard_return]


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
	var pitch := (46 * drive + rise) * (1 - retract)
	var thigh := lerpf(64 + 37 * drive + 11 * rise + aim, 52, retract)
	var shin := lerpf(-38 + 128 * drive + 19 * rise + aim, -32, retract)
	var pivot := 51 - 36 * retract
	var sole := -48 + 18 * retract
	return [pitch * .38, pitch, pitch * .45, -28 + 52 * retract, -19 + 145 * retract,
		thigh if rear else pivot, shin if rear else sole, 98 - 63 * retract, 117 + 9 * retract,
		pivot if rear else thigh, sole if rear else shin]


static func flinch(t: float) -> Array[float]:
	# S 6406-6426. The head snaps, the chest follows about two ticks later and
	# folds 30 deg: reference reaches 45, mo6_combat3 holds a standing recoil under 32.
	# The arms trail out wide. Both feet keep the stance.
	var recoil := smoothstep(0, 6, t) * (1 - smoothstep(8, 19, t))
	var nod := smoothstep(0, 2, t) * (1 - smoothstep(4, 16, t))
	return [11 * recoil, 30 * recoil, 50 * nod, 19 - 43 * recoil, 118 + 28 * recoil,
		5, -25, 43 + 42 * recoil, 124 - 40 * recoil, 35 + 22 * recoil, -8]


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


## Pot or crate thrown from both hands. rAC 01:06.6-01:07.1 (3992-4022).
## The trunk leans away over a long back leg and takes the load behind the hip,
## then swings it level past the chest. The front knee drives up and
## peaks five ticks after the release.
## hold: lead upper/lower and rear upper/lower arm while carrying.
## stride: 1 when the rear foot starts under the body and has to step back.
## Grounded reference throws take 10, 12, 13 and 18 ticks from the start of the
## wind-up to the release (C4_spec, T2 T3 Q2 T4). mo6_grab_throw wants the load
## gone within ten, and it leaves the hands one tick after this frame.
const SLING_RELEASE := 9
const SLING_CAST := SLING_RELEASE - 8.0  # the cast below is timed for a release at 8


static func sling(t: float, aim: float, hold: Array[float], stride: float) -> Array[float]:
	# The motors follow about three ticks late, so the draw is aimed early and
	# past the measured pose to peak on time inside the window.
	var draw := smoothstep(-2, 2, t)
	var split := smoothstep(-2, 0, t)  # the legs open first
	var step := stride * smoothstep(-1, 1, t) * (1 - smoothstep(1, 4, t))
	t -= SLING_CAST
	var cast := smoothstep(4, 6.6, t)
	var after := smoothstep(8, 12, t)
	var knee := smoothstep(8, 12, t) * (1 - smoothstep(14, 20, t))
	var settle := smoothstep(18, 30, t)
	var drive := smoothstep(2.2, 5.5, t)
	var rise := smoothstep(10, 13, t)  # rAC 4013-4016: down to five ticks after the release, upright by eight
	var pitch := (48 * draw - 92 * drive) * (1 - rise) + 35 * rise * (1 - smoothstep(15, 21, t))
	# rAC 4008-4022: chin down from the release to +5, level by +8, then a second, weaker nod.
	# The neck trails by about four ticks and wraps the long way if aimed past -120.
	var nod := 26 * draw - 104 * smoothstep(3, 6, t)
	var lift := 160 * smoothstep(9, 12, t) * (1 - smoothstep(15, 19, t))
	var head := nod * (1 - smoothstep(7, 10, t)) + lift - 110 * smoothstep(17, 21, t) * (1 - settle)
	# The elbow stays high behind the load. Past the release the arm drops
	# to a level reach while the other fist comes back to the chest.
	var upper := lerpf(lerpf(hold[0], -98, draw), -186 + aim * .5, cast)
	var lower := lerpf(lerpf(hold[1], -72, draw), -274 + aim * .5, cast)
	if t > 8:
		upper = lerpf(lerpf(174 + aim * .5, 88 + aim, after), 43, settle)
		lower = lerpf(86 + aim * .5, 84 + aim, after) + 40 * settle
	var rear_upper := lerpf(lerpf(hold[2], 101, draw), 76, cast)
	var rear_lower := lerpf(lerpf(hold[3], 194, draw), 112 + aim * .5, cast)
	rear_upper = lerpf(rear_upper, lerpf(-46, -5, settle), after)
	rear_lower = lerpf(rear_lower, lerpf(62, 129, settle), after)
	var thigh := lerpf(34, 150, split) - 98 * smoothstep(4, 8, t) + 72 * knee
	# The rear foot has to clear the floor to get back under the draw.
	# Its knee only bends back, so the shin is never aimed ahead of the thigh.
	var back := 30 * stride * split * (1 - smoothstep(3, 6, t))
	var shin := lerpf(-10, 50, split) - 84 * smoothstep(5, 9, t) - 12 * knee
	return [pitch * .4, pitch, head, rear_upper, rear_lower,
		lerpf(3, -62, split) - back + 52 * settle, lerpf(-30, -56, split) - back - 45 * step + 26 * settle,
		upper, lower, lerpf(thigh, 34, settle), lerpf(shin, -6, settle)]


static func sling_height(t: float) -> float:
	return .77 - .13 * smoothstep(0, 8, t) + .13 * smoothstep(9, 17, t - SLING_CAST)


## A rival thrown from overhead. qD 10288-10320: back over a split stance,
## then the whole trunk drives through the release at frame 20.
static func heave(t: float, down: float) -> Array[float]:
	var draw := smoothstep(0, 7, t)
	var cast := smoothstep(8, 17, t)  # the trunk trails its motor by about two ticks
	var guard := smoothstep(22, 29, t)
	var settle := smoothstep(28, 38, t)
	# The rear foot has to leave the floor to get back under two bodies.
	var step := smoothstep(-1, 2, t) * (1 - smoothstep(5, 9, t))
	var pitch := (30 * draw - 68 * cast) * (1 - guard)
	var upper := lerpf(129 + 15 * draw, 112 - 68 * down, cast)
	var lower := lerpf(170 + 22 * draw, 124 - 78 * down, cast)
	var rear_upper := lerpf(136 + 15 * draw, 121 - 75 * down, cast)
	var rear_lower := lerpf(194 + 9 * draw, 140 - 90 * down, cast)
	return [pitch - clampf(pitch * .6, -37, 37), pitch, pitch * .55,
		lerpf(rear_upper, 89 - 82 * settle, guard), lerpf(rear_lower, 188 - 55 * settle, guard),
		lerpf(-45 * smoothstep(1, 6, t), 0, guard), lerpf(-32 - 13 * cast - 62 * step, -26, guard),
		lerpf(upper, 74 - 34 * settle, guard), lerpf(lower, 169 - 33 * settle, guard),
		lerpf(23 + 24 * draw - 28 * cast, 33, guard), lerpf(-6 + 34 * draw - 70 * cast, -6, guard)]
