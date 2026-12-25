extends SceneTree
## Stick glue: walk/posture split, set_sticks delivery, keyboard right stick and
## Free Pose. Real Pads autoload, real viewport events, real match and solo scenes.
## Run with --fixed-fps 60 and 120. Expected values are derived here from raw
## input, never from the function under test.

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MAIN := preload("res://scenes/main.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const ACROBATICS := 4
# Name, device kind, radial deadzone. Outer radius .95, LS power 1.5, RS 1.05.
const MODELS := [
	["DualSense Wireless Controller", &"playstation", .22],
	["Xbox Series X Controller", &"xbox", .18],
	["USB Gamepad", &"generic", .20],
]
# Keyboard right stick per seat: left, down, up, right.
const SWEEP_KEYS := [[KEY_3, KEY_4, KEY_5, KEY_6], [KEY_7, KEY_8, KEY_9, KEY_0]]
const WALK_KEYS := [[KEY_A, KEY_D, KEY_W, KEY_E], [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_U]]
const EPS := .0001

var pads: Router
var hz := 60
var cases := 0
var last := 0
var failures := 0
var main: Node
var arena: Node
var solo: Node
var held_keys := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String, got: Variant = "") -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[STICKS] FAIL ", reason, "" if str(got) == "" else " got " + str(got))


func _section(label: String) -> void:
	print("[STICKS] %s %d cases" % [label, cases - last])
	last = cases


func _run() -> void:
	# The engine consumes --fixed-fps, so read the rate from the frame step.
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	pads.deadzone = 0
	# "-- --section=NAME" runs one independent part. The default runs them all.
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--section="):
			only = arg.trim_prefix("--section=")
	var parts := {"bindings": _bindings}
	for model in MODELS:
		parts["%s_match" % model[1]] = _pad_match.bind(model)
		parts["%s_king" % model[1]] = _pad_king.bind(model)
		parts["%s_solo" % model[1]] = _pad_solo.bind(model)
	parts["keyboard_match"] = _keyboard_match.bind("Deathmatch")
	parts["keyboard_king"] = _keyboard_match.bind("King of the Hill")
	parts["keyboard_solo"] = _keyboard_solo
	parts["multi_pad"] = _multi_pad
	parts["staff"] = _staff
	parts["staff_hits"] = _staff_hits
	parts["lean_memory"] = _lean_memory
	parts["solo_jump"] = _solo_jump
	_check(only == "" or parts.has(only), "unknown section " + only)
	for part: String in parts:
		if only == "" or only == part:
			await parts[part].call()
	await process_frame
	if failures == 0:
		print("[STICKS] PASS %d cases (%d Hz)" % [cases, hz])
	else:
		printerr("[STICKS] FAIL %d of %d cases (%d Hz)" % [failures, cases, hz])
	quit(int(failures > 0))


# ---------------------------------------------------------------- helpers

func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if down:
		held_keys[key] = true
	else:
		held_keys.erase(key)


func _release_keys() -> void:
	for key in held_keys.keys():
		_key(key, false)


func _stick(id: int, right: bool, v: Vector2) -> void:
	pads.simulate_motion(id, JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(id, JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y, -v.y)


func _trigger(id: int, value: float) -> void:
	pads.simulate_motion(id, JOY_AXIS_TRIGGER_RIGHT, value)


func _neutral(id: int) -> void:
	_stick(id, false, Vector2.ZERO)
	_stick(id, true, Vector2.ZERO)
	_trigger(id, 0.0)


func _curve(radius: float, inner: float, power: float) -> float:
	return pow(clampf((radius - inner) / (.95 - inner), 0.0, 1.0), power)


func _ticks(count := 3) -> void:
	for i in count:
		await physics_frame


func _idle(fighter: Fighter) -> bool:
	return fighter.grounded and fighter.action == &"" and not fighter.in_hitstun() and not fighter.knocked_down


func _settle(label: String) -> void:
	for tick in hz * 6:
		await physics_frame
		var ready := true
		for fighter: Fighter in arena.fighters:
			ready = ready and _idle(fighter)
		if ready:
			return
	_check(false, label + " fighters never settled")


func _fresh(label := "respawn") -> void:
	arena._spawn_pair()
	await _settle(label)


func _start(mode: String, players := 2) -> void:
	main = MAIN.instantiate()
	root.add_child(main)
	main.player_count = players
	main.bot_seats.clear()
	main._start_match("Glade", mode, false, 600, 0, false)
	arena = main.get_node("GladeMatch")
	await _settle(mode + " start")


func _stop() -> void:
	_release_keys()
	main.free()
	main = null
	arena = null
	await process_frame


func _connect(id: int, model: Array, seat: int) -> void:
	pads.simulate_connect(id, model[0], "guid%d" % id)
	_check(pads.join(id, seat) == seat and pads.device_kind(seat) == model[1], "join " + model[0], pads.device_kind(seat))
	# The router quarantines an axis whose first sample after a connect is
	# already full scale. Wait that window out, as a player would.
	await _ticks(maxi(3, hz / 10) + 1)


func _unplug(id: int, seat: int) -> void:
	_neutral(id)
	pads.simulate_disconnect(id)
	pads.leave(seat)


# ---------------------------------------------------------------- bindings

func _bindings() -> void:
	var actions := Router.Actions
	for seat in 2:
		var names := [&"sweep_left", &"sweep_down", &"sweep_up", &"sweep_right"]
		for i in 4:
			var key: Key = SWEEP_KEYS[seat][i]
			_check(actions.KEYS[seat].get(key, &"") == names[i], "binding %s" % OS.get_keycode_string(key))
	_check(actions.KEYS[0].get(KEY_QUOTELEFT, &"") == &"pose_alt", "backquote binding")
	for key: Key in SWEEP_KEYS[0] + SWEEP_KEYS[1] + [KEY_QUOTELEFT]:
		var uses := int(actions.KEYS[0].has(key)) + int(actions.KEYS[1].has(key)) \
				+ int(actions.SOLO_KEYS.has(key)) + int(actions.UI_KEYS.has(key))
		_check(uses == 1, "duplicate binding " + OS.get_keycode_string(key), uses)
	for seat in 2:
		var bound := 0
		for key in actions.KEYS[seat]:
			bound += int(actions.KEYS[1 - seat].has(key))
		_check(bound == 0, "seat key overlap", bound)
	_section("bindings")


# ---------------------------------------------------------------- tilt

# Raw LS x, expected to walk, expected to run. Order exercises the hysteresis.
const TILTS := [[.40, false, false], [.60, true, false], [.45, true, false], [.35, false, false],
	[.45, false, false], [.60, true, false], [.90, true, true]]


func _tilt_sweep(id: int, inner: float, label: String) -> void:
	for side in [1.0, -1.0]:
		if solo:
			await _solo_fresh()
		else:
			await _fresh()
		for step in TILTS:
			var fighter: Fighter = arena.fighters[0]
			var tag := "%s tilt %.2f" % [label, step[0] * side]
			_check(fighter.takes_posture(), tag + " precondition standing")
			_stick(id, false, Vector2(step[0] * side, 0))
			await _ticks()
			var value: float = _curve(step[0], inner, 1.5) * side
			_check(absf(fighter._ls.x - value) < EPS and absf(fighter._ls.y) < EPS, tag + " _ls", fighter._ls)
			var expected: float = value if step[1] else 0.0
			_check(absf(fighter._axis - expected) < EPS, tag + " _axis want %f" % expected, fighter._axis)
			_check(fighter._run == step[2], tag + " _run", fighter._run)
		_stick(id, false, Vector2.ZERO)
		await _ticks()
		_check(arena.fighters[0]._axis == 0.0, label + " tilt release stops")
	# D-pad is digital and always walks.
	if solo:
		await _solo_fresh()
	else:
		await _fresh()
	for pair in [[JOY_BUTTON_DPAD_LEFT, -1.0], [JOY_BUTTON_DPAD_RIGHT, 1.0]]:
		pads.simulate_button(id, pair[0], true)
		await _ticks()
		_check(arena.fighters[0]._axis == pair[1], label + " d-pad walks", arena.fighters[0]._axis)
		pads.simulate_button(id, pair[0], false)
		await _ticks()
		_check(arena.fighters[0]._axis == 0.0, label + " d-pad release", arena.fighters[0]._axis)


func _airborne(id: int, inner: float, label: String) -> void:
	for side in [1.0, -1.0]:
		await _fresh()
		var fighter: Fighter = arena.fighters[0]
		pads.simulate_button(id, JOY_BUTTON_A, true)
		pads.simulate_button(id, JOY_BUTTON_A, false)
		for tick in hz:
			await physics_frame
			if not fighter.grounded:
				break
		await _ticks(2)
		_stick(id, false, Vector2(.40 * side, 0))
		await _ticks(2)
		_check(not fighter.grounded, label + " airborne precondition")
		var value: float = _curve(.40, inner, 1.5) * side
		_check(absf(fighter._axis - value) < EPS, label + " airborne keeps small x", fighter._axis)
		_stick(id, false, Vector2.ZERO)


## Put `carrier` beside `victim` and grab through real input events.
func _grab(carrier_seat: int, id: int, label: String) -> bool:
	await _fresh()
	var a: Fighter = arena.fighters[carrier_seat]
	var b: Fighter = arena.fighters[1 - carrier_seat]
	var side := -1.0 if carrier_seat == 0 else 1.0
	var shift: Vector3 = b.pelvis.global_position + Vector3(.62 * side, 0, 0) - a.pelvis.global_position
	for part: RigidBody3D in a._parts:
		part.global_position += shift
		part.linear_velocity = Vector3.ZERO
	a.reset_physics_interpolation()
	a.spawn_shield = 0.0
	b.spawn_shield = 0.0
	await _ticks(2)
	if carrier_seat == 0:
		_stick(id, true, Vector2.RIGHT)
		pads.simulate_button(id, JOY_BUTTON_RIGHT_SHOULDER, true)
	else:
		_key(KEY_7, true)
		_key(KEY_L, true)
	for tick in hz * 2:
		await physics_frame
		if a.carrying == b:
			break
	if carrier_seat == 0:
		pads.simulate_button(id, JOY_BUTTON_RIGHT_SHOULDER, false)
		_stick(id, true, Vector2.ZERO)
	else:
		_key(KEY_L, false)
		_key(KEY_7, false)
	for tick in hz * 3:
		if a.action == &"" and b.action == &"":
			break
		await physics_frame
	var ok: bool = a.carrying == b and b.held_by == a and a.action == &"" and b.action == &""
	_check(ok, label + " grab fixture", [a.carrying, b.held_by, a.action, b.action])
	return ok


func _grabbed(id: int, inner: float, label: String) -> void:
	# The pad seat is the carrier first, then the victim of the keyboard seat.
	for carrier_seat in 2:
		var role := " carrying" if carrier_seat == 0 else " held"
		if not await _grab(carrier_seat, id, label + role):
			continue
		var fighter: Fighter = arena.fighters[0]
		_stick(id, false, Vector2(.40, 0))
		await _ticks(2)
		_check(fighter.carrying != null if carrier_seat == 0 else fighter.held_by != null,
				label + role + " precondition")
		_check(absf(fighter._axis - _curve(.40, inner, 1.5)) < EPS, label + role + " keeps small x", fighter._axis)
		_stick(id, false, Vector2(.90, 0))
		_stick(id, true, Vector2(0, .90))
		_trigger(id, 1.0)
		await _ticks()
		_check(pads.posing(0) and not fighter.free_pose, label + role + " cannot pose", fighter.free_pose)
		_neutral(id)


# ---------------------------------------------------------------- delivery

func _delivery(id: int, inner: float, label: String) -> void:
	for radius in [.7, 1.0]:
		if solo:
			await _solo_fresh()
		else:
			await _fresh()
		for k in 8:
			var left := Vector2.from_angle(k * PI / 4)
			var right := Vector2.from_angle((k + 3) * PI / 4)
			_stick(id, false, left * radius)
			_stick(id, true, right * radius)
			await _ticks(2)
			var fighter: Fighter = arena.fighters[0]
			var tag := "%s dir %d r %.1f" % [label, k * 45, radius]
			_check(fighter._sticks_live(), tag + " sticks live")
			_check(fighter._ls.distance_to(left * _curve(radius, inner, 1.5)) < EPS, tag + " LS", fighter._ls)
			_check(fighter._rs.distance_to(right * _curve(radius, inner, 1.05)) < EPS, tag + " RS", fighter._rs)
			var move := pads.get_move(0)
			if solo:
				move = (move + pads.keyboard_direction(1)).limit_length()
			_check(fighter._ls.distance_to(move) < EPS and fighter._rs.distance_to(pads.get_sweep(0)) < EPS,
					tag + " matches router")
		_neutral(id)
		await _ticks()
		_check(arena.fighters[0]._ls == Vector2.ZERO and arena.fighters[0]._rs == Vector2.ZERO, label + " sticks neutral")


# ---------------------------------------------------------------- free pose

## Pose angles follow from the raw stick directions.
func _pose_is(fighter: Fighter, left: Vector2, right: Vector2) -> bool:
	var want := Vector2(90 + rad_to_deg(atan2(left.y, left.x)), -90 - rad_to_deg(atan2(right.y, right.x)))
	return absf(wrapf(fighter.pose_sticks.x - want.x, -180, 180)) < .01 \
			and absf(wrapf(fighter.pose_sticks.y - want.y, -180, 180)) < .01


func _pad_pose(id: int, label: String) -> void:
	await _fresh()
	var fighter: Fighter = arena.fighters[0]
	var left := Vector2.from_angle(PI / 4)
	var right := Vector2.from_angle(3 * PI / 4)
	_trigger(id, 1.0)
	await _ticks()
	_check(not fighter.free_pose, label + " trigger alone does not pose")
	_stick(id, false, left * .9)
	_stick(id, true, right * .9)
	await _ticks()
	_check(fighter.free_pose, label + " pose starts")
	_check(_pose_is(fighter, left, right), label + " pose angles", fighter.pose_sticks)
	_check(fighter._axis == 0.0, label + " pose does not walk", fighter._axis)
	_check(not arena.fighters[1].free_pose, label + " pose is per seat")
	# Cross still jumps with the trigger held and the sticks posing.
	pads.simulate_button(id, JOY_BUTTON_A, true)
	pads.simulate_button(id, JOY_BUTTON_A, false)
	await _jumps(fighter, label + " Cross while posing")
	_neutral(id)
	await _fresh()
	fighter = arena.fighters[0]
	_stick(id, false, Vector2(0, .9))
	_trigger(id, 1.0)
	await _ticks()
	_check(fighter.free_pose and fighter._rs == Vector2.ZERO, label + " pad pose never mirrors", fighter._rs)
	_trigger(id, 0.0)
	await _ticks()
	_check(not fighter.free_pose, label + " trigger release ends pose")
	_stick(id, false, Vector2.ZERO)
	_trigger(id, 1.0)
	await _ticks()
	pads.simulate_button(id, JOY_BUTTON_A, true)
	pads.simulate_button(id, JOY_BUTTON_A, false)
	await _jumps(fighter, label + " Cross with trigger and neutral stick")
	_neutral(id)


func _jumps(fighter: Fighter, label: String) -> void:
	var left_ground := false
	for tick in hz:
		await physics_frame
		if not fighter.grounded:
			left_ground = true
			break
	_check(left_ground, label + " jumps", fighter.action)


func _stays_down(fighter: Fighter, label: String) -> void:
	var jumped := false
	for tick in hz / 2:
		await physics_frame
		jumped = jumped or fighter.action == &"jump" or not fighter.grounded
	_check(not jumped, label + " must not jump", fighter.action)


func _pad_match(model: Array) -> void:
	var label: String = str(model[1])
	await _connect(4, model, 0)
	await _start("Deathmatch")
	await _tilt_sweep(4, model[2], label + " match")
	await _airborne(4, model[2], label)
	await _grabbed(4, model[2], label)
	await _delivery(4, model[2], label + " match")
	await _pad_pose(4, label + " Deathmatch")
	await _stop()
	_unplug(4, 0)
	_section(label + " deathmatch")


func _pad_king(model: Array) -> void:
	var label: String = str(model[1])
	await _connect(4, model, 0)
	await _start("King of the Hill")
	await _pad_pose(4, label + " King of the Hill")
	await _stop()
	_unplug(4, 0)
	_section(label + " king of the hill")


# ---------------------------------------------------------------- solo

func _solo_open() -> void:
	solo = SOLO.instantiate()
	root.add_child(solo)
	await _solo_fresh()


func _solo_fresh() -> void:
	solo.start_challenge(ACROBATICS)
	arena = solo.arena
	await _settle("solo")


func _solo_close() -> void:
	_release_keys()
	solo.free()
	solo = null
	arena = null
	await process_frame


func _pad_solo(model: Array) -> void:
	var label: String = str(model[1]) + " solo"
	await _connect(4, model, 0)
	await _solo_open()
	await _tilt_sweep(4, model[2], label)
	await _delivery(4, model[2], label)
	await _solo_fresh()
	var fighter: Fighter = arena.player
	_stick(4, false, Vector2.from_angle(PI / 4) * .9)
	_trigger(4, 1.0)
	await _ticks()
	_check(fighter.free_pose and fighter._axis == 0.0, label + " trigger pose")
	_check(_pose_is(fighter, Vector2.from_angle(PI / 4), Vector2.RIGHT), label + " pose angles", fighter.pose_sticks)
	pads.simulate_button(4, JOY_BUTTON_A, true)
	pads.simulate_button(4, JOY_BUTTON_A, false)
	await _jumps(fighter, label + " Cross while posing")
	_neutral(4)
	await _solo_close()
	_unplug(4, 0)
	_section(label)


# ---------------------------------------------------------------- keyboard

func _sweep_keys(seat: int, label: String) -> void:
	var keys: Array = SWEEP_KEYS[seat]
	var l: Key = keys[0]
	var d: Key = keys[1]
	var u: Key = keys[2]
	var r: Key = keys[3]
	var diagonal := 1.0 / sqrt(2.0)
	var rows := [
		[[l], Vector2(-1, 0)], [[r], Vector2(1, 0)], [[u], Vector2(0, 1)], [[d], Vector2(0, -1)],
		[[l, u], Vector2(-diagonal, diagonal)], [[r, u], Vector2(diagonal, diagonal)],
		[[l, d], Vector2(-diagonal, -diagonal)], [[r, d], Vector2(diagonal, -diagonal)],
		[[l, r], Vector2.ZERO], [[u, d], Vector2.ZERO], [[l, r, u, d], Vector2.ZERO],
		[[l, r, u], Vector2(0, 1)], [[u, d, l], Vector2(-1, 0)],
	]
	if solo:
		await _solo_fresh()
	else:
		await _fresh()
	for row in rows:
		for key: Key in row[0]:
			_key(key, true)
		await _ticks(2)
		var want: Vector2 = row[1]
		var tag := "%s seat %d RS keys %s" % [label, seat, row[0]]
		_check(pads.get_sweep(seat).distance_to(want) < EPS, tag + " router", pads.get_sweep(seat))
		_check(arena.fighters[seat]._rs.distance_to(want) < EPS, tag + " fighter", arena.fighters[seat]._rs)
		_check(arena.fighters[seat]._ls == Vector2.ZERO, tag + " leaves LS alone")
		if not solo:
			_check(arena.fighters[1 - seat]._rs == Vector2.ZERO, tag + " other seat")
		_release_keys()
		await _ticks(2)
		_check(arena.fighters[seat]._rs == Vector2.ZERO, tag + " release")


func _keyboard_walk(seat: int, label: String) -> void:
	await _fresh()
	var fighter: Fighter = arena.fighters[seat]
	for pair in [[WALK_KEYS[seat][0], -1.0], [WALK_KEYS[seat][1], 1.0]]:
		_key(pair[0], true)
		await _ticks()
		_check(fighter._axis == pair[1] and not fighter._run, label + " keyboard walks", fighter._axis)
		_check(fighter._ls == Vector2(pair[1], 0), label + " keyboard LS", fighter._ls)
		var shift: Key = KEY_SHIFT if seat == 0 else KEY_PERIOD
		_key(shift, true)
		await _ticks()
		_check(fighter._axis == pair[1] and fighter._run, label + " keyboard runs")
		_release_keys()
		await _ticks()
		_check(fighter._axis == 0.0 and fighter._ls == Vector2.ZERO, label + " keyboard release")


func _focus_loss(seat: int, label: String) -> void:
	await _fresh()
	var fighter: Fighter = arena.fighters[seat]
	_key(SWEEP_KEYS[seat][3], true)
	_key(WALK_KEYS[seat][1], true)
	_key(WALK_KEYS[seat][3], true)
	await _ticks()
	_check(fighter._rs != Vector2.ZERO and fighter.free_pose, label + " focus precondition")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _ticks()
	_check(pads.get_sweep(seat) == Vector2.ZERO and pads.get_move(seat) == Vector2.ZERO, label + " focus clears router")
	_check(fighter._rs == Vector2.ZERO and fighter._ls == Vector2.ZERO, label + " focus clears fighter",
			[fighter._ls, fighter._rs])
	_check(fighter._axis == 0.0 and not fighter.free_pose, label + " focus stops walk and pose")
	_release_keys()


func _keyboard_pose(seat: int, pose: Key, label: String) -> void:
	var left_key: Key = WALK_KEYS[seat][0]
	var right_key: Key = WALK_KEYS[seat][1]
	var up_key: Key = WALK_KEYS[seat][2]
	await _fresh()
	var fighter: Fighter = arena.fighters[seat]
	_key(pose, true)
	await _ticks()
	_check(not fighter.free_pose, label + " pose key alone")
	_key(right_key, true)
	await _ticks()
	_check(fighter.free_pose and fighter._axis == 0.0, label + " pose starts", [fighter.free_pose, fighter._axis])
	_check(fighter._ls == Vector2.RIGHT and fighter._rs == Vector2.LEFT, label + " mirrors LS", [fighter._ls, fighter._rs])
	_check(_pose_is(fighter, Vector2.RIGHT, Vector2.LEFT), label + " mirrored angles", fighter.pose_sticks)
	_check(not arena.fighters[1 - seat].free_pose, label + " per seat")
	_key(SWEEP_KEYS[seat][2], true)
	await _ticks()
	_check(fighter._rs == Vector2.UP * -1.0, label + " explicit RS wins", fighter._rs)
	_check(_pose_is(fighter, Vector2.RIGHT, Vector2(0, 1)), label + " explicit angles", fighter.pose_sticks)
	_key(SWEEP_KEYS[seat][2], false)
	_key(right_key, false)
	_key(left_key, true)
	await _ticks()
	_check(fighter._ls == Vector2.LEFT and fighter._rs == Vector2.RIGHT, label + " mirrors left", fighter._rs)
	_key(left_key, false)
	_key(up_key, true)
	await _stays_down(fighter, label + " up while posing")
	_check(fighter._ls == Vector2(0, 1) and fighter._rs == Vector2(0, 1), label + " up raises both arms",
			[fighter._ls, fighter._rs])
	_check(fighter.free_pose, label + " up poses")
	_key(up_key, false)
	_key(pose, false)
	await _ticks()
	_check(not fighter.free_pose, label + " pose release")
	# A tap shorter than one physics tick, delivered between ticks.
	await _fresh()
	fighter = arena.fighters[seat]
	_key(pose, true)
	await _ticks()
	await process_frame
	_key(up_key, true)
	_key(up_key, false)
	await _stays_down(fighter, label + " sub-tick up tap while posing")
	_release_keys()
	await _fresh()
	fighter = arena.fighters[seat]
	_key(up_key, true)
	await _jumps(fighter, label + " up without pose")
	_check(not fighter.free_pose and fighter._rs == Vector2.ZERO, label + " no mirror without pose", fighter._rs)
	_release_keys()


func _keyboard_match(mode: String) -> void:
	var label := "keyboard " + mode
	await _start(mode)
	for seat in 2:
		_check(pads.seat_device(seat) == -1, label + " no pad on seat %d" % seat)
		if mode == "Deathmatch":
			await _sweep_keys(seat, label)
			await _keyboard_walk(seat, label)
		await _keyboard_pose(seat, WALK_KEYS[seat][3], "%s seat %d" % [label, seat])
		await _focus_loss(seat, "%s seat %d" % [label, seat])
	await _keyboard_pose(0, KEY_QUOTELEFT, label + " backquote")
	await _stop()
	_section(label)


func _keyboard_solo() -> void:
	await _solo_open()
	await _sweep_keys(0, "solo")
	await _solo_fresh()
	var fighter: Fighter = arena.player
	_key(KEY_D, true)
	await _ticks()
	_check(fighter._axis == 1.0, "solo keyboard walks", fighter._axis)
	_release_keys()
	# E is Firefly in the solo modes. Wait out the move with the keys held.
	await _solo_fresh()
	fighter = arena.player
	_key(KEY_E, true)
	var posed := false
	for tick in hz * 6:
		await physics_frame
		posed = posed or fighter.free_pose
		if tick > hz / 4 and _idle(fighter):
			break
	_key(KEY_D, true)
	await _ticks()
	_check(fighter.action == &"", "solo E precondition idle", fighter.action)
	_check(not posed and not fighter.free_pose, "solo E must not pose")
	_check(fighter._rs == Vector2.ZERO, "solo E must not mirror", fighter._rs)
	_release_keys()
	await _solo_fresh()
	fighter = arena.player
	_key(KEY_QUOTELEFT, true)
	_key(KEY_D, true)
	await _ticks()
	_check(fighter.free_pose and fighter._axis == 0.0, "solo backquote poses")
	_check(fighter._rs == Vector2.LEFT and _pose_is(fighter, Vector2.RIGHT, Vector2.LEFT), "solo mirror", fighter._rs)
	_key(KEY_D, false)
	_key(KEY_W, true)
	await _stays_down(fighter, "solo W while posing")
	_check(fighter._ls == Vector2(0, 1) and fighter.free_pose, "solo W raises LS", fighter._ls)
	_release_keys()
	await _solo_fresh()
	fighter = arena.player
	_key(KEY_W, true)
	await _jumps(fighter, "solo W without pose")
	_release_keys()
	await _solo_close()
	_section("keyboard solo")


# ---------------------------------------------------------------- multi pad

func _only(expected: Array, label: String) -> void:
	for seat in 4:
		var fighter: Fighter = arena.fighters[seat]
		_check(fighter._ls.distance_to(expected[seat][0]) < EPS, "%s seat %d LS" % [label, seat], fighter._ls)
		_check(fighter._rs.distance_to(expected[seat][1]) < EPS, "%s seat %d RS" % [label, seat], fighter._rs)


func _multi_pad() -> void:
	var zero := [Vector2.ZERO, Vector2.ZERO]
	await _connect(5, MODELS[1], 2)
	await _connect(6, MODELS[2], 3)
	await _start("Deathmatch", 4)
	_check(arena.fighters.size() == 4, "four fighters", arena.fighters.size())
	_stick(5, false, Vector2(0, 1))
	_stick(5, true, Vector2(-1, 0))
	await _ticks()
	_only([zero, zero, [Vector2(0, 1), Vector2(-1, 0)], zero], "pad A alone")
	_neutral(5)
	_stick(6, false, Vector2(0, -1))
	_stick(6, true, Vector2(1, 0))
	await _ticks()
	_only([zero, zero, zero, [Vector2(0, -1), Vector2(1, 0)]], "pad B alone")
	_stick(5, false, Vector2(0, 1))
	_stick(5, true, Vector2(-1, 0))
	_key(KEY_A, true)
	_key(KEY_5, true)
	_key(KEY_RIGHT, true)
	_key(KEY_8, true)
	await _ticks()
	_only([[Vector2.LEFT, Vector2(0, 1)], [Vector2.RIGHT, Vector2(0, -1)],
			[Vector2(0, 1), Vector2(-1, 0)], [Vector2(0, -1), Vector2(1, 0)]], "all sources")
	_release_keys()
	_neutral(5)
	_neutral(6)
	# Unplug mid-tilt, then replug. The router ignores axes for a few ticks
	# after a reconnect, so run those before tilting again.
	await _fresh()
	var fighter: Fighter = arena.fighters[2]
	_stick(5, false, Vector2(.60, 0))
	_stick(5, true, Vector2(0, .9))
	_trigger(5, 0.0)
	await _ticks()
	_check(fighter._axis > 0.0, "walking before unplug", fighter._axis)
	pads.simulate_disconnect(5)
	# Reference shows nothing for a lost pad. silent_hotplug_test covers the rule.
	_check(not paused, "unplug is silent")
	_check(fighter._axis == 0.0 and not fighter.free_pose, "unplug stops", fighter._axis)
	for i in 5:
		await process_frame
	pads.simulate_connect(5, MODELS[1][0], "guid5")
	_check(not paused and pads.seat_device(2) == 5, "replug resumes", pads.seat_device(2))
	await _ticks(maxi(3, hz / 10))
	_check(fighter._ls == Vector2.ZERO and fighter._rs == Vector2.ZERO, "replug no stale sticks", [fighter._ls, fighter._rs])
	_check(fighter._axis == 0.0, "replug no stale axis", fighter._axis)
	# .45 sits between the off and on thresholds: a fresh tilt must not walk.
	_stick(5, false, Vector2(.45, 0))
	await _ticks()
	_check(fighter._ls.x > 0.0, "replug stick is live again", fighter._ls)
	_check(fighter._axis == 0.0, "replug no stale walking state", fighter._axis)
	_check(fighter._rs == Vector2.ZERO, "replug no stale RS", fighter._rs)
	_neutral(5)
	await _stop()
	_unplug(5, 2)
	_unplug(6, 3)
	_section("multi pad and hotplug")


# ---------------------------------------------------------------- staff

## The right stick drives the staff through every bearing and a whirl, in a
## match and in solo. A hard tilt must not swap it for the fixed heavy turn.
func _staff() -> void:
	await _connect(4, MODELS[0], 0)
	for alone in [false, true]:
		var label := "solo staff" if alone else "match staff"
		if alone:
			await _solo_open()
		else:
			await _start("Deathmatch")
			await _fresh()
		var fighter: Fighter = arena.fighters[0]
		var staff: Node3D = load("res://scenes/props/staff.tscn").instantiate()
		arena.add_child(staff)
		_check(staff.pickup(fighter), label + " pickup")
		await _ticks(roundi(.6 * hz))
		for degrees in range(0, 360, 45):
			var aim := Vector2.from_angle(deg_to_rad(degrees))
			_stick(4, true, aim)
			await _ticks(roundi(.45 * hz))
			var off := rad_to_deg(absf(angle_difference(staff.rotation.z, aim.angle())))
			_check(off < 12, "%s follows %d degrees" % [label, degrees], off)
			_check(not fighter._staff_turn, label + " no canned turn", degrees)
		var angle: float = staff.rotation.z
		var last := angle
		var turned := 0.0
		for tick in hz:
			angle += TAU * 2 / hz
			_stick(4, true, Vector2.from_angle(angle))
			await _ticks(1)
			turned += angle_difference(last, staff.rotation.z)
			last = staff.rotation.z
		_check(turned > TAU * 1.7, label + " whirl", turned / TAU)
		# Free Pose keeps the weapon on the right stick (reference challenge guide).
		_stick(4, false, Vector2(-.7, .7))
		_stick(4, true, Vector2(.5, .85))
		_trigger(4, 1.0)
		await _ticks(roundi(.45 * hz))
		_check(fighter.free_pose, label + " poses while armed")
		_check(absf(angle_difference(staff.rotation.z, Vector2(.5, .85).angle())) < .2, label + " swings while posing", staff.rotation.z)
		_trigger(4, 0.0)
		# "THROW by AIMING with the left stick". The right one is still pushed.
		_stick(4, false, Vector2(-.6, .8))
		_stick(4, true, Vector2.RIGHT)
		await _ticks()
		_check(pads.get_aim(0).x < -.3 and arena._aim(0).x < -.3, label + " left stick aims first", [pads.get_aim(0), arena._aim(0)])
		_stick(4, false, Vector2.ZERO)
		await _ticks()
		_check(pads.get_aim(0).x > .9, label + " right stick aims alone", pads.get_aim(0))
		_check(fighter.held_prop == staff, label + " grip kept")
		_neutral(4)
		if alone:
			await _solo_close()
		else:
			await _stop()
	_unplug(4, 0)
	_section("staff")


## A body kept in the path of a two-turns-a-second whirl is struck again only
## every .65 s. Contacts are fed straight to the prop, so spacing cannot help.
func _staff_hits() -> void:
	await _connect(4, MODELS[0], 0)
	await _start("Deathmatch")
	await _fresh()
	var fighter: Fighter = arena.fighters[0]
	var target: Fighter = arena.fighters[1]
	var staff: Node3D = load("res://scenes/props/staff.tscn").instantiate()
	arena.add_child(staff)
	_check(staff.pickup(fighter), "staff hits pickup")
	await _ticks(roundi(.6 * hz))
	var hits: Array[float] = []
	var angle: float = staff.rotation.z
	for tick in roundi(1.7 * hz):
		angle += TAU * 2 / hz
		_stick(4, true, Vector2.from_angle(angle))
		await _ticks(1)
		target.spawn_shield = 0.0
		target.health = 100
		staff._resolve(target.bodies.Torso, target.pelvis.global_position, Vector3(5, 0, 0), 0.0)
		if target.health < 100:
			hits.append(float(tick) / hz)
	_check(hits.size() in [2, 3], "whirl hit count", hits)
	for i in range(1, hits.size()):
		_check(hits[i] - hits[i - 1] > .64, "whirl hit spacing", hits)
	_neutral(4)
	await _stop()
	_unplug(4, 0)
	_section("staff hits")


func _lean_memory() -> void:
	await _connect(4, MODELS[0], 0)
	await _start("Deathmatch")
	await _fresh()
	var fighter: Fighter = arena.fighters[0]
	_stick(4, false, Vector2(.45, 0))
	await _ticks()
	_check(fighter._axis == 0.0 and fighter._ls.x > 0.0, "lean precondition", fighter._axis)
	pads.simulate_button(4, JOY_BUTTON_A, true)
	pads.simulate_button(4, JOY_BUTTON_A, false)
	await _jumps(fighter, "lean")
	await _settle("lean jump")
	await _ticks()
	_check(fighter.takes_posture() and fighter._axis == 0.0, "a lean is still a lean after a jump", fighter._axis)
	# Both hands on a crate leave no lean, so the same tilt creeps forward.
	_neutral(4)
	await _fresh()
	fighter = arena.fighters[0]
	var crate: Node3D = load("res://scenes/props/crate.tscn").instantiate()
	arena.add_child(crate)
	_check(crate.pickup(fighter), "crate pickup")
	await _ticks(roundi(.6 * hz))
	_stick(4, false, Vector2(.40, 0))
	await _ticks()
	_check(fighter.held_prop == crate and fighter._axis > 0.0, "crate carrier creeps on a small tilt", fighter._axis)
	_neutral(4)
	await _stop()
	_unplug(4, 0)
	_section("lean memory")


func _solo_jump() -> void:
	await _solo_open()
	var fighter: Fighter = arena.player
	_key(KEY_QUOTELEFT, true)
	_key(KEY_W, true)
	await _ticks()
	_key(KEY_SPACE, true)
	await _jumps(fighter, "solo Space while posing with W")
	_release_keys()
	await _solo_fresh()
	fighter = arena.player
	_key(KEY_QUOTELEFT, true)
	_key(KEY_S, true)
	await _ticks()
	_key(KEY_W, true)
	await _stays_down(fighter, "solo W over S while posing")
	_release_keys()
	await _solo_close()
	_section("solo jump")
