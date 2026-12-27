extends "res://scripts/modes/mode_base.gd"
## The prop is a planar Jolt body while loose and follows the raised hand
## while held. The fighter's throw window controls the release tick.

var prop: RigidBody3D
var origin := Vector3(0, 1.1, 0)
var carrier := -1
var thrower := -1
var previous: Vector3


func _init() -> void:
	duel_credit = false


func respawn() -> void:
	super()
	# The Lion Temple swinging weight knocks loose props away via its own strike.
	# Excluding its solid body prevents a fish or dodgeball from balancing on it
	# out of reach indefinitely (from origin/integ/r11-lanes d1037110).
	if stage.name == &"LionTemple" and &"_bob" in stage and stage._bob is PhysicsBody3D:
		prop.add_collision_exception_with(stage._bob)
	reset_prop()


func respawn_seat(i: int) -> void:
	super(i)
	fighters[i].prop_thrown.connect(_throw.bind(i))


func reset_prop() -> void:
	if carrier >= 0:
		fighters[carrier].holding_prop = false
	carrier = -1
	thrower = -1
	prop.freeze = false
	prop.global_position = origin
	prop.rotation = Vector3.ZERO
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.reset_physics_interpolation()
	previous = origin


func handle_input(i: int, move: StringName, _aim: Vector2) -> bool:
	if move != &"grab":
		return false
	var fighter := fighters[i]
	if carrier == i:
		drop(i)
		return true
	if carrier >= 0 or fighter.health <= 0 or fighter.knocked_down or fighter.held_by \
			or fighter.held_prop or fighter.carrying or fighter.grip or fighter.action != &"" or is_armed():
		return false
	if fighter.pelvis.global_position.distance_to(prop.global_position) > 1.25:
		return false
	carrier = i
	thrower = -1
	fighter.holding_prop = true
	prop.freeze = true
	fighter.combat_cue.emit(&"grab", prop.global_position)
	return true


func drop(i: int) -> void:
	_release(fighters[i].pelvis.linear_velocity, -1)


func is_armed() -> bool:
	return false


func _throw(aim: Vector3, i: int) -> void:
	if carrier == i:
		prop.global_position = fighters[i].hand_position()
		fighters[i].audio_cue.emit(&"throw_release", prop.global_position)
		_release(launch_velocity(aim, fighters[i].facing), i)


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	return (Vector3(facing, 0.65, 0).normalized() if aim == Vector3.ZERO else aim) * 15.0


func _release(velocity: Vector3, index: int) -> void:
	fighters[carrier].holding_prop = false
	carrier = -1
	thrower = index
	previous = prop.global_position
	prop.freeze = false
	prop.linear_velocity = velocity
	prop.angular_velocity = Vector3.FORWARD * velocity.x


func play(dt: float) -> void:
	if carrier >= 0:
		var fighter := fighters[carrier]
		if fighter.in_hitstun() or fighter.knocked_down or fighter.health <= 0 or fighter.held_by:
			_release(fighter.pelvis.linear_velocity, -1)
		else:
			prop.global_position = fighter.hand_position()
			prop.rotation.z = 0
	elif prop.global_position.y < -2 * H or absf(prop.global_position.x) > 9 * H:
		reset_prop()
	elif thrower >= 0:
		in_flight(dt)
	# At Whale the current suspends a lost fish or ball above the ordinary
	# out-of-bounds plane, below both the dock and lethal waterline.
	if carrier < 0 and stage.name == &"WhaleRestaurant" and prop.global_position.y < stage._water_y():
		reset_prop()
	previous = prop.global_position


func in_flight(_dt: float) -> void:
	pass
