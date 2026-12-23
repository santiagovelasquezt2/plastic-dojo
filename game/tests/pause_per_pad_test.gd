extends SceneTree
## Pause ownership per physical pad in a live four-seat match: PS5, Xbox and
## two identical pads, with and without a CPU slot. Uses the real Pads autoload,
## the real match and pause node. Run at 60 and 120 Hz by check.sh.

const Router := preload("res://scripts/input/pad_router.gd")
const MAIN := preload("res://scenes/main.tscn")
# Name, SDL GUID, serial. Seats 2 and 3 are identical Xbox pads without unit IDs.
const FLEET := [
	["PS5 Controller", "050000004c050000e60c000000010000", "ps-a"],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", "xb-a"],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", ""],
	["Xbox Wireless Controller", "050000005e040000130b000000010000", ""],
]
const PAUSE_BUTTON := JOY_BUTTON_START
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


func _plug(id: int) -> void:
	var pad: Array = FLEET[id]
	pads.simulate_connect(id, pad[0], pad[1], 0, 0, pad[2])


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	print("[PAUSE] Physics %d Hz" % Engine.physics_ticks_per_second)
	_clear()
	await _full_table()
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
	var host = started[0]
	var arena = started[1]
	var overlay = arena.hud.controller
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
		for id in 4:
			_check(not pads.is_pressed(id, &"guard") and not pads.is_pressed(id, &"jump"), "no stuck input after pause")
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


func _cpu_slot() -> void:
	var started := await _start(3)
	var host = started[0]
	var arena = started[1]
	var overlay = arena.hud.controller
	_check(arena.bot_seats == [3] and not paused, "three pads and one CPU")
	for seat in 3:
		_tap(seat, PAUSE_BUTTON)
		_check(paused, "P%d pauses beside a CPU" % (seat + 1))
		_tap(seat, PAUSE_BUTTON)
		_check(not paused, "P%d resumes beside a CPU" % (seat + 1))
	pads.simulate_disconnect(0)
	_check(paused and overlay.missing == 0 and arena.bot_seats == [3], "human loss pauses, CPU unchanged")
	_plug(0)
	_check(not paused and arena.bot_seats == [3], "human back, CPU unchanged")
	# A spare pad's Menu button takes the open CPU seat. It does not pause,
	# and the seat is only taken by that first press.
	_plug(3)
	_tap(3, PAUSE_BUTTON)
	_check(not paused and pads.seat_device(3) == 3 and arena.bot_seats.is_empty(), "spare pad joins the CPU seat without pausing")
	_tap(3, PAUSE_BUTTON)
	_check(paused, "joined pad pauses next press")
	_tap(3, PAUSE_BUTTON)
	_check(not paused, "joined pad resumes")
	host.free()
	_clear()
	await process_frame
