extends "res://scripts/ui/controller_panel.gd"
## Title > Options, and the control pages behind Pause > Controls.

signal closed
signal credits_requested

enum Row { OVERSCAN, CREDITS }
const LABELS := ["Adjust Screen", "Credits"]
const PANEL_RECT := Rect2(80, 38, 1120, 644)
const FOOTER_Y := 623
var pattern := false
var settings_path := Router.SETTINGS
var controls := false
var solo := false
var _page := 0


func _ready() -> void:
	super()
	hide()


func open(help := false, in_solo := false, moves := false) -> void:
	pattern = false
	controls = help
	solo = in_solo
	cursor = 0
	_page = 1 if moves else 0
	show()
	queue_redraw()


func handle(event: InputEvent) -> void:
	var action := pads.ui_action(event)
	if pattern:
		if action in [&"ui_cancel", &"ui_accept"]:
			VoiceBank.cue(&"menu.accept" if action == &"ui_accept" else &"menu.back")
			pattern = false
		elif action in [&"ui_left", &"ui_right"]:
			_adjust(action)
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		hide()
		closed.emit()
	elif controls:
		if action in [&"ui_previous", &"ui_next", &"ui_left", &"ui_right"]:
			VoiceBank.cue(&"lesson.page")
			_page = 1 - _page
	elif _move(action, LABELS.size()):
		pass
	elif action == &"ui_accept":
		VoiceBank.cue(&"menu.accept")
		if cursor == Row.CREDITS:
			credits_requested.emit()
		else:
			pattern = true
	elif cursor == Row.OVERSCAN and action in [&"ui_left", &"ui_right"]:
		_adjust(action)
	queue_redraw()


func _adjust(action: StringName) -> void:
	VoiceBank.cue(&"menu.cursor")
	pads.overscan = posmod(pads.overscan + (-1 if action == &"ui_left" else 1), Prompts.TV.MARGINS.size())
	if pads.save_settings(settings_path) != OK:
		push_warning("Cannot save %s" % settings_path)


func _draw_pattern() -> void:
	_base()
	draw_rect(Rect2(-200, -100, 1680, 920), Color("180e18"))
	draw_rect(Rect2(Vector2.ZERO, BASE).grow(-2), CREAM, false, 4, false)
	for x in [0, 1280]:
		for y in [0, 720]:
			var corner := Vector2(x, y)
			var direction := (BASE * .5 - corner).sign()
			var along := Vector2(direction.x, 0)
			var down := Vector2(0, direction.y)
			draw_colored_polygon(PackedVector2Array([corner, corner + along * 70, corner + down * 70]), CREAM)
			for i in range(1, 5):
				var start := corner + direction * i * 24
				draw_polyline(PackedVector2Array([start + down * 18, start, start + along * 18]), ORANGE, 3)
	_label("Adjust Screen", Vector2(640, 207), 55, ORANGE, INK)
	_label("Keep all four corners in view.", Vector2(640, 287), 32, CREAM)
	_label("‹   " + Prompts.TV.LABELS[pads.overscan] + "   ›", Vector2(640, 375), 54, Color.WHITE)
	_label("Use left and right to adjust the margin.", Vector2(640, 457), 29, CREAM)
	_well(Rect2(505, 533, 270, 64), true)
	Prompts.draw(self, pads, &"ok", Vector2(640, 565))


func _draw() -> void:
	if pattern:
		_draw_pattern()
		return
	if controls:
		_panel(PANEL_RECT)
		_draw_controls()
		return
	_panel(Rect2(182, 90, 916, 540))
	_heading("Options", 152)
	_choices(LABELS, 310, 70)
	Prompts.draw(self, pads, &"select", Vector2(690, 590))


func _draw_controls() -> void:
	_heading("Main Controls" if _page == 0 else "Moves", 96)
	var kind := pads.prompt_kind
	var rows := Prompts.controls(pads, solo)
	if _page == 1:
		rows = _moves()
	_device(kind, Vector2(355, 342), 1.75)
	var spacing := mini(62, floori(400.0 / rows.size()))
	for i in rows.size():
		var w := Prompts.TV.prompt_rect(kind, [rows[i]], Vector2.ZERO, 558).size.x
		Prompts.TV.prompt(self, kind, [rows[i]], Vector2(576 + w / 2, 348 + (i - (rows.size() - 1) * .5) * spacing), 558)
	Prompts.draw(self, pads, &"controls", Vector2(640, FOOTER_Y))


func _moves() -> Array:
	var keys := pads.prompt_kind == &"keyboard"
	if solo:
		var rows := []
		for action in ["lightning", "fly", "solo_slam", "meditate", "review"]:
			rows.append([Prompts.button(pads, action), {"lightning": "Hold for Lightning Ball",
					"fly": "Firefly", "solo_slam": "Slam", "meditate": "Hold to meditate", "review": "Review lesson"}[action]])
		return rows
	var modifier := Glyphs.label(pads.prompt_kind, &"r3")
	var moves := [[&"west", "Throw a held object"], [&"r1", "Hold to grab"], [&"r3", "Heavy punch / kick"]]
	if keys:
		moves.append([&"match_slam", "Slam"])
		moves.append([&"match_lightning", "Hold for Lightning Ball"])
		moves.append([&"match_meditate", "Hold to meditate"])
	else:
		moves[2] = [&"west", "Hold %s for heavy punch" % modifier]
		moves.append([&"north", "Hold %s for heavy kick" % modifier])
		moves.append([&"east", "Hold %s for Slam" % modifier])
		moves.append([&"l1", "Hold %s for Lightning Ball" % modifier])
		moves.append([&"l3", "Hold %s to meditate" % modifier])
	moves.append([&"south", "Aim down to drop through"])
	return moves
