extends "res://scripts/modes/throwable_mode.gd"

const BALL := preload("res://scenes/modes/dodgeball.tscn")
# Scores rise by 5 with a few steps of 1, and one match ends 57-55 (research 09b
# 3.6). 5 for the ball and 1 for any other knockout is inferred from that. Your own
# ball costs you 5: J9Au 70 s, 10 to 5, and GDZt 120 s, 95 to 90.
const BALL_POINTS := 5
const BALL_RADIUS := 0.25
var _ball_victim := -1
var _outbound_x := 0.0
var _self_hit := false
var _hit_victims: Array[int] = []
var _self_hit_victims: Array[int] = []
## Victim -> true for his own ball. Kept until the knockout is scored, because a
## guard or the water can end the flight, and clear the hits, in the same tick.
var _ball_kills := {}


func _clear_hits() -> void:
	_ball_victim = -1
	_self_hit = false
	_hit_victims.clear()
	_self_hit_victims.clear()


func build() -> void:
	prop = BALL.instantiate()
	add_child(prop)
	focus.append(prop)


func respawn() -> void:
	super()
	_clear_hits()
	_ball_kills.clear()
	prop.armed = false


# The new fighter can be hit by a ball that is still in flight.
func respawn_seat(i: int) -> void:
	super(i)
	_hit_victims.erase(i)
	_self_hit_victims.erase(i)


func reset_prop() -> void:
	super()
	_clear_hits()


func handle_input(i: int, move: StringName, aim: Vector2) -> bool:
	var was_carrier := carrier
	var handled := super.handle_input(i, move, aim)
	if handled and carrier == i and was_carrier != i:
		_clear_hits()
	return handled


func is_armed() -> bool:
	return thrower >= 0


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	if aim == Vector3.ZERO:
		aim = Vector3.RIGHT * facing
	return aim * 23.5 + Vector3.UP * 1.25


func _release(velocity: Vector3, index: int) -> void:
	_clear_hits()
	_outbound_x = velocity.x
	super(velocity, index)


func play(dt: float) -> void:
	super(dt)
	prop.armed = is_armed()


func in_flight(_dt: float) -> void:
	var velocity := prop.linear_velocity
	if velocity.length() < 3.0:
		thrower = -1
		_clear_hits()
		return
	var attacker := fighters[thrower]
	var targets := attacker.sweep_fighters(previous, prop.global_position, BALL_RADIUS)
	# B 17640–17755. A wall return can hit the thrower without
	# crediting the opponent. A guarded redirect changes possession.
	if velocity.x * _outbound_x < 0:
		for other in fighters:
			if other != attacker and (attacker.team < 0 or other.team != attacker.team):
				if attacker in other.sweep_fighters(previous, prop.global_position, BALL_RADIUS):
					targets.append(attacker)
					break
	for target in targets:
		if target.action == &"guard" and target.frame >= 3 and velocity.x * target.facing < 0:
			thrower = fighters.find(target)
			_clear_hits()
			prop.linear_velocity = Vector3(-velocity.x, absf(velocity.y), 0)
			_outbound_x = -velocity.x
			target.combat_cue.emit(&"block", prop.global_position)
			return
		var vid := fighters.find(target)
		if vid in _hit_victims:
			continue
		if target.receive_hit(attacker, target.health, velocity * 0.5 + Vector3.UP * 3, false):
			_hit_victims.append(vid)
			_ball_victim = vid
			_self_hit = vid == thrower
			_ball_kills[vid] = _self_hit
			if _self_hit and not (vid in _self_hit_victims):
				_self_hit_victims.append(vid)


func knockout(attacker: int, victim: int) -> void:
	if victim in _self_hit_victims or _ball_kills.get(victim, false):
		self_knockout(victim)
	else:
		scores[attacker] += BALL_POINTS if victim in _hit_victims or victim in _ball_kills else 1
	_ball_kills.erase(victim)


## Only your own ball costs points. No clip shows a fall charging anybody.
func self_knockout(victim: int) -> void:
	if victim in _self_hit_victims or _ball_kills.get(victim, false):
		scores[victim] = maxi(0, scores[victim] - BALL_POINTS)
	_ball_kills.erase(victim)
