class_name WinnerOverlay
extends Control

signal rematch_requested()
signal main_menu_requested()
signal button_clicked()

const AWARDS := {
	"beacon": ["Peak Performance", "The hill is yours. So is the sweeping."],
	"kiteball": ["Black Belt in Fishing", "The fish has requested a transfer."],
	"ricochet": ["Duck of the Dojo", "To dodge the ball, first admit it exists."],
	"drill": ["Words from the master", "Practice makes perfect. Mats make it quieter."],
}
const BRAWL := [
	["Supreme Plastic", "Plastic bends. Ego comes in spare parts."],
	["Master of the Flop", "Fall seven times. Bounce on the eighth."],
	["Fist of Fortune", "A wise fist knows when to order noodles."],
]
var _award := Label.new()
var _proverb := Label.new()
var _round := 0
var _banner_label: Label = null
var _rankings_box: VBoxContainer = null
var _rematch_btn: Button = null


func _ready() -> void:
	_build_ui()


func show_results(winner_id: int, rankings: Array, mode := "") -> void:
	visible = true
	var caption: Array = AWARDS.get(mode, BRAWL[_round % BRAWL.size()])
	if winner_id < 0:
		caption = ["Shared Custody of the Trophy", "Two masters. One last dumpling."]
	_award.text = caption[0]
	_proverb.text = caption[1]
	_round += 1
	if _banner_label != null:
		_banner_label.text = "Draw" if winner_id < 0 else "Player %d wins!" % (winner_id + 1)

	if winner_id >= 0 and not rankings.is_empty() and rankings[0].get("pair", false):
		_banner_label.text = "Red wins!" if winner_id == 0 else "Blue wins!"

	if _rankings_box != null:
		for child in _rankings_box.get_children():
			child.queue_free()

		for idx in range(rankings.size()):
			var entry: Dictionary = rankings[idx]
			var row := HBoxContainer.new()
			row.custom_minimum_size = Vector2(460, 44)
			row.add_theme_constant_override("separation", 18)

			var rank_lbl := Label.new()
			rank_lbl.text = "#%d" % entry.get("rank", idx + 1)
			rank_lbl.custom_minimum_size = Vector2(56, 36)
			rank_lbl.add_theme_font_size_override("font_size", 28)
			rank_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24, 1.0))
			row.add_child(rank_lbl)

			var name_lbl := Label.new()
			var nm := String(entry.get("name", "Player"))
			if bool(entry.get("is_ai", false)):
				nm += " (CPU)"
			name_lbl.text = nm
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_font_size_override("font_size", 28)
			name_lbl.add_theme_color_override("font_color", Color(entry.get("color", Color.WHITE)).lightened(0.2))
			row.add_child(name_lbl)

			var score_lbl := Label.new()
			score_lbl.text = "%d pts" % int(entry.get("score", 0))
			score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			score_lbl.add_theme_font_size_override("font_size", 28)
			score_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0))
			row.add_child(score_lbl)

			_rankings_box.add_child(row)

	if _rematch_btn != null:
		_rematch_btn.grab_focus()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.03, 0.56)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 480)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.09, 0.07, 0.94)
	sb.border_color = Color(0.98, 0.80, 0.24, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 32
	sb.content_margin_bottom = 32
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 22)
	card.add_child(vbox)

	var banner_panel := PanelContainer.new()
	var banner_sb := StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.95, 0.64, 0.14, 1.0)
	banner_sb.border_color = Color(1.0, 0.94, 0.72, 1.0)
	banner_sb.set_border_width_all(3)
	banner_sb.set_corner_radius_all(10)
	banner_sb.content_margin_left = 20
	banner_sb.content_margin_right = 20
	banner_sb.content_margin_top = 12
	banner_sb.content_margin_bottom = 12
	banner_panel.add_theme_stylebox_override("panel", banner_sb)
	vbox.add_child(banner_panel)

	_banner_label = Label.new()
	_banner_label.text = "Winner: Player 1"
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 46)
	_banner_label.add_theme_color_override("font_color", Color(0.82, 0.12, 0.10, 1.0))
	_banner_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04, 1.0))
	_banner_label.add_theme_constant_override("outline_size", 10)
	banner_panel.add_child(_banner_label)

	var caption := VBoxContainer.new()
	vbox.add_child(caption)
	for line in [_award, _proverb]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_font_size_override("font_size", 26 if line == _award else 22)
		line.add_theme_color_override("font_color", Color("ffce59") if line == _award else Color("fff2d6"))
		caption.add_child(line)

	_rankings_box = VBoxContainer.new()
	_rankings_box.add_theme_constant_override("separation", 10)
	vbox.add_child(_rankings_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	_rematch_btn = _make_button("Rematch", func() -> void: rematch_requested.emit())
	var menu_btn := _make_button("Main Menu", func() -> void: main_menu_requested.emit())
	btn_row.add_child(_rematch_btn)
	btn_row.add_child(menu_btn)


func _make_button(label_text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(220, 56)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 26)
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.14, 0.10, 0.96)
	normal.border_color = Color(0.94, 0.84, 0.64, 0.9)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)

	var focused := StyleBoxFlat.new()
	focused.bg_color = Color(0.84, 0.18, 0.12, 1.0)
	focused.border_color = Color(1.0, 0.96, 0.80, 1.0)
	focused.set_border_width_all(3)
	focused.set_corner_radius_all(8)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focused)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)

	btn.pressed.connect(func() -> void:
		button_clicked.emit()
		callback.call()
	)
	return btn
