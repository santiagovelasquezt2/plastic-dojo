extends "res://scripts/modes/mode_base.gd"

# Deathmatch damage scoring: carry partial tens across hits and respawns.
var _remainder := PackedInt32Array()


func build() -> void:
	_remainder.resize(fighters.size())


func damage(attacker: int, amount: int) -> void:
	if damage_scoring:
		_remainder[attacker] += amount
		while _remainder[attacker] >= 10:
			_remainder[attacker] -= 10
			scores[attacker] += 1


func knockout(attacker: int, _victim: int) -> void:
	scores[attacker] += 3 if damage_scoring else 1


func self_knockout(victim: int) -> void:
	scores[victim] = maxi(0, scores[victim] - 1)
