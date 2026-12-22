class_name TitleOverlay
extends Control

signal play_match_requested()
signal sandbox_requested()
signal local_mp_requested()
signal controls_requested()
signal fullscreen_requested()
signal quit_requested()
signal button_clicked()

var _first_button: Button = null


func _ready() -> void:
	_build_ui()
	focus_default()


func focus_default() -> void:
	if _first_button != null and is_visible_in_tree():
		_first_button.grab_focus()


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
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 30)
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
	btn_box.add_theme_constant_override("separation", 18)
	btn_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(btn_box)

	var items := [
		["Play Match", func() -> void: play_match_requested.emit()],
		["Sandbox Practice", func() -> void: sandbox_requested.emit()],
		["Local Multiplayer", func() -> void: local_mp_requested.emit()],
		["Controls", func() -> void: controls_requested.emit()],
		["Fullscreen", func() -> void: fullscreen_requested.emit()],
		["Quit", func() -> void: quit_requested.emit()],
	]

	var buttons: Array[Button] = []
	for entry in items:
		var btn := _make_menu_button(String(entry[0]), entry[1])
		btn_box.add_child(btn)
		buttons.append(btn)

	if not buttons.is_empty():
		_first_button = buttons[0]
		for i in range(buttons.size()):
			var prev_btn := buttons[(i - 1 + buttons.size()) % buttons.size()]
			var next_btn := buttons[(i + 1) % buttons.size()]
			buttons[i].focus_neighbor_top = buttons[i].get_path_to(prev_btn)
			buttons[i].focus_neighbor_bottom = buttons[i].get_path_to(next_btn)

	var hint := Label.new()
	hint.text = "Press Enter or Cross/A to select. Press F11 for fullscreen."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color(0.22, 0.11, 0.04, 0.95))
	vbox.add_child(hint)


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
