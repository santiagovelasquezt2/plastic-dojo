extends Node

const GLADE := preload("res://scenes/matches/glade_match.tscn")
@onready var menu := $ModeLevelSelect


func _ready() -> void:
	menu.stage_index = menu.STAGES.find("Glade")
	menu.confirmed.connect(_start_match)


func _start_match(stage: String, _mode: String, _team: bool, seconds: int,
		score_limit: int, _damage_scoring: bool) -> void:
	if stage != "Glade":
		menu.back()
		return
	menu.hide()
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	var arena := GLADE.instantiate()
	arena.seconds = seconds
	arena.score_limit = score_limit
	arena.finished.connect(_return_to_menu.bind(arena), CONNECT_ONE_SHOT)
	add_child(arena)


func _return_to_menu(arena: Node) -> void:
	arena.queue_free()
	menu.back()
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()
