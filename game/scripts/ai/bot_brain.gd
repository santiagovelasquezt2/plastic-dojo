class_name BotBrain
extends RefCounted
## One controller per seat. No scene queries or physics writes. The Object
## passed to think implements the ActiveRagdollFighter input methods (or a
## kinematic double). Mode grabs go through the human mode input hook first.
const Profiles = preload("res://scripts/ai/bot_profiles.gd")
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
var _phase := 0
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
var _seek_prop := false
var _held_since := 0
var _previous_action: StringName


func _init(seed_value: int, level: int, index: int, team_id := -1, job: StringName = &"auto") -> void:
	seat = index
	team = team_id
	role = job
	difficulty = level
	profile = Profiles.get_profile(level)
	_rng.seed = seed_value + 104729 * seat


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
	_decide()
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
	if button != &"":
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
	_select_target()
	if target < 0:
		state = &"Wait"
		release = _self.guarding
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
	if _recover():
		return
	var blocked := _friendly_in_way()
	if _self.objective:
		_shoot(blocked)
		return
	if _defend():
		return
	if _objective():
		return
	if blocked:
		state = &"Flank"
		_travel(_delta, .3)
		_jump()
		return
	if _equipment():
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


func _supported(x: float) -> bool:
	for deck: Vector3 in _seen.platforms:
		if x >= deck.x and x <= deck.y and deck.z <= _self.pos.y + .1:
			return true
	return _seen.platforms.is_empty() and x >= _seen.bounds.x and x <= _seen.bounds.y


func _recover() -> bool:
	var x: float = _self.pos.x
	var edge: float = clampf(x + _self.vel.x * .18, x - .95, x + .95)
	if minf(edge, x) < _seen.bounds.x + .32 or maxf(edge, x) > _seen.bounds.y - .32 or not _supported(x):
		state = &"Recover"
		aim = _inward()
		move = signf(aim.x)
		running = true
		if _self.airborne and _self.vel.y < 0 and decisions >= _jump_at:
			if _rng.randf() < profile.recovery:
				if _self.chi > 0 and _self.pos.y < -.4:
					button = &"firefly"
				else:
					_jump() # human jump automatically wall-kicks or double jumps
			else:
				_jump_at = decisions + 5
		return true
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
		if not _self.airborne or (_self.vel.y < 0 and _rng.randf() < profile.recovery):
			_jump()
	elif offset.y < -1.3 and not _self.airborne and dx < 2.2:
		_jump(true)
	aim = Vector2(side, 0) if button == &"" else aim


func _defend() -> bool:
	var threat: StringName = &""
	if _enemy.action in THREATS and (_delta.length() < 2.25 or _enemy.action in [&"throw", &"lightning_ball", &"firefly"]):
		threat = _enemy.action
	elif _seen.mode == "Deathmatch" and not _self.airborne and not _enemy.knocked_down \
			and _delta.length() < 2.8 and _enemy.vel.x * _side < -2.0:
		# A visible rush sometimes draws an early shield. Waiting for a
		# delayed strike alone misses nearly every live startup.
		threat = &"rush"
	if _seen.mode == "Dodgeball" and _seen.goal.armed:
		var offset: Vector2 = _seen.goal.pos - _self.pos
		if offset.dot(_seen.goal.vel) < 0 and offset.length() < 8:
			threat = &"ball"
			aim = offset.normalized()
	var fresh := threat != &"" and threat != _threat
	_threat = threat
	if not _cover and not fresh:
		return false
	var cover := _cover
	_cover = false
	# Leave an opening even if another delayed attack arrives just as
	# the shield drops. Otherwise short holds can chain indefinitely.
	if decisions < _guard_until + 9:
		return false
	var chance: float = profile.guard * (.6 if threat == &"rush" else 1.0)
	if cover or _rng.randf() < chance:
		state = &"Guard"
		button = &"guard"
		_guard_until = decisions + _rng.randi_range(5, 12)
		return true
	if threat in [&"throw", &"ball"] and _rng.randf() < profile.recovery:
		state = &"Dodge"
		_jump()
		return true
	return false


func _objective() -> bool:
	var goal: Dictionary = _seen.goal
	if goal.is_empty():
		return false
	var offset: Vector2 = goal.pos - _self.pos
	if _seen.mode == "King of the Hill":
		# Sometimes stop to trade a blow on the way up.
		if _delta.length() < 1.15 and not _self.airborne and decisions >= maxi(_contest_at, _attack_at):
			_contest_at = decisions + 45
			if _rng.randf() < .30:
				return false
		offset.y += .79
		if absf(offset.x) > goal.width * .42 or absf(offset.y) > .35 or _self.airborne:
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
	if goal.carrier >= 0:
		if _ally(_seen.fighters[goal.carrier]) and goal.has("basket") and _delta.length() > 1.3:
			state = &"Defend basket"
			_travel(goal.basket - _self.pos, .8)
			return true
		return false # pressure their carrier or screen for ours
	if goal.armed or (goal.has("basket") and goal.vel.length() > 6):
		return false
	if role == &"defender" and goal.has("basket") and offset.length() > 3:
		state = &"Defend basket"
		_travel(goal.basket - _self.pos, .85)
		return true
	state = &"Chase fish" if goal.has("basket") else &"Chase ball"
	if _self.weapon != &"":
		button = &"grab" # drop the weapon before taking a mode object
	elif offset.length() <= 1.18:
		aim = offset.normalized()
		button = &"grab"
	else:
		_travel(offset, .35)
	return true


func _shoot(blocked: bool) -> void:
	var goal: Dictionary = _seen.goal
	if goal.has("basket"):
		state = &"Carry fish"
		var gap: Vector2 = goal.basket - _self.pos
		# The hand reaches about .9 m forward on release. Shoot through
		# an upright rim on the descending leg or directly into a side rim.
		if goal.side:
			if gap.x > 4.0 or gap.y > 1.7 or gap.y < -1.6:
				_travel(gap - Vector2(2.6, 0), .4)
				return
			aim = Vector2(maxf(.35, gap.x - .8), gap.y + .045 * gap.x * gap.x).normalized()
		else:
			if absf(gap.x) > 1.45 or gap.y > 4.65:
				_travel(gap, .65)
				return
			# Turning the throw also changes the releasing hand. A slight
			# tilt faces the rim without overshooting it on the way down.
			var tilt := .016 * signf(gap.x) if gap.x * _self.facing < -.12 else 0.0
			aim = Vector2(tilt, 1).normalized()
		state = &"Shoot fish"
	else:
		state = &"Throw ball"
		if blocked:
			_jump()
			return
		var lead := _delta + Vector2(_enemy.vel.x, 0).limit_length(4) * .1
		lead.y += .015 * lead.x * lead.x - .05 * absf(lead.x)
		aim = _scatter(lead)
	button = &"punch"


func _equipment() -> bool:
	if _self.weapon != &"":
		var melee: bool = _self.weapon in [&"staff", &"nunchaku", &"fish"]
		if melee and _delta.length() < 2.0:
			state = &"Sweep"
			_travel(_delta, 1.1 if _self.weapon == &"staff" else .65)
			sweep = Vector2(_side, sin((decisions + seat * 5) * .45)).normalized()
		elif (melee or _delta.length() > 6.5) and _self.weapon != &"shuriken":
			state = &"Close armed"
			_travel(_delta, .6)
		else:
			state = &"Throw prop"
			aim = _scatter(_delta + Vector2(0, .036 * _delta.x * _delta.x))
			button = &"punch"
			_cover = _rng.randf() < profile.guard
		return true
	if _seen.props.is_empty() or _delta.length() < 1.05:
		return false
	if decisions >= _prop_check:
		_prop_check = decisions + 24
		_seek_prop = _rng.randf() < profile.props
	if not _seek_prop:
		return false
	var nearest := Vector2.INF
	for prop in _seen.props:
		var offset: Vector2 = prop.pos - _self.pos
		if prop.vel.length() < 4 and absf(offset.y) < 1.1 and _supported(prop.pos.x) \
				and offset.length_squared() < nearest.length_squared():
			nearest = offset
	if nearest.length_squared() > 12:
		return false
	state = &"Pick up"
	if absf(nearest.x) < .92:
		aim = nearest.normalized()
		button = &"grab"
		_seek_prop = false
	else:
		_travel(nearest, .5)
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
	aim = _scatter(Vector2(_side, clampf(_delta.y, -.26, .35)))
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
