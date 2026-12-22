class_name SunburstBackdrop
extends Control

## Warm vintage dojo-poster sunburst backdrop with layered vertex-colored rays,
## gentle breathing solar core, subtle seal rings, and warm corner vignette.

@export var inner_color: Color = Color(1.0, 0.91, 0.34, 1.0)
@export var outer_color: Color = Color(0.92, 0.44, 0.10, 1.0)
@export var ray_color: Color = Color(0.98, 0.74, 0.16, 0.46)
@export var secondary_ray_color: Color = Color(1.0, 0.94, 0.56, 0.22)
@export var vignette_color: Color = Color(0.36, 0.08, 0.04, 0.42)
@export var ray_count: int = 24
@export var rotation_speed: float = 0.08
@export var pulse_speed: float = 0.85
@export var pulse_amount: float = 0.04
@export var show_poster_rings: bool = true
@export var center_ratio: Vector2 = Vector2(0.5, 0.44)

var _angle: float = 0.0
var _pulse_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func get_angle() -> float:
	return _angle


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dt := maxf(0.0, delta)
	_angle = fmod(_angle + rotation_speed * dt, TAU)
	_pulse_time += dt * pulse_speed
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return

	draw_rect(rect, outer_color, true)

	var center := Vector2(rect.size.x * center_ratio.x, rect.size.y * center_ratio.y)
	var max_radius := rect.size.length() * 0.96
	var pulse := 1.0 + sin(_pulse_time) * pulse_amount

	# Concentric warm radial glow from golden solar heart to deep amber-vermilion edge.
	var steps := 56
	for i in range(steps, 0, -1):
		var t := float(i) / float(steps)
		var col := inner_color.lerp(outer_color, pow(t, 1.65))
		draw_circle(center, max_radius * 0.72 * pulse * t, col)

	# Alternating primary dojo-poster rays with warm radial color falloff.
	var safe_rays := maxi(ray_count, 8)
	var step_angle := TAU / float(safe_rays)
	var ray_inner := Color(
		minf(1.0, ray_color.r + 0.08),
		minf(1.0, ray_color.g + 0.16),
		minf(1.0, ray_color.b + 0.24),
		minf(1.0, ray_color.a + 0.14)
	)
	var ray_outer := Color(
		ray_color.r * 0.88,
		ray_color.g * 0.62,
		ray_color.b * 0.35,
		ray_color.a * 0.82
	)
	var ray_colors := PackedColorArray([ray_inner, ray_outer, ray_outer])

	var sub_inner := Color(secondary_ray_color.r, secondary_ray_color.g, secondary_ray_color.b, secondary_ray_color.a * 1.15)
	var sub_outer := Color(secondary_ray_color.r, secondary_ray_color.g * 0.85, secondary_ray_color.b * 0.55, 0.0)
	var sub_colors := PackedColorArray([sub_inner, sub_outer, sub_outer])

	for i in range(safe_rays):
		if i % 2 == 0:
			var a0 := _angle + float(i) * step_angle
			var a1 := a0 + step_angle * 0.54
			var pts := PackedVector2Array([
				center,
				center + Vector2(cos(a0), sin(a0)) * max_radius,
				center + Vector2(cos(a1), sin(a1)) * max_radius,
			])
			draw_polygon(pts, ray_colors)
		else:
			# Thin bright parchment-gold shimmer ray nestled between main beams.
			var b0 := _angle + (float(i) + 0.28) * step_angle
			var b1 := b0 + step_angle * 0.18
			var sub_pts := PackedVector2Array([
				center,
				center + Vector2(cos(b0), sin(b0)) * (max_radius * 0.82),
				center + Vector2(cos(b1), sin(b1)) * (max_radius * 0.82),
			])
			draw_polygon(sub_pts, sub_colors)

	# Luminous breathing solar heart for focal pop behind the wordmark.
	var core_radius := minf(rect.size.x, rect.size.y) * 0.34 * pulse
	draw_circle(center, core_radius, Color(1.0, 0.96, 0.68, 0.16))
	draw_circle(center, core_radius * 0.64, Color(1.0, 0.98, 0.82, 0.20))

	if show_poster_rings:
		var ring_col := Color(1.0, 0.94, 0.72, 0.16)
		var outer_ring := Color(0.58, 0.18, 0.06, 0.14)
		draw_arc(center, core_radius * 0.95, 0.0, TAU, 64, ring_col, 2.0, true)
		draw_arc(center, core_radius * 1.38, 0.0, TAU, 72, outer_ring, 2.5, true)

	# Subtle warm lacquer edge vignette to frame the dojo poster composition.
	_draw_vignette(rect)


func _draw_vignette(rect: Rect2) -> void:
	var w := rect.size.x
	var h := rect.size.y
	var edge_x := w * 0.16
	var edge_y := h * 0.18
	var clear := Color(vignette_color.r, vignette_color.g, vignette_color.b, 0.0)
	var edge := vignette_color

	# Top band
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, edge_y), Vector2(0, edge_y)]),
		PackedColorArray([edge, edge, clear, clear])
	)
	# Bottom band
	draw_polygon(
		PackedVector2Array([Vector2(0, h - edge_y), Vector2(w, h - edge_y), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([clear, clear, edge, edge])
	)
	# Left band
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(edge_x, 0), Vector2(edge_x, h), Vector2(0, h)]),
		PackedColorArray([edge, clear, clear, edge])
	)
	# Right band
	draw_polygon(
		PackedVector2Array([Vector2(w - edge_x, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - edge_x, h)]),
		PackedColorArray([clear, edge, edge, clear])
	)
