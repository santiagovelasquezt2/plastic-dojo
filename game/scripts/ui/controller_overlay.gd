extends "res://scripts/ui/controller_panel.gd"
## A child of CombatHUD, including the solo subclass. PadPause remains the
## only owner of SceneTree.paused and the list of interrupted seats.

const Settings := preload("res://scripts/ui/controller_settings.gd")
const Pause := preload("res://scripts/input/pad_pause.gd")
const Feedback := preload("res://scripts/input/pad_feedback.gd")
const PAUSE_CHOICES := ["Resume", "Controls", "Record", "End Session"]
var settings := Settings.new()
var feedback := Feedback.new()
var arena: Node
var pause: Pause
var missing := -1:
	get:
		if missing >= 0 and pads.claim_seat >= 0:
			return pads.claim_seat
		return missing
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
	settings.identify.connect(_identify)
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


func _identify(seat: int, lit: bool) -> void:
	arena.hud.identifying = seat if lit else -1
	arena.hud.queue_redraw()


func _pause_changed(manual: bool, lost: Array) -> void:
	missing = -1 if lost.is_empty() else lost.front()
	cursor = 0
	settings.cancel_identify()
	settings.hide()
	visible = manual or missing >= 0
	queue_redraw()


func _paused_input(event: InputEvent) -> void:
	if settings.visible:
		settings.handle(event)
		return
	var action := pads.ui_action(event)
	if missing >= 0:
		_disconnect_input(action, event)
	elif _move(action, PAUSE_CHOICES.size()):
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
				settings.open(false, solo)
				queue_redraw()
			3: pause.quit_to_menu()


func _disconnect_input(action: StringName, event: InputEvent) -> void:
	if pads.claim_seat >= 0 and action == &"ui_cancel":
		pads.cancel_claim()
		return
	if pause.roster_locked:
		if action == &"ui_accept":
			pause.quit_to_menu()
		return
	if _move(action, 2):
		return
	if event is InputEventKey and event.pressed and Router.Actions.key(event) == KEY_K and missing < 2:
		_replace(false)
	elif action == &"ui_accept":
		if cursor == 0:
			_replace(not solo)
		else:
			for seat in pause.players:
				if pads.seat_device(seat) < 0 and pads.remembered_kind(seat) not in [&"", &"keyboard"]:
					pads.leave(seat)
			pause.quit_to_menu()


func _replace(cpu: bool) -> void:
	var seat := missing
	pads.leave(seat)
	if cpu:
		if seat not in arena.bot_seats:
			arena.bot_seats.append(seat)
	else:
		pads.join_keyboard(seat)
		arena.bot_seats.erase(seat)
	arena.bot_seats.sort()
	pause.replace_missing(seat)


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
	# SDL maps Create/Share to Back. Keep a stray press from changing the
	# roster while retaining the sparring shortcut as a deliberate chord.
	if not solo and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK:
		var owner := pads.event_seat(event)
		if pads.device_kind(owner) == &"playstation" and not pads.is_pressed(owner, &"heavy"):
			get_viewport().set_input_as_handled()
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
	# needs the lobby's reservations and must consume any pending claims.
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
	elif missing >= 0:
		_draw_disconnect()
	else:
		_panel(Rect2(280, 152, 720, 434))
		_heading("Pause/Options", 218)
		for i in PAUSE_CHOICES.size():
			# Record is not available in this build: keep the row dimmed.
			var ink := ORANGE if i == cursor else (Color(1, 1, 1, .4) if i == 2 else Color.WHITE)
			_label(PAUSE_CHOICES[i], Vector2(640, 294 + i * 57), 34 if i == cursor else 30,
					ink, INK, 600, .68)
		Prompts.draw(self, pads, &"pause", Vector2(734, 547))


func _draw_disconnect() -> void:
	_panel(Rect2(182, 90, 916, 540))
	if pads.claim_seat >= 0:
		_draw_claim()
		return
	_heading("Controller disconnected", 151)
	_device(pads.remembered_kind(missing), Vector2(640, 247), .88)
	_label("Reconnect Player %d’s controller to resume." % (missing + 1), Vector2(640, 334), 29)
	if pause.roster_locked:
		_choices(["Quit to Menu"], 444)
		return
	var hint := "A joined player can choose an option below."
	if pads.prompt_kind == &"keyboard" and missing < 2:
		hint = "Press K to use Keyboard %d." % (missing + 1)
	_label(hint, Vector2(640, 374), Prompts.TV.PROMPT_TEXT, BERRY)
	_choices(["Continue with Keyboard" if solo else "Continue with CPU", "Quit to Menu"], 444)
	Prompts.draw(self, pads, &"disconnect", Vector2(724, 590))


func _draw_claim() -> void:
	_heading("Reconnect controllers", 145)
	var seats := pads.claim_seats()
	for i in seats.size():
		var seat := seats[i]
		var x := 640.0 + (i - (seats.size() - 1) * .5) * 202
		var active := seat == missing
		if active:
			_well(Rect2(x - 95, 184, 190, 142), true)
		_device(Prompts.kind_for(pads, seat), Vector2(x, 237), .73 if active else .59)
		_marker(seat, Vector2(x - 53, 297), 1.1)
		_label("Player %d" % (seat + 1), Vector2(x + 19, 297), 29,
				Color.WHITE if active else INK, INK if active else Color.TRANSPARENT)
	_label(Prompts.claim_text(pads), Vector2(640, 362), 32, INK, Color.TRANSPARENT, 810)
	Prompts.TV.prompt(self, Prompts.kind_for(pads, missing), Prompts.claim_controls(pads),
			Vector2(640, 408), 790)
	if pause.roster_locked:
		_choices(["Quit to Menu"], 495)
	else:
		_choices(["Continue with Keyboard" if solo else "Continue with CPU", "Quit to Menu"], 468, 49)
	var hint := "A joined player can select an option."
	if not pause.roster_locked and missing < 2 and pads.prompt_kind == &"keyboard":
		hint = "Press K for Keyboard %d.   Enter selects an option." % (missing + 1)
	_label(hint, Vector2(640, 588), Prompts.TV.PROMPT_TEXT)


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
