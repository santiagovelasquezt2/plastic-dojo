extends Node
## Rules of one scored challenge. The controller (solo_challenges.gd) owns the
## clock, score, medals, saving and results. A drill only spawns, watches the
## fighters and calls solo._award(). It runs after the fighters each tick.

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H

var solo: Node3D
var arena: Node3D
var player: Fighter:
	get: return arena.player


## Called once, after arena.setup(). Spawn opponents, props and targets here.
func begin() -> void:
	pass


## One fixed step while the run is live. Must behave the same at 60 and 120 Hz.
func tick(_dt: float) -> void:
	pass


## Return true to consume a command that would otherwise reach the fighter.
func control(_move: StringName, _pressed: bool) -> bool:
	return false


## The player has 0 HP. Return true if the run goes on (the drill respawns them).
func player_defeated() -> bool:
	return false


## A fighter left the playable volume. Seat 0 is the player. Returning false
## ends the run for the player and is ignored for opponents.
func fell_out(_seat: int) -> bool:
	return false


## Put the multiplier where the hit landed, as reference does (W 1:56, J 1:47).
func badge(at: Vector3) -> void:
	arena.hud.combo_anchor = arena.camera.unproject_position(at)
	arena.hud.combo_age = 0.0


## Rows for the results screen and the menu inset, label -> value.
func statistics() -> Dictionary:
	return {}
