class_name PadGlyphs
extends RefCounted
## Controller legends in local canvas units. The caller supplies the seat's device
## kind and owns the canvas transform. No input polling or router dependency.

# Columns of the original printable sheet. Switch uses the same physical
# positions as Xbox with different legends.
const KINDS := [&"playstation", &"xbox", &"generic", &"keyboard"]
const BUTTONS := [
	&"south", &"east", &"west", &"north", &"l1", &"r1", &"l2", &"r2", &"l3", &"r3",
	&"start", &"select", &"dpad", &"dpad_up", &"dpad_down", &"dpad_left", &"dpad_right",
	&"stick_left", &"stick_right", &"stick_left_rotate", &"stick_right_rotate",
]

const _PLAYSTATION := {
	&"south": "Cross", &"east": "Circle", &"west": "Square", &"north": "Triangle",
	&"l1": "L1", &"r1": "R1", &"l2": "L2", &"r2": "R2", &"l3": "L3", &"r3": "R3",
	&"start": "Options", &"select": "Create",
}
const _XBOX := {
	&"south": "A", &"east": "B", &"west": "X", &"north": "Y",
	&"l1": "LB", &"r1": "RB", &"l2": "LT", &"r2": "RT", &"l3": "LS", &"r3": "RS",
	&"start": "Menu", &"select": "View",
}
const _SWITCH := {
	&"south": "B", &"east": "A", &"west": "Y", &"north": "X",
	&"l1": "L", &"r1": "R", &"l2": "ZL", &"r2": "ZR", &"l3": "LS", &"r3": "RS",
	&"start": "+", &"select": "−",
}
# Layout numbers, independent of a specific pad's raw hardware indices.
const _GENERIC := {
	&"south": "Button 1", &"east": "Button 2", &"west": "Button 3", &"north": "Button 4",
	&"l1": "Button 5", &"r1": "Button 6", &"l2": "Button 7", &"r2": "Button 8",
	&"select": "Button 9", &"start": "Button 10", &"l3": "Button 11", &"r3": "Button 12",
}
const _COMMON := {
	&"dpad": "D-pad", &"dpad_up": "D-pad Up", &"dpad_down": "D-pad Down",
	&"dpad_left": "D-pad Left", &"dpad_right": "D-pad Right",
	&"stick_left": "Left stick", &"stick_right": "Right stick",
	&"stick_left_rotate": "Rotate left stick", &"stick_right_rotate": "Rotate right stick",
}
# Glade P1, including E for either trigger and the C/V heavy attacks. Solo
# allows arrows to aim. In the editor A/D rotates the figure. A held staff
# swings with either strike key, as there is no independent keyboard sweep.
const _KEYBOARD := {
	&"taunt": "Q", &"p2_taunt": "P", &"solo_taunt": "Z",
	&"p2_jump": "Up", &"p2_guard": "I",
	&"previous": "Q", &"next": "E", &"rewards": "R", &"preset": "Home",
	&"tab": "Tab", &"pause_key": "F1",
	&"match_slam": "Y", &"match_lightning": "Z", &"match_meditate": "X",
	&"solo_slam": "C", &"meditate": "M",
	&"south": "W", &"east": "R", &"west": "F", &"north": "G",
	&"l1": "T", &"r1": "H", &"l2": "E", &"r2": "E", &"l3": "Shift", &"r3": "C/V",
	&"start": "Esc", &"select": "B", &"enter": "Enter", &"esc": "Esc",
	&"dpad": "Arrows", &"dpad_up": "Up", &"dpad_down": "Down",
	&"dpad_left": "Left", &"dpad_right": "Right",
	&"stick_left": "WASD", &"stick_right": "Arrows",
	&"stick_left_rotate": "WASD", &"stick_right_rotate": "A/D", &"staff": "F/G",
}
const _ACTIONS := {
	&"jump": &"south", &"punch": &"west", &"throw": &"west", &"kick": &"north",
	&"guard": &"east", &"block": &"east", &"slam": &"east", &"grab": &"r1",
	&"firefly": &"l1", &"chi": &"l1", &"pose": &"l2", &"pause": &"start",
	&"aim": &"stick_right", &"swing": &"stick_right", &"move": &"stick_left",
	&"confirm": &"south", &"cancel": &"east",
}
const _DIRECTIONS := {
	&"dpad_up": Vector2.UP, &"dpad_down": Vector2.DOWN,
	&"dpad_left": Vector2.LEFT, &"dpad_right": Vector2.RIGHT,
}
const _XBOX_COLORS := {
	&"south": Color("80ee44"), &"east": Color("ff5043"),
	&"west": Color("4cbaff"), &"north": Color("ffdc3a"),
}
const _INK := Color("130100")
static var _bold: FontVariation


static func label(kind: StringName, button: StringName) -> String:
	if kind == &"keyboard":
		return _KEYBOARD.get(button, "?")
	if _COMMON.has(button):
		return _COMMON[button]
	match kind:
		&"playstation": return _PLAYSTATION.get(button, "?")
		&"xbox": return _XBOX.get(button, "?")
		&"switch": return _SWITCH.get(button, "?")
		_: return _GENERIC.get(button, "?")


## Primary glyph. Either trigger poses. Confirm and cancel share the face
## buttons with jump and guard only on pads.
static func action_button(kind: StringName, action: StringName) -> StringName:
	if kind == &"keyboard":
		match action:
			&"confirm": return &"enter"
			&"cancel": return &"esc"
			&"swing": return &"staff"
	return _ACTIONS.get(action, &"")


## Main Controls order from ui_hud.md §9 (4F.1407). Each [button, text]
## pair can go directly into prompt_row or a separate diagram callout.
static func controls_text(kind: StringName) -> Array:
	var pose := "Free Pose"
	if kind != &"keyboard":
		pose += " (or %s)" % label(kind, &"r2")
	return [
		[action_button(kind, &"kick"), "Kick"],
		[action_button(kind, &"punch"), "Punch/Throw"],
		[action_button(kind, &"guard"), "Block/Slam"],
		[action_button(kind, &"jump"), "Jump"],
		[action_button(kind, &"swing"), "Swing staff" if kind == &"keyboard" else "Swing weapon or object"],
		[action_button(kind, &"move"), "Move/Aim"],
		[action_button(kind, &"grab"), "Pick Up/Grab/Drop"],
		[action_button(kind, &"pose"), pose],
		[action_button(kind, &"firefly"), "Firefly/Chi"],
		[action_button(kind, &"pause"), "Pause/Options"],
	]


# Same base as ModeLevelSelect. Cache the variation so an animated menu can
# measure and draw every frame without allocating a font per button.
static func _font() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
		_bold.spacing_glyph = 1
	return _bold


static func _text_width(text: String, pixels: int) -> float:
	return _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x


# The emboldened final glyph (especially the k in Back) can extend several
# pixels past its advance. Reserve that ink when packing or aligning a row.
static func _overhang(text: String, pixels: int) -> float:
	var server := TextServerManager.get_primary_interface()
	var rid := _font().get_rids()[0]
	var glyph := server.font_get_glyph_index(rid, pixels, text.unicode_at(text.length() - 1), 0)
	var point_size := Vector2i(pixels, 0)
	var end := server.font_get_glyph_offset(rid, point_size, glyph).x \
			+ server.font_get_glyph_size(rid, point_size, glyph).x
	return maxf(0, end - server.font_get_glyph_advance(rid, pixels, glyph).x)


static func _caption(canvas: CanvasItem, text: String, center: Vector2, pixels: int, color: Color) -> void:
	var baseline := center + Vector2(-0.5 * _text_width(text, pixels), pixels * 0.36)
	canvas.draw_string(_font(), baseline.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


static func _cap_pixels(text: String, size: float) -> int:
	return maxi(1, roundi(size * (0.48 if text.length() > 2 else 0.62)))


## size is the height. Allow space for wide keycaps, bumpers and menu buttons.
static func glyph_width(kind: StringName, button: StringName, size: float) -> float:
	if kind == &"keyboard" or button in [&"start", &"select"]:
		if kind == &"keyboard" and _DIRECTIONS.has(button):
			return size
		var text := label(kind, button).trim_prefix("Button ")
		return maxf(size, _text_width(text, _cap_pixels(text, size)) + size * 0.46)
	if button in [&"l1", &"r1", &"l2", &"r2"]:
		return size * 1.8
	return size


## Top-left origin. Pass null to measure before centering or right-aligning.
## The returned bounds exclude trailing space. Text uses the dark menu ink.
static func prompt_row(canvas: CanvasItem, kind: StringName, items: Array, origin: Vector2, size: float) -> Rect2:
	if items.is_empty() or size <= 0.0:
		return Rect2(origin, Vector2.ZERO)
	var pixels := maxi(1, roundi(size * 0.66))
	var x := origin.x
	var y := origin.y + size * 0.5
	for i in items.size():
		var button: StringName = items[i][0]
		var text: String = items[i][1]
		if i > 0:
			x += size * 0.82
		var width := glyph_width(kind, button, size)
		if canvas:
			draw(canvas, kind, button, Vector2(x + width * 0.5, y), size)
		x += width
		if not text.is_empty():
			x += size * 0.32
			if canvas:
				var baseline := Vector2(x, y + pixels * 0.36).round()
				canvas.draw_string(_font(), baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, _INK)
			x += _text_width(text, pixels) + _overhang(text, pixels)
	return Rect2(origin, Vector2(x - origin.x, size))


## Call from a CanvasItem's _draw or draw signal. Preserve its transform.
static func draw(canvas: CanvasItem, kind: StringName, button: StringName, center: Vector2,
		size: float, tint := Color.WHITE) -> void:
	if size <= 0.0 or tint.a <= 0.0:
		return
	var text := label(kind, button).trim_prefix("Button ")
	if kind == &"keyboard" or button in [&"l1", &"r1", &"l2", &"r2", &"start", &"select"]:
		var width := glyph_width(kind, button, size)
		_keycap(canvas, center, Vector2(width, size), kind == &"keyboard", tint)
		if _DIRECTIONS.has(button):
			var direction: Vector2 = _DIRECTIONS[button]
			canvas.draw_line(center - direction * size * 0.24, center + direction * size * 0.1,
					tint, size * 0.1, true)
			_arrow(canvas, center + direction * size * 0.27, direction, size * 0.23, tint)
		else:
			_caption(canvas, text, center, _cap_pixels(text, size), tint)
	elif button == &"dpad" or _DIRECTIONS.has(button):
		_dpad(canvas, center, size, _DIRECTIONS.get(button, Vector2.ZERO), tint)
	elif button in [&"stick_left", &"stick_right", &"stick_left_rotate", &"stick_right_rotate"]:
		_stick(canvas, center, size, button, tint)
	else:
		_disc(canvas, center, size, tint)
		if button in [&"south", &"east", &"west", &"north"]:
			if kind == &"playstation":
				_symbol(canvas, center, size, button, tint)
				return
			if kind == &"xbox":
				_caption(canvas, text, center, roundi(size * 0.71), _XBOX_COLORS[button] * tint)
				return
		_caption(canvas, text, center, roundi(size * (0.51 if text.length() > 1 else 0.71)), tint)


# Dark molded cap, a cool reflected rim at the top and a recessed face.
static func _disc(canvas: CanvasItem, c: Vector2, s: float, tint: Color) -> void:
	canvas.draw_circle(c, s * 0.50, Color("0a090c") * tint, true, -1, true)
	canvas.draw_circle(c - Vector2(0, s * 0.035), s * 0.455, Color("54555c") * tint, true, -1, true)
	canvas.draw_circle(c + Vector2(0, s * 0.013), s * 0.445, Color("101017") * tint, true, -1, true)
	canvas.draw_arc(c, s * 0.455, PI * 1.22, PI * 1.70, 18, Color("a4a4a8") * tint, s * 0.019, true)


static func _symbol(canvas: CanvasItem, c: Vector2, s: float, button: StringName, tint: Color) -> void:
	var stroke := s * 0.079
	match button:
		&"south":
			var blue := Color("45dbff") * tint
			var d := Vector2(0.255, 0.255) * s
			canvas.draw_line(c - d, c + d, blue, stroke, true)
			d.x = -d.x
			canvas.draw_line(c - d, c + d, blue, stroke, true)
		&"east":
			# Soft red halo around the Circle prompt.
			var red := Color("ff2141") * tint
			for i in 4:
				var t := float(4 - i) / 4.0
				var glow := Color(red.r, red.g, red.b, red.a * 0.10 * t)
				canvas.draw_circle(c, s * (0.321 + t * 0.16), glow, true, -1, true)
			var halo := Color(red.r, red.g * 0.6, red.b * 0.7, red.a * 0.22)
			canvas.draw_circle(c, s * 0.38, halo, true, -1, true)
			canvas.draw_circle(c, s * 0.321, red, false, stroke, true)
		&"west":
			var box := Rect2(c - Vector2.ONE * s * 0.242, Vector2.ONE * s * 0.484)
			canvas.draw_rect(box, Color("ff62dc") * tint, false, stroke, true)
		&"north":
			var top := c + Vector2(0, -0.28) * s
			var base := Vector2(0.28, 0.21) * s
			canvas.draw_polyline(PackedVector2Array([top, c + base, c + Vector2(-base.x, base.y), top]),
					Color("49fa88") * tint, stroke, true)


# Interpolate vertically across a rounded outline, with a small inward taper
# on the pad shoulders. The perimeter stroke antialiases the polygon edges.
static func _keycap(canvas: CanvasItem, c: Vector2, extent: Vector2, keyboard: bool, tint: Color) -> void:
	var s := extent.y
	var radius := s * (0.14 if keyboard else 0.19)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var inset := Vector2.ONE * (radius + s * 0.025)
	var half := extent * 0.5 - inset
	for corner in 4:
		var sign_xy: Vector2 = [Vector2(1, -1), Vector2.ONE, Vector2(-1, 1), -Vector2.ONE][corner]
		for j in 7:
			var angle := (corner - 1 + j / 6.0) * PI * 0.5
			var p := half * sign_xy + Vector2.from_angle(angle) * radius
			var t := p.y / s + 0.5
			if not keyboard:
				p.x *= 1.0 - 0.11 * t
			points.append(c + p)
			colors.append(Color("464950").lerp(Color("07070c"), t) * tint)
	canvas.draw_polygon(points, colors)
	points.append(points[0])
	canvas.draw_polyline(points, Color("0b0a0e") * tint, s * 0.05, true)
	var edge := Vector2(0, s * 0.41)
	var reach := Vector2(half.x, 0)
	canvas.draw_line(c - edge - reach, c - edge + reach, Color("83868d") * tint, s * 0.045, true)
	if keyboard:
		canvas.draw_line(c + edge - reach, c + edge + reach, Color("42444c") * tint, s * 0.035, true)


static func _arrow(canvas: CanvasItem, tip: Vector2, dir: Vector2, depth: float, color: Color) -> void:
	var base := tip - dir * depth
	var wing := dir.orthogonal() * depth * 0.85
	var points := PackedVector2Array([tip, base + wing, base - wing])
	canvas.draw_colored_polygon(points, color)
	points.append(tip)
	canvas.draw_polyline(points, color, maxf(0.7, depth * 0.10), true)


static func _dpad(canvas: CanvasItem, c: Vector2, s: float, active: Vector2, tint: Color) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for dir in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		for offset in [Vector2(0.18, 0.18), Vector2(0.48, 0.18), Vector2(0.48, -0.18)]:
			var p: Vector2 = dir * offset.x + dir.orthogonal() * offset.y
			points.append(c + p * s)
			colors.append(Color("454750").lerp(Color("0c0c13"), p.y + 0.5) * tint)
	canvas.draw_polygon(points, colors)
	points.append(points[0])
	canvas.draw_polyline(points, Color("0b0a0e") * tint, s * 0.04, true)
	for dir: Vector2 in _DIRECTIONS.values():
		var color := Color("d1d3d8") if active == Vector2.ZERO else Color("696c77")
		if dir == active:
			color = Color.WHITE
			var arm := Rect2(c + (dir * 0.31 - Vector2.ONE * 0.15) * s, Vector2.ONE * 0.3 * s)
			canvas.draw_rect(arm, Color("db1e30") * tint, true, -1, true)
		_arrow(canvas, c + dir * s * 0.393, dir, s * 0.134, color * tint)


static func _stick(canvas: CanvasItem, c: Vector2, s: float, button: StringName, tint: Color) -> void:
	_disc(canvas, c, s, tint)
	canvas.draw_circle(c, s * 0.26, Color("383a42") * tint, true, -1, true)
	var side := "L" if button in [&"stick_left", &"stick_left_rotate"] else "R"
	_caption(canvas, side, c, roundi(s * 0.44), tint)
	if button in [&"stick_left_rotate", &"stick_right_rotate"]:
		canvas.draw_arc(c, s * 0.346, -PI * 0.28, PI * 1.40, 40, tint, s * 0.06, true)
		_arrow(canvas, c + Vector2(0.03, -0.34) * s, Vector2.RIGHT, s * 0.137, tint)
	else:
		for dir: Vector2 in _DIRECTIONS.values():
			_arrow(canvas, c + dir * s * 0.425, dir, s * 0.125, tint)
