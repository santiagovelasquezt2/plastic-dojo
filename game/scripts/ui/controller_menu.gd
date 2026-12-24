extends "res://scripts/ui/controller_panel.gd"

signal lobby_closed(play: bool)
signal open_scene(path: String)
signal roster_changed(humans: Array[int])

const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Settings := preload("res://scripts/ui/controller_settings.gd")
const CHOICES := ["Multiplayer", "Players", "Challenges", "Character Editor", "Main Controls", "Controller Settings"]
const CHROME := preload("res://scenes/ui/multiplayer.png")
const Profiles := preload("res://scripts/ai/bot_profiles.gd")
var couch := false
var owner_seat := -1
var levels: Array[int] = [1, 1, 1, 1]
const CPU_SLOT := Rect2(28, 464, 194, 70)
var players := false
var settings := Settings.new()


func _ready() -> void:
	super()
	var claims := CanvasLayer.new()
	claims.layer = 2 # Also above the rematch menu on the arena HUD.
	add_child(claims)
	claims.add_child(Lobby.ClaimBanner.new())
	add_child(settings)
	settings.closed.connect(queue_redraw)
	hide()


func _exit_tree() -> void:
	if players:
		pads.auto_join = true


func open(roster := false) -> void:
	cursor = 0
	players = roster
	pads.auto_join = not roster and not couch
	if roster and couch:
		_next_cpu(1)
	show()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if settings.visible:
		settings.handle(event)
		return
	if players:
		var joined := Lobby.human_seats()
		var action := pads.ui_action(event)
		if couch:
			_party_input(event)
		elif action == &"ui_preset" or Lobby.handle(pads, event):
			pads.auto_join = true
			roster_changed.emit(Lobby.human_seats())
			_close_party(false)
			return
		if players:
			var humans := Lobby.human_seats()
			if humans.size() < joined.size():
				VoiceBank.cue(&"menu.back")
			for seat in humans:
				if seat not in joined:
					get_node("/root/Voices").ready_voice(seat)
		queue_redraw()
		return
	var action := pads.ui_action(event)
	if _move(action, CHOICES.size()):
		return
	if action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		hide()
	elif action == &"ui_accept":
		VoiceBank.cue(&"menu.accept")
		match cursor:
			0: hide()
			1: open(true)
			2: open_scene.emit("res://scenes/challenges/solo_challenges.tscn")
			3: open_scene.emit("res://scenes/ui/character_editor.tscn")
			4, 5:
				settings.open(cursor == 4)
				queue_redraw()


func _next_cpu(step: int) -> void:
	for _i in 4:
		cursor = posmod(cursor + step, 4)
		if pads.remembered_kind(cursor).is_empty():
			return


func _party_input(event: InputEvent) -> void:
	var action := pads.ui_action(event)
	var joy := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var seat := pads.event_seat(event) if joy else 0
	var start: bool = event is InputEventJoypadButton and event.pressed and pads.event_action(event) == &"pause"
	if event is InputEventKey and event.pressed and Router.Actions.key(event) in [KEY_1, KEY_2]:
		Lobby.toggle_keyboard(pads, int(Router.Actions.key(event) == KEY_2))
	elif action == &"ui_accept" or start:
		if joy and seat < 0:
			pads.join(event.device)
		elif not joy and seat not in pads.keyboard_seats:
			Lobby.join_keyboard(pads)
		elif seat == owner_seat:
			_close_party(true)
			return
	elif action == &"ui_cancel":
		if seat < 0 or (not joy and seat not in pads.keyboard_seats):
			# After the final player leaves, Back can return to Press Start.
			# A spectator cannot close another player's lobby.
			if owner_seat < 0:
				_close_party(false)
			return
		pads.leave(seat)
		cursor = seat
	elif seat == owner_seat:
		if action == &"ui_preset" or (event is InputEventKey and event.pressed and Router.Actions.key(event) == KEY_TAB):
			_close_party(false)
			return
		if action in [&"ui_up", &"ui_down"]:
			var previous := cursor
			_next_cpu(1 if action == &"ui_down" else -1)
			if cursor != previous:
				VoiceBank.cue(&"menu.cursor")
		if action in [&"ui_left", &"ui_right"] and pads.remembered_kind(cursor).is_empty():
			VoiceBank.cue(&"menu.cursor")
			levels[cursor] = posmod(levels[cursor] + (1 if action == &"ui_right" else -1), Profiles.NAMES.size())
	_refresh_party()


func _seat_changed(seat: int) -> void:
	super(seat)
	if couch and players:
		_refresh_party()


func _refresh_party() -> void:
	if not pads.remembered_kind(cursor).is_empty():
		_next_cpu(1)
	var humans := Lobby.human_seats()
	if owner_seat not in humans:
		owner_seat = humans.front() if humans else -1


func _close_party(play: bool) -> void:
	VoiceBank.cue(&"menu.launch" if play else &"menu.back")
	players = false
	hide()
	lobby_closed.emit(play)


func _draw() -> void:
	if settings.visible:
		return
	if players:
		_draw_players()
		return
	_panel(Rect2(182, 90, 916, 540))
	_heading("Options", 152)
	_choices(CHOICES, 222, 54)
	Prompts.draw(self, pads, &"select", Vector2(690, 590))


func _draw_players() -> void:
	_base()
	draw_texture(CHROME, Vector2.ZERO)
	draw_texture_rect_region(CHROME, Rect2(535, 25, 210, 68), Rect2(300, 25, 210, 68))
	draw_texture_rect_region(CHROME, Rect2(60, 115, 1160, 490), Rect2(66, 115, 4, 490))
	_heading("Players", 59)
	var full := true
	for i in 4:
		var x := 185 + 303 * i
		var chosen := couch and cursor == i and pads.remembered_kind(i).is_empty()
		_well(Rect2(x - 125, 147, 250, 412), chosen)
		_marker(i, Vector2(x, 190), 1.35)
		_label("Player %d" % (i + 1), Vector2(x, 234), 35, Color.WHITE, INK)
		var kind := pads.remembered_kind(i)
		var active := kind != &""
		if active:
			_device(kind, Vector2(x, 342))
			if pads.disconnected(i):
				var hint := "Reconnect"
				if i == pads.claim_seat:
					hint = "Try again" if pads.claim_cancelled else "Press any button"
				_label(hint, Vector2(x, 503), 28, BERRY, Color.TRANSPARENT, 222)
			else:
				var row := &"host" if couch and i == owner_seat else &"slot"
				Prompts.draw(self, pads, row, Vector2(x, 503), Prompts.TV.PROMPT, 216, i)
		else:
			full = false
			_label("Press", Vector2(x, 310), Prompts.TV.PROMPT_TEXT, BERRY)
			Glyphs.draw(self, pads.prompt_kind, Prompts.button(pads, "confirm"), Vector2(x, 363), 46)
		var caption := pads.seat_label(i).trim_suffix(" Wireless Controller") if active else "CPU (%s)" % Profiles.NAMES[levels[i]]
		_label(caption, Vector2(x, 438), 29, Color.WHITE if chosen else INK, BERRY if chosen else Color.TRANSPARENT, 226)
		if chosen:
			_label("‹   Difficulty   ›", Vector2(x, 502), 27, CREAM, BERRY)
		elif couch and i == owner_seat:
			_label("Host", Vector2(x, 269), 24, BERRY)
	if couch:
		_label("Up / Down    Choose CPU       Left / Right    Difficulty", Vector2(640, 593), Prompts.TV.PROMPT_TEXT)
		Prompts.draw(self, pads, &"party", Vector2(640, 674))
	else:
		_label("Use 1 or 2 to switch a keyboard player on or off.", Vector2(640, 595), 24)
		Prompts.draw(self, pads, &"done" if full else &"players", Vector2(640 if full else 780, 674))
