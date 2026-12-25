extends SceneTree
## Losing, swapping and returning pads is silent, never pauses and strands no
## seat: in a match, with look-alike pads, in the menus and in Solo.
const MAIN := preload("res://scenes/main.tscn")
var pads
var n := 0
var bad := 0
func _initialize() -> void: _run.call_deferred()
func ok(v: bool, what: String) -> void:
	n += 1
	if not v:
		bad += 1
		printerr("[SILENT] FAIL ", what)
func tap(id, b) -> void:
	pads.simulate_button(id, b, true)
	pads.simulate_button(id, b, false)
func plug(id, unit := "", name := "PS5 Controller") -> void:
	pads.simulate_connect(id, name, "g" + unit if unit else "same", 0, 0, unit)
func clear() -> void:
	for s in 4: pads.leave(s)
	for i in 8: pads.simulate_disconnect(i)
func ticks(c: int) -> void:
	for i in c: await physics_frame
func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	await live()
	await twins()
	await menus()
	await selector()
	await solo()
	print("[SILENT] %s %d checks" % ["PASS" if bad == 0 else "FAIL", n])
	quit(int(bad > 0))
func live() -> void:
	var host = MAIN.instantiate()
	root.add_child(host)
	for i in 2:
		plug(i, "u%d" % i)
		pads.join(i, i)
	host.player_count = 3
	host.bot_seats.assign([2])
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	await ticks(4)
	var a = host.get_node("GladeMatch")
	var o = a.hud.controller
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1.0)
	pads.simulate_button(0, JOY_BUTTON_B, true)
	await ticks(4)
	var left: float = a.mode.remaining
	pads.simulate_disconnect(0)
	await ticks(10)
	ok(not paused and not o.visible and a.mode.remaining < left, "loss: play goes on, nothing shown")
	ok(pads.get_move(0) == Vector2.ZERO and a.fighters[0].action != &"guard", "loss: input released")
	plug(5, "u0")
	ok(pads.seat_device(0) == 5 and not paused and not o.visible, "same unit silently back")
	pads.simulate_disconnect(5)
	plug(6, "new", "Xbox Wireless Controller")
	tap(6, JOY_BUTTON_DPAD_LEFT)
	ok(pads.disconnected(0), "only Start or confirm takes a seat")
	tap(6, JOY_BUTTON_START)
	ok(pads.seat_device(0) == 6 and not paused and a.bot_seats == [2], "new pad takes the lost seat before the CPU")
	tap(6, JOY_BUTTON_START)
	ok(paused and o.visible, "new owner pauses")
	pads.simulate_disconnect(6)
	ok(paused and o.visible, "loss during a manual pause keeps the pause menu")
	plug(7, "other")
	tap(7, JOY_BUTTON_A)
	ok(paused and pads.seat_device(0) == 7, "takeover press does not also press Resume")
	tap(7, JOY_BUTTON_START)
	ok(not paused, "new owner resumes")
	plug(3, "third")
	tap(3, JOY_BUTTON_A)
	ok(pads.seat_device(2) == 3 and a.bot_seats.is_empty(), "extra pad silently takes a CPU")
	plug(4, "fourth")
	tap(4, JOY_BUTTON_START)
	ok(not paused and pads.join(4, 2) < 0, "surplus pad is inert in a full match")
	for i in [1, 3, 7]: pads.simulate_disconnect(i)
	await ticks(30)
	ok(not paused, "all pads lost: still running")
	host.free()
	clear()
	await process_frame
func twins() -> void:
	var host = MAIN.instantiate()
	root.add_child(host)
	for i in 2:
		plug(i)
		pads.join(i, i)
	host.player_count = 2
	host.bot_seats.clear()
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	await ticks(2)
	for i in 2: pads.simulate_disconnect(i)
	for i in 2: plug(i + 2)
	for i in 2: ok(pads.is_claimant(i + 2), "twins wait for a press")
	tap(3, JOY_BUTTON_B)
	ok(pads.seat_device(0) == 3, "Circle claims too, no cancel trap")
	tap(2, JOY_BUTTON_DPAD_RIGHT)
	ok(pads.seat_device(1) == 2 and pads.claim_seat < 0 and not paused, "any button claims the last seat")
	host.free()
	clear()
	await process_frame
func menus() -> void:
	var host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	plug(0, "a")
	plug(1, "b")
	tap(0, JOY_BUTTON_START)
	tap(0, JOY_BUTTON_A)
	ok(host.menu.visible, "level page")
	for b in [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START]: tap(0, b)
	ok(host.menu.visible and host.menu.page == 0, "no Quick Match, Players or Options on the card")
	pads.simulate_disconnect(0)
	tap(1, JOY_BUTTON_A)
	ok(pads.seat_device(0) == 1 and host.front.menu_owner == 0 and host.menu.page == 0, "spare pad takes the lost host's seat")
	tap(1, JOY_BUTTON_A)
	ok(host.menu.page == 1, "and drives the menu")
	host.free()
	clear()
	await process_frame
func selector() -> void:
	var host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	plug(0, "a")
	plug(1, "b")
	tap(0, JOY_BUTTON_START)
	for i in 4: tap(0, JOY_BUTTON_A)
	var s = host.selector
	ok(s != null, "Select Character")
	if s == null: return
	tap(1, JOY_BUTTON_A)
	tap(1, JOY_BUTTON_A)
	tap(0, JOY_BUTTON_A)
	ok(s.can_start(), "both ready")
	pads.simulate_disconnect(1)
	ok(not pads.disconnected(1) and s.previews[1] == null and not s.can_start(), "lost pad gives its well back")
	plug(1, "b")
	tap(1, JOY_BUTTON_A)
	ok(pads.seat_device(1) == 1 and not s.locked[1], "and rejoins")
	pads.simulate_disconnect(0)
	ok(s.owner_seat == 1, "host moves to a present player")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	pads.leave(1)
	s._refresh(1)
	root.push_input(key)
	ok(1 in pads.keyboard_seats, "second keyboard player joins")
	host.free()
	clear()
	await process_frame
func solo() -> void:
	var host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	plug(0, "a")
	tap(0, JOY_BUTTON_START)
	host.front.title.selected.emit(1)
	await ticks(3)
	var c = host.get_node("SoloChallenges")
	c.start_challenge(1)
	await ticks(3)
	pads.simulate_disconnect(0)
	await ticks(5)
	ok(not paused and not c.arena.hud.controller.visible, "solo loss is silent")
	plug(3, "z", "Xbox Wireless Controller")
	tap(3, JOY_BUTTON_A)
	ok(pads.seat_device(0) == 3, "solo: new pad takes P1")
	host.free()
	clear()
	await process_frame
