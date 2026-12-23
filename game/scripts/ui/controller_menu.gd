extends "res://scripts/ui/controller_panel.gd"

signal open_scene(path: String)
signal roster_changed(humans: Array[int])

const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Settings := preload("res://scripts/ui/controller_settings.gd")
const CHOICES := ["Multiplayer", "Players", "Challenges", "Character Editor", "Main Controls", "Controller Settings"]
const CHROME := preload("res://scenes/ui/multiplayer.png")
# BOT-2 can draw its per-seat selector in this area of each well.
const CPU_SLOT := Rect2(28, 464, 194, 70)
var players := false
var settings := Settings.new()


func _ready() -> void:
	super()
	add_child(settings)
	settings.closed.connect(queue_redraw)
	hide()


func _exit_tree() -> void:
	if players:
		pads.auto_join = true


func open(roster := false) -> void:
	cursor = 0
	players = roster
	pads.auto_join = not roster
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
		if Lobby.handle(pads, event):
			VoiceBank.cue(&"menu.back")
			players = false
			pads.auto_join = true
			roster_changed.emit(Lobby.human_seats())
			hide()
		for seat in Lobby.human_seats():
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
		_well(Rect2(x - 125, 147, 250, 412))
		_marker(i, Vector2(x, 190), 1.35)
		_label("Player %d" % (i + 1), Vector2(x, 234), 35, Color.WHITE, INK)
		var kind := pads.remembered_kind(i)
		var active := kind != &""
		if active:
			_device(kind, Vector2(x, 342))
			if pads.disconnected(i):
				_label("Reconnect", Vector2(x, 503), 28, BERRY)
			else:
				Prompts.draw(self, pads, &"slot", Vector2(x, 503), 32, 216, i)
		else:
			full = false
			_label("Press", Vector2(x, 310), 26, BERRY)
			Glyphs.draw(self, pads.prompt_kind, Prompts.button(pads, "confirm"), Vector2(x, 363), 46)
		_label(pads.seat_label(i) if active else "Empty / CPU", Vector2(x, 433), 26,
				BERRY if active else INK, Color.TRANSPARENT, 224)
	_label("Use 1 or 2 to switch a keyboard player on or off.", Vector2(640, 595), 21)
	Prompts.draw(self, pads, &"done" if full else &"players", Vector2(640 if full else 780, 674))
