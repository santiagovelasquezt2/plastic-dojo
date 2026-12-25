class_name ControllerLobby
extends RefCounted
## The router owns all reservations, including explicit keyboard layouts.
## CPU choices, difficulty and the number of fighters belong to the host.

const Router := preload("res://scripts/input/pad_router.gd")
const Profiles := preload("res://scripts/ai/bot_profiles.gd")
const NOTICE_SECONDS := 1.5


## Short join/leave messages, one for each seat.
class Notices extends RefCounted:
	var _text: Array[String] = ["", "", "", ""]
	var _left: Array[float] = [0.0, 0.0, 0.0, 0.0]

	func post(seat: int, message: String) -> void:
		_text[seat] = message
		_left[seat] = NOTICE_SECONDS

	func text(seat: int) -> String:
		return _text[seat]

	func clear() -> void:
		_text.fill("")
		_left.fill(0.0)

	## True when a message expired, so the panel must redraw.
	func tick(delta: float) -> bool:
		var expired := false
		for seat in 4:
			if _text[seat].is_empty():
				continue
			_left[seat] -= delta
			if _left[seat] <= 0.0:
				_text[seat] = ""
				expired = true
		return expired


## Seats that will fight: every human, P1, and each P2-P4 CPU seat that is not
## closed ("None" in the reference AI Setup).
static func fighters(humans: Array[int], closed: Array[bool]) -> Array[int]:
	var seats: Array[int] = []
	for seat in Router.Actions.SEATS:
		if seat == 0 or seat in humans or not closed[seat]:
			seats.append(seat)
	return seats


## Roster while menus are open. Seats keep their positions for Select
## Character. Without the Players lobby, CPUs only fill gaps below a human.
static func seat_roster(menu: Node, pads: Router, humans: Array[int], levels: Array[int],
		closed: Array[bool], party: bool) -> void:
	var seats := fighters(humans, closed) if party else humans
	menu.player_count = maxi(2, seats.back() + 1 if seats else 2)
	menu.keyboard_p1 = 0 in pads.keyboard_seats
	menu.bot_seats.clear()
	for seat in menu.player_count:
		if seat not in humans and (not party or seat in seats):
			menu.bot_seats.append(seat)
	menu.bot_difficulty.assign(levels)


## Roster for a launch straight from the lobby. The arena needs contiguous
## seats, so close the gaps that None leaves. Returns the host's new seat.
static func start_roster(menu: Node, pads: Router, levels: Array[int], closed: Array[bool],
		host: int) -> int:
	var humans := human_seats()
	var seats := fighters(humans, closed)
	var new_host := host
	menu.player_count = seats.size()
	menu.bot_seats.clear()
	for i in seats.size():
		var seat := seats[i]
		menu.bot_difficulty[i] = levels[seat]
		if seat not in humans:
			menu.bot_seats.append(i)
		elif seat != i:
			pads.move_reservation(seat, i)
			if seat == host:
				new_host = i
	menu.keyboard_p1 = 0 in pads.keyboard_seats
	return new_host


static func family(pads: Router, seat: int) -> String:
	match pads.remembered_kind(seat):
		&"playstation":
			var label := pads.seat_label(seat)
			return "PS5" if "PS5" in label or "DualSense" in label else "PlayStation"
		&"xbox": return "Xbox"
		&"switch": return "Switch"
		&"keyboard": return "Keyboard"
		&"": return ""
	return "Controller"


## Line under the player name: device family and seat state, or a message.
static func status_text(pads: Router, seat: int, message := "") -> String:
	var kind := family(pads, seat)
	if kind.is_empty():
		return message
	var state := "Disconnected" if pads.disconnected(seat) else "Ready"
	return "%s  %s" % [kind, message if message else state]


static func seat_caption(pads: Router, seat: int, level: int, off := false) -> String:
	if not pads.remembered_kind(seat).is_empty():
		return pads.seat_label(seat).trim_suffix(" Wireless Controller")
	return "None" if off else "CPU (%s)" % Profiles.NAMES[level]


# The front end keeps its Players panel alive across cards. A separate
# canvas keeps this prompt visible even when that panel's parent is hidden.
class ClaimBanner extends "res://scripts/ui/controller_panel.gd":
	func _ready() -> void:
		super()
		Prompts.TV.fit(self)

	func _draw() -> void:
		var seat := pads.claim_seat
		if seat < 0 or get_tree().paused:
			return
		_base()
		var kind := Prompts.kind_for(pads, seat)
		draw_texture_rect(PANEL, Rect2(200, 12, 880, 126), false)
		_device(kind, Vector2(300, 73), .67)
		_marker(seat, Vector2(408, 50), 1.1)
		_label(Prompts.claim_text(pads), Vector2(735, 49), 28, INK, Color.TRANSPARENT, 594)
		Prompts.TV.prompt(self, kind, Prompts.claim_controls(pads), Vector2(723, 98), 594)


static func human_seats() -> Array[int]:
	var pads: Router = Engine.get_main_loop().root.get_node("Pads")
	var humans: Array[int] = []
	for seat in Router.Actions.SEATS:
		if pads.remembered_kind(seat) != &"":
			humans.append(seat)
	return humans


static func join_keyboard(pads: Router) -> int:
	for seat in 2:
		if pads.join_keyboard(seat):
			return seat
	return -1


static func toggle_keyboard(pads: Router, seat: int) -> void:
	if seat in pads.keyboard_seats:
		pads.leave(seat)
	else:
		pads.join_keyboard(seat)


static func handle(pads: Router, event: InputEvent) -> bool:
	# Returns true when the player requests a return to the level card.
	if event.is_echo() or not event.is_pressed():
		return false
	var action := pads.ui_action(event)
	if event is InputEventKey:
		match Router.Actions.key(event):
			KEY_TAB: return true
			KEY_1: toggle_keyboard(pads, 0)
			KEY_2: toggle_keyboard(pads, 1)
		if action == &"ui_accept":
			join_keyboard(pads)
		elif action == &"ui_cancel":
			if pads.keyboard_seats.is_empty():
				return true
			pads.leave(pads.keyboard_seats.back())
	elif event is InputEventJoypadButton:
		var seat := pads.event_seat(event)
		if pads.event_action(event) == &"pause":
			if seat < 0:
				pads.join(event.device)
				return false
			return true
		if action == &"ui_accept":
			pads.join(event.device)
		elif action == &"ui_cancel":
			if seat < 0:
				return true
			pads.leave(seat)
	return false
