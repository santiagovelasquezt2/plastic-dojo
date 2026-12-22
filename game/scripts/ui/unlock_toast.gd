class_name UnlockToast
extends Control

## Sleek bottom-right animated unlock toast with FIFO queueing.
## Never blocks gameplay input or steals controller focus.

signal toast_shown(title: String, subtitle: String)
signal toast_dismissed(title: String)
signal queue_emptied()

enum State { IDLE, ENTERING, HOLDING, EXITING }

@export var enter_duration: float = 0.28
@export var hold_duration: float = 3.20
@export var exit_duration: float = 0.30
@export var slide_distance: float = 76.0

const DEFAULT_ACCENT := Color("ffcf52")
const CARD_BG := Color("231628f7")
const CARD_SHADOW := Color("190a1fd6")
const CREAM := Color("fff5d6")
const MUTED := Color("ebd4a8")
const CARD_MIN_WIDTH := 360.0
const CARD_MAX_WIDTH := 470.0
const CARD_MIN_HEIGHT := 86.0

var _queue: Array[Dictionary] = []
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _current: Dictionary = {}

var _card: PanelContainer = null
var _card_style: StyleBoxFlat = null
var _accent_bar: ColorRect = null
var _badge_panel: PanelContainer = null
var _badge_style: StyleBoxFlat = null
var _badge_glyph: Label = null
var _eyebrow_label: Label = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _progress_track: ColorRect = null
var _progress_fill: ColorRect = null
var _rest_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	if _card == null:
		_build_card()
		_card.visible = false
	_update_rest_position()
	_apply_visual_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _card != null:
		_update_rest_position()
		_apply_visual_state()


func enqueue(title: String, subtitle: String = "", accent_color: Color = DEFAULT_ACCENT) -> void:
	var clean_title := title.strip_edges()
	if clean_title.is_empty():
		return
	var entry := {
		"title": clean_title,
		"subtitle": subtitle.strip_edges(),
		"accent": accent_color,
	}
	_queue.append(entry)
	if _state == State.IDLE:
		_advance_queue()


func show_unlock(title: String, subtitle: String = "", accent_color: Color = DEFAULT_ACCENT) -> void:
	enqueue(title, subtitle, accent_color)


func dismiss_current() -> void:
	if _state == State.ENTERING or _state == State.HOLDING:
		_state = State.EXITING
		_state_timer = 0.0
		_apply_visual_state()


func clear_queue() -> void:
	_queue.clear()
	_current.clear()
	_state = State.IDLE
	_state_timer = 0.0
	if _card != null:
		_card.visible = false
		_card.modulate.a = 0.0


func is_showing() -> bool:
	return _state != State.IDLE


func get_state() -> State:
	return _state


func get_queue_size() -> int:
	return _queue.size()


func get_current_title() -> String:
	return String(_current.get("title", ""))


func get_current_subtitle() -> String:
	return String(_current.get("subtitle", ""))


func get_card_rect() -> Rect2:
	if _card == null or not _card.visible:
		return Rect2()
	return Rect2(_card.position, _card.size)


func get_rest_rect() -> Rect2:
	if _card == null:
		return Rect2()
	_update_rest_position()
	return Rect2(_rest_position, _card.size)


func _process(delta: float) -> void:
	if _state == State.IDLE:
		return
	_state_timer += maxf(0.0, delta)
	match _state:
		State.ENTERING:
			if _state_timer >= maxf(0.001, enter_duration):
				_state = State.HOLDING
				_state_timer = 0.0
		State.HOLDING:
			if _state_timer >= maxf(0.001, hold_duration):
				_state = State.EXITING
				_state_timer = 0.0
		State.EXITING:
			if _state_timer >= maxf(0.001, exit_duration):
				var finished_title := get_current_title()
				_current.clear()
				_state = State.IDLE
				_state_timer = 0.0
				if _card != null:
					_card.visible = false
				toast_dismissed.emit(finished_title)
				if not _queue.is_empty():
					_advance_queue()
				else:
					queue_emptied.emit()
				return
	_apply_visual_state()


func _advance_queue() -> void:
	if _queue.is_empty():
		_state = State.IDLE
		if _card != null:
			_card.visible = false
		return
	if _card == null:
		_build_card()
	_current = _queue.pop_front()
	var raw_title := String(_current.get("title", ""))
	var raw_sub := String(_current.get("subtitle", ""))
	var accent: Color = _current.get("accent", DEFAULT_ACCENT)

	var display_title := raw_title
	if display_title.to_upper().begins_with("UNLOCKED:"):
		display_title = display_title.substr(9).strip_edges()

	_eyebrow_label.text = "UNLOCKED"
	_eyebrow_label.add_theme_color_override("font_color", accent)
	_title_label.text = display_title
	_subtitle_label.text = raw_sub
	_subtitle_label.visible = not raw_sub.is_empty()

	_card_style.border_color = accent
	_accent_bar.color = accent
	_badge_style.border_color = accent
	_badge_style.bg_color = accent.darkened(0.65)
	_badge_glyph.add_theme_color_override("font_color", accent.lightened(0.25))
	_progress_fill.color = accent

	_card.visible = true
	_card.reset_size()
	var desired_w := clampf(_card.get_combined_minimum_size().x, CARD_MIN_WIDTH, CARD_MAX_WIDTH)
	var desired_h := maxf(CARD_MIN_HEIGHT, _card.get_combined_minimum_size().y)
	_card.size = Vector2(desired_w, desired_h)

	_state = State.ENTERING
	_state_timer = 0.0
	_update_rest_position()
	_apply_visual_state()
	toast_shown.emit(raw_title, raw_sub)


func _update_rest_position() -> void:
	if _card == null:
		return
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		view = get_viewport_rect().size
	if view.x <= 1.0 or view.y <= 1.0:
		view = Vector2(1920.0, 1080.0)
	var safe_right := view.x * 0.95 - 12.0
	var safe_bottom := view.y * 0.95 - 12.0
	var card_size := _card.size
	if card_size.x < CARD_MIN_WIDTH:
		card_size.x = CARD_MIN_WIDTH
	if card_size.y < CARD_MIN_HEIGHT:
		card_size.y = CARD_MIN_HEIGHT
	_card.size = card_size
	_rest_position = Vector2(
		maxf(view.x * 0.05 + 12.0, safe_right - card_size.x),
		maxf(view.y * 0.05 + 12.0, safe_bottom - card_size.y)
	)
	_card.pivot_offset = card_size * 0.5


func _apply_visual_state() -> void:
	if _card == null:
		return
	match _state:
		State.IDLE:
			_card.visible = false
			_card.modulate.a = 0.0
		State.ENTERING:
			var t := clampf(_state_timer / maxf(0.001, enter_duration), 0.0, 1.0)
			var ease_out := 1.0 - pow(1.0 - t, 3.0)
			_card.position = _rest_position + Vector2(slide_distance * (1.0 - ease_out), 0.0)
			_card.modulate.a = ease_out
			var sc := lerpf(0.96, 1.0, ease_out)
			_card.scale = Vector2(sc, sc)
			_set_progress_ratio(1.0)
		State.HOLDING:
			var t := clampf(_state_timer / maxf(0.001, hold_duration), 0.0, 1.0)
			_card.position = _rest_position
			_card.modulate.a = 1.0
			_card.scale = Vector2.ONE
			_set_progress_ratio(1.0 - t)
		State.EXITING:
			var t := clampf(_state_timer / maxf(0.001, exit_duration), 0.0, 1.0)
			var ease_in := t * t
			_card.position = _rest_position + Vector2(slide_distance * 0.65 * ease_in, 6.0 * ease_in)
			_card.modulate.a = 1.0 - ease_in
			_card.scale = Vector2.ONE
			_set_progress_ratio(0.0)


func _set_progress_ratio(ratio: float) -> void:
	if _progress_track == null or _progress_fill == null:
		return
	var clamped := clampf(ratio, 0.0, 1.0)
	_progress_fill.anchor_right = clamped
	_progress_fill.offset_right = 0.0


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "ToastCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.focus_mode = Control.FOCUS_NONE
	_card.custom_minimum_size = Vector2(CARD_MIN_WIDTH, CARD_MIN_HEIGHT)

	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = CARD_BG
	_card_style.border_color = DEFAULT_ACCENT
	_card_style.set_border_width_all(3)
	_card_style.set_corner_radius_all(14)
	_card_style.shadow_color = CARD_SHADOW
	_card_style.shadow_size = 4
	_card_style.shadow_offset = Vector2(0, 5)
	_card_style.content_margin_left = 14
	_card_style.content_margin_right = 18
	_card_style.content_margin_top = 12
	_card_style.content_margin_bottom = 10
	_card.add_theme_stylebox_override("panel", _card_style)
	add_child(_card)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_theme_constant_override("separation", 8)
	_card.add_child(outer_vbox)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	outer_vbox.add_child(row)

	_accent_bar = ColorRect.new()
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_accent_bar.color = DEFAULT_ACCENT
	_accent_bar.custom_minimum_size = Vector2(5, 50)
	row.add_child(_accent_bar)

	_badge_panel = PanelContainer.new()
	_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_panel.custom_minimum_size = Vector2(44, 44)
	_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge_style = StyleBoxFlat.new()
	_badge_style.bg_color = DEFAULT_ACCENT.darkened(0.65)
	_badge_style.border_color = DEFAULT_ACCENT
	_badge_style.set_border_width_all(2)
	_badge_style.set_corner_radius_all(22)
	_badge_panel.add_theme_stylebox_override("panel", _badge_style)
	row.add_child(_badge_panel)

	_badge_glyph = Label.new()
	_badge_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_glyph.text = "★"
	_badge_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_glyph.add_theme_font_size_override("font_size", 22)
	_badge_glyph.add_theme_color_override("font_color", DEFAULT_ACCENT.lightened(0.25))
	_badge_panel.add_child(_badge_glyph)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)

	_eyebrow_label = Label.new()
	_eyebrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eyebrow_label.text = "UNLOCKED"
	_eyebrow_label.add_theme_font_size_override("font_size", 13)
	_eyebrow_label.add_theme_color_override("font_color", DEFAULT_ACCENT)
	text_col.add_child(_eyebrow_label)

	_title_label = Label.new()
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.custom_minimum_size = Vector2(240, 0)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.add_theme_color_override("font_color", CREAM)
	_title_label.add_theme_color_override("font_outline_color", Color("150918"))
	_title_label.add_theme_constant_override("outline_size", 4)
	text_col.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_label.custom_minimum_size = Vector2(240, 0)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 15)
	_subtitle_label.add_theme_color_override("font_color", MUTED)
	text_col.add_child(_subtitle_label)

	_progress_track = ColorRect.new()
	_progress_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_track.color = Color("ffffff20")
	_progress_track.custom_minimum_size = Vector2(0, 4)
	outer_vbox.add_child(_progress_track)

	_progress_fill = ColorRect.new()
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_fill.color = DEFAULT_ACCENT
	_progress_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progress_track.add_child(_progress_fill)
