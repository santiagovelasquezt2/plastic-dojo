extends RefCounted
## Reference rules from a KO to the return to play. Pure: no nodes and no clock.
## Measured on 15 returns in 5bfIZyc1oE0. One capture frame is one 60 Hz tick.
## Frames, methods, limits and open points are in
## docs/fp1224/cod27/08_respawn_invuln_timing.md.
##
## `age` is the number of physics ticks since the health bar refilled. All frame
## constants are in 1/60 s. All positions are in stage units (1 = fighter height).

const Matrix := preload("res://scripts/modes/stage_mode_matrix.gd")

## KO to refill. The mode sets the wait. The stage does not.
## Deathmatch: 180 to 183 frames in 6 returns on 2 stages. Dodgeball: 84 or 85
## in 8 returns on 2 stages. King of the Hill and Capture the Fish have no
## 60 fps source and use the Deathmatch value.
const WAIT := 180
const DODGEBALL_WAIT := 84

## Where the middle of the limp body appears. The points are fixed, in the air,
## above solid ground, and the same for all seats: P1 and P2 both return at the
## mill hub. They are not the start marks. Read to about 0.3 units.
const RETURN_POINTS := {
	# Refill frames 4781, 5359 + 7050, 7622. A fourth point (3.43, 1.00), frame
	# 5792, is above a fenced terrace that our stage does not have yet.
	"ninja_hideout": [Vector3(-2.20, .93, 0), Vector3(5.20, 3.54, 0), Vector3(-3.56, 2.73, 0)],
	# 12064, 13285.
	"whale_restaurant": [Vector3(-.50, 4.00, 0), Vector3(4.30, 2.95, 0)],
	# 17140, 17755 + 18195 + 18573 (the hub), 20152, 20529.
	"windmill": [Vector3(-.60, .93, 0), Vector3(-.62, 5.55, 0), Vector3(-5.86, 1.26, 0),
		Vector3(5.13, 5.19, 0)],
	# 22404, 22989.
	"glade": [Vector3(2.00, 5.78, 0), Vector3(-3.45, 4.48, 0)],
}
## The other stages have no measured return. Six of the points above are over a
## start mark, so these stages use their marks, raised by the lowest such height.
const LIFT := .9

## The new body is limp and horizontal and does not move until this frame
## (8.0 to 10.7 in 9 returns). Then it falls under gravity. There is no curve.
const HOLD := 9
## A dodgeball touches the new body at frame 9 and has no effect. The same ball
## KOs it at frame 54. The value is an estimate between these two limits: the
## frame at which the bubble is almost gone.
const PROTECTION := 30
## Reference does not blink. The body is drawn in every frame. The bubble is the
## only flash.
const BLINK_HZ := 0.0

## Bubble light: frame, then light from 0 to 1. Linear between the entries.
const BUBBLE_LIGHT: Array[Vector2] = [Vector2(2, 0), Vector2(6, .88), Vector2(9, 1),
	Vector2(20, 1), Vector2(25, .75), Vector2(28, .4), Vector2(32, 0)]

## An off-screen marker stops this fraction of the picture from each side.
## At 1280 x 720 the middle of the marker stays in x 41 to 1239, y 23 to 697.
const MARKER_MARGIN := .032


## Physics ticks from the KO to the refill.
static func wait_ticks(mode: String, hz: int) -> int:
	var frames := DODGEBALL_WAIT if Matrix.canonical_mode_id(mode) == "dodgeball" else WAIT
	return roundi(frames * hz / 60.0)


## Every place where a fighter can return. `marks` are the stage's start marks.
static func return_points(stage: String, marks: Array[Vector3]) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var known: Array = RETURN_POINTS.get(Matrix.canonical_stage_id(stage), [])
	points.assign(known if not known.is_empty()
			else marks.map(func(mark: Vector3) -> Vector3: return mark + Vector3.UP * LIFT))
	return points


## One of the return points, each with the same chance. Reference has no "far from
## the enemy" rule and no "away from the sails" rule: one fighter returned 1.6
## units from the enemy, and three returned on the mill hub.
static func pick_return_point(stage: String, marks: Array[Vector3], rng: RandomNumberGenerator) -> Vector3:
	var points := return_points(stage, marks)
	return points[rng.randi_range(0, points.size() - 1)]


## True while the new body stays still in the air.
static func is_held(age: int, hz: int) -> bool:
	return age * 60 < HOLD * hz


## True while a hit has no effect.
static func is_protected(age: int, hz: int) -> bool:
	return age * 60 < PROTECTION * hz


## The bubble stays at the return point while the body falls out of it.
## x is the radius in stage units. y is the light from 0 to 1.
static func bubble(age: int, hz: int) -> Vector2:
	var frame := age * 60.0 / hz
	var light := 0.0
	for i in range(1, BUBBLE_LIGHT.size()):
		var a := BUBBLE_LIGHT[i - 1]
		var b := BUBBLE_LIGHT[i]
		if frame >= a.x and frame < b.x:
			light = remap(frame, a.x, b.x, a.y, b.y)
	return Vector2(.65 - .31 * exp(-maxf(frame - 3, 0) / 4.5), light)


## The middle of a player marker. Each axis stops by itself, so a marker at the
## side keeps the height of its fighter. A KO'd fighter keeps the marker on the
## limp body until the refill.
static func clamp_marker(point: Vector2, view: Vector2) -> Vector2:
	return point.clamp(view * MARKER_MARGIN, view * (1 - MARKER_MARGIN))
