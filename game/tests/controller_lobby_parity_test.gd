extends SceneTree
## GAP-086: in the couch Players lobby, P2-P4 toggle between CPU and "None".
## Drives main.tscn with simulated pad events only. Run at 60 and 120 Hz.

const MAIN := preload("res://scenes/main.tscn")
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const Arena := preload("res://scripts/matches/glade_match.gd")
const PS5 := ["PS5 Controller", "050000004c050000e60c000000010000"]
const XBOX := ["Xbox Series X Controller", "030000005e040000120b000000010000"]

var pads: Router
var host: Node
var panel: Control
var cases := 0
var failures := 0
var context := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[LOBBY] FAIL ", context, " ", what)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	await _toggle_and_seating()
	await _mixes()
	await _claim_transitions()
	await _select_character()
	await _feedback()
	_clear()
	await process_frame
	if failures == 0:
		print("[LOBBY] PASS %d cases at %d Hz" % [cases, Engine.physics_ticks_per_second])
	else:
		printerr("[LOBBY] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _connect(id: int, model: Array) -> void:
	pads.simulate_connect(id, model[0], model[1])


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)


## Pad 0 (PS5) hosts: Press Start, Multiplayer, then Triangle opens Players.
func _boot() -> void:
	paused = false
	if is_instance_valid(host):
		host.free()
	_clear()
	await process_frame
	host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	panel = host.menu.controllers
	_connect(0, PS5)
	_tap(0, JOY_BUTTON_START)
	_tap(0, JOY_BUTTON_A)
	_tap(0, JOY_BUTTON_Y)
	_check(panel.players and panel.owner_seat == 0, "lobby open")


## The host moves the CPU cursor to a seat and presses Left or Right.
func _step(seat: int, button: JoyButton, times := 1) -> void:
	for i in 4:
		if panel.cursor == seat:
			break
		_tap(0, JOY_BUTTON_DPAD_DOWN)
	_check(panel.cursor == seat, "cursor reaches P%d" % (seat + 1))
	for i in times:
		_tap(0, button)


## Square / X toggles the highlighted CPU seat.
func _close(seat: int) -> void:
	_step(seat, JOY_BUTTON_X)
	_check(panel.closed[seat], "P%d is None" % (seat + 1))


func _launched(count: int, bots: Array[int], humans: Array[int]) -> void:
	_tap(0, JOY_BUTTON_A)
	var arena := host.get_node_or_null("GladeMatch") as Arena
	_check(arena != null, "match launched")
	if not arena:
		return
	for i in 3:
		await physics_frame
	_check(arena.player_count == count, "%d fighters, got %d" % [count, arena.player_count])
	_check(arena.bot_seats == bots, "CPU seats %s, got %s" % [bots, arena.bot_seats])
	_check(Lobby.human_seats() == humans, "human seats %s, got %s" % [humans, Lobby.human_seats()])


func _toggle_and_seating() -> void:
	context = "toggle"
	await _boot()
	_step(2, JOY_BUTTON_DPAD_RIGHT, 2) # Expert
	for seat in [1, 2, 3]:
		_close(seat)
	_step(2, JOY_BUTTON_X)
	_check(not panel.closed[2] and panel.levels[2] == 3, "None toggles back to the same CPU tier")
	_step(2, JOY_BUTTON_X)
	_check(panel.closed == [false, true, true, true], "all of P2-P4 closed")
	# One fighter alone cannot start.
	_tap(0, JOY_BUTTON_A)
	_check(panel.players and not host.has_node("GladeMatch"), "solo start refused")
	_check(panel.notices.text(0) == "Need 2 fighters", "refusal is shown")
	# Done keeps the choice, and reopening shows it.
	_tap(0, JOY_BUTTON_Y)
	_check(not panel.players and host.menu.bot_seats.is_empty(), "Done adds no CPU")
	_tap(0, JOY_BUTTON_Y)
	_check(panel.players and panel.closed == [false, true, true, true], "None persists")
	# A guest cannot close seats.
	_step(3, JOY_BUTTON_X)
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	_tap(1, JOY_BUTTON_X)
	_check(panel.closed == [false, true, true, false], "guest cannot toggle")


func _mixes() -> void:
	context = "1P + 1 CPU, gap"
	await _boot()
	_close(1)
	_close(3)
	_step(2, JOY_BUTTON_DPAD_RIGHT, 2) # Expert
	await _launched(2, [1] as Array[int], [0] as Array[int])
	_check(host.bot_difficulty[1] == 3, "the P3 tier follows its CPU to seat 2")

	context = "2P, no CPU"
	await _boot()
	for seat in [1, 2, 3]:
		_close(seat)
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	await _launched(2, [] as Array[int], [0, 1] as Array[int])

	context = "3P, no CPU"
	await _boot()
	for seat in [1, 2, 3]:
		_close(seat)
	for id in [1, 2]:
		_connect(id, XBOX if id == 1 else PS5)
		_tap(id, JOY_BUTTON_A)
	await _launched(3, [] as Array[int], [0, 1, 2] as Array[int])

	context = "1P + 2 CPU"
	await _boot()
	_close(3)
	await _launched(3, [1, 2] as Array[int], [0] as Array[int])

	context = "default 4P"
	await _boot()
	await _launched(4, [1, 2, 3] as Array[int], [0] as Array[int])

	context = "2P + 2 CPU"
	await _boot()
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	await _launched(4, [2, 3] as Array[int], [0, 1] as Array[int])


func _claim_transitions() -> void:
	context = "claim and unclaim"
	await _boot()
	for seat in [1, 2, 3]:
		_close(seat)
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	_check(pads.seat_device(1) == 1, "a pad may join a None seat")
	_check(panel.notices.text(1) == "Joined", "join message")
	_tap(1, JOY_BUTTON_A)
	_check(Lobby.human_seats() == [0, 1], "duplicate pad takes no second seat")
	_check(panel.notices.text(1) == "Already joined", "duplicate message")
	_tap(1, JOY_BUTTON_B)
	_check(Lobby.human_seats() == [0] and panel.closed[1], "leave returns to None")
	_check(panel.notices.text(1) == "Left", "leave message")
	# Join into P2 and P3, then P2 leaves: the gap closes at launch and P3's
	# controller stays with its fighter.
	_tap(1, JOY_BUTTON_A)
	_connect(2, PS5)
	_tap(2, JOY_BUTTON_A)
	_tap(1, JOY_BUTTON_B)
	_check(Lobby.human_seats() == [0, 2], "gap at P2")
	await _launched(2, [] as Array[int], [0, 1] as Array[int])
	_check(pads.seat_device(1) == 2, "P3 pad now drives seat 2")
	_check(host.front.menu_owner == 0, "host unchanged")

	context = "disconnected human"
	await _boot()
	for seat in [1, 2, 3]:
		_close(seat)
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	pads.simulate_disconnect(1)
	_check(Lobby.human_seats() == [0, 1], "disconnect keeps the seat")
	_check(Lobby.status_text(pads, 1) == "Xbox  Disconnected", "disconnect status")


func _select_character() -> void:
	context = "select character"
	await _boot()
	_close(1)
	_close(3)
	_tap(0, JOY_BUTTON_Y) # Done
	for i in 12:
		if host.selector:
			break
		_tap(0, JOY_BUTTON_A)
		await process_frame
	_check(host.selector != null, "Select Character opens")
	if host.selector:
		_check(host.selector.ai == [-1, -1, 1, -1], "None wells stay empty, got %s" % [host.selector.ai])


func _feedback() -> void:
	context = "labels"
	await _boot()
	_check(Lobby.status_text(pads, 0) == "PS5  Ready", "PS5 label")
	_connect(1, XBOX)
	_tap(1, JOY_BUTTON_A)
	_check(Lobby.status_text(pads, 1) == "Xbox  Ready", "Xbox label")
	_connect(2, ["USB Gamepad", "03000000790000000600000010010000"])
	_tap(2, JOY_BUTTON_A)
	_check(Lobby.status_text(pads, 2) == "Controller  Ready", "generic label")
	_check(Lobby.status_text(pads, 3).is_empty(), "empty seat has no status")
	_check(Lobby.seat_caption(pads, 3, 1, true) == "None", "None caption")
	_check(Lobby.seat_caption(pads, 3, 1) == "CPU (Normal)", "CPU caption")
	pads.leave(2)
	pads.join_keyboard(1) # Taken by Xbox: refused.
	_check(Lobby.family(pads, 1) == "Xbox", "keyboard cannot take a pad seat")
	pads.leave(1)
	pads.join_keyboard(1)
	_check(Lobby.status_text(pads, 1) == "Keyboard  Ready", "keyboard label")
	# Messages expire after the same game time at any physics rate.
	context = "notice expiry"
	panel.notices.post(3, "Left")
	var start := Engine.get_process_frames()
	while not panel.notices.text(3).is_empty() and Engine.get_process_frames() - start < 1000:
		await process_frame
	var seconds := (Engine.get_process_frames() - start) * root.get_process_delta_time()
	_check(absf(seconds - Lobby.NOTICE_SECONDS) < .1, "expired after %.3f s" % seconds)
	host.free()
