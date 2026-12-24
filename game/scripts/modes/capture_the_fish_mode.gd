extends "res://scripts/modes/throwable_mode.gd"

const FISH := preload("res://scenes/props/fish.tscn")
const BASKET := preload("res://scenes/modes/goal_basket.tscn")
# Rim centre in stage heights and angle from upright. See stages_all W1,
# L2, M4 and 09c Village. Glade placement uses the existing upper deck.
const GOALS := {
	&"WhaleRestaurant": Vector3(-183.0 / 38, 21.0 / 38, 0),
	&"LionTemple": Vector3(5.1, 4.6, PI / 2),
	&"Windmill": Vector3(-1.6, 4.2, 0),
	# Mid-upper trunk. The rim keeps 2.4 H above the rock mound below it.
	&"Village": Vector3(5.7, 3.5, PI / 2),
	&"Glade": Vector3(1.46, 3.04, 0),
}
const GOAL_POINTS := 10
var goal_points := GOAL_POINTS
var basket: Node3D
## Timed free throw. Solve once when the hand actually opens, including
## Jolt's semi-implicit gravity step. A miss after release remains a miss.
var shot_time := 0.0


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	if shot_time <= 0:
		return super(aim, facing)
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity")) * prop.gravity_scale
	return (basket.global_position - prop.global_position) / shot_time \
			+ Vector3.UP * .5 * gravity * (shot_time + 1.0 / Engine.physics_ticks_per_second)


func build() -> void:
	var goal: Vector3 = GOALS.get(stage.name, Vector3(0, 2, 0))
	basket = BASKET.instantiate()
	basket.position = Vector3(goal.x, goal.y, 0) * H
	basket.rotation.z = goal.z
	if stage.name == &"WhaleRestaurant":
		# The stage contains a complete bowl at this location.
		basket.use_stage_mesh = true
		origin = Vector3(4.6, 4.95, 0) * H
	add_child(basket)
	var fish := FISH.instantiate() as WeaponProp
	fish.mode_managed = true
	prop = fish
	add_child(prop)
	focus.append(basket)
	focus.append(prop)


func play(dt: float) -> void:
	super(dt)
	# At Whale the current suspends a lost fish above the ordinary
	# out-of-bounds plane, below both the dock and lethal waterline.
	if carrier < 0 and stage.name == &"WhaleRestaurant" and prop.global_position.y < stage._water_y():
		reset_prop()


func drop(i: int) -> void:
	# A deliberate drop over the rim retains credit, unlike a disarm.
	_release(fighters[i].pelvis.linear_velocity, i)


func in_flight(_dt: float) -> void:
	# Sweep the centre across the mouth, in the basket's frame. An upward
	# shot through the base or an approach from behind a side goal misses.
	var a := basket.to_local(previous)
	var b := basket.to_local(prop.global_position)
	if a.y > 0 and b.y <= 0:
		var entry := a.lerp(b, a.y / (a.y - b.y))
		if absf(entry.x) < basket.radius:
			scores[thrower] += goal_points
			fighters[thrower].audio_cue.emit(&"fish_goal", basket.global_position)
			basket.flash()
			VoiceBank.cue(&"score.fish", {owner = self, priority = 2})
			reset_prop()
