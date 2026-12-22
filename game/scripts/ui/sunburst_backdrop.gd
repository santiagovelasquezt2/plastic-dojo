class_name SunburstBackdrop
extends Control

@export var inner_color: Color = Color(1.0, 0.87, 0.24, 1.0)
@export var outer_color: Color = Color(0.95, 0.56, 0.12, 1.0)
@export var ray_color: Color = Color(0.98, 0.72, 0.14, 0.42)
@export var ray_count: int = 24
@export var rotation_speed: float = 0.08
@export var center_ratio: Vector2 = Vector2(0.5, 0.44)

var _angle: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_angle = fmod(_angle + rotation_speed * delta, TAU)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return

	draw_rect(rect, outer_color, true)

	var center := Vector2(rect.size.x * center_ratio.x, rect.size.y * center_ratio.y)
	var max_radius := rect.size.length() * 0.95

	# Concentric warm radial rings for crisp scale-independent sunburst glow.
	var steps := 64
	for i in range(steps, 0, -1):
		var t := float(i) / float(steps)
		var col := inner_color.lerp(outer_color, t * t)
		draw_circle(center, max_radius * 0.65 * t, col)

	# Alternating radial rays.
	var step_angle := TAU / float(maxi(ray_count, 8))
	for i in range(ray_count):
		if i % 2 != 0:
			continue
		var a0 := _angle + float(i) * step_angle
		var a1 := a0 + step_angle * 0.52
		var pts := PackedVector2Array([
			center,
			center + Vector2(cos(a0), sin(a0)) * max_radius,
			center + Vector2(cos(a1), sin(a1)) * max_radius,
		])
		draw_colored_polygon(pts, ray_color)
