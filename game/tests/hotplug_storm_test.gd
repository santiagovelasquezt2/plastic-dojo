extends SceneTree
## Model physical cables separately from SDL indices. Exercise the real Pads
## autoload, pause signals and Godot motor API without loading a scene per case.

const Router := preload("res://scripts/input/pad_router.gd")
const Device := Router.Device
const Pause := preload("res://scripts/input/pad_pause.gd")
const MAIN := preload("res://scenes/main.tscn")
const SEED_VALUE := 0xC7155A
const SEQUENCES := 2048
const NAMES := [
	["PS5 Controller", "DualSense Wireless Controller", "Sony DualSense", ""],
	["Xbox Wireless Controller", "Xbox Series X Controller", "Xbox Controller", ""],
]
const GUID_BODY := ["4c050000e60c", "5e040000130b"]
var rng := RandomNumberGenerator.new()
var pads: Router
var cases := 0
var failures := 0
var context := ""


class Backend extends Router:
	var reports: Dictionary[int, Device] = {}
	var scans := 0

	func _enumerate() -> Dictionary[int, Device]:
		scans += 1
		return reports


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 16:
			printerr("[HOTPLUG] FAIL ", context, " ", what)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	rng.seed = SEED_VALUE
	pads = root.get_node("Pads")
	print("[HOTPLUG] %d Hz, seed %d" % [Engine.physics_ticks_per_second, SEED_VALUE])
	await _deferred_notifications()
	await _interfaces()
	_twins()
	_random_storms()
	await _screens()
	_clear()
	await process_frame
	if failures == 0:
		print("[HOTPLUG] PASS %d cases" % cases)
	else:
		printerr("[HOTPLUG] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _guid(family: int, usb: bool, revision := 0) -> String:
	return ("0300" if usb else "0500") + "0000" + GUID_BODY[family] + "0000%04x0000" % revision


func _deferred_notifications() -> void:
	context = "deferred enumeration"
	var backend := Backend.new()
	for id in 2:
		backend.reports[id] = Device.new(id, NAMES[id][0], _guid(id, false), {})
	backend._scan()
	for id in 2:
		_check(backend.join(id) == id, "original seats")
	backend._received_input = true
	backend._set_prompt(&"xbox")
	# By the first callback both indices already refer to the opposite pad.
	for id in 2:
		backend.reports[id] = Device.new(id, NAMES[1 - id][1], _guid(1 - id, true), {})
	for step in 150:
		backend._connection_changed(step % 2, step % 4 in [0, 3])
	await process_frame
	_check(backend.scans == 2 and backend.seat_device(0) == 1 and backend.seat_device(1) == 0,
			"one scan for reversed pairs, anonymous owners follow models")
	_check(backend.prompt_kind == &"xbox", "no transient keyboard prompt on swap")
	var old := backend._connected[0]
	old.held[&"guard"] = 1.0
	backend._connection_changed(0, true)
	await process_frame
	_check(backend._connected[0] == old and old.held.has(&"guard"), "duplicate connect is inert")
	backend.reports[0] = Device.new(0, NAMES[1][1], _guid(1, true), {})
	backend._connection_changed(0, true)
	backend._connection_changed(0, false)
	await process_frame
	_check(backend.seat_device(1) == 0 and old.held.is_empty(), "same index, real loss clears input")
	backend.reports.clear()
	backend._connection_changed(1, false)
	backend._connection_changed(0, true)
	await process_frame
	_check(not backend.has_pads() and backend.disconnected(0) and backend.disconnected(1),
			"stale connect with no live device creates no ghost")
	backend.free()


func _interfaces() -> void:
	context = "auxiliary interfaces and startup samples"
	var guid := _guid(0, false)
	for sensor in ["Motion Sensors", "Gyroscope", "Accel", "Touch Pad", "IMU", "Battery", "Charging Only"]:
		for raw in [false, true]:
			var label: String = "DualSense " + sensor
			pads.simulate_connect(0, "PS5 Controller" if raw else label, guid, 0, 0, "sony",
					"", label if raw else "DualSense")
			_tap(0, JOY_BUTTON_START)
			pads.simulate_motion(0, JOY_AXIS_LEFT_X, .88)
			_check(not pads.has_pads() and pads.join(0) < 0 and pads.prompt_kind == &"keyboard",
					"reject " + label)
	pads.simulate_connect(0, "")
	pads.simulate_connect(1, "DualSense", guid, 0, 0, "sony", "", "", 0)
	_tap(0, JOY_BUTTON_A)
	_tap(1, JOY_BUTTON_A)
	_check(not pads.has_pads() and pads.seat_device(0) < 0, "no identity or zero buttons")
	var settle_start := Engine.get_physics_frames()
	pads.simulate_connect(2, "", guid, 0, 0, "sony")
	_check(pads._connected[2]._settle_until == settle_start + Device._settle_ticks(),
			"startup settle uses fixed physics ticks")
	_check(pads.join(2) == 0 and not pads.seat_label(0).is_empty() and pads.device_kind(0) == &"playstation",
			"nameless pad classified by GUID")
	pads.simulate_motion(2, JOY_AXIS_TRIGGER_RIGHT, -1)
	pads.simulate_motion(2, JOY_AXIS_TRIGGER_RIGHT, 0)
	_check(not pads.is_pressed(0, &"pose"), "synthetic zero after signed rest")
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT]:
		pads.simulate_motion(2, axis, 0)
		pads.simulate_motion(2, axis, 1)
	for frame in 4:
		await process_frame
		for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT]:
			pads.simulate_motion(2, axis, 1)
		_check(pads.get_move(0) == Vector2.ZERO and pads.get_sweep(0) == Vector2.ZERO
				and not pads.is_pressed(0, &"pose"), "stuck reports stay quarantined until rest")
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT]:
		pads.simulate_motion(2, axis, 0)
		pads.simulate_motion(2, axis, 1)
	_check(pads.get_move(0) == Vector2.RIGHT and pads.get_sweep(0) == Vector2(0, -1)
			and pads.is_pressed(0, &"pose"), "independent neutral rearm")
	pads.simulate_disconnect(2)
	pads.simulate_connect(3, "DualSense", guid, 0, 0, "sony", "", "", -1, false)
	pads.simulate_motion(3, JOY_AXIS_LEFT_X, .9)
	_tap(3, JOY_BUTTON_GUIDE)
	_check(pads.disconnected(0) and not pads.has_pads(), "unmapped axis-only device cannot resume")
	_tap(3, JOY_BUTTON_START)
	_check(pads.seat_device(0) == 3 and not pads.is_pressed(0, &"pause"), "first mapped button proves input")
	pads.simulate_motion(3, JOY_AXIS_LEFT_Y, .78)
	for index in range(6, JOY_AXIS_MAX):
		pads.simulate_motion(3, index, .99)
	_check(pads.get_move(0) == Vector2.ZERO and pads.get_sweep(0) == Vector2.ZERO
			and not pads.is_pressed(0, &"pose"), "no stale or auxiliary axes after reconnection")
	pads.simulate_disconnect(3)
	pads.simulate_connect(4, "", "", 0, 0, "sony")
	_check(pads.seat_device(0) == 4 and pads.device_kind(0) == &"playstation"
			and pads.seat_label(0) == "DualSense", "serial-only wake keeps player and glyphs")
	pads.simulate_motion(4, JOY_AXIS_RIGHT_X, -.8)
	pads.simulate_motion(4, JOY_AXIS_TRIGGER_RIGHT, .6)
	_check(pads.get_sweep(0).is_zero_approx() and not pads.is_pressed(0, &"pose"), "wake noise")
	pads.simulate_disconnect(4)
	pads.simulate_connect(4, "DualShock 4", "", 0, 0, "sony")
	_check(pads.disconnected(0), "incompatible model cannot reuse a serial")
	_clear()


func _twins() -> void:
	context = "same unit, two buses"
	for family in 2:
		for reverse in [false, true]:
			for index in 2:
				var bus := 1 - index if reverse else index
				pads.simulate_connect(bus, NAMES[family][bus], _guid(family, bus == 1), 0, 0,
						"AA:BB:CC:12:34:56" if bus == 0 else "aabbcc123456")
				if index == 0:
					_check(pads.join(bus) == 0, "first endpoint")
					pads.rumble_preset(0, &"victory")
			_tap(0, JOY_BUTTON_A)
			_check(pads.pad_count() == 1 and pads.seat_device(0) == 1 and pads.join(0) < 0
					and pads.seat_device(1) < 0, "inactive BT endpoint cannot take P2")
			_check(Input.get_joy_vibration_strength(0).is_zero_approx(), "old motor stopped")
			pads.simulate_button(1, JOY_BUTTON_B, true)
			pads.simulate_connect(1, NAMES[family][1], _guid(family, true), 0, 0, "aabbcc123456")
			_check(pads.is_pressed(0, &"guard"), "same-ID duplicate preserves holds")
			pads.simulate_disconnect(1)
			pads.rumble_preset(0, &"hit")
			_check(pads.seat_device(0) == 0 and not pads.is_pressed(0, &"guard")
					and Input.get_joy_vibration_strength(0).length() > 0, "fallback to still-live BT")
			_clear()
	pads.simulate_connect(2, "DualSense", "BT", 0, 0, "", "stable")
	pads.join(2)
	pads.simulate_connect(3, "PS5 Controller", "USB", 0, 0, "", "stable")
	pads.simulate_disconnect(2)
	_check(pads.pad_count() == 1 and pads.seat_device(0) == 3, "path identifies twin, old index retires late")
	_clear()
	for order in [[5, 2], [2, 5]]:
		pads.simulate_connect(0, NAMES[0][1], _guid(0, true), 0, 0, "det_twin")
		pads.join(0)
		for id in order:
			pads.simulate_connect(id, NAMES[0][0], _guid(0, false), 0, 0, "det_twin")
		_check(pads._devices.keys() == [0, 2, 5], "sorted _devices before detach")
		pads.simulate_disconnect(0)
		_check(pads.seat_device(0) == 2, "deterministic twin fallback independent of attach order")
		_clear()


# Tokens 0/1 and 2/3 are the two owners' BT/USB endpoints. Tokens 4/5
# are same-model guests with conflicting serials. 6/7 spoof owner metadata
# on an auxiliary interface. The oracle uses only tokens and current indices.
func _snapshot(live: Dictionary) -> Dictionary[int, Device]:
	var reports: Dictionary[int, Device] = {}
	for id in live:
		var endpoint: int = live[id]
		var family := endpoint >> 1 if endpoint < 4 else endpoint % 2
		var usb := endpoint % 2 == 1
		var info := {"serial_number": "guest%d" % family if endpoint in [4, 5] else "pad%d" % family,
			"vendor_id": "1356" if family == 0 else "1118",
			"product_id": "3302" if family == 0 else "2835"}
		if endpoint == 6:
			info.raw_name = "DualSense Motion Sensors"
		elif endpoint == 7:
			info.button_count = 0
		reports[id] = Device.new(id, NAMES[family][rng.randi_range(0, 3)],
				_guid(family, usb, rng.randi_range(0, 3)), info)
	return reports


func _verify(live: Dictionary, pause: Pause, manual: bool) -> void:
	var missing := []
	var physical := int(4 in live.values()) + int(5 in live.values())
	for seat in 2:
		var usb: Variant = live.find_key(2 * seat + 1)
		var bt: Variant = live.find_key(2 * seat)
		var id: int = usb if usb != null else (bt if bt != null else -1)
		if id < 0:
			missing.append(seat)
		else:
			physical += 1
		_check(pads.seat_device(seat) == id and pads.disconnected(seat) == (id < 0)
				and pads.remembered_kind(seat) == [&"playstation", &"xbox"][seat], "reserved owner and bus")
		pads.rumble_preset(seat, &"hit")
		var motors := []
		for device in 8:
			if Input.get_joy_vibration_strength(device).length() > 0:
				motors.append(device)
		_check(motors == ([] if id < 0 else [id]), "motor follows only active endpoint")
		pads.stop_rumble(seat)
	_check(pads.pad_count() == physical and pads._devices.size() == live.size()
			and pads.remembered_kind(2) == &"" and pads.remembered_kind(3) == &"", "no duplicate or leaked seats")
	_check(pause._manual == manual and paused == (manual or not missing.is_empty()) and pause._missing.keys() == missing
			and pads.claim_seat == -1, "pause matches missing humans")
	for id in live:
		if live[id] >= 4:
			_check(pads.join(id, live[id] % 2) == -1, "stranger cannot take a reservation")


func _random_storms() -> void:
	var pause := Pause.new()
	root.add_child(pause)
	pause.check_reservations()
	for sequence in SEQUENCES:
		context = "sequence %d" % sequence
		var live := {0: 0, 1: 3}
		pads._reconcile(_snapshot(live))
		_check(pads.join(0) == 0 and pads.join(1) == 1, "reserve both humans")
		var manual := sequence % 128 == 0
		if manual:
			pause.pause()
		for step in 16:
			var id := rng.randi_range(0, 7)
			match rng.randi_range(0, 5):
				0: live.erase(id)
				1:
					# Swap two indices without any intermediate empty list.
					var other := rng.randi_range(0, 7)
					var before := live.duplicate()
					live.erase(id)
					live.erase(other)
					if before.has(id):
						live[other] = before[id]
					if before.has(other):
						live[id] = before[other]
				2: live.clear()
				_:
					var endpoint := rng.randi_range(0, 7)
					live.erase(live.find_key(endpoint))
					live[id] = endpoint
			context = "sequence %d step %d %s" % [sequence, step, live]
			pads._reconcile(_snapshot(live))
			_verify(live, pause, manual)
		# Both owners always wake on new indices, with the buses reversed.
		live = {6: 1, 2: 2}
		pads._reconcile(_snapshot(live))
		_verify(live, pause, manual)
		if manual:
			pause.resume()
		for seat in 2:
			pads.leave(seat)
		pads._reconcile({})
		_check(not paused and not pads.has_pads() and pads._devices.is_empty(), "clean teardown")
	pause.free()
	print("[HOTPLUG] %d seeded sequences" % SEQUENCES)


func _owner(seat: int, id: int, usb: bool) -> void:
	pads.simulate_connect(id, NAMES[seat][int(usb)], _guid(seat, usb), 0, 0, "owner%d" % seat)


func _burst(screen: String, playing: bool, manual := false) -> void:
	context = screen
	for step in 64:
		var seat := step % 2
		var id := pads.seat_device(seat)
		var next := seat + (2 if id < 2 else 0)
		pads.simulate_disconnect(id)
		_check(paused == playing and pads.disconnected(seat), "loss")
		pads.simulate_connect(id, "DualSense Gyro", _guid(0, true), 0, 0, "owner0")
		_tap(id, JOY_BUTTON_START)
		pads.simulate_disconnect(id)
		_owner(seat, next, step % 4 < 2)
		_check(paused == manual and pads.seat_device(seat) == next and pads.pad_count() == 2, "return")
		_tap(next, JOY_BUTTON_GUIDE)
		_tap(next, JOY_BUTTON_MISC1)
		_tap(next, JOY_BUTTON_TOUCHPAD)
		if step % 16 == 15:
			await process_frame
	_check(not pads.disconnected(0) and not pads.disconnected(1) and pads.claim_seat == -1, "both owners back")


func _screens() -> void:
	pads.match_hints = true
	var host := MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	_owner(0, 0, false)
	_owner(1, 1, true)
	_tap(0, JOY_BUTTON_START)
	_tap(0, JOY_BUTTON_A) # Multiplayer
	_tap(0, JOY_BUTTON_Y) # Players lobby
	_tap(1, JOY_BUTTON_A)
	host.menu.controllers.levels.assign([1, 2, 3, 4])
	await _burst("Players", false)
	_check(host.menu.controllers.players and host.front.menu_owner == 0, "lobby and host stable")
	_tap(0, JOY_BUTTON_START)
	var arena := host.get_node("GladeMatch")
	await _burst("opening hints", true)
	_check(arena.hud._hint_seconds > 0 and arena.hud._hint_seconds < 4 and arena.bot_seats == [2, 3],
			"opening window and bot seats intact")
	_tap(1, JOY_BUTTON_START)
	var remaining: float = arena.mode.remaining
	var hints: float = arena.hud._hint_seconds
	await _burst("manual pause", true, true)
	_check(paused and arena.mode.remaining == remaining and arena.hud._hint_seconds == hints,
			"match and hints stay frozen")
	pads.simulate_disconnect(0)
	pads.simulate_connect(0, "PS5 Controller", _guid(0, false), 0, 0, "stranger")
	_tap(0, JOY_BUTTON_A)
	_check(paused and arena.hud.controller.missing == 0 and pads.disconnected(0), "guest cannot hand off")
	_owner(0, 0, true)
	_check(paused and arena.hud.controller.missing == -1, "manual pause persists")
	_tap(0, JOY_BUTTON_START)
	arena.mode.remaining = .001
	for step in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if arena.hud.result >= 0:
			break
	await _burst("results", false)
	_check(arena.hud.result >= 0 and arena.hud.controller.visible and not arena.hud.controller.rematch,
			"results wait for host")
	_tap(0, JOY_BUTTON_A)
	pads.simulate_disconnect(1)
	for frame in 3:
		await process_frame
	var again := host.get_node_or_null("GladeMatch")
	_check(again != null and not is_instance_valid(arena) and paused and again.hud.controller.missing == 1,
			"loss between scenes pauses the new match")
	_owner(1, 1, false)
	await _burst("rematch", true)
	_check(not paused and again.bot_difficulty == [1, 2, 3, 4] and again.bot_seats == [2, 3],
			"rematch retains tiers and owners")
	host.free()
	pads.match_hints = false
