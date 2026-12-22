class_name InputIntent
extends RefCounted
## Standardized per-tick player input intent consumed by RagdollFighter.
## Coordinate convention matches the 2.5D combat plane: +X = right, +Y = up.

var move: Vector2 = Vector2.ZERO
var right_stick: Vector2 = Vector2.ZERO

var jump_pressed: bool = false
var jump_held: bool = false

var punch_pressed: bool = false
var punch_held: bool = false

var kick_pressed: bool = false
var kick_held: bool = false

var block_held: bool = false

var grab_pressed: bool = false
var grab_held: bool = false

var chi_mod_pressed: bool = false
var chi_mod_held: bool = false
var chi_mod_released: bool = false

var meditate_held: bool = false
var free_pose_held: bool = false

var air_tilt: float = 0.0
var shake_intensity: float = 0.0
var jolt_dir: Vector2 = Vector2.ZERO

var pause_pressed: bool = false


func reset_edge_flags() -> void:
	jump_pressed = false
	punch_pressed = false
	kick_pressed = false
	grab_pressed = false
	chi_mod_pressed = false
	chi_mod_released = false
	jolt_dir = Vector2.ZERO
	pause_pressed = false


func clear() -> void:
	move = Vector2.ZERO
	right_stick = Vector2.ZERO
	jump_held = false
	punch_held = false
	kick_held = false
	block_held = false
	grab_held = false
	chi_mod_held = false
	meditate_held = false
	free_pose_held = false
	air_tilt = 0.0
	shake_intensity = 0.0
	reset_edge_flags()


func copy_from(other: InputIntent) -> void:
	if other == null:
		clear()
		return
	move = other.move
	right_stick = other.right_stick
	jump_pressed = other.jump_pressed
	jump_held = other.jump_held
	punch_pressed = other.punch_pressed
	punch_held = other.punch_held
	kick_pressed = other.kick_pressed
	kick_held = other.kick_held
	block_held = other.block_held
	grab_pressed = other.grab_pressed
	grab_held = other.grab_held
	chi_mod_pressed = other.chi_mod_pressed
	chi_mod_held = other.chi_mod_held
	chi_mod_released = other.chi_mod_released
	meditate_held = other.meditate_held
	free_pose_held = other.free_pose_held
	air_tilt = other.air_tilt
	shake_intensity = other.shake_intensity
	jolt_dir = other.jolt_dir
	pause_pressed = other.pause_pressed


func duplicate_intent() -> InputIntent:
	var copy := InputIntent.new()
	copy.copy_from(self)
	return copy
