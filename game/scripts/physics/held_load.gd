extends RefCounted
## Right-stick control of a held opponent. Reference twirls, lifts and slams the
## captive with RS (docs/fp1224/stick-arms-grab-original-rules.md).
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
const LEGS := deg_to_rad(25)  # half-width of the cone the carrier stands in
const COOLDOWN := .65  # prototype SwingThrowDMGCooldown
const HURT_SPEED := 2.5

## Bearing away from straight up. Unwrapped while mix < 1, so blending from
## the rest hold never jumps to the other side of the carrier.
var turn := 0.0
var rate := 0.0
var mix := 0.0
var radius := RADIUS
var cooldown := 0.0


func angle() -> float:
	return PI / 2 + turn


func direction() -> Vector2:
	return Vector2.from_angle(angle())


func reset() -> void:
	turn = 0.0
	rate = 0.0
	mix = 0.0
	radius = RADIUS
	cooldown = 0.0


## agility scales rate and acceleration down for loads heavier than a fighter.
## side is the carrier's facing, and breaks the tie for a stick held straight down.
func tick(dt: float, stick: Vector2, side: int, agility := 1.0) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	var engaged := stick.length() >= ENGAGE
	if not engaged and mix == 0.0:
		turn = 0.0
		rate = 0.0
		return
	# Fixed substeps keep the bounded slew identical at every tick rate.
	var steps := maxi(1, roundi(dt / STEP))
	for i in steps:
		_step(dt / steps, stick, engaged, side, agility)


func _step(dt: float, stick: Vector2, engaged: bool, side: int, agility: float) -> void:
	var error := -turn
	if engaged:
		var goal := stick.angle()
		var off := angle_difference(-PI / 2, goal)
		if absf(off) < LEGS and absf(rate) < 6.0:
			# The carrier's legs are in the way. Come to rest beside them.
			var here := angle_difference(-PI / 2, angle())
			goal = -PI / 2 + LEGS * (signf(here) if absf(here) < 2.6 and not is_zero_approx(here) else float(side))
		error = angle_difference(angle(), goal)
		# A full reversal goes over the top, not through the carrier's legs.
		if absf(error) > deg_to_rad(165):
			var lean := wrapf(turn, -PI, PI)
			error = absf(error) * signf(error if is_zero_approx(lean) else -lean)
	elif mix == 1.0:
		error = angle_difference(angle(), PI / 2)
	rate = move_toward(rate, clampf(error * GAIN, -RATE * agility, RATE * agility), SLEW * agility * dt)
	turn += rate * dt
	var reach := lerpf(RADIUS_NEAR, RADIUS, smoothstep(ENGAGE, .9, stick.length())) if engaged else RADIUS
	radius = lerpf(radius, reach, Stick.exp_alpha(dt, TAU_MIX))
	mix = lerpf(mix, 1.0 if engaged else 0.0, Stick.exp_alpha(dt, TAU_MIX))
	if mix > .995:
		mix = 1.0
		turn = wrapf(turn, -PI, PI)
	elif mix < .005 and not engaged:
		mix = 0.0


## Damage from the closing speed into a surface, m/s. The prototype caps
## grabbed damage at 1-3 of 65 HP, which is 2-5 of our 100.
static func damage(closing: float) -> int:
	return 0 if closing < HURT_SPEED else clampi(roundi(2 + .5 * (closing - HURT_SPEED)), 2, 5)
