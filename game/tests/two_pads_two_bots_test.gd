extends SceneTree
## An evening at the TV: a DualSense and an Xbox pad at the same time, and two CPUs
## that fight back. Every press of a free fighter becomes his move on the next physics
## tick, on both pads alike, and never moves another seat. Then the Bluetooth of one
## pad drops out: nothing is shown, nothing pauses, the other three fight on, and the
## pad works again from its first press, whichever bus or number it comes back with.

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MAIN := preload("res://scenes/main.tscn")
const PAD_NAMES := ["DualSense Wireless Controller", "Xbox Series X Controller"]
# Name on USB, vendor, product.
const PADS := [["PS5 Controller", 0x054c, 0x0ce6], ["Xbox Series X Controller", 0x045e, 0x0b12]]
const MOVES := {JOY_BUTTON_X: &"punch", JOY_BUTTON_Y: &"kick", JOY_BUTTON_B: &"guard",
	JOY_BUTTON_RIGHT_SHOULDER: &"grab", JOY_BUTTON_A: &"jump", JOY_BUTTON_LEFT_SHOULDER: &"firefly"}
const STICK := [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(.65, 0), Vector2(-.65, 0),
	Vector2(.75, .66), Vector2(-.75, .66), Vector2(0, -1)]

var pads: Router
var hz := 60
var checks := 0
var failures := 0
var host: Node
var arena: Node
# The numbers that the system gives the two pads are not the seats.
var device := [6, 3]
var hands := [{}, {}]
# Presses, those of a free fighter, those that became his move on the next tick, those
# that met a blow on that very tick.
var tally := [{pressed = 0, free = 0, at_once = 0, struck = 0}, {pressed = 0, free = 0, at_once = 0, struck = 0}]
var moves := [0, 0, 0, 0] # Of each seat, bots included.
var _did := [&"", &"", &"", &""]
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[TWO_PADS] FAIL %d Hz %s got %s" % [hz, label, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.deadzone = 0
	rng.seed = 20
	host = MAIN.instantiate()
	root.add_child(host)
	for seat in 2:
		_connect(seat, device[seat])
		pads.join(device[seat], seat)
	_check(pads.seat_kinds.slice(0, 2) == [&"playstation", &"xbox"], "PS5 pad in seat 1, Xbox pad in seat 2", pads.seat_kinds)
	host.player_count = 4
	host.bot_seats.assign([2, 3])
	host.bot_difficulty.assign([1, 1, 1, 2])
	host._start_match("Glade", "Deathmatch", false, 600, 0, false)
	arena = host.get_node("GladeMatch")
	for i in 30 * hz / 60:
		await physics_frame
	await _play([0], 6)
	await _play([1], 6)
	await _play([0, 1], 12)
	for seat in 2:
		await _drop_out(seat)
	await _stranger()
	for i in 10:
		if tally[0].free >= 25 and tally[1].free >= 25:
			break
		await _play([0, 1], 4)
	for seat in 2:
		var t: Dictionary = tally[seat]
		_check(t.free >= 25, PAD_NAMES[seat] + " enough presses of a free fighter", t)
		_check(t.at_once == t.free, PAD_NAMES[seat] + " every one of them a move on the next tick", t)
	_check(moves[2] > 10 and moves[3] > 10, "the CPUs fight too", moves)
	host.free()
	for seat in 2:
		pads.leave(seat)
		pads.simulate_disconnect(device[seat])
	print("[TWO_PADS] %d Hz PS5 %s, Xbox %s, moves of the four seats %s" % [hz, tally[0], tally[1], moves])
	print("[TWO_PADS] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _connect(seat: int, id: int, usb := false) -> void:
	pads.simulate_connect(id, PADS[seat][0] if usb else PAD_NAMES[seat], "%s%d" % ["0300" if usb else "0500", seat],
			PADS[seat][1], PADS[seat][2], "unit%d" % seat)


func _stick(seat: int, v: Vector2) -> void:
	pads.simulate_motion(device[seat], JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(device[seat], JOY_AXIS_LEFT_Y, -v.y)


## On his feet, empty hands, nothing in progress: any button must act at once.
static func _free(f: Fighter) -> bool:
	return f.health > 0 and f.grounded and f.action == &"" and not f.in_hitstun() and not f.knocked_down \
			and not f.held_by and not f.carrying and not f.held_prop and not f.holding_prop and not f.grip \
			and (f._jump_clock < 0 or f._jump_clock >= 7) and f._request == &""


static func _struck(f: Fighter) -> bool:
	return f.health <= 0 or f.in_hitstun() or f.knocked_down or is_instance_valid(f.held_by)


## Both hands of a player: a new stick position every 10 to 25 frames, moved at the
## speed of a thumb, and a button every 15 to 40.
func _hand(seat: int, tick: int) -> StringName:
	var hand: Dictionary = hands[seat]
	if hand.is_empty():
		hand.merge({stick = Vector2.ZERO, goal = Vector2.ZERO, turn = tick, next = tick + seat, button = -1, up = 0})
	if tick >= hand.turn:
		hand.goal = STICK[rng.randi_range(0, STICK.size() - 1)]
		hand.turn = tick + rng.randi_range(10, 25) * hz / 60
	if hand.stick != hand.goal:
		hand.stick = hand.stick.move_toward(hand.goal, 2.0 / (.05 * hz)) # 50 ms from edge to edge.
		_stick(seat, hand.stick)
	if hand.button >= 0 and tick >= hand.up:
		pads.simulate_button(device[seat], hand.button, false)
		hand.button = -1
	if tick < hand.next or hand.button >= 0:
		return &""
	hand.button = MOVES.keys()[rng.randi_range(0, MOVES.size() - 1)]
	hand.up = tick + rng.randi_range(3, 9) * hz / 60
	hand.next = tick + rng.randi_range(15, 40) * hz / 60
	pads.simulate_button(device[seat], hand.button, true)
	return MOVES[hand.button]


func _let_go(seat: int) -> void:
	if hands[seat].get("button", -1) >= 0:
		pads.simulate_button(device[seat], hands[seat].button, false)
	if hands[seat].get("stick", Vector2.ZERO) != Vector2.ZERO:
		_stick(seat, Vector2.ZERO)
	hands[seat] = {}


func _play(seats: Array, seconds: float) -> void:
	for tick in roundi(seconds * hz):
		var asked := {}
		var idle := {}
		for seat in 2:
			var f: Fighter = arena.fighters[seat]
			if seat in seats:
				var free := _free(f)
				var chi: int = f.chi
				var move := _hand(seat, tick)
				if move != &"":
					tally[seat].pressed += 1
					if free and (move != &"firefly" or chi > 0):
						asked[seat] = move
			elif _free(f):
				idle[seat] = f
		await physics_frame
		for seat in 4:
			var move: StringName = arena.fighters[seat].action
			moves[seat] += int(move != &"" and move != _did[seat])
			_did[seat] = move
		for seat in asked:
			var f: Fighter = arena.fighters[seat]
			if _struck(f):
				tally[seat].struck += 1 # A blow landed on this very tick.
				continue
			tally[seat].free += 1
			# A stick held up makes the blow a rising one: heavy_punch, heavy_kick.
			var acts: bool = (not f.grounded or f._jump_clock >= 0) if asked[seat] == &"jump" \
					else f.action.trim_prefix("heavy_") == asked[seat]
			tally[seat].at_once += int(acts)
			_check(acts, "%s %s on the next tick" % [PAD_NAMES[seat], asked[seat]], [f.action, f.grounded])
		for seat in idle:
			if is_instance_valid(idle[seat]) and idle[seat] == arena.fighters[seat] and not _struck(idle[seat]):
				_check(idle[seat].action == &"" and idle[seat]._axis == 0, PAD_NAMES[seat] + " at rest: the other pad moves nobody else",
						[idle[seat].action, idle[seat]._axis])
	for seat in seats:
		_let_go(seat)
	for i in 10 * hz / 60:
		await physics_frame


## Everything on the screen that is not the fight itself.
func _on_screen() -> Array:
	var shown := []
	for node: Control in host.find_children("*", "Control", true, false):
		if node.is_visible_in_tree():
			shown.append(host.get_path_to(node))
	return shown


func _drop_out(seat: int) -> void:
	var other := 1 - seat
	var label: String = PAD_NAMES[seat]
	# Caught in a run with the guard button down.
	_stick(seat, Vector2(1, 0))
	pads.simulate_button(device[seat], JOY_BUTTON_B, true)
	for i in 6 * hz / 60:
		await physics_frame
	var shown := _on_screen()
	var clock: float = arena.mode.remaining
	var old: int = device[seat]
	pads.simulate_disconnect(old)
	hands[seat] = {}
	var before: int = moves[other]
	for i in 2:
		await physics_frame
	var f: Fighter = arena.fighters[seat]
	_check(f._axis == 0 and (f.action != &"guard" or not f._hold), label + " lost: the fighter lets go", [f._axis, f.action])
	for i in 5: # Longer if the CPUs have him on the floor.
		await _play([other], 3)
		if moves[other] > before:
			break
	_check(not paused and arena.mode.remaining < clock - 2.5, label + " lost: the match goes on", arena.mode.remaining)
	_check(_on_screen().all(func(path): return path in shown), label + " lost: nothing new on the screen",
			_on_screen().filter(func(path): return path not in shown))
	_check(moves[other] > before, label + " lost: the other player fights on", moves)
	_check(seat not in arena.bot_seats and pads.disconnected(seat), label + " lost: no CPU takes the seat")
	# Back on the cable, with another number and another name.
	device[seat] = old + 2
	_connect(seat, device[seat], true)
	_check(pads.seat_device(seat) == device[seat] and pads.device_kind(seat) == [&"playstation", &"xbox"][seat],
			label + " back in its seat", pads.seat_device(seat))
	_check(not paused and _on_screen().all(func(path): return path in shown), label + " back: nothing new on the screen")
	for i in 300:
		if _free(arena.fighters[seat]):
			break
		await physics_frame
	f = arena.fighters[seat]
	_check(_free(f), label + " back: on his feet")
	pads.simulate_button(device[seat], JOY_BUTTON_X, true)
	await physics_frame
	_check(f.action == &"punch" or _struck(f), label + " back: the first press is a punch", f.action)
	pads.simulate_button(device[seat], JOY_BUTTON_X, false)


## A third pad wakes up on the sofa. Until its owner asks for a seat it does nothing.
func _stranger() -> void:
	var shown := _on_screen()
	pads.simulate_connect(9, "Xbox Wireless Controller", "0500guest", 0x045e, 0x0b13, "guest")
	pads.simulate_motion(9, JOY_AXIS_LEFT_X, 1)
	for button in [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER]:
		pads.simulate_button(9, button, true)
		pads.simulate_button(9, button, false)
	await _play([0, 1], 2)
	_check(not paused and arena.bot_seats == [2, 3] and pads.event_seat(_probe(9)) < 0, "a third pad takes no seat by itself", arena.bot_seats)
	_check(_on_screen().all(func(path): return path in shown), "a third pad shows nothing",
			_on_screen().filter(func(path): return path not in shown))
	pads.simulate_disconnect(9)


func _probe(id: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = id
	return event
