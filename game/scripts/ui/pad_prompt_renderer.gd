extends RefCounted
## Procedural button badges for PlayStation, Xbox and keyboard, plus a footer
## PromptBar that follows the active device. Every pixel is rasterized here from
## distance fields and a small stroke alphabet. No image or font asset is used
## for the badges.
##
## Proportions and colours follow the reference footers in research/spec/frames/ui
## (15, 16, 22, 24, 03, 08): a near-black moulded cap, a grey reflected rim on
## top and a thin coloured symbol. Square does not appear in a colour footer, so
## its pink is the standard console pad colour.

const PadGlyphs := preload("res://scripts/input/pad_glyphs.gd")

const PLAYSTATION := &"playstation"
const XBOX := &"xbox"
const KEYBOARD := &"keyboard"
const FAMILIES: Array[StringName] = [PLAYSTATION, XBOX, KEYBOARD]
## Physical positions: Cross/A, Circle/B, Square/X, Triangle/Y, shoulders, Start.
const BUTTONS: Array[StringName] = [&"south", &"east", &"west", &"north", &"l1", &"r1", &"start"]
const ACTIONS: Array[StringName] = [&"confirm", &"back", &"toggle", &"start"]
const DEFAULT_LABELS := {&"confirm": "Confirm", &"back": "Back", &"toggle": "Toggle", &"start": "Start"}

const _NAMES := {
	PLAYSTATION: ["Cross", "Circle", "Square", "Triangle", "L1", "R1", "Options"],
	XBOX: ["A", "B", "X", "Y", "LB", "RB", "Menu"],
}
# The menu keys the game already binds: ui_accept, ui_cancel, ui_preset, Tab.
const _ACTION_KEYS := {&"confirm": "Enter", &"back": "Esc", &"toggle": "Home", &"start": "Tab"}

const CROSS_COLOR := Color("5afae2")
const CIRCLE_COLOR := Color("bc1236")
const SQUARE_COLOR := Color("f57ad0")
const TRIANGLE_COLOR := Color("4cf859")
const XBOX_COLORS := {
	&"south": Color("6fcf3c"), &"east": Color("e8392f"),
	&"west": Color("2f8fea"), &"north": Color("f7c61c"),
}
const LEGEND_INK := Color("130100")
const _CAP_INK := Color("e9ebee")

const MIN_PIXELS := 8
const MAX_PIXELS := 256
# Canvas commands hold texture RIDs, so the limit stays far above live use.
const _CACHE_LIMIT := 512

# Strokes on a 4 x 6 grid, y down. Each entry is a list of polylines.
const _STROKES := {
	"A": [[0, 6, 0, 2, 2, 0, 4, 2, 4, 6], [0, 4, 4, 4]],
	"B": [[0, 0, 3, 0, 4, 1, 4, 2, 3, 3, 0, 3], [3, 3, 4, 4, 4, 5, 3, 6, 0, 6, 0, 0]],
	"C": [[4, 1, 3, 0, 1, 0, 0, 1, 0, 5, 1, 6, 3, 6, 4, 5]],
	"E": [[4, 0, 0, 0, 0, 6, 4, 6], [0, 3, 3, 3]],
	"F": [[4, 0, 0, 0, 0, 6], [0, 3, 3, 3]],
	"G": [[4, 1, 3, 0, 1, 0, 0, 1, 0, 5, 1, 6, 3, 6, 4, 5, 4, 3, 2, 3]],
	"H": [[0, 0, 0, 6], [4, 0, 4, 6], [0, 3, 4, 3]],
	"I": [[1, 0, 3, 0], [2, 0, 2, 6], [1, 6, 3, 6]],
	"L": [[0, 0, 0, 6, 4, 6]],
	"M": [[0, 6, 0, 0, 2, 3, 4, 0, 4, 6]],
	"N": [[0, 6, 0, 0, 4, 6, 4, 0]],
	"O": [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0]],
	"P": [[0, 6, 0, 0, 3, 0, 4, 1, 4, 2, 3, 3, 0, 3]],
	"R": [[0, 6, 0, 0, 3, 0, 4, 1, 4, 2, 3, 3, 0, 3], [2, 3, 4, 6]],
	"S": [[4, 1, 3, 0, 1, 0, 0, 1, 0, 2, 1, 3, 3, 3, 4, 4, 4, 5, 3, 6, 1, 6, 0, 5]],
	"T": [[0, 0, 4, 0], [2, 0, 2, 6]],
	"W": [[0, 0, 1, 6, 2, 3, 3, 6, 4, 0]],
	"X": [[0, 0, 4, 6], [4, 0, 0, 6]],
	"Y": [[0, 0, 2, 3, 4, 0], [2, 3, 2, 6]],
	"D": [[0, 0, 2, 0, 4, 2, 4, 4, 2, 6, 0, 6, 0, 0]],
	"J": [[4, 0, 4, 5, 3, 6, 1, 6, 0, 5]],
	"K": [[0, 0, 0, 6], [4, 0, 0, 4], [1, 3, 4, 6]],
	"Q": [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0], [2, 4, 4, 6]],
	"U": [[0, 0, 0, 5, 1, 6, 3, 6, 4, 5, 4, 0]],
	"V": [[0, 0, 2, 6, 4, 0]],
	"Z": [[0, 0, 4, 0, 0, 6, 4, 6]],
	"0": [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0], [1, 4, 3, 2]],
	"1": [[1, 1, 2, 0, 2, 6], [1, 6, 3, 6]],
	"2": [[0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 0, 6, 4, 6]],
	"3": [[0, 0, 4, 0, 2, 2, 4, 4, 4, 5, 3, 6, 1, 6, 0, 5]],
	"4": [[3, 6, 3, 0, 0, 4, 4, 4]],
	"5": [[4, 0, 0, 0, 0, 3, 3, 3, 4, 4, 4, 5, 3, 6, 0, 6]],
	"6": [[3, 0, 1, 0, 0, 1, 0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3]],
	"7": [[0, 0, 4, 0, 1, 6]],
	"8": [[1, 0, 3, 0, 4, 1, 4, 2, 3, 3, 1, 3, 0, 2, 0, 1, 1, 0],
			[1, 3, 0, 4, 0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 3, 3]],
	"9": [[4, 3, 1, 3, 0, 2, 0, 1, 1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6]],
	"/": [[0, 6, 4, 0]],
}

static var _cache := {}


## Controller family from the reported device name. Unknown names fall back to
## the keyboard legends.
static func classify(device_name: String) -> StringName:
	var text := device_name.to_lower()
	# Xbox first: "XInput" pads sometimes carry a second vendor word.
	for token in ["xbox", "xinput", "x-input"]:
		if text.contains(token):
			return XBOX
	for token in ["dualsense", "dualshock", "playstation", "sony", "ps5", "ps4", "console"]:
		if text.contains(token):
			return PLAYSTATION
	return KEYBOARD


## Accepts a footer action or a physical button. Reference builds show both face
## conventions, so the caller can swap Confirm and Back.
static func action_button(action: StringName, swap_confirm_back := false) -> StringName:
	match action:
		&"confirm": return &"east" if swap_confirm_back else &"south"
		&"back": return &"south" if swap_confirm_back else &"east"
		&"toggle": return &"north"
	return action if action in BUTTONS else &""


## Caption of a badge. Keyboard menu actions use menu keys, while raw buttons
## use the gameplay keys from the shared pad glyph table.
static func button_name(family: StringName, action: StringName, swap_confirm_back := false) -> String:
	var button := action_button(action, swap_confirm_back)
	if family not in FAMILIES or button == &"":
		return ""
	if family == KEYBOARD:
		return _ACTION_KEYS[action] if _ACTION_KEYS.has(action) else PadGlyphs.label(KEYBOARD, button)
	return _NAMES[family][BUTTONS.find(button)]


## Badge extent for a given height. Wide for shoulders, Options and long keys.
static func glyph_size(family: StringName, action: StringName, height: float) -> Vector2:
	var caption := button_name(family, action)
	if caption.is_empty() or height <= 0.0:
		return Vector2.ZERO
	var button := action_button(action)
	var width := 1.0
	if family == KEYBOARD:
		width = maxf(1.0, _text_units(caption.to_upper(), _cap_height(caption)) + 0.46)
	elif button in [&"l1", &"r1"]:
		width = 1.6
	elif button == &"start" and family == PLAYSTATION:
		width = _text_units("OPTIONS", _cap_height("OPTIONS")) + 0.40
	return Vector2(roundf(width * height), height)


## A fresh antialiased RGBA badge, or null for an unknown family or action.
static func glyph_image(family: StringName, action: StringName, pixels: int,
		swap_confirm_back := false) -> Image:
	var button := action_button(action, swap_confirm_back)
	var caption := button_name(family, action, swap_confirm_back)
	if caption.is_empty():
		return null
	var h := clampi(pixels, MIN_PIXELS, MAX_PIXELS)
	# The swapped button decides the artwork. Keyboard keys never swap.
	var shape_key: StringName = action if family == KEYBOARD else button
	var w := int(glyph_size(family, shape_key, h).x)
	if family == KEYBOARD:
		return key_image(caption, h)
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var c := Vector2(w, h) * 0.5
	if button in [&"l1", &"r1"] or (button == &"start" and family == PLAYSTATION):
		_cap(image, c, Vector2(w, h * 0.86), 0.30 * h)
		var text := "OPTIONS" if button == &"start" else caption
		_text(image, text, c, _cap_height(text) * h, _CAP_INK)
	else:
		_cap(image, c, Vector2(h, h), 0.5 * h)
		if button == &"start":
			for row in [-0.17, 0.0, 0.17]:
				var y: float = c.y + row * h
				_lines(image, [PackedVector2Array([Vector2(c.x - 0.22 * h, y),
						Vector2(c.x + 0.22 * h, y)])], 0.045 * h, _CAP_INK)
		elif family == XBOX:
			_text(image, caption, c, 0.46 * h, XBOX_COLORS[button], 0.062 * h)
		else:
			_symbol(image, c, h, button)
	return image


## A keycap for any key caption, or null if a character has no strokes.
static func key_image(caption: String, pixels: int) -> Image:
	var text := caption.to_upper()
	if text.is_empty():
		return null
	for letter in text:
		if not _STROKES.has(letter):
			return null
	var h := clampi(pixels, MIN_PIXELS, MAX_PIXELS)
	var w := int(roundf(maxf(1.0, _text_units(text, _cap_height(text)) + 0.46) * h))
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var c := Vector2(w, h) * 0.5
	_cap(image, c, Vector2(w, h), 0.16 * h)
	_text(image, text, c, _cap_height(text) * h, _CAP_INK)
	return image


## Cached texture with mipmaps, so a badge stays clean when drawn smaller.
static func glyph_texture(family: StringName, action: StringName, pixels: int,
		swap_confirm_back := false) -> ImageTexture:
	var key := "%s/%s/%d/%d" % [family, action, clampi(pixels, MIN_PIXELS, MAX_PIXELS),
			int(swap_confirm_back)]
	if _cache.has(key):
		return _cache[key]
	return _store(key, glyph_image(family, action, pixels, swap_confirm_back))


static func key_texture(caption: String, pixels: int) -> ImageTexture:
	var key := "key/%s/%d" % [caption.to_upper(), clampi(pixels, MIN_PIXELS, MAX_PIXELS)]
	if _cache.has(key):
		return _cache[key]
	return _store(key, key_image(caption, pixels))


static func _store(key: String, image: Image) -> ImageTexture:
	if image == null:
		return null
	image.generate_mipmaps()
	if _cache.size() >= _CACHE_LIMIT:
		_cache.clear()
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


## Keys of the textures built since the last clear.
static func cached_keys() -> Array:
	return _cache.keys()


static func cache_size() -> int:
	return _cache.size()


static func clear_cache() -> void:
	_cache.clear()


static func _symbol(image: Image, c: Vector2, h: float, button: StringName) -> void:
	match button:
		&"south":
			var d := Vector2(0.215, 0.215) * h
			var e := Vector2(d.x, -d.y)
			_lines(image, [PackedVector2Array([c - d, c + d]), PackedVector2Array([c - e, c + e])],
					0.043 * h, CROSS_COLOR)
		&"east":
			_disc_ring(image, c, 0.275 * h, 0.052 * h, CIRCLE_COLOR)
		&"west":
			var s := 0.215 * h
			_lines(image, [PackedVector2Array([c + Vector2(-s, -s), c + Vector2(s, -s),
					c + Vector2(s, s), c + Vector2(-s, s), c + Vector2(-s, -s)])], 0.043 * h, SQUARE_COLOR)
		&"north":
			var top := c + Vector2(0, -0.27) * h
			_lines(image, [PackedVector2Array([top, c + Vector2(0.27, 0.19) * h,
					c + Vector2(-0.27, 0.19) * h, top])], 0.044 * h, TRIANGLE_COLOR)


# Dark outline, grey rim that fades downward and a recessed blue-black face.
static func _cap(image: Image, c: Vector2, extent: Vector2, radius: float) -> void:
	var h := extent.y
	var edge := maxf(1.0, h * 0.035)
	_round_rect(image, c, extent - Vector2.ONE, radius, Color("0b0d10"), Color("0b0d10"))
	_round_rect(image, c - Vector2(0, h * 0.008), extent - Vector2.ONE * edge * 2.0,
			radius - edge, Color("9aa0a8"), Color("191d23"))
	_round_rect(image, c + Vector2(0, h * 0.022), extent - Vector2.ONE * edge * 4.0,
			radius - edge * 2.0, Color("202b36"), Color("10151c"))


static func _round_rect(image: Image, c: Vector2, extent: Vector2, radius: float,
		top: Color, bottom: Color) -> void:
	var half := extent * 0.5
	var r := clampf(radius, 0.0, minf(half.x, half.y))
	var inner := half - Vector2(r, r)
	var area := _area(image, c - half, c + half)
	for y in range(area.position.y, area.end.y):
		var color := top.lerp(bottom, clampf((y + 0.5 - c.y + half.y) / extent.y, 0.0, 1.0))
		for x in range(area.position.x, area.end.x):
			var q := (Vector2(x + 0.5, y + 0.5) - c).abs() - inner
			var d := q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - r
			_blend(image, x, y, color, 0.5 - d)


static func _disc_ring(image: Image, c: Vector2, radius: float, half_width: float, color: Color) -> void:
	var reach := Vector2.ONE * (radius + half_width)
	var area := _area(image, c - reach, c + reach)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var d := absf(Vector2(x + 0.5, y + 0.5).distance_to(c) - radius) - half_width
			_blend(image, x, y, color, 0.5 - d)


# Round-capped strokes. One minimum distance per pixel, so joints never darken.
static func _lines(image: Image, polylines: Array, half_width: float, color: Color) -> void:
	var low := Vector2.INF
	var high := -Vector2.INF
	for line: PackedVector2Array in polylines:
		for point in line:
			low = low.min(point)
			high = high.max(point)
	var area := _area(image, low - Vector2.ONE * half_width, high + Vector2.ONE * half_width)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := Vector2(x + 0.5, y + 0.5)
			var best := INF
			for line: PackedVector2Array in polylines:
				for i in line.size() - 1:
					var near := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
					best = minf(best, p.distance_squared_to(near))
			_blend(image, x, y, color, 0.5 - (sqrt(best) - half_width))


static func _area(image: Image, low: Vector2, high: Vector2) -> Rect2i:
	var rect := Rect2i(Vector2i((low - Vector2.ONE).floor()), Vector2i.ZERO)
	rect.end = Vector2i((high + Vector2.ONE).ceil())
	return rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))


static func _blend(image: Image, x: int, y: int, color: Color, coverage: float) -> void:
	if coverage <= 0.0:
		return
	var src := color
	src.a *= minf(coverage, 1.0)
	image.set_pixel(x, y, image.get_pixel(x, y).blend(src))


# Cap height as a fraction of the badge height.
static func _cap_height(caption: String) -> float:
	return 0.42 if caption.length() == 1 else (0.36 if caption.length() < 4 else 0.30)


# Advance of a stroke-font word, in badge heights.
static func _text_units(text: String, cap: float) -> float:
	return cap * (text.length() * 4.0 + maxi(0, text.length() - 1) * 1.8) / 6.0


static func _text(image: Image, text: String, c: Vector2, cap: float, color: Color,
		half_width := 0.0) -> void:
	var unit := cap / 6.0
	var x := c.x - (text.length() * 4.0 + (text.length() - 1) * 1.8) * unit * 0.5
	var polylines := []
	for letter in text:
		for stroke: Array in _STROKES[letter]:
			var line := PackedVector2Array()
			for i in range(0, stroke.size(), 2):
				line.append(Vector2(x + stroke[i] * unit, c.y - cap * 0.5 + stroke[i + 1] * unit))
			polylines.append(line)
		x += 5.8 * unit
	_lines(image, polylines, half_width if half_width > 0.0 else maxf(0.6, cap * 0.085), color)


## Footer legend. Sizes are in local canvas units (the HUD uses 1280 x 720).
## It redraws only on a change, so it does not depend on the frame or tick rate.
class PromptBar:
	extends Control

	signal family_changed(family: StringName)

	# The outer script, loaded at run time to avoid a self-preload cycle.
	const _PATH := "res://scripts/ui/pad_prompt_renderer.gd"
	const AXIS_THRESHOLD := 0.5
	# Ratios of the badge height, measured on the reference footers.
	const LABEL_GAP := 0.40
	const ITEM_GAP := 0.85
	const LABEL_SIZE := 0.66

	var family: StringName = &"keyboard":
		set(value):
			if value == family or value not in [&"playstation", &"xbox", &"keyboard"]:
				return
			family = value
			_changed()
			family_changed.emit(family)
	var swap_confirm_back := false:
		set(value):
			swap_confirm_back = value
			_changed()
	var badge_height := 32.0:
		set(value):
			badge_height = maxf(1.0, value)
			_changed()
	var alignment := HORIZONTAL_ALIGNMENT_CENTER:
		set(value):
			alignment = value
			queue_redraw()
	var ink := Color("130100"):
		set(value):
			ink = value
			queue_redraw()
	var auto_detect := true
	## Joypad id -> device name, and the connected ids. Replaceable for tests.
	var name_provider := Callable(Input, "get_joy_name")
	var devices_provider := Callable(Input, "get_connected_joypads")
	var active_device := -1
	var draw_count := 0

	var _prompts: Array = [[&"back", "Back"], [&"confirm", "Confirm"]]
	var _renderer: GDScript = load(_PATH)
	var _font: FontVariation

	func _init() -> void:
		# Pause menus must still follow the device that the player picks up.
		process_mode = Node.PROCESS_MODE_ALWAYS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.9
		_font.spacing_glyph = 1

	func _enter_tree() -> void:
		Input.joy_connection_changed.connect(_connection_changed)

	func _exit_tree() -> void:
		Input.joy_connection_changed.disconnect(_connection_changed)

	func _ready() -> void:
		if auto_detect:
			var devices: Array = devices_provider.call()
			if not devices.is_empty():
				use_device(devices[0])

	## Each entry is an action, or [action, label]. Unknown entries are refused
	## as a whole, so a bad call never leaves a half-built footer.
	func set_prompts(entries: Array) -> bool:
		var next := []
		for entry in entries:
			var pair: Array = entry if entry is Array else [entry]
			if pair.is_empty() or _renderer.action_button(pair[0]) == &"":
				return false
			var fallback: String = _renderer.DEFAULT_LABELS.get(pair[0], "")
			next.append([StringName(pair[0]), str(pair[1]) if pair.size() > 1 else fallback])
		_prompts = next
		_changed()
		return true

	func prompts() -> Array:
		return _prompts.duplicate(true)

	func use_device(device: int) -> void:
		active_device = device
		family = _renderer.classify(name_provider.call(device))

	func use_keyboard() -> void:
		active_device = -1
		family = &"keyboard"

	## Deliberate input only: releases, key repeat, mouse travel and stick drift
	## do not flip the legends.
	func observe(event: InputEvent) -> void:
		if not auto_detect:
			return
		if event is InputEventJoypadButton:
			if event.pressed:
				use_device(event.device)
		elif event is InputEventJoypadMotion:
			if absf(event.axis_value) >= AXIS_THRESHOLD:
				use_device(event.device)
		elif event is InputEventKey or event is InputEventMouseButton:
			if event.is_pressed() and not event.is_echo():
				use_keyboard()

	func _input(event: InputEvent) -> void:
		observe(event)

	func _connection_changed(device: int, connected: bool) -> void:
		if not auto_detect or connected or device != active_device:
			return
		var devices: Array = devices_provider.call()
		devices.erase(device)
		if devices.is_empty():
			use_keyboard()
		else:
			use_device(devices[0])

	func _changed() -> void:
		update_minimum_size()
		queue_redraw()

	func _label_pixels() -> int:
		return maxi(1, roundi(badge_height * LABEL_SIZE))

	## Unscaled layout from x = 0: one {action, label, badge, text_x} per entry.
	func _items() -> Array:
		var items := []
		var x := 0.0
		for entry in _prompts:
			if not items.is_empty():
				x += badge_height * ITEM_GAP
			# A swapped pad badge has the same width, as both are face buttons.
			var extent: Vector2 = _renderer.glyph_size(family, entry[0], badge_height)
			var item := {"action": entry[0], "label": entry[1], "badge": Rect2(Vector2(x, 0), extent)}
			x += extent.x
			if not item.label.is_empty():
				x += badge_height * LABEL_GAP
				item.text_x = x
				# Reserve the ink of the emboldened last letter.
				x += ceilf(_font.get_string_size(item.label, HORIZONTAL_ALIGNMENT_LEFT, -1,
						_label_pixels()).x + badge_height * 0.08)
			items.append(item)
		return items

	func _natural_width() -> float:
		var items := _items()
		if items.is_empty():
			return 0.0
		var last: Dictionary = items.back()
		if last.label.is_empty():
			return last.badge.end.x
		return last.text_x + ceilf(_font.get_string_size(last.label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				_label_pixels()).x + badge_height * 0.08)

	## Where the legend lands inside the control. A narrow control shrinks it.
	func content_rect() -> Rect2:
		var natural := _natural_width()
		if natural <= 0.0:
			return Rect2()
		var fit := minf(1.0, size.x / natural) if size.x > 0.0 else 1.0
		var extent := Vector2(natural, badge_height) * fit
		var x := 0.0
		if alignment == HORIZONTAL_ALIGNMENT_CENTER:
			x = (size.x - extent.x) * 0.5
		elif alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			x = size.x - extent.x
		return Rect2(Vector2(x, (size.y - extent.y) * 0.5).round(), extent)

	func _get_minimum_size() -> Vector2:
		# Width stays free so a narrow parent can shrink the legend to fit.
		return Vector2(0, badge_height)

	## Width of the legend at full size, for callers that size the control.
	func preferred_width() -> float:
		return _natural_width()

	func _draw() -> void:
		draw_count += 1
		var rect := content_rect()
		if not rect.has_area():
			return
		draw_set_transform(rect.position, 0.0, Vector2.ONE * (rect.size.y / badge_height))
		var pixels := _label_pixels()
		var baseline := roundf(badge_height * 0.5 + pixels * 0.36)
		for item: Dictionary in _items():
			# Twice the layout size covers the 1080p and 1440p canvas stretch.
			var texture: Texture2D = _renderer.glyph_texture(family, item.action,
					roundi(badge_height * 2.0), swap_confirm_back)
			draw_texture_rect(texture, item.badge, false)
			if not item.label.is_empty():
				draw_string(_font, Vector2(roundf(item.text_x), baseline), item.label,
						HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, ink)
