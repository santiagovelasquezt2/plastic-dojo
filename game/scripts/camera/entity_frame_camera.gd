class_name EntityFrameCamera
extends Camera3D

@export var min_z: float = 9.6
@export var max_z: float = 22.0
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
	_lens.dof_blur_far_enabled = true
	_lens.dof_blur_near_enabled = true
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
	var desired_pos := _compute_desired_camera_position()
	var desired_focus := _compute_desired_focus()

	var lerp_weight := 1.0 - exp(-smooth_speed * delta)
	position = position.lerp(desired_pos, lerp_weight)
	_current_focus = _current_focus.lerp(desired_focus, lerp_weight)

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


func _compute_desired_focus() -> Vector3:
	var pts := _get_active_points()
	if pts.is_empty():
		return Vector3(0.5, 2.2, 0.0)

	if _spotlight_target != null and is_instance_valid(_spotlight_target):
		var p := pts[0]
		return Vector3(clampf(p.x, min_x, max_x), clampf(p.y + 0.35, min_y, max_y), 0.0)

	var min_px: float = pts[0].x
	var max_px: float = pts[0].x
	var min_py: float = pts[0].y
	var max_py: float = pts[0].y
	for p in pts:
		min_px = minf(min_px, p.x)
		max_px = maxf(max_px, p.x)
		min_py = minf(min_py, p.y)
		max_py = maxf(max_py, p.y)

	var cx := clampf((min_px + max_px) * 0.5, min_x, max_x)
	var cy := clampf((min_py + max_py) * 0.5 + vertical_offset, min_y, max_y)
	return Vector3(cx, cy, 0.0)


func _compute_desired_camera_position() -> Vector3:
	var pts := _get_active_points()
	var focus := _compute_desired_focus()
	if pts.is_empty():
		return Vector3(0.5, 2.8, 15.5)

	if _spotlight_target != null and is_instance_valid(_spotlight_target):
		return Vector3(focus.x, focus.y + 0.45, min_z * 0.85)

	var min_px: float = pts[0].x
	var max_px: float = pts[0].x
	var min_py: float = pts[0].y
	var max_py: float = pts[0].y
	for p in pts:
		min_px = minf(min_px, p.x)
		max_px = maxf(max_px, p.x)
		min_py = minf(min_py, p.y)
		max_py = maxf(max_py, p.y)

	# Allow extra width when tracking stops at a side of the courtyard.
	var span_x := 2.0 * maxf(focus.x - min_px, max_px - focus.x)
	var span_y: float = max_py - min_py
	var desired_z: float = maxf(min_z, maxf(span_x * 0.94 + 5.4, span_y * 1.9 + 7.6))
	desired_z = clampf(desired_z, min_z, max_z)

	return Vector3(focus.x, focus.y + 0.55, desired_z)
