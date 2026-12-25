extends Control
## console save / highscore progress modal with a procedural yin-yang spinner.
## Geometry is measured in research/spec/ui_hud.md (cO.500, cO.576, n7.50) in
## 1280 x 720 space. Timing, spin speed and the reset wording are estimates.
##
## Usage: add it above the screen, call open(mode), do the work, call finish().
## `completed` follows after the minimum hold and the retract animation.
## RESET_CONFIRM asks first: on `reset_confirmed`, wipe the data, then finish().

signal completed(mode: Mode)
signal reset_confirmed
signal cancelled

enum Mode { SAVING, CREATING, HIGHSCORE, RESET_CONFIRM }
enum Phase { CLOSED, ENTER, SHOWN, LEAVE }

const TV := preload("res://scripts/ui/tv_layout.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Router := preload("res://scripts/input/pad_router.gd")

const HEADINGS := ["Saving Game", "Creating Save Game", "Registering Highscore", "Resetting Save Data"]
const RESET_QUESTION := "Reset to Defaults"
const HDD_NOTICE := "Do not turn off the system while the HDD access indicator is flashing."
const HDD_LINES := ["Do not turn off the system while the", "HDD access indicator is flashing."]
const AUTOSAVE_LINE := "This game saves data automatically."
const RESET_LINE := "Return all saved settings to their defaults?"
const CHOICES := ["Yes", "No"]

const ENTER_TIME := 0.18
const LEAVE_TIME := 0.15
## Time at rest on screen, even if the write took one frame.
const MIN_HOLD := 2.0
const SPIN_SPEED := TAU # One turn per second, clockwise.
## A blocking write must not spend the whole animation in one long frame.
const MAX_STEP := 0.1

const BASE := Vector2(1280, 720)
const PANEL := Rect2(228, 196, 824, 330)
const PANEL_SPINNER := Vector2(921.5, 468)
const BOOT_SPINNER := Vector2(1151.5, 662.5)
const SPINNER_RADIUS := 19.5

const RIM := Color("fff999")
const SEAM := Color("f07400")
const FACE_TOP := Color("fffc03")
const FACE_MIDDLE := Color("ffe100")
const FACE_BOTTOM := Color("ffc20e")
const BURGUNDY := Color("700015")
const HEADING_EDGE := Color("fff4fe")
const HEADING_SHADOW := Color("140300")
const INK := Color("130100")
const ORANGE := Color("ff931c")
const YIN := Color("17151a")
const YANG := Color("f7f5ef")

var mode := Mode.SAVING
var phase := Phase.CLOSED
var angle := 0.0
var cursor := 1
## True only while RESET_CONFIRM waits for Yes or No.
var asking := false
var face := FontVariation.new()
var _time := 0.0
var _done := false
@onready var pads: Router = get_node("/root/Pads")


func _init() -> void:
	face.base_font = ThemeDB.fallback_font
	face.variation_embolden = .85
	face.spacing_glyph = 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Only the outermost 2D control takes the safe-area scale.
	if not get_parent() is Control:
		TV.fit(self)
	pads.prompts_changed.connect(queue_redraw)
	visible = phase != Phase.CLOSED
	set_process(visible)


## Returns false while an earlier dialog is still up, so no `completed` is lost.
func open(next: Mode) -> bool:
	if phase != Phase.CLOSED:
		return false
	mode = next
	phase = Phase.ENTER
	asking = next == Mode.RESET_CONFIRM
	cursor = 1 # "No", so a held or repeated confirm cannot wipe data.
	angle = 0.0
	_time = 0.0
	_done = false
	show()
	set_process(true)
	queue_redraw()
	return true


## The caller's write has ended. The dialog stays for the rest of its hold.
func finish() -> void:
	if phase != Phase.CLOSED and not asking:
		_done = true


func is_open() -> bool:
	return phase != Phase.CLOSED


func heading() -> String:
	return RESET_QUESTION if asking else String(HEADINGS[mode])


## 0 is off screen, 1 is at rest.
func reveal() -> float:
	match phase:
		Phase.ENTER:
			return 1.0 - pow(1.0 - clampf(_time / ENTER_TIME, 0, 1), 3)
		Phase.SHOWN:
			return 1.0
		Phase.LEAVE:
			return 1.0 - pow(clampf(_time / LEAVE_TIME, 0, 1), 3)
	return 0.0


## The panel drops from above the screen. The boot screen only fades.
func slide_offset() -> float:
	if mode == Mode.CREATING:
		return 0.0
	return -(PANEL.end.y + 40.0) * (1.0 - reveal())


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if phase == Phase.CLOSED:
		return
	delta = minf(delta, MAX_STEP)
	angle = fposmod(angle + SPIN_SPEED * delta, TAU)
	_time += delta
	# The small bias stops float error from adding a frame at either rate.
	if phase == Phase.ENTER and _time >= ENTER_TIME - 1e-6:
		phase = Phase.SHOWN
		_time = maxf(_time - ENTER_TIME, 0)
	if phase == Phase.SHOWN and _done and _time >= MIN_HOLD - 1e-6:
		phase = Phase.LEAVE
		_time = 0.0
	elif phase == Phase.LEAVE and _time >= LEAVE_TIME - 1e-6:
		var was_cancelled := asking
		_close()
		if was_cancelled:
			cancelled.emit()
		else:
			completed.emit(mode)
		return
	queue_redraw()


func _close() -> void:
	phase = Phase.CLOSED
	hide()
	set_process(false)


func _input(event: InputEvent) -> void:
	if phase == Phase.CLOSED:
		return
	# Releases pass through, so no menu or fighter keeps a stuck hold.
	if not (event is InputEventKey or event is InputEventJoypadButton
			or event is InputEventJoypadMotion):
		return
	if not event is InputEventJoypadMotion and not event.is_pressed():
		return
	get_viewport().set_input_as_handled()
	if not asking or phase == Phase.LEAVE or event.is_echo():
		return
	var action := pads.ui_action(event)
	if action in [&"ui_up", &"ui_down"]:
		cursor = 1 - cursor
		VoiceBank.cue(&"menu.cursor")
		queue_redraw()
	elif phase != Phase.SHOWN:
		return # No answer until the question has landed.
	elif action == &"ui_accept" and cursor == 0:
		asking = false
		_time = 0.0
		VoiceBank.cue(&"menu.accept")
		queue_redraw()
		reset_confirmed.emit()
	elif action in [&"ui_accept", &"ui_cancel"]:
		VoiceBank.cue(&"menu.back")
		phase = Phase.LEAVE
		_time = 0.0


func _draw() -> void:
	if phase == Phase.CLOSED:
		return
	var shown := reveal()
	draw_set_transform(Vector2.ZERO, 0, size / BASE)
	if mode == Mode.CREATING:
		_draw_boot(shown)
		return
	draw_rect(TV.BLEED, Color(.06, .02, 0, .5 * shown))
	var drop := Vector2(0, slide_offset())
	_draw_panel(Rect2(PANEL.position + drop, PANEL.size))
	# Aspect .6 gives "Saving Game" the measured 183 px (cO.576).
	_label(heading(), Vector2(640, 262 if asking else 274) + drop, 46, BURGUNDY, HEADING_EDGE,
			640, .6, HEADING_SHADOW)
	if asking:
		_label(RESET_LINE, Vector2(640, 326) + drop, 26, INK)
		for i in CHOICES.size():
			_label(CHOICES[i], Vector2(640, 372 + i * 46) + drop, 36 if i == cursor else 32,
					ORANGE if i == cursor else Color.WHITE, INK)
		draw_set_transform(Vector2.ZERO, 0, size / BASE)
		Prompts.draw(self, pads, &"rules", Vector2(640, 484) + drop, TV.PROMPT, 600)
		return
	for i in HDD_LINES.size():
		_label(HDD_LINES[i], Vector2(640, 355 + i * 36) + drop, 28, INK)
	_draw_yin_yang(PANEL_SPINNER + drop, SPINNER_RADIUS)


## First boot: white on black, spinner at the lower right (n7.50).
func _draw_boot(alpha: float) -> void:
	draw_rect(TV.BLEED, Color(0, 0, 0, alpha))
	var white := Color(1, 1, 1, alpha)
	_label(heading(), Vector2(640, 181), 52, white, Color.TRANSPARENT, 700, .75)
	_label(AUTOSAVE_LINE, Vector2(640, 322), 28, white)
	for i in HDD_LINES.size():
		_label(HDD_LINES[i], Vector2(640, 380 + i * 36), 28, white)
	_draw_yin_yang(BOOT_SPINNER, SPINNER_RADIUS, alpha)


func _label(text: String, center: Vector2, height: int, ink: Color, edge := Color.TRANSPARENT,
		max_width := 720.0, aspect := .8, shadow := Color.TRANSPARENT) -> void:
	var width := face.get_string_size(text, 0, -1, height).x
	var scale_x := minf(aspect, max_width / maxf(width, 1))
	draw_set_transform(center * size / BASE, 0, size / BASE * Vector2(scale_x, 1))
	var at := Vector2(-width / 2, height * .34)
	if shadow.a > 0:
		draw_string_outline(face, at + Vector2(3, 4), text, 0, -1, height, 10, shadow)
	if edge.a > 0:
		draw_string_outline(face, at, text, 0, -1, height, 10, edge)
	draw_string(face, at, text, 0, -1, height, ink)
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _box(rect: Rect2, fill: Color, radius: int, shadow := 0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.corner_detail = 12
	box.shadow_size = shadow
	box.shadow_offset = Vector2(0, shadow * .5)
	box.shadow_color = Color(0, 0, 0, .45)
	draw_style_box(box, rect)


## Molded yellow plastic: cream rim, orange seam, glossy upper shoulder.
func _draw_panel(rect: Rect2) -> void:
	_box(rect, Color("c9bd72"), 30, 14)
	_box(rect.grow(-2), RIM, 28)
	_box(rect.grow(-9), SEAM, 22)
	var inner := rect.grow(-11)
	var radius := 20.0
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	# Rows down the left side and back up the right give a vertical gradient.
	var heights := PackedFloat32Array()
	for i in 9:
		heights.append(radius * (1.0 - cos(i / 8.0 * PI / 2.0)))
	heights.append(inner.size.y * .5)
	for i in range(8, -1, -1):
		heights.append(inner.size.y - radius * (1.0 - cos(i / 8.0 * PI / 2.0)))
	for side in [0, 1]:
		for i in heights.size():
			var y: float = heights[i if side == 0 else heights.size() - 1 - i]
			var edge := minf(y, inner.size.y - y)
			var inset := 0.0
			if edge < radius:
				inset = radius - sqrt(maxf(radius * radius - pow(radius - edge, 2), 0))
			var t := y / inner.size.y
			points.append(inner.position + Vector2(inset if side == 0 else inner.size.x - inset, y))
			colors.append(FACE_TOP.lerp(FACE_MIDDLE, t * 2) if t < .5
					else FACE_MIDDLE.lerp(FACE_BOTTOM, t * 2 - 1))
	draw_polygon(points, colors)
	_box(Rect2(inner.position + Vector2(20, 6), Vector2(inner.size.x - 40, 14)),
			Color(1, 1, 1, .34), 7)


## Outline of the dark half at angle 0: the right side plus the lower lobe.
static func yin_outline(radius: float, steps := 24) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps * 2: # Outer edge, top to bottom by the right.
		points.append(Vector2.from_angle(-PI / 2 + PI * i / (steps * 2)) * radius)
	for i in steps: # Lower lobe bulges left, back to the centre.
		points.append(Vector2(0, radius / 2) + Vector2.from_angle(PI / 2 + PI * i / steps) * radius / 2)
	for i in steps: # Upper lobe bulges right, up to the top.
		points.append(Vector2(0, -radius / 2) + Vector2.from_angle(PI / 2 - PI * i / steps) * radius / 2)
	return points


func _draw_yin_yang(center: Vector2, radius: float, alpha := 1.0) -> void:
	var dark := Color(YIN, alpha)
	var light := Color(YANG, alpha)
	draw_circle(center + Vector2(1, 3), radius + 1.5, Color(0, 0, 0, .3 * alpha), true, -1, true)
	if mode == Mode.CREATING: # Keeps the dark half legible on black.
		draw_circle(center, radius + 1.8, Color(.55, .54, .57, alpha), true, -1, true)
	draw_circle(center, radius, light, true, -1, true)
	var scale := size / BASE
	draw_set_transform(center * scale, 0, scale)
	# The transform stays axis aligned, so rotate the points themselves.
	var turn := Transform2D(angle, Vector2.ZERO)
	var half := turn * yin_outline(radius)
	draw_colored_polygon(half, dark)
	half.append(half[0])
	draw_polyline(half, dark, .8, true)
	draw_circle(turn * Vector2(0, radius / 2), radius * .15, light, true, -1, true)
	draw_circle(turn * Vector2(0, -radius / 2), radius * .15, dark, true, -1, true)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 48, dark, 1.6, true)
	# The gloss stays with the light while the toy turns under it.
	draw_arc(Vector2.ZERO, radius * .74, PI * 1.12, PI * 1.45, 12,
			Color(1, 1, 1, .55 * alpha), radius * .13, true)
	draw_set_transform(Vector2.ZERO, 0, scale)
