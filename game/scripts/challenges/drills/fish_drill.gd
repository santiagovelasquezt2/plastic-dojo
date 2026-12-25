extends "res://scripts/challenges/drills/brawl_drill.gd"
## L 0-300 s: 500 a fish into the bowl. One defender at first, two by 4:12 and
## three by 3:49. The fish returns to the high right shelf after every goal.

const Party := preload("res://scripts/modes/capture_the_fish_mode.gd")
const FISH_POINTS := 500

var fish := 0
var _seen := 0


func begin() -> void:
	arena.stage.show_basket = true
	var mode := Party.new()
	mode.goal_points = 1
	mode.knockout_points = 0
	# Defenders fight the player for the fish. They do not score with it.
	host(mode, "Deathmatch")


func crowd() -> int:
	var elapsed: float = solo.DURATIONS[solo.Mode.FISH] - solo.seconds_left
	return 1 if elapsed < 48 else (2 if elapsed < 71 else 3)


func tick(dt: float) -> void:
	super(dt)
	arena.mode.play(dt)
	var goals: int = arena.mode.scores[0] - _seen
	if goals > 0:
		_seen += goals
		fish += goals
		arena.hud.call_score()
		solo._award(FISH_POINTS * goals)


func control(move: StringName, pressed: bool) -> bool:
	return move == &"grab" and pressed and arena.mode.handle_input(0, move, arena._aim(0))


func statistics() -> Dictionary:
	return {"Fish Scored": fish, "Enemies Defeated": defeated}
