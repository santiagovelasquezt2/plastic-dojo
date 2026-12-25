class_name RespawnFramingMath
extends RefCounted
## Camera maths for a KO, the wait and the respawn in a 2P or 4P match.
##
## A shot is Vector3(centre x, centre y, lens distance) in metres on the
## side-view play plane. Reference frames one point for each seat: the live
## fighter, then the KO'd body for one second, then the place where the seat
## returns. So the view widens during the wait, and the respawn moves nothing.
## Reference evidence and error limits:
## docs/fp1224/cod27/09_camera_respawn_math.md.

const H := 1.70

# Time that a KO'd body keeps its point. Reference is between 0.87 s and 1.13 s.
const BODY_SECONDS := 1.0

# Part of the remaining error that the shot closes, per second. Reference is first
# order: it starts at full speed and slows down. There is no velocity to store,
# so a KO or a respawn has no camera state to reset.
const PAN_RATE := 5.4
const WIDEN_RATE := 3.2
const CLOSE_RATE := 4.0

# Visible height = HEIGHT_GAIN * height between the outer belts + HEIGHT_PAD.
const HEIGHT_GAIN := 1.28
const HEIGHT_PAD := 2.3 * H
# Part of the visible width between the outer belts in a wide shot.
const DUEL_FILL := 0.76
const BRAWL_FILL := 0.84


## The points to frame. `down` holds the seconds since the KO of each seat, and
## a negative value for a live seat. `places` holds where each seat returns.
## Give Vector2.INF for a place that is not known: the seat then has no point
## after BODY_SECONDS, the shot closes on the survivors, and it widens after
## the respawn.
static func targets(belts: PackedVector2Array, down: PackedFloat32Array, places: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for seat in belts.size():
		var point := belts[seat] if down[seat] < BODY_SECONDS else places[seat]
		if point.is_finite():
			points.append(point)
	return points


## The shot that frames all points. With no points it holds the current shot.
## `aperture` is the visible height at a lens distance of one metre.
static func frame(points: PackedVector2Array, shot: Vector3, aperture: float, aspect: float,
		fill: float, nearest: float, farthest: float) -> Vector3:
	if points.is_empty():
		return shot
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	var span := high - low
	var height := maxf(HEIGHT_GAIN * span.y + HEIGHT_PAD, span.x / (fill * aspect))
	var centre := (low + high) * 0.5
	return Vector3(centre.x, centre.y, clampf(height / aperture, nearest, farthest))


## One step to the goal. The step is exact for a goal that holds for `dt`
## seconds, so 60 Hz and 120 Hz give the same shot.
static func follow(shot: Vector3, goal: Vector3, dt: float) -> Vector3:
	var pan := exp(-PAN_RATE * dt)
	var zoom := exp(-(WIDEN_RATE if goal.z > shot.z else CLOSE_RATE) * dt)
	return Vector3(
			goal.x + (shot.x - goal.x) * pan,
			goal.y + (shot.y - goal.y) * pan,
			goal.z + (shot.z - goal.z) * zoom)
