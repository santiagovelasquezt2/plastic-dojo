extends Node
## The graphical front end is optional for embedded match hosts, tools and
## command-line games. Keep the router in explicit-join mode on menu cards.
const Title := preload("res://scripts/ui/title_screen.gd")
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const Credits := preload("res://scripts/ui/credits_screen.gd")
const SoloChallenges := preload("res://scripts/challenges/solo_challenges.gd")

var title := Title.new()
var credits := Credits.new()
@onready var host := get_parent()
@onready var menu: Control = host.menu
@onready var pads: Router = menu.pads
@onready var panel: Control = menu.controllers
var party := false
var quick_play := false
## Quick Match was opened from the Multiplayer page, so Back returns there.
var quick_from_menu := false
var borrowed := -1
var restore_keyboard := false
var replay: Callable
var replaying := false
var menu_owner: int:
	get: return panel.owner_seat
	set(value): panel.owner_seat = value


static func fullscreen(args: PackedStringArray, detected: bool) -> bool:
	return "--windowed" not in args and ("--couch" in args or detected)


func _ready() -> void:
	panel.couch = true
	menu.back_requested.disconnect(panel.open)
	menu.back_requested.connect(home)
	menu.hide()
	pads.auto_join = false
	panel.lobby_closed.connect(_lobby_closed)
	title.claimed.connect(_claimed)
	title.reset.connect(_reset)
	title.selected.connect(_select)
	title.quick.play.connect(_quick_match)
	title.quick.cancelled.connect(_quick_cancelled)
	menu.quick_requested.connect(_quick_from_menu)
	add_child(title)
	# A sibling after the cover: it draws on top, takes input first and applies
	# the TV safe area once.
	title.settings.offer_credits = true
	title.settings.credits_requested.connect(_open_credits)
	credits.music = host.music
	credits.closed.connect(title.show)
	add_child(credits)


func _exit_tree() -> void:
	if is_instance_valid(pads):
		pads.auto_join = true


func _reset() -> void:
	for seat in 4:
		pads.leave(seat)
	menu_owner = -1
	party = false
	pads.auto_join = false


func _claimed(seat: int) -> void:
	menu_owner = seat
	roster(Lobby.human_seats())


func _input(event: InputEvent) -> void:
	# Gate menu input before it can change the legend family or reserve seats.
	if event is not InputEventJoypadButton and event is not InputEventJoypadMotion:
		return
	# Let Pads consume returning controllers' claims before a menu press
	# can transfer host ownership or launch an item.
	if title.waiting or panel.players or host.selector or pads.is_claimant(event.device):
		return
	# Guests may still be holding a direction when the round ends. Let
	# releases reach Pads so no combat state latches into the next round.
	if event is InputEventJoypadButton and not event.pressed:
		return
	if event is InputEventJoypadMotion and absf(event.axis_value) < Router.Actions.MENU_RELEASE:
		return
	if host.has_node("GladeMatch"):
		var arena := host.get_node("GladeMatch")
		if arena.hud.result < 0:
			return
	elif host.has_node("SoloChallenges") and not host.get_node("SoloChallenges").menu.visible:
		return
	if menu_owner >= 0 and pads.remembered_kind(menu_owner).is_empty():
		var humans := Lobby.human_seats()
		menu_owner = humans.front() if humans else -1
	if menu_owner >= 0 and pads.seat_device(menu_owner) == event.device:
		return
	if menu_owner < 0 or pads.remembered_kind(menu_owner).is_empty():
		if event is InputEventJoypadButton and event.pressed and (
				pads.event_action(event) == &"pause" or pads.ui_action(event) == &"ui_accept"):
			menu_owner = pads.join(event.device)
	get_viewport().set_input_as_handled()


func home() -> void:
	menu.hide()
	panel.hide()
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	pads.auto_join = false
	title.show()
	if menu_owner < 0:
		title.waiting = true


func _select(item: int) -> void:
	title.hide()
	match item:
		Title.Item.MULTIPLAYER:
			menu.show()
		Title.Item.CHALLENGES: host._open_scene("res://scenes/challenges/solo_challenges.tscn")
		Title.Item.TUTORIAL: host._open_scene("res://scenes/challenges/solo_challenges.tscn",
				SoloChallenges.Mode.TUTORIAL)
		Title.Item.EDITOR: host._open_scene("res://scenes/ui/character_editor.tscn")


func _open_credits() -> void:
	# The cover keeps its Options panel and cursor for the return.
	title.hide()
	credits.open()


func roster(humans: Array[int]) -> void:
	Lobby.seat_roster(menu, pads, humans, panel.levels, panel.closed, party)


func _lobby_closed(play: bool) -> void:
	party = true
	roster(Lobby.human_seats())
	if play:
		host._start_match(menu.STAGES[menu.stage_index], menu.MODES[menu.mode_index],
				menu.team, menu.time_limits[menu.time_index], menu.score_limit, menu.damage_scoring and menu.mode_index == 0)
	elif menu_owner < 0:
		home()


func _quick_from_menu() -> void:
	# Quick Match is not one of the 5 console Main Menu lines; the couch front end
	# offers it from the Multiplayer page (R1). The card draws over the cover.
	menu.hide()
	title.show()
	title.quick.open()
	quick_from_menu = true


func _quick_cancelled() -> void:
	if quick_from_menu:
		quick_from_menu = false
		title.hide()
		menu.show()


func _quick_match() -> void:
	var quick := title.quick
	quick_play = true
	quick_from_menu = false
	borrowed = menu_owner
	if borrowed > 0:
		# Keyboard reservations live outside the pad slots. As in Solo,
		# temporarily clear P1 so only the selecting pad controls it.
		restore_keyboard = 0 in pads.keyboard_seats
		if restore_keyboard:
			pads.leave(0)
		pads.swap_pad_slots(borrowed)
		menu_owner = 0
	menu.keyboard_p1 = 0 in pads.keyboard_seats
	menu.player_count = quick.count + 1
	menu.bot_seats.assign(range(1, menu.player_count))
	menu.bot_difficulty.fill(quick.difficulty)
	menu.bot_seed = quick.seed_value
	host._start_match(menu.STAGES[quick.resolve_stage()], menu.MODES[quick.mode], false, 180, 0, false)


func before_match(restart: Callable, selected := false) -> void:
	replay = restart
	title.hide()
	pads.auto_join = true
	if not quick_play and not replaying and not selected:
		if party:
			menu_owner = Lobby.start_roster(menu, pads, panel.levels, panel.closed, menu_owner)
		else:
			roster(Lobby.human_seats())
	replaying = false


func after_match(arena: Node) -> void:
	if arena.hud.controller.rematch:
		# main.gd has copied the live roster, including any CPU takeovers.
		# Wait for the old controller's seat preferences to be released.
		replaying = true
		arena.tree_exited.connect(replay.call_deferred, CONNECT_ONE_SHOT)
		return
	if borrowed > 0:
		if 0 in pads.keyboard_seats:
			pads.leave(0)
		pads.swap_pad_slots(borrowed)
		if restore_keyboard:
			pads.join_keyboard(0)
			restore_keyboard = false
		menu_owner = borrowed
	borrowed = -1
	quick_play = false
	var humans := Lobby.human_seats()
	if menu_owner not in humans:
		menu_owner = humans.front() if humans else -1
	roster(humans)
	home()
