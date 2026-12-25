extends SceneTree
## KO, wait, respawn and re-converge framing in 2P and 4P, and replays of a
## reference KO, a reference respawn and a reference jump.
## Evidence: docs/fp1224/cod27/09_camera_respawn_math.md.

const Framing := preload("res://scripts/camera/respawn_framing_math.gd")
const H := 1.70
const APERTURE := 0.630598  # 2 tan(17.5 deg), the 35 degree match lens.
const ASPECT := 16.0 / 9.0
const NEAREST := 5.6 * H
const FARTHEST := 14.3 * H

# Match script, in seconds. Deathmatch returns a fighter 3.0 s after the KO.
const KO := 1.0
const RUN := 2.9
const RUN_END := 3.3
const RESPAWN := 4.0
const GATHER := 5.2
const GATHERED := 7.0
const END := 12.0

# The fastest reference reframes on record, per second: 0q06WJR4-4k 215.8 s (zoom
# in ln, and height) and rACwTMDssIE 65.76 s (width).
const REFERENCE_ZOOM := 2.97
const REFERENCE_WIDTH := 0.87
const REFERENCE_HEIGHT := 1.60

# Reference KO, 4FBm7_KmQbI 457.533-457.950 s (60 fps). The body and the camera come
# from research/motion/camera_slowmo_timing, in its metres (a fighter is 1.4 m
# high). Columns: tick after the KO, KO'd body x and y, camera x and y.
const KO_REPLAY := [
	[0, 0.10, 0.20, 1.11, -0.21],
	[1, -0.01, 0.22, 1.10, -0.17],
	[2, -0.13, 0.25, 1.09, -0.15],
	[3, -0.26, 0.28, 1.07, -0.12],
	[4, -0.37, 0.29, 1.05, -0.10],
	[6, -0.62, 0.30, 0.99, -0.06],
	[9, -0.94, 0.29, 0.90, -0.04],
	[13, -1.42, 0.23, 0.72, -0.05],
	[17, -1.84, 0.11, 0.52, -0.14],
	[21, -2.19, -0.05, 0.30, -0.28],
	[24, -2.47, -0.16, 0.12, -0.42],
	[28, -2.53, -0.04, -0.11, -0.64],
]
# P1 in the same metres, measured at ticks 10 and 15: (1.70, -0.39), (1.39, -0.80).
const KO_P1 := Vector2(1.545, -0.595)
const KO_P1_SPEED := Vector2(-3.7, -4.9)
const KO_P1_FALL := Vector2(0, -16.5)  # The match gravity, 20 m/s2.

# Reference jump, rACwTMDssIE 214.25-215.12 s, from
# research/motion/camera_tracking_smoothing in its metres. Columns: tick (60 Hz,
# takeoff at 10), belt height, camera height, camera distance.
const JUMP_REPLAY := [
	[10, 0.97, 1.06, 9.60],
	[12, 1.49, 1.07, 9.61],
	[14, 2.00, 1.11, 9.71],
	[17, 2.70, 1.22, 10.02],
	[20, 3.32, 1.38, 10.48],
	[24, 3.94, 1.63, 11.24],
	[28, 4.26, 1.88, 12.03],
	[32, 4.43, 2.10, 12.73],
	[36, 4.48, 2.27, 13.33],
	[40, 4.49, 2.40, 13.84],
	[44, 4.40, 2.49, 14.22],
	[48, 4.22, 2.53, 14.42],
	[52, 3.95, 2.51, 14.53],
	[56, 3.57, 2.45, 14.45],
	[58, 3.34, 2.40, 14.33],
	[60, 3.12, 2.34, 14.17],
	[62, 2.86, 2.27, 13.99],
]

# Reference 4P respawn, cOZJkHw1MEw 107.0-109.3 s. Pixels of a 640x360 picture in
# the frame of 107.7 s, x right and y down. Columns: video frame (30 fps), then
# the player markers P1, P2, P3, P4, then the camera centre and distance ratio.
# P2 is dead until frame 22: its marker is on the body, bottom left.
const REPLAY := [
	[0, -210, 71, -187, 87, 128, 17, 1, 83, -45.9, -1.9, 0.986],
	[3, -192, 71, -188, 88, 127, 19, -14, 83, -41.9, -1.3, 0.99],
	[6, -175, 71, -188, 88, 127, 26, -24, 83, -35.5, -0.8, 0.994],
	[9, -159, 72, -188, 88, 128, 34, -26, 84, -27.6, -0.3, 0.998],
	[12, -144, 72, -188, 88, 128, 35, -26, 83, -19.3, 0.2, 1.001],
	[15, -130, 72, -188, 89, 129, 35, -25, 84, -11.3, 0.2, 1.002],
	[18, -125, 74, -187, 88, 128, 35, -23, 84, -4.6, 0.0, 1.0],
	[21, -116, 75, -188, 89, 127, 34, -24, 84, 0.0, 0.0, 1.0],
	[24, -111, 75, -108, -129, 125, 34, -23, 84, 1.3, 4.3, 0.981],
	[27, -110, 75, -108, -130, 125, 34, -23, 83, 3.7, 2.3, 0.979],
	[30, -99, 76, -107, -126, 125, 34, -24, 82, 6.1, 2.3, 0.976],
	[33, -91, 76, -107, -117, 125, 33, -25, 82, 7.5, 4.1, 0.966],
	[36, -86, 77, -107, -102, 125, 34, -25, 82, 8.3, 7.7, 0.948],
	[39, -80, 77, -107, -83, 125, 47, -25, 82, 8.6, 13.5, 0.918],
	[42, -72, 77, -108, -67, 125, 69, -26, 82, 8.7, 21.2, 0.877],
	[45, -70, 77, -107, -63, 124, 85, -27, 81, 9.1, 29.1, 0.84],
	[48, -70, 79, -106, -62, 124, 87, -27, 82, 9.9, 34.4, 0.818],
	[51, -65, 79, -104, -61, 123, 87, -27, 83, 10.3, 35.4, 0.802],
	[54, -60, 79, -102, -63, 117, 87, -27, 82, 9.6, 34.8, 0.793],
	[57, -57, 80, -98, -65, 110, 86, -27, 82, 8.4, 33.6, 0.789],
	[60, -57, 82, -92, -66, 102, 85, -27, 82, 7.1, 33.4, 0.789],
	[63, -45, 81, -88, -66, 94, 86, -27, 82, 5.9, 33.3, 0.787],
	[66, -47, 76, -85, -65, 85, 86, -27, 82, 3.9, 33.0, 0.784],
	[69, -54, 76, -83, -66, 73, 86, -25, 81, 1.2, 32.5, 0.782],
]
const REPLAY_RESPAWN := 22.0
const REPLAY_PLACE := Vector2(-108, -129)
const FIGURE_PX := 38.0  # A standing fighter in that picture, +-3 px.
const MARKER_ABOVE_BELT := 0.63 * H


## One scripted match. `victim` is KO'd, waits, returns at `place`, stands
## there, then everyone walks to `finish`. The body moves with `body_speed`
## from `body_delay` seconds after the KO.
class Match:
	var start: PackedVector2Array
	var finish: PackedVector2Array
	var victim: int
	var place: Vector2
	var fill: float
	var place_known := true
	var body_speed := Vector2.ZERO
	var body_delay := 0.0
	var has_ko := true
	var returns := true

	func with(changes: Dictionary) -> Match:
		var other := Match.new()
		for key: String in ["start", "finish", "victim", "place", "fill"]:
			other.set(key, get(key))
		for key: String in changes:
			other.set(key, changes[key])
		return other

	func down(t: float) -> PackedFloat32Array:
		var seats := PackedFloat32Array()
		for seat in start.size():
			var dead := seat == victim and has_ko and t >= KO and not (returns and t >= RESPAWN)
			seats.append(t - KO if dead else -1.0)
		return seats

	func belts(t: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		var gathered := smoothstep(GATHER, GATHERED, t)
		for seat in start.size():
			var from := start[seat]
			if seat != victim:
				from.x += smoothstep(RUN, RUN_END, t)  # Survivors keep playing.
			elif has_ko and t >= KO:
				from = place if returns and t >= RESPAWN else from + body_speed * maxf(0.0, t - KO - body_delay)
			points.append(from.lerp(finish[seat], gathered) if returns else from)
		return points

	func places() -> PackedVector2Array:
		var points := PackedVector2Array()
		for seat in start.size():
			# A live seat must never use its place, so give it a wrong one.
			points.append(Vector2(99, 99) if seat != victim else (place if place_known else Vector2.INF))
		return points


var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[RESPAWN_FRAMING] FAIL %d Hz %s%s" % [hz, label, "" if detail == null else " (%s)" % str(detail)])


func _run() -> void:
	await process_frame
	hz = 120 if roundi(1.0 / root.get_process_delta_time()) == 120 else 60

	var duel := Match.new()
	duel.start = [Vector2(-4.5, 0.9), Vector2(5.0, 0.9)]
	duel.finish = [Vector2(-0.6, 0.9), Vector2(1.0, 0.9)]
	duel.victim = 1
	duel.place = Vector2(3.4, 3.9)
	duel.fill = Framing.DUEL_FILL
	_ko_to_reconverge("2P", duel)

	var brawl := Match.new()
	brawl.start = [Vector2(-5.0, 0.9), Vector2(-1.5, 3.4), Vector2(2.0, 0.9), Vector2(4.5, 0.9)]
	brawl.finish = [Vector2(-1.6, 0.9), Vector2(-0.5, 0.9), Vector2(0.6, 0.9), Vector2(1.7, 0.9)]
	brawl.victim = 2
	brawl.place = Vector2(-3.0, 7.0)
	brawl.fill = Framing.BRAWL_FILL
	_ko_to_reconverge("4P", brawl)

	_everyone_down()
	_jump()
	var ko := _retail_ko()
	var respawn := _retail_respawn()
	var jump := _retail_jump()
	if failures == 0:
		print("[RESPAWN_FRAMING] PASS %d Hz %d checks, %s, %s, %s" % [hz, checks, ko, respawn, jump])
	quit(1 if failures > 0 else 0)


## The shot at each tick boundary. A tick uses the match state at its start, so
## an event has the same time at each rate.
func _play(game: Match, rate: int) -> Array[Vector3]:
	var shot := _goal(game, 0.0, Vector3.ZERO)
	var shots: Array[Vector3] = [shot]
	for tick in roundi(END * rate):
		shot = Framing.follow(shot, _goal(game, float(tick) / rate, shot), 1.0 / rate)
		shots.append(shot)
	return shots


func _goal(game: Match, t: float, shot: Vector3) -> Vector3:
	return Framing.frame(Framing.targets(game.belts(t), game.down(t), game.places()), shot,
			APERTURE, ASPECT, game.fill, NEAREST, FARTHEST)


func _ko_to_reconverge(mode: String, game: Match) -> void:
	var known := _play(game, hz)
	var unknown_game := game.with({"place_known": false})
	var unknown := _play(unknown_game, hz)

	# KO: nothing changes at once. The body keeps its point for 0.87 s or more
	# (4FBm7_KmQbI 457.533-458.400 s), and the shot follows a body that flies.
	var clean := _play(game.with({"has_ko": false}), hz)
	var moved := 0.0
	for tick in roundi((KO + 0.86) * hz) + 1:
		moved = maxf(moved, known[tick].distance_to(clean[tick]))
	_check(moved == 0.0, mode + " the KO does not move the shot", moved)
	var flying := _play(game.with({"body_speed": Vector2(8, 0)}), hz)
	var chase := flying[roundi((KO + 0.8) * hz)].x - clean[roundi((KO + 0.8) * hz)].x
	_check(chase > 0.3, mode + " the shot follows the KO'd body", chase)

	# Then the place of return takes the point: 0.85-1.13 s after the KO in
	# 1ueveCIqD-Q, with more than half of the pan done at 36.4 s (KO + 1.3 s).
	# From that time the path of the body has no effect.
	var late := {"body_speed": Vector2(14, -9), "body_delay": 1.13}
	_check(known == _play(game.with(late), hz), mode + " the shot ignores the body after one second")
	late["place_known"] = false
	_check(unknown == _play(game.with(late), hz), mode + " the shot ignores the body when the place is not known")
	var from := clean[0]
	var to := _goal(game, RUN - 0.01, from)
	var pan := known[roundi((KO + 1.36) * hz)]
	_check(Vector2(pan.x - from.x, pan.y - from.y).length() > 0.5 * Vector2(to.x - from.x, to.y - from.y).length(),
			mode + " the shot moves to the place of return", [from, pan, to])

	# The old 1.148 / 0.768 KO pulse is not in reference, and this check must find it.
	_check(_reversals(known, KO, RUN) == 0, mode + " no zoom dip after the KO")
	_check(_reversals(unknown, KO, RUN) == 0, mode + " no zoom dip after the KO, survivors only")
	_check(_reversals(_with_old_pulse(known), KO, RUN) > 0, mode + " the dip check finds the old KO pulse")

	# Wait: the view holds the survivors and the empty place of return.
	# 4RphqKqOZOE 35.0 s: the box holds the place 1.4-1.5 s after the KO.
	var lost := _first_outside(game, known, func(t: float, seat: int) -> bool:
			return seat != game.victim or t < KO or t >= RESPAWN)
	_check(lost.is_empty(), mode + " each live fighter stays in the picture", lost)
	var hidden := 0
	for tick in range(roundi((KO + 1.5) * hz), roundi(RESPAWN * hz) + 1):
		hidden += int(not _inside(known[tick], game.place))
	_check(hidden == 0, mode + " the place of return is in the picture before the respawn", hidden)

	# Respawn: the fighter appears in a view that already holds it.
	# 4RphqKqOZOE 36.2-36.8 s: the zoom stays in 0.993-1.007 over a respawn.
	var respawn := roundi(RESPAWN * hz)
	var waiting := _play(game.with({"returns": false}), hz)
	_check(known[respawn + 1].is_equal_approx(waiting[respawn + 1]), mode + " the respawn does not move the shot")
	var flat := 0.0
	for tick in range(respawn - roundi(0.3 * hz), respawn + roundi(0.3 * hz) + 1):
		flat = maxf(flat, absf(known[tick].z / known[respawn].z - 1.0))
	_check(flat < 0.007, mode + " the zoom is flat over the respawn", flat)

	# When the place is not known, the shot closes on the survivors after the
	# second. It widens after the respawn: at once, in one direction, no jump.
	# 0q06WJR4-4k 215.8 s: 10 % of the change is done after 1/30 s.
	lost = _first_outside(unknown_game, unknown, func(_t: float, seat: int) -> bool: return seat != game.victim)
	_check(lost.is_empty(), mode + " the survivors stay in the picture", lost)
	var before := unknown[respawn]
	var closed := _goal(unknown_game, RESPAWN - 0.01, before)
	_check(before.distance_to(closed) < 0.02 * closed.z, mode + " the wait frames the survivors only", [before, closed])
	var wide := _goal(unknown_game, RESPAWN, before).z
	_check(wide > 1.2 * before.z, mode + " the respawn needs a wider view", [before.z, wide])
	var share := func(tick: int) -> float: return (unknown[tick].z - before.z) / (wide - before.z)
	var early: float = share.call(respawn + hz / 30)
	_check(early > 0.08 and early < 0.13, mode + " the widen starts at once", early)
	_check(_reversals(unknown, RESPAWN, GATHER) == 0, mode + " the widen has one direction")
	var arrived := respawn
	while arrived < roundi(GATHER * hz) and share.call(arrived) < 0.9:
		arrived += 1
	var seconds := float(arrived - respawn) / hz
	_check(seconds > 0.55 and seconds < 0.90, mode + " the widen takes approximately 0.7 s", seconds)

	# No cut in the complete sequence: a cut has the same size at each tick
	# rate, but a movement has half the size at twice the rate.
	var other_rate := 180 - hz
	for run: Array in [["", game, known], [" (place not known)", unknown_game, unknown]]:
		var other := _play(run[1], other_rate)
		var step := _largest_step(run[2])
		var other_step := _largest_step(other)
		var slow := step if hz == 60 else other_step
		var fast := other_step if hz == 60 else step
		for axis in 3:
			_check(fast[axis] < 0.55 * slow[axis], "%s no cut on axis %d%s" % [mode, axis, run[0]], [slow, fast])
		var held := _apart(run[2], other, other_rate, RUN)
		_check(held < 0.00001, "%s 60 Hz and 120 Hz are equal while the fighters stand%s" % [mode, run[0]], held)
		var apart := _apart(run[2], other, other_rate, END)
		# A moving goal is sampled 1/240 s apart on average: less than 2 px of 360.
		_check(apart < 0.005, "%s 60 Hz and 120 Hz agree while the fighters move%s" % [mode, run[0]], apart)
	var speed := _largest_step(known) * hz
	_check(speed.x < REFERENCE_WIDTH and speed.y < REFERENCE_HEIGHT and speed.z < REFERENCE_ZOOM,
			mode + " not faster than the fastest reference reframe", speed)

	# Re-converge: the KO leaves no trace. The shot is the one of a match that
	# had no KO, so no survivor and no camera state was reset.
	_check(known[-1].distance_to(clean[-1]) < 0.001, mode + " re-converges to the shot of a match with no KO")
	_check(unknown[-1].distance_to(clean[-1]) < 0.001, mode + " re-converges when the place was not known")
	_check(known[-1].z < 0.95 * known[respawn].z, mode + " the shot closes again when the fighters meet",
			[known[respawn].z, known[-1].z])


func _everyone_down() -> void:
	var shot := Vector3(1, 2, 15)
	var nobody := Framing.targets([Vector2(-3, 0), Vector2(3, 0)], [2.0, 2.0], [Vector2.INF, Vector2.INF])
	_check(nobody.is_empty(), "no target when all are down and no place is known")
	_check(Framing.frame(nobody, shot, APERTURE, ASPECT, 0.8, NEAREST, FARTHEST) == shot, "the shot holds with no target")


## A jump widens the view and gives it back. rACwTMDssIE 214.25-215.12 s:
## the apex is 0.43-0.50 s after takeoff, the widest view 0.20-0.27 s later.
func _jump() -> void:
	const RISE := 0.47
	const HEIGHT := 3.2
	var framed := func(t: float) -> Vector3:
		var lift := maxf(0.0, HEIGHT * (1.0 - pow((t - RISE) / RISE, 2.0)))
		var points := PackedVector2Array([Vector2(-1.5, 0.9), Vector2(1.5, 0.9 + lift)])
		return Framing.frame(points, Vector3.ZERO, APERTURE, ASPECT, Framing.DUEL_FILL, NEAREST, FARTHEST)
	var shot: Vector3 = framed.call(0.0)
	var opening := shot.z
	var widest := opening
	var widest_time := 0.0
	var nearest := opening
	var back := opening
	for tick in roundi(3.0 * hz):
		shot = Framing.follow(shot, framed.call(float(tick) / hz), 1.0 / hz)
		var t := float(tick + 1) / hz
		if shot.z > widest:
			widest = shot.z
			widest_time = t
		nearest = minf(nearest, shot.z)
		if t <= 2.0 * RISE + 1.0:
			back = shot.z
	_check(widest > 1.08 * opening, "a jump widens the view", widest / opening)
	var lag := widest_time - RISE
	_check(lag > 0.15 and lag < 0.30, "the widest view comes after the apex", lag)
	_check(back < 1.01 * opening, "the view is back 1 s after the landing", back / opening)
	_check(nearest > 0.999 * opening, "the return has no overshoot", nearest / opening)


## Drive follow() with a reference jump. The lesson has one player and a larger
## pad, so the pad and the belt weight fit this shot. The gain and the rates do
## not change.
func _retail_jump() -> String:
	var shot := Vector3(0, JUMP_REPLAY[0][2], JUMP_REPLAY[0][3])
	var widest := 0.0
	var widest_tick := 0.0
	var worst_zoom := 0.0
	var worst_lift := 0.0
	for row in JUMP_REPLAY.size() - 1:
		var a: Array = JUMP_REPLAY[row]
		var b: Array = JUMP_REPLAY[row + 1]
		var steps: int = (b[0] - a[0]) * hz / 60
		for step in steps:
			var belt := lerpf(a[1], b[1], float(step) / steps)
			var height := Framing.HEIGHT_GAIN * absf(belt - 1.10) + 5.73
			shot = Framing.follow(shot, Vector3(0, 0.437 * belt + 0.689, height / APERTURE), 1.0 / hz)
			if shot.z > widest:
				widest = shot.z
				widest_tick = lerpf(a[0], b[0], float(step + 1) / steps)
		worst_zoom = maxf(worst_zoom, absf(shot.z / b[3] - 1.0))
		worst_lift = maxf(worst_lift, absf(shot.y - b[2]))
	_check(worst_zoom < 0.025, "reference jump, largest zoom error", worst_zoom)
	_check(worst_lift < 0.08, "reference jump, largest height error in metres", worst_lift)
	_check(absf(widest_tick - 52.0) <= 3.0, "reference jump, tick of the widest view", widest_tick)
	return "reference jump zoom error %.1f %%" % (100.0 * worst_zoom)


## Drive the maths with a reference KO: P1 and the body of the KO'd fighter. The
## control removes the body at the KO and must not fit.
func _retail_ko() -> String:
	var rule := _ko_error(0.0)
	var no_body := _ko_error(10.0)
	_check(rule < 0.08, "reference KO, mean error in fighter heights", rule)
	_check(no_body > 5.0 * rule, "reference does not drop the body at the KO", no_body)
	return "reference KO error %.2f fighters (without the body %.2f)" % [rule, no_body]


func _ko_error(down_at_ko: float) -> float:
	var shot := Vector3(KO_REPLAY[0][3], KO_REPLAY[0][4], 10.0)
	var sum := 0.0
	for row in KO_REPLAY.size() - 1:
		var a: Array = KO_REPLAY[row]
		var b: Array = KO_REPLAY[row + 1]
		var steps: int = (b[0] - a[0]) * hz / 60
		for step in steps:
			var part := float(step) / steps
			var time := lerpf(a[0], b[0], part) / 60.0
			var fall := time - 12.5 / 60.0
			var points := Framing.targets(
					[Vector2(a[1], a[2]).lerp(Vector2(b[1], b[2]), part), KO_P1 + KO_P1_SPEED * fall + 0.5 * KO_P1_FALL * fall * fall],
					[down_at_ko + time, -1.0], [Vector2.INF, Vector2.INF])
			shot = Framing.follow(shot, Framing.frame(points, shot, APERTURE, ASPECT, 0.8, 0.1, 1000.0), 1.0 / hz)
		sum += Vector2(shot.x - b[3], shot.y - b[4]).length_squared()
	return sqrt(sum / (KO_REPLAY.size() - 1)) / 1.4


## Drive the maths with the reference fighters and compare it with the reference
## camera. The two other target rules are controls: they must not fit.
func _retail_respawn() -> String:
	var rule := _replay_error(REPLAY_PLACE)
	var survivors_only := _replay_error(Vector2.INF)
	var with_body := _replay_error(Vector2(-188, 88))
	_check(rule.x < 3.5, "reference respawn, mean error in px of 360", rule.x)
	_check(rule.y < 9.0, "reference respawn, largest error in px of 360", rule.y)
	_check(survivors_only.x > 5.0 * rule.x, "reference does not frame the survivors only", survivors_only.x)
	_check(with_body.x > 5.0 * rule.x, "reference does not frame the dead body", with_body.x)
	return "reference respawn error %.1f px of 360 (survivors only %.0f, dead body %.0f)" % [rule.x, survivors_only.x, with_body.x]


## RMS and largest error in reference pixels, for one idea of P2's dead target.
func _replay_error(dead_target: Vector2) -> Vector2:
	var metres := H / FIGURE_PX
	var to_belt := func(px: Vector2) -> Vector2:
		return Vector2(px.x, -px.y) * metres - Vector2(0, MARKER_ABOVE_BELT) if px.is_finite() else px
	var first: Array = REPLAY[0]
	var shot := Vector3(first[9] * metres, -first[10] * metres, 360.0 * first[11] * metres / APERTURE)
	var places := PackedVector2Array([Vector2.INF, to_belt.call(dead_target), Vector2.INF, Vector2.INF])
	var sum := 0.0
	var largest := 0.0
	for tick in range(1, roundi(69.0 / 30.0 * hz) + 1):
		var frame := (tick - 1) * 30.0 / hz
		var row := int(frame / 3.0)
		var part := frame / 3.0 - row
		var back := frame >= REPLAY_RESPAWN - 0.001
		var belts := PackedVector2Array()
		for seat in 4:
			var a := Vector2(REPLAY[row][1 + 2 * seat], REPLAY[row][2 + 2 * seat])
			var b := Vector2(REPLAY[row + 1][1 + 2 * seat], REPLAY[row + 1][2 + 2 * seat])
			if seat == 1 and row == 7:
				# P2 does not slide from the body to the place of return.
				a = b if back else a
				b = a
			belts.append(to_belt.call(a.lerp(b, part)))
		# The figure height is known to 8 %, so the lens limits stay open.
		# P2 was KO'd 2.3 s before the first picture.
		var down := PackedFloat32Array([-1, -1 if back else 2.3, -1, -1])
		var goal := Framing.frame(Framing.targets(belts, down, places), shot,
				APERTURE, ASPECT, Framing.BRAWL_FILL, 0.1, 1000.0)
		shot = Framing.follow(shot, goal, 1.0 / hz)
		if tick % (hz / 10) == 0:
			var reference: Array = REPLAY[tick / (hz / 10)]
			for error: float in [shot.x / metres - reference[9], -shot.y / metres - reference[10],
					shot.z * APERTURE / metres - 360.0 * reference[11]]:
				sum += error * error
				largest = maxf(largest, absf(error))
	return Vector2(sqrt(sum / (3.0 * (REPLAY.size() - 1))), largest)


func _inside(shot: Vector3, point: Vector2) -> bool:
	var height := shot.z * APERTURE
	return absf(point.x - shot.x) < 0.47 * height * ASPECT and absf(point.y - shot.y) < 0.47 * height


## The first [time, seat] that is out of the picture, or an empty array.
func _first_outside(game: Match, shots: Array[Vector3], counts: Callable) -> Array:
	for tick in shots.size():
		var t := float(tick) / hz
		var belts := game.belts(t)
		for seat in belts.size():
			if counts.call(t, seat) and not _inside(shots[tick], belts[seat]):
				return [t, seat]
	return []


## How many times the zoom changes direction in a period.
func _reversals(shots: Array[Vector3], from: float, to: float) -> int:
	var count := 0
	var direction := 0.0
	for tick in range(roundi(from * hz), roundi(to * hz)):
		var change := log(shots[tick].z / shots[tick - 1].z)
		if absf(change) > 0.00002:
			count += int(direction * change < 0.0)
			direction = signf(change)
	return count


## The KO zoom that arena_camera.gd had: 1.148 in, 0.768 out, back at 1.5 s.
func _with_old_pulse(shots: Array[Vector3]) -> Array[Vector3]:
	var pulsed: Array[Vector3] = []
	for tick in shots.size():
		var age := float(tick) / hz - KO
		var zoom := 1.0
		if age > 0.0 and age < 1.5:
			zoom = lerpf(1.0, 1.148, smoothstep(0.0, 0.2, age))
			zoom = lerpf(zoom, 0.768, smoothstep(0.2, 0.867, age))
			zoom = lerpf(zoom, 1.0, smoothstep(0.867, 1.5, age))
		pulsed.append(Vector3(shots[tick].x, shots[tick].y, shots[tick].z / zoom))
	return pulsed


## Largest change in one tick: part of the width, part of the height, ln zoom.
func _largest_step(shots: Array[Vector3]) -> Vector3:
	var largest := Vector3.ZERO
	for tick in range(1, shots.size()):
		var height := shots[tick - 1].z * APERTURE
		var move := (shots[tick] - shots[tick - 1]).abs()
		largest = largest.max(Vector3(move.x / (height * ASPECT), move.y / height, absf(log(shots[tick].z / shots[tick - 1].z))))
	return largest


## Largest visible difference between two rates at the same time: the pan as a
## part of the picture height, or the zoom as a ratio.
func _apart(shots: Array[Vector3], other: Array[Vector3], other_rate: int, until: float) -> float:
	var apart := 0.0
	for beat in roundi(until * 60) + 1:
		var a := shots[beat * hz / 60]
		var b := other[beat * other_rate / 60]
		var pan := Vector2(a.x - b.x, a.y - b.y).length() / (a.z * APERTURE)
		apart = maxf(apart, maxf(pan, absf(a.z / b.z - 1.0)))
	return apart
