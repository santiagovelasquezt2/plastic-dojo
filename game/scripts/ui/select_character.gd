extends "res://scripts/ui/controller_panel.gd"
## Four independent cursors. Pads owns human reservations throughout the
## selector and the match. Only the AI sheet temporarily takes shared input.
signal back_requested
signal launch(lineup: Array[Dictionary])

const Parts := preload("res://scripts/ui/editor_parts.gd")
const Preview := preload("res://scripts/ui/selection_preview.gd")
const CARD := preload("res://scenes/ui/select_character.png")
const STAMPS := preload("res://scenes/ui/select_stamps.png")
const BUTTONS := preload("res://scenes/ui/buttons.png")
const WELL_X := [68, 374, 680, 986]
const FLASH := [Color("2ee64b"), Color("2979ff"), Color("ffe033"), Color("ff2e2e")]
const LEVELS := ["None", "Easy", "Medium", "Hard", "Expert", "Master"]
const SLIDE := .18
const CUSTOM := 5 # Parts.PRESETS.size(); asserted in _ready

@export var save_path := Parts.SAVE_PATH
@export_range(0, 7) var stage_index := 0
@export_range(0, 3) var mode_index := 0
var owner_seat := -1
var circle_selects := true:
	get: return pads.swap_confirm_back if pads and pads.has_pads() else circle_selects
var choices: Array[int] = [0, 1, 2, 3]
var locked: Array[bool] = [false, false, false, false]
var ai: Array[int] = [-1, -1, -1, -1]
var previews: Array[Preview] = [null, null, null, null]
var ai_open := false
var _rows: Array[int] = []
var _draft: Array[int] = []
var _editor := -1
var _slots: Array[Array]
var _flash := [0., 0., 0., 0.]
var _glow := StyleBoxFlat.new()
var _auto_join := false
var _phase := 0.0
var _card := 0.0
var _sheet := 0.0
var _closing := false
var _launching := false


func _ready() -> void:
	super()
	assert(CUSTOM == Parts.PRESETS.size())
	Prompts.TV.fit(self)
	_auto_join = pads.auto_join
	pads.auto_join = false
	_slots = Parts.read_slots(save_path)
	for slot in _slots.size():
		if _slots[slot].is_empty():
			_slots[slot] = Parts.PRESETS[slot].duplicate()
	_glow.set_corner_radius_all(17)
	for seat in 4:
		if human(seat):
			_joined(seat)
		elif ai[seat] >= 0:
			_refresh(seat) # A CPU carried over from the Players lobby.
	pads.seat_joined.connect(_joined)
	pads.seat_disconnected.connect(_disconnected)


func _exit_tree() -> void:
	if is_instance_valid(pads) and not _closing:
		pads.auto_join = _auto_join


## Carry the Players lobby's CPU wells into the screen before it enters the tree.
## Without the lobby (front.party == false), AI Setup starts at None as in
## reference (I1-dojo-menus-019). Seat 0 is never an AI row (P2-P4 only).
func carry_ai(bot_seats: Array[int], difficulty: Array[int], count: int) -> void:
	for seat in range(1, 4):
		if seat < count and seat in bot_seats and seat < difficulty.size():
			ai[seat] = clampi(difficulty[seat], 0, LEVELS.size() - 2)
		else:
			ai[seat] = -1


func human(seat: int) -> bool:
	return not pads.remembered_kind(seat).is_empty()


## Reference shows PRESS START only once every joined player is ready
## (I1-dojo-menus-018). Neither a browsing nor a disconnected human may be
## launched on whatever fighter happens to be under their slider, and at least
## one connected human must be seated to press Start.
func can_start() -> bool:
	var count := 0
	var humans := 0
	for seat in 4:
		if ai[seat] >= 0:
			count += 1
		elif human(seat):
			if pads.disconnected(seat) or not locked[seat]:
				return false
			humans += 1
			count += 1
	return humans > 0 and count >= 2


func _joined(seat: int) -> void:
	if _closing:
		return
	if owner_seat < 0:
		owner_seat = seat
	ai[seat] = -1
	locked[seat] = false
	_refresh(seat)


func _disconnected(seat: int) -> void:
	if ai_open and _editor == seat:
		ai_open = false
	if locked[seat]:
		locked[seat] = false
		previews[seat].pose(seat, false)


func _refresh(seat: int) -> void:
	if not human(seat) and ai[seat] < 0:
		if previews[seat]:
			previews[seat].queue_free()
			previews[seat] = null
		return
	if not previews[seat]:
		previews[seat] = Preview.new()
		add_child(previews[seat])
	var choice := choices[seat]
	previews[seat].display_fighter(choice % CUSTOM, _slots[choice - CUSTOM] if choice >= CUSTOM else [])
	previews[seat].pose(seat, locked[seat] or ai[seat] >= 0)


func _lineup() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for seat in 4:
		if ai[seat] < 0 and not human(seat):
			continue
		var pick := choices[seat]
		var slot := pick - CUSTOM if pick >= CUSTOM else -1
		result.append({seat = seat, bot = ai[seat] >= 0, difficulty = ai[seat] if ai[seat] >= 0 else 1,
				preset = pick % CUSTOM, custom_slot = slot, parts = _slots[slot].duplicate() if slot >= 0 else []})
	return result


func _join(event: InputEvent) -> void:
	for seat in 4:
		if human(seat) or ai[seat] >= 0:
			continue
		if event is InputEventKey:
			pads.join_keyboard(seat)
		else:
			pads.join(event.device, seat)
		return


func _close(play: bool) -> void:
	_closing = true
	_launching = play
	VoiceBank.cue(&"menu.launch" if play else &"menu.back")


func _act(seat: int, action: StringName) -> void:
	match action:
		&"ui_preset":
			_rows.clear()
			for i in range(1, 4):
				if not human(i):
					_rows.append(i)
			if _rows.is_empty():
				return
			_editor = seat
			_draft = ai.duplicate()
			cursor = 0
			ai_open = true
			VoiceBank.cue(&"menu.accept")
		&"ui_cancel":
			if locked[seat]:
				locked[seat] = false
				_flash[seat] = 0.
				previews[seat].pose(seat, false)
			elif seat == owner_seat:
				_close(false)
				return
			else:
				pads.leave(seat)
				_refresh(seat)
			VoiceBank.cue(&"menu.back")
		&"ui_left", &"ui_right":
			if not locked[seat]:
				choices[seat] = posmod(choices[seat] + (1 if action == &"ui_right" else -1), 2 * CUSTOM)
				_refresh(seat)
				VoiceBank.cue(&"menu.fighter_cycle")
		&"ui_accept", &"start":
			if action == &"ui_accept" and not locked[seat]:
				locked[seat] = true
				_flash[seat] = 1.
				previews[seat].pose(seat, true)
				get_node("/root/Voices").ready_voice(seat)
			elif can_start():
				_close(true)


func _edit_ai(action: StringName) -> void:
	if _move(action, _rows.size()):
		return
	match action:
		&"ui_left", &"ui_right":
			var seat := _rows[cursor]
			var delta := 1 if action == &"ui_right" else -1
			_draft[seat] = posmod(_draft[seat] + 1 + delta, LEVELS.size()) - 1
			VoiceBank.cue(&"menu.cursor")
		&"ui_cancel":
			ai_open = false
			VoiceBank.cue(&"menu.back")
		&"ui_accept":
			for seat in _rows:
				ai[seat] = _draft[seat]
				_flash[seat] = 1. if ai[seat] >= 0 else 0.
				_refresh(seat)
			ai_open = false
			VoiceBank.cue(&"menu.accept")


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo() or _closing:
		return
	var action := pads.ui_action(event, circle_selects)
	var seat := pads.event_seat(event)
	if event is InputEventKey:
		if not event.pressed:
			return
		# Enter/arrows work for a single keyboard. A second reserved keyboard
		# uses arrows/J/I while the first uses WASD/Enter/Esc.
		var key := Router.Actions.key(event)
		seat = -1 if pads.keyboard_seats.is_empty() else pads.keyboard_seats.front()
		if 1 in pads.keyboard_seats and key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_J, KEY_I]:
			seat = 1
		match key:
			KEY_F: action = &"ui_preset"
			KEY_A: action = &"ui_left"
			KEY_D: action = &"ui_right"
			KEY_W: action = &"ui_up"
			KEY_S: action = &"ui_down"
			KEY_J: action = &"ui_accept"
			KEY_I: action = &"ui_cancel"
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		action = &"start"
	if action.is_empty():
		return
	get_viewport().set_input_as_handled()
	if ai_open:
		if seat == _editor:
			_edit_ai(action)
	elif seat < 0:
		if action in [&"ui_accept", &"start"]:
			_join(event)
		elif action == &"ui_cancel" and owner_seat < 0:
			_close(false)
	else:
		_act(seat, action)
	queue_redraw()


func _process(delta: float) -> void:
	_phase += delta * 4
	_card = move_toward(_card, 0. if _closing else 1., delta / SLIDE)
	_sheet = move_toward(_sheet, 1. if ai_open else 0., delta / SLIDE)
	for i in 4:
		_flash[i] = move_toward(_flash[i], 0., delta / .38)
	queue_redraw()
	if _closing and _card == 0.:
		set_process(false)
		pads.auto_join = _auto_join
		if _launching:
			launch.emit(_lineup())
		else:
			back_requested.emit()


func _stamp(src: Rect2, x: float, y: float, tint := Color.WHITE) -> void:
	draw_texture_rect_region(STAMPS, Rect2(Vector2(x, y), src.size), src, tint)


func _arrows(x: float, y: float, span: float) -> void:
	for i in 2:
		draw_texture_rect_region(BUTTONS, Rect2(x + span * i, y, 22, 30), Rect2(89 + 30*i, 5, 22, 30))


func _draw_well(seat: int) -> void:
	var x: int = WELL_X[seat]
	var cx := x + 116
	if not previews[seat]:
		_stamp(Rect2(2 + 112*seat, 2, 100, 40), cx - 50, 265)
		var button := Prompts.button(pads, &"confirm")
		var width := Glyphs.glyph_width(pads.prompt_kind, button, 30)
		_stamp(Rect2(142, 145, 59, 29), cx - 32 - width/2, 342)
		Glyphs.draw(self, pads.prompt_kind, button, Vector2(cx + 33, 356), 30)
		return
	if _flash[seat] > 0.:
		_glow.bg_color = Color(FLASH[seat], .89 * _flash[seat])
		draw_style_box(_glow, Rect2(x, 140, 232, 450))
	var texture := previews[seat].get_texture()
	var frame := Rect2(Vector2(x + 4, 149), Preview.FRAME)
	draw_texture_rect(texture, Rect2(frame.position + Vector2(-6, 4), frame.size), false, Color("78310020"))
	draw_texture_rect(texture, frame, false)
	if ai[seat] >= 0 or locked[seat]:
		return
	if pads.disconnected(seat):
		draw_string(face, Vector2(x, 174), "Reconnect", HORIZONTAL_ALIGNMENT_CENTER, 232, 23, BERRY)
	elif choices[seat] >= CUSTOM:
		var slot := choices[seat] - CUSTOM
		var label := "Custom %d%s" % [slot + 1, "*" if slot == 0 else ""]
		draw_string(face, Vector2(x, 174), label, HORIZONTAL_ALIGNMENT_CENTER, 232, 23, BERRY)
	_arrows(x + 12, 551, 186)
	_stamp(Rect2(214, 188, 158, 24), cx - 79, 554)
	var offset := choices[seat] * 118. / (2 * CUSTOM - 1)
	_stamp(Rect2(382, 185, 40, 30), cx - 79 + offset, 551)


func _draw() -> void:
	_base()
	draw_rect(Prompts.TV.BLEED, Color.WHITE)
	if _card < 1.:
		for i in 2:
			var y := -90 if i == 0 else 810
			var warm := Color("ff9700")
			var gold := Color("fffa29")
			draw_polygon(PackedVector2Array([Vector2(-160, y), Vector2(1440, y), Vector2(1440, 360), Vector2(-160, 360)]),
					PackedColorArray([warm, warm, gold, gold]))
	var top := -720. * (1. - _card) ** 2
	draw_set_transform(Vector2(0, top) * size / BASE, 0, size / BASE)
	draw_texture(CARD, Vector2.ZERO)
	for i in 2:
		var icon := stage_index if i == 0 else 8 + mode_index
		_stamp(Rect2(84 * (icon % 6), 216 + 56 * floori(icon / 6.), 84, 52), 966 + 128*i, 29)
	for seat in 4:
		_draw_well(seat)
	if can_start():
		_stamp(Rect2(214, 145, 235, 38), 518, 593, Color(1., 1., 1., .83 + .17 * sin(_phase)))
	_base()
	var ai_key := &"west" if pads.prompt_kind == &"keyboard" else &"north"
	var footer := [[ai_key, "Dummy AI"], [Prompts.button(pads, "cancel"), "Back"],
			[Prompts.button(pads, "confirm"), "Select"]]
	Prompts.TV.prompt(self, pads.prompt_kind, footer, Vector2(984, 674 + top), 468, 35)
	if _sheet > 0.:
		_draw_ai()


func _draw_ai() -> void:
	_base()
	draw_rect(Prompts.TV.BLEED, Color(1, 1, 1, .48 * _sheet))
	var top := -640. * (1. - _sheet) ** 2
	draw_set_transform(Vector2(0, top) * size / BASE, 0, size / BASE)
	draw_rect(Rect2(266, 95, 748, 540), Color(.26, .12, 0, .19))
	draw_texture_rect(PANEL, Rect2(266, 90, 748, 540), false)
	draw_string(face, Vector2(346, 136), "Settings", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, BERRY)
	_stamp(Rect2(2, 145, 128, 54), 571, 160)
	for row in _rows.size():
		var seat := _rows[row]
		var y := 272 + 72 * row
		var active := row == cursor
		_stamp(Rect2(2 + 112*seat, 94 if active else 48, 107, 43), 484 if active else 492, y - 21)
		_arrows(609, y - 15, 244)
		draw_texture_rect_region(BUTTONS, Rect2(638, y - 23, 208, 46), Rect2(160, 0, 132, 45))
		draw_string(face, Vector2(638, y + 9), LEVELS[_draft[seat] + 1], HORIZONTAL_ALIGNMENT_CENTER, 208, 24, INK)
	_base()
	var footer := [[Prompts.button(pads, "cancel", _editor), "Cancel"],
			[Prompts.button(pads, "confirm", _editor), "Accept"]]
	Prompts.TV.prompt(self, Prompts.kind_for(pads, _editor), footer, Vector2(710, 591 + top), 300, 35)
