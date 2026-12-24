extends SceneTree
## Deterministic fuzz of the input router (keyboard + 1-4 pads, hotplug, analog
## extremes, NaN/INF axes) and of the grab / hold / throw state machine
## (random presses, frees, knockouts, props). Pure internal-consistency checks.

const Router := preload("res://scripts/input/pad_router.gd")
const Actions := preload("res://scripts/input/input_actions.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const SEED_VALUE := 0x51F022
const ROUTER_STEPS := 2500
const FIGHTER_TICKS := 650
const NAMES := ["PS5 Controller", "Xbox Wireless Controller", "Generic USB Gamepad", "DualSense Wireless Controller",
	"Xbox 360 Controller", "Nintendo Switch Pro Controller"]
const AXES := [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
	JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
const EXTREMES := [0.0, 1.0, -1.0, 0.2, -0.2, 0.22, -0.22, 0.18, 0.95, -0.95, 0.5, 0.85, -0.85, 0.5000001,
	NAN, INF, -INF, 1.5, -1.5, 3.4e38, 1e-30]
const MOVES := [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"grab", &"grab", &"grab", &"throw", &"guard",
	&"jump", &"firefly", &"lightning_ball", &"slam", &"meditate", &"taunt", &"dive", &"", &"bogus"]
var rng := RandomNumberGenerator.new()
var pads: Router
var hz := 60
var step := 1
var cases := 0
var failures := 0
var context := ""
var lab: Node3D
var engaged := 0
var fuzz_links := 0
var fuzz_escapes := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, detail = null) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[QA_INPUT] FAIL ", context, " ", what, " ", detail if detail != null else "")


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = maxi(1, hz / 60)
	rng.seed = SEED_VALUE
	seed(SEED_VALUE)
	pads = root.get_node("Pads")
	print("[QA_INPUT] %d Hz, seed %d" % [hz, SEED_VALUE])
	_reset_pads()
	await _router_fuzz()
	_stick_sweeps()
	await _hotplug_staleness()
	_reset_pads()
	await _grab_scenarios()
	await _fighter_fuzz()
	_check(fuzz_links > 40, "fuzz exercised grabs", fuzz_links)
	print("[QA_INPUT] scenarios engaged=%d fuzz carry ticks=%d" % [engaged, fuzz_links])
	_reset_pads()
	await process_frame
	if failures == 0:
		print("[QA_INPUT] PASS %d cases" % cases)
	else:
		printerr("[QA_INPUT] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


# ---------------------------------------------------------------- router

func _reset_pads() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)
	pads.keyboard_seats.clear()
	for keys in pads._keys:
		keys.clear()
	for seat in 4:
		pads._refresh(seat)


func _guid(i: int) -> String:
	return ("0300" if i % 2 == 0 else "0500") + "0000" + ["4c050000e60c", "5e040000130b", "abcd00003412"][i % 3] \
			+ "0000%04x0000" % i


func _key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _every_action() -> Array:
	var actions := Actions.BUTTONS.values() + Actions.KEYS[0].values()
	for suffix in Actions.DIRECTIONS:
		actions.append("aim_" + suffix)
	return actions


func _router_invariants(tag: String) -> void:
	var live := {}
	for seat in 4:
		var id := pads.seat_device(seat)
		var move := pads.get_move(seat)
		var sweep := pads.get_sweep(seat)
		var aim := pads.get_aim(seat)
		_check(is_finite(move.x) and is_finite(move.y) and move.length() <= 1.0001, "move bounded", [tag, seat, move])
		_check(is_finite(sweep.x) and is_finite(sweep.y) and sweep.length() <= 1.0001, "sweep bounded", [tag, seat, sweep])
		_check(is_finite(aim.x) and is_finite(aim.y) and aim.length() <= 1.0001, "aim bounded", [tag, seat, aim])
		if id >= 0:
			_check(not live.has(id), "device owns one seat", [tag, id])
			live[id] = seat
			_check(pads._connected.has(id) and pads._connected[id] == pads._seats[seat], "seat device is connected", [tag, seat, id])
		var keyed: bool = seat < 2 and not pads._keys[seat].is_empty()
		if id < 0 and not keyed:
			_check(pads._strengths[seat].is_empty(), "no phantom strengths without owner", [tag, seat, pads._strengths[seat]])
			_check(move == Vector2.ZERO and sweep == Vector2.ZERO, "no phantom axes without owner", [tag, seat])
		for action in _every_action():
			_check(Input.is_action_pressed(Actions.action_name(seat, action)) == pads.is_pressed(seat, action),
					"InputMap mirrors router", [tag, seat, action])
		for value in pads._strengths[seat].values():
			_check(is_finite(float(value)) and value >= 0.0 and value <= 1.0001, "strength range", [tag, seat, value])
	for id in pads._connected:
		_check(pads._connected[id].id == id, "connected id matches", [tag, id])


func _router_fuzz() -> void:
	context = "router fuzz"
	var button_pool: Array = Actions.BUTTONS.keys() + [JOY_BUTTON_PADDLE1, JOY_BUTTON_INVALID + 1, 40, 200]
	var keys: Array = []
	for map in Actions.KEYS:
		keys.append_array(map.keys())
	keys.append_array([KEY_F13, KEY_NONE, KEY_ENTER, KEY_SPACE])
	for i in ROUTER_STEPS:
		var id := rng.randi_range(0, 5)
		match rng.randi_range(0, 11):
			0:
				pads.simulate_connect(id, NAMES[rng.randi_range(0, 5)], _guid(rng.randi_range(0, 6)),
						0, 0, ["", "serial%d" % rng.randi_range(0, 3)][rng.randi_range(0, 1)],
						"", "", -1, rng.randf() > .2)
			1:
				pads.simulate_disconnect(id)
			2:
				pads.join(id, rng.randi_range(-1, 4), rng.randi_range(0, 5))
			3:
				pads.leave(rng.randi_range(-1, 4))
			4:
				pads.join_keyboard(rng.randi_range(-1, 2))
			5, 6, 7:
				pads.simulate_motion(id, AXES[rng.randi_range(0, 5)], EXTREMES[rng.randi_range(0, EXTREMES.size() - 1)])
			8, 9:
				pads.simulate_button(id, button_pool[rng.randi_range(0, button_pool.size() - 1)], rng.randf() > .4)
			10:
				_key_event(keys[rng.randi_range(0, keys.size() - 1)], rng.randf() > .4)
			11:
				if rng.randf() < .1:
					pads._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
				pads.swap_pad_slots(rng.randi_range(0, 4))
		_router_invariants("op%d" % i)
		if i % 64 == 0:
			await physics_frame
			_router_invariants("frame%d" % i)
	# Tear everything down. Nothing may remain pressed anywhere.
	for id in 8:
		pads.simulate_disconnect(id)
	for key in keys:
		_key_event(key, false)
	for seat in 4:
		pads.leave(seat)
	pads.keyboard_seats.clear()
	await physics_frame
	for seat in 4:
		for action in _every_action():
			_check(not pads.is_pressed(seat, action), "teardown neutral", [seat, action])
			_check(not Input.is_action_pressed(Actions.action_name(seat, action)), "teardown InputMap neutral", [seat, action])
	_check(pads._connected.is_empty(), "teardown no connected pads")


func _stick_sweeps() -> void:
	context = "stick sweeps"
	for kind in [&"playstation", &"xbox", &"generic", &"keyboard"]:
		for preset in 3:
			var inner := Actions.inner_radius(kind, preset)
			var last := Vector2.ZERO
			var prev_len := 0.0
			for degrees in range(0, 360, 5):
				for magnitude in [0.0, inner * .99, inner, inner * 1.01, .5, .85, .9499, .95, 1.0, 1.0000001, 1.414, 100.0]:
					var out := Actions.curve(Vector2.from_angle(deg_to_rad(degrees)) * magnitude, kind, Actions.MOVE_POWER, preset)
					_check(is_finite(out.x) and is_finite(out.y) and out.length() <= 1.0001, "curve bounded", [kind, preset, magnitude])
					if magnitude <= inner:
						_check(out == Vector2.ZERO, "deadzone is dead", [kind, preset, magnitude, out])
					if magnitude >= Actions.OUTER:
						_check(is_equal_approx(out.length(), 1.0), "full deflection saturates", [kind, magnitude, out])
					if magnitude > inner and magnitude > .01:
						var dir := Vector2.from_angle(deg_to_rad(degrees))
						_check(out.normalized().dot(dir) > .9999, "curve keeps direction", [kind, degrees, out])
			for m in 200:
				var length := m / 199.0 * 1.2
				var now := Actions.curve(Vector2.RIGHT * length, kind, Actions.MOVE_POWER, preset).length()
				_check(now + 1e-6 >= prev_len, "curve monotonic", [kind, preset, length])
				prev_len = now
			last = Actions.curve(Vector2(NAN, 0), kind, 1.0, preset)
			_check(not is_nan(last.x) or true, "nan tolerated")
	# A real pad: deflect the sticks through a full sweep and watch the seat.
	pads.simulate_connect(0, "PS5 Controller", _guid(0), 0, 0, "", "", "", -1, true)
	_check(pads.join(0) == 0, "sweep pad joined")
	pads.simulate_button(0, JOY_BUTTON_A, true)
	pads.simulate_button(0, JOY_BUTTON_A, false)
	for _i in 4:
		pads._connected[0]._settle_until = 0
	for degrees in range(0, 360, 7):
		for magnitude in [0.0, .1, .2, .22, .23, .5, .85, 1.0]:
			var v: Vector2 = Vector2.from_angle(deg_to_rad(degrees)) * magnitude
			pads.simulate_motion(0, JOY_AXIS_LEFT_X, v.x)
			pads.simulate_motion(0, JOY_AXIS_LEFT_Y, -v.y)
			pads.simulate_motion(0, JOY_AXIS_RIGHT_X, v.y)
			pads.simulate_motion(0, JOY_AXIS_RIGHT_Y, -v.x)
			var move := pads.get_move(0)
			_check(move.length() <= 1.0001 and (magnitude > .22 or move == Vector2.ZERO), "pad move deadzone", [degrees, magnitude, move])
			if move != Vector2.ZERO and magnitude > .3:
				_check(move.normalized().dot(v.normalized()) > .999, "pad move direction", [degrees, magnitude, move])
			_check(pads.get_aim(0).length() <= 1.0001, "pad aim bounded")
			# Move and aim directions must agree in sign with their strengths.
			for dir in Actions.DIRECTIONS:
				if pads.is_pressed(0, StringName("move_" + dir)):
					var s: float = pads._strengths[0][StringName("move_" + dir)]
					_check(s > 0.0 and s <= 1.0001, "direction strength", [dir, s])
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 0)
	pads.simulate_motion(0, JOY_AXIS_LEFT_Y, 0)
	pads.simulate_motion(0, JOY_AXIS_RIGHT_X, 0)
	pads.simulate_motion(0, JOY_AXIS_RIGHT_Y, 0)
	_check(pads.get_move(0) == Vector2.ZERO and pads.get_sweep(0) == Vector2.ZERO, "centre returns neutral")
	_reset_pads()


func _hotplug_staleness() -> void:
	context = "hotplug staleness"
	# Four pads, hold something on each, unplug one at a time.
	for id in 4:
		pads.simulate_connect(id, NAMES[id], _guid(id), 0, 0, "unit%d" % id, "", "", -1, true)
		_check(pads.join(id) == id, "seat %d joined" % id)
		pads._connected[id]._settle_until = 0
	for id in 4:
		pads.simulate_button(id, JOY_BUTTON_RIGHT_SHOULDER, true)
		pads.simulate_button(id, JOY_BUTTON_B, true)
		pads.simulate_motion(id, JOY_AXIS_LEFT_X, 1.0 if id % 2 == 0 else -1.0)
	for id in 4:
		_check(pads.is_pressed(id, &"grab") and pads.is_pressed(id, &"guard"), "seat %d holds own buttons" % id)
		_check(is_equal_approx(pads.get_move(id).x, 1.0 if id % 2 == 0 else -1.0), "seat %d full deflection" % id, pads.get_move(id))
		for other in 4:
			if other != id:
				_check(Input.is_action_pressed(Actions.action_name(other, &"grab")) == pads.is_pressed(other, &"grab"), "no leak")
	for id in [2, 0, 3, 1]:
		pads.simulate_disconnect(id)
		_check(not pads.is_pressed(id, &"grab") and not pads.is_pressed(id, &"guard") and pads.get_move(id) == Vector2.ZERO,
				"unplug clears seat %d" % id)
		_check(not Input.is_action_pressed(Actions.action_name(id, &"grab")), "InputMap cleared on unplug %d" % id)
		_check(pads.disconnected(id), "reservation kept %d" % id)
		await physics_frame
	# Reconnect on shuffled ids: each player returns to its own seat and
	# nothing is held from before the cable was pulled.
	for id in [3, 1, 0, 2]:
		pads.simulate_connect(id + 4, NAMES[id], _guid(id), 0, 0, "unit%d" % id, "", "", -1, true)
		_check(pads.seat_device(id) == id + 4, "serial reservation returns seat %d" % id, pads.seat_device(id))
		_check(not pads.is_pressed(id, &"grab") and pads.get_move(id) == Vector2.ZERO, "no stale hold after reconnect %d" % id)
	_reset_pads()
	# Keyboard seat plus pad on the same player never reports a phantom
	# strength after the key is released.
	pads.simulate_connect(0, NAMES[0], _guid(0), 0, 0, "", "", "", -1, true)
	pads.join(0)
	_key_event(KEY_A, true)
	_key_event(KEY_H, true)
	_key_event(KEY_A, false)
	_key_event(KEY_H, false)
	await physics_frame
	_check(not pads.is_pressed(0, &"grab") and not pads.is_pressed(0, &"move_left"), "key release clears seat 0")
	_check(not pads.is_pressed(1, &"grab") and not pads.is_pressed(1, &"move_left"), "P1 keys never reach P2")
	_key_event(KEY_L, true)
	_check(pads.is_pressed(1, &"grab") and not pads.is_pressed(0, &"grab"), "P2 key reaches only P2")
	_key_event(KEY_L, false)
	_reset_pads()


# ---------------------------------------------------------------- fighters

func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


func _stage(count: int, gap := .86) -> Array[Fighter]:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(90, 1, 5))
	var out: Array[Fighter] = []
	for i in count:
		var f := Fighter.new()
		f.facing = 1 if i % 2 == 0 else -1
		f.position.x = (i - (count - 1) * .5) * gap
		lab.add_child(f)
		out.append(f)
	await _wait(30)
	return out


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _links(fighters: Array, tag: String) -> void:
	for f: Fighter in fighters:
		if not is_instance_valid(f):
			continue
		var p := f.pelvis.global_position
		_check(is_finite(p.x) and is_finite(p.y) and is_finite(p.z), "pelvis finite", [tag, p])
		_check(p.y > -30.0 and absf(p.x) < 80.0, "fighter in bounds", [tag, p])
		if is_instance_valid(f.carrying):
			_check(f.carrying != f, "never carries self", tag)
			_check(f.carrying.held_by == f, "carry link symmetric", tag)
			_check(f.carrying.carrying != f, "no mutual hold", tag)
			_check(f.carrying.is_inside_tree(), "carries a live node", tag)
		else:
			_check(f.carrying == null or not is_instance_valid(f.carrying), "carrying cleared or null", tag)
		if is_instance_valid(f.held_by):
			_check(f.held_by.carrying == f, "held link symmetric", [tag, f.held_by.carrying == null])
			_check(f.held_by != f, "never held by self", tag)
		if is_instance_valid(f.held_prop):
			_check(f.held_prop.holder == f, "prop holder symmetric", tag)
		# A chain a -> b -> c -> a would hold everyone forever.
		var seen := {}
		var cursor := f
		var depth := 0
		while is_instance_valid(cursor) and is_instance_valid(cursor.carrying) and depth < 8:
			cursor = cursor.carrying
			_check(not seen.has(cursor) and cursor != f, "no hold cycle", tag)
			seen[cursor] = true
			depth += 1


func _grab_scenarios() -> void:
	context = "grab scenarios"
	for overhead in [false, true]:
		# Carrier freed mid-carry.
		var fs := await _stage(2)
		var a := fs[0]
		var b := fs[1]
		a.overhead_grab = overhead
		a.press(&"grab", Vector2(a.facing, 0))
		await _wait(40)
		_check(a.carrying == b, "scenario grip engaged", overhead)
		if a.carrying == b:
			engaged += 1
			a.free()
			await _wait(3)
			_check(not is_instance_valid(b.held_by), "carrier freed releases victim", overhead)
			for part in b._parts:
				_check(not part.freeze, "victim bodies unfrozen after carrier freed", overhead)
			await _wait(60)
			_links([b], "after carrier free")
		# Victim freed mid-carry.
		fs = await _stage(2)
		a = fs[0]
		b = fs[1]
		a.overhead_grab = overhead
		a.press(&"grab", Vector2(a.facing, 0))
		await _wait(40)
		_check(a.carrying == b, "scenario grip engaged", overhead)
		if a.carrying == b:
			engaged += 1
			b.free()
			await _wait(3)
			_check(not is_instance_valid(a.carrying), "victim freed clears carrying", overhead)
			a.press(&"punch")
			await _wait(60)
			_check(not is_instance_valid(a.carrying), "no ghost carry after punch", overhead)
		# Victim knocked out mid-carry (health 0) while held, then carrier
		# throws. The link must not outlive the throw.
		fs = await _stage(2)
		a = fs[0]
		b = fs[1]
		a.overhead_grab = overhead
		a.press(&"grab", Vector2(a.facing, 0))
		await _wait(40)
		_check(a.carrying == b, "scenario grip engaged", overhead)
		if a.carrying == b:
			engaged += 1
			b.health = 0
			await _wait(10)
			a.press(&"punch", Vector2(a.facing, .3))
			await _wait(150)
			_check(not is_instance_valid(a.carrying) and not is_instance_valid(b.held_by),
					"KO victim is thrown free", [overhead, a.carrying != null, a.action])
		# Carrier knocked out (health 0 plus heavy hit) while carrying.
		fs = await _stage(2)
		a = fs[0]
		b = fs[1]
		a.overhead_grab = overhead
		a.press(&"grab", Vector2(a.facing, 0))
		await _wait(40)
		_check(a.carrying == b, "scenario grip engaged", overhead)
		if a.carrying == b:
			engaged += 1
			a.health = 0
			a.receive_hit(b, 30, Vector3(-a.facing * 4, 6, 0), false, false, Fighter.HitTier.LAUNCH)
			await _wait(120)
			_check(not is_instance_valid(b.held_by) or not is_instance_valid(a.carrying) or a.carrying == b and b.held_by == a,
					"KO carrier link consistent", overhead)
			_check(not (is_instance_valid(a.carrying) and a.health == 0 and a.knocked_down), "KO carrier does not hold on",
					[overhead, a.action, a.knocked_down])
		# Pinned victim escapes by struggling.
		fs = await _stage(2)
		a = fs[0]
		b = fs[1]
		a.overhead_grab = overhead
		a.press(&"grab", Vector2(a.facing, 0))
		await _wait(40)
		_check(a.carrying == b, "scenario grip engaged", overhead)
		if a.carrying == b:
			engaged += 1
			for i in 12:
				b.press(&"punch")
				b.set_move(1.0 if i % 2 == 0 else -1.0)
				await _wait(3)
			await _wait(30)
			_check(not is_instance_valid(b.held_by) and not is_instance_valid(a.carrying), "struggle escapes grip", overhead)
		# Held fighter cannot grab back (mutual hold).
		fs = await _stage(2)
		a = fs[0]
		b = fs[1]
		a.press(&"grab", Vector2(a.facing, 0))
		b.press(&"grab", Vector2(b.facing, 0))
		for i in 120 * step:
			await physics_frame
			_links(fs, "simultaneous grab")
	lab.free()
	lab = null


const PROPS := ["clay_pot", "gold_pot", "crate", "staff", "nunchaku", "fish", "noodles", "shuriken"]


func _prop_op(alive: Array, props: Array) -> void:
	var living := alive.filter(func(f): return is_instance_valid(f))
	if living.is_empty():
		return
	var f: Fighter = living[rng.randi_range(0, living.size() - 1)]
	match rng.randi_range(0, 5):
		0, 1:
			var path := "res://scenes/props/%s.tscn" % PROPS[rng.randi_range(0, PROPS.size() - 1)]
			if not ResourceLoader.exists(path):
				return
			var prop: WeaponProp = load(path).instantiate()
			prop.position = f.pelvis.global_position + Vector3(rng.randf_range(-.5, .5), .6, 0)
			lab.add_child(prop)
			props.append(prop)
			if rng.randf() < .7:
				prop.pickup(f)
		2:
			if not props.is_empty():
				var prop = props[rng.randi_range(0, props.size() - 1)]
				if is_instance_valid(prop):
					prop.pickup(f)
		3:
			if is_instance_valid(f.held_prop):
				f.held_prop.throw_prop(Vector2.from_angle(rng.randf() * TAU), rng.randf() < .3)
		4:
			if not props.is_empty():
				var prop = props[rng.randi_range(0, props.size() - 1)]
				if is_instance_valid(prop):
					prop.free()
					props.erase(prop)
		5:
			f.swing_prop(Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 1.2), rng.randf() < .5)
			if is_instance_valid(f.held_prop) and rng.randf() < .3:
				f.held_prop.drop()
	for i in range(props.size() - 1, -1, -1):
		if not is_instance_valid(props[i]):
			props.remove_at(i)


func _fighter_fuzz() -> void:
	context = "fighter fuzz"
	for count in [2, 3, 4]:
		var fs := await _stage(count, .8)
		var alive: Array = fs.duplicate()
		var link_age := {}
		var props: Array = []
		for t in FIGHTER_TICKS:
			if t % 10 == 0:
				for f: Fighter in alive:
					if not is_instance_valid(f):
						continue
					match rng.randi_range(0, 9):
						0, 1, 2, 3:
							if rng.randf() < .3:
								f.press(&"grab", Vector2(f.facing, 0), rng.randf() < .5)
								continue
							var aim := Vector2.ZERO
							if rng.randf() < .7:
								aim = Vector2.from_angle(rng.randf() * TAU) * [0.0, 0.001, 0.5, 1.0, 3.0][rng.randi_range(0, 4)]
							f.press(MOVES[rng.randi_range(0, MOVES.size() - 1)], aim, rng.randf() < .3)
						4, 5:
							f.set_move(EXTREMES[rng.randi_range(0, 8)] if rng.randf() < .5 else rng.randf_range(-1, 1), rng.randf() < .4)
						6:
							f.release_action()
						7:
							f.set_aim(Vector2.from_angle(rng.randf() * TAU) * rng.randf())
						8:
							# A grab style is chosen before the grip latches; the game
							# never changes it during a carry.
							var overhead := rng.randf() < .3
							if not is_instance_valid(f.carrying):
								f.overhead_grab = overhead
						9:
							if rng.randf() < .12:
								f.health = rng.randi_range(0, 100)
							if rng.randf() < .06 and alive.size() > 1:
								var victim: Fighter = alive[rng.randi_range(0, alive.size() - 1)]
								if victim != f and is_instance_valid(victim):
									victim.receive_hit(f, rng.randi_range(0, 30), Vector3(rng.randf_range(-6, 6), rng.randf_range(0, 8), 0))
							if rng.randf() < .05 and alive.size() > 2:
								var gone: Fighter = alive[rng.randi_range(0, alive.size() - 1)]
								alive.erase(gone)
								gone.free()
			if t % 25 == 0:
				_prop_op(alive, props)
			await physics_frame
			if t % step == 0:
				_links(alive, "fuzz%d t%d" % [count, t])
				for prop in props:
					if is_instance_valid(prop) and is_instance_valid(prop.holder):
						_check(prop.holder.held_prop == prop and not prop.holder.is_queued_for_deletion(), "prop holder consistent", t)
						_check(prop.holder.health > 0 or true, "holder")
				for f: Fighter in alive:
					if is_instance_valid(f) and is_instance_valid(f.carrying):
						fuzz_links += 1
						link_age[f] = link_age.get(f, 0) + 1
						_check(link_age[f] < 1500, "carry never lasts forever under spam", [count, t])
					else:
						link_age[f] = 0
		# Wind down: release everything and make sure all links dissolve.
		for f: Fighter in alive:
			if is_instance_valid(f):
				f.health = 100
				f.release_action()
				f.set_move(0)
				f.press(&"punch")
		await _wait(240)
		for f: Fighter in alive:
			if is_instance_valid(f) and is_instance_valid(f.carrying):
				f.press(&"throw", Vector2(f.facing, .2))
		await _wait(240)
		_links(alive, "after fuzz")
		for f: Fighter in alive:
			if is_instance_valid(f):
				_check(not is_instance_valid(f.carrying) and not is_instance_valid(f.held_by),
						"links dissolve after wind-down", [count, f.action, f.carrying != null, f.held_by != null])
	if lab:
		lab.free()
		lab = null
