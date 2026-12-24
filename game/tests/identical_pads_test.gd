extends SceneTree
## Reuse one viewport per screen. Physical owner, return order and SDL device
## index are independent. Every claim goes through the normal input handlers.

const MAIN := preload("res://scenes/main.tscn")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Router := Prompts.Router
const MODELS := [
	[&"playstation", "PS5 Controller", "DualSense Wireless Controller", "4c050000e60c", "Cross", "Circle"],
	[&"xbox", "Xbox Wireless Controller", "Xbox Series X Controller", "5e040000130b", "A", "B"],
]
const SHOT := "res://../compare/controllers/identical_pads_claim.png"
var pads: Router
var host: Node
var overlay: Control
var cases := 0
var failures := 0
var fleets := 0
var context := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[IDPAD] FAIL ", context, " ", what)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	pads.rumble_intensity = 1
	if "--review" in OS.get_cmdline_user_args():
		await _review()
	else:
		for screen in ["menu", "lobby", "match"]:
			_matrix(screen)
			await process_frame
		_check(fleets == 3072, "all permutations, bus changes, screens and claim orders")
		print("[IDPAD] %d reconnect sequences" % fleets)
		_identified()
		_history()
		_mixed_groups()
		_lobby_to_match()
		await _interruptions()
	_clear()
	await process_frame
	if failures == 0:
		print("[IDPAD] PASS %d cases" % cases)
	else:
		printerr("[IDPAD] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _connect(id: int, model: Array, usb: int, serial := "", path := "") -> void:
	var guid := ("03000000" if usb else "05000000") + str(model[3]) + "000000010000"
	pads.simulate_connect(id, model[1 + usb], guid, 0, 0, serial, path)


func _orders(ids: Array) -> Array:
	if ids.size() == 1:
		return [ids]
	var orders := []
	for id in ids:
		var rest := ids.duplicate()
		rest.erase(id)
		for tail in _orders(rest):
			orders.append([id] + tail)
	return orders


func _start_match(count: int) -> void:
	host.player_count = count
	host.bot_seats.clear()
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	overlay = host.get_node("GladeMatch").hud.controller


func _matrix(screen: String) -> void:
	host = MAIN.instantiate()
	root.add_child(host)
	if screen == "match":
		_start_match(4)
	else:
		host.begin_title()
		_connect(7, MODELS[0], 0)
		_tap(7, JOY_BUTTON_START)
		if screen == "lobby":
			_tap(7, JOY_BUTTON_A) # Multiplayer
			_tap(7, JOY_BUTTON_Y) # Players lobby
		_clear()
	for count in range(2, 5):
		for order in _orders(range(count)):
			for model in MODELS:
				for usb in 2:
					for flip in [0, (1 << count) - 1, 1, 0b1010]:
						for choose in [false, true]:
							context = "%s %s %s bus %d flip %d choose %s" % [screen, model[0], order, usb, flip, choose]
							_sequence(screen, order, model, usb, flip, choose)
							fleets += 1
							if failures > 24:
								host.free()
								return
	host.free()
	_clear()


func _sequence(screen: String, order: Array, model: Array, usb: int, flip: int, choose: bool) -> void:
	var count := order.size()
	var live := screen == "match"
	pads.swap_confirm_back = choose
	for seat in count:
		_connect(seat, model, usb)
		_check(pads.join(seat, seat) == seat, "reserve")
	for seat in count:
		pads.simulate_disconnect(count - seat - 1)
	_check(paused == live and pads.claim_seat < 0, "wait for a matching connection")
	for id in count:
		# SDL reuses the first index for the first physical pad to return.
		var seat: int = order[id]
		_connect(id, model, usb ^ ((flip >> seat) & 1))
		_check(pads.is_claimant(id) and pads.join(id) == -1, "no implicit join")
		_check(pads.claim_seats() == range(count) and pads.claim_seat == 0, "ordered pending seats")
		_check(pads.disconnected(seat) and paused == live, "no reconnect by arrival")
	var waiting := range(count)
	for seat in (order if choose else range(count)):
		var id := order.find(seat)
		_check(pads.claim_seat == waiting[0], "lowest unclaimed seat")
		for step in waiting.find(seat):
			_tap(id, JOY_BUTTON_DPAD_RIGHT)
		_check(pads.claim_seat == seat and pads.claim_seats() == waiting, "selected seat")
		_check(not live or (overlay.visible and overlay.missing == seat), "overlay tracks selection")
		var kind := Prompts.kind_for(pads, seat)
		var controls := Prompts.claim_controls(pads)
		_check(kind == model[0] and Prompts.claim_text(pads).begins_with("Player %d," % (seat + 1)), "claim glyph family")
		_check(Prompts.Glyphs.label(kind, controls.back()[0]) == model[4 if choose else 5], "mapped cancel glyph")
		_check(controls.size() == (3 if waiting.size() > 1 else 1), "cycle only with a choice")
		pads.rumble_preset(seat, &"hit")
		_check(Input.get_joy_vibration_strength(id).is_zero_approx(), "unclaimed motor silent")
		var button: JoyButton = [JOY_BUTTON_START, JOY_BUTTON_B if choose else JOY_BUTTON_A,
				JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER][seat]
		pads.simulate_button(id, button, true)
		waiting.erase(seat)
		_check(pads.seat_device(seat) == id and not pads.is_claimant(id), "seat follows physical press")
		_check(not pads.is_pressed(seat, Router.Actions.BUTTONS[button]), "no held action on claim")
		pads.simulate_button(id, button, false)
		_check(paused == (live and not waiting.is_empty()), "resume on last claim only")
		_check(pads.claim_seats() == waiting and Lobby.human_seats() == range(count), "reservations intact")
		if not live:
			_check(host.front.menu_owner == 0 and host.menu.controllers.players == (screen == "lobby")
					and not host.front.title.quick.visible and not host.has_node("GladeMatch"), "preserve screen and host")
		pads.rumble_preset(seat, &"throw")
		for other in count:
			_check((Input.get_joy_vibration_strength(other).length() > 0) == (other == id), "only claimed motor")
			if other not in waiting:
				_check(pads.seat_device(other) == order.find(other), "no swap after another claim")
		pads.stop_rumble(seat)
	_check(pads.claim_seat < 0 and not paused, "no stale prompt")
	_clear()


func _identified() -> void:
	for method in ["serial", "path", "guid", "transport"]:
		context = method
		for model in MODELS:
			for reverse in [false, true]:
				for returning in [false, true]:
					for id in 2:
						var owner := 1 - id if reverse and returning else id
						match method:
							"serial": _connect(id, model, int(returning), "unit%d" % owner)
							"path": _connect(id, model, 0, "", "/dev/pad%d" % owner)
							"guid": pads.simulate_connect(id, model[1], "guid%d" % owner)
							"transport": _connect(id, model, owner)
						if not returning:
							pads.join(id)
						_check(pads.seat_device(owner) == id and pads.claim_seat == -1, "automatic owner")
					if not returning:
						for id in 2:
							pads.simulate_disconnect(id)
				_clear()


func _history() -> void:
	context = "transport history"
	for id in 2:
		pads.simulate_connect(id, "PS5 Controller", "bt%d" % id)
		pads.join(id)
		pads.simulate_disconnect(id)
	pads.simulate_connect(3, "DualSense Wireless Controller", "usb")
	_check(pads.claim_seats() == [0, 1], "ambiguous rename")
	pads.simulate_connect(4, "PS5 Controller", "bt1")
	_check(pads.seat_device(1) == 4 and pads.claim_seats() == [0], "stronger exact return first")
	_tap(3, JOY_BUTTON_X)
	_check(pads.seat_device(0) == 3, "alias still needs press")
	pads.simulate_disconnect(3)
	pads.simulate_disconnect(4)
	pads.simulate_connect(0, "PS5 Controller", "bt0")
	_check(pads.seat_device(0) == 0, "remember earlier Bluetooth identity")
	pads.simulate_disconnect(0)
	pads.simulate_connect(1, "DualSense Wireless Controller", "usb")
	_check(pads.seat_device(0) == 1, "remember claimed USB transport")
	_clear()
	# Both pads use the same anonymous Bluetooth name. Only P2 has
	# previously claimed over USB. Returning via that bus breaks the tie.
	for id in 2:
		_connect(id, MODELS[0], 0)
		pads.join(id)
	pads.simulate_disconnect(1)
	_connect(1, MODELS[0], 1)
	for id in 2:
		pads.simulate_disconnect(id)
	_connect(1, MODELS[0], 0)
	_check(pads.claim_seats() == [0, 1], "shared Bluetooth history needs claim")
	_connect(0, MODELS[0], 1)
	_check(pads.seat_device(1) == 0 and pads.claim_seats() == [0], "unique USB history wins even mid-claim")
	_tap(1, JOY_BUTTON_A)
	_check(pads.seat_device(0) == 1 and pads.seat_device(1) == 0, "BT claim cannot displace USB")
	_clear()


func _mixed_groups() -> void:
	context = "two independent pairs"
	for id in 4:
		_connect(id, MODELS[id % 2], 0)
		pads.join(id)
	for id in 4:
		pads.simulate_disconnect(id)
	_connect(3, MODELS[0], 0)
	_connect(2, MODELS[1], 1)
	_tap(2, JOY_BUTTON_A)
	_check(pads.claim_seat == 0 and pads.disconnected(0), "wrong family cannot take active seat")
	_tap(2, JOY_BUTTON_DPAD_RIGHT)
	_check(pads.claim_seat == 1 and Prompts.kind_for(pads, 1) == &"xbox", "switch prompt and glyph family")
	_tap(2, JOY_BUTTON_A)
	_check(pads.seat_device(1) == 2 and pads.claim_seats() == [0, 2], "only eligible seats remain")
	pads.leave(0)
	pads.join_keyboard(0)
	_tap(3, JOY_BUTTON_X)
	_check(pads.seat_device(2) == 3 and pads.remembered_kind(0) == &"keyboard", "handoff removes claim")
	_connect(1, MODELS[1], 0)
	_check(pads.claim_seats() == [3], "late second group member")
	_tap(1, JOY_BUTTON_A)
	_check(pads.seat_device(3) == 1 and pads.claim_seat == -1, "all claims cleared")
	_clear()


func _lobby_to_match() -> void:
	context = "lobby to match"
	host = MAIN.instantiate()
	root.add_child(host)
	host.menu.controllers.open(true)
	for id in 2:
		_connect(id, MODELS[0], 0)
		_tap(id, JOY_BUTTON_START)
	for id in 2:
		pads.simulate_disconnect(id)
	_connect(2, MODELS[0], 1)
	_tap(2, JOY_BUTTON_DPAD_LEFT)
	_tap(2, JOY_BUTTON_START)
	_check(host.menu.controllers.players and pads.seat_device(1) == 2, "claim P2 first without closing lobby")
	_connect(3, MODELS[0], 0)
	_check(pads.claim_seat == 0 and pads.disconnected(0), "late last return still needs press")
	_tap(2, JOY_BUTTON_START)
	_start_match(2)
	_check(paused and overlay.missing == 0, "match starts with outstanding claim")
	_tap(3, JOY_BUTTON_A)
	_check(not paused and pads.seat_device(0) == 3, "finish claim in match")
	host.free()
	_clear()


func _interruptions() -> void:
	context = "interrupted claims"
	host = MAIN.instantiate()
	root.add_child(host)
	for id in 2:
		_connect(id, MODELS[1], 0)
		pads.join(id)
	_start_match(2)
	_tap(0, JOY_BUTTON_START)
	for id in 2:
		pads.simulate_disconnect(id)
	_connect(2, MODELS[1], 0)
	_connect(3, MODELS[1], 1)
	_connect(4, MODELS[1], 0)
	_tap(4, JOY_BUTTON_A)
	_check(not pads.is_claimant(4) and pads.claim_seats() == [0, 1], "surplus identical guest cannot steal")
	pads.simulate_disconnect(4)
	for guest in [MODELS[0], MODELS[1]]:
		_connect(4, guest, 0, "stranger")
		for button in [JOY_BUTTON_A, JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_DPAD_DOWN]:
			_tap(4, button)
			_check(paused and pads.claim_seats() == [0, 1] and not pads.claim_cancelled
					and overlay.cursor == 0 and pads.seat_device(2) < 0, "stranger cannot claim, replace or join")
		pads.simulate_disconnect(4)
	pads.simulate_motion(2, JOY_AXIS_LEFT_X, 1)
	for button in [JOY_BUTTON_GUIDE, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_MISC1]:
		_tap(2, button)
		_check(pads.claim_seat == 0 and pads.disconnected(0), "system buttons and drift ignored")
	for cancel in [JOY_BUTTON_B, JOY_BUTTON_BACK, -1]:
		if cancel == -1:
			pads._process(Router.CLAIM_TIMEOUT)
		else:
			_tap(2, cancel)
		_check(paused and pads.claim_cancelled and pads.claim_seats() == [0, 1], "cancel keeps seats")
		_check(Prompts.claim_controls(pads) == [[&"south", "Try again"]], "retry glyph")
		_tap(2, JOY_BUTTON_X)
		_check(pads.claim_cancelled and pads.disconnected(0), "stale press ignored")
		_tap(2, JOY_BUTTON_A)
		_check(not pads.claim_cancelled and pads.disconnected(0), "explicit retry does not claim")
	pads.simulate_disconnect(2)
	_connect(2, MODELS[0], 0)
	_tap(2, JOY_BUTTON_A)
	_check(not pads.is_claimant(2) and pads.disconnected(0), "reused index loses eligibility")
	_tap(3, JOY_BUTTON_X)
	_check(paused and overlay.missing == 1 and pads.claim_seat < 0, "remaining owner still away")
	_connect(5, MODELS[1], 0)
	_tap(5, JOY_BUTTON_START)
	_check(paused and overlay.missing == -1 and pads.seat_device(1) == 5, "manual pause survives")
	_tap(5, JOY_BUTTON_START)
	_check(not paused, "owner resumes")
	await physics_frame
	_check(pads.get_move(0).is_zero_approx() and pads.get_move(1).is_zero_approx(), "no stale axes")
	context = "rematch menu"
	overlay.offer_rematch = true
	overlay.arena.mode.remaining = .001
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if overlay.arena.hud.result >= 0:
			break
	_check(overlay.visible and overlay.pause.players == 0, "results open")
	pads.simulate_disconnect(3)
	pads.simulate_disconnect(5)
	_connect(0, MODELS[1], 0)
	_connect(1, MODELS[1], 0)
	_check(not paused and pads.claim_seats() == [0, 1], "claims available over results")
	_tap(1, JOY_BUTTON_A)
	_tap(0, JOY_BUTTON_START)
	_check(pads.seat_device(0) == 1 and pads.seat_device(1) == 0 and not overlay.rematch
			and overlay.visible, "restore owners without selecting rematch")
	host.free()
	_clear()


func _review() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "review needs a graphical viewport")
		return
	host = MAIN.instantiate()
	root.add_child(host)
	for id in 2:
		_connect(id, MODELS[1], 0)
		pads.join(id)
	_start_match(2)
	for frame in 12:
		await RenderingServer.frame_post_draw
	for id in 2:
		pads.simulate_disconnect(id)
	for id in 2:
		_connect(id, MODELS[1], 0)
	_tap(1, JOY_BUTTON_DPAD_RIGHT)
	_check(paused and overlay.missing == 1 and pads.claim_seats() == [0, 1], "two Xbox pads, P2 highlighted")
	for frame in 3:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	_check(shot != null and shot.save_png(ProjectSettings.globalize_path(SHOT).simplify_path()) == OK, "review image")
	host.free()
