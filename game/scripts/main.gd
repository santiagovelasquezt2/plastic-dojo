extends Node

const MATCH := preload("res://scenes/matches/glade_match.tscn")
# The current party host has two seats. A second pad owns P2 on launch.
var bot_seats: Array[int] = []
var bot_difficulty: Array[int] = [1, 1]
@onready var menu := $ModeLevelSelect


func _ready() -> void:
	if get_node("/root/Pads").connected_count() < 2:
		bot_seats.append(1)
	menu.stage_index = menu.STAGES.find("Glade")
	menu.confirmed.connect(_start_match)
	get_node("/root/Pads").seat_joined.connect(_new_player)
	menu.controllers.roster_changed.connect(_roster_changed)
	menu.controllers.open_scene.connect(_open_scene)


func _new_player(seat: int) -> void:
	if menu.visible:
		bot_seats.erase(seat)


func _roster_changed(humans: Array[int]) -> void:
	for seat in bot_difficulty.size():
		bot_seats.erase(seat)
		if seat not in humans and (seat > 0 or not humans.is_empty()):
			bot_seats.append(seat)


func _open_scene(path: String) -> void:
	var screen: Node = load(path).instantiate()
	if screen.has_signal("back_requested"):
		screen.start_in_slots = true
		screen.back_requested.connect(_close_scene.bind(screen), CONNECT_ONE_SHOT)
	else:
		screen.finished.connect(_close_scene.bind(screen), CONNECT_ONE_SHOT)
	menu.hide()
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(screen)


func _close_scene(screen: Node) -> void:
	screen.queue_free()
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()


func _start_match(stage: String, mode: String, _team: bool, seconds: int,
		score_limit: int, damage_scoring: bool) -> void:
	var path: String = menu.stage_path(stage)
	if not ResourceLoader.exists(path):
		menu.back()
		return
	menu.hide()
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	var arena := MATCH.instantiate()
	if stage != "Glade":
		arena.select_stage(load(path))
	arena.bot_seats.assign(bot_seats)
	arena.bot_difficulty.assign(bot_difficulty)
	arena.mode_name = mode
	arena.seconds = seconds
	arena.score_limit = score_limit
	arena.damage_scoring = damage_scoring
	arena.finished.connect(_return_to_menu.bind(arena), CONNECT_ONE_SHOT)
	add_child(arena)


func _return_to_menu(arena: Node) -> void:
	bot_seats.assign(arena.bot_seats)
	bot_difficulty.assign(arena.bot_difficulty)
	arena.queue_free()
	menu.back()
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()
