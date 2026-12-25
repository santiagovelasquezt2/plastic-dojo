extends SceneTree
## Device chaos in live Versus matches: PS5 pads, Xbox pads, keyboard and bot
## seats across all four modes. Router-level fuzz lives in qa_input_fuzz_test.
## Every case builds its own match and device list and must leave the tree
## unpaused, at time scale 1, with Pads empty.
## Optional filter: -- --only=<substring of a case name>

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const SEED_VALUE := 0x50A4D
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
const BUTTON := {&"jump": JOY_BUTTON_A, &"punch": JOY_BUTTON_X, &"kick": JOY_BUTTON_Y,
	&"guard": JOY_BUTTON_B, &"grab": JOY_BUTTON_RIGHT_SHOULDER, &"firefly": JOY_BUTTON_LEFT_SHOULDER,
	&"taunt": JOY_BUTTON_LEFT_STICK, &"heavy": JOY_BUTTON_RIGHT_STICK, &"start": JOY_BUTTON_START,
	&"back": JOY_BUTTON_BACK}
const KEYMAP := [
	{&"jump": KEY_W, &"punch": KEY_F, &"kick": KEY_G, &"guard": KEY_R, &"grab": KEY_H,
		&"charge": KEY_Z, &"left": KEY_A, &"right": KEY_D, &"start": KEY_F1},
	{&"jump": KEY_UP, &"punch": KEY_J, &"kick": KEY_K, &"guard": KEY_I, &"grab": KEY_L,
		&"charge": KEY_SEMICOLON, &"left": KEY_LEFT, &"right": KEY_RIGHT, &"start": KEY_F1},
]
var pads: Router
var rng := RandomNumberGenerator.new()
var hz := 60
var cases := 0
var checks := 0
var failures := 0
var failed_cases: Array[String] = []
var context := ""
var only := ""
var arena: Arena
var devices: Array[Dictionary] = []
var keys_down := {}
var next_id := 0
var finished_count := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, detail = null) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if context not in failed_cases:
			failed_cases.append(context)
		printerr("[SOAK_DEV] FAIL ", context, " | ", what, "" if detail == null else " | %s" % [detail])
		_dump()
	return ok


## Where everyone was when a check failed.
func _dump() -> void:
	if not is_instance_valid(arena) or arena.fighters.is_empty():
		return
	print("  reset %d, winner %d, paused %s, bots %s" % [arena._reset_delay, arena.mode.winner if arena.mode else -1, paused, arena.bot_seats])
	for seat in arena.fighters.size():
		var f := _f(seat)
		if is_instance_valid(f):
			print("  P%d action '%s' hp %s down %s grounded %s held_by %s carrying %s at %s" % [seat + 1, f.action,
					f.health, f.knocked_down, f.grounded, f.held_by != null, f.carrying != null, f.pelvis.global_position])
			if not f.grounded:
				for prop in get_nodes_in_group(&"weapon_props"):
					if prop.global_position.distance_to(f.pelvis.global_position) < 2.5:
						print("     near %s layer %d at %s" % [prop.name, prop.collision_layer, prop.global_position])
				for part: RigidBody3D in f.bodies.values():
					var ray := PhysicsRayQueryParameters3D.create(part.global_position, part.global_position + Vector3.DOWN * .5)
					ray.exclude = f.bodies.values().map(func(body: RigidBody3D) -> RID: return body.get_rid())
					var hit := part.get_world_3d().direct_space_state.intersect_ray(ray)
					if hit:
						print("     under %s: %s of %s, layer %d, normal %s, gap %.2f" % [part.name, hit.collider.name, hit.collider.get_parent().name,
								hit.collider.collision_layer, hit.normal, part.global_position.y - hit.position.y])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	rng.seed = SEED_VALUE
	seed(SEED_VALUE)
	pads = root.get_node("Pads")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	print("[SOAK_DEV] %d Hz, seed %d" % [hz, SEED_VALUE])
	await physics_frame

	# Seat isolation: 4 modes x 2/3/4 seats with rotating device mixes.
	var mixes := {
		2: [["ps5", "xbox"], ["kb", "ps5"], ["xbox", "xbox"], ["ps5", "bot"]],
		3: [["ps5", "ps5", "xbox"], ["kb", "xbox", "bot"], ["xbox", "bot", "ps5"], ["kb", "kb", "xbox"]],
		4: [["xbox", "xbox", "ps5", "ps5"], ["kb", "kb", "ps5", "xbox"], ["ps5", "bot", "xbox", "bot"], ["kb", "ps5", "ps5", "bot"]],
	}
	for m in MODES.size():
		for count: int in mixes:
			var mix: Array = mixes[count][(m + count) % 4]
			await _case("isolation %s %s" % [MODES[m], mix], MODES[m], mix, _isolation)
	await _case("isolation identical pads no serial", "Deathmatch", ["xbox", "xbox", "xbox", "xbox"], _isolation, false)

	await _case("unplug walking DM 2P", "Deathmatch", ["ps5", "xbox"], _unplug_walking)
	await _case("unplug walking KotH 4P identical", "King of the Hill", ["xbox", "xbox", "xbox", "xbox"], _unplug_walking, false)
	await _case("unplug guarding KotH 3P", "King of the Hill", ["kb", "ps5", "xbox"], _unplug_guard)
	await _case("unplug guarding Dodgeball 4P", "Dodgeball", ["ps5", "ps5", "bot", "xbox"], _unplug_guard)
	await _case("unplug charging DM 3P", "Deathmatch", ["ps5", "xbox", "xbox"], _unplug_charging)
	await _case("unplug carrying fish 2P", "Capture the Fish", ["xbox", "ps5"], _unplug_prop)
	await _case("unplug carrying ball 3P", "Dodgeball", ["kb", "ps5", "ps5"], _unplug_prop)
	await _case("unplug carrier of a fighter", "Deathmatch", ["ps5", "xbox"], _unplug_held.bind(false))
	await _case("unplug while being held", "King of the Hill", ["xbox", "ps5"], _unplug_held.bind(true))
	await _case("unplug in KO delay DM 4P", "Deathmatch", ["ps5", "xbox", "ps5", "xbox"], _unplug_ko)
	await _case("unplug in KO delay Fish 2P", "Capture the Fish", ["xbox", "xbox"], _unplug_ko, false)
	for m in MODES.size():
		var mix: Array = [["ps5", "xbox"], ["xbox", "ps5", "bot"], ["kb", "ps5", "xbox", "bot"], ["ps5", "ps5"]][m]
		await _case("unplug in winner hold " + MODES[m], MODES[m], mix, _unplug_winner)
	await _case("unplug all, serial reconnect shuffled", "Dodgeball", ["ps5", "xbox", "ps5", "xbox"], _unplug_all)
	await _case("unplug all identical, claim prompt", "Capture the Fish", ["xbox", "xbox", "xbox"], _claim, false)

	await _case("release during KO delay DM 3P", "Deathmatch", ["ps5", "kb", "xbox"], _ko_release)
	for m in MODES.size():
		var mix: Array = [["ps5", "xbox"], ["kb", "xbox", "ps5"], ["xbox", "kb", "bot", "ps5"], ["ps5", "xbox", "xbox"]][m]
		await _case("held across respawn " + MODES[m], MODES[m], mix, _held_respawn)

	await _case("pause every human Deathmatch", "Deathmatch", ["kb", "ps5", "xbox", "bot"], _pause_all)
	await _case("pause every human Fish", "Capture the Fish", ["ps5", "xbox", "ps5", "xbox"], _pause_all)
	await _case("pause then other pad drops KotH", "King of the Hill", ["ps5", "xbox", "xbox"], _pause_drop)
	await _case("pause then pauser drops Dodgeball", "Dodgeball", ["xbox", "ps5"], _pause_drop)
	await _case("release and press while paused", "Deathmatch", ["ps5", "kb"], _pause_release)

	await _case("bot takeover mid carry fish", "Capture the Fish", ["ps5", "xbox"], _takeover)
	await _case("bot takeover mid carry ball", "Dodgeball", ["ps5", "xbox", "ps5"], _takeover)
	await _case("Start mashing Deathmatch", "Deathmatch", ["ps5", "kb", "ps5", "xbox"], _mash_start)
	await _case("Start mashing Fish", "Capture the Fish", ["xbox", "xbox"], _mash_start)
	for m in MODES.size():
		var mix: Array = [["ps5", "xbox", "ps5", "xbox"], ["ps5", "xbox"], ["xbox", "ps5", "bot"], ["xbox", "bot", "ps5", "ps5"]][m]
		await _case("all buttons " + MODES[m], MODES[m], mix, _mash_all)
	await _case("stick flip each tick Fish 4P", "Capture the Fish", ["ps5", "xbox", "ps5", "xbox"], _flip)
	await _case("stick flip each tick KotH 2P", "King of the Hill", ["xbox", "ps5"], _flip)

	if failures == 0:
		print("[SOAK_DEV] PASS %d cases, %d checks" % [cases, checks])
	else:
		printerr("[SOAK_DEV] FAIL %d of %d checks, %d of %d cases: %s" % [
				failures, checks, failed_cases.size(), cases, failed_cases])
	quit(int(failures > 0))


# ------------------------------------------------------------- scaffolding

func _case(title: String, mode: String, mix: Array, body: Callable, serials := true) -> void:
	if not only.is_empty() and only not in title:
		return
	cases += 1
	context = title
	var started := Time.get_ticks_msec()
	await _build(mode, mix, serials)
	await body.call()
	# Cases must end by themselves in a clean state, not rely on teardown.
	_check(not paused, "case ends unpaused")
	_check(is_equal_approx(Engine.time_scale, 1.0), "case ends at time scale 1", Engine.time_scale)
	await _teardown()
	if "--timing" in OS.get_cmdline_user_args():
		print("[SOAK_DEV] %s %d ms" % [title, Time.get_ticks_msec() - started])


func _build(mode: String, mix: Array, serials: bool) -> void:
	devices.clear()
	next_id = 0
	finished_count = 0
	arena = MATCH.instantiate()
	arena.mode_name = mode
	arena.player_count = mix.size()
	arena.bot_seed = SEED_VALUE
	arena.keyboard_p1 = mix[0] == "kb"
	for seat in mix.size():
		var device := {type = mix[seat], id = -1, serial = ""}
		devices.append(device)
		if mix[seat] == "bot":
			arena.bot_seats.append(seat)
			arena.bot_difficulty[seat] = 1
		elif mix[seat] == "kb":
			# Only P1 and P2 have keys in the game.
			_check(pads.join_keyboard(seat), "setup keyboard seat P%d" % (seat + 1))
		else:
			device.serial = "unit-%d" % seat if serials else ""
			_connect(seat)
			pads.join(device.id, seat)
	root.add_child(arena)
	arena.finished.connect(func(): finished_count += 1)
	await _ticks(8)
	for seat in mix.size():
		if _is_pad(seat):
			_check(pads.seat_device(seat) == devices[seat].id, "setup seat P%d" % (seat + 1))


func _teardown() -> void:
	arena.free()
	arena = null
	for code: Key in keys_down.keys():
		_key(code, false)
	for seat in 4:
		pads.leave(seat)
	for id in next_id:
		pads.simulate_disconnect(id)
	pads.keyboard_seats.clear()
	_check(not paused, "tree unpaused after match freed")
	paused = false
	_check(pads.connected_count() == 0, "pads restored")
	for seat in 4:
		_check(pads.get_move(seat) == Vector2.ZERO, "router neutral after case P%d" % (seat + 1))
	await _ticks(2)


func _connect(seat: int) -> void:
	var device := devices[seat]
	device.id = next_id
	next_id += 1
	if device.type == "ps5":
		pads.simulate_connect(device.id, "DualSense Wireless Controller",
				"030000004c050000e60c000011810000", 0x054c, 0x0ce6, device.serial)
	else:
		pads.simulate_connect(device.id, "Xbox Wireless Controller",
				"030000005e040000130b000011050000", 0x045e, 0x0b13, device.serial)


func _unplug(seat: int) -> void:
	pads.simulate_disconnect(devices[seat].id)


func _replug(seat: int) -> void:
	_connect(seat)
	# A returning pad settles for a thirtieth of a second.
	await _ticks(maxi(4, hz / 15))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _wait(seconds: float) -> void:
	await _ticks(maxi(1, roundi(seconds * hz)))


func _is_pad(seat: int) -> bool:
	return devices[seat].type in ["ps5", "xbox"]


func _humans() -> Array[int]:
	var out: Array[int] = []
	for seat in devices.size():
		if devices[seat].type != "bot" and seat not in arena.bot_seats:
			out.append(seat)
	return out


func _f(seat: int) -> Fighter:
	return arena.fighters[seat]


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if pressed:
		keys_down[code] = true
	else:
		keys_down.erase(code)


func _button(seat: int, action: StringName, pressed: bool) -> void:
	if devices[seat].type == "kb":
		_key(KEYMAP[seat][action], pressed)
	elif action == &"charge":
		if pressed:
			pads.simulate_button(devices[seat].id, JOY_BUTTON_RIGHT_STICK, true)
		pads.simulate_button(devices[seat].id, JOY_BUTTON_LEFT_SHOULDER, pressed)
		if not pressed:
			pads.simulate_button(devices[seat].id, JOY_BUTTON_RIGHT_STICK, false)
	else:
		pads.simulate_button(devices[seat].id, BUTTON[action], pressed)


func _tap(seat: int, action: StringName) -> void:
	_button(seat, action, true)
	_button(seat, action, false)


func _stick(seat: int, x: float) -> void:
	if devices[seat].type == "kb":
		for side in [[&"left", x < 0], [&"right", x > 0]]:
			var code: Key = KEYMAP[seat][side[0]]
			if keys_down.has(code) != side[1]:
				_key(code, side[1])
	else:
		pads.simulate_motion(devices[seat].id, JOY_AXIS_LEFT_X, x)


## Nothing left over from before: no drive, hold, latch or pending request.
func _quiet(seat: int, tag: String) -> void:
	var fighter := _f(seat)
	var tail := "%s P%d" % [tag, seat + 1]
	_check(pads.get_move(seat) == Vector2.ZERO, "stuck router movement " + tail, pads.get_move(seat))
	_check(fighter._axis == 0.0, "stuck fighter movement " + tail, fighter._axis)
	_check(not fighter._hold and not fighter._requested_hold, "stuck hold " + tail, fighter.action)
	_check(fighter.action not in [&"guard", &"meditate", &"lightning_ball"], "stuck held action " + tail, fighter.action)
	_check(not fighter.free_pose, "stuck pose " + tail)


func _assert_drivable(seat: int, tag: String) -> void:
	# The seat answers again through the device it now owns.
	var fighter := _f(seat)
	for i in hz * 2:
		if fighter.action == &"" and not fighter.knocked_down and fighter.grounded and not fighter.held_by and not fighter.in_hitstun():
			break
		await physics_frame
	_stick(seat, float(fighter.facing))
	await _ticks(2)
	_check(fighter._axis * fighter.facing > 0.9, "stick drives after " + tag, [seat + 1, fighter._axis])
	_stick(seat, 0)
	await _ticks(2)
	_check(fighter._axis == 0.0, "stick releases after " + tag, [seat + 1, fighter._axis])
	_tap(seat, &"punch")
	await _ticks(2)
	_check(fighter.action in [&"punch", &"throw"], "button works after " + tag, _state(seat))
	# Neighbours start side by side. Let this punch end before the next seat is tried.
	for i in hz * 2:
		if fighter.action == &"":
			break
		await physics_frame


## Removes a bot's bodies from the space so it cannot disturb a staged setup.
func _park_bots() -> void:
	for seat in arena.bot_seats:
		_f(seat).process_mode = Node.PROCESS_MODE_DISABLED


func _expect_missing(seat: int, tag: String) -> void:
	_check(paused, "unplug pauses " + tag)
	_check(pads.disconnected(seat) and pads.seat_device(seat) == -1, "reservation kept " + tag)
	_check(arena._pause._reported_missing == [seat], "card names the missing seat " + tag, arena._pause._reported_missing)


func _expect_back(seat: int, tag: String) -> void:
	_check(pads.seat_device(seat) == devices[seat].id, "same seat back " + tag, [pads.seat_device(seat), devices[seat].id])
	_check(not paused, "reconnect resumes " + tag)


func _ko(attacker: int, victim: int) -> void:
	_f(victim).spawn_shield = 0
	_f(victim).receive_hit(_f(attacker), 100, Vector3.UP * 2, false)
	await _ticks(2)
	_check(arena._reset_delay > 0, "setup KO")


func _until_respawn(old: Fighter) -> void:
	for i in hz * 6:
		if arena._reset_delay == 0 and (not is_instance_valid(old) or arena.fighters[0] != old):
			break
		await physics_frame
	_check(arena._reset_delay == 0 and not is_instance_valid(old), "match proceeds to respawn")


## Why a fighter does or does not answer.
func _state(seat: int) -> Dictionary:
	var f := _f(seat)
	return {seat = seat + 1, action = f.action, frame = f.frame, request = f._request, hold = f._hold, down = f.knocked_down,
		stun = f.in_hitstun(), grounded = f.grounded, held = f.held_by != null, carrying = f.carrying != null,
		prop = f.holding_prop, weapon = f.held_prop != null, at = f.pelvis.global_position, hp = f.health,
		reset = arena._reset_delay, queue = arena._pending_inputs[seat].duplicate()}


## Buttons are ignored while a knockout resolves.
func _until_playing() -> void:
	for i in hz * 4:
		if arena._reset_delay <= 0:
			break
		await physics_frame


func _give_prop(seat: int) -> bool:
	# A ball in flight cannot be picked up. Stop it, and let the mode see that.
	arena.mode.prop.linear_velocity = Vector3.ZERO
	await _ticks(2)
	arena.mode.prop.global_position = _f(seat).pelvis.global_position
	arena.mode.prop.linear_velocity = Vector3.ZERO
	arena.mode.previous = arena.mode.prop.global_position
	_tap(seat, &"grab")
	await _ticks(2)
	return _check(arena.mode.carrier == seat, "setup carry", [arena.mode.carrier, arena.mode.thrower, _state(seat)])


## Real walk up and grab, using only the grabber's device.
func _grab_setup(holder: int, victim: int) -> bool:
	var a := _f(holder)
	var b := _f(victim)
	for attempt in 4:
		for i in hz * 4:
			var dx := b.pelvis.global_position.x - a.pelvis.global_position.x
			if absf(dx) < 1.0 and a.facing == signf(dx):
				break
			_stick(holder, signf(dx) * (0.6 if absf(dx) < 1.6 else 1.0))
			await physics_frame
		_stick(holder, 0)
		await _wait(.3)
		_tap(holder, &"grab")
		await _wait(.7)
		if a.carrying == b:
			break
	return _check(a.carrying == b and b.held_by == a, "setup grab", [a.action, a.pelvis.global_position, b.pelvis.global_position])


# ------------------------------------------------------------- isolation

func _isolation() -> void:
	# A live bot hits the seats being measured.
	_park_bots()
	var humans := _humans()
	var order := humans.duplicate()
	if rng.randf() < .5:
		order.reverse()
	for seat: int in order:
		var others := humans.filter(func(s): return s != seat)
		_stick(seat, float(_f(seat).facing))
		await _ticks(3)
		_check(_f(seat)._axis * _f(seat).facing > 0.9, "own stick moves own fighter", [seat + 1, _f(seat)._axis])
		for other: int in others:
			_check(_f(other)._axis == 0.0 and pads.get_move(other) == Vector2.ZERO, "stick leaked", [seat + 1, other + 1])
		_stick(seat, 0)
		await _ticks(2)
		_quiet(seat, "after stick")
		_button(seat, &"guard", true)
		await _ticks(2)
		_check(_f(seat).action == &"guard", "own guard", [seat + 1, _f(seat).action])
		for other: int in others:
			_check(_f(other).action != &"guard" and not pads.is_pressed(other, &"guard"), "guard leaked", [seat + 1, other + 1])
		_button(seat, &"guard", false)
		await _wait(.3)
		_quiet(seat, "after guard")
		_tap(seat, &"kick")
		await _ticks(2)
		_check(_f(seat).action == &"kick", "own kick", [seat + 1, _f(seat).action])
		for other: int in others:
			_check(_f(other).action != &"kick", "kick leaked", [seat + 1, other + 1])
		await _wait(.6)
	# A spectator pad and a pad poking a bot seat's controls touch nothing.
	if humans.size() == devices.size():
		var spare := next_id
		next_id += 1
		pads.simulate_connect(spare, "Xbox Wireless Controller", "030000005e040000130b000011050000", 0x045e, 0x0b13, "spare")
		await _ticks(maxi(4, hz / 15))
		pads.simulate_motion(spare, JOY_AXIS_LEFT_X, 1.0)
		pads.simulate_button(spare, JOY_BUTTON_X, true)
		await _ticks(3)
		for seat: int in humans:
			_check(_f(seat)._axis == 0.0 and _f(seat).action != &"punch", "spectator leaked", seat + 1)
		pads.simulate_disconnect(spare)
		_check(not paused, "spectator unplug does not pause")


# ------------------------------------------------------------- hotplug

func _pad_seats() -> Array:
	return _humans().filter(func(s): return _is_pad(s))


func _unplug_walking() -> void:
	_park_bots()
	for seat: int in _pad_seats():
		var tag := "walking"
		_stick(seat, float(_f(seat).facing))
		await _wait(.25)
		_check(_f(seat)._axis != 0.0, "setup walking", seat + 1)
		_unplug(seat)
		_expect_missing(seat, tag)
		_quiet(seat, "while unplugged")
		await _wait(.15)
		await _replug(seat)
		_expect_back(seat, tag)
		await _wait(.6)
		_quiet(seat, "after replug")
		var x := _f(seat).pelvis.global_position.x
		await _wait(.3)
		_check(absf(_f(seat).pelvis.global_position.x - x) < .25, "fighter stays put", _f(seat).pelvis.global_position.x - x)
		await _assert_drivable(seat, tag)
		await _wait(.5)


func _unplug_guard() -> void:
	_park_bots()
	for seat: int in _pad_seats():
		_button(seat, &"guard", true)
		await _wait(.25)
		_check(_f(seat).action == &"guard", "setup guard", _f(seat).action)
		_unplug(seat)
		_expect_missing(seat, "guard")
		await _replug(seat)
		_expect_back(seat, "guard")
		await _wait(.5)
		_quiet(seat, "guard then replug")
		await _assert_drivable(seat, "guard unplug")
		await _wait(.5)


func _unplug_charging() -> void:
	for seat: int in _pad_seats():
		_f(seat).chi = 4
		_button(seat, &"charge", true)
		await _wait(.6)
		_check(_f(seat).action == &"lightning_ball", "setup charge", _f(seat).action)
		_unplug(seat)
		_expect_missing(seat, "charge")
		await _replug(seat)
		_expect_back(seat, "charge")
		await _wait(1.2)
		_quiet(seat, "charge then replug")
		await _assert_drivable(seat, "charge unplug")
		await _wait(.6)


func _unplug_prop() -> void:
	var seat: int = _pad_seats()[0]
	_park_bots()
	if not await _give_prop(seat):
		return
	_stick(seat, float(_f(seat).facing))
	await _wait(.25)
	_unplug(seat)
	_expect_missing(seat, "carry")
	await _wait(.2)
	_check(arena.mode.carrier == seat, "carry survives the pause")
	await _replug(seat)
	_expect_back(seat, "carry")
	await _wait(.6)
	_quiet(seat, "carry then replug")
	_check(arena.mode.carrier == seat and _f(seat).holding_prop, "still carrying after replug", arena.mode.carrier)
	_tap(seat, &"punch")
	await _wait(.8)
	_check(arena.mode.carrier == -1 and not _f(seat).holding_prop, "carried prop can be thrown", arena.mode.carrier)
	# And the other way out: pick up again, drop with grab.
	await _wait(.5)
	await _until_playing()
	if await _give_prop(seat):
		_tap(seat, &"grab")
		await _ticks(3)
		_check(arena.mode.carrier == -1, "carried prop can be dropped")


func _unplug_held(victim_drops: bool) -> void:
	var holder := 0
	var victim := 1
	if not await _grab_setup(holder, victim):
		return
	var gone := victim if victim_drops else holder
	_stick(gone, 1.0)
	_button(gone, &"guard", true)
	await _ticks(2)
	_unplug(gone)
	_expect_missing(gone, "hold")
	var link := _f(holder).carrying
	await _wait(.2)
	_check(_f(holder).carrying == link, "hold frozen while paused")
	await _replug(gone)
	_expect_back(gone, "hold")
	await _wait(.3)
	_quiet(gone, "hold then replug")
	_check(_f(holder).carrying == null or _f(holder).carrying.held_by == _f(holder), "link symmetric")
	if _f(holder).carrying:
		_tap(holder, &"punch")
		await _wait(2.0)
	_check(_f(holder).carrying == null and _f(victim).held_by == null, "hold can be ended",
			[_f(holder).action, _f(victim).action])
	await _wait(1.5)
	await _assert_drivable(gone, "hold unplug")


func _unplug_ko() -> void:
	var seat: int = _pad_seats()[1]
	var other := 0
	_stick(seat, 1.0)
	_button(seat, &"guard", true)
	var old := _f(0)
	await _ko(other, seat)
	_unplug(seat)
	_expect_missing(seat, "KO")
	var delay := arena._reset_delay
	await _wait(2.0)
	_check(arena._reset_delay == delay and _f(0) == old, "respawn clock frozen while unplugged", [delay, arena._reset_delay])
	await _replug(seat)
	_expect_back(seat, "KO")
	await _until_respawn(old)
	await _ticks(4)
	_quiet(seat, "KO then replug")
	await _assert_drivable(seat, "KO unplug")


func _unplug_winner() -> void:
	_park_bots()
	var seat: int = _pad_seats().back()
	_stick(seat, float(_f(seat).facing))
	_button(seat, &"guard", true)
	await _ticks(3)
	arena.mode.scores[0] = 3
	arena.mode.remaining = 1.0 / hz
	await _ticks(3)
	if not _check(arena.mode.winner >= 0, "setup winner", arena.mode.winner):
		return
	_unplug(seat)
	_check(not paused, "unplug in winner hold does not pause")
	await _wait(.4)
	await _replug(seat)
	_check(pads.seat_device(seat) == devices[seat].id, "same seat back in winner hold")
	_check(not paused, "unpaused in winner hold")
	_unplug(seat)
	for i in hz * 6:
		if finished_count > 0:
			break
		await physics_frame
	_check(finished_count == 1, "winner hold finishes with a pad missing", finished_count)
	# The next match waits for the missing owner, then runs clean.
	var mode := arena.mode_name
	var count := arena.player_count
	var bots := arena.bot_seats.duplicate()
	arena.free()
	_check(not paused, "old match leaves no pause")
	arena = MATCH.instantiate()
	arena.mode_name = mode
	arena.player_count = count
	arena.bot_seats.assign(bots)
	root.add_child(arena)
	arena._pause.check_reservations()
	_check(paused, "rematch waits for the missing pad")
	await _replug(seat)
	_expect_back(seat, "rematch")
	await _ticks(4)
	_quiet(seat, "rematch")
	await _assert_drivable(seat, "rematch")


func _unplug_all() -> void:
	var seats := _pad_seats()
	for seat: int in seats:
		_stick(seat, float(_f(seat).facing))
		_button(seat, &"guard", true)
	await _ticks(3)
	for seat: int in seats:
		_unplug(seat)
	_check(paused, "all unplugged pauses")
	var back := seats.duplicate()
	back.reverse()
	back.push_front(back.pop_at(1))
	for i in back.size():
		await _replug(back[i])
		_check(pads.seat_device(back[i]) == devices[back[i]].id, "shuffled reconnect seat", back[i] + 1)
		_check(paused == (i < back.size() - 1), "resumes only when all are back", [i, paused])
	await _wait(.5)
	for seat: int in seats:
		_quiet(seat, "after mass replug")
	for seat: int in seats:
		await _assert_drivable(seat, "mass replug")


func _claim() -> void:
	_unplug(1)
	_unplug(2)
	_check(paused, "two identical pads out")
	# The prompt cannot tell these apart, so each pad presses to claim.
	_connect(2)
	_connect(1)
	await _ticks(maxi(4, hz / 15))
	_check(paused and not pads.claim_seats().is_empty(), "ambiguous pads are prompted", pads.claim_seats())
	# Player 3 picks up first: walk the prompt to seat 3, then confirm.
	for seat: int in [2, 1]:
		var id: int = devices[seat].id
		if pads.claim_seat != seat:
			pads.simulate_button(id, JOY_BUTTON_DPAD_RIGHT, true)
			pads.simulate_button(id, JOY_BUTTON_DPAD_RIGHT, false)
		_check(pads.claim_seat == seat, "prompt reaches the seat", [pads.claim_seat, seat])
		pads.simulate_button(id, JOY_BUTTON_X, true)
		pads.simulate_button(id, JOY_BUTTON_X, false)
		await _ticks(2)
		_check(pads.seat_device(seat) == id, "claim gives the prompted seat", [seat + 1, pads.seat_device(seat), id])
	_check(not paused, "claims resume the match")
	await _ticks(4)
	for seat in 3:
		_check(_f(seat).action != &"punch", "claim press is not an attack", seat + 1)
		_quiet(seat, "after claim")
	for seat in 3:
		await _assert_drivable(seat, "claim")


# ------------------------------------------------------------- KO and respawn

func _ko_release() -> void:
	# The survivor lets go of guard while the KO reset is still running.
	_button(0, &"guard", true)
	await _wait(.3)
	_check(_f(0).action == &"guard", "setup survivor guard", _f(0).action)
	var old := _f(0)
	await _ko(0, 1)
	_button(0, &"guard", false)
	await _wait(.5)
	_check(arena._reset_delay > 0, "still in the KO delay")
	_check(not old._hold and old.action != &"guard", "guard released during KO delay is honoured", [old.action, old._hold])
	await _until_respawn(old)
	await _ticks(4)
	for seat: int in _humans():
		_quiet(seat, "after KO release")


func _held_respawn() -> void:
	_park_bots()
	var humans := _humans()
	var survivor: int = humans[0]
	var victim: int = humans[1]
	var walker: int = humans.back()
	_button(survivor, &"guard", true)
	_button(victim, &"punch", true)
	_button(victim, &"grab", true)
	if walker != survivor and walker != victim:
		_stick(walker, float(_f(walker).facing))
		_button(walker, &"jump", true)
	await _wait(.4)
	var old := _f(0)
	await _ko(survivor, victim)
	# Fresh presses inside the delay must be dropped, not replayed.
	_button(survivor, &"punch", true)
	_button(victim, &"kick", true)
	await _until_respawn(old)
	await _park_after_respawn()
	for i in hz / 2:
		await physics_frame
		for seat: int in humans:
			_check(_f(seat).action not in [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"jump", &"throw", &"grab"],
					"phantom action after respawn", [seat + 1, _f(seat).action, i])
			if failures > 0 and failed_cases.has(context):
				break
	_button(survivor, &"guard", false)
	_button(survivor, &"punch", false)
	_button(victim, &"punch", false)
	_button(victim, &"grab", false)
	_button(victim, &"kick", false)
	if walker != survivor and walker != victim:
		_button(walker, &"jump", false)
		_stick(walker, 0)
	await _wait(.5)
	for seat: int in humans:
		_check(_f(seat).action == &"", "no action fired by the releases", [seat + 1, _f(seat).action])
		_quiet(seat, "after held respawn")
	for seat: int in humans:
		await _assert_drivable(seat, "held respawn")


func _park_after_respawn() -> void:
	await physics_frame
	_park_bots()


# ------------------------------------------------------------- pause

func _start(seat: int) -> void:
	_tap(seat, &"start")


func _pause_all() -> void:
	_park_bots()
	var humans := _humans()
	for seat: int in humans:
		_start(seat)
		_check(paused and arena._pause._manual, "human seat pauses", [seat + 1, devices[seat].type])
		var tick := arena.sim_tick
		var left := arena.mode.remaining
		await _wait(.2)
		_check(arena.sim_tick == tick and arena.mode.remaining == left, "clock frozen", seat + 1)
		_start(seat)
		await _ticks(2)
		_check(not paused, "same seat resumes", seat + 1)
		# Any other human can resume too, and pads can confirm Resume.
		var other: int = humans[(humans.find(seat) + 1) % humans.size()]
		_start(seat)
		_start(other)
		await _ticks(2)
		_check(not paused, "another seat resumes", other + 1)
		if _is_pad(seat):
			_start(seat)
			_tap(seat, &"jump")
			await _ticks(3)
			_check(not paused, "confirm resumes", seat + 1)
			_check(_f(seat).action != &"jump", "resume confirm does not jump", _f(seat).action)
		if paused:
			arena._pause.resume()
	for seat: int in humans:
		_quiet(seat, "after pauses")
	_check(finished_count == 0, "pausing never ends the match")


func _pause_drop() -> void:
	var pauser := 0
	var other := 1
	var dropped := other if devices.size() > 2 else pauser
	var presser := pauser if dropped == other else other
	_start(pauser)
	_unplug(dropped)
	_expect_missing(dropped, "during pause")
	_start(presser)
	await _ticks(2)
	_check(paused, "Start cannot resume while a pad is missing")
	await _replug(dropped)
	_check(pads.seat_device(dropped) == devices[dropped].id, "same seat back during pause")
	_check(paused and arena._pause._manual, "manual pause survives hotplug")
	_start(dropped)
	await _ticks(2)
	_check(not paused, "returned pad resumes")
	await _wait(.3)
	for seat: int in _humans():
		_quiet(seat, "after pause drop")
		await _assert_drivable(seat, "pause drop")
	await _wait(.5)
	# Drop first, then try to pause on top of the disconnect card.
	_unplug(dropped)
	_start(presser)
	await _replug(dropped)
	if paused:
		_start(presser)
		await _ticks(2)
	_check(not paused, "resume path after drop then Start")


func _pause_release() -> void:
	_stick(0, float(_f(0).facing))
	_button(0, &"guard", true)
	_button(1, &"guard", true)
	await _wait(.4)
	_start(0)
	_stick(0, 0)
	_button(0, &"guard", false)
	_tap(1, &"punch")
	await _wait(.2)
	_start(0)
	await _wait(.5)
	_check(not paused, "resumed")
	_quiet(0, "released while paused")
	_check(_f(1).action != &"punch", "press while paused does not fire", _f(1).action)
	_check(pads.is_pressed(1, &"guard"), "setup still held")
	_button(1, &"guard", false)
	await _wait(.4)
	_quiet(1, "held through pause then released")


# ------------------------------------------------------------- chaos

func _takeover() -> void:
	var toggler := 0
	if not await _give_prop(1):
		return
	# Xbox View toggles alone. PlayStation needs R3 plus Create.
	_stick(1, float(_f(1).facing))
	await _ticks(3)
	for round_index in 3:
		await _until_playing() # A CPU with the ball can knock somebody out.
		if devices[toggler].type == "ps5":
			_button(toggler, &"heavy", true)
		_tap(toggler, &"back")
		if devices[toggler].type == "ps5":
			_button(toggler, &"heavy", false)
		await _ticks(3)
		_check(1 in arena.bot_seats, "takeover to bot", [round_index, arena.bot_seats, paused, arena._reset_delay, arena.mode.carrier])
		_check(arena.mode.carrier == -1 or arena.mode.carrier == 1 and _f(1).holding_prop, "carry consistent under bot")
		_button(1, &"kick", true)
		_button(1, &"kick", false)
		await _wait(.5)
		await _until_playing()
		if devices[toggler].type == "ps5":
			_button(toggler, &"heavy", true)
		_tap(toggler, &"back")
		if devices[toggler].type == "ps5":
			_button(toggler, &"heavy", false)
		_stick(1, 0)
		await _ticks(3)
		_check(1 not in arena.bot_seats and arena._brains.is_empty(), "takeover back to human", round_index)
		_check(arena.mode.carrier == -1 or _f(arena.mode.carrier).holding_prop, "carry link sane")
		await _wait(.4)
		_quiet(1, "after takeover")
	_check(not paused, "takeover never pauses")
	await _wait(.5)
	await _assert_drivable(1, "takeover")


func _mash_start() -> void:
	var humans := _humans()
	_stick(0, float(_f(0).facing))
	_button(1, &"guard", true)
	await _ticks(3)
	for i in 120:
		_start(humans[rng.randi_range(0, humans.size() - 1)])
		_check(paused == (i % 2 == 0), "each Start toggles", i)
		if failed_cases.has(context):
			break
		if rng.randf() < .6:
			await _ticks(rng.randi_range(1, 3))
	_check(not paused, "even number of presses ends unpaused")
	_check(finished_count == 0, "mashing never ends the match")
	_stick(0, 0)
	_button(1, &"guard", false)
	await _wait(.5)
	for seat: int in humans:
		_quiet(seat, "after Start mash")
	await _assert_drivable(0, "Start mash")


func _mash_all() -> void:
	var held := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER,
			JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_GUIDE,
			JOY_BUTTON_TOUCHPAD, JOY_BUTTON_MISC1, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
	var axes := [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
	var seats := _pad_seats()
	for t in hz * 3:
		# Press everything, then re-hammer in a seeded order every tenth.
		if t % (hz / 10) == 0:
			var down := (t / (hz / 10)) % 2 == 0
			for seat: int in seats:
				var order := held.duplicate()
				for i in range(order.size() - 1, 0, -1):
					var j := rng.randi_range(0, i)
					var swap = order[i]
					order[i] = order[j]
					order[j] = swap
				for button: JoyButton in order:
					pads.simulate_button(devices[seat].id, button, down)
				for axis: JoyAxis in axes:
					pads.simulate_motion(devices[seat].id, axis, (1.0 if rng.randf() < .5 else -1.0) if down else 0.0)
		await physics_frame
		_sane("mash t%d" % t)
		if failed_cases.has(context):
			break
	_check(not paused and finished_count == 0, "combat mash neither pauses nor ends")
	# Start lands on top of everything, then the rest lifts while paused.
	for seat: int in seats:
		for button: JoyButton in held:
			pads.simulate_button(devices[seat].id, button, true)
	_start(seats[0])
	_check(paused, "Start over a full mash pauses")
	for seat: int in seats:
		for button: JoyButton in held:
			pads.simulate_button(devices[seat].id, button, false)
		for axis: JoyAxis in axes:
			pads.simulate_motion(devices[seat].id, axis, 0.0)
	_start(seats[0])
	await _ticks(2)
	_check(not paused, "resumes after full mash")
	_park_bots()
	# Let knockdowns, throws and any KO reset run out.
	await _wait(5.0)
	for seat: int in seats:
		_check(not pads.is_pressed(seat, &"guard") and not pads.is_pressed(seat, &"grab"), "router released", seat + 1)
		_quiet(seat, "after mash")
		_check(_f(seat).action == &"" or _f(seat).grip != null, "action finished", _state(seat))


func _sane(tag: String) -> void:
	for seat in arena.fighters.size():
		var fighter := arena.fighters[seat]
		var p := fighter.pelvis.global_position
		_check(p.is_finite() and absf(p.x) < 60.0 and p.y > -40.0 and p.y < 40.0, "fighter sane " + tag, [seat + 1, p])
		_check(fighter.pelvis.linear_velocity.length() < 60.0, "no physics explosion " + tag,
				[seat + 1, fighter.pelvis.linear_velocity])
		if fighter.carrying:
			_check(fighter.carrying != fighter and fighter.carrying.held_by == fighter, "carry link " + tag, seat + 1)


func _flip() -> void:
	var seats := _pad_seats()
	for t in hz * 4:
		for seat: int in seats:
			var side := 1.0 if (t + seat) % 2 == 0 else -1.0
			for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
				pads.simulate_motion(devices[seat].id, axis, side)
		await physics_frame
		_sane("flip t%d" % t)
		if failed_cases.has(context):
			break
	for seat: int in seats:
		for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
			pads.simulate_motion(devices[seat].id, axis, 0.0)
	await _wait(4.0)
	for seat: int in seats:
		_quiet(seat, "after flip")
		await _assert_drivable(seat, "stick flip")
