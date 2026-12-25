extends RefCounted
## Only transform the outermost 2D control. Children (including the editor's
## thumbnail viewport, dialogs and pause panel) inherit the same safe frame.
## Godot's canvas_items/keep stretch letterboxes this entire 16:9 canvas.
const BASE := Vector2(1280, 720)
# Decorative backgrounds cover the display even at the maximum margin.
const BLEED := Rect2(-160, -90, 1600, 900)
const MARGINS := [0.0, .025, .05, .075, .1]
const LABELS := ["0%", "2.5%", "5%", "7.5%", "10%"]
# At the tightest fit 1 design pixel = 1080/720 * .8 = 1.2 TV pixels.
const BODY := 24
const PROMPT := 41 # Glyphs.prompt_row uses .66 of the icon height.
const PROMPT_TEXT := roundi(PROMPT * .66)
const Glyphs := preload("res://scripts/input/pad_glyphs.gd")


static func fit(control: Control) -> void:
	var pads := control.get_node("/root/Pads")
	control.pivot_offset_ratio = Vector2(.5, .5)
	control.scale = factor(pads.overscan)
	pads.safe_area_changed.connect(control.set_scale)


static func factor(step: int) -> Vector2:
	return Vector2.ONE * (1.0 - 2.0 * MARGINS[step])


static func projected(control: Control, screen: Vector2) -> Vector2:
	return unclamped(control, screen).clamp(Vector2(40, 60), Vector2(1240, 664))


static func unclamped(control: Control, screen: Vector2) -> Vector2:
	# Marker anchors still refer to the unmodified 3D camera projection.
	return control.get_transform().affine_inverse() * screen * BASE / control.size


static func prompt_rect(kind: StringName, items: Array, center: Vector2, width: float,
		height := float(PROMPT)) -> Rect2:
	var extent := Glyphs.prompt_row(null, kind, items, Vector2.ZERO, height).size
	extent.x = minf(width, extent.x)
	return Rect2((center - extent * .5).round(), extent)


static func prompt(canvas: Control, kind: StringName, items: Array, center: Vector2,
		width := 1160.0, height := float(PROMPT)) -> void:
	var rect := prompt_rect(kind, items, center, width, height)
	var natural := Glyphs.prompt_row(null, kind, items, Vector2.ZERO, height).size.x
	if natural <= width:
		Glyphs.prompt_row(canvas, kind, items, rect.position, height)
	else:
		# Keep letter height even for the longest keyboard legends.
		canvas.draw_set_transform(rect.position * canvas.size / BASE, 0,
				canvas.size / BASE * Vector2(width / natural, 1))
		Glyphs.prompt_row(canvas, kind, items, Vector2.ZERO, height)
		canvas.draw_set_transform(Vector2.ZERO, 0, canvas.size / BASE)
