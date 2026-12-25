extends "res://scripts/ui/controller_panel.gd"
## A child of CombatHUD, including the solo subclass. PadPause remains the
## only owner of SceneTree.paused.

const Settings := preload("res://scripts/ui/controller_settings.gd")
const Pause := preload("res://scripts/input/pad_pause.gd")
const Feedback := preload("res://scripts/input/pad_feedback.gd")
const PAUSE_CHOICES := ["Resume", "Controls", "Record", "End Session"]
var settings := Settings.new()
var feedback := Feedback.new()
var arena: Node
var pause: Pause
var solo := false
var details := false
var offer_rematch := false
var rematch := false


func _ready() -> void:
	super()
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(settings)
	add_child(feedback)
	settings.closed.connect(queue_redraw)
	hide()


func bind(host: Node) -> void:
	arena = host
	pause = arena._pause
	solo = arena.hud.player_count == 1
	pause.changed.connect(_pause_changed)
	pause.menu_input.connect(_paused_input)
	pads.match_join_requested.connect(_join_pad)
	feedback.bind(host, pads)
	pause.check_reservations()


func _exit_tree() -> void:
	if pads.match_join_requested.is_connected(_join_pad):
		pads.match_join_requested.disconnect(_join_pad)


func _pause_changed(manual: bool) -> void:
	cursor = 0
	settings.hide()
	visible = manual
	queue_redraw()


func _paused_input(event: InputEvent) -> void:
	if settings.visible:
		settings.handle(event)
		return
	var action := pads.ui_action(event)
	if _move(action, PAUSE_CHOICES.size()):
		return
	elif action == &"ui_cancel":
		pause.quit_to_menu()
	elif event.is_pressed() and (pads.event_action(event) == &"pause" or _pause_key(event)):
		pause.resume()
	elif action == &"ui_accept":
		match cursor:
			0: pause.resume()
			1:
				VoiceBank.cue(&"menu.accept")
				settings.open(true, solo)
				queue_redraw()
			3: pause.quit_to_menu()


func _pause_key(event: InputEvent) -> bool:
	return event is InputEventKey and Router.Actions.key(event) == KEY_F1


func _join_pad(device: int) -> void:
	if solo or pause.players <= 0:
		return
	if pause.roster_locked:
		# A mixed CLI lineup may claim predeclared human slots before
		# kickoff. Never fall through to a CPU or join during play.
		if arena.mode.remaining == arena.seconds:
			for seat in pads.preferred_seats:
				if seat not in arena.bot_seats and pads.join(device, seat, pause.players) >= 0:
					break
	else:
		_take_over(pads.join(device, -1, pause.players))


func _take_over(seat: int) -> void:
	if seat in arena.bot_seats and seat < arena.fighters.size():
		get_node("/root/Voices").ready_voice(seat)
		arena.bot_seats.erase(seat)
		arena.bot_seats.sort()
		arena.fighters[seat].release_action()
		get_viewport().set_input_as_handled()
		arena.hud.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not pause or get_tree().paused or event.is_echo():
		return
	if not solo and arena.hud.result >= 0:
		if pause.roster_locked and event is not InputEventKey and pads.event_seat(event) in arena.bot_seats:
			get_viewport().set_input_as_handled()
			return
		_result_input(event)
	elif not event.is_pressed():
		return
	elif _pause_key(event) and pause.players > 0:
		get_viewport().set_input_as_handled()
		pause.pause()
	elif can_join() and pads.ui_action(event) == &"ui_accept":
		var seat := pads.event_seat(event)
		if event is InputEventKey:
			for candidate in arena.bot_seats:
				if candidate in pads.keyboard_seats or pads.join_keyboard(candidate):
					seat = candidate
					break
		_take_over(seat)


func can_join() -> bool:
	return pause and not solo and not pause.roster_locked and not arena.bot_seats.is_empty() and pause.players > 0


func show_choices() -> void:
	# The winner freeze retires the match roster. The rematch menu still
	# needs every reservation and must consume any pending claims.
	pads.set_claim_filter(Callable())
	arena.set_physics_process(false)
	cursor = 0
	show()
	queue_redraw()


func _result_input(event: InputEvent) -> void:
	var action := pads.ui_action(event)
	if offer_rematch and not details and _move(action, 2):
		get_viewport().set_input_as_handled()
		return
	if action == &"ui_preset" or (details and (action == &"ui_cancel" or (offer_rematch and action == &"ui_accept"))):
		details = not details
		VoiceBank.cue(&"post.stats" if details else &"menu.back")
		# The existing automatic return clock waits while reading the scores.
		arena.set_physics_process(not details and not offer_rematch)
		visible = details or offer_rematch
		queue_redraw()
	elif action in [&"ui_accept", &"ui_cancel"]:
		rematch = offer_rematch and cursor == 0 and action == &"ui_accept"
		VoiceBank.cue(&"post.retry_menu" if action == &"ui_accept" else &"menu.back")
		pause.quit_to_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func _draw() -> void:
	if settings.visible:
		return
	if details:
		_draw_details()
	elif offer_rematch and arena.hud.result >= 0:
		_base()
		_choices(["Rematch", "Back to menu"], 587, 43)
		_well(Rect2(241, 652, 798, 57))
		Prompts.draw(self, pads, &"again", Vector2(640, 680), Prompts.TV.PROMPT, 772)
	else:
		_panel(Rect2(280, 152, 720, 434))
		_heading("Pause/Options", 218)
		for i in PAUSE_CHOICES.size():
			# Record is not available in this build: keep the row dimmed.
			var ink := ORANGE if i == cursor else (Color(1, 1, 1, .4) if i == 2 else Color.WHITE)
			_label(PAUSE_CHOICES[i], Vector2(640, 294 + i * 57), 34 if i == cursor else 30,
					ink, INK, 600, .68)
		Prompts.draw(self, pads, &"pause", Vector2(734, 547))


func _draw_details() -> void:
	_panel(Rect2(268, 90, 744, 540))
	_heading("Finished", 165)
	_label("Player", Vector2(506, 236), 31, Color.WHITE, INK)
	_label("Score", Vector2(812, 236), 31, Color.WHITE, INK)
	var order := range(arena.hud.player_count)
	var scores: PackedInt32Array = arena.hud.scores
	order.sort_custom(func(a, b): return a < b if scores[a] == scores[b] else scores[a] > scores[b])
	for i in order.size():
		var seat: int = order[i]
		var y := 300 + i * 60
		draw_line(Vector2(372, y - 28), Vector2(908, y - 28), CREAM, 2)
		_marker(seat, Vector2(410, y))
		_label("Player %d" % (seat + 1), Vector2(506, y), 27)
		_label(str(scores[seat]), Vector2(812, y), 27)
	Prompts.draw(self, pads, &"ok", Vector2(734, 590))
