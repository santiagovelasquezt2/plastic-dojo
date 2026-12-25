extends SceneTree
## Enumerate mixed fleets in memory. Exercise real event dispatch, the Players
## panel and a match separately so the matrix needs no scene reloads.

const Router := preload("res://scripts/input/pad_router.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Glyphs := Prompts.Glyphs
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const MAIN := preload("res://scenes/main.tscn")
# Family, Bluetooth name, USB name, little-endian SDL vendor and product,
# face labels in physical south/east/west/north order, inner radius.
const MODELS := [
	[&"playstation", "PS5 Controller", "DualSense Wireless Controller", "4c050000e60c",
		["Cross", "Circle", "Square", "Triangle"], .22],
	[&"playstation", "DualShock 4 Wireless Controller", "PS4 Controller", "4c050000cc09",
		["Cross", "Circle", "Square", "Triangle"], .22],
	[&"xbox", "Xbox Wireless Controller", "Xbox Series X Controller", "5e040000130b",
		["A", "B", "X", "Y"], .18],
	[&"xbox", "Xbox 360 Controller", "Microsoft X-Box 360 pad", "5e0400008e02",
		["A", "B", "X", "Y"], .18],
	[&"generic", "Controller", "USB Gamepad", "abcd00003412",
		["Button 1", "Button 2", "Button 3", "Button 4"], .20],
	[&"switch", "Nintendo Switch Pro Controller", "Switch Pro Controller", "7e0500000920",
		["B", "A", "Y", "X"], .20],
]
var pads: Router
var cases := 0
var failures := 0


class Recorder extends Router:
	var motors: Array[int] = []

	func _start_joy_vibration(id: int, _weak: float, _strong: float, _duration: float) -> void:
		motors.append(id)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[MIXED] FAIL ", reason)


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	print("[MIXED] Physics %d Hz" % Engine.physics_ticks_per_second)
	pads.swap_confirm_back = false
	pads.deadzone = 0
	if "--review" in OS.get_cmdline_user_args():
		await _review()
	else:
		_classification()
		_matrix()
		_identity()
		_bindings()
		await _mixed_match()
	_clear()
	await process_frame
	if failures == 0:
		print("[MIXED] PASS %d cases" % cases)
	else:
		printerr("[MIXED] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)
	pads.deadzone = 0
	pads.swap_confirm_back = false
	pads.match_hints = false


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _connect(router: Router, id: int, model: Array, usb: int, serial := "") -> void:
	var guid := ("03000000" if usb else "05000000") + str(model[3]) + "000000010000"
	router.simulate_connect(id, model[1 + usb], guid, 0, 0, serial)


func _classification() -> void:
	for model in MODELS:
		for usb in 2:
			_check(Router.classify(model[1 + usb]) == model[0], model[1 + usb])
	var names := {
		&"playstation": ["DualSense Edge", "Sony Interactive Entertainment DualSense Wireless Controller",
				"PS5 Controller", "Sony Interactive Entertainment Wireless Controller"],
		&"xbox": ["Xbox One Controller", "Xbox Wireless Controller", "Controller (XBOX 360 For Windows)",
				"Microsoft X-Box One pad", "XInput Gamepad"],
		&"switch": ["Nintendo Switch Pro Controller", "Joy-Con (L)"],
		&"generic": ["Controller", "Wireless Controller", "HID-compliant game controller"],
	}
	var stub := Recorder.new()
	for family in names:
		for label in names[family]:
			stub.simulate_connect(6, "Controller", "", 0, 0, "", "", label)
			_check(stub.join(6) == 0 and stub.device_kind(0) == family, "raw name " + label)
			stub.leave(0)
			stub.simulate_disconnect(6)
	stub.free()


func _capture(filename: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://../compare/controllers").simplify_path()
	_check(shot != null and shot.save_png(dir.path_join(filename + ".png")) == OK, filename)


func _review() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "review requires a graphical renderer")
		return
	var host := MAIN.instantiate()
	root.add_child(host)
	host.menu.controllers.open(true)
	_connect(pads, 3, MODELS[0], 0)
	_connect(pads, 1, MODELS[2], 1)
	_connect(pads, 2, MODELS[4], 0)
	pads.join_keyboard(0)
	_tap(3, JOY_BUTTON_A)
	_tap(1, JOY_BUTTON_A)
	_tap(2, JOY_BUTTON_A)
	_check(pads.seat_kinds == [&"keyboard", &"playstation", &"xbox", &"generic"], "review lobby")
	await _capture("mixed_lobby_ps5_xbox")
	_tap(1, JOY_BUTTON_START)
	# Opt in for this review frame only. Leave the user's input.cfg untouched.
	pads.match_hints = true
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	# Wait for the opening clock so the capture also checks its clearance.
	for tick in Engine.physics_ticks_per_second + 3:
		await physics_frame
	await _capture("mixed_hud_prompts")
	host.free()


# Base-12 digits give every ordered seat lineup, including repeated models,
# repeated transports and all four seats filled with indistinguishable pads.
# Vary the order of physical IDs independently of the order of joining.
func _matrix() -> void:
	var stub := Recorder.new()
	var fleets := 0
	for count in range(1, 5):
		var variants := MODELS.size() * 2
		var orders := _orders(range(count))
		for index in int(pow(variants, count)):
			var order: Array = orders[index % orders.size()]
			var code := index
			var fleet := []
			for seat in count:
				fleet.append(code % variants)
				code = floori(float(code) / variants)
			for id in count:
				var spec: int = fleet[order.find(id)]
				_connect(stub, id, MODELS[spec >> 1], spec & 1, "unit%d" % id)
			var context := "fleet %s order %s" % [fleet, order]
			stub.swap_confirm_back = index % 2 == 1
			for seat in count:
				var id: int = order[seat]
				var spec: int = fleet[seat]
				var model: Array = MODELS[spec >> 1]
				_check(stub.seat_device(seat) == -1 and stub.join(id) == seat, context + " join")
				_check(stub.seat_label(seat) == model[1 + (spec & 1)], context + " name")
				_verify_seat(stub, seat, id, model, context)
			for id in count:
				stub.simulate_disconnect(id)
			for seat in count:
				stub.rumble_preset(seat, &"hit")
				_check(stub.disconnected(seat) and stub.motors.is_empty(), context + " disconnected")
			# Same or reverse arrival order. Reverse the IDs and switch transports.
			for i in count:
				var id := i if index % 2 else count - 1 - i
				var spec: int = fleet[order.find(id)]
				_connect(stub, count - 1 - id, MODELS[spec >> 1], 1 - (spec & 1), "unit%d" % id)
			for seat in count:
				var spec: int = fleet[seat]
				_verify_seat(stub, seat, count - 1 - order[seat], MODELS[spec >> 1], context)
				stub.leave(seat)
			for id in count:
				stub.simulate_disconnect(id)
			fleets += 1
	stub.swap_confirm_back = false
	stub.free()
	_check(fleets == 22620, "all 12 + 144 + 1728 + 20736 lineups")
	print("[MIXED] %d seat lineups" % fleets)


func _orders(ids: Array) -> Array:
	if ids.size() < 2:
		return [ids]
	var orders := []
	for id in ids:
		var rest := ids.duplicate()
		rest.erase(id)
		for tail in _orders(rest):
			orders.append([id] + tail)
	return orders


func _verify_seat(stub: Recorder, seat: int, id: int, model: Array, context: String) -> void:
	var kind := Prompts.kind_for(stub, seat)
	_check(stub.seat_device(seat) == id and stub.device_kind(seat) == model[0]
			and kind == model[0] and stub.seat_kinds[seat] == kind, context + " identity")
	var items := Prompts.row(stub, &"slot", seat)
	for i in 2:
		var expected: String = model[4][i ^ int(stub.swap_confirm_back)]
		_check(Glyphs.label(kind, items[i][0]) == expected, context + " slot glyph")
	stub.rumble_preset(seat, &"throw")
	_check(stub.motors == [id], context + " rumble")
	stub.motors.clear()


func _bindings() -> void:
	var faces := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]
	var actions := [&"jump", &"guard", &"punch", &"kick"]
	var arrows := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT]
	for model in MODELS:
		for usb in 2:
			for swap in [false, true]:
				pads.swap_confirm_back = swap
				_connect(pads, 5, model, usb)
				var reason: String = model[1 + usb]
				var confirm := JOY_BUTTON_B if swap else JOY_BUTTON_A
				var cancel := JOY_BUTTON_A if swap else JOY_BUTTON_B
				for button in [cancel, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE,
						JOY_BUTTON_MISC1, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_MISC2]:
					_tap(5, button)
					_check(pads.seat_device(0) == -1, reason + " stray button")
				_tap(5, confirm)
				_check(pads.seat_device(0) == 5, reason + " confirm")
				var kind := pads.device_kind(0)
				for i in 4:
					pads.simulate_button(5, faces[i], true)
					_check(pads.is_pressed(0, actions[i]) and not pads.is_pressed(1, actions[i]), reason + " action")
					_check(Glyphs.label(kind, Prompts.button(pads, actions[i], 0)) == model[4][i], reason + " face")
					pads.simulate_button(5, faces[i], false)
					pads.simulate_button(5, arrows[i], true)
					_check(pads.get_move(0) == [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT][i],
							reason + " d-pad in world coordinates")
					pads.simulate_button(5, arrows[i], false)
				for preset in 3:
					pads.deadzone = preset
					var radius: float = model[5] + [0.0, .08, -.08][preset]
					pads.simulate_motion(5, JOY_AXIS_LEFT_X, radius - .01)
					pads.simulate_motion(5, JOY_AXIS_RIGHT_Y, radius - .01)
					_check(pads.get_move(0).is_zero_approx() and pads.get_sweep(0).is_zero_approx(), reason + " drift")
					pads.simulate_motion(5, JOY_AXIS_LEFT_X, radius + .02)
					pads.simulate_motion(5, JOY_AXIS_RIGHT_Y, radius + .02)
					_check(pads.get_move(0).x > 0 and pads.get_sweep(0).y < 0 and pads.get_aim(0) == pads.get_move(0), reason + " deadzone")
				pads.simulate_motion(5, JOY_AXIS_RIGHT_Y, 0)
				pads.simulate_motion(5, JOY_AXIS_RIGHT_X, -1)
				for axis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
					# Both the mapped 0..1 and signed -1..1 variants on each model.
					for step in [[0.0, false], [.48, false], [.51, true], [.4, true], [.33, false], [1.0, true], [0.0, false]]:
						var value: float = step[0] * 2 - 1 if usb else step[0]
						pads.simulate_motion(5, axis, value)
						_check(pads.is_pressed(0, &"pose") == step[1] and pads.get_sweep(0) == Vector2.LEFT,
								reason + " trigger independent of sweep")
				pads.simulate_disconnect(5)
				_check(pads.get_aim(0).is_zero_approx() and not pads.is_pressed(0, &"pose"), reason + " neutral")
				pads.leave(0)
	_clear()


func _identity() -> void:
	var stub := Recorder.new()
	# Both indexes change in place, with no separate removal notifications.
	for id in 2:
		_connect(stub, id, MODELS[2], 0, "xbox%d" % id)
		stub.join(id)
	for id in 2:
		_connect(stub, id, MODELS[2], 1, "xbox%d" % (1 - id))
	for id in 2:
		_verify_seat(stub, 1 - id, id, MODELS[2], "swap announced by connect")
		stub.leave(1 - id)
		stub.simulate_disconnect(id)
	for method in ["serial", "path", "guid"]:
		for id in 2:
			stub.simulate_connect(id, "Xbox Wireless Controller", str(id) if method == "guid" else "same",
					0, 0, "sn%d" % id if method == "serial" else "", "/dev/pad%d" % id if method == "path" else "")
			_check(stub.join(id) == id, method + " distinct devices")
		for id in 2:
			stub.simulate_disconnect(id)
		if method != "guid":
			stub.simulate_connect(5, "Xbox Wireless Controller", "same")
			_check(stub.disconnected(0) and stub.disconnected(1), "unknown unit cannot inherit " + method)
			stub.simulate_disconnect(5)
		for id in 2:
			stub.simulate_connect(id, "Xbox Wireless Controller", str(1 - id) if method == "guid" else "same",
					0, 0, "sn%d" % (1 - id) if method == "serial" else "", "/dev/pad%d" % (1 - id) if method == "path" else "")
			_verify_seat(stub, 1 - id, id, MODELS[2], method)
		for id in 2:
			stub.leave(id)
			stub.simulate_disconnect(id)
	for pair in [["PS5 Controller", "DualSense Wireless Controller"], ["DualSense Edge", "DualSense Edge Wireless Controller"],
			["Xbox Wireless Controller", "Xbox Series X Controller"], ["Xbox One Controller", "Xbox Wireless Controller"],
			["PS4 Controller", "DualShock 4 Wireless Controller"], ["Nintendo Switch Pro Controller", "Switch Pro Controller"]]:
		stub.simulate_connect(2, pair[0], "BT")
		stub.join(2)
		stub.simulate_disconnect(2)
		stub.simulate_connect(6, pair[1], "USB")
		_check(stub.seat_device(0) == 6 and stub.seat_label(0) == pair[1], str(pair) + " changed bus")
		stub.simulate_disconnect(6)
		stub.simulate_connect(1, pair[0], "BT")
		_check(stub.seat_device(0) == 1, str(pair) + " return to Bluetooth")
		stub.simulate_disconnect(1)
		stub.leave(0)
	stub.simulate_connect(2, "PS5 Controller", "same")
	stub.join(2)
	stub.simulate_disconnect(2)
	for name in ["Controller", "DualShock 4 Wireless Controller", "DualSense Edge", "Xbox Wireless Controller"]:
		stub.simulate_connect(2, name, "different")
		_check(stub.join(2, 0) == -1 and stub.seat_device(0) == -1, name + " cannot force held slot")
		_check(stub.join(2) == 1 and stub.remembered_kind(0) == &"playstation", name + " takes free slot")
		stub.leave(1)
		stub.simulate_disconnect(2)
	stub.leave(0)
	# Without a serial or path, a changed GUID can still identify an SDL bus
	# change. A different model of the same family cannot claim this seat.
	_connect(stub, 0, MODELS[0], 1)
	stub.join(0)
	stub.simulate_disconnect(0)
	stub.simulate_connect(1, MODELS[0][2], "050000004c050000e60c000000010000")
	_verify_seat(stub, 0, 1, MODELS[0], "same name, new bus")
	stub.simulate_disconnect(1)
	stub.leave(0)
	_connect(stub, 0, MODELS[2], 0, "known")
	stub.join(0)
	stub.simulate_disconnect(0)
	for id in [2, 4]:
		_connect(stub, id, MODELS[2], 1)
		_check(stub.seat_device(0) == id, "USB alias with a Bluetooth-only serial")
		stub.simulate_disconnect(id)
	_connect(stub, 0, MODELS[2], 0, "other")
	_check(stub.disconnected(0), "remember original serial across USB connections")
	stub.simulate_disconnect(0)
	stub.leave(0)
	for id in 2:
		stub.simulate_connect(id, "PS5 Controller", "BT%d" % id)
		stub.join(id)
	for id in 2:
		stub.simulate_disconnect(id)
	stub.simulate_connect(0, "DualSense Wireless Controller", "USB")
	_check(stub.disconnected(0) and stub.disconnected(1), "ambiguous transport alias cannot choose an owner")
	stub.free()


func _mixed_match() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	var panel = host.menu.controllers
	panel.open(true)
	_connect(pads, 3, MODELS[0], 0, "first")
	_connect(pads, 0, MODELS[2], 1, "second")
	_connect(pads, 2, MODELS[4], 0, "third")
	_tap(3, JOY_BUTTON_A)
	_tap(0, JOY_BUTTON_START)
	_tap(2, JOY_BUTTON_A)
	_check(panel.players and Lobby.human_seats() == [0, 1, 2], "lobby Start and confirm")
	for swap in [false, true]:
		pads.swap_confirm_back = swap
		for id in [3, 0, 2]:
			_tap(id, JOY_BUTTON_X)
			_check(pads.prompt_kind == {3: &"playstation", 0: &"xbox", 2: &"generic"}[id], "shared footer follows pad")
			for seat in 3:
				var model: Array = MODELS[seat * 2]
				var kind := Prompts.kind_for(pads, seat)
				_check(kind == model[0], "seat unchanged by other device")
				for screen in [&"slot", &"select", &"join", &"combat"]:
					var items := Prompts.row(pads, screen, seat)
					for i in items.size():
						var index := i ^ int(swap and screen != &"combat")
						_check(Glyphs.label(kind, items[i][0]) == model[4][index], "simultaneous %s P%d" % [screen, seat + 1])
			pads.simulate_motion(3, JOY_AXIS_TRIGGER_LEFT, -1)
			_check(pads.prompt_kind == {3: &"playstation", 0: &"xbox", 2: &"generic"}[id], "resting trigger")
	pads.swap_confirm_back = false
	pads.simulate_disconnect(0)
	_connect(pads, 0, MODELS[2], 1, "guest")
	_check(pads.disconnected(1) and Lobby.human_seats() == [0, 1, 2], "lobby disconnect keeps human")
	_tap(0, JOY_BUTTON_A)
	_check(pads.seat_device(3) == 0 and pads.disconnected(1), "guest takes P4 only")
	_tap(0, JOY_BUTTON_B)
	_tap(0, JOY_BUTTON_A)
	_check(pads.seat_device(3) == 0 and not pads.is_pressed(3, &"guard"), "leave and rejoin without sticky cancel")
	_tap(0, JOY_BUTTON_B)
	pads.simulate_disconnect(0)
	_tap(3, JOY_BUTTON_START)
	host.player_count = 4
	host.bot_seats.assign([3])
	host.bot_difficulty.assign([1, 2, 3, 4])
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	var arena = host.get_node("GladeMatch")
	var overlay = arena.hud.controller
	_check(paused and overlay.missing == 1 and pads.remembered_kind(1) == &"xbox", "missing at match start")
	_connect(pads, 1, MODELS[2], 0, "second")
	_check(not paused and pads.seat_device(1) == 1, "owner resumes on new bus")
	_check(not pads.match_hints and overlay.can_join(), "P4 join stays available after P2 reconnects with hints off")
	for extra in [JOY_BUTTON_GUIDE, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_MISC1, JOY_BUTTON_MISC2, JOY_BUTTON_BACK]:
		_tap(3, extra)
	await physics_frame
	await physics_frame
	_check(not paused and arena.bot_seats == [3], "PS / touch / mic / share do not change match")
	_tap(1, JOY_BUTTON_START)
	for extra in [JOY_BUTTON_GUIDE, JOY_BUTTON_MISC1, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_BACK]:
		_tap(3, extra)
		_check(paused and overlay.missing == -1, "special button leaves pause intact")
	pads.simulate_disconnect(3)
	pads.simulate_disconnect(1)
	_check(overlay.missing == 0 and pads.remembered_kind(0) == &"playstation", "disconnect P1 with PS legend")
	_connect(pads, 3, MODELS[0], 0, "guest")
	for button in [JOY_BUTTON_START, JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_DPAD_DOWN]:
		_tap(3, button)
		_check(paused and overlay.missing == 0 and overlay.cursor == 0 and pads.disconnected(0)
				and pads.seat_device(3) == -1, "guest cannot dismiss disconnect or join while paused")
	_connect(pads, 1, MODELS[0], 1, "first")
	_check(paused and overlay.missing == 1 and pads.remembered_kind(1) == &"xbox", "next missing P2")
	_connect(pads, 0, MODELS[2], 0, "second")
	_check(paused and overlay.missing == -1 and pads.seat_device(0) == 1 and pads.seat_device(1) == 0, "manual pause survives")
	_tap(3, JOY_BUTTON_START)
	_check(paused, "guest cannot resume")
	_tap(0, JOY_BUTTON_START)
	_check(not paused, "owner resumes")
	for swap in [false, true]:
		pads.swap_confirm_back = swap
		for button in [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_GUIDE, JOY_BUTTON_B if not swap else JOY_BUTTON_A]:
			_tap(3, button)
			_check(pads.seat_device(3) == -1 and arena.bot_seats == [3], "guest waits for join")
	_tap(3, JOY_BUTTON_B)
	_check(not paused and pads.seat_device(3) == 3 and arena.bot_seats.is_empty(), "swapped HUD join")
	_check(not pads.match_hints and not overlay.can_join(), "hot-join clears the final invite without enabling hints")
	_check(not pads.is_pressed(3, &"guard") and not pads.is_pressed(3, &"jump"), "no attack on join")
	_connect(pads, 4, MODELS[5], 1, "fifth")
	_tap(4, JOY_BUTTON_START)
	_check(not paused and pads.seat_kinds == [&"playstation", &"xbox", &"generic", &"playstation"], "full roster waits")
	arena._finish()
	await process_frame
	await process_frame
	pads.match_hints = true
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	arena = host.get_node("GladeMatch")
	_check(arena.bot_seats.is_empty() and arena.bot_difficulty == [1, 2, 3, 4], "rematch keeps tiers")
	for seat in 4:
		_check(pads.seat_device(seat) == [1, 0, 2, 3][seat], "rematch P%d" % (seat + 1))
		_check(Prompts.row(pads, &"combat", seat) == [[&"south", "Jump"], [&"east", "Guard"]],
				"opt-in hints keep combat bindings on rematch P%d" % (seat + 1))
	host.free()
	_clear()
