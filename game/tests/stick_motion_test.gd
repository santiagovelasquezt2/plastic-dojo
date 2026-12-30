extends SceneTree
## A thumb is not a switch. It needs 17 to 100 ms from one edge of the stick to the
## other or back to the centre, it never holds the stick quite level, and the sensor
## is noisy. All of this must feel like the clean input that the moves were made with.
## DualSense in seat 1, Xbox pad in seat 2, in a real match. Times are 60 Hz frames.

const Router := preload("res://scripts/input/pad_router.gd")
const Device := preload("res://scripts/input/pad_device.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MAIN := preload("res://scenes/main.tscn")
const PADS := ["DualSense Wireless Controller", "Xbox Series X Controller"]
const RUN := Fighter.RUN
const WAY := 1 # Both run to the right, where both have room.
const RUN_UP := 24
# Times of a thumb from edge to edge, or from the edge to the centre.
const FLICKS := [0, 17, 33, 50, 67, 83, 100]
const RELEASES := [0, 17, 33, 50, 67]

var pads: Router
var hz := 60
var checks := 0
var failures := 0
var main: Node
var arena: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[STICK] FAIL %d Hz %s got %s" % [hz, label, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.deadzone = 0
	await _worn_sticks()
	for id in 2:
		pads.simulate_connect(id, PADS[id], "guid%d" % id)
		pads.join(id, id)
	_check(pads.seat_kinds.slice(0, 2) == [&"playstation", &"xbox"], "one PS5 pad and one Xbox pad", pads.seat_kinds)
	main = MAIN.instantiate()
	root.add_child(main)
	main.player_count = 2
	main.bot_seats.clear()
	main._start_match("Glade", "Deathmatch", false, 600, 0, false)
	arena = main.get_node("GladeMatch")
	arena._pickups = arena.Pickups.new(1) # No loose equipment in the way.
	arena._pickups._ticks = 1 << 40
	await _start()
	await _stop()
	await _reverse()
	await _short_dash()
	await _tap()
	await _double_flick()
	await _slow_flick()
	await _turn_on_a_landing()
	await _turn_with_full_hands()
	await _struck_runner()
	await _planted_moves()
	await _run_threshold()
	await _aim_from_a_run()
	await _same_gaits()
	await _keys()
	await _focus()
	main.free()
	for id in 2:
		_neutral(id)
		pads.leave(id)
		pads.simulate_disconnect(id)
	print("[STICK] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _stick(id: int, v: Vector2) -> void:
	pads.simulate_motion(id, JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(id, JOY_AXIS_LEFT_Y, -v.y)


func _neutral(id: int) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if Input.get_joy_axis(id, axis) != 0:
			pads.simulate_motion(id, axis, 0)


func _fresh(run_up := 0) -> void:
	for id in 2:
		_neutral(id)
	arena._spawn_pair()
	for i in 20 * hz / 60:
		await physics_frame
	if run_up:
		for id in 2:
			_stick(id, Vector2(WAY, 0))
		for i in run_up * hz / 60:
			await physics_frame


## Move both sticks along a path of [milliseconds, x] and note what the bodies do.
func _play(path: Array, frames: int) -> Array:
	var rows := [[], []]
	var from := [0.0, 0.0]
	for id in 2:
		from[id] = arena.fighters[id].pelvis.global_position.x
	for i in frames * hz / 60:
		var now := i * 1000.0 / hz
		var x: float = path[-1][1]
		for k in range(1, path.size()):
			if now < path[k][0]:
				x = lerpf(path[k - 1][1], path[k][1], inverse_lerp(path[k - 1][0], path[k][0], now))
				break
		for id in 2:
			_stick(id, Vector2(WAY * x, 0))
		await physics_frame
		for id in 2:
			var f: Fighter = arena.fighters[id]
			rows[id].append({t = (i + 1) * 60.0 / hz, v = f._velocity().x * WAY, facing = f.facing * WAY, turning = f._turning,
					x = (f.pelvis.global_position.x - from[id]) * WAY})
	return rows


static func _first(rows: Array, test: Callable) -> float:
	for row in rows:
		if test.call(row):
			return row.t
	return INF


func _start() -> void:
	for ms in [0, 17, 33, 50, 100]:
		await _fresh()
		var rows := await _play([[0, 0.0], [ms, 1.0]], 24)
		for id in 2:
			var fast := _first(rows[id], func(r): return r.v >= .9 * RUN)
			_check(fast <= 11 + ms * .06, "%s start in %d ms: 90%% of the speed" % [PADS[id], ms], fast)


## Letting go of the stick in a run. The way through the walk zone started the slow
## glide of a walk's end: 1.14 m instead of 0.40.
func _stop() -> void:
	for ms in RELEASES:
		await _fresh(RUN_UP)
		var rows := await _play([[0, 1.0], [ms, 0.0]], 30)
		for id in 2:
			var label := "%s release in %d ms: " % [PADS[id], ms]
			var way: float = rows[id].map(func(r): return r.x).max()
			var still := _first(rows[id], func(r): return absf(r.v) < .15)
			_check(way < .62, label + "way to the stop", way)
			_check(still <= 17, label + "time to the stop", still)


## The turn out of a run, rACwTMDssIE 7349-7376: the shoe catches, he slides, then he
## drives off. Belt trace 7340-7373 at H 180: at rest 6 frames after the catch, half
## speed 8.3 frames later and 90 % 11.5. Through the centre of the stick the runner lost
## this turn and flipped in 2 to 5 frames. A clean flip got it, but 7 frames late.
func _reverse() -> void:
	var clean := []
	for ms in FLICKS:
		await _fresh(RUN_UP)
		var rows := await _play([[0, 1.0], [ms, -1.0]], 38)
		for id in 2:
			var label := "%s flick in %d ms: " % [PADS[id], ms]
			var rest := _first(rows[id], func(r): return r.v <= 0)
			var times := [rest, _first(rows[id], func(r): return r.facing < 0),
					_first(rows[id], func(r): return r.v <= -.5 * RUN), _first(rows[id], func(r): return r.v <= -.9 * RUN)]
			_check(rows[id].any(func(r): return r.turning), label + "plays the turn")
			if ms == 0:
				clean.append(times)
				_check(rest >= 5 and rest <= 8, label + "comes to rest", rest)
			for k in 4:
				_check(absf(times[k] - clean[id][k]) <= 2, label + "%s like the clean flip" % ["rest", "facing", "half speed", "90 %"][k],
						[times, clean[id]])
			_check(absf(times[2] - rest - 8.3) <= 2 and absf(times[3] - rest - 11.5) <= 2.5, label + "drives off on target", times)
			var low: float = rows[id].filter(func(r): return r.t > times[3]).map(func(r): return -r.v).min()
			_check(low > .82 * RUN, label + "no hole in the speed after the turn", low)
			var over: float = rows[id].map(func(r): return r.x).max()
			_check(over < .55, label + "overrun", over)


## A step to one side and back again. There is little speed to brake: the turn of a
## runner pulled him 1 m the wrong way at 5 m/s. The more speed, the longer the turn.
func _short_dash() -> void:
	for ms in [0, 33]:
		var last := [0.0, 0.0]
		for run_up in [2, 4, 7, 12]:
			await _fresh(run_up)
			var before := [arena.fighters[0]._velocity().x * WAY, arena.fighters[1]._velocity().x * WAY]
			var rows := await _play([[0, 1.0], [ms, -1.0]], 30)
			for id in 2:
				var label := "%s %d frames of run, flick in %d ms: " % [PADS[id], run_up, ms]
				var fast := _first(rows[id], func(r): return r.v <= -.9 * RUN)
				var top: float = rows[id].map(func(r): return r.v).max()
				var over: float = rows[id].map(func(r): return r.x).max()
				_check(fast <= {2: 14, 4: 17, 7: 21, 12: 21}[run_up], label + "90% of the speed", fast)
				_check(fast >= last[id] - 1, label + "no sooner than after a shorter run", [fast, last[id]])
				_check(top <= before[id] + (.6 if ms == 0 else 1.3), label + "no pull the wrong way", [before[id], top])
				_check(over < .5, label + "overrun", over)
				last[id] = fast


## A tap to the other side turns a runner round, however short it is, and the next blow
## goes there. He used to turn only if the stick stayed there for 19 frames.
func _tap() -> void:
	for tap in [2, 4, 8]:
		for button in [JOY_BUTTON_INVALID, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER]:
			await _fresh(RUN_UP)
			await _play([[0, -1.0]], tap)
			for id in 2:
				_neutral(id)
				if button != JOY_BUTTON_INVALID:
					pads.simulate_button(id, button, true)
			for i in 2 if button != JOY_BUTTON_INVALID else 6 * hz / 60:
				await physics_frame
			for id in 2:
				var f: Fighter = arena.fighters[id]
				var label := "%s tap of %d frames, button %d: " % [PADS[id], tap, button]
				_check(f.facing == -WAY, label + "side", f.facing)
				_check((f.action != &"") == (button != JOY_BUTTON_INVALID), label + "move", f.action)
				if button != JOY_BUTTON_INVALID:
					pads.simulate_button(id, button, false)


## The stick goes back to the first side before the turn is over. The turn has to
## obey: it used to play to its end and ignored the stick for up to 0.95 s. After
## 333 ms he runs the other way already, so that is a second whole turn.
func _double_flick() -> void:
	for ms in [0, 33]:
		for back in [83, 167, 250, 333]:
			await _fresh(RUN_UP)
			var rows := await _play([[0, 1.0], [ms, -1.0], [back, -1.0], [back + ms, 1.0]], 45)
			var there: float = (back + ms) * .06
			for id in 2:
				var sides := 0
				for i in range(1, rows[id].size()):
					sides += int(rows[id][i].facing != rows[id][i - 1].facing)
				_check(sides <= 2, "%s flick in %d ms and back after %d ms: no flutter" % [PADS[id], ms, back], sides)
				if back < 150: # He has not turned round yet.
					_check(sides == 0, "%s flick in %d ms and back after %d ms: keeps his side" % [PADS[id], ms, back], sides)
				var fast := _first(rows[id], func(r): return r.t > there and r.facing > 0 and r.v >= .55 * RUN)
				_check(fast - there <= (17 if back == 333 else 13), "%s flick in %d ms and back after %d ms: runs on" % [PADS[id], ms, back], fast - there)


## A stick that rests in the centre for a moment is a stop and a new start.
func _slow_flick() -> void:
	await _fresh(RUN_UP)
	var rows := await _play([[0, 1.0], [33, 0.0], [300, 0.0], [333, -1.0]], 45)
	for id in 2:
		_check(not rows[id].any(func(r): return r.turning), PADS[id] + " stop, then the other way: no turn")
		var fast := _first(rows[id], func(r): return r.v <= -.9 * RUN)
		_check(fast <= 20 + 13, PADS[id] + " stop, then the other way: 90% of the speed", fast)


func _place(f: Fighter, x: float) -> void:
	var shift := x - f.pelvis.global_position.x
	for part in f._parts:
		part.global_position.x += shift


## How fast the belt goes to the new side while he still looks to the old one. The end of a
## turn drives off with up to 1.8 m/s before he comes round. A run is 6.8.
static func _backwards(rows: Array) -> float:
	return rows.filter(func(r): return r.facing > 0).reduce(func(most, r): return maxf(most, -r.v), 0.0)


## The other side a few frames after a jump lands. The steps of the landing held the turn
## up: he ran backwards at 6 m/s for up to 20 frames.
func _turn_on_a_landing() -> void:
	var id := 0
	for ms in [0, 33, 67]:
		for after in [0, 2, 6, 10, 14]:
			id = 1 - id
			var label := "%s flick in %d ms, %d frames after a landing: " % [PADS[id], ms, after]
			await _fresh()
			var f: Fighter = arena.fighters[id]
			_place(f, -6.0)
			_place(arena.fighters[1 - id], 5.3)
			_stick(id, Vector2(WAY, 0))
			for i in 16 * hz / 60:
				await physics_frame
			pads.simulate_button(id, JOY_BUTTON_A, true)
			await _until(func(): return not f.grounded, 10)
			pads.simulate_button(id, JOY_BUTTON_A, false)
			_check(await _until(func(): return f.grounded, 80), label + "he lands")
			for i in after * hz / 60:
				await physics_frame
			var rows: Array = (await _play([[0, 1.0], [ms, -1.0]], 30))[id]
			_check(_backwards(rows) < 2.5, label + "does not run backwards", _backwards(rows))
			var fast := _first(rows, func(r): return r.v <= -.9 * RUN)
			_check(fast <= 21, label + "90% of the speed", fast)


func _until(test: Callable, frames: int) -> bool:
	for i in frames * hz / 60:
		await physics_frame
		if test.call():
			return true
	return false


## A pot in the hands or a weapon that swings has a pose of its own. The legs still turn
## like those of a runner, and the belt goes with them.
func _turn_with_full_hands() -> void:
	for kind in ["clay_pot", "crate", "nunchaku", "staff"]:
		for ms in [0, 67]:
			await _fresh()
			var props := []
			for f: Fighter in arena.fighters:
				var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
				arena.add_child(prop)
				prop.global_position = f.pelvis.global_position
				_check(prop.pickup(f), kind + " in the hands")
				props.append(prop)
			for i in 30 * hz / 60:
				await physics_frame
			for id in 2:
				_stick(id, Vector2(WAY, 0))
				if kind in ["nunchaku", "staff"]:
					pads.simulate_motion(id, JOY_AXIS_RIGHT_X, WAY)
			for i in RUN_UP * hz / 60:
				await physics_frame
			var rows := await _play([[0, 1.0], [ms, -1.0]], 30)
			for id in 2:
				var label := "%s %s, flick in %d ms: " % [PADS[id], kind, ms]
				_check(rows[id].any(func(r): return r.turning), label + "plays the turn")
				_check(_backwards(rows[id]) < 2.5, label + "does not run backwards", _backwards(rows[id]))
				if kind != "staff": # Its full swing steps back and forth.
					var fast := _first(rows[id], func(r): return r.v <= -.9 * RUN)
					_check(fast <= 22, label + "90% of the speed", fast)
				pads.simulate_motion(id, JOY_AXIS_RIGHT_X, 0)
			for prop in props:
				if is_instance_valid(prop):
					prop.drop()
					prop.free()


## A blow ends a run. He gets up where he was struck and starts anew: a runner's turn from
## a standstill took 28 frames, and he looked the wrong way all the time.
func _struck_runner() -> void:
	for id in 2:
		for side in [1, -1]:
			for hurt in [6, 10]:
				await _fresh()
				var f: Fighter = arena.fighters[id]
				var other: Fighter = arena.fighters[1 - id]
				_place(f, -3.0)
				_stick(id, Vector2(WAY, 0))
				for i in 14 * hz / 60:
					await physics_frame
				_place(other, f.pelvis.global_position.x - 1.0 * side)
				f.receive_hit(other, hurt, Vector3(3 * side, 0, 0))
				_place(other, 5.3 if side > 0 else -6.0)
				var label := "%s run, %d damage from %s: " % [PADS[id], hurt, "behind" if side > 0 else "the front"]
				_check(f.in_hitstun() and await _until(func(): return not f.in_hitstun(), 60), label + "comes free")
				var faces := INF
				var turned := false
				for i in 14 * hz / 60:
					turned = turned or f._turning
					if faces == INF and f.facing == WAY:
						faces = i * 60.0 / hz
					await physics_frame
				_check(faces <= 2 and not turned, label + "goes the way of the stick at once", [faces, turned])
				_check(f._velocity().x * WAY > .85 * RUN, label + "runs again", f._velocity().x)


## L3 and R3 + L1 with the stick held, to aim the ball. He used to glide over the floor
## at the speed of a run with both feet together.
func _planted_moves() -> void:
	for chord in [[JOY_BUTTON_LEFT_STICK], [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_LEFT_SHOULDER]]:
		for run_up in [0, 14]:
			await _fresh(run_up)
			for id in 2:
				arena.fighters[id].chi = 3
				_stick(id, Vector2(WAY, 0))
				for button in chord:
					pads.simulate_button(id, button, true)
			for i in 2:
				await physics_frame
			var move := &"taunt" if chord.size() == 1 else &"lightning_ball"
			var from: Array = arena.fighters.map(func(f): return f.pelvis.global_position.x)
			for i in 40 * hz / 60:
				await physics_frame
			for id in 2:
				var f: Fighter = arena.fighters[id]
				var label := "%s %s with the stick held after %d frames of run: " % [PADS[id], move, run_up]
				_check(f.action == move, label + "runs", f.action)
				var way: float = (f.pelvis.global_position.x - from[id]) * WAY
				_check(way < (.65 if run_up else .3), label + "stays on his spot", way)
				for button in chord:
					pads.simulate_button(id, button, false)


func _hold(ticks: int, stick: Callable) -> Array:
	var gaits := [[], []]
	for i in ticks:
		for id in 2:
			var v: Vector2 = stick.call(i)
			_stick(id, Vector2(v.x * WAY, v.y))
		await physics_frame
		for id in 2:
			gaits[id].append(arena.fighters[id]._run)
	return gaits


## One threshold for start and stop let the noise of the sensor pick the gait.
func _run_threshold() -> void:
	await _fresh(12)
	var gaits := await _hold(18 * hz / 60, func(i: int): return Vector2(.85 + (.01 if i % 2 else -.01), 0))
	for id in 2:
		_check(false not in gaits[id], PADS[id] + " run at the threshold with noise", gaits[id].count(false))
	await _fresh()
	gaits = await _hold(18 * hz / 60, func(i: int): return Vector2(.80 + (.01 if i % 2 else -.01), 0))
	for id in 2:
		_check(true not in gaits[id], PADS[id] + " a walk stays a walk below the start of a run", gaits[id].count(true))
	await _fresh(12)
	gaits = await _hold(6 * hz / 60, func(_i: int): return Vector2(.68, 0))
	for id in 2:
		_check(gaits[id].count(true) == 0, PADS[id] + " eased off to .68 he walks", gaits[id].count(true))
	# The other side needs a full push again.
	await _fresh(12)
	gaits = await _hold(4 * hz / 60, func(_i: int): return Vector2(-.80, 0))
	for id in 2:
		_check(gaits[id].count(true) == 0, PADS[id] + " no run left over for the other side", gaits[id].count(true))


## Full tilt goes round a circle: 45 degrees up is x .71. The run ended at 32 degrees,
## a rising attack begins at 33.
func _aim_from_a_run() -> void:
	for degrees in [35, 45, 55]:
		await _fresh(14)
		var v := Vector2.from_angle(deg_to_rad(degrees))
		var gaits := await _hold(8 * hz / 60, func(_i: int): return v)
		for id in 2:
			var f: Fighter = arena.fighters[id]
			var label := "%s run with full tilt %d degrees up" % [PADS[id], degrees]
			_check(false not in gaits[id], label, gaits[id].count(false))
			_check(f._velocity().x * WAY > .9 * v.x * RUN, label + " speed", f._velocity().x)
			_check(pads.get_aim(id).y > Router.Actions.THRESHOLDS.y, label + " aims a rising attack", pads.get_aim(id))
	await _fresh(14)
	var gaits := await _hold(4 * hz / 60, func(_i: int): return Vector2.from_angle(deg_to_rad(62)))
	for id in 2:
		_check(gaits[id].count(true) == 0, PADS[id] + " 62 degrees up is no longer a run", gaits[id].count(true))


## Both pads at the same physical tilt: the same gait. Their dead zones differ
## (.22 and .18), so each border may move by .03 of the stick's travel and no more.
func _same_gaits() -> void:
	var borders := [[], []]
	for id in 2:
		await _fresh()
		var was := &"idle"
		for step in range(0, 101) + range(99, -1, -1):
			var tilt: float = step / 100.0
			for other in 2:
				_stick(other, Vector2(tilt * WAY, 0) if other == id else Vector2.ZERO)
			await physics_frame
			var f: Fighter = arena.fighters[id]
			var gait := &"idle" if is_zero_approx(f._axis) else (&"run" if f._run else &"walk")
			if gait != was:
				borders[id].append([was, gait, tilt])
				was = gait
	_check(borders[0].size() == 4 and borders[1].size() == 4, "idle, walk, run, walk, idle", borders)
	for k in mini(borders[0].size(), borders[1].size()):
		_check(borders[0][k].slice(0, 2) == borders[1][k].slice(0, 2) and absf(borders[0][k][2] - borders[1][k][2]) <= .035,
				"the same border on both pads", [borders[0][k], borders[1][k]])


## A key has no tilt. Without the run key the runner walks at once.
func _keys() -> void:
	await _fresh()
	for key in [KEY_D, KEY_SHIFT]:
		_key(key, true)
	for i in 10 * hz / 60:
		await physics_frame
	var f: Fighter = arena.fighters[0]
	_check(f._run, "Shift runs")
	_key(KEY_SHIFT, false)
	await physics_frame
	await physics_frame
	_check(not f._run and f._axis == 1, "without Shift he walks", [f._run, f._axis])
	_key(KEY_D, false)
	await physics_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The Mac takes the focus away for a moment, for example with a notice. A stick at
## the rim sends no news afterwards.
func _focus() -> void:
	await _fresh(12)
	for id in 2:
		pads.simulate_button(id, JOY_BUTTON_B, true)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for id in 2:
		_check(pads.get_move(id) == Vector2.ZERO and not pads.is_pressed(id, &"guard"), PADS[id] + " focus lost: nothing held")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	for id in 2:
		_check(pads.get_move(id) == Vector2(WAY, 0) and pads.running(id, WAY), PADS[id] + " focus back: the stick counts again", pads.get_move(id))
		_check(not pads.is_pressed(id, &"guard"), PADS[id] + " focus back: a button needs a new press")
		pads.simulate_button(id, JOY_BUTTON_B, false)
		_neutral(id)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	for id in 2:
		_check(pads.get_move(id) == Vector2.ZERO, PADS[id] + " focus back: a stick that was let go stays still", pads.get_move(id))


## A pad that wakes up with its stick pushed is not obeyed until the thumb lets go.
## A worn stick does not come back to zero: .16 on a DualSense and .12 on an Xbox pad
## are inside their dead zones. That has to be enough.
func _worn_sticks() -> void:
	for id in 2:
		var rest: float = [.16, .12][id]
		pads.simulate_connect(id, PADS[id], "worn%d" % id)
		pads.join(id, id)
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, 1)
		_check(pads.get_move(id) == Vector2.ZERO, PADS[id] + " pushed while it wakes up", pads.get_move(id))
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, .6)
		_check(pads.get_move(id) == Vector2.ZERO, PADS[id] + " still pushed", pads.get_move(id))
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, rest)
		_check(pads.get_move(id) == Vector2.ZERO, PADS[id] + " let go", pads.get_move(id))
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, 1)
		_check(pads.get_move(id) == Vector2.RIGHT, PADS[id] + " with a worn stick is free after the thumb let go", pads.get_move(id))
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, 0)
		pads.leave(id)
		pads.simulate_disconnect(id)
	# Straight to the other side also means that the thumb moved it.
	pads.simulate_connect(0, PADS[0], "worn0")
	pads.join(0, 0)
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1)
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, -1)
	_check(pads.get_move(0) == Vector2.LEFT, "a flick to the other side frees the stick", pads.get_move(0))
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 0)
	pads.leave(0)
	pads.simulate_disconnect(0)
	await process_frame
