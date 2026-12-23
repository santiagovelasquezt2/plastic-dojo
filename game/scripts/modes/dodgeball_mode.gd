extends "res://scripts/modes/throwable_mode.gd"

const BALL := preload("res://scenes/modes/dodgeball.tscn")
# research/02 Mode 4 and 09b §3.6. Attribution of +5 / +1 is inferred.
const BALL_POINTS := 5
var _ball_victim := -1


func build() -> void:
	prop = BALL.instantiate()
	add_child(prop)
	focus.append(prop)


func respawn() -> void:
	super()
	_ball_victim = -1
	prop.armed = false


func is_armed() -> bool:
	return thrower >= 0


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	if aim == Vector3.ZERO:
		aim = Vector3.RIGHT * facing
	return aim * 18 + Vector3.UP * 1.25


func play(dt: float) -> void:
	super(dt)
	prop.armed = is_armed()


func in_flight(_dt: float) -> void:
	var velocity := prop.linear_velocity
	if velocity.length() < 3.0:
		thrower = -1
		return
	var attacker := fighters[thrower]
	for target in attacker.sweep_fighters(previous, prop.global_position, 0.21):
		if target.action == &"guard" and target.frame >= 3 and velocity.x * target.facing < 0:
			thrower = fighters.find(target)
			prop.linear_velocity = Vector3(-velocity.x, absf(velocity.y), 0)
			target.combat_cue.emit(&"block", prop.global_position)
			return
		if target.receive_hit(attacker, target.health, velocity * 0.5 + Vector3.UP * 3, false):
			_ball_victim = fighters.find(target)
			thrower = -1
			return


func knockout(attacker: int) -> void:
	scores[attacker] += BALL_POINTS if _ball_victim == 1 - attacker else 1
