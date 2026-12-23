extends RefCounted
## One per brain. Uses the same delayed observation, seeded rolls and controls
## as combat. The mode alone decides catches, disarms and basket crossings.
const WINDUP := 8.0 / 60
var _anchor := Vector2.INF
var _stuck := 0
var _carry := 0
var _pass_at := 0


func play(b: BotBrain, blocked: bool) -> void:
	var goal: Dictionary = b._seen.goal
	if b._self.objective:
		_carry_fish(b, goal)
		return
	if goal.carrier < 0 or goal.carrier == b.seat:
		_chase(b, goal, blocked)
		return
	var carrier: Dictionary = b._seen.fighters[goal.carrier]
	var support := b._ally(carrier)
	if b._defend():
		return
	if support and (blocked or b._delta.length() > 1.35):
		# Meet a pursuer between them and our teammate. With nobody
		# close, run ahead into space where a pass can reach us.
		var threat: Vector2 = b._enemy.pos - carrier.pos
		var route: Vector2 = goal.basket - carrier.pos
		var spot: Vector2 = carrier.pos + Vector2(clampf(route.x, -4, 4), 0)
		if threat.length() < 3.6:
			spot = carrier.pos + threat * .65
		b.state = &"Screen" if threat.length() < 3.6 else &"Receive"
		b._travel(spot - b._self.pos, .45)
		if blocked and absf(b._delta.x) < 1.7:
			b._jump()
		return
	if b._weapon != &"":
		b._use_equipment(b._delta)
		return
	if blocked:
		b.state = &"Flank"
		b._travel(b._delta, .35)
		b._jump()
		return
	# Cut across the carrier's run. An actual hit or grapple can force a
	# disarm, at which point the loose fish takes priority on the next read.
	b.state = &"Screen" if support else &"Intercept"
	if b._delta.length() > 1.22 or b.decisions < b._attack_at:
		var lead: float = clampf(b._enemy.vel.x * b.profile.reaction, -1.6, 1.6)
		b._travel(b._delta + Vector2(lead, 0), .48)
		return
	b._attack_at = b.decisions + b._rng.randi_range(b.profile.pace.x, b.profile.pace.y)
	b.aim = b._scatter(Vector2(b._side, clampf(b._delta.y, -.35, .35)))
	if not b._self.airborne and b._rng.randf() < 2 * b.profile.grab:
		b.button = &"grab"
	else:
		b.button = &"kick" if b._rng.randf() < .5 else &"punch"


func _chase(b: BotBrain, goal: Dictionary, blocked: bool) -> void:
	b.state = &"Chase fish"
	var offset: Vector2 = goal.pos - b._self.pos
	var incoming: bool = goal.vel.length() > 2 and goal.vel.dot(offset) < 0
	if b._weapon != &"":
		if offset.length() <= 1.85 or blocked:
			b.button = &"grab" # release equipment first
		else:
			b._use_equipment(offset)
		return
	# Leave our own shot alone, including a teammate's scoring lob.
	var last: int = goal.get("thrower", -1)
	var friendly := last >= 0 and (last == b.seat or b._ally(b._seen.fighters[last]))
	var catchable: bool = not friendly or goal.vel.length() < 3 or (last != b.seat and absf(goal.vel.x) > 6)
	if incoming and goal.vel.length() > 5:
		# Lead a moving pass for at most one reaction interval. Floor
		# bounces and sail deflections can still fool a late receiver.
		var dt: float = minf(b.profile.reaction, .32)
		var prediction: Vector2 = offset + goal.vel * dt
		prediction.y -= .5 * goal.get("gravity", 21.79) * dt * dt
		if prediction.length() < offset.length():
			offset = prediction
	if catchable and offset.length() <= 1.18:
		b.aim = offset.normalized()
		b.button = &"grab"
		return
	if not blocked and offset.length() > 2.6 and b._seek_equipment(offset):
		return
	if goal.vel.y > 5 and not incoming:
		offset.y = 0 # stay under a rising shot instead of jumping after it
	b._travel(offset, .28)


# Solve flight time for a given speed. Use the long arc to come down
# through an upright mouth, the short arc for side goals, dunks and passes.
static func _aim(gap: Vector2, goal: Dictionary, lob: bool) -> Vector2:
	var speed: float = goal.get("speed", 15.0)
	var gravity: float = goal.get("gravity", 21.79)
	var k := speed * speed - gravity * gap.y
	var discriminant := k * k - gravity * gravity * gap.length_squared()
	if discriminant < 0 or k <= 0:
		return Vector2.ZERO
	var root := sqrt(discriminant)
	var t := sqrt(2 * (k + root)) / gravity if lob else sqrt(2 * gap.length_squared() / (k + root))
	return (gap + Vector2(0, .5 * gravity * t * t)).normalized()


func _pass(b: BotBrain, goal: Dictionary, distance: float) -> bool:
	if b.team < 0 or distance < 5 or b.decisions < _pass_at:
		return false
	_pass_at = b.decisions + 9
	# Snapshots are in absolute seat order. A tie keeps the earlier seat.
	var best := distance - 1.8
	var aim := Vector2.ZERO
	for mate in b._seen.fighters:
		if mate.seat == b.seat or not b._ally(mate) or mate.health <= 0 or mate.held \
				or mate.knocked_down or mate.stunned or mate.weapon != &"" or mate.carrying:
			continue
		var ahead: float = mate.pos.distance_to(goal.basket)
		var gap: Vector2 = mate.pos - b._self.pos
		if ahead >= best or absf(gap.x) < 3 or gap.length() > 8:
			continue
		var open := true
		for rival in b._seen.fighters:
			if not b._ally(rival) and rival.pos.distance_to(mate.pos) < 1.7:
				open = false
		if not open:
			continue
		gap.x += clampf(mate.vel.x * .18, -.9, .9) - .7 * signf(gap.x)
		var arc := _aim(gap - Vector2(0, .65), goal, false)
		if arc != Vector2.ZERO:
			best = ahead
			aim = arc
	if aim == Vector2.ZERO or b._rng.randf() > b.profile.accuracy * .68:
		return false
	b.state = &"Pass fish"
	b.button = &"punch"
	b.aim = aim.rotated(b._rng.randf_range(-.15, .15) * (1 - b.profile.accuracy))
	return true


func _carry_fish(b: BotBrain, goal: Dictionary) -> void:
	b.state = &"Carry fish"
	var gap: Vector2 = goal.basket - b._self.pos
	var dx := absf(gap.x)
	var side := signf(gap.x)
	var drift: Vector2 = b._self.vel * WINDUP
	drift.x *= .7 if b._self.airborne else .35
	drift.y = drift.y - .25 if b._self.airborne else 0.0
	# Estimate the forward hand at the fighter's release tick.
	var shot := gap - drift - Vector2(.68 * side, .76)
	var low := shot.y < -.45 and dx < 3.6
	var ready: bool = gap.x > 1.65 and gap.x < 7.3 if goal.side else dx < 2.65
	# A shelf above a bowl (Forest) catches descending lobs. Jump to
	# finish below the shelf, or drop through it after a rebound.
	var ceiling := INF
	if not goal.side:
		for deck: Vector3 in b._seen.platforms:
			if deck.x <= goal.basket.x and deck.y >= goal.basket.x and deck.z > goal.basket.y:
				ceiling = minf(ceiling, deck.z)
		if ceiling < goal.basket.y + 4:
			ready = ready and low and goal.basket.y - shot.y < ceiling + .2
	var lob: bool = not goal.side and not low
	var arc := _aim(shot, goal, lob)
	if ready and arc != Vector2.ZERO:
		# Scatter the landing, not the button timing. A steep shot should
		# not reverse the throwing arm for a few cm of aim correction.
		var error: float = b._rng.randf_range(-1, 1) * (1 - b.profile.accuracy)
		arc = arc.rotated(error * (.14 if lob else .36))
		if arc.x * side < .012:
			arc.x = side * .012
		b.state = &"Shoot fish"
		b.button = &"punch"
		b.aim = arc.normalized()
		return
	if _pass(b, goal, gap.length()):
		return
	if _carry >= 4 * b.RATE:
		# A blocked route must end too. Toss back into play toward
		# the open side instead of walking into a wall indefinitely.
		b.state = &"Clear fish"
		b.aim = arc if arc != Vector2.ZERO else Vector2(side, 1).normalized()
		b.button = &"punch"
		return
	var route := gap
	if goal.side:
		route.x -= 4.0
	if ceiling < INF and b._self.pos.y > ceiling:
		route.y = -2
	b._travel(route, .4)
	if not b._self.airborne and b.button == &"" and b._delta.length() < 2.25 \
			and b.decisions >= b._hop_at and b._supported(b._self.pos.x + b.move * 1.5):
		b._hop_at = b.decisions + 24
		if b._rng.randf() < b.profile.recovery:
			b._jump()


func check_route(b: BotBrain) -> void:
	_carry = _carry + 1 if b._self.objective else 0
	if b._self.pos.distance_to(_anchor) > .38 or b._self.action != &"" or b._self.stunned or b._self.knocked_down:
		_anchor = b._self.pos
		_stuck = 0
		return
	_stuck += 1
	if _stuck >= b.RATE and b.button == &"" and not b._self.held:
		_stuck = 0
		b.state = &"Reposition"
		b.move = signf(b._inward().x)
		b._jump()
