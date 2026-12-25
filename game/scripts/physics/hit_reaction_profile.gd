class_name HitReactionProfile
extends RefCounted
## Impulse and motor-tone model for the fighter that receives a blow.
##
## The only input is the contact: a point and an impulse. The head whip, the
## stagger, the knockdown and the tumble follow from momentum, balance and
## weaker motors. No pose is keyed and no damage number is read.
## Reference evidence and derivations: docs/fp1224/cod27/10_hit_reactions.md

enum Severity { NONE = -1, FLINCH, STAGGER, KNOCKDOWN, LAUNCH }

# Fitted to reference footage.
## Impulse of one light punch, in N s. T 6603-6609: the head-to-belt line leans
## 25 degrees in six to eight ticks while both shoes stay down.
const LIGHT_PUNCH := 15.5
## Most speed that a contact gives its own segment. T 6603-6608: the head still
## moves at 3.6 m/s once the neck has shared the blow (a 0.65 share on this rig).
const WHIP_SPEED := 5.5
## Fastest roll that a blow gives the body, in rad/s. T 6632-6652: 113 degrees
## in a third of a second. The limbs fold, so a low sweep cannot turn the trunk
## like a rigid bar.
const TURN_SPEED := 6.0
## Distance that catching steps can cover. V 13838-13862: two heavy blows put the
## belt 0.76 m behind its start and the fighter does not fall. A lower bound.
const STRIDE := 0.76

# Design values. Reference footage brackets the outcome, not the number.
## Half the length of a shoe, added outside the two sole centres.
const SHOE := 0.09
## Sole grip in m/s of whole-body speed: friction 0.9 x 20 m/s2 for the six
## ticks that pass before a shoe can catch.
const GRIP_SPEED := 1.8
## A blow launches when it can raise the centre of mass this far.
const LIFT_RISE := 0.25
## Segment shock that cuts motor tone to 1/e, and its share per joint away.
const SLACK_SPEED := 3.0
const SPREAD := 0.75
## Tone of a knocked-down body.
const LIMP := 0.05
## Tone returns to the belt first, then outward along the limbs (seconds).
const CORE_TIME := 0.06
const HOP_TIME := 0.03
## A blow at the edge of a fall multiplies those times by 1 + this.
const DEBT_LAG := 3.0
## Belt and chest tone at which the fighter can act again.
const CONTROL := 0.80

## 1 is a firm motor and 0 is limp, in the order of the fighter's segments.
var tone: PackedFloat64Array
## Worst outcome since the body was last at rest.
var severity := Severity.NONE
## Share of the available grip and stride that balance now needs.
var debt := 0.0
## Held by a knockdown until gather().
var limp := false

var _hops: Array[PackedInt32Array] = []
var _time: PackedFloat64Array


func _init(parents: Array[int]) -> void:
	for i in parents.size():
		var row := PackedInt32Array()
		for j in parents.size():
			row.append(_distance(parents, i, j))
		_hops.append(row)
		_time.append(CORE_TIME + HOP_TIME * row[0])
	_rest()


## Apply one blow to the segment nearest `point`. `soles` holds the planted
## shoes, empty in the air.
func strike(bodies: Array[RigidBody3D], point: Vector3, impulse: Vector3,
		soles: Array[Vector3], gravity: float) -> Severity:
	var segment := struck(bodies, point)
	var mass := 0.0
	var com := Vector3.ZERO
	var momentum := Vector3.ZERO
	for body in bodies:
		mass += body.mass
		com += body.global_position * body.mass
		momentum += _linear(body) * body.mass
	com /= mass
	# In a step or a slide the shoes travel with the body. Only the speed
	# relative to them can tip it over.
	for sole in soles:
		var shoe := bodies[struck(bodies, sole)]
		momentum.x -= (_linear(shoe).x - _spin(shoe) * (sole.y - shoe.global_position.y)) * mass / soles.size()
	var inertia := 0.0
	var turning := 0.0
	for body in bodies:
		var r := body.global_position - com
		inertia += body.inertia.z + body.mass * (r.x * r.x + r.y * r.y)
		turning += body.inertia.z * _spin(body) + _cross(r, _linear(body) * body.mass)
	# Lift has no lever: the trunk stays upright for twelve ticks after the
	# uppercut at T 6621. Only the sideways part of a blow turns the body. A low
	# one sends the head toward the attacker (T 3801, 6621, 6739), a high one away.
	var target := bodies[segment]
	var contact := _on_axis(target, point)
	var lever := com.y - contact.y

	var need := _balance_need(mass, inertia, com, momentum, turning + lever * impulse.x, impulse, soles, gravity)
	var result := Severity.FLINCH
	if soles.is_empty() or need.y >= 1.0:
		result = Severity.LAUNCH
	elif need.x >= 1.0:
		result = Severity.KNOCKDOWN
	elif need.z >= 1.0:
		result = Severity.STAGGER
	severity = maxi(severity, result) as Severity
	debt = maxf(debt, minf(need.x, 1.0))

	# The struck segment takes the whip. The body carries the rest and turns
	# about its centre of mass, so together they add exactly the blow's momentum.
	var whip := impulse.limit_length(WHIP_SPEED * target.mass)
	var carried := impulse - whip
	var speed := carried / mass
	var spin := clampf(lever * carried.x / inertia, -TURN_SPEED, TURN_SPEED)
	for body in bodies:
		var r := body.global_position - com
		body.apply_central_impulse((speed + Vector3(-spin * r.y, spin * r.x, 0)) * body.mass)
		body.apply_torque_impulse(Vector3.BACK * body.inertia.z * spin)
	target.apply_central_impulse(whip)
	target.apply_torque_impulse(Vector3.BACK * _cross(contact - target.global_position, whip))

	# Tone multiplies, so a second blow deepens the first and never resets it.
	var shock := impulse.length() / target.mass
	for i in tone.size():
		tone[i] *= exp(-shock * pow(SPREAD, _hops[segment][i]) / SLACK_SPEED)
	if result >= Severity.KNOCKDOWN:
		limp = true
	if limp:
		for i in tone.size():
			tone[i] = LIMP
	return result


## Let the muscles recover. Exact for any step length, so 60 and 120 Hz agree.
func step(dt: float) -> void:
	if limp or severity == Severity.NONE:
		return
	var slack := 0.0
	for i in tone.size():
		tone[i] = 1.0 - (1.0 - tone[i]) * exp(-dt / (_time[i] * (1.0 + DEBT_LAG * debt)))
		slack = maxf(slack, 1.0 - tone[i])
	if slack < 0.01:
		_rest()


## End the limp fall at the recovery ring. Tone climbs from the belt outward.
func gather() -> void:
	limp = false
	debt = 0.0


## True while the belt or chest is too weak to stand, guard or strike.
func stunned() -> bool:
	return limp or minf(tone[0], tone[1]) < CONTROL


## Seconds of stun left if nothing else lands, INF while limp.
func stun_left() -> float:
	if limp:
		return INF
	var left := 0.0
	for i in 2:
		left = maxf(left, _time[i] * (1.0 + DEBT_LAG * debt) * log((1.0 - tone[i]) / (1.0 - CONTROL)))
	return left


## Weaken the motor impulses that the fighter applied in this tick. `angular`
## and `drives` are its angular and linear motor accelerations. The internal
## drives still sum to zero, so slack cannot move the centre of mass.
func slacken(bodies: Array[RigidBody3D], angular: Array[float], drives: Array[Vector3], dt: float) -> void:
	if severity == Severity.NONE:
		return
	var mass := 0.0
	var mean := Vector3.ZERO
	for i in bodies.size():
		mass += bodies[i].mass
		mean += drives[i] * (1.0 - tone[i]) * bodies[i].mass
	mean /= mass
	for i in bodies.size():
		var body := bodies[i]
		var lost := 1.0 - tone[i]
		body.apply_torque_impulse(Vector3.BACK * -lost * angular[i] * body.inertia.z * dt)
		body.apply_central_impulse((mean - drives[i] * lost) * body.mass * dt)


## x: fall ratio, 1 when neither the grip nor the catching steps can hold the body.
## y: lift ratio, 1 when the blow raises the body clear of the floor.
## z: step ratio, 1 when the body can no longer be caught over the planted shoes.
func _balance_need(mass: float, inertia: float, com: Vector3, momentum: Vector3, turning: float,
		impulse: Vector3, soles: Array[Vector3], gravity: float) -> Vector3:
	if soles.is_empty():
		return Vector3.ONE
	var pivot := Vector3.ZERO
	for sole in soles:
		pivot += sole / soles.size()
	var base := SHOE
	for sole in soles:
		base = maxf(base, absf(sole.x - pivot.x) + SHOE)
	var height := com.y - pivot.y
	var arm := com - pivot
	var after := momentum + impulse
	# Turn about the planted soles, then find where the falling body can be
	# caught (the capture point of an inverted pendulum).
	var about_soles := inertia + mass * (arm.x * arm.x + arm.y * arm.y)
	var topple := (turning + _cross(arm, after)) / about_soles
	var tip := sqrt(mass * gravity * height / about_soles)
	var capture := absf(arm.x - topple * height / tip)
	# Whatever that turn does not explain must come from the grip.
	var slip := absf(-topple * height * mass - after.x) / mass
	var rise := maxf(0.0, after.y / mass)
	return Vector3(maxf(capture / (base + STRIDE), slip / GRIP_SPEED),
		rise * rise / (2.0 * gravity * LIFT_RISE), capture / base)


func _rest() -> void:
	tone.resize(_hops.size())
	tone.fill(1.0)
	severity = Severity.NONE
	debt = 0.0


## Index of the segment whose capsule lies nearest to a contact.
static func struck(bodies: Array[RigidBody3D], point: Vector3) -> int:
	var best := 0
	var nearest := INF
	for i in bodies.size():
		var axis := _on_axis(bodies[i], point)
		var gap := Vector2(point.x - axis.x, point.y - axis.y).length() - _capsule(bodies[i]).radius
		if gap < nearest:
			nearest = gap
			best = i
	return best


static func _on_axis(body: RigidBody3D, point: Vector3) -> Vector3:
	var half := body.global_basis.y * (_capsule(body).height * 0.5 - _capsule(body).radius)
	var centre := body.global_position
	return Geometry3D.get_closest_point_to_segment(Vector3(point.x, point.y, centre.z), centre - half, centre + half)


static func _capsule(body: RigidBody3D) -> CapsuleShape3D:
	return body.shape_owner_get_shape(0, 0)


static func _distance(parents: Array[int], a: int, b: int) -> int:
	# A parent always precedes its child, so climb from the later segment.
	var hops := 0
	while a != b:
		if a > b:
			a = parents[a]
		else:
			b = parents[b]
		hops += 1
	return hops


static func _cross(r: Vector3, p: Vector3) -> float:
	return r.x * p.y - r.y * p.x


# Read the server, so a second blow in one tick sees the first.
static func _linear(body: RigidBody3D) -> Vector3:
	return PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)


static func _spin(body: RigidBody3D) -> float:
	return PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY).z
