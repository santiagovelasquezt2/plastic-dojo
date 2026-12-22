class_name TitleOverlay
extends Control

signal play_match_requested()
signal sandbox_requested()
signal local_mp_requested()
signal four_way_requested()
signal party_requested(mode: String, pairs: bool)
signal controls_requested()
signal fullscreen_requested()
signal quit_requested()
signal button_clicked()

var _first_button: Button = null
var selecting_pad := -1
var _main_menu: VBoxContainer
var _party_menu: VBoxContainer
var _party_button: Button
var _brawl_button: Button
var _pairs_button: Button
var _beacon_rule: Label
var _kiteball_rule: Label
var _pairs := false
var pairing: int:
	get:
		return MatchManager.pairing_for_teams(teams)
var _horizontal_held := false
var teams := MatchManager.teams_for_pairing(0)
var _slots := HBoxContainer.new()
var _back: Button
var club: PanelContainer
var _club_button: Button


func _ready() -> void:
	_bind_menu_controls()
	_build_ui()
	focus_default()


func _bind_menu_controls() -> void:
	# Built-in UI actions can ship with keyboard bindings only.
	var buttons := {
		"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B,
		"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN,
		"ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT,
	}
	for action in buttons:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = buttons[action]
		if not InputMap.action_has_event(action, button):
			InputMap.action_add_event(action, button)
	for action in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		var stick := InputEventJoypadMotion.new()
		stick.device = -1
		stick.axis = JOY_AXIS_LEFT_X if action in ["ui_left", "ui_right"] else JOY_AXIS_LEFT_Y
		stick.axis_value = -1.0 if action in ["ui_up", "ui_left"] else 1.0
		if not InputMap.action_has_event(action, stick):
			InputMap.action_add_event(action, stick)


func focus_default() -> void:
	if _first_button != null and is_visible_in_tree():
		_main_menu.show()
		_party_menu.hide()
		club.hide()
		_first_button.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		if absf(event.axis_value) < 0.35:
			_horizontal_held = false
		elif _pairs and _pairs_button.has_focus() and absf(event.axis_value) > 0.6 and not _horizontal_held:
			_horizontal_held = true
			_change_partner(signi(int(event.axis_value * 10)))
			return
	if not event.is_pressed():
		return
	if _pairs and _pairs_button.is_visible_in_tree():
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var box := _pairs_button.get_global_rect()
			if box.has_point(event.position):
				var x: float = (event.position.x - box.position.x) / box.size.x
				if x < 0.2 or x > 0.8:
					_change_partner(-1 if x < 0.2 else 1)
					return
		if _pairs_button.has_focus() and (event is InputEventKey or event is InputEventJoypadButton):
			if not event.is_echo() and (event.is_action("ui_left") or event.is_action("ui_right")):
				_change_partner(1 if event.is_action("ui_right") else -1)
				return
	if _party_menu.visible and event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		button_clicked.emit()
		_leave_party_menu()
		return
	if event is InputEventMouseButton or event.is_action("ui_accept"):
		selecting_pad = event.device if event is InputEventJoypadButton else -1


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := SunburstBackdrop.new()
	backdrop.name = "SunburstBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var duel := TextureRect.new()
	duel.texture = preload("res://assets/ui/title_duel.png")
	duel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	duel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	duel.set_anchors_preset(Control.PRESET_FULL_RECT)
	duel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(duel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	_main_menu = vbox
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 19)
	center.add_child(vbox)

	var title_box := VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", -8)
	vbox.add_child(title_box)

	var title := TextureRect.new()
	title.texture = preload("res://assets/ui/wordmark.svg")
	title.custom_minimum_size = Vector2(870, 188)
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Four-player ragdoll martial arts"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 28)
	subtitle.add_theme_color_override("font_color", Color(0.16, 0.09, 0.05, 1.0))
	subtitle.add_theme_color_override("font_outline_color", Color(1.0, 0.94, 0.72, 0.95))
	subtitle.add_theme_constant_override("outline_size", 6)
	title_box.add_child(subtitle)

	var btn_box := VBoxContainer.new()
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_box.add_theme_constant_override("separation", 13)
	btn_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(btn_box)

	var items := [
		["Play Match", func() -> void: play_match_requested.emit()],
		["Sandbox Practice", func() -> void: sandbox_requested.emit()],
		["Local Multiplayer", func() -> void: local_mp_requested.emit()],
		["Deathmatch", func() -> void: four_way_requested.emit()],
		["Party Rules", _open_party_menu],
		["Controls", func() -> void: controls_requested.emit()],
		["Challenges & More", _open_club],
		["Quit", func() -> void: quit_requested.emit()],
	]

	var buttons: Array[Button] = []
	for entry in items:
		var btn := _make_menu_button(String(entry[0]), entry[1])
		btn_box.add_child(btn)
		if btn.text == "Challenges & More":
			_club_button = btn
		if btn.text == "Party Rules":
			_party_button = btn
		buttons.append(btn)

	_first_button = buttons[0]
	_wrap_focus(buttons)

	var hint := Label.new()
	hint.text = "Deathmatch fills empty spots with bots."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 26)
	hint.add_theme_color_override("font_color", Color(0.22, 0.11, 0.04, 0.95))
	hint.add_theme_color_override("font_outline_color", Color(1.0, 0.94, 0.72, 0.95))
	hint.add_theme_constant_override("outline_size", 5)
	vbox.add_child(hint)
	_build_party_menu(center, title, subtitle)
	club = load("res://scripts/ui/club_menu.gd").new()
	center.add_child(club)
	club.click.connect(func(): button_clicked.emit())
	club.fullscreen.connect(func(): fullscreen_requested.emit())
	club.closed.connect(func():
		_main_menu.show()
		_club_button.grab_focus()
	)


func _open_club() -> void:
	_main_menu.hide()
	club.open()


func _wrap_focus(buttons: Array[Button]) -> void:
	for i in buttons.size():
		buttons[i].focus_neighbor_top = buttons[i].get_path_to(buttons[i - 1])
		buttons[i].focus_neighbor_bottom = buttons[i].get_path_to(buttons[(i + 1) % buttons.size()])


func _open_party_menu() -> void:
	_main_menu.hide()
	_party_menu.show()
	_brawl_button.grab_focus()


func _leave_party_menu() -> void:
	_party_menu.hide()
	_main_menu.show()
	_party_button.grab_focus()


func _build_party_menu(center: CenterContainer, title: TextureRect, subtitle: Label) -> void:
	_party_menu = VBoxContainer.new()
	_party_menu.add_theme_constant_override("separation", 15)
	center.add_child(_party_menu)
	var wordmark := title.duplicate() as TextureRect
	wordmark.custom_minimum_size = Vector2(610, 132)
	_party_menu.add_child(wordmark)
	var heading := subtitle.duplicate() as Label
	heading.text = "Party Rules"
	heading.add_theme_font_size_override("font_size", 42)
	_party_menu.add_child(heading)

	var modes := [
		["four_way", "Deathmatch", "Score knockouts and ring-outs.\nMost points wins."],
		["beacon", "King of the Hill", ""],
		["kiteball", "Capture the Fish", ""],
		["ricochet", "Dodgeball", "Throw for a KO. Guard to return.\nTap Chi for a spare ball."],
	]
	var buttons: Array[Button] = []
	for entry in modes:
		var mode := String(entry[0])
		var button := _make_menu_button(entry[1], func() -> void: party_requested.emit(mode, _pairs))
		button.custom_minimum_size = Vector2(824, 96)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# Keep the entire row clickable and let the standard focus style
		# extend across both the name and its two-line explanation.
		for state in ["normal", "hover", "pressed"]:
			button.get_theme_stylebox(state).content_margin_left = 24
		var rule := Label.new()
		rule.text = entry[2]
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rule.add_theme_font_size_override("font_size", 23)
		rule.add_theme_color_override("font_color", Color("fff3cf"))
		rule.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_child(rule)
		rule.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rule.offset_left = 354
		rule.offset_bottom = -4
		var divider := ColorRect.new()
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		divider.color = Color("ffc349")
		divider.position = Vector2(332, 17)
		divider.size = Vector2(4, 58)
		button.add_child(divider)
		_party_menu.add_child(button)
		buttons.append(button)
		if mode == "beacon":
			_beacon_rule = rule
		if mode == "kiteball":
			_kiteball_rule = rule
	_brawl_button = buttons[0]
	_pairs_button = _make_menu_button("", _toggle_pairs)
	_pairs_button.add_theme_font_size_override("font_size", 26)
	_party_menu.add_child(_pairs_button)
	buttons.append(_pairs_button)
	for side in [0, 1]:
		var arrow := Label.new()
		arrow.text = "<" if side == 0 else ">"
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow.add_theme_font_size_override("font_size", 30)
		_pairs_button.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		arrow.anchor_left = 0.8 * side
		arrow.anchor_right = arrow.anchor_left + 0.2
	_party_menu.add_child(_slots)
	for i in 4:
		var slot := _make_menu_button("", _switch_team.bind(i))
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(180, 60)
		slot.add_theme_font_size_override("font_size", 25)
		_slots.add_child(slot)
	var back := _make_menu_button("Back", _leave_party_menu)
	_back = back
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_party_menu.add_child(back)
	buttons.append(back)
	_wrap_focus(buttons)
	_update_party_rules()
	_party_menu.hide()


func _change_partner(direction: int) -> void:
	get_viewport().set_input_as_handled()
	button_clicked.emit()
	var index := pairing
	if index < 0:
		index = -1 if direction > 0 else 0
	teams = MatchManager.teams_for_pairing(posmod(index + direction, MatchManager.PAIR_ORDERS.size()))
	_update_party_rules()


func _switch_team(slot: int) -> void:
	# Swap with the next seat if this would leave a team empty.
	if teams.count(teams[slot]) == 1:
		teams[(slot + 1) % 4] = teams[slot]
	teams[slot] = 1 - teams[slot]
	_update_party_rules()


func _toggle_pairs() -> void:
	_pairs = not _pairs
	_update_party_rules()


func _update_party_rules() -> void:
	_pairs_button.text = "Teams (Red vs Blue)     " + ("On" if _pairs else "Off    •    Free-for-all")
	for arrow in _pairs_button.get_children():
		arrow.visible = _pairs
	_slots.visible = _pairs
	var next := _slots.get_child(0) if _pairs else _back
	_pairs_button.focus_neighbor_bottom = _pairs_button.get_path_to(next)
	_back.focus_neighbor_top = _back.get_path_to(next if _pairs else _pairs_button)
	for i in 4:
		var slot := _slots.get_child(i) as Button
		slot.text = "P%d   %s" % [i + 1, ["Red", "Blue"][teams[i]]]
		slot.focus_neighbor_top = slot.get_path_to(_pairs_button)
		slot.focus_neighbor_bottom = slot.get_path_to(_back)
		for state in ["normal", "focus", "hover", "pressed"]:
			slot.get_theme_stylebox(state).bg_color = [Color("bd221c"), Color("1456ab")][teams[i]]
	var objective := "Keep rivals off the lit center." if _pairs else "Stand alone on the lit center."
	_beacon_rule.text = objective + "\nFree Pose doubles your points."
	var bonus := "Pass first for a bonus point." if _pairs else "Each goal earns two points."
	_kiteball_rule.text = "Toss the fish into either basket.\n" + bonus


func _make_menu_button(label_text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(460, 66)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 30)
	style_button(btn)

	btn.pressed.connect(func() -> void:
		button_clicked.emit()
		callback.call()
	)
	return btn

# Share the same hard lower edge and raised focus shape throughout the menu.
static func style_button(btn: Button) -> void:
	var typeface := FontVariation.new()
	typeface.base_font = ThemeDB.fallback_font
	typeface.variation_embolden = 0.42
	btn.add_theme_font_override("font", typeface)
	btn.add_theme_color_override("font_color", Color("fff3cf"))
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color("ffdf86"))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("352033")
	normal.border_color = Color("231121")
	normal.set_border_width_all(4)
	normal.border_width_bottom = 7
	normal.set_corner_radius_all(16)
	normal.shadow_color = Color("a34a1d94")
	normal.shadow_size = 1
	normal.shadow_offset = Vector2(0, 4)
	normal.content_margin_top = 6
	normal.content_margin_bottom = 8
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color("d92d1a")
	selected.border_color = Color("fff5d0")
	selected.shadow_color = Color("771e20")
	selected.expand_margin_left = 12
	selected.expand_margin_right = 12
	var pressed := selected.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("af2016")
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("focus", selected)
	btn.add_theme_stylebox_override("hover", selected)
	btn.add_theme_stylebox_override("pressed", pressed)
