class_name BotBrain
extends RefCounted
## One controller per seat. No scene queries or physics writes. The Object
## passed to think implements the ActiveRagdollFighter input methods (or a
## kinematic double). Mode grabs go through the human mode input hook first.
const Profiles = preload("res://scripts/ai/bot_profiles.gd")
const Fish = preload("res://scripts/ai/bot_fish.gd")
const RATE := 30
const CHAINS := {
	"Plastic Fist": [&"kick", &"punch"],
	"Plastic Ram": [&"kick", &"kick", &"punch"],
	"Back Kick": [&"kick", &"kick", &"kick"],
	"Lob Kick": [&"punch", &"kick"],
	"Side Kick": [&"punch", &"punch", &"kick"],
	"Uppercut": [&"punch", &"punch", &"punch"],
}
const THREATS := [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"throw",
	&"firefly", &"lightning_ball", &"slam", &"dive"]
const RANGED := [&"throw", &"lightning_ball", &"firefly"]
# Prototype aiSharedSettings maxDistanceToStartBlock (50 units). Ranged
# commitments keep their existing reach, the ball or pot does the travelling.
const BLOCK_START := 5.0

var seat: int
var team: int
var role: StringName
var profile: Dictionary
var difficulty: int
var mode_input: Callable
var state: StringName = &"Observe"
var target := -1
var chain := ""
var decisions := 0
# Last controller sample, also used by the replay harness.
var move := 0.0
var running := false
var aim := Vector2.ZERO
var button: StringName = &""
var sweep := Vector2.ZERO
var pose := false
var release := false

var _rng := RandomNumberGenerator.new()
var _lone_orb := RandomNumberGenerator.new()
var _phase := 0
var _fish := Fish.new()
var _queue: Array[Dictionary] = []
var _seen: Dictionary
var _self: Dictionary
var _enemy: Dictionary
var _delta := Vector2.ZERO
var _side := 1.0
var _chain_index := 0
var _last_frame := 0.0
var _buffered := false
var _start_hp := 0
var _attack_at := 0
var _power_at := 0
var _guard_until := -10
var _cover := false
var _threat: StringName
var _jump_at := 0
var _strafe_until := 0
var _pause_until := 0
var _hop_at := 0
var _reach_error := 0.0
var _saw_down := false
var _contest_at := 0
var _prop_check := 0
var _seek_until := 0
var _armed_since := 0
var _weapon: StringName
var _held_since := 0
var _previous_action: StringName
# Per opponent seat: the live strike already perceived, [action, frame].
var _strikes := {}
# Pending block reactions, Vector2i(due decision, attacker seat).
var _reactions: Array[Vector2i] = []
var _live: Dictionary


func _init(seed_value: int, level: int, index: int, team_id := -1, job: StringName = &"auto") -> void:
	seat = index
	team = team_id
	role = job
	difficulty = level
	profile = Profiles.get_profile(level)
	_rng.seed = seed_value + 104729 * seat
	_lone_orb.seed = _rng.seed + 7919


func due(dt: float) -> bool:
	return _phase + RATE >= roundi(1.0 / dt)


func think(dt: float, me: Object, world: Dictionary) -> bool:
	var ticks_per_second := roundi(1.0 / dt)
	_phase += RATE
	if _phase < ticks_per_second:
		return false # sticks and held buttons persist on the fighter
	_phase -= ticks_per_second
	decisions += 1
	_self = world.fighters[seat]
	_sense(world)
	var latency := roundi(profile.reaction * RATE * _rng.randf_range(.88, 1.12))
	_queue.append({due=decisions + latency, world=world})
	while not _queue.is_empty() and _queue.front().due <= decisions:
		_seen = _queue.pop_front().world

	move = 0
	running = false
	pose = false
	release = false
	button = &""
	aim = Vector2.ZERO
	sweep = Vector2.ZERO
	if _weapon != _self.weapon:
		_weapon = _self.weapon
		_armed_since = decisions
		if _weapon == &"":
			# M 6118–6163. A throw frees the hand for another nearby
			# pickup after recovery. Leave a fumbled item alone longer.
			var retry := maxi(6, latency) if _self.action == &"throw" else RATE
			_prop_check = decisions + retry
			_seek_until = 0
	_decide()
	if _seen.get("goal", {}).has("basket"):
		_fish.check_route(self)
	_last_frame = _self.frame
	_previous_action = _self.action
	me.set_move(move, running)
	me.set_aim(aim)
	me.free_pose = pose
	if pose:
		me.pose_sticks = Vector2(120, -120)
	if release:
		me.release_action()
	if sweep != Vector2.ZERO:
		me.swing_prop(sweep, true)
	if button == &"consume":
		me.held_prop.consume()
	elif button != &"":
		if not mode_input.is_valid() or not mode_input.call(seat, button, aim):
			me.press(button, aim, button == &"guard")
	return true


func _ally(other: Dictionary) -> bool:
	return team >= 0 and other.team == team


func _select_target() -> void:
	var cost := INF
	var best := -1
	for other in _seen.fighters:
		if other.seat == seat or _ally(other) or other.health <= 0:
			continue
		# M 4260–4520. Prefer dropping to a rival below over running
		# across the whole arena to join an exchange on the far deck.
		var gap: Vector2 = other.pos - _self.pos
		if gap.y < 0:
			gap.y *= .70
		var score: float = gap.length() + .018 * other.health
		if other.seat == target:
			score -= .65
		if other.knocked_down or other.held:
			score += 1.0
		if other.objective:
			score -= 5.0
		if _seen.fighters.size() > 2:
			for nearby in _seen.fighters:
				if nearby.seat != seat and nearby.seat != other.seat and nearby.health > 0 \
						and nearby.pos.distance_squared_to(other.pos) < 1.8:
					score += 1.4
		if _seen.goal.has("basket") and _seen.goal.carrier >= 0:
			var carrier: Dictionary = _seen.fighters[_seen.goal.carrier]
			if other.seat == carrier.seat:
				score = -INF # keep chasing the carrier across a crowded floor
			elif carrier.seat != seat and _ally(carrier):
				score = other.pos.distance_squared_to(carrier.pos)
		if score < cost:
			best = other.seat
			cost = score
	if best != target:
		_saw_down = false
		chain = ""
		_threat = &""
	target = best
	if target >= 0:
		_enemy = _seen.fighters[target]
		_delta = _enemy.pos - _self.pos
		_side = signf(_delta.x) if absf(_delta.x) > .04 else float(_self.facing)


func _friendly_in_way() -> bool:
	if team < 0:
		return false
	for other in _seen.fighters:
		if other.seat == seat or not _ally(other) or other.health <= 0:
			continue
		var offset: Vector2 = other.pos - _self.pos
		if offset.x * _side > -.15 and offset.x * _side < absf(_delta.x) + .45 \
				and absf(offset.y) < 1.1:
			return true
	return false


func _decide() -> void:
	if _self.health <= 0 or _seen.is_empty():
		state = &"Observe"
		_strikes.clear()
		_reactions.clear()
		return
	if _self.held:
		if state != &"Escape":
			_held_since = decisions
		state = &"Escape"
		if decisions - _held_since >= roundi(profile.reaction * RATE) and decisions % 3 == 0:
			move = -1 if decisions % 2 else 1
			if _rng.randf() < profile.recovery:
				button = &"punch"
		return
	if _self.knocked_down or _self.stunned:
		state = &"Get up"
		_pause_until = 0
		_strafe_until = 0
		chain = ""
		_cover = false
		return
	if _self.carrying:
		state = &"Throw fighter"
		if _self.action != &"throw":
			var edge := 1 if _self.pos.x >= _seen.bounds.x * .5 + _seen.bounds.y * .5 else -1
			aim = Vector2(edge, .48).normalized()
			button = &"punch"
		return
	if _recover():
		if _self.guarding:
			release = true
		return
	if not _self.objective and _block():
		return
	_select_target()
	if target < 0:
		# Every rival is beaten and waiting to return. Pace instead of freezing.
		# Our own choice: no reference bot has been measured during this wait.
		# The ball that beat the last rival is often still on its way back.
		if _self.guarding:
			state = &"Guard"
			release = decisions >= _guard_until
			return
		if _self.action == &"" and _defend():
			return
		state = &"Wait"
		if not _self.airborne and _self.action == &"":
			move = 1 if (decisions / 36) % 2 == 0 else -1
			if not _supported(_self.pos.x + move * 1.5):
				move = -move if _supported(_self.pos.x - move * 1.5) else 0
		return
	aim = Vector2(_side, 0)
	if _self.guarding:
		state = &"Guard"
		release = decisions >= _guard_until or not _supported(_self.pos.x + _self.vel.x * .2)
		return
	if _self.action != &"":
		if _self.action in [&"punch", &"kick"] and chain != "":
			_follow_up()
		elif _self.action == &"firefly":
			aim = _delta.normalized() if state != &"Recover" else _inward()
		elif _self.action == &"meditate" and _delta.length() < 2:
			release = true
		return
	chain = ""
	var blocked := _friendly_in_way()
	if _seen.goal.has("basket"):
		_fish.play(self, blocked)
		return
	if _self.objective:
		_throw_ball(blocked)
		return
	if _defend():
		return
	if _objective(blocked):
		return
	if blocked:
		state = &"Flank"
		_travel(_delta, .3)
		_jump()
		return
	if _weapon != &"":
		_use_equipment()
		return
	# The hill and loose objectives already considered on-route pickups.
	# Limit a detour while pressuring an opposing carrier, too.
	if _seen.goal.is_empty():
		if _seek_equipment():
			return
	elif _seen.goal.get("carrier", -1) == target and _seek_equipment(_delta):
		return
	# One reaction to a fall, never a fresh roll every tick of a knockdown.
	var just_fell: bool = _enemy.knocked_down and not _saw_down
	_saw_down = _enemy.knocked_down
	if just_fell and not _self.airborne and _delta.length() < 3.6 and _rng.randf() < .23:
		state = &"Taunt"
		button = &"taunt"
		return
	_fight()


func _inward() -> Vector2:
	return Vector2(1 if _self.pos.x < (_seen.bounds.x + _seen.bounds.y) * .5 else -1, .65).normalized()


func _supported(x: float, platforms := []) -> bool:
	var decks: Array = _seen.platforms if platforms.is_empty() else platforms
	for deck: Vector3 in decks:
		if x >= deck.x and x <= deck.y and deck.z <= _self.pos.y + .1:
			return true
	var bounds: Vector2 = _seen.bounds if platforms.is_empty() else _live.bounds
	return decks.is_empty() and x >= bounds.x and x <= bounds.y


# A drop through a one-way deck needs a lower floor. Below the Ninja Hideout
# bridge there is only the pit, and below Whale Restaurant decks there is water.
func _floor_below() -> bool:
	for deck: Vector3 in _seen.platforms:
		if _self.pos.x >= deck.x and _self.pos.x <= deck.y and deck.z < _self.pos.y - 1.5:
			return true
	return false


func _recover() -> bool:
	var x: float = _self.pos.x
	var edge: float = clampf(x + _self.vel.x * .18, x - .95, x + .95)
	if minf(edge, x) < _seen.bounds.x + .32 or maxf(edge, x) > _seen.bounds.y - .32 or not _supported(x):
		state = &"Recover"
		aim = _inward()
		move = signf(aim.x)
		running = true
		# Firefly is the only save a bot can press. Jump does nothing in
		# free flight, and the air recovery after a throw is automatic.
		if _self.airborne and _self.vel.y < 0 and _self.chi > 0 and _self.pos.y < -.4 \
				and decisions >= _jump_at:
			if _rng.randf() < profile.recovery:
				button = &"firefly"
				# No second jump finishes the climb, so the dash must clear
				# the deck by itself.
				aim = Vector2(move, 1.2).normalized()
			else:
				_jump_at = decisions + 5
		return true
	if _seen.goal.has("sweeps"):
		return _fish.evade(self)
	for point: Vector2 in _seen.hazards:
		var offset: Vector2 = point - _self.pos
		if absf(offset.x) < 1.4 and absf(offset.y) < 1.05 and not _self.airborne:
			state = &"Evade hazard"
			move = -signf(offset.x)
			if not _supported(x + move * 1.2):
				move = signf(_inward().x)
			_jump()
			return true
	return false


func _jump(down := false) -> void:
	if decisions >= _jump_at:
		button = &"jump"
		aim = Vector2(move, -1 if down else 1).normalized()
		_jump_at = decisions + 10


func _travel(offset: Vector2, stop: float) -> void:
	var dx := absf(offset.x)
	var side := signf(offset.x)
	var drift: float = clampf(_self.vel.x * (.18 if _self.airborne else .06), -.85, .85)
	if absf(offset.x - drift) > stop:
		move = signf(offset.x - drift)
		running = dx > 2.1
		if not _supported(_self.pos.x + move * (.94 if running else .56)):
			if not _self.airborne and _supported(_self.pos.x + move * 2.0):
				_jump()
			else:
				move = 0
	if offset.y > 1.15 and dx < 3.8:
		if not _self.airborne:
			_jump()
	elif offset.y < -1.3 and not _self.airborne and dx < 2.2 and _floor_below():
		_jump(true)
	aim = Vector2(side, 0) if button == &"" else aim


# Perception runs every decision on the live picture, separate from the
# delayed reasoner (prototype timeBetweenPerceptionUpdates 0.0). Each new
# strike from an opponent facing this seat within reach schedules one block
# reaction, drawn from the tier's prototype range. No memory of earlier
# strikes, no prediction and no probability roll.
func _sense(world: Dictionary) -> void:
	_live = world
	if _self.health <= 0:
		_strikes.clear()
		_reactions.clear()
		return
	for other in world.fighters:
		if other.seat == seat or _ally(other) or other.health <= 0 or not _incoming(other):
			if _strikes.erase(other.seat):
				var dropped_seat: int = other.seat
				_reactions.assign(_reactions.filter(func(r: Vector2i) -> bool: return r.y != dropped_seat))
			continue
		var last: Array = _strikes.get(other.seat, [])
		if last.is_empty() or last[0] != other.action or other.frame < last[1]:
			var reaction: float = _rng.randf_range(profile.block.x, profile.block.y)
			_reactions.append(Vector2i(decisions + roundi(reaction * RATE), other.seat))
		_strikes[other.seat] = [other.action, other.frame]


func _incoming(other: Dictionary) -> bool:
	if other.action not in THREATS:
		return false
	var offset: Vector2 = _self.pos - other.pos
	if absf(offset.x) > .3 and signf(offset.x) != signf(other.facing):
		return false
	return other.action in RANGED or offset.length() <= BLOCK_START


# Raise guard once a reaction is due and its strike is still coming, then
# keep it pointed at the nearest live strike every decision (prototype
# timeBetweenBlockUpdates 0.0). Drop it as soon as nothing is incoming.
func _block() -> bool:
	var live_decks: Array = _live.platforms
	var live_bounds: Vector2 = _live.bounds
	if not _supported(_self.pos.x, live_decks) or not _supported(_self.pos.x + _self.vel.x * .2, live_decks) \
			or _self.pos.x < live_bounds.x + .32 or _self.pos.x > live_bounds.y - .32:
		return false
	var threat := -1
	var nearest := INF
	for other in _live.fighters:
		var gap: float = other.pos.distance_to(_self.pos)
		if _strikes.has(other.seat) and gap < nearest:
			threat = other.seat
			nearest = gap
	var pending: Array[Vector2i] = []
	var due := false
	for reaction in _reactions:
		if _strikes.has(reaction.y):
			pending.append(reaction)
			due = due or reaction.x <= decisions
	_reactions = pending
	if threat < 0:
		return false
	if not _self.guarding:
		if not due or _self.action != &"":
			return false # a reaction waits out the bot's own commitment
		button = &"guard"
		_reactions.assign(_reactions.filter(func(r: Vector2i) -> bool: return r.x > decisions))
	_guard_until = decisions
	state = &"Guard"
	aim = (_live.fighters[threat].pos - _self.pos).normalized()
	if aim.is_zero_approx():
		aim = Vector2(_self.facing, 0)
	return true


# Prototype aiSharedSettings / aiNPCSettings guard-bypass aim: steer high or
# low around the opponent's blocking direction (head factor 1.1, torso 1.2).
func _guard_bypass_aim() -> Vector2:
	var guard_dir: Vector2 = _enemy.get("guard_dir", Vector2.ZERO)
	var vertical := 0.52
	if guard_dir.y > .15:
		vertical = -0.52
	elif guard_dir.y >= -.15:
		vertical = -0.52 if _rng.randf() < (1.2 / 2.3) else 0.52
	return Vector2(_side, vertical).normalized()


func _defend() -> bool:
	var threat: StringName = &""
	if target >= 0 and _seen.mode == "Deathmatch" and not _self.airborne and not _enemy.knocked_down \
			and _delta.length() < 2.8 and _enemy.vel.x * _side < -2.0:
		# A visible rush sometimes draws an early shield. Waiting for a
		# delayed strike alone misses nearly every live startup.
		threat = &"rush"
	# A CPU expects its own ball back off a wall, so it follows that one without
	# the reaction delay and waits until the shield will meet it.
	var own: bool = _live.mode == "Dodgeball" and _live.goal.armed and _live.goal.get("thrower", -1) == seat
	var ball: Dictionary = _live.goal if own else _seen.goal
	if _seen.mode == "Dodgeball" and ball.armed:
		var offset: Vector2 = ball.pos - _self.pos
		var reach: float = maxf(1.5, ball.vel.length() * .3) if own else 8.0
		if offset.dot(ball.vel) < 0 and offset.length() < reach:
			threat = &"ball"
			aim = offset.normalized()
	var fresh := threat != &"" and threat != _threat
	_threat = threat
	if not _cover and not fresh:
		return false
	var cover := _cover
	_cover = false
	var chance: float = profile.guard * (.6 if threat == &"rush" else 1.0)
	if own and threat == &"ball":
		chance = profile.recovery
	if cover or _rng.randf() < chance:
		state = &"Guard"
		button = &"guard"
		_guard_until = decisions + _rng.randi_range(5, 12)
		return true
	if threat == &"ball" and _rng.randf() < profile.recovery:
		state = &"Dodge"
		_jump()
		return true
	return false


func _objective(blocked: bool) -> bool:
	var goal: Dictionary = _seen.goal
	if goal.is_empty():
		return false
	var offset: Vector2 = goal.pos - _self.pos
	if _seen.mode == "King of the Hill":
		offset.y += .79
		var on_hill: bool = absf(offset.x) <= goal.width * .42 and absf(offset.y) <= .35 and not _self.airborne
		if not blocked:
			if _weapon != &"":
				_use_equipment(Vector2.ZERO if on_hill else offset)
				return true
			if _seek_equipment(offset):
				return true
		# Sometimes stop to trade a blow on the way up.
		if _delta.length() < 1.15 and not _self.airborne and decisions >= maxi(_contest_at, _attack_at):
			_contest_at = decisions + 45
			if _rng.randf() < .30:
				return false
		if not on_hill:
			state = &"Contest"
			_travel(offset, .28)
			return true
		var rival: Vector2 = _enemy.pos - goal.pos
		var contested: bool = absf(rival.x) < goal.width * .5 and absf(rival.y - .79) < .35
		if not contested and _delta.length() > 1.65:
			state = &"Hold hill"
			pose = true
			return true
		return false
	if goal.carrier >= 0 or goal.armed:
		return false
	state = &"Chase ball"
	if _weapon != &"":
		if offset.length() <= 1.85 or blocked:
			button = &"grab" # free the hand before trying the mode grab
		else:
			_use_equipment(offset)
	elif offset.length() <= 1.18:
		aim = offset.normalized()
		button = &"grab"
	elif not blocked and offset.length() > 2.6 and _seek_equipment(offset):
		return true
	else:
		_travel(offset, .35)
	return true


func _throw_ball(blocked: bool) -> void:
	state = &"Throw ball"
	if blocked:
		_jump()
		return
	var lead := _delta + Vector2(_enemy.vel.x, 0).limit_length(4) * .1
	lead.y += .015 * lead.x * lead.x - .05 * absf(lead.x)
	aim = _scatter(lead)
	button = &"punch"


# A finite route belongs to the objective. Keep moving that way while
# carrying, and never chase a rival off a scoring strip for a sweep.
func _use_equipment(route := Vector2.INF) -> void:
	var age := decisions - _armed_since
	if _weapon == &"noodles" and _self.health < 100:
		state = &"Eat noodles"
		button = &"consume"
		return
	var melee := _weapon in [&"staff", &"nunchaku", &"fish"]
	var reach := 2.0 if _weapon == &"staff" else 1.45
	var distance := _delta.length()
	if melee and distance <= reach and age < 2 * RATE:
		state = &"Sweep"
		if route.is_finite():
			_travel(route, .28)
		else:
			_travel(_delta, 1.1 if _weapon == &"staff" else .65)
		sweep = Vector2(_side, sin((decisions + seat * 5) * .45)).normalized()
		return
	# Try to close for a swing before giving up on it. A long carry
	# ends even if the rival stays out of reach on another level.
	if (melee and age < 45) or (age < RATE and distance > 6.5 and _weapon != &"shuriken"):
		state = &"Close armed"
		if route.is_finite():
			_travel(route, .28)
		else:
			_travel(_delta, .6)
		return
	if age >= RATE and _rng.randf() < profile.hesitate:
		state = &"Drop prop"
		button = &"grab"
		return
	state = &"Throw prop"
	var arc := .036
	match _weapon:
		&"shuriken": arc = .009
		&"crate": arc = .068
		&"noodles", &"nunchaku", &"fish": arc = .05
	aim = _scatter(_delta + Vector2(0, arc * _delta.x * _delta.x))
	button = &"punch"
	_cover = _rng.randf() < profile.guard


func _safe_pickup(point: Vector2) -> bool:
	var start: Vector2 = _self.pos
	if point.x < _seen.bounds.x + .8 or point.x > _seen.bounds.y - .8:
		return false
	# A nearby XY position can be in the water, between decks, or on
	# the far side of a hole. Require a landing and a supported approach.
	var landing := false
	for deck: Vector3 in _seen.platforms:
		if point.x >= deck.x and point.x <= deck.y and point.y - deck.z > -.35 and point.y - deck.z < .85:
			landing = true
			break
	if not landing:
		return false
	for step in range(1, 9):
		if not _supported(lerpf(start.x, point.x, step / 8.0)):
			return false
	for hazard: Vector2 in _seen.hazards:
		var closest := Geometry2D.get_closest_point_to_segment(hazard, start, point + Vector2.UP * .55)
		if closest.distance_squared_to(hazard) < 2.25:
			return false
	return true


func _seek_equipment(route := Vector2.INF) -> bool:
	if _seen.props.is_empty() or _delta.length() < 1.05:
		return false
	if decisions >= _prop_check:
		_prop_check = decisions + 24
		if _rng.randf() < profile.props:
			_seek_until = decisions + 36
			_prop_check = _seek_until + 15
	if decisions >= _seek_until:
		return false
	var nearest := Vector2.INF
	# BotWorld sorts equal-distance candidates by position, kind, velocity.
	for prop in _seen.props:
		if prop.kind == &"chi_statue": # Village's fixed charm, collected on contact
			continue
		var offset: Vector2 = prop.pos - _self.pos
		if prop.vel.length_squared() >= 16 or offset.length_squared() > 13:
			continue
		if offset.length_squared() >= nearest.length_squared() or not _safe_pickup(prop.pos):
			continue
		if route.is_finite():
			# Only pick up in passing. No backtracking or extra climb.
			if absf(offset.x) > 1.65 or absf(offset.y) > 1.05 or offset.x * signf(route.x) < -.35:
				continue
			if _seen.mode == "King of the Hill" and absf(route.x) <= _seen.goal.width * .42 \
					and absf(prop.pos.x - _seen.goal.pos.x) > _seen.goal.width * .42:
				continue
		nearest = offset
	if not nearest.is_finite():
		return false
	state = &"Pick up"
	if absf(nearest.x) < .92 and nearest.y > -1.0 and nearest.y < .6:
		aim = nearest.normalized()
		button = &"grab"
		_prop_check = decisions + 24
		_seek_until = 0
	else:
		# Aim the hips above the object, including a jump to a higher deck.
		_travel(nearest + Vector2.UP * .55, .45)
	return true


func _scatter(direction: Vector2) -> Vector2:
	var error: float = (1.0 - profile.accuracy) * .95
	return direction.normalized().rotated(_rng.randf_range(-error, error))


func _fight() -> void:
	var dx := absf(_delta.x)
	var distance := _delta.length()
	if decisions >= _strafe_until and decisions < _pause_until and not _self.airborne:
		state = &"Stance"
		return
	if decisions < _strafe_until:
		state = &"Retreat"
		if _supported(_self.pos.x - _side * .8):
			move = -_side
		return
	if _self.chi > 0 and decisions >= _power_at:
		_power_at = decisions + _rng.randi_range(76, 132)
		if _self.health <= 35 and distance > 4 and not _self.airborne:
			state = &"Meditate"
			button = &"meditate"
			return
		# Reference pays 0.30 orb per hit, so two orbs are rare in a short bout.
		# Now and then spend a lone one on Firefly, the one-orb attack. The
		# separate stream leaves every other choice of a seeded bot as it was.
		if _self.chi == 1 and distance > 2.1 and distance <= 4.2 \
				and _lone_orb.randf() < .06 and _supported(_self.pos.x + _side * 3.9):
			state = &"Firefly"
			aim = _scatter(_delta)
			button = &"firefly"
			return
		if _self.chi >= 2 and _rng.randf() < .30:
			if distance > 4.2:
				state = &"Lightning"
				aim = _scatter(_delta)
				button = &"lightning_ball"
				return
			if distance > 2.1 and _supported(_self.pos.x + _side * 3.9):
				state = &"Firefly"
				aim = _scatter(_delta)
				button = &"firefly"
				return
			if _enemy.guarding and not _self.airborne:
				state = &"Slam"
				button = &"slam"
				return
	# Reconsider a jump only occasionally. Keep the stick engaged during
	# ascent so a flat deck can also produce a descending attack.
	if not _self.airborne and dx > 1.65 and dx < 4.8 and absf(_delta.y) < .9 and decisions >= _hop_at:
		_hop_at = decisions + _rng.randi_range(47, 94)
		if _supported(_self.pos.x + _side * 2.7) and _rng.randf() < .18:
			state = &"Leap"
			move = _side
			_jump()
			return
	var upper: float = profile.band.y + _reach_error
	# Intercept an approaching rival during startup instead of chasing
	# their old position all the way through a cross-over.
	var closing: float = clampf(-_enemy.vel.x * _side, 0, 5)
	upper += closing * .08 * profile.accuracy
	var descending: bool = _self.airborne and _self.vel.y < 0 and _delta.y < 0
	if dx > upper or absf(_delta.y) > (1.85 if descending else 1.05):
		state = &"Approach"
		var offset := _delta
		if _enemy.airborne and not _self.airborne and _delta.y > 0 and decisions < _hop_at:
			offset.y = 0
		_travel(offset, profile.band.x)
		return
	if decisions < _attack_at:
		state = &"Space"
		if dx < profile.band.x and _supported(_self.pos.x - _side * .8):
			move = -_side * .42
		return
	# Hold one spacing judgement through this exchange. Re-rolling every
	# frame would turn even a bad estimate into near-perfect tracking.
	_reach_error = _rng.randf_range(-.23, .60) * (1.0 - profile.accuracy)
	_attack_at = decisions + _rng.randi_range(profile.pace.x, profile.pace.y)
	if not _self.airborne and (_rng.randf() < profile.hesitate or (_self.health < 32 and _rng.randf() < .28)):
		# Don't spend a whole attack cooldown standing still. Step back,
		# sometimes simply hesitate, then give the other player an opening.
		if _rng.randf() < .58:
			_strafe_until = decisions + _rng.randi_range(4, 9)
		_pause_until = maxi(_strafe_until, decisions) + _rng.randi_range(5, 14)
		_attack_at = _pause_until
		state = &"Feint"
		return
	if _self.airborne or (_enemy.airborne and _delta.y > .3):
		state = &"Aerial" if _self.airborne else &"Anti-air"
		aim = _scatter(_delta)
		button = &"heavy_punch"
		if _self.airborne:
			button = &"kick" if _rng.randf() < .66 else &"punch"
		return
	if dx < .98 and _rng.randf() < profile.grab * (3 if _enemy.guarding else .55):
		state = &"Grab"
		button = &"grab"
		return
	var strike_aim := Vector2(_side, clampf(_delta.y, -.26, .35))
	if _enemy.guarding and _enemy.has("guard_dir"):
		strike_aim = _guard_bypass_aim()
	aim = _scatter(strike_aim)
	if _rng.randf() < .22:
		state = &"Heavy"
		button = &"heavy_kick" if _rng.randf() < .5 else &"heavy_punch"
		return
	state = &"Combo"
	chain = CHAINS.keys()[_rng.randi_range(0, CHAINS.size() - 1)]
	_chain_index = 0
	_buffered = false
	_start_hp = _enemy.health
	button = CHAINS[chain][0]


func _follow_up() -> void:
	if _buffered and (_self.frame < _last_frame or _self.action != _previous_action):
		_buffered = false
		_chain_index += 1
	var inputs: Array = CHAINS[chain]
	if _buffered or _chain_index + 1 >= mini(profile.combo, inputs.size()) or _self.frame < 12:
		return
	# Use HUD damage or apparent overlap. Only the fighter can confirm a
	# real hit and advance the buffered link.
	if _enemy.health >= _start_hp and _delta.length() > 1.25:
		return
	if _rng.randf() < profile.confirm and not _friendly_in_way():
		button = inputs[_chain_index + 1]
		_buffered = true
		_start_hp = _enemy.health
	else:
		chain = ""
