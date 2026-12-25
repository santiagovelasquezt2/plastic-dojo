extends Node

const Front := preload("res://scripts/ui/title_screen_flow.gd")
const SoloChallenges := preload("res://scripts/challenges/solo_challenges.gd")
const SELECT := preload("res://scenes/ui/select_character.tscn")
const Selector := preload("res://scripts/ui/select_character.gd")
var front: Front
var selector: Selector
var editor_save_path := Selector.Parts.SAVE_PATH
var _seeded := false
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
var music := preload("res://scripts/audio/music_director.gd").new()
var _music_round := 0


## Headless hosts start on "Go!" unless they ask for the introductions.
var introductions := DisplayServer.get_name() != "headless"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_seeded = Array(args).any(func(arg: String): return arg.get_slice("=", 0) == "--seed")
	var connected: int = 0 if _seeded else menu.pads.pad_count()
	music.name = "MusicDirector"
	add_child(music)
	music.set_context(&"menu")
	if player_count == 2 and bot_seats.is_empty():
		player_count = maxi(2, connected)
		if connected < 2:
			bot_seats.append(1)
	menu.stage_index = menu.STAGES.find("Glade")
	menu.confirmed.connect(_confirm_settings)
	menu.pads.seat_joined.connect(_new_player)
	menu.controllers.roster_changed.connect(_roster_changed)
	menu.controllers.open_scene.connect(_open_scene)
	if DisplayServer.get_name() != "headless" and get_tree().current_scene == self:
		if Front.fullscreen(args, connected > 0):
			get_window().mode = Window.MODE_FULLSCREEN
		elif "--windowed" in args:
			get_window().mode = Window.MODE_WINDOWED
		if "--couch" in args or connected > 0:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_debug_launch(args)
	if not has_node("GladeMatch") and DisplayServer.get_name() != "headless" and get_tree().current_scene == self:
		begin_title()


func begin_title() -> void:
	front = Front.new()
	add_child(front)


func _new_player(seat: int) -> void:
	if menu.visible:
		player_count = maxi(player_count, seat + 1)
		bot_seats.erase(seat)


func _roster_changed(humans: Array[int]) -> void:
	if front:
		front.roster(humans)
		return
	# Clearing the lobby restores the default duel. Otherwise keep CPU slots
	# and include the highest occupied seat, even if earlier seats are empty.
	player_count = 2 if humans.is_empty() else maxi(player_count, humans.max() + 1)
	menu.keyboard_p1 = 0 in menu.pads.keyboard_seats
	bot_seats.clear()
	for seat in player_count:
		if seat not in humans and (seat > 0 or not humans.is_empty()):
			bot_seats.append(seat)


func _open_scene(path: String, start_mode := -1) -> void:
	if front:
		menu.pads.auto_join = path.contains("solo_challenges")
	var screen: Node = load(path).instantiate()
	if start_mode >= 0:
		var solo: SoloChallenges = screen as SoloChallenges
		if solo:
			solo.start_mode = start_mode
	if front and screen is SoloChallenges:
		screen.owner_seat = maxi(0, front.menu_owner)
	music.set_context(path.get_file().get_basename())
	if screen.has_signal("back_requested"):
		screen.start_in_slots = true
		screen.save_path = editor_save_path
		screen.back_requested.connect(_close_scene.bind(screen), CONNECT_ONE_SHOT)
	else:
		screen.finished.connect(_close_scene.bind(screen), CONNECT_ONE_SHOT)
	menu.hide()
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(screen)
	if screen.has_signal(&"challenge_completed"):
		screen.menu.visibility_changed.connect(_solo_music.bind(screen))
		screen.challenge_completed.connect(music.set_context.bind(&"results").unbind(3))


func _solo_music(screen: Node) -> void:
	if screen.menu.visible:
		music.set_context(&"challenges")
	else:
		music.play_challenge(screen.mode)


func _close_scene(screen: Node) -> void:
	music.set_context(&"menu")
	screen.queue_free()
	if front:
		front.home()
		return
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()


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
	_seeded = options.has("seed")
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
		bot_seats.sort()
	else:
		var humans := 1 if _seeded else maxi(1, menu.pads.pad_count() + int(menu.keyboard_p1))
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


func _confirm_settings(stage: String, mode: String, team: bool, seconds: int,
		score_limit: int, damage_scoring: bool) -> void:
	# Embedded hosts supply their own lineup and retain the six-argument API.
	if not front:
		_start_match(stage, mode, team, seconds, score_limit, damage_scoring)
		return
	menu.hide()
	selector = SELECT.instantiate()
	selector.owner_seat = front.menu_owner
	selector.stage_index = menu.stage_index
	selector.mode_index = menu.mode_index
	selector.save_path = editor_save_path
	if front.party:
		# The Players lobby already chose who fills P2-P4. Keep its CPUs and
		# tiers; without the lobby AI Setup starts at None as in reference.
		selector.carry_ai(bot_seats, bot_difficulty, player_count)
	selector.back_requested.connect(_cancel_selection)
	selector.launch.connect(_play_selection.bind(stage, mode, team, seconds, score_limit, damage_scoring))
	music.set_context(&"select_character")
	add_child(selector)


func _cancel_selection() -> void:
	selector.queue_free()
	selector = null
	music.set_context(&"menu")
	menu.show()
	menu.accept() # The confirmed card is on Mode. Reopen the same settings.


func _play_selection(lineup: Array[Dictionary], stage: String, mode: String, team: bool,
		seconds: int, score_limit: int, damage_scoring: bool) -> void:
	front.menu_owner = selector.owner_seat
	selector.queue_free()
	selector = null
	player_count = lineup.size()
	bot_seats.clear()
	menu.custom_slots.clear()
	# The arena has contiguous spawn indices. Compact empty wells only, never
	# insert an extra CPU or separate a controller from its chosen costume.
	for i in player_count:
		var entry := lineup[i]
		if entry.bot:
			bot_seats.append(i)
		elif entry.seat != i:
			menu.pads.move_reservation(entry.seat, i)
			if front.menu_owner == entry.seat:
				front.menu_owner = i
		bot_difficulty[i] = entry.difficulty
		menu.custom_slots.append(entry.custom_slot)
	menu.keyboard_p1 = 0 in menu.pads.keyboard_seats
	_start_match(stage, mode, team, seconds, score_limit, damage_scoring, lineup)


func _start_match(stage: String, mode: String, team: bool, seconds: int,
		score_limit: int, damage_scoring: bool, lineup: Array[Dictionary] = []) -> void:
	var path: String = menu.stage_path(stage)
	if not ResourceLoader.exists(path):
		menu.back()
		return
	# A rematch goes straight from results to the same stage and keeps its music.
	var replaying := front != null and front.replaying
	if not replaying:
		music.set_context(&"loading")
	menu.hide()
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	if front:
		front.before_match(_start_match.bind(stage, mode, team, seconds, score_limit, damage_scoring, lineup),
				not lineup.is_empty())
	if menu.keyboard_p1 and 0 not in bot_seats:
		menu.pads.join_keyboard(0)
	# The menu is 2D. Replace its viewport's space before any stage body
	# enters so Jolt assigns the same body IDs on every rematch.
	# Keep the previous scenario alive while RenderingServer detaches it.
	var _old_world := get_viewport().world_3d
	get_viewport().world_3d = World3D.new()
	var arena := MATCH.instantiate()
	var all_bots := true
	for i in player_count:
		if i not in bot_seats:
			all_bots = false
			break
	arena.roster_locked = _seeded or all_bots
	if stage != "Glade":
		arena.select_stage(load(path))
	arena.player_count = player_count
	arena.team = team
	arena.keyboard_p1 = menu.keyboard_p1
	arena.bot_seed = menu.bot_seed
	arena.bot_seats.assign(bot_seats)
	arena.bot_difficulty.assign(bot_difficulty)
	arena.custom_slots.assign(menu.custom_slots)
	arena.selection = lineup
	arena.mode_name = mode
	arena.seconds = seconds
	arena.score_limit = score_limit
	arena.damage_scoring = damage_scoring
	arena.introduce = introductions and front != null and not replaying
	arena.finished.connect(_return_to_menu.bind(arena), CONNECT_ONE_SHOT)
	add_child(arena)
	arena.hud.controller.offer_rematch = front != null
	if not replaying:
		music.play_match(stage, _music_round)
		_music_round += 1
	arena.mode.round_ended.connect(music.set_context.bind(&"results").unbind(1))


func _return_to_menu(arena: Node) -> void:
	if not front or not arena.hud.controller.rematch:
		music.set_context(&"menu")
	player_count = arena.player_count
	bot_seats.assign(arena.bot_seats)
	bot_difficulty.assign(arena.bot_difficulty)
	menu.bot_seed = arena.bot_seed
	if arena.selection.is_empty() or arena.hud.controller.rematch:
		menu.custom_slots.assign(arena.custom_slots)
	else:
		menu.custom_slots.clear()
	menu.keyboard_p1 = arena.keyboard_p1
	menu.team = arena.team
	arena.queue_free()
	if menu.page != menu.Page.LEVEL:
		menu.back()
	if front:
		front.after_match(arena)
		return
	menu.process_mode = Node.PROCESS_MODE_INHERIT
	menu.show()
