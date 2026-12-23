extends "res://scripts/ui/controller_panel.gd"

signal closed
signal identify(seat: int, lit: bool)

enum Row { SWAP, RUMBLE, INTENSITY, DEADZONE, OVERSCAN, MATCH_HINTS, IDENTIFY }
const LABELS := ["Swap confirm/back", "Rumble", "Intensity", "Stick deadzone", "Adjust Screen", "Match hints", "Identify"]
var pattern := false
var settings_path := Router.SETTINGS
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
	elif (pattern or not _move(action, LABELS.size())) and action in [&"ui_left", &"ui_right", &"ui_accept"]:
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
	_panel(Rect2(112, 64, 1056, 592))
	if controls:
		_draw_controls()
		return
	_heading("Controller Settings", 126)
	var values := ["On" if pads.swap_confirm_back else "Off", "On" if pads.rumble_enabled else "Off",
			"%d%%" % roundi(pads.rumble_intensity * 100), Router.DEADZONES[pads.deadzone],
			Prompts.TV.LABELS[pads.overscan], "On" if pads.match_hints else "Off", "Player %d" % (seat + 1)]
	for i in LABELS.size():
		var y := 179 + 42 * i
		_label(LABELS[i], Vector2(478, y), 29, ORANGE if cursor == i else Color.WHITE, INK, 340, .73)
		_well(Rect2(719, y - 18, 180, 37), cursor == i)
		_label(values[i], Vector2(809, y), 24, Color.WHITE if cursor == i else INK)
		if cursor == i:
			for direction in [-1, 1]:
				var point := Vector2(809 + direction * 119, y)
				draw_colored_polygon(PackedVector2Array([point + Vector2(-9 * direction, -12),
						point + Vector2(8 * direction, 0), point + Vector2(-9 * direction, 12)]), BERRY)
	for i in 4:
		var x := 261 + 252 * i
		var lit := i == _flashing and fmod(_remaining, .26) > .1
		_marker(i, Vector2(x - 40, 482), 1.65 if lit else 1.0)
		_label("P%d" % (i + 1), Vector2(x, 480), 26, ORANGE if cursor == Row.IDENTIFY and i == seat else Color.WHITE, INK)
		var kind := pads.remembered_kind(i)
		if kind != &"":
			_device(kind, Vector2(x + 57, 481), .36)
		var label := pads.seat_label(i)
		if pads.disconnected(i):
			label = "Disconnected"
		elif kind != &"":
			Prompts.draw(self, pads, &"select", Vector2(x, 561), Prompts.TV.PROMPT, 210, i)
		_label(label, Vector2(x, 521), 23, BERRY if lit else INK, Color.TRANSPARENT, 220)
	if _save_error:
		_label("Cannot save input.cfg", Vector2(356, 609), 20, BERRY)
	Prompts.draw(self, pads, &"identify" if cursor == Row.IDENTIFY else &"settings", Vector2(740, 610))


func _draw_controls() -> void:
	_heading("Main Controls" if _page == 0 else "Moves", 123)
	var kind := pads.prompt_kind
	var rows := Prompts.controls(pads, solo)
	if _page == 1:
		rows = _moves()
	_device(kind, Vector2(350, 330), 1.7)
	var spacing := mini(62, floori(390.0 / rows.size()))
	for i in rows.size():
		var w := Prompts.TV.prompt_rect(kind, [rows[i]], Vector2.ZERO, 558).size.x
		Prompts.TV.prompt(self, kind, [rows[i]], Vector2(570 + w / 2, 350 + (i - (rows.size() - 1) * .5) * spacing), 558)
	Prompts.draw(self, pads, &"controls", Vector2(640, 610))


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
