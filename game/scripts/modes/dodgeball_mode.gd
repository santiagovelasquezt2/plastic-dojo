extends "res://scripts/modes/throwable_mode.gd"

const BALL := preload("res://scenes/modes/dodgeball.tscn")
# research/02 Mode 4 and 09b §3.6. Attribution of +5 / +1 is inferred.
const BALL_POINTS := 5
var _ball_victim := -1
var _outbound_x := 0.0
var _self_hit := false
var _hit_victims: Array[int] = []


func build() -> void:
	prop = BALL.instantiate()
	add_child(prop)
	focus.append(prop)


func respawn() -> void:
	super()
	_ball_victim = -1
	_self_hit = false
	_hit_victims.clear()
	prop.armed = false


func handle_input(i: int, move: StringName, aim: Vector2) -> bool:
	var was_carrier := carrier
	var handled := super.handle_input(i, move, aim)
	if handled and carrier == i and was_carrier != i:
		_hit_victims.clear()
	return handled


func is_armed() -> bool:
	return thrower >= 0


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	if aim == Vector3.ZERO:
		aim = Vector3.RIGHT * facing
	return aim * 23.5 + Vector3.UP * 1.25


func _release(velocity: Vector3, index: int) -> void:
	_hit_victims.clear()
	_outbound_x = velocity.x
	super(velocity, index)


func play(dt: float) -> void:
	super(dt)
	prop.armed = is_armed()


func in_flight(_dt: float) -> void:
	var velocity := prop.linear_velocity
	if velocity.length() < 3.0:
		thrower = -1
		_hit_victims.clear()
		return
	var attacker := fighters[thrower]
	var targets := attacker.sweep_fighters(previous, prop.global_position, 0.21)
	# B 17640–17755. A wall return can hit the thrower without
	# crediting the opponent. A guarded redirect changes possession.
	if velocity.x * _outbound_x < 0:
		var other := fighters[(thrower + 1) % fighters.size()]
		if attacker in other.sweep_fighters(previous, prop.global_position, 0.21):
			targets.append(attacker)
	for target in targets:
		if target.action == &"guard" and target.frame >= 3 and velocity.x * target.facing < 0:
			thrower = fighters.find(target)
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


func knockout(attacker: int, victim: int) -> void:
	if _self_hit and _ball_victim == victim:
		return
	scores[attacker] += BALL_POINTS if victim in _hit_victims else 1
