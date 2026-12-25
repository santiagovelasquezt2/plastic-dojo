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
var replay: Callable
var replaying := false
var menu_owner := -1


static func fullscreen(args: PackedStringArray, detected: bool) -> bool:
	return "--windowed" not in args and ("--couch" in args or detected)


func _ready() -> void:
	menu.back_requested.connect(home)
	menu.hide()
	pads.auto_join = false
	title.claimed.connect(_claimed)
	title.reset.connect(_reset)
	title.selected.connect(_select)
	add_child(title)
	# A sibling after the cover: it draws on top, takes input first and applies
	# the TV safe area once.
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
	if title.waiting or host.selector or pads.is_claimant(event.device):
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
	if event is InputEventJoypadButton and event.pressed and (
			pads.event_action(event) == &"pause" or pads.ui_action(event) == &"ui_accept"):
		if menu_owner < 0 or pads.remembered_kind(menu_owner).is_empty():
			menu_owner = pads.join(event.device)
		elif pads.disconnected(menu_owner):
			# The host's pad is gone. Another player, or a new pad in the host's
			# seat, takes the menus so nobody is locked out.
			var seat := pads.event_seat(event)
			if seat < 0:
				seat = pads.adopt(event.device, menu_owner)
			if seat >= 0:
				menu_owner = seat
	get_viewport().set_input_as_handled()


func home() -> void:
	menu.hide()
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
	Lobby.seat_roster(menu, pads, humans)


func before_match(restart: Callable) -> void:
	replay = restart
	title.hide()
	pads.auto_join = true
	replaying = false


func after_match(arena: Node) -> void:
	if arena.hud.controller.rematch:
		# main.gd has copied the live roster, including any CPU takeovers.
		# Wait for the old controller's seat preferences to be released.
		replaying = true
		arena.tree_exited.connect(replay.call_deferred, CONNECT_ONE_SHOT)
		return
	var humans := Lobby.human_seats()
	if menu_owner not in humans:
		menu_owner = humans.front() if humans else -1
	roster(humans)
	home()
