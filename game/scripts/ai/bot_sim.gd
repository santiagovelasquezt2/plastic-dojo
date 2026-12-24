class_name BotSim
extends RefCounted
## A small contact model for statistical controller checks. Motion, contacts
## and mode scoring advance at 30 Hz. Only the controllers see the requested
## input rate. No difficulty-dependent damage, reach, cooldown or movement.
const Brain = preload("res://scripts/ai/bot_brain.gd")
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const DT := 1.0 / Brain.RATE
const EDGE := 6.0
const FLOOR := .8
const DAMAGE := {&"punch":6, &"kick":8, &"heavy_punch":12, &"heavy_kick":14,
	&"slam":10, &"firefly":16, &"lightning_ball":16, &"sweep":10, &"throw":12}
const STRIKES := [&"punch", &"kick", &"heavy_punch", &"heavy_kick"]
var actors: Array[Pawn] = []
var controllers: Array[Brain] = []
var mode: String
var goal := {}
var props := []
var projectile := -1
var points := PackedInt32Array()
var stalls := 0
var suicides := 0
var bad_targets := 0
var digest := 0
var ticks := 0
var _hits := []


class Pawn:
	var seat: int
	var team: int
	var pos: Vector2
	var vel := Vector2.ZERO
	var facing: int
	var hp := 100
	var chi := 1
	var stun := 0
	var air := false
	var double := false
	var action: StringName
	var frame := 0
	var window: Vector3i
	var direction := Vector2.RIGHT
	var intent := 0.0
	var hit := false
	var link := 0
	var combo_id: StringName = &""
	var buffered: StringName
	var extended := false
	var captive := -1
	var held := -1
	var escape := 0
	var weapon: StringName
	var objective := false
	var free_pose := false
	var pose_sticks := Vector2.ZERO
	var idle := 0
	var last_hit := -1000
	var damage := 0
	# Counts are in 30 Hz decisions, independent of input substeps.
	var samples := 0
	var idle_ticks := 0
	var guard_ticks := 0
	var longest_guard := 0
	var guard_run := 0
	var first_response := 0
	var strikes := 0
	var whiffs := 0
	var actions := {}

	func record(brain: Brain) -> void:
		samples += 1
		if not first_response and brain.state != &"Observe":
			first_response = samples - 1
		if idle > 0:
			idle_ticks += 1
		if action == &"guard":
			guard_ticks += 1
			guard_run += 1
			longest_guard = maxi(longest_guard, guard_run)
		else:
			guard_run = 0
		if frame == 0 and action != &"":
			actions[action] = actions.get(action, 0) + 1
		if brain.button == &"jump":
			actions[&"jump"] = actions.get(&"jump", 0) + 1


	func _init(i: int, side: int, x: float) -> void:
		seat = i
		team = side
		pos = Vector2(x, FLOOR)
		facing = -1 if x > 0 else 1

	func observe() -> Dictionary:
		return {seat=seat, team=team, pos=pos, vel=vel, facing=facing, health=hp, chi=chi,
			airborne=air, action=action, frame=frame, guarding=action == &"guard" and frame < 5,
			guard_dir=direction if action == &"guard" and frame < 5 else Vector2.ZERO,
			held=held >= 0, carrying=captive >= 0, objective=objective, weapon=weapon,
			stunned=stun > 0, knocked_down=stun >= 8}

	func set_move(axis: float, run: bool) -> void:
		if held >= 0 and axis * intent < 0:
			escape += 1
		intent = axis * (Fighter.RUN if run else Fighter.WALK)

	func set_aim(value: Vector2) -> void:
		if action == &"guard" and not value.is_zero_approx():
			direction = value

	func release_action() -> void:
		if action == &"guard" and frame < 5:
			frame = 5

	func swing_prop(value: Vector2, _turn: bool) -> void:
		if action == &"":
			action = &"sweep"
			window = Vector3i(3, 6, 12)
			direction = value
			frame = 0
			hit = false

	func press(key: StringName, value: Vector2, _hold: bool) -> void:
		if held >= 0:
			escape += 1
			return
		if stun > 0 or hp == 0:
			return
		if key == &"punch" and (captive >= 0 or objective or weapon != &""):
			key = &"throw"
		if action in [&"punch", &"kick"] and key in [&"punch", &"kick"] and frame >= window.x:
			buffered = key
			return
		if action != &"" and not (action == &"grab" and key == &"throw" and captive >= 0):
			return
		if key == &"jump":
			if (not air and value.y >= 0) or (air and not double and vel.y < 0):
				double = air
				vel.y = Fighter.UP_G * Fighter.RISE
				air = true
			return
		if key in [&"slam", &"lightning_ball", &"firefly", &"meditate"]:
			if chi <= 0:
				return
			chi -= 1
		action = key
		if absf(value.x) > .01:
			facing = int(signf(value.x))
		direction = Vector2(facing, 0) if value.is_zero_approx() else value
		frame = 0
		link = 0
		buffered = &""
		extended = key == &"kick"
		combo_id = Fighter.ComboTree.opener(key).id if key in [&"punch", &"kick"] else &""
		hit = false
		window = Fighter.WINDOWS[key]
		if action == &"throw" and captive < 0:
			window = Vector3i(8, 1, 24)

	func advance() -> void:
		if action == &"" or (action == &"guard" and frame >= 3 and frame < 5):
			return
		# Count completed active windows. A blocked strike made contact.
		if action in STRIKES and frame < window.x + window.y and frame + 2 >= window.x + window.y:
			strikes += 1
			if not hit:
				whiffs += 1
		frame += 2
		var node := Fighter.ComboTree.get_move(combo_id)
		var edge := node.edge_for(buffered) if node and buffered != &"" else null
		if hit and edge != null and frame >= edge.link_end:
			var next := Fighter.ComboTree.get_move(edge.target_id)
			action = buffered
			buffered = &""
			combo_id = next.id
			link = next.step
			window = next.window()
			frame = 0
			hit = false
		elif frame >= window.x + window.y + window.z:
			action = &""
			frame = 0

	func walk() -> void:
		if stun > 0:
			stun -= 1
			vel.x *= .76
		elif action == &"firefly" and frame >= 4 and frame < 26:
			vel = direction * 9.54
		else:
			vel.x = move_toward(vel.x, intent, 1.6)
			if action == &"" and intent != 0:
				facing = int(signf(intent))
		vel.y -= (Fighter.UP_G if vel.y > 0 else Fighter.DOWN_G) * DT
		var prev := pos.y
		pos += vel * DT
		if absf(pos.x) <= EDGE and pos.y <= FLOOR and prev >= FLOOR:
			air = false
			double = false
			vel.y = 0
			pos.y = FLOOR
		else:
			air = true


func _init(seed_value: int, levels: Array, rules := "Deathmatch", teams := false) -> void:
	mode = rules
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var gap := rng.randf_range(1.4, 4.5)
	for i in levels.size():
		var side := i % 2 if teams else -1
		var x := (gap if i < 2 else 5.25) * (1 if i % 2 else -1)
		actors.append(Pawn.new(i, side, x))
		controllers.append(Brain.new(seed_value, levels[i], i, side))
		points.append(0)
	if mode == "King of the Hill":
		goal = {pos=Vector2.ZERO, width=2.8}
	elif mode in ["Capture the Fish", "Dodgeball"]:
		goal = {pos=Vector2(0, .35), vel=Vector2.ZERO, carrier=-1, armed=false}
		if mode == "Capture the Fish":
			goal.basket = Vector2(2.5, 3.1)
			goal.side = false
	elif levels.size() > 2:
		props.append({pos=Vector2(-1, .2), vel=Vector2.ZERO, kind=&"staff"})


func run(frames: int, input_hz := 30, record := false) -> void:
	for tick in frames:
		ticks += 1
		var rows := []
		for a in actors:
			rows.append(a.observe())
		var world := {fighters=rows, props=props.duplicate(), hazards=[],
			platforms=[Vector3(-EDGE, EDGE, 0)], bounds=Vector2(-EDGE, EDGE),
			mode=mode, goal=goal.duplicate()}
		for a in actors:
			if a.hp <= 0:
				continue
			var brain := controllers[a.seat]
			for substep in range(input_hz / Brain.RATE):
				brain.think(1.0 / input_hz, a, world)
			if record:
				digest = hash([digest, a.seat, brain.move, brain.running, brain.aim,
					brain.button, brain.sweep, brain.pose, brain.release])
			if a.team >= 0 and brain.target >= 0 and actors[brain.target].team == a.team:
				bad_targets += 1
			if brain.button == &"grab":
				_pickup(a)
			if a.action != &"" or a.stun or a.free_pose or a.held >= 0 or a.intent or brain.sweep != Vector2.ZERO:
				a.idle = 0
			else:
				a.idle += 1
				if a.idle == 90:
					stalls += 1
			a.record(brain)
		_step()
		if actors.size() == 2 and (actors[0].hp <= 0 or actors[1].hp <= 0):
			break


func _pickup(a: Pawn) -> void:
	if a.weapon != &"":
		a.weapon = &""
		a.action = &""
	elif goal.has("carrier") and goal.carrier < 0 and not goal.armed and a.pos.distance_to(goal.pos) <= 1.25:
		goal.carrier = a.seat
		projectile = -1
		a.objective = true
		a.action = &""
	elif props and a.pos.distance_to(props[0].pos) <= 1.25:
		a.weapon = props.pop_front().kind
		a.action = &""


func _step() -> void:
	for a in actors:
		if a.hp <= 0:
			continue
		if a.held >= 0:
			var owner := actors[a.held]
			if a.escape >= 4 or owner.hp <= 0 or owner.stun:
				owner.captive = -1
				a.held = -1
			else:
				a.pos = owner.pos + Vector2(0, .9)
				continue
		a.walk()
		if a.pos.y < -2.0:
			a.hp = 0
			if ticks - a.last_hit > 45:
				suicides += 1
			continue
		for j in range(a.seat):
			var b := actors[j]
			if b.hp <= 0 or b.held >= 0 or absf(a.pos.y - b.pos.y) > 1:
				continue
			var dx := b.pos.x - a.pos.x
			if absf(dx) < .58:
				var push := (.58 - absf(dx)) * .5 * (1 if dx >= 0 else -1)
				b.pos.x += push
				a.pos.x -= push
	for a in actors:
		if a.hp > 0 and a.action != &"" and a.held < 0:
			if not a.hit and a.frame + 2 >= a.window.x and a.frame < a.window.x + a.window.y:
				_contact(a)
			a.advance()
	_objective()
	for event in _hits:
		_damage(event[0], event[1], event[2])
	_hits.clear()


func _contact(a: Pawn) -> void:
	if a.action == &"meditate":
		a.hp = mini(100, a.hp + 20)
		a.hit = true
		return
	if a.action in [&"guard", &"taunt"]:
		return
	if a.action == &"throw":
		a.hit = true
		if a.objective:
			goal.carrier = -1
			goal.pos = a.pos + Vector2(.9 * a.facing, 0)
			goal.armed = mode == "Dodgeball"
			goal.vel = a.direction * (23.5 if goal.armed else 15.0)
			projectile = a.seat
			a.objective = false
			return
		if a.captive >= 0:
			_hits.append([a, actors[a.captive], 12])
			actors[a.captive].held = -1
			a.captive = -1
			return
		if a.weapon == &"":
			return
		a.weapon = &""
	var reach := 1.05
	if a.action in [&"lightning_ball", &"throw"]:
		reach = 10
	elif a.action == &"sweep":
		reach = 1.6
	elif a.action == &"slam":
		reach = Fighter.SLAM_REACH
	for b in actors:
		if b == a or b.hp <= 0 or b.held >= 0 or (a.team >= 0 and a.team == b.team):
			continue
		var gap := b.pos - a.pos
		if gap.length() > reach or (a.action != &"slam" and a.direction.dot(gap.normalized()) < .78):
			continue
		a.hit = true
		if a.action == &"grab":
			a.captive = b.seat
			b.held = a.seat
			b.escape = 0
			b.action = &""
		elif b.action != &"guard" or b.frame < 3 or b.direction.dot(-gap.normalized()) < .35:
			_hits.append([a, b, 12 if a.link >= 2 else DAMAGE[a.action]])
		return


func _damage(a: Pawn, b: Pawn, amount: int) -> void:
	a.damage += mini(b.hp, amount)
	a.chi = mini(5, a.chi + 1)
	b.hp = maxi(0, b.hp - amount)
	b.last_hit = ticks
	b.stun = 13 if amount >= 12 else 5
	b.vel.x = a.facing * (6.0 if amount >= 12 else 2.5)
	b.action = &""
	if b.objective:
		b.objective = false
		goal.carrier = -1
		goal.vel = Vector2.ZERO


func _objective() -> void:
	if goal.is_empty():
		return
	if mode == "King of the Hill":
		var holder := -1
		for a in actors:
			if a.hp > 0 and not a.air and a.stun == 0 and absf(a.pos.x) < goal.width * .5:
				if holder >= 0:
					return
				holder = a.seat
		if holder >= 0:
			points[holder] += 2 if actors[holder].free_pose else 1
		return
	if goal.carrier >= 0:
		goal.pos = actors[goal.carrier].pos
		return
	var previous: Vector2 = goal.pos
	goal.vel.y -= (17.0 if goal.armed else 21.79) * DT
	goal.pos += goal.vel * DT
	if projectile >= 0 and goal.armed:
		for a in actors:
			if a.seat != projectile and a.pos.distance_to(goal.pos) < .75:
				if a.action == &"guard" and a.frame >= 3 and a.direction.x * goal.vel.x < 0:
					projectile = a.seat
					goal.vel.x *= -1
					return
				_hits.append([actors[projectile], a, a.hp])
				points[projectile] += 5
				return
	elif projectile >= 0 and previous.y > goal.basket.y and goal.pos.y <= goal.basket.y and absf(goal.pos.x - goal.basket.x) < 1.1:
		points[projectile] += 10
		goal.pos = Vector2.ZERO
	if goal.pos.y <= .24 or absf(goal.pos.x) > EDGE:
		goal.pos = Vector2(clampf(goal.pos.x, -5, 5), .24)
		goal.armed = false
		goal.vel = Vector2.ZERO
		projectile = -1
