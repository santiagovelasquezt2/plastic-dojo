extends RefCounted
## Reference rules from a KO to the return to play. Pure: no nodes and no clock.
## Measured on 15 returns in 5bfIZyc1oE0. One capture frame is one 60 Hz tick.
## Frames, methods, limits and open points are in
## docs/fp1224/cod27/08_respawn_invuln_timing.md.
##
## `age` is the number of physics ticks since the health bar refilled. Frame
## constants are in 1/60 s. Lengths are in fighter heights (H).

const Matrix := preload("res://scripts/modes/stage_mode_matrix.gd")

## KO to refill. The mode sets the wait. The stage does not.
## Deathmatch: 180 to 183 frames in 6 returns on 2 stages. Dodgeball: 84 or 85
## in 8 returns on 2 stages. King of the Hill and Capture the Fish have no
## 60 fps source and use the Deathmatch value.
const WAIT := 180
const DODGEBALL_WAIT := 84

## Where the middle of the limp body appears. The points are fixed, in the air,
## above solid ground, and the same for all seats: P1 and P2 both return at the
## mill hub. They are not the start marks. x is read to about 0.2 H. y is our
## surface plus the reference height above the surface, read to about 0.1 H.
const RETURN_POINTS := {
	# Refill frames 4781, 5359 + 7050, 7622. A fourth point (3.43, 1.00), frame
	# 5792, is above a fenced terrace that our stage does not have yet.
	"ninja_hideout": [Vector3(-2.20, .71, 0), Vector3(5.50, 3.55, 0), Vector3(-3.50, 2.60, 0)],
	# 12064, 13285.
	"whale_restaurant": [Vector3(-.50, 3.80, 0), Vector3(4.45, 2.74, 0)],
	# 17140, 17755 + 18195 + 18573 (the hub), 20152, 20529.
	"windmill": [Vector3(-1.05, .85, 0), Vector3(-.60, 5.55, 0), Vector3(-5.86, 1.26, 0),
		Vector3(5.15, 5.17, 0)],
	# 22404, 22989.
	"glade": [Vector3(2.00, 5.78, 0), Vector3(-3.45, 4.48, 0)],
}
## The other stages have no measured return. They use their start marks, raised
## by 0.9 H: the middle value of the seven points close above a surface (0.7 to
## 1.2 H).
const LIFT := .9

## The return moves the same limp body and keeps its pose. The body then does not
## move until this frame (8.0 to 10.7 in 9 returns). After that it falls under
## gravity. There is no curve.
const HOLD := 9
## A dodgeball touches the returned body at 9 and has no effect. The same ball
## KOs it at frame 54. The value is an estimate between these two limits: the
## frame at which the bubble is almost gone.
const PROTECTION := 30

## Reference does not blink: the body is drawn in every frame. The only flash is one
## bubble. Frame, then light from 0 to 1. Linear between the entries.
const BUBBLE_LIGHT: Array[Vector2] = [Vector2(2, 0), Vector2(6, .88), Vector2(9, 1),
	Vector2(20, 1), Vector2(25, .75), Vector2(28, .4), Vector2(32, 0)]

## An off-screen marker stops this fraction of the picture from each side.
## At 1280 x 720 the middle of the marker stays in x 41 to 1239, y 23 to 697.
const MARKER_MARGIN := .032


## Physics ticks from the KO to the refill.
static func wait_ticks(mode: String, hz: int) -> int:
	var frames := DODGEBALL_WAIT if Matrix.canonical_mode_id(mode) == "dodgeball" else WAIT
	return roundi(frames * hz / 60.0)


## Every place where a fighter can return, in the stage's own coordinates.
## `marks` are the positions of the start marks. `unit` is one fighter height in
## stage units, Fighter.H / stage.scale.y: 1 everywhere but in Staring Forest,
## which is built in metres.
static func return_points(stage: String, marks: Array[Vector3], unit: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for point: Vector3 in RETURN_POINTS.get(Matrix.canonical_stage_id(stage), []):
		points.append(point * unit)
	if points.is_empty():
		for mark in marks:
			points.append(mark + Vector3.UP * LIFT * unit)
	return points


## One of the return points, each with the same chance. Reference has no "far from
## the enemy" rule and no "away from the sails" rule: one fighter returned 1.6 H
## from the enemy, and three returned on the mill hub.
static func pick_return_point(stage: String, marks: Array[Vector3], unit: float,
		rng: RandomNumberGenerator) -> Vector3:
	var points := return_points(stage, marks, unit)
	return points[rng.randi_range(0, points.size() - 1)]


## True while the returned body stays still in the air.
static func is_held(age: int, hz: int) -> bool:
	return age * 60 < HOLD * hz


## True while a hit has no effect.
static func is_protected(age: int, hz: int) -> bool:
	return age * 60 < PROTECTION * hz


## The bubble stays at the return point while the body falls out of it.
## x is the radius in H. y is the light from 0 to 1.
static func bubble(age: int, hz: int) -> Vector2:
	var frame := age * 60.0 / hz
	var light := 0.0
	for i in range(1, BUBBLE_LIGHT.size()):
		var a := BUBBLE_LIGHT[i - 1]
		var b := BUBBLE_LIGHT[i]
		if frame >= a.x and frame < b.x:
			light = remap(frame, a.x, b.x, a.y, b.y)
	return Vector2(.54 - .26 * exp(-maxf(frame - 3, 0) / 4.5), light)


## The middle of a player marker. Each axis stops by itself, so a marker at the
## side keeps the height of its fighter. A KO'd fighter keeps the marker on the
## limp body until the refill.
static func clamp_marker(point: Vector2, view: Vector2) -> Vector2:
	return point.clamp(view * MARKER_MARGIN, view * (1 - MARKER_MARGIN))
