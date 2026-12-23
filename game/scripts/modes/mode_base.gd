extends Node3D
## Two local opponents. Indices are zero-based internally. The round result
## uses HUD player numbers, with 0 for a tie and -1 while still playing.

signal round_ended(winner: int)

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H
var fighters: Array[Fighter]
var stage: Node3D
var scores := PackedInt32Array([0, 0])
var remaining := 0.0
var limit := 0
var winner := -1
var focus: Array[Node3D] = []
var damage_scoring := false
var _previous_health := [100, 100]


func setup(level: Node3D, players: Array[Fighter], seconds: int, score_limit: int) -> void:
	stage = level
	fighters = players
	remaining = seconds
	limit = score_limit
	build()
	respawn()


func build() -> void:
	pass


func respawn() -> void:
	for i in fighters.size():
		_previous_health[i] = fighters[i].health


func handle_input(_i: int, _move: StringName, _aim: Vector2) -> bool:
	return false


func play(_dt: float) -> void:
	pass


func damage(_attacker: int, _amount: int) -> void:
	pass


func knockout(_attacker: int) -> void:
	pass


## Called after both ragdolls. Resolve the whole tick before checking the
## limit so simultaneous KOs cannot be decided by player order.
func tick(dt: float, resetting: bool) -> bool:
	if winner >= 0:
		return false
	var ko := false
	if not resetting:
		play(minf(dt, remaining))
		for i in fighters.size():
			var hp := fighters[i].health
			if hp < _previous_health[i]:
				damage(1 - i, _previous_health[i] - hp)
			if hp == 0 and _previous_health[i] > 0:
				knockout(1 - i)
				ko = true
			elif hp > 0 and fighters[i].pelvis.global_position.y < -2 * H:
				# Falling off the dock costs a life. Do not turn the remaining
				# health into damage points or award an unassisted fall.
				if fighters[i].knocked_down:
					knockout(1 - i)
				fighters[i].health = 0
				ko = true
			_previous_health[i] = fighters[i].health
	remaining = maxf(0, remaining - dt)
	if remaining < 0.000001:
		remaining = 0
	if remaining == 0 or (limit > 0 and maxi(scores[0], scores[1]) >= limit):
		winner = 0 if scores[0] == scores[1] else (1 if scores[0] > scores[1] else 2)
		round_ended.emit(winner)
	return ko
