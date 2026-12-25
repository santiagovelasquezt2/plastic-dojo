class_name PotDropTable
extends RefCounted
## Data-driven pot contents (GAP-282) and the two loose refills a pot can
## release: the health noodles (GAP-280) and the glowing Chi statue (GAP-279).
## Nothing here knows about a stage. The caller supplies the RNG, the break
## point and the floor height, then draws a mesh at position/scale/yaw.
##
## Evidence: the prototype DropTables/test.xml weighs HealthPickup .6 and Sword
## .4, with random, empty, health and weapon pots in DeathMatch.xml. The console
## Tutorial gives full Chi for the statue, which a vase can supply. A fighter
## at full health cannot eat noodles (the First Aid award rule).
## Estimates: the statue's share of RANDOM, and every timing and size below.

enum PotType { EMPTY, RANDOM, HEALTH, CHI_STATUE, WEAPON }

const NONE := &"none"
const HEALTH := &"health"
const CHI_STATUE := &"chi_statue"
const WEAPON := &"weapon"

## Roll order is fixed here, so a seed never depends on Dictionary order.
const OUTCOMES: Array[StringName] = [NONE, HEALTH, CHI_STATUE, WEAPON]
## The statue takes a quarter of the prototype's .6 refill share.
const RANDOM_WEIGHTS := {NONE: 0.0, HEALTH: 0.45, CHI_STATUE: 0.15, WEAPON: 0.40}
const WEAPONS: Array[StringName] = [&"nunchaku", &"staff"]

const MAX_HEALTH := 100
const MAX_CHI := 5
const HEAL_AMOUNT := 20
const CHI_AMOUNT := MAX_CHI


## Contents of one broken pot, or an empty Dictionary for nothing.
## Otherwise {drop, pot, amount, item}. `item` names the weapon scene.
## Optional context: "weights" (replaces RANDOM_WEIGHTS), "weapons" (names),
## "heal_amount", "chi_amount".
static func roll_drop(pot_type: PotType, rng: RandomNumberGenerator, context: Dictionary = {}) -> Dictionary:
	var weapons: Array = context.get("weapons", WEAPONS)
	var drop := NONE
	match pot_type:
		PotType.HEALTH:
			drop = HEALTH
		PotType.CHI_STATUE:
			drop = CHI_STATUE
		PotType.WEAPON:
			drop = WEAPON
		PotType.RANDOM:
			drop = _weighted(rng, context.get("weights", RANDOM_WEIGHTS), not weapons.is_empty())
	if drop == NONE or (drop == WEAPON and weapons.is_empty()):
		return {}
	var result := {"drop": drop, "pot": pot_type, "amount": 0, "item": &""}
	match drop:
		HEALTH:
			result.amount = maxi(0, context.get("heal_amount", HEAL_AMOUNT))
		CHI_STATUE:
			result.amount = maxi(0, context.get("chi_amount", CHI_AMOUNT))
		WEAPON:
			result.item = StringName(weapons[rng.randi_range(0, weapons.size() - 1)])
	return result


static func _weighted(rng: RandomNumberGenerator, weights: Dictionary, armed: bool) -> StringName:
	var odds: Array[float] = []
	var total := 0.0
	for outcome in OUTCOMES:
		var weight := maxf(0.0, weights.get(outcome, 0.0))
		if outcome == WEAPON and not armed:
			weight = 0.0
		odds.append(weight)
		total += weight
	if total <= 0.0:
		return NONE
	var mark := rng.randf() * total
	var last := NONE
	for i in OUTCOMES.size():
		if odds[i] <= 0.0:
			continue
		last = OUTCOMES[i]
		mark -= odds[i]
		if mark < 0.0:
			break
	return last


## The collectible for a descriptor. Null for nothing and for weapons, which
## the caller spawns as a WeaponProp. Leave floor_y at -INF over a pit.
static func make_pickup(drop: Dictionary, origin: Vector3, rng: RandomNumberGenerator, floor_y := -INF) -> Pickup:
	var pickup: Pickup
	match drop.get("drop", NONE):
		HEALTH:
			pickup = HealthPickup.new()
		CHI_STATUE:
			pickup = ChiStatuePickup.new()
		_:
			return null
	pickup.amount = drop.amount
	pickup.launch(origin, rng.randf_range(-Pickup.POP_DRIFT, Pickup.POP_DRIFT), floor_y)
	return pickup


## Pop, one small bounce, settle, wait, blink, despawn. Motion is a closed
## form of age, so 60 and 120 Hz follow the same path. No wall collision.
class Pickup:
	extends RefCounted
	signal collected(collector: Object, granted: int)
	signal expired

	const GRAVITY := 20.0
	const POP_SPEED := 3.6
	const POP_DRIFT := 0.8
	const BOUNCE := 0.3
	## Unhittable and uncollectable, so the breaking blow cannot destroy it
	## and the breaker sees it leave the pot before taking it.
	const POP_GRACE := 0.4
	const POP_SCALE_TIME := 0.2
	const LIFETIME := 10.0
	const BLINK_TIME := 3.0
	const URGENT_TIME := 1.0
	const RADIUS := 0.55
	## Body capsule measured from the pelvis of the 1.70 m fighter.
	const BODY_BELOW := 0.9
	const BODY_ABOVE := 0.6
	const BOB_HEIGHT := 0.06
	const BOB_PERIOD := 1.2
	const EPS := 0.000001

	var amount := 0
	var age := 0.0
	var gone := false
	var _origin := Vector3.ZERO
	var _drift := 0.0
	var _rest_y := -INF
	var _land := INF
	var _hop := 0.0
	var _hop_speed := 0.0

	## Height of the centre above the floor at rest.
	func rest_height() -> float:
		return 0.15

	func launch(origin: Vector3, drift: float, floor_y := -INF) -> void:
		age = 0.0
		gone = false
		_drift = drift
		_origin = origin
		_land = INF
		_hop = 0.0
		_hop_speed = 0.0
		_rest_y = -INF
		if is_finite(floor_y):
			_rest_y = floor_y + rest_height()
			_origin.y = maxf(origin.y, _rest_y)
			var fall := sqrt(POP_SPEED * POP_SPEED + 2.0 * GRAVITY * (_origin.y - _rest_y))
			_land = (POP_SPEED + fall) / GRAVITY
			_hop_speed = fall * BOUNCE
			_hop = 2.0 * _hop_speed / GRAVITY

	func settle_time() -> float:
		return _land + _hop

	func is_settled() -> bool:
		return age + EPS >= settle_time()

	## Physical centre, without the idle bob.
	func position() -> Vector3:
		var t := minf(age, settle_time())
		var at := _origin
		# Drift stops at the first landing; the bounce is straight up.
		at.x += _drift * minf(t, _land)
		if t < _land:
			at.y += POP_SPEED * t - 0.5 * GRAVITY * t * t
		else:
			var up := t - _land
			at.y = _rest_y + maxf(0.0, _hop_speed * up - 0.5 * GRAVITY * up * up)
		return at

	## Starts at zero and only rises, so the mesh never dips into the floor.
	func bob_offset() -> float:
		if not is_settled():
			return 0.0
		return BOB_HEIGHT * 0.5 * (1.0 - cos(TAU * (age - settle_time()) / BOB_PERIOD))

	func visual_position() -> Vector3:
		return position() + Vector3.UP * bob_offset()

	func yaw() -> float:
		return fposmod(age * 2.0, TAU)

	## Toy pop out of the pot: 0.3 to 1 with a small overshoot.
	func pop_scale() -> float:
		var t := clampf(age / POP_SCALE_TIME, 0.0, 1.0) - 1.0
		return 0.3 + 0.7 * (1.0 + t * t * (2.70158 * t + 1.70158))

	func is_invulnerable() -> bool:
		return age + EPS < POP_GRACE

	func time_left() -> float:
		return maxf(0.0, LIFETIME - age)

	## Blinks at 4 Hz for the last three seconds, 8 Hz for the last one.
	func is_blink_visible() -> bool:
		if gone:
			return false
		var left := time_left()
		if left > BLINK_TIME + EPS:
			return true
		var rate := 8.0 if left <= URGENT_TIME + EPS else 4.0
		var from := URGENT_TIME if left <= URGENT_TIME + EPS else BLINK_TIME
		return int(floor((from - left) * rate * 2.0 + EPS * 100.0)) % 2 == 1

	func tick(dt: float) -> void:
		if gone:
			return
		age += dt
		if age + EPS >= LIFETIME:
			gone = true
			expired.emit()

	## A strike destroys it, except during the pop.
	func hit() -> bool:
		if gone or is_invulnerable():
			return false
		gone = true
		return true

	func in_reach(body_center: Vector3) -> bool:
		var at := position()
		var near := body_center
		near.y = clampf(at.y, body_center.y - BODY_BELOW, body_center.y + BODY_ABOVE)
		return at.distance_to(near) <= RADIUS + EPS

	## Collector needs `health` and `chi`; `knocked_down` is honoured if present.
	## A fighter with nothing to gain leaves it for someone who does.
	func can_collect(collector: Object) -> bool:
		if gone or is_invulnerable() or not is_instance_valid(collector):
			return false
		if collector.get("knocked_down") == true or int(collector.get("health")) <= 0:
			return false
		return _room(collector) > 0 and amount > 0

	## Returns the HP or orbs granted; 0 leaves the pickup in place.
	func try_collect(collector: Object, body_center: Vector3) -> int:
		if not can_collect(collector) or not in_reach(body_center):
			return 0
		var granted := mini(amount, _room(collector))
		_grant(collector, granted)
		gone = true
		collected.emit(collector, granted)
		return granted

	func _room(_collector: Object) -> int:
		return 0

	func _grant(_collector: Object, _granted: int) -> void:
		pass


## Noodle carton that restores health.
class HealthPickup:
	extends Pickup

	func _room(collector: Object) -> int:
		return PotDropTable.MAX_HEALTH - int(collector.get("health"))

	func _grant(collector: Object, granted: int) -> void:
		collector.set("health", int(collector.get("health")) + granted)


## Small portable golden statue that refills the Chi orbs.
class ChiStatuePickup:
	extends Pickup
	const GLOW_GOLD := Color(1.0, 0.78, 0.25)
	const GLOW_GREEN := Color(0.55, 1.0, 0.35)
	const GLOW_PERIOD := 0.9

	func rest_height() -> float:
		return 0.18

	func glow_color() -> Color:
		return GLOW_GOLD.lerp(GLOW_GREEN, 0.5 - 0.5 * cos(TAU * age / GLOW_PERIOD))

	func glow_energy() -> float:
		return 1.2 + 0.5 * sin(TAU * age / GLOW_PERIOD)

	func _room(collector: Object) -> int:
		return PotDropTable.MAX_CHI - int(collector.get("chi"))

	func _grant(collector: Object, granted: int) -> void:
		collector.set("chi", int(collector.get("chi")) + granted)
