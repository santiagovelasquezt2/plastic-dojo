class_name ArenaCamera
extends Camera3D
## Glade [05]: 4.1 H separation, 14–16% horizontal margins, D = 5.24 H.
## Track all live fighters by default, or supply a subset via set_fighters.

const H := 1.70
@export var min_distance := 3.57 * H
@export var max_distance := 14.3 * H
@export_range(0.0, 0.4) var side_margin := 0.15
@export_range(0.0, 0.4) var vertical_margin := 0.16
@export var zoom_half_life := 19.0 / 60.0
@export var pan_half_life := 0.105
@export var shake_strength := 0.009 * H

var objectives: Array[Node3D] = []
var _fighters: Array = []
var _tracked: Array = []
var _initialized := false
var _center := Vector3.ZERO
var _shake := 0.0
var _age := 0.0


func _ready() -> void:
	keep_aspect = KEEP_HEIGHT
	fov = 35
	global_basis = Basis.IDENTITY
	process_physics_priority = 10


func set_fighters(fighters: Array) -> void:
	_fighters = fighters.duplicate()


## Start a round without interpolating across the arena from the last KO.
func reset_tracking(center: Vector3) -> void:
	_center = center
	_initialized = true
	_shake = 0.0
	global_position = center
	reset_physics_interpolation()


func shake(knockout := false) -> void:
	_age = 0
	_shake = shake_strength * (2.3 if knockout else 1.0)


func _physics_process(dt: float) -> void:
	var fighters := _fighters if not _fighters.is_empty() else get_tree().get_nodes_in_group(&"ragdoll_fighters")
	var low := Vector3.INF
	var high := -Vector3.INF
	for fighter in _tracked:
		if is_instance_valid(fighter) and not fighters.has(fighter):
			fighter.impact.disconnect(shake)
	_tracked.clear()
	for fighter in fighters:
		if not is_instance_valid(fighter) or not fighter.is_inside_tree():
			continue
		_tracked.append(fighter)
		if not fighter.impact.is_connected(shake):
			fighter.impact.connect(shake)
		if fighter.health > 0:
			low = low.min(fighter.pelvis.global_position)
			high = high.max(fighter.pelvis.global_position)
	if _tracked.is_empty():
		return
	for objective in objectives:
		if is_instance_valid(objective):
			low = low.min(objective.global_position)
			high = high.max(objective.global_position)
	if low.is_finite():
		var aspect := get_viewport().get_visible_rect().size.aspect()
		var span := high - low
		var width := span.x / (1.0 - 2.0 * side_margin)
		var height := (span.y + H * 1.45) / (1.0 - 2.0 * vertical_margin)
		var distance := maxf(height, width / aspect) / (2.0 * tan(deg_to_rad(fov / 2)))
		var goal := (low + high) * 0.5 + Vector3.UP * H * 0.23
		goal.z = clampf(distance, min_distance, max_distance)
		if not _initialized:
			_center = goal
			_initialized = true
		else:
			var zoom := lerpf(_center.z, goal.z, 1 - pow(0.5, dt / zoom_half_life))
			_center = _center.lerp(goal, 1 - pow(0.5, dt / pan_half_life))
			_center.z = zoom
	# Shake is deliberately small and independent of the tracked position.
	_age += dt
	var offset := Vector3(sin(_age * 109), cos(_age * 83), 0)
	global_position = _center + offset * _shake * exp(-19 * _age)
