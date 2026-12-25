class_name ControllerLobby
extends RefCounted
## The router owns all reservations. CPU choices and the number of fighters
## belong to the host.

const Router := preload("res://scripts/input/pad_router.gd")


## Roster while menus are open. Seats keep their positions for Select
## Character. CPUs only fill gaps below a human, or P2 for a lone player.
static func seat_roster(menu: Node, pads: Router, humans: Array[int]) -> void:
	menu.player_count = maxi(2, humans.back() + 1 if humans else 2)
	menu.keyboard_p1 = 0 in pads.keyboard_seats
	menu.bot_seats.clear()
	for seat in menu.player_count:
		if seat not in humans:
			menu.bot_seats.append(seat)


static func human_seats() -> Array[int]:
	var pads: Router = Engine.get_main_loop().root.get_node("Pads")
	var humans: Array[int] = []
	for seat in Router.Actions.SEATS:
		if pads.remembered_kind(seat) != &"":
			humans.append(seat)
	return humans
