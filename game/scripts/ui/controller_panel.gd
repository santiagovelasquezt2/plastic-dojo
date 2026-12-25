extends Control
## Shared drawing primitives for the multiplayer card and pause panels.

const Router := preload("res://scripts/input/pad_router.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Glyphs := Prompts.Glyphs
const PANEL := preload("res://scenes/ui/settings.png")
const MARKS := preload("res://scenes/ui/details.png")
const BASE := Vector2(1280, 720)
const INK := Color("250d03")
const BERRY := Color("89002d")
const ORANGE := Color("ff9617")
const CREAM := Color("fffbb0")
## Held-stick repeat: the deflection edge moves once, then waits, then steps.
const REPEAT_DELAY := .45
const REPEAT_INTERVAL := .12
@onready var pads: Router = get_node("/root/Pads")
var face := FontVariation.new()
var cursor := 0
var _held: InputEventJoypadMotion
var _held_time := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	face.base_font = ThemeDB.fallback_font
	face.variation_embolden = .85
	face.spacing_glyph = 1
	pads.prompts_changed.connect(queue_redraw)
	pads.seat_joined.connect(_seat_changed)
	pads.seat_reconnected.connect(_seat_changed)
	pads.seat_disconnected.connect(_seat_changed)


func _notification(what: int) -> void:
	# A repeat never survives lost focus or a closed menu.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (
			what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_release_hold()


## Arm a repeat for a vertical stick edge. One stick owns it: the latest one.
func _hold(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.get_meta(&"pads_ui", &"") in [&"ui_up", &"ui_down"]:
		_held = event
		_held_time = REPEAT_DELAY


func _release_hold() -> void:
	_held = null


## The held edge when a repeat is due, else null. At most one per frame, so a
## slow frame never skips a row.
func _repeat_due(delta: float) -> InputEventJoypadMotion:
	if _held == null:
		return null
	# Godot zeroes this cache on unplug, so a removed pad also lets go.
	var push := Input.get_joy_axis(_held.device, _held.axis) * signf(_held.axis_value)
	if not is_visible_in_tree() or push <= Router.Actions.MENU_RELEASE:
		_release_hold()
		return null
	_held_time -= delta
	if _held_time > 0:
		return null
	_held_time += REPEAT_INTERVAL
	if _held_time <= 0:
		_held_time = REPEAT_INTERVAL
	return _held


func _seat_changed(_seat: int) -> void:
	queue_redraw()


func _base() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _panel(rect: Rect2) -> void:
	_base()
	draw_rect(Prompts.TV.BLEED, Color(0.06, .02, 0, .59))
	draw_texture_rect(PANEL, rect, false)


func _label(text: String, center: Vector2, height: int, ink := INK, edge := Color.TRANSPARENT,
		max_width := 900.0, aspect := .8, outline := 7,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	height = maxi(height, Prompts.TV.BODY)
	var width := face.get_string_size(text, 0, -1, height).x
	var scale_x := minf(aspect, max_width / maxf(width, 1))
	draw_set_transform(center * size / BASE, 0, size / BASE * Vector2(scale_x, 1))
	var x := -width / 2
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x = -width
	elif align == HORIZONTAL_ALIGNMENT_LEFT:
		x = 0.0
	var pos := Vector2(x, height * .34)
	if edge.a > 0:
		draw_string_outline(face, pos + Vector2(1, 1), text, 0, -1, height, outline, edge)
	draw_string(face, pos, text, 0, -1, height, ink)
	_base()


func _heading(title: String, y: int) -> void:
	_label(title, Vector2(640, y), 43, BERRY, Color.WHITE, 690, .65)


func _choices(choices: Array, y: int, gap := 56) -> void:
	for i in choices.size():
		_label(choices[i], Vector2(640, y + i * gap), 34 if i == cursor else 30,
				ORANGE if i == cursor else Color.WHITE, INK, 600, .68)


func _move(action: StringName, count: int) -> bool:
	if action not in [&"ui_up", &"ui_down"]:
		return false
	VoiceBank.cue(&"menu.cursor")
	cursor = posmod(cursor + (1 if action == &"ui_down" else -1), count)
	queue_redraw()
	return true


func _marker(seat: int, center: Vector2, factor := 1.0) -> void:
	var extent := Vector2(30, 24) * factor
	draw_texture_rect_region(MARKS, Rect2(center - extent * .5, extent), Rect2(5 + seat * 40, 53, 30, 24))


func _well(rect: Rect2, selected := false) -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(17)
	box.set_border_width_all(3)
	box.border_color = Color("fffdb5") if selected else Color("d07a1244")
	box.bg_color = Color("ed4082") if selected else Color("fff83880")
	box.shadow_size = 5
	box.shadow_offset = Vector2(1, 4)
	box.shadow_color = Color("a656002b")
	draw_style_box(box, rect)


static func has_touchpad(kind: StringName) -> bool:
	return kind == &"playstation"


func _device(kind: StringName, center: Vector2, factor := 1.0) -> void:
	# Local silhouette, with the actual face layout drawn by PadGlyphs.
	if kind == &"":
		return
	draw_set_transform(center * size / BASE, 0, size / BASE * factor)
	if kind == &"keyboard":
		_well(Rect2(-95, -45, 190, 90))
		for row in 3:
			for col in 9:
				draw_rect(Rect2(-82 + 18 * col + 2 * row, -34 + row * 17, 14, 13), INK)
		draw_rect(Rect2(-50, 18, 100, 14), INK)
	else:
		var shell := PackedVector2Array()
		var corners := [Vector2(-102, 56), Vector2(-85, -52), Vector2(-49, -55),
				Vector2(-27, -47), Vector2(27, -47), Vector2(49, -55), Vector2(85, -52),
				Vector2(102, 56), Vector2(77, 56), Vector2(43, 24), Vector2(-43, 24), Vector2(-77, 56)]
		var light := kind == &"playstation"
		var top := Color("fffdf5") if light else Color("4a4d54")
		var bottom := Color("cfc4bd") if light else Color("202227")
		var paint := PackedColorArray()
		for i in corners.size():
			var point: Vector2 = corners[i]
			var a := point.lerp(corners[i - 1], .33)
			var b := point.lerp(corners[(i + 1) % corners.size()], .33)
			for step in 8:
				var t := step / 7.0
				var p := a.lerp(point, t).lerp(point.lerp(b, t), t)
				shell.append(p)
				paint.append(top.lerp(bottom, (p.y + 54) / 110.0))
		draw_polygon(shell, paint)
		shell.append(shell[0])
		draw_polyline(shell, INK, 3, true)
		if kind == &"playstation":
			draw_line(Vector2(-25, -42), Vector2(25, -42), Color(1, 1, 1, .45), 2, true)
		for i in 4:
			var offset := Vector2(0, 17).rotated(i * PI / 2.0)
			Glyphs.draw(self, kind, [&"south", &"west", &"north", &"east"][i], Vector2(58, -16) + offset, 21)
		var left := Vector2(-56, -16)
		var stick := Vector2(-25, 7)
		Glyphs.draw(self, kind, &"dpad", left if light else stick, 31)
		Glyphs.draw(self, kind, &"stick_left", stick if light else left, 32)
		Glyphs.draw(self, kind, &"stick_right", Vector2(25, 7), 32)
		match kind:
			&"playstation":
				_draw_ps_center()
			&"xbox":
				_draw_xbox_center()
			&"switch":
				_draw_switch_center()
			_:
				_draw_generic_center()
	_base()


func _draw_pill(rect: Rect2, fill: Color, edge: Color, radius := 3.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(roundi(radius))
	draw_style_box(box, rect)


func _draw_ps_center() -> void:
	# DualSense center touchpad with subtle lightbar trim, Create/Options pills, and PS button.
	_draw_pill(Rect2(-22, -37, 44, 19), Color("5d5764"), Color("34303a"), 4.0)
	draw_line(Vector2(-22, -33), Vector2(-22, -22), Color("5ec8ff"), 1.6, true)
	draw_line(Vector2(22, -33), Vector2(22, -22), Color("5ec8ff"), 1.6, true)
	_draw_pill(Rect2(-31, -35.5, 4.4, 9.0), Color("a8a0a6"), Color("4a434c"), 2.0)
	_draw_pill(Rect2(26.6, -35.5, 4.4, 9.0), Color("a8a0a6"), Color("4a434c"), 2.0)
	draw_circle(Vector2(0, -8), 4.6, Color("1f1d24"), true, -1, true)
	draw_arc(Vector2(0, -8), 4.6, 0, TAU, 16, Color("938c94"), 1.0, true)


func _draw_xbox_center() -> void:
	# Real Xbox Wireless layout (no touchpad): Xbox Guide button, View, Menu, and Share pill.
	draw_arc(Vector2(0, -33), 13.8, PI * 1.16, PI * 1.84, 18, Color(1, 1, 1, .22), 1.6, true)
	# Illuminated Xbox Guide button.
	var guide := Vector2(0, -33)
	draw_circle(guide, 10.6, Color("121318"), true, -1, true)
	draw_arc(guide, 9.7, 0, TAU, 24, Color("7e828c"), 1.2, true)
	draw_circle(guide, 8.5, Color("f4f6f1"), true, -1, true)
	# Curved Xbox X mark inside the white dome.
	var mark := Color("1d1f25")
	draw_polyline(PackedVector2Array([
		guide + Vector2(-5.2, -5.0), guide + Vector2(-1.3, -1.3),
		guide + Vector2(1.9, 2.3), guide + Vector2(4.5, 5.6),
	]), mark, 2.0, true)
	draw_polyline(PackedVector2Array([
		guide + Vector2(5.2, -5.0), guide + Vector2(1.3, -1.3),
		guide + Vector2(-1.9, 2.3), guide + Vector2(-4.5, 5.6),
	]), mark, 2.0, true)
	draw_arc(guide, 8.5, 0, TAU, 24, Color("25272e"), 1.1, true)
	# View button (left): two overlapping rectangles.
	var view := Vector2(-19, -18)
	draw_circle(view, 5.8, Color("14161b"), true, -1, true)
	draw_arc(view, 5.8, PI * 1.1, PI * 1.9, 14, Color("7c808b"), 1.0, true)
	var icon := Color("e2e5ea")
	draw_rect(Rect2(view + Vector2(-3.1, -2.7), Vector2(4.0, 3.2)), icon, false, 1.0)
	draw_rect(Rect2(view + Vector2(-0.9, -0.7), Vector2(4.0, 3.2)), Color("14161b"), true)
	draw_rect(Rect2(view + Vector2(-0.9, -0.7), Vector2(4.0, 3.2)), icon, false, 1.0)
	# Menu button (right): three horizontal bars.
	var menu := Vector2(19, -18)
	draw_circle(menu, 5.8, Color("14161b"), true, -1, true)
	draw_arc(menu, 5.8, PI * 1.1, PI * 1.9, 14, Color("7c808b"), 1.0, true)
	for dy in [-2.1, 0.0, 2.1]:
		draw_line(menu + Vector2(-3.0, dy), menu + Vector2(3.0, dy), icon, 1.1, true)
	# Series X|S Share button (lower center): compact rounded pill with upload mark.
	_draw_pill(Rect2(-5.4, -16.8, 10.8, 6.2), Color("16181e"), Color("6c707a"), 2.5)
	draw_line(Vector2(-2.3, -12.4), Vector2(2.3, -12.4), icon, 1.0, true)
	draw_polyline(PackedVector2Array([
		Vector2(-1.4, -14.1), Vector2(0.0, -15.5), Vector2(1.4, -14.1),
	]), icon, 1.0, true)
	draw_line(Vector2(0.0, -15.3), Vector2(0.0, -13.0), icon, 1.0, true)


func _draw_switch_center() -> void:
	# Switch Pro layout (no touchpad): minus, plus, Capture square, and Home circle.
	var icon := Color("dce0e6")
	draw_circle(Vector2(-18, -28), 5.0, Color("14161b"), true, -1, true)
	draw_line(Vector2(-20.6, -28), Vector2(-15.4, -28), icon, 1.2, true)
	draw_circle(Vector2(18, -28), 5.0, Color("14161b"), true, -1, true)
	draw_line(Vector2(15.4, -28), Vector2(20.6, -28), icon, 1.2, true)
	draw_line(Vector2(18, -30.6), Vector2(18, -25.4), icon, 1.2, true)
	_draw_pill(Rect2(-14.5, -17.5, 7.0, 7.0), Color("16181e"), Color("6e727c"), 1.5)
	draw_circle(Vector2(11, -14), 4.8, Color("181a20"), true, -1, true)
	draw_arc(Vector2(11, -14), 4.8, 0, TAU, 16, Color("8b8f99"), 1.0, true)


func _draw_generic_center() -> void:
	# Generic pad layout (no touchpad): Select and Start pills plus status LED.
	_draw_pill(Rect2(-20, -27, 13, 6.2), Color("181a20"), Color("6e727c"), 3.0)
	_draw_pill(Rect2(7, -27, 13, 6.2), Color("181a20"), Color("6e727c"), 3.0)
	draw_circle(Vector2(0, -14), 2.2, Color("8f949e"), true, -1, true)
