extends RefCounted
## Right-stick control of a held opponent. Reference twirls, lifts and slams the
## captive with RS (docs/fp1224/stick-arms-grab-original-rules.md).
## In the tutorial clip (rACwTMDssIE 1:30) the captive passes in front of the
## carrier, from overhead down to the waist. The hands move it. It does not wheel
## round the carrier. So the stick is a place for the hands: a
## goal chased with bounded speed and acceleration, which gives the load weight.
## ActiveRagdollFighter._carry follows it with forces. Nothing here touches a
## node, and a neutral stick leaves mix at exactly zero.

const Stick := preload("res://scripts/physics/stick_driver.gd")
const CENTER := Vector2(0, .33)  # shoulder line above the pelvis
const RADIUS := .82  # the overhead rest hold, measured from CENTER
const REST := Vector2(0, RADIUS)
const ENGAGE := .20
const SPEED := 11.5  # m/s
const GAIN := 10.0  # GAIN * SPEED = SLEW, the critical braking curve
const SLEW := 115.0  # m/s^2
const TAU_MIX := .08
const STEP := 1.0 / 240.0
const COOLDOWN := .65  # prototype SwingThrowDMGCooldown
const HURT_SPEED := 2.5
const HANG := deg_to_rad(75.0)

var at := REST  # goal of the held body's centre, from CENTER
var speed := Vector2.ZERO
var push := Vector2.ZERO
var mix := 0.0
var cooldown := 0.0


func reset() -> void:
	at = REST
	speed = Vector2.ZERO
	push = Vector2.ZERO
	mix = 0.0
	cooldown = 0.0


## agility scales speed and acceleration down for loads heavier than a fighter.
func tick(dt: float, stick: Vector2, agility := 1.0) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	var engaged := stick.length() >= ENGAGE
	if not engaged and mix == 0.0:
		at = REST
		speed = Vector2.ZERO
		push = Vector2.ZERO
		return
	var goal := stick.limit_length() * RADIUS if engaged else REST
	var before := speed
	# Fixed substeps keep the bounded slew identical at every tick rate.
	var steps := maxi(1, roundi(dt / STEP))
	var h := dt / steps
	for i in steps:
		speed = speed.move_toward(((goal - at) * GAIN).limit_length(SPEED * agility), SLEW * agility * h)
		at += speed * h
		mix = lerpf(mix, 1.0 if engaged else 0.0, Stick.exp_alpha(h, TAU_MIX))
	push = (speed - before) / dt
	if mix > .995:
		mix = 1.0
	elif mix < .005 and not engaged:
		mix = 0.0


## Turn of the held body from level, radians. Overhead and in front it lies
## across both hands. Out to one side and low it hangs: head down on the side of
## its head, upright on the side of its feet (4FBm7 225.0-226.6 s).
static func hang(place: Vector2) -> float:
	return -HANG * clampf(place.x / .55, -1, 1) * (1 - smoothstep(-.1, .5, place.y))


## Damage from the closing speed into a surface, m/s. The prototype caps
## grabbed damage at 1-3 of 65 HP, which is 2-5 of our 100.
static func damage(closing: float) -> int:
	return 0 if closing < HURT_SPEED else clampi(roundi(2 + .5 * (closing - HURT_SPEED)), 2, 5)
