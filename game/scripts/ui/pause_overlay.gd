class_name PauseOverlay
extends Control

signal resume_requested()
signal restart_requested()
signal main_menu_requested()
signal ai_difficulty_cycled()
signal damage_scoring_toggled()
signal button_clicked()
signal controls_closed()

var _heading := Label.new()
var _menu_panel: PanelContainer = null
var _controls_panel: PanelContainer = null
var _resume_btn: Button = null
var _ai_btn: Button = null
var _scoring_btn: Button = null
var _back_btn: Button = null
var _ball_cells: Array[Label] = []
const LIGHTNING := ["Lightning Ball", "Hold I, then J to throw", "Hold L1, then Square", "Hold LB, then X"]
const SPARE := ["Spare ball", "Tap I, then J to throw", "Tap L1, then Square", "Tap LB, then X"]
var _standalone_controls: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func open_pause(ai_level: int, damage_scoring: bool, mode := "deathmatch") -> void:
	_heading.text = MatchManager.MODE_NAMES.get(mode, "Paused")
	for i in _ball_cells.size():
		_ball_cells[i].text = SPARE[i] if mode == "ricochet" else LIGHTNING[i]
	_ai_btn.visible = mode != "drill"
	_scoring_btn.visible = mode not in ["drill", "beacon", "kiteball", "ricochet"]
	_standalone_controls = false
	visible = true
	_menu_panel.visible = true
	_controls_panel.visible = false
	update_toggles(ai_level, damage_scoring)
	if _resume_btn != null:
		_resume_btn.grab_focus()


func open_controls_only() -> void:
	for i in _ball_cells.size():
		_ball_cells[i].text = LIGHTNING[i]
	_standalone_controls = true
	visible = true
	_menu_panel.visible = false
	_controls_panel.visible = true
	if _back_btn != null:
		_back_btn.grab_focus()


func close_overlay() -> void:
	visible = false
	_standalone_controls = false


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo() or not event.is_pressed():
		return
	if event.is_action("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		if _controls_panel.visible:
			_back_btn.pressed.emit()
		else:
			_resume_btn.pressed.emit()


func update_toggles(ai_level: int, damage_scoring: bool) -> void:
	var names := ["Dummy", "Easy", "Medium", "Hard"]
	var idx := clampi(ai_level, 0, 3)
	if _ai_btn != null:
		_ai_btn.text = "AI Difficulty: %s" % names[idx]
	if _scoring_btn != null:
		_scoring_btn.text = "Damage Scoring: %s" % ("On" if damage_scoring else "Off")


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_menu_panel = _make_card(Vector2(500, 520))
	center.add_child(_menu_panel)

	var mvbox := VBoxContainer.new()
	mvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mvbox.add_theme_constant_override("separation", 14)
	_menu_panel.add_child(mvbox)

	var heading := _heading
	heading.text = "Paused"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 46)
	heading.add_theme_color_override("font_color", Color(0.98, 0.84, 0.24, 1.0))
	heading.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04, 1.0))
	heading.add_theme_constant_override("outline_size", 8)
	mvbox.add_child(heading)

	_resume_btn = _make_button("Resume", func() -> void: resume_requested.emit())
	var controls_btn := _make_button("Controls", func() -> void:
		_menu_panel.visible = false
		_controls_panel.visible = true
		if _back_btn != null:
			_back_btn.grab_focus()
	)
	_ai_btn = _make_button("AI Difficulty: Medium", func() -> void: ai_difficulty_cycled.emit())
	_scoring_btn = _make_button("Damage Scoring: Off", func() -> void: damage_scoring_toggled.emit())
	var restart_btn := _make_button("Restart", func() -> void: restart_requested.emit())
	var main_btn := _make_button("Main Menu", func() -> void: main_menu_requested.emit())

	for btn in [_resume_btn, controls_btn, _ai_btn, _scoring_btn, restart_btn, main_btn]:
		mvbox.add_child(btn)

	_controls_panel = _make_card(Vector2(1460, 680))
	_controls_panel.visible = false
	center.add_child(_controls_panel)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 12)
	_controls_panel.add_child(cvbox)

	var chead := Label.new()
	chead.text = "Controls"
	chead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chead.add_theme_font_size_override("font_size", 42)
	chead.add_theme_color_override("font_color", Color(0.98, 0.84, 0.24, 1.0))
	chead.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04, 1.0))
	chead.add_theme_constant_override("outline_size", 8)
	cvbox.add_child(chead)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	cvbox.add_child(grid)

	var stripe := StyleBoxFlat.new()
	stripe.bg_color = Color("ffffff0e")
	stripe.content_margin_left = 16
	stripe.content_margin_right = 16
	var plain := stripe.duplicate() as StyleBoxFlat
	plain.bg_color = Color.TRANSPARENT
	var headers := ["Action", "Keyboard", "PS5 DualSense", "Xbox"]
	for h in headers:
		var lbl := Label.new()
		lbl.text = h
		lbl.custom_minimum_size = Vector2(270, 52)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_stylebox_override("normal", plain)
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.32, 1.0))
		grid.add_child(lbl)

	var rows := [
		["Move and aim", "W A S D", "Left Stick", "Left Stick"],
		["Weapon swing", "Arrow Keys", "Right Stick", "Right Stick"],
		["Punch and throw", "J", "Square", "X"],
		["Kick and swing", "K", "Triangle", "Y"],
		["Block", "L", "Circle", "B"],
		["Jump", "Space", "Cross", "A"],
		["Grab and ledge", "U", "R1", "RB"],
		LIGHTNING,
		["Firefly Dash", "Hold J or K, tap I", "Hold Square or Triangle, tap L1", "Hold X or Y, tap LB"],
		["Chi Slam", "Hold L, press and release I", "Hold Circle, press and release L1", "Hold B, press and release LB"],
		["Meditate", "Hold O", "Hold R3 or Invert", "Hold RS"],
		["Air tilt", "Q or E", "L2 or R2", "LT or RT"],
		["Free Pose", "Hold F", "Hold L2 + R2", "Hold LT + RT"],
		["Pause", "Escape", "Options", "Menu"],
	]

	for row_idx in rows.size():
		var row: Array = rows[row_idx]
		for col_idx in range(4):
			var cell := Label.new()
			cell.text = String(row[col_idx])
			cell.custom_minimum_size = Vector2(270, 44)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cell.add_theme_stylebox_override("normal", stripe if row_idx % 2 == 0 else plain)
			cell.add_theme_font_size_override("font_size", 22)
			cell.add_theme_color_override(
				"font_color",
				Color(0.98, 0.95, 0.88, 1.0) if col_idx == 0 else Color("eee6ea")
			)
			grid.add_child(cell)
			if row == LIGHTNING:
				_ball_cells.append(cell)

	var footer := CenterContainer.new()
	cvbox.add_child(footer)

	_back_btn = _make_button("Back", func() -> void:
		if _standalone_controls:
			close_overlay()
			controls_closed.emit()
		else:
			_controls_panel.visible = false
			_menu_panel.visible = true
			if _resume_btn != null:
				_resume_btn.grab_focus()
	)
	footer.add_child(_back_btn)


func _make_card(min_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("261a29fc")
	sb.border_color = Color(0.98, 0.80, 0.24, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 28
	sb.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _make_button(label_text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(380, 54)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 26)
	TitleOverlay.style_button(btn)

	btn.pressed.connect(func() -> void:
		button_clicked.emit()
		callback.call()
	)
	return btn
