class_name EntityFrameCamera
extends Camera3D

@export var min_z: float = 9.6
@export var max_z: float = 24.0
@export var min_x: float = -4.5
@export var max_x: float = 5.0
@export var min_y: float = 1.6
@export var max_y: float = 5.8
@export var smooth_speed: float = 5.5
@export var vertical_offset: float = 0.85

var _targets: Array[Node] = []
var _shake_strength: float = 0.0
var _shake_decay: float = 7.5
var _spotlight_target: Node = null
var _rng := RandomNumberGenerator.new()
var _lens := CameraAttributesPractical.new()
var _current_focus := Vector3(0.5, 2.2, 0.0)


func _ready() -> void:
	_rng.randomize()
	fov = 38.0
	position = Vector3(0.5, 2.6, 15.5)
	look_at(Vector3(0.5, 2.0, 0.0), Vector3.UP)
	_lens.dof_blur_far_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_lens.dof_blur_near_enabled = _lens.dof_blur_far_enabled
	_lens.dof_blur_amount = 0.105
	_lens.dof_blur_far_transition = 6.0
	_lens.dof_blur_near_transition = 2.2
	attributes = _lens
	_focus_on_deck()


func _focus_on_deck() -> void:
	# Keep the full depth of the fighters sharp throughout zoom and camera shake.
	var depth := (position - _current_focus).dot(basis.z)
	_lens.dof_blur_far_distance = depth + 1.2
	_lens.dof_blur_near_distance = depth - 1.8


func set_targets(targets: Array) -> void:
	_targets.clear()
	for t in targets:
		if t != null and is_instance_valid(t):
			_targets.append(t)


func add_shake(amount: float) -> void:
	_shake_strength = minf(_shake_strength + amount, 0.85)


func set_spotlight_target(target: Node) -> void:
	_spotlight_target = target


func clear_spotlight() -> void:
	_spotlight_target = null


func _process(delta: float) -> void:
	var points := _get_active_points()
	var weight := 1.0 - exp(-smooth_speed * delta)
	var focus := Vector3(0.5, 2.2, 0)
	var distance := 15.5
	if not points.is_empty():
		var low := points[0]
		var high := low
		for point in points:
			low = low.min(point)
			high = high.max(point)
		focus = (low + high) * 0.5
		focus.x = clampf(focus.x, min_x, max_x)
		focus.y = clampf(focus.y + vertical_offset, min_y, max_y)
		focus.z = 0
		# Reserve the top 22% for scores and numbered tags, bottom 12% for controls.
		# Expand immediately at the boundary. Ease back in after the launch.
		var tangent := tan(deg_to_rad(fov * 0.5))
		var view := get_viewport().get_visible_rect().size
		var horizontal := tangent * view.x / view.y * 0.86
		var padding := 0.25 + _shake_strength * 0.5
		var top := high.y + 0.85 + padding
		var bottom := low.y - 1.15 - padding
		var required := maxf((high.x - low.x + 2.0) / (2.0 * horizontal),
				(top - bottom) / (1.32 * tangent))
		var ideal := maxf(maxf(high.x - focus.x, focus.x - low.x) * 1.88 + 5.4,
				(high.y - low.y) * 1.9 + 7.6)
		# A live ring-out opposite a high jump can exceed the usual zoom limit.
		# Allow the same safety range as the cliff and ease back after the KO.
		var limit := maxf(max_z, lerpf(position.z, max_z, weight))
		var desired := minf(lerpf(position.z, ideal, weight), limit)
		distance = clampf(maxf(required, desired), min_z, maxf(max_z, 36.0))
		focus = _current_focus.lerp(focus, weight)
		var half_width := distance * horizontal - 1.0
		focus.x = clampf(focus.x, high.x - half_width, low.x + half_width)
		var lower := top - distance * tangent * 0.56
		var upper := bottom + distance * tangent * 0.76
		# At maximum zoom a falling fighter can lose foot room. Keep the
		# highest live head below the panels until the ring-out resolves.
		focus.y = clampf(focus.y, lower, maxf(lower, upper))
		if is_instance_valid(_spotlight_target):
			focus = _current_focus.lerp(points[0] + Vector3.UP * 0.35, weight)
			distance = lerpf(position.z, min_z * 0.85, weight)
	else:
		focus = _current_focus.lerp(focus, weight)
		distance = lerpf(position.z, distance, weight)
	_current_focus = focus
	position = focus + Vector3(0, 0.55, distance)

	var shake_offset := Vector3.ZERO
	if _shake_strength > 0.001:
		shake_offset = Vector3(
			_rng.randf_range(-1.0, 1.0) * _shake_strength,
			_rng.randf_range(-1.0, 1.0) * _shake_strength,
			0.0
		)
		_shake_strength = maxf(0.0, _shake_strength - _shake_decay * delta)

	look_at(_current_focus + shake_offset * 0.5, Vector3.UP)
	_focus_on_deck()


func _get_active_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _spotlight_target != null and is_instance_valid(_spotlight_target):
		var sp := _extract_focus(_spotlight_target)
		pts.append(sp)
		return pts

	for target in _targets:
		if not is_instance_valid(target):
			continue
		var alive: bool = true
		if "is_alive" in target:
			alive = bool(target.get("is_alive"))
		if not alive:
			continue
		pts.append(_extract_focus(target))
	return pts


func _extract_focus(node: Node) -> Vector3:
	if node.has_method("get_focus_position"):
		return node.call("get_focus_position")
	if node is Node3D:
		return (node as Node3D).global_position
	return Vector3(0.5, 2.0, 0.0)
