class_name ControllerLobby
extends RefCounted
## The router owns all reservations, including explicit keyboard layouts.
## CPU choices, difficulty and the number of fighters belong to the host.

const Router := preload("res://scripts/input/pad_router.gd")


# The front end keeps its Players panel alive across cards. A separate
# canvas keeps this prompt visible even when that panel's parent is hidden.
class ClaimBanner extends "res://scripts/ui/controller_panel.gd":
	func _ready() -> void:
		super()
		Prompts.TV.fit(self)

	func _draw() -> void:
		var seat := pads.claim_seat
		if seat < 0 or pads.match_join_requested.has_connections():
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
