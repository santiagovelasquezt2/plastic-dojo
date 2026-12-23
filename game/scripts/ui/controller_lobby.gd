class_name ControllerLobby
extends RefCounted
## The router owns all reservations, including explicit keyboard layouts.
## CPU choices, difficulty and the number of fighters belong to the host.

const Router := preload("res://scripts/input/pad_router.gd")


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
