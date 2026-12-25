extends Node3D
## Seats are zero-based. Results use HUD numbers, 0 for a tie and -1 in play.
## In Teams, winner is the first winning seat and winners includes its partner.

signal round_ended(winner: int)

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H
var fighters: Array[Fighter]
var stage: Node3D
var scores := PackedInt32Array()
var ranks := PackedInt32Array()
var winners: Array[int] = []
var teams: Array[int] = []
# Keep seconds for HUD and callers that shorten a round. Counters advance
# in whole simulation ticks, including when the winner hold is fast-forwarded.
var _remaining_ticks := 0
var remaining: float:
	get: return float(_remaining_ticks) / Engine.physics_ticks_per_second
	set(value): _remaining_ticks = maxi(0, ceili(value * Engine.physics_ticks_per_second - 1e-8))
var limit := 0
var winner := -1
var focus: Array[Node3D] = []
var damage_scoring := false
## In a duel an unexplained loss belongs to the rival. Modes that pay only for a
## real hit clear this, so a fall on your own gives nobody points.
var duel_credit := true
var _resetting := false
var _previous_health := PackedInt32Array()
var _hit_damage := PackedInt32Array()
var _last_attacker := PackedInt32Array()
var _credit_left := PackedInt32Array()


## What the shared camera keeps in the shot besides the fighters.
func camera_targets() -> Array[Node3D]:
	return focus


func setup(level: Node3D, players: Array[Fighter], seconds: int, score_limit: int) -> void:
	stage = level
	fighters = players
	remaining = seconds
	limit = score_limit
	for values in [scores, ranks, _previous_health, _hit_damage, _last_attacker, _credit_left]:
		values.resize(fighters.size())
	build()
	respawn()


func build() -> void:
	pass


func respawn() -> void:
	_resetting = false
	for i in fighters.size():
		respawn_seat(i)


## One seat has a new fighter. Scores and the other seats do not change.
func respawn_seat(i: int) -> void:
	var fighter := fighters[i]
	_previous_health[i] = fighter.health
	_credit_left[i] = 0
	_hit_damage[i] = 0
	# Preserve legacy duel scoring, including direct (stage) damage.
	_last_attacker[i] = 1 - i if _assumes_rival() else -1
	if not _assumes_rival() and not fighter.damaged_by.is_connected(_hit):
		fighter.damaged_by.connect(_hit.bind(i))
	fighter.team = teams[i] if not teams.is_empty() else -1


func _assumes_rival() -> bool:
	return duel_credit and fighters.size() == 2


# Resolve each hit separately, including two attackers on the same tick.
# A wall impact or fall following a launch can still credit the attacker.
func _hit(source: Fighter, amount: int, victim: int) -> void:
	if _resetting or winner >= 0:
		return
	var attacker := fighters.find(source)
	if attacker >= 0 and attacker != victim:
		_last_attacker[victim] = attacker
		_credit_left[victim] = 2 * Engine.physics_ticks_per_second
		damage(attacker, amount)
	_hit_damage[victim] += amount


func handle_input(_i: int, _move: StringName, _aim: Vector2) -> bool:
	return false


func play(_dt: float) -> void:
	pass


func damage(_attacker: int, _amount: int) -> void:
	pass


func knockout(_attacker: int, _victim: int) -> void:
	pass


func self_knockout(_victim: int) -> void:
	pass


func score_for(seat: int) -> int:
	if teams.is_empty():
		return scores[seat]
	var total := 0
	for i in teams.size():
		if teams[i] == teams[seat]:
			total += scores[i]
	return total


func _resolve() -> void:
	if remaining > 0 and limit <= 0:
		return
	var best := 0
	for i in fighters.size():
		best = maxi(best, score_for(i))
	if remaining > 0 and best < limit:
		return
	for i in fighters.size():
		var score := score_for(i)
		ranks[i] = 1
		for j in fighters.size():
			if score_for(j) > score and (teams.is_empty() or teams.find(teams[j]) == j):
				ranks[i] += 1
		if score == best:
			winners.append(i + 1)
	if winners.size() > 1 and (teams.is_empty() or winners.size() == fighters.size()):
		winners.clear()
	winner = 0 if winners.is_empty() else winners[0]
	round_ended.emit(winner)


## Resolve the whole tick before checking the limit so simultaneous KOs
## cannot be decided by player order.
func tick(dt: float, resetting: bool) -> bool:
	if winner >= 0:
		return false
	var ticks := roundi(dt * Engine.physics_ticks_per_second)
	var ko := false
	if not resetting:
		play(minf(dt, remaining))
		for i in fighters.size():
			var hp := fighters[i].health
			var attacker := _last_attacker[i]
			var indirect := _previous_health[i] - hp - _hit_damage[i]
			if attacker >= 0 and indirect > 0:
				damage(attacker, indirect)
			_hit_damage[i] = 0
			if hp == 0 and _previous_health[i] > 0:
				if attacker >= 0:
					knockout(attacker, i)
				else:
					self_knockout(i)
				ko = true
			elif hp > 0 and fighters[i].pelvis.global_position.y < -2 * H:
				if attacker >= 0 and fighters[i].knocked_down:
					knockout(attacker, i)
				else:
					self_knockout(i)
				fighters[i].audio_cue.emit(&"ring_out", fighters[i].pelvis.global_position)
				fighters[i].health = 0
				# Same KO response (camera punch-in, shake) as a stage monitor KO.
				fighters[i].impact.emit(true)
				ko = true
			_previous_health[i] = fighters[i].health
			if not _assumes_rival():
				_credit_left[i] -= ticks
				if _credit_left[i] <= 0:
					_last_attacker[i] = -1
	_remaining_ticks = maxi(0, _remaining_ticks - ticks)
	# A KO does not stop the match: later hits still score.
	_resetting = resetting
	_resolve()
	return ko
