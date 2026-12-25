extends "res://scripts/ui/controller_panel.gd"

signal closed
signal identify(seat: int, lit: bool)
signal credits_requested

enum Row { SWAP, RUMBLE, INTENSITY, DEADZONE, OVERSCAN, MATCH_HINTS, IDENTIFY, CREDITS }
const LABELS := ["Swap confirm/back", "Rumble", "Intensity", "Stick deadzone", "Adjust Screen", "Match hints", "Identify"]
const PANEL_RECT := Rect2(80, 38, 1120, 644)
const HEADING_Y := 88
const ROW_START_Y := 138
const ROW_STEP_Y := 42
## Tighter rows keep the extra Credits row above the seat cards.
const CREDITS_ROW_STEP_Y := 36
const LABEL_RIGHT_X := 610
const VALUE_PILL_RECT := Rect2(666, -17, 204, 34)
const VALUE_CENTER_X := 768
const ARROW_OFFSET_X := 124
const CARD_TOP_Y := 426
const CARD_SIZE := Vector2(242, 148)
const CARD_FIRST_X := 253
const CARD_STEP_X := 258
const FOOTER_Y := 623
var pattern := false
var settings_path := Router.SETTINGS
## Only the title screen's Options offers Credits, never the pause menu.
var offer_credits := false
var seat := 0
var controls := false
var solo := false
var _page := 0
var _flashing := -1
var _remaining := 0.0
var _save_error := false


func _ready() -> void:
	super()
	hide()
	set_process(false)


func open(help := false, in_solo := false) -> void:
	pattern = false
	controls = help
	solo = in_solo
	cursor = 0
	_page = 0
	show()
	queue_redraw()


func handle(event: InputEvent) -> void:
	var action := pads.ui_action(event)
	if pattern and action in [&"ui_cancel", &"ui_accept"]:
		VoiceBank.cue(&"menu.accept" if action == &"ui_accept" else &"menu.back")
		pattern = false
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		hide()
		closed.emit()
	elif controls:
		if action in [&"ui_previous", &"ui_next", &"ui_left", &"ui_right"]:
			VoiceBank.cue(&"lesson.page")
			_page = 1 - _page
	elif cursor == Row.CREDITS and action == &"ui_accept":
		VoiceBank.cue(&"menu.accept")
		credits_requested.emit()
	elif (pattern or not _move(action, LABELS.size() + int(offer_credits))) and cursor != Row.CREDITS and action in [&"ui_left", &"ui_right", &"ui_accept"]:
		VoiceBank.cue(&"menu.accept" if action == &"ui_accept" else &"menu.cursor")
		var step := -1 if action == &"ui_left" else 1
		match cursor:
			Row.SWAP: pads.swap_confirm_back = not pads.swap_confirm_back
			Row.RUMBLE: pads.rumble_enabled = not pads.rumble_enabled
			Row.INTENSITY:
				var level := roundi(pads.rumble_intensity * 4)
				pads.rumble_intensity = (1 + posmod(level - 1 + step, 4)) * .25
			Row.DEADZONE: pads.deadzone = posmod(pads.deadzone + step, Router.DEADZONES.size())
			Row.OVERSCAN:
				if action == &"ui_accept":
					pattern = true
				else:
					pads.overscan = posmod(pads.overscan + step, Prompts.TV.MARGINS.size())
			Row.MATCH_HINTS: pads.match_hints = not pads.match_hints
			Row.IDENTIFY:
				if action == &"ui_accept":
					_identify()
				else:
					seat = posmod(seat + step, 4)
		if cursor != Row.IDENTIFY:
			_save_error = pads.save_settings(settings_path) != OK
	queue_redraw()


func _identify() -> void:
	if _remaining > 0 or pads.seat_kinds[seat].is_empty():
		return
	_flashing = seat
	pads.rumble_preset(seat, &"throw")
	identify.emit(seat, true)
	_remaining = .8
	set_process(true)


func cancel_identify() -> void:
	if _flashing >= 0:
		var prev := _flashing
		_flashing = -1
		_remaining = 0.0
		set_process(false)
		identify.emit(prev, false)


func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0:
		identify.emit(_flashing, false)
		_flashing = -1
		set_process(false)
	queue_redraw()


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
	_panel(PANEL_RECT)
	if controls:
		_draw_controls()
		return
	_heading("Controller Settings", HEADING_Y)
	var values := ["On" if pads.swap_confirm_back else "Off", "On" if pads.rumble_enabled else "Off",
			"%d%%" % roundi(pads.rumble_intensity * 100), Router.DEADZONES[pads.deadzone],
			Prompts.TV.LABELS[pads.overscan], "On" if pads.match_hints else "Off", "Player %d" % (seat + 1)]
	var labels := LABELS.duplicate()
	if offer_credits:
		labels.append("Credits")
		values.append("View")
	var step := CREDITS_ROW_STEP_Y if offer_credits else ROW_STEP_Y
	for i in labels.size():
		var y := ROW_START_Y + step * i
		var active := cursor == i
		_label(labels[i], Vector2(LABEL_RIGHT_X, y), 26, ORANGE if active else Color.WHITE, INK,
				340, .8, 6, HORIZONTAL_ALIGNMENT_RIGHT)
		_well(Rect2(VALUE_PILL_RECT.position + Vector2(0, y), VALUE_PILL_RECT.size), active)
		_label(values[i], Vector2(VALUE_CENTER_X, y), 24, Color.WHITE if active else INK)
		if active and i != Row.CREDITS:
			for direction in [-1, 1]:
				var point := Vector2(VALUE_CENTER_X + direction * ARROW_OFFSET_X, y)
				draw_colored_polygon(PackedVector2Array([point + Vector2(-8 * direction, -11),
						point + Vector2(8 * direction, 0), point + Vector2(-8 * direction, 11)]), BERRY)
	for i in 4:
		var x := CARD_FIRST_X + CARD_STEP_X * i
		var lit := i == _flashing and fmod(_remaining, .26) > .1
		var focused := cursor == Row.IDENTIFY and i == seat
		_well(Rect2(Vector2(x - CARD_SIZE.x * .5, CARD_TOP_Y), CARD_SIZE), focused)
		_marker(i, Vector2(x - 66, CARD_TOP_Y + 32), 1.45 if lit else 1.0)
		_label("P%d" % (i + 1), Vector2(x - 28, CARD_TOP_Y + 32), 26,
				ORANGE if focused else Color.WHITE, INK, 64, .8, 6)
		var kind := pads.remembered_kind(i)
		if kind != &"":
			_device(kind, Vector2(x + 48, CARD_TOP_Y + 32), .40)
		var lost := pads.disconnected(i)
		var label := "Disconnected" if lost else pads.seat_label(i).trim_suffix(" Wireless Controller")
		if not lost and kind != &"":
			Prompts.draw(self, pads, &"select", Vector2(x, CARD_TOP_Y + 119), Prompts.TV.PROMPT, 212, i)
		var ink := CREAM if lit else (Color.WHITE if focused else (BERRY if lost else INK))
		var edge := BERRY if lit else (INK if focused else Color.TRANSPARENT)
		_label(label, Vector2(x, CARD_TOP_Y + 76), Prompts.TV.BODY, ink, edge, 216, .8, 5)
	if _save_error:
		_label("Cannot save input.cfg", Vector2(290, FOOTER_Y), Prompts.TV.BODY, BERRY)
	var footer := &"settings"
	if cursor == Row.IDENTIFY:
		footer = &"identify"
	elif cursor == Row.CREDITS:
		footer = &"select"
	Prompts.draw(self, pads, footer,
			Vector2(780 if _save_error else 640, FOOTER_Y))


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
	if not keys:
		moves[2] = [&"west", "Hold %s for heavy punch" % modifier]
		moves.append([&"north", "Hold %s for heavy kick" % modifier])
		moves.append([&"east", "Hold %s for Slam" % modifier])
	moves.append([&"south", "Aim down to drop through"])
	return moves
