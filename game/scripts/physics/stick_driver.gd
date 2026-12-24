extends RefCounted
## Static helpers for the analog stick to active-ragdoll driver
## (docs/fp1224/controls-design.md). Nothing here touches nodes or holds
## fighter state. Every helper is exact in dt, so 60 Hz and 120 Hz agree.
##
## Angles follow the fighter convention: a body angle is rotation.z in
## radians, where 0 hangs along -Y. For a world vector d, theta(d) =
## atan2(d.x, -d.y), and a bone at angle a points along (sin a, -cos a).


## Exact exponential low-pass weight for one step: lerp(x, target, alpha).
## tau <= 0 snaps straight to the target.
static func exp_alpha(dt: float, tau: float) -> float:
	if tau <= 0.0:
		return 1.0
	return 1.0 - exp(-maxf(dt, 0.0) / tau)


## Body angle of a world XY vector (0 = hanging along -Y). Zero maps to 0.
static func theta(d: Vector2) -> float:
	if d.length_squared() < 1e-12:
		return 0.0
	return atan2(d.x, -d.y)


## Planar 2-bone IK from the root joint to target offset d.
## Returns Vector2(upper, lower) body angles. sigma (+1/-1) picks the bend
## side. |d| is clamped to [d_min, l1 + l2 - 0.002], so an unreachable
## target straightens the chain toward it and a target at the root folds the
## joint no further than d_min allows.
static func two_bone(d: Vector2, l1: float, l2: float, sigma: float, d_min: float) -> Vector2:
	var lo := maxf(d_min, absf(l1 - l2) + 0.001)
	var r := clampf(d.length(), lo, l1 + l2 - 0.002)
	var base := theta(d)
	var shoulder := acos(clampf((l1 * l1 + r * r - l2 * l2) / (2.0 * l1 * r), -1.0, 1.0))
	var elbow := acos(clampf((l1 * l1 + l2 * l2 - r * r) / (2.0 * l1 * l2), -1.0, 1.0))
	var upper := base - sigma * shoulder
	return Vector2(upper, upper + sigma * (PI - elbow))


## Forward kinematics for two_bone: tip offset from the root.
static func two_bone_tip(angles: Vector2, l1: float, l2: float) -> Vector2:
	return Vector2(sin(angles.x), -cos(angles.x)) * l1 + Vector2(sin(angles.y), -cos(angles.y)) * l2


## Side latch with hysteresis on one axis. The side commits at
## v >= threshold or v <= -threshold and holds through the band between, so
## a slow crossing counts exactly once at any tick rate. update() returns the
## new side (+1/-1) on a committed flip, and 0 otherwise (including the first
## commit from neutral).
class Latch:
	var threshold: float
	var side := 0

	func _init(threshold_value := 0.5) -> void:
		threshold = threshold_value

	func update(v: float) -> int:
		var now := side
		if v >= threshold:
			now = 1
		elif v <= -threshold:
			now = -1
		var flipped := side != 0 and now != side
		side = now
		return now if flipped else 0

	func reset() -> void:
		side = 0


## Time-based stick flick detector (design section B). Angles use
## Vector2.angle(), so the default cone centre -PI/2 is straight down.
## - Arms while |v| <= arm. Leaving the arm circle starts a timer t.
## - Fast flick: fires when |v| >= fire, t <= window and the angle is inside
##   the cone.
## - Angular slam: fires when |v| >= slam and the stick reaches the cone
##   within slam_window of its last upper-half sample at |v| >= slam.
## - After firing, re-arms only once |v| <= arm again.
## update() returns true on the tick it fires.
class Flick:
	var arm: float
	var fire: float
	var window: float
	var cone_center: float
	var cone_half: float
	var slam: float
	var slam_window: float
	var armed := false
	var t := 0.0
	var since_upper := INF
	var fired_angle := 0.0

	func _init(arm_value := 0.35, fire_value := 0.9, window_value := 0.10,
			center := -PI / 2, half := deg_to_rad(50.0), slam_value := 0.8,
			slam_window_value := 0.12) -> void:
		arm = arm_value
		fire = fire_value
		window = window_value
		cone_center = center
		cone_half = half
		slam = slam_value
		slam_window = slam_window_value

	func in_cone(v: Vector2) -> bool:
		return absf(angle_difference(cone_center, v.angle())) <= cone_half

	func update(v: Vector2, dt: float) -> bool:
		var magnitude := v.length()
		if magnitude <= arm:
			armed = true
			t = 0.0
			since_upper = INF
			return false
		t += dt
		since_upper += dt
		var hit := false
		if armed and in_cone(v):
			hit = (magnitude >= fire and t <= window) \
					or (magnitude >= slam and since_upper <= slam_window)
		if magnitude >= slam and v.y > 0.0:
			since_upper = 0.0
		elif magnitude < slam:
			since_upper = INF
		if hit:
			armed = false
			fired_angle = v.angle()
		return hit

	func reset() -> void:
		armed = false
		t = 0.0
		since_upper = INF
