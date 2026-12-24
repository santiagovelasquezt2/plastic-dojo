extends "res://scripts/challenges/drills/brawl_drill.gd"
## S 1184-1300 s: 20 points every 0.4 s alone on the hill (58, 78, 98) and twice
## as often in a Free Pose (121 -> 447 in 3.4 s). Results count the ticks as
## King Points. Knockouts in quick succession pay 100, 200, 400 (the 200 and 400
## steps are measured, the 3 s window is an estimate).

const Party := preload("res://scripts/modes/king_of_the_hill_mode.gd")
const TICK_POINTS := 20
const STREAK_SECONDS := 3.0

var king := 0
var _streak := 0
var _streak_left := 0.0


func begin() -> void:
	host(Party.new(), "King of the Hill")


func crowd() -> int:
	var elapsed: float = solo.DURATIONS[solo.Mode.HILL] - solo.seconds_left
	return 1 if elapsed < 15 else (2 if elapsed < 90 else 3)


func knocked_out(_slot: int) -> void:
	solo._award(KO_POINTS << mini(_streak, 2))
	_streak += 1
	_streak_left = STREAK_SECONDS


func tick(dt: float) -> void:
	_streak_left -= dt
	if _streak_left <= 0:
		_streak = 0
	super(dt)
	arena._pose_input(0, arena._movement())
	arena.mode.play(dt)
	var points: int = arena.mode.scores[0] - king
	if points > 0:
		king += points
		solo._award(TICK_POINTS * points)


func statistics() -> Dictionary:
	return {"King Points": king, "Enemies Defeated": defeated}
