extends Node

const MATCH := preload("res://scenes/matches/glade_match.tscn")
# The menu owns the lineup across rounds. Keep the host API for callers
# that configure a match directly before entering the tree.
var player_count: int:
	get: return $ModeLevelSelect.player_count
	set(value): $ModeLevelSelect.player_count = value
var bot_seats: Array[int]:
	get: return $ModeLevelSelect.bot_seats
	set(value): $ModeLevelSelect.bot_seats = value
var bot_difficulty: Array[int]:
	get: return $ModeLevelSelect.bot_difficulty
	set(value): $ModeLevelSelect.bot_difficulty = value
@onready var menu := $ModeLevelSelect


func _ready() -> void:
	var connected: int = menu.pads.connected_count()
	if player_count == 2 and bot_seats.is_empty():
		player_count = maxi(2, connected)
		if connected < 2:
			bot_seats.append(1)
	menu.stage_index = menu.STAGES.find("Glade")
	menu.confirmed.connect(_start_match)
	_debug_launch(OS.get_cmdline_user_args())


func _debug_launch(args: PackedStringArray) -> void:
	var options := {}
	for arg in args:
		if arg.begins_with("--"):
			options[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	if not options.has("players"):
		return
	var stage: String = options.get("stage", "Glade")
	var mode: String = options.get("mode", "Deathmatch")
	if stage not in menu.STAGES or mode not in menu.MODES or options.players not in ["2", "3", "4"]:
		push_warning("Use --players=2, 3 or 4 and a stage and mode from the multiplayer menu.")
		return
	player_count = int(options.players)
	menu.stage_index = menu.STAGES.find(stage)
	menu.mode_index = menu.MODES.find(mode)
	menu.team = options.has("teams")
	menu.keyboard_p1 = options.has("keyboard")
	menu.bot_seed = int(options.get("seed", "1"))
	bot_seats.clear()
	if options.has("bots"):
		for token in options.bots.split(",", false):
			var i := int(token)
			if token.is_valid_int() and i >= 0 and i < player_count and i not in bot_seats:
				bot_seats.append(i)
	else:
		var humans := maxi(1, menu.pads.connected_count() + int(menu.keyboard_p1))
		bot_seats.assign(range(humans, player_count))
	var levels: PackedStringArray = options.get("difficulty", "1").split(",")
	bot_difficulty.clear()
	for i in player_count:
		bot_difficulty.append(clampi(int(levels[mini(i, levels.size() - 1)]), 0, 4))
	menu.custom_slots.clear()
	for slot in options.get("custom", "").split(",", false):
		menu.custom_slots.append(int(slot))
	var duration := clampi(int(options.get("seconds", "180")), 1, 5999)
	_start_match(stage, mode, menu.team, duration, 0, false)


func _start_match(stage: String, mode: String, team: bool, seconds: int,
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
	arena.player_count = player_count
	arena.team = team
	arena.keyboard_p1 = menu.keyboard_p1
	arena.bot_seed = menu.bot_seed
	arena.bot_seats.assign(bot_seats)
	arena.bot_difficulty.assign(bot_difficulty)
	arena.custom_slots.assign(menu.custom_slots)
	arena.mode_name = mode
	arena.seconds = seconds
	arena.score_limit = score_limit
	arena.damage_scoring = damage_scoring
	arena.finished.connect(_return_to_menu.bind(arena), CONNECT_ONE_SHOT)
	add_child(arena)


func _return_to_menu(arena: Node) -> void:
	player_count = arena.player_count
	bot_seats.assign(arena.bot_seats)
	bot_difficulty.assign(arena.bot_difficulty)
	menu.bot_seed = arena.bot_seed
	menu.custom_slots.assign(arena.custom_slots)
	menu.keyboard_p1 = arena.keyboard_p1
	menu.team = arena.team
	arena.queue_free()
	if menu.page != menu.Page.LEVEL:
		menu.back()
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()
