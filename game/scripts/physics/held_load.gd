extends RefCounted
## Right-stick control of a held opponent (docs/fp1224/controls-design.md B).
## Turns the stick into a goal on a circle about the carrier's shoulder line:
## a bearing with a bounded angular rate and acceleration, so the load has
## weight. ActiveRagdollFighter._carry chases that goal with forces. Nothing
## here touches a node, and a neutral stick leaves mix at exactly zero.

const Stick := preload("res://scripts/physics/stick_driver.gd")
const CENTER := Vector2(0, .33)  # shoulder line above the pelvis
const RADIUS := .82  # the overhead rest hold, measured from CENTER
const RADIUS_NEAR := .70
const ENGAGE := .20
const RATE := 14.0  # rad/s, inside the centripetal limit of the carry force
const GAIN := 10.0  # GAIN * RATE = SLEW, the critical braking curve
const SLEW := 140.0  # rad/s^2
const TAU_MIX := .08
const STEP := 1.0 / 240.0
const SLAM_TIME := .35
const SLAM_BOOST := 1.6
const SLAM_REACH := .25
const SLAM_FORWARD := deg_to_rad(25)
const COOLDOWN := .65

## Bearing away from straight up. Unwrapped while mix < 1, so blending from
## the rest hold never jumps to the other side of the carrier.
var turn := 0.0
var rate := 0.0
var mix := 0.0
var radius := RADIUS
var slam := -1.0  # seconds since the slam began, -1 when idle
var cooldown := 0.0
var _slam_side := 1


func angle() -> float:
	return PI / 2 + turn


func direction() -> Vector2:
	return Vector2.from_angle(angle())


func slamming() -> bool:
	return slam >= 0.0


func reset() -> void:
	turn = 0.0
	rate = 0.0
	mix = 0.0
	radius = RADIUS
	slam = -1.0
	cooldown = 0.0


func start_slam(side: int) -> bool:
	if slamming() or cooldown > 0.0:
		return false
	slam = 0.0
	_slam_side = side
	return true


func end_slam() -> void:
	slam = -1.0
	cooldown = COOLDOWN


## agility scales rate and acceleration down for loads heavier than a fighter.
func tick(dt: float, stick: Vector2, agility := 1.0) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	var engaged := slamming() or stick.length() >= ENGAGE
	if not engaged and mix == 0.0:
		turn = 0.0
		rate = 0.0
		return
	# Fixed substeps keep the bounded slew identical at every tick rate.
	var steps := maxi(1, roundi(dt / STEP))
	for i in steps:
		_step(dt / steps, stick, engaged, agility)
	if slamming():
		slam += dt
		if slam >= SLAM_TIME:
			end_slam()


func _step(dt: float, stick: Vector2, engaged: bool, agility: float) -> void:
	var limit := RATE * agility
	var slew := SLEW * agility
	var error := -turn
	if slamming():
		error = angle_difference(angle(), -PI / 2 + SLAM_FORWARD * _slam_side)
		limit *= SLAM_BOOST
		slew *= SLAM_BOOST
	elif engaged:
		error = angle_difference(angle(), stick.angle())
		# A full reversal goes over the top, not through the carrier's legs.
		if absf(error) > deg_to_rad(165):
			error = absf(error) * (signf(-wrapf(turn, -PI, PI)) if not is_zero_approx(wrapf(turn, -PI, PI)) else signf(error))
	elif mix == 1.0:
		error = angle_difference(angle(), PI / 2)
	var command := clampf(error * GAIN, -limit, limit)
	if slamming() and absf(error) > .15:
		command = signf(error) * limit  # hit the floor at speed
	rate = move_toward(rate, command, slew * dt)
	turn += rate * dt
	var reach := RADIUS
	if slamming():
		reach += SLAM_REACH
	elif engaged:
		reach = lerpf(RADIUS_NEAR, RADIUS, smoothstep(ENGAGE, .9, stick.length()))
	radius = lerpf(radius, reach, Stick.exp_alpha(dt, TAU_MIX))
	mix = lerpf(mix, 1.0 if engaged else 0.0, Stick.exp_alpha(dt, TAU_MIX if not slamming() else .03))
	if mix > .995:
		mix = 1.0
	elif mix < .005 and not engaged:
		mix = 0.0
	if mix == 1.0:
		turn = wrapf(turn, -PI, PI)


## Impact damage from the closing speed into a surface, m/s. The prototype
## caps grabbed damage at 1-3 of 65 HP, which is 2-5 of our 100.
static func damage(closing: float) -> int:
	return 0 if closing < 2.5 else clampi(roundi(2 + .5 * (closing - 2.5)), 2, 5)
