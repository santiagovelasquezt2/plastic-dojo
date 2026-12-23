class_name ArenaCamera
extends Camera3D
## Shared side-on camera. All tracking is in metres on the Z = 0 play plane.
## See research/motion/camera_tracking_smoothing for the zero-lead fit.

const H := 1.70
# (1 + t) exp(-t) = 0.5 at this many spring time constants.
const HALF_STEP := 1.67834699
const PAN_OMEGA := 10.795
const LIFT_OMEGA := 10.6964
const OUT_OMEGA := 8.4
const IN_OMEGA := 10.0
const PAN_WEIGHT := 0.477
const LIFT_WEIGHT := 0.41013
const PAN_SLOP := 0.012
const LIFT_SLOP := 0.003

@export var min_distance := 3.57 * H
@export var max_distance := 14.3 * H
@export_range(0.0, 0.4) var side_margin := 0.15
@export_range(0.0, 0.4) var vertical_margin := 0.16
@export var zoom_half_life := HALF_STEP / OUT_OMEGA
@export var pan_half_life := HALF_STEP / PAN_OMEGA
@export var shake_strength := 0.009 * H

var objectives: Array[Node3D] = []
var hold_opening := false
var _fighters: Array = []
var _ground_heights := {}
var _initialized := false
var _center := Vector3.ZERO
var _velocity := Vector3.ZERO
var _focus := Vector2.INF
var _headroom := 0.23 * H
var _takeoff_distance := 0.0
var _shake := 0.0
var _age := 0.0


func _ready() -> void:
	keep_aspect = KEEP_HEIGHT
	fov = 35
	global_basis = Basis.IDENTITY
	process_physics_priority = 10


func set_fighters(fighters: Array) -> void:
	_fighters = fighters.duplicate()


## Clear all history on a round cut. Preserve authored lens offsets.
func reset_tracking(center: Vector3) -> void:
	hold_opening = false
	_center = center
	_velocity = Vector3.ZERO
	_focus = Vector2.INF
	_takeoff_distance = 0.0
	_initialized = true
	_shake = 0.0
	_age = 0.0
	for fighter in _ground_heights:
		if is_instance_valid(fighter):
			fighter.impact.disconnect(shake)
	_ground_heights.clear()
	global_position = center
	reset_physics_interpolation()


func shake(knockout := false) -> void:
	_age = 0.0
	_shake = shake_strength * (2.3 if knockout else 1.0)


func _physics_process(dt: float) -> void:
	var fighters := _fighters if not _fighters.is_empty() else get_tree().get_nodes_in_group(&"ragdoll_fighters")
	for fighter in _ground_heights.keys():
		if not is_instance_valid(fighter):
			_ground_heights.erase(fighter)
		elif not fighter.is_inside_tree() or not fighters.has(fighter):
			fighter.impact.disconnect(shake)
			_ground_heights.erase(fighter)

	var low := Vector3.INF
	var high := -Vector3.INF
	var rise := 0.0
	var live := 0
	for fighter in fighters:
		if not is_instance_valid(fighter) or not fighter.is_inside_tree():
			continue
		var belt: Vector3 = fighter.pelvis.global_position
		if not _ground_heights.has(fighter):
			fighter.impact.connect(shake)
			_ground_heights[fighter] = belt.y
		if fighter.health <= 0:
			continue
		live += 1
		if &"grounded" in fighter and fighter.grounded:
			_ground_heights[fighter] = belt.y
		rise = maxf(rise, belt.y - _ground_heights[fighter])
		low = low.min(belt)
		high = high.max(belt)

	if live > 0:
		for objective in objectives:
			if is_instance_valid(objective) and objective.is_inside_tree():
				low = low.min(objective.global_position)
				high = high.max(objective.global_position)
		_track(low, high, rise, live > 1, dt)
	if _initialized:
		# Impacts never feed back into the spring or its takeoff reference.
		_age += dt
		var offset := Vector3(sin(_age * 109), cos(_age * 83), 0)
		global_position = _center + offset * _shake * exp(-19 * _age)


func _track(low: Vector3, high: Vector3, rise: float, group: bool, dt: float) -> void:
	if not group:
		rise = 0.0
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * 0.5))
	var span := high - low
	# A little extra side room on slopes, then let vertical coverage dominate.
	var width := (span.x + minf(span.y * span.y / (0.7 * H), 0.2 * H)) / (1.0 - 2.0 * side_margin)
	var height := (span.y + 1.45 * H) / (1.0 - 2.0 * vertical_margin)
	var distance := maxf(width / aspect, height) / aperture
	# Open from the last grounded composition. During a jump from below a
	# platform the vertical span initially shrinks even as the belt climbs.
	if rise <= 0.0:
		_takeoff_distance = clampf(minf(distance, _center.z), min_distance, max_distance)
	else:
		distance = maxf(distance, _takeoff_distance + 1.4 * rise)
	distance = clampf(distance, min_distance, max_distance)

	var mid := (low + high) * 0.5
	if not _focus.is_finite() and _initialized:
		# Retain the opening's eye line within the range of a standing guard.
		var opening := smoothstep(0.04 * H, 0.23 * H, _center.y - mid.y)
		_headroom = lerpf(0.02 * H, 0.23 * H, opening)
	var aim := Vector2(
			_pan_goal(mid.x, span.x, distance * aperture * aspect * 0.5, group),
			mid.y + _headroom - (0.5 - LIFT_WEIGHT) * rise)

	# Keep tiny reversals inside a moving dead zone, independent of spring lag.
	if not _focus.is_finite():
		_focus = aim
	else:
		_focus.x = clampf(_focus.x, aim.x - PAN_SLOP, aim.x + PAN_SLOP)
		_focus.y = clampf(_focus.y, aim.y - LIFT_SLOP, aim.y + LIFT_SLOP)
	if not _initialized:
		_center = Vector3(aim.x, aim.y, distance)
		_takeoff_distance = distance
		_initialized = true
		return
	# Keep tracking the belts during the ready pose so the springs can
	# start from the authored shot with current targets and zero velocity.
	if hold_opening and group and objectives.is_empty():
		return

	var pan_speed := HALF_STEP / maxf(pan_half_life, 0.0001)
	var zoom_speed := HALF_STEP / maxf(zoom_half_life, 0.0001)
	if distance < _center.z:
		zoom_speed *= IN_OMEGA / OUT_OMEGA
	_spring(Vector3.AXIS_X, _focus.x, pan_speed, dt)
	_spring(Vector3.AXIS_Y, _focus.y, pan_speed * LIFT_OMEGA / PAN_OMEGA, dt)
	_spring(Vector3.AXIS_Z, distance, zoom_speed, dt)
	if _center.z < min_distance or _center.z > max_distance:
		_center.z = clampf(_center.z, min_distance, max_distance)
		_velocity.z = 0.0


func _pan_goal(mid: float, span: float, half_view: float, group: bool) -> float:
	var stage := get_parent() as Node3D
	if not stage or &"kill_x" not in stage:
		return mid
	# Anchor the remaining 4.6% to the stage for groups. Keep authored
	# optical offsets inside the clamp without cancelling them at spawn.
	var origin := stage.global_position.x
	var pan := (mid - origin) * (2.0 * PAN_WEIGHT if group else 1.0) + h_offset
	# The study observes a hold and slight drift, but no world boundary.
	# Use the stage's safety extent as a proxy. Ease the cap by up to 3%
	# of the half-view as the outer belt approaches the last 7%.
	var edge: float = stage.kill_x
	var outer := absf(mid - origin) + 0.5 * span
	var relief := clampf(outer - edge + 0.07 * half_view, 0.0, 0.07 * half_view)
	var limit := maxf(0.0, edge - 0.74 * half_view + 0.375 * relief)
	return origin + clampf(pan, -limit, limit) - h_offset


## Exact critically damped response to a goal held for dt seconds.
func _spring(axis: int, goal: float, omega: float, dt: float) -> void:
	var d := _center[axis] - goal
	var u := (_velocity[axis] + omega * d) * dt
	var decay := exp(-omega * dt)
	_center[axis] = goal + (d + u) * decay
	_velocity[axis] = (_velocity[axis] - omega * u) * decay
