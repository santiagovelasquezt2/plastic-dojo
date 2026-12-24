extends SceneTree
## Pause ownership per physical pad in a live four-seat match: PS5, Xbox and
## two identical pads, with and without a CPU slot. Uses the real Pads autoload,
## the real match and pause node. Run at 60 and 120 Hz by check.sh.

const Router := preload("res://scripts/input/pad_router.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const MAIN := preload("res://scenes/main.tscn")
# Name, SDL GUID, serial. Seats 2 and 3 are identical Xbox pads without unit IDs.
const FLEET := [
	["PS5 Controller", "050000004c050000e60c000000010000", "ps-a"],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", "xb-a"],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", ""],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", ""],
]
const SPARE := ["PS5 Controller", "050000004c050000e60c000000010000", "ps-spare"]
const PS5_USB := ["DualSense Wireless Controller", "030000004c050000e60c000000010000", "ps-a"]
const PAUSE_BUTTON := JOY_BUTTON_START
const REVIEW_DIR := "res://../../compare/controllers_helium"
var pads: Router
var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[PAUSE] FAIL ", reason)


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _plug(id: int, spec: Array = []) -> void:
	var pad: Array = FLEET[id] if spec.is_empty() else spec
	pads.simulate_connect(id, pad[0], pad[1], 0, 0, pad[2])


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	print("[PAUSE] Physics %d Hz" % Engine.physics_ticks_per_second)
	_clear()
	if "--review" in OS.get_cmdline_user_args():
		await _review()
	else:
		await _full_table()
		await _mixed_mapping_and_usb()
		await _twins_claim_and_spare()
		await _cpu_slot()
	_clear()
	await process_frame
	if failures == 0:
		print("[PAUSE] PASS %d cases" % cases)
	else:
		printerr("[PAUSE] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _start(humans: int) -> Array:
	var host := MAIN.instantiate()
	root.add_child(host)
	for id in humans:
		_plug(id)
		pads.join(id, id)
	host.player_count = 4
	host.bot_seats.clear()
	for seat in range(humans, 4):
		host.bot_seats.append(seat)
	host.bot_difficulty.assign([1, 2, 3, 4])
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	await physics_frame
	return [host, host.get_node("GladeMatch")]


func _full_table() -> void:
	var started := await _start(4)
	var host: Node = started[0]
	var arena: Node = started[1]
	var overlay: Control = arena.hud.controller
	_check(not paused and pads.seat_kinds == [&"playstation", &"xbox", &"xbox", &"xbox"], "four mixed pads seated")
	# Every pad pauses with its own button and any pad can resume it.
	for seat in 4:
		_tap(seat, PAUSE_BUTTON)
		_check(paused and overlay.missing == -1 and overlay.visible, "P%d Options/Menu pauses" % (seat + 1))
		var remaining: float = arena.mode.remaining
		await physics_frame
		_check(arena.mode.remaining == remaining, "clock frozen by P%d" % (seat + 1))
		_tap(seat, PAUSE_BUTTON)
		_check(not paused, "P%d resumes own pause" % (seat + 1))
		_tap(seat, PAUSE_BUTTON)
		_tap((seat + 1) % 4, PAUSE_BUTTON)
		_check(not paused, "next pad resumes P%d's pause" % (seat + 1))
	# Hold guard on P1 and jump on P2 across pause; releasing P1 during pause must not stick.
	pads.simulate_button(0, JOY_BUTTON_B, true)
	pads.simulate_button(1, JOY_BUTTON_A, true)
	_tap(2, PAUSE_BUTTON)
	pads.simulate_button(0, JOY_BUTTON_B, false)
	_tap(2, PAUSE_BUTTON)
	_check(not pads.is_pressed(0, &"guard") and pads.is_pressed(1, &"jump"), "released hold clears while other stays live")
	pads.simulate_button(1, JOY_BUTTON_A, false)
	_check(not pads.is_pressed(1, &"jump"), "P2 jump releases cleanly after pause")
	# Opening Controller Settings (Pause -> Controls, index 1) hides cleanly and cancels Identify on disconnect.
	_tap(0, PAUSE_BUTTON)
	_tap(0, JOY_BUTTON_DPAD_DOWN)
	_tap(0, JOY_BUTTON_A)
	_check(paused and overlay.settings.visible, "Controller Settings opened from P1 pause")
	overlay.settings._identify()
	_check(arena.hud.identifying == 0, "Identify lights P1 marker")
	pads.simulate_disconnect(1)
	_check(paused and not overlay.settings.visible and overlay.missing == 1 and arena.hud.identifying == -1,
			"disconnect closes settings, clears Identify and shows P2 missing")
	_plug(1)
	_check(paused and overlay.missing == -1, "manual pause survives disconnect during settings")
	_tap(1, PAUSE_BUTTON)
	_check(not paused, "P2 resumes after settings disconnect")
	# Losing one pad pauses for exactly that player, whichever player it is.
	for lost in 4:
		pads.simulate_disconnect(lost)
		_check(paused and overlay.missing == lost and pads.disconnected(lost), "P%d unplug pauses" % (lost + 1))
		for other in 4:
			if other != lost:
				_tap(other, PAUSE_BUTTON)
				_check(paused and overlay.missing == lost, "P%d Menu cannot resume missing P%d" % [other + 1, lost + 1])
		_plug(lost)
		_check(not paused and pads.seat_device(lost) == lost, "P%d returns and resumes" % (lost + 1))
	# A manual pause survives unplugging and replugging any pad.
	for lost in 4:
		_tap((lost + 2) % 4, PAUSE_BUTTON)
		pads.simulate_disconnect(lost)
		_check(paused and overlay.missing == lost, "manual pause then P%d lost" % (lost + 1))
		_plug(lost)
		_check(paused and overlay.missing == -1, "manual pause survives P%d return" % (lost + 1))
		_tap(lost, PAUSE_BUTTON)
		_check(not paused, "returned P%d resumes" % (lost + 1))
	# Two pads lost at once need both back before play resumes.
	pads.simulate_disconnect(1)
	pads.simulate_disconnect(3)
	_check(paused and overlay.missing == 1, "two missing, first reported")
	_plug(1)
	_check(paused and overlay.missing == 3, "second missing reported next")
	_plug(3)
	_check(not paused and pads.seat_kinds == [&"playstation", &"xbox", &"xbox", &"xbox"], "both back")
	host.free()
	_clear()
	await process_frame


func _mixed_mapping_and_usb() -> void:
	var started := await _start(4)
	var host: Node = started[0]
	# Mixed PS5 and Xbox share gameplay mapping while keeping family prompts.
	var bindings := {
		JOY_BUTTON_A: &"jump", JOY_BUTTON_X: &"punch", JOY_BUTTON_Y: &"kick",
		JOY_BUTTON_B: &"guard", JOY_BUTTON_RIGHT_SHOULDER: &"grab",
		JOY_BUTTON_LEFT_SHOULDER: &"firefly", JOY_BUTTON_LEFT_STICK: &"taunt",
		JOY_BUTTON_RIGHT_STICK: &"heavy", JOY_BUTTON_DPAD_LEFT: &"move_left",
		JOY_BUTTON_DPAD_RIGHT: &"move_right", JOY_BUTTON_START: &"pause",
	}
	for button in bindings:
		var action: StringName = bindings[button]
		if action == &"pause":
			pads.simulate_button(0, button, true)
			_check(paused, "pause button pauses from PS5")
			pads.simulate_button(0, button, false)
			_tap(0, PAUSE_BUTTON)
			_check(not paused, "pause button resumes from PS5")
			pads.simulate_button(1, button, true)
			_check(paused, "pause button pauses from Xbox")
			pads.simulate_button(1, button, false)
			_tap(1, PAUSE_BUTTON)
			_check(not paused, "pause button resumes from Xbox")
		else:
			pads.simulate_button(0, button, true)
			pads.simulate_button(1, button, true)
			_check(pads.is_pressed(0, action) and pads.is_pressed(1, action), "mixed mapping " + String(action))
			pads.simulate_button(0, button, false)
			pads.simulate_button(1, button, false)
			_check(not pads.is_pressed(0, action) and not pads.is_pressed(1, action), "mixed release " + String(action))
	# Trigger Free Pose and right-stick sweep on both PS5 and Xbox.
	for id in 2:
		pads.simulate_motion(id, JOY_AXIS_TRIGGER_LEFT, 0.9)
		_check(pads.is_pressed(id, &"pose"), "trigger pose press on P%d" % (id + 1))
		pads.simulate_motion(id, JOY_AXIS_TRIGGER_LEFT, 0.0)
		_check(not pads.is_pressed(id, &"pose"), "trigger pose release on P%d" % (id + 1))
		pads.simulate_motion(id, JOY_AXIS_RIGHT_X, 0.9)
		_check(pads.get_sweep(id).x > 0.5, "right stick sweep on P%d" % (id + 1))
		pads.simulate_motion(id, JOY_AXIS_RIGHT_X, 0.0)
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 0), Prompts.button(pads, &"confirm", 0)) == "Cross", "P1 PS5 confirm glyph")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 0), Prompts.button(pads, &"cancel", 0)) == "Circle", "P1 PS5 cancel glyph")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 1), Prompts.button(pads, &"confirm", 1)) == "A", "P2 Xbox confirm glyph")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 1), Prompts.button(pads, &"cancel", 1)) == "B", "P2 Xbox cancel glyph")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 0), Prompts.button(pads, &"pause", 0)) == "Options", "P1 PS5 pause glyph")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 1), Prompts.button(pads, &"pause", 1)) == "Menu", "P2 Xbox pause glyph")
	pads.swap_confirm_back = true
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 0), Prompts.button(pads, &"confirm", 0)) == "Circle", "swapped PS5 confirm")
	_check(Prompts.Glyphs.label(Prompts.kind_for(pads, 1), Prompts.button(pads, &"confirm", 1)) == "B", "swapped Xbox confirm")
	pads.swap_confirm_back = false
	# Hot-plug USB-C for P1 while BT stays paired, then unplug USB-C.
	_plug(5, PS5_USB)
	_check(not paused and pads.seat_device(0) == 5 and pads.pad_count() == 4, "P1 USB-C takes over BT seat without pausing")
	pads.rumble_preset(0, &"hit")
	_check(Input.get_joy_vibration_strength(5).length() > 0 and Input.get_joy_vibration_strength(0).is_zero_approx(), "rumble routes to USB-C")
	pads.simulate_disconnect(5)
	_check(not paused and pads.seat_device(0) == 0 and pads.pad_count() == 4, "P1 falls back to BT on USB-C unplug")
	pads.rumble_preset(0, &"hit")
	_check(Input.get_joy_vibration_strength(0).length() > 0, "rumble returns to BT")
	pads.stop_rumble(0)
	# Non-overlapping BT disconnect -> USB-C reconnect keeps seat 0.
	pads.simulate_disconnect(0)
	_check(paused and pads.disconnected(0), "P1 BT disconnect pauses")
	_plug(5, PS5_USB)
	_check(not paused and pads.seat_device(0) == 5, "P1 reconnects over USB-C after BT drop")
	# Regression: PATH reconnect without serial must not downgrade prior serial-backed transport flag.
	var orig := Router.Device.new(0, "PS5 Controller", "050000004c050000e60c000000010000",
			{"serial_number": "ps-keep", "path": "/dev/p1"})
	var no_serial := Router.Device.new(1, "PS5 Controller", "050000004c050000e60c000000010000",
			{"path": "/dev/p1"})
	no_serial.remember(orig)
	var no_serial_twin := Router.Device.new(2, "PS5 Controller", "050000004c050000e60c000000010000", {})
	_check(no_serial_twin.identity_match(no_serial) == Router.Device.Match.NONE, "PATH reconnect preserves serial-backed transport")
	# Regression: single-burst sole-pad family swap before input updates prompt_kind.
	var router := Router.new()
	var snap_ps: Dictionary[int, Router.Device] = {0: Router.Device.new(0, "PS5 Controller", "050000004c050000e60c000000010000", {})}
	router._reconcile(snap_ps)
	_check(router.prompt_kind == &"playstation", "initial sole pad sets playstation prompt")
	var snap_xb: Dictionary[int, Router.Device] = {0: Router.Device.new(0, "Xbox Wireless Controller", "050000005e040000130b000000010000", {})}
	router._reconcile(snap_xb)
	_check(router.prompt_kind == &"xbox", "sole-pad family swap in one reconcile updates prompt")
	router.free()
	host.free()
	_clear()
	await process_frame


func _twins_claim_and_spare() -> void:
	var started := await _start(4)
	var host: Node = started[0]
	var arena: Node = started[1]
	var overlay: Control = arena.hud.controller
	# A spare 5th pad cannot pause a full match or steal any seat.
	_plug(4, SPARE)
	_tap(4, PAUSE_BUTTON)
	_check(not paused and pads.seat_kinds == [&"playstation", &"xbox", &"xbox", &"xbox"], "spare pad cannot pause full match")
	# Lose both identical Xbox twins (P3, P4) and reconnect them in reverse order.
	pads.simulate_disconnect(2)
	pads.simulate_disconnect(3)
	_plug(2, FLEET[3])
	_plug(3, FLEET[2])
	_check(paused and pads.claim_seats() == [2, 3] and overlay.missing == 2, "identical twins wait for claim")
	# Seated PS5/Xbox and spare pad cannot resume or clear the twins' claim.
	for id in [0, 1, 4]:
		_tap(id, PAUSE_BUTTON)
		_check(paused and pads.claim_seats() == [2, 3], "device %d cannot bypass twin claim" % id)
	# Highlight P4 and claim it with device 3, then claim P3 with device 2.
	_tap(3, JOY_BUTTON_DPAD_RIGHT)
	_check(overlay.missing == 3, "claim cursor moved to P4")
	_tap(3, JOY_BUTTON_A)
	_check(paused and pads.seat_device(3) == 3 and pads.claim_seats() == [2], "P4 claimed, still waiting on P3")
	_tap(2, JOY_BUTTON_A)
	_check(not paused and pads.seat_device(2) == 2 and pads.claim_seat == -1, "both identical twins claimed and resumed")
	# A manual pause survives losing and reclaiming both twins.
	_tap(0, PAUSE_BUTTON)
	pads.simulate_disconnect(2)
	pads.simulate_disconnect(3)
	_plug(2, FLEET[2])
	_plug(3, FLEET[3])
	_check(paused and pads.claim_seats() == [2, 3], "manual pause + twins awaiting claim")
	_tap(2, JOY_BUTTON_A)
	_tap(3, JOY_BUTTON_A)
	_check(paused and overlay.missing == -1 and pads.claim_seat == -1, "manual pause survives twin claims")
	_tap(2, PAUSE_BUTTON)
	_check(not paused, "claimed twin resumes manual pause")
	host.free()
	_clear()
	await process_frame


func _cpu_slot() -> void:
	var started := await _start(3)
	var host: Node = started[0]
	var arena: Node = started[1]
	var overlay: Control = arena.hud.controller
	_check(arena.bot_seats == [3] and not paused, "three pads and one CPU")
	for seat in 3:
		_tap(seat, PAUSE_BUTTON)
		_check(paused, "P%d pauses beside a CPU" % (seat + 1))
		_tap(seat, PAUSE_BUTTON)
		_check(not paused, "P%d resumes beside a CPU" % (seat + 1))
	pads.simulate_disconnect(0)
	_check(paused and overlay.missing == 0 and arena.bot_seats == [3] and arena.bot_difficulty == [1, 2, 3, 4],
			"human loss pauses, CPU and difficulty unchanged")
	_plug(0)
	_check(not paused and arena.bot_seats == [3] and arena.bot_difficulty == [1, 2, 3, 4],
			"human back, CPU and difficulty unchanged")
	# A spare pad's Menu button takes the open CPU seat. It does not pause,
	# and the seat is only taken by that first press.
	_plug(3)
	_tap(3, PAUSE_BUTTON)
	_check(not paused and pads.seat_device(3) == 3 and arena.bot_seats.is_empty(), "spare pad joins the CPU seat without pausing")
	_tap(3, PAUSE_BUTTON)
	_check(paused, "joined pad pauses next press")
	_tap(3, PAUSE_BUTTON)
	_check(not paused, "joined pad resumes")
	# Hand off disconnected P2 (Xbox) to CPU from P1 (PS5), then let P2 rejoin on Start.
	pads.simulate_disconnect(1)
	_check(paused and overlay.missing == 1, "P2 unplug pauses before CPU handoff")
	_tap(0, JOY_BUTTON_A)
	_check(not paused and arena.bot_seats == [1] and arena.bot_difficulty == [1, 2, 3, 4] and pads.seat_device(1) == -1,
			"P2 handed off to CPU with difficulty retained")
	_plug(1)
	_tap(1, PAUSE_BUTTON)
	_check(not paused and pads.seat_device(1) == 1 and arena.bot_seats.is_empty(), "old P2 reclaims CPU slot without pausing")
	host.free()
	_clear()
	await process_frame


func _capture(dir: String, filename: String) -> void:
	for _i in 4:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	_check(shot != null and shot.save_png(dir.path_join(filename + ".png")) == OK, "capture " + filename)


func _review() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "review needs a graphical viewport")
		return
	var dir := ProjectSettings.globalize_path(REVIEW_DIR).simplify_path()
	_check(DirAccess.make_dir_recursive_absolute(dir) == OK, "create review dir")
	# 1. Couch Players lobby: PS5 (Host) + Xbox + identical Xbox + CPU.
	var host := MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	_plug(0)
	_plug(1)
	_plug(2)
	_tap(0, PAUSE_BUTTON)
	_tap(0, JOY_BUTTON_A)
	_tap(0, JOY_BUTTON_Y)
	_tap(1, JOY_BUTTON_A)
	_tap(2, JOY_BUTTON_A)
	_check(host.menu.controllers.players and pads.seat_kinds == [&"playstation", &"xbox", &"xbox", &""], "review lobby")
	await _capture(dir, "lobby_mixed_ps5_xbox_cpu")
	# 2. Live 4-seat match paused by P2 (Xbox).
	_plug(3)
	_tap(3, JOY_BUTTON_A)
	_tap(0, PAUSE_BUTTON)
	var arena := host.get_node("GladeMatch")
	var overlay: Control = arena.hud.controller
	for _i in 12:
		await RenderingServer.frame_post_draw
	_tap(1, PAUSE_BUTTON)
	_check(paused and overlay.missing == -1 and overlay.visible, "review pause overlay")
	await _capture(dir, "pause_per_pad")
	# 3. Controller Settings opened from Pause (Controls = index 1).
	_tap(1, JOY_BUTTON_DPAD_DOWN)
	_tap(1, JOY_BUTTON_A)
	_check(paused and overlay.settings.visible, "review controller settings")
	await _capture(dir, "controller_settings")
	# 3b. Identify row highlighting P2 (Xbox).
	_tap(1, JOY_BUTTON_DPAD_UP)
	_tap(1, JOY_BUTTON_DPAD_RIGHT)
	_check(overlay.settings.cursor == overlay.settings.Row.IDENTIFY and overlay.settings.seat == 1, "review identify focus")
	await _capture(dir, "controller_settings_identify")
	# 3c. Main Controls big controller diagram: Xbox and PS5 (page 0).
	_tap(1, JOY_BUTTON_RIGHT_SHOULDER)
	overlay.settings.open(true, false)
	_check(pads.prompt_kind == &"xbox", "review xbox controls diagram")
	await _capture(dir, "controls_xbox")
	_check_xbox_icon_pixels(root.get_texture().get_image())
	_tap(0, JOY_BUTTON_RIGHT_SHOULDER)
	overlay.settings.open(true, false)
	_check(pads.prompt_kind == &"playstation", "review ps5 controls diagram")
	await _capture(dir, "controls_ps5")
	_check_ps_icon_pixels(root.get_texture().get_image())
	# 3d. Icon gallery showing PS5, Xbox, Switch, and Generic side by side.
	var gallery_layer := CanvasLayer.new()
	gallery_layer.layer = 10
	var gallery := _build_icon_gallery()
	gallery_layer.add_child(gallery)
	root.add_child(gallery_layer)
	await _capture(dir, "controller_icons_gallery")
	gallery_layer.free()
	overlay.settings.open(false, false)
	# 4. P2 (Xbox) disconnected mid-match.
	pads.simulate_disconnect(1)
	_check(paused and overlay.missing == 1, "review disconnect overlay")
	await _capture(dir, "disconnect_p2_xbox")
	# 5. Both identical Xbox twins (P3, P4) disconnected and returning together.
	_plug(1)
	_tap(1, PAUSE_BUTTON)
	pads.simulate_disconnect(2)
	pads.simulate_disconnect(3)
	_plug(2, FLEET[3])
	_plug(3, FLEET[2])
	_tap(3, JOY_BUTTON_DPAD_RIGHT)
	_check(paused and overlay.missing == 3 and pads.claim_seats() == [2, 3], "review twin claim overlay")
	await _capture(dir, "claim_identical_twins")
	host.free()


func _design_to_img(img: Image, p: Vector2) -> Vector2i:
	# Accounts for the active TV safe-area overscan scale (default 5% margin = 0.9x).
	var scale := float(Prompts.TV.factor(pads.overscan).x)
	var mapped := Vector2(640, 360) + (p - Vector2(640, 360)) * scale
	var px := mapped * Vector2(img.get_size()) / Vector2(1280, 720)
	return Vector2i(roundi(px.x), roundi(px.y))


func _sample_brightness(img: Image, center: Vector2, half: int) -> Dictionary:
	var brightest := 0.0
	var dark_count := 0
	var light_count := 0
	var total := 0
	var c := _design_to_img(img, center)
	for y in range(c.y - half, c.y + half + 1):
		for x in range(c.x - half, c.x + half + 1):
			var col := img.get_pixel(x, y)
			var lum := col.get_luminance()
			brightest = maxf(brightest, lum)
			if lum > 0.72:
				light_count += 1
			elif lum < 0.25:
				dark_count += 1
			total += 1
	return {"max": brightest, "light": light_count, "dark": dark_count, "total": total}


func _check_xbox_icon_pixels(img: Image) -> void:
	# Main Controls draws _device(kind, Vector2(355, 342), 1.75).
	# Xbox Guide button is at local (0, -33) -> design (355, 284.25).
	var guide := _sample_brightness(img, Vector2(355, 284.25), 14)
	_check(guide.light >= 40 and guide.dark >= 12,
			"Xbox Guide button has bright white dome + dark X (%s)" % [guide])
	# Mid-upper band left of Guide button (where the old PS touchpad edge sat) must stay dark shell.
	var left_edge := _sample_brightness(img, Vector2(355 - 24 * 1.75, 342 - 27 * 1.75), 3)
	_check(left_edge.max < 0.35, "Xbox has no grey PS touchpad edge (%s)" % [left_edge])


func _check_ps_icon_pixels(img: Image) -> void:
	# PlayStation touchpad spans local Rect2(-22, -37, 44, 19) with lightbar trim at x=+-22.
	var pad_center := _sample_brightness(img, Vector2(355, 342 - 27.5 * 1.75), 8)
	_check(pad_center.light == 0 and pad_center.max > 0.25 and pad_center.max < 0.55,
			"PlayStation center touchpad stays grey slate (%s)" % [pad_center])


func _build_icon_gallery() -> Control:
	var panel := preload("res://scripts/ui/controller_panel.gd").new()
	panel.draw.connect(func() -> void:
		panel._panel(Rect2(60, 48, 1160, 624))
		panel._heading("Controller Icons (PS5 / Xbox / Switch / Generic)", 108)
		var families := [&"playstation", &"xbox", &"switch", &"generic"]
		var names := ["PlayStation (DualSense)", "Xbox Wireless", "Switch Pro", "Generic USB"]
		for i in 4:
			var col := i % 2
			var row := i / 2
			var cx := 360.0 + col * 560.0
			var cy := 268.0 + row * 245.0
			panel._well(Rect2(cx - 245, cy - 106, 490, 214), false)
			panel._device(families[i], Vector2(cx - 48, cy - 4), 1.35)
			panel._device(families[i], Vector2(cx + 170, cy - 4), 0.40)
			panel._label(names[i], Vector2(cx, cy + 82), 26)
	)
	return panel
