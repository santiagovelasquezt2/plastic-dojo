extends SceneTree
## No press of a player gets lost, and none comes back too late. DualSense in seat 1
## and Xbox pad in seat 2, both at once, in a real match. Before this suite a press
## made one tick before the body was free did nothing, a held Circle did not survive
## a hit, two buttons on one tick were one button, and mashing completed every string.

const Router := preload("res://scripts/input/pad_router.gd")
const Actions := preload("res://scripts/input/input_actions.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MAIN := preload("res://scenes/main.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const STAFF := preload("res://scenes/props/staff.tscn")
const PADS := ["DualSense Wireless Controller", "Xbox Series X Controller"]
const BUTTONS := {&"punch": JOY_BUTTON_X, &"kick": JOY_BUTTON_Y, &"guard": JOY_BUTTON_B,
	&"jump": JOY_BUTTON_A, &"grab": JOY_BUTTON_RIGHT_SHOULDER}
const SETTLE := 20 # 60 Hz frames after the spawn.
const TAP := 3 # How long a tap keeps the button down.
const REACH := .9 # Metres between two fighters who trade blows.

var pads: Router
var hz := 60
var step := 1 # Ticks in one 60 Hz frame.
var checks := 0
var failures := 0
var main: Node
var arena: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[PRESS_MEMORY] FAIL %d Hz %s got %s" % [hz, label, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	pads.deadzone = 0
	for id in 2:
		pads.simulate_connect(id, PADS[id], "guid%d" % id)
		pads.join(id, id)
	await _match("Deathmatch")
	await _busy_body()
	await _landing()
	await _light_hit()
	await _same_tick()
	await _newer_press()
	await _strings()
	await _mash_border()
	await _catches()
	await _lets_go()
	await _others()
	await _pause()
	await _match("Dodgeball")
	await _ball()
	main.free()
	await _go()
	await _solo()
	for id in 2:
		_neutral(id)
		pads.leave(id)
		pads.simulate_disconnect(id)
	print("[PRESS_MEMORY] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _match(mode: String) -> void:
	if main:
		main.free()
	main = MAIN.instantiate()
	root.add_child(main)
	main.player_count = 2
	main.bot_seats.clear()
	main._start_match("Glade", mode, false, 600, 0, false)
	arena = main.get_node("GladeMatch")
	# Loose equipment would lie in the way of some runs and not of others.
	arena._pickups = arena.Pickups.new(1)
	arena._pickups._ticks = 1 << 40
	await _play([], 1)


func _neutral(id: int) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if Input.get_joy_axis(id, axis) != 0:
			pads.simulate_motion(id, axis, 0)
	for button in BUTTONS.values():
		if Input.is_joy_button_pressed(id, button):
			pads.simulate_button(id, button, false)


## A press of one seat, or of both seats when seat is -1. Times are in ticks.
func _hold(at: int, move: StringName, seat := -1) -> Array:
	return [[at, move, true, seat]]


func _tap(at: int, move: StringName, seat := -1) -> Array:
	return [[at, move, true, seat], [at + TAP * step, move, false, seat]]


## Send the events to fresh fighters. Row i holds both bodies after tick i.
func _play(events: Array, ticks: int, gap := 0.0, during := Callable()) -> Array:
	for id in 2:
		_neutral(id)
	arena._spawn_pair()
	await _frames(SETTLE)
	var a: Fighter = arena.fighters[0]
	var b: Fighter = arena.fighters[1]
	if gap > 0:
		var shift: float = a.pelvis.global_position.x + a.facing * gap - b.pelvis.global_position.x
		for part in b._parts:
			part.global_position.x += shift
		await _frames(SETTLE)
	var rows := []
	for tick in ticks:
		for event: Array in events:
			if event[0] == tick:
				for id in 2:
					if event[3] in [-1, id]:
						pads.simulate_button(id, BUTTONS[event[1]], event[2])
		if during.is_valid():
			during.call(tick)
		await physics_frame
		rows.append(arena.fighters.map(_state))
	return rows


func _frames(count: int) -> void:
	for i in count * step:
		await physics_frame


func _state(f: Fighter) -> Dictionary:
	return {move = &"jump" if f._jump_clock >= 0 and f.action == &"" else f.action, frame = f.frame,
		crouch = f._jump_clock, grounded = f.grounded, blocks = f.action == &"guard" and f._hold and f.frame >= 3,
		parries = f._parrying(), health = f.health, hit = f._hit_state, grip = is_instance_valid(f.grip),
		prop = is_instance_valid(f.held_prop), waits = f._request, hold = f._hold}


## First tick on which the move started, from the given tick on.
func _start_of(rows: Array, id: int, move: StringName, from: int) -> int:
	for i in range(maxi(from, 1), rows.size()):
		var now: Dictionary = rows[i][id]
		var old: Dictionary = rows[i - 1][id]
		if now.move == move and (old.move != move or now.frame < old.frame
				or (move == &"jump" and now.crouch < old.crouch)):
			return i
	return -1


func _first(rows: Array, id: int, test: Callable, from := 0) -> int:
	for i in range(maxi(from, 0), rows.size()):
		if test.call(rows[i][id]):
			return i
	return -1


## Every pair of moves. The second button goes down while the first move still runs.
func _busy_body() -> void:
	var memory := roundi(Actions.PRESS_MEMORY) * step
	for first in [&"punch", &"kick", &"grab", &"guard"]:
		var alone := await _play(_tap(0, first), 36 * step)
		var free := _first(alone, 0, func(s): return s.move == &"")
		_check(free > 0 and free == _first(alone, 1, func(s): return s.move == &""), "%s: same length on both pads" % first, free)
		for second in [&"punch", &"kick", &"jump", &"grab", &"guard"]:
			for early in [1, memory - 1, memory + 4 * step]:
				var at: int = free + 1 - early
				if at <= TAP * step:
					continue
				# Circle stays down, as a player does it. The others are taps.
				var press := _hold(at, second) if second == &"guard" else _tap(at, second)
				var rows := await _play(_tap(0, first) + press, free + 14 * step)
				var blows: bool = first in [&"punch", &"kick"] and second in [&"punch", &"kick"]
				var expected := free + 1 if early <= memory or blows or second == &"guard" else -1
				for id in 2:
					_check(_start_of(rows, id, second, at) == expected, "%s %s, then %s %d ticks early" % [PADS[id], first, second, early],
							[_start_of(rows, id, second, at), expected])
	# Let go of Circle too soon and there is no guard, neither late nor stuck.
	var tap := await _play(_tap(0, &"punch") + _tap(18 * step, &"guard"), 40 * step)
	for id in 2:
		_check(_first(tap, id, func(s): return s.move == &"guard") < 0, PADS[id] + " Circle tapped in a punch leaves no guard")
	var held := await _play(_tap(0, &"punch") + [[6 * step, &"guard", true, -1], [40 * step, &"guard", false, -1]], 50 * step)
	for id in 2:
		_check(held[39 * step][id].blocks, PADS[id] + " Circle held through a punch blocks after it", held[39 * step][id])
		_check(held[-1][id].move == &"" and not held[-1][id].hold, PADS[id] + " and the guard goes down with the button", held[-1][id])
		_check(held.all(func(row): return not (row[id].blocks and row[id].parries)), PADS[id] + " a guard that comes up by itself is no parry")
	var fresh := await _play(_hold(0, &"guard"), 10 * step)
	for id in 2:
		_check(fresh.any(func(row): return row[id].blocks and row[id].parries), PADS[id] + " a new press can parry")


## Cross a little before the soles touch the floor jumps again.
func _landing() -> void:
	var alone := await _play(_tap(0, &"jump"), 100 * step)
	var land := []
	for id in 2:
		var off := _first(alone, id, func(s): return not s.grounded)
		land.append(_first(alone, id, func(s): return s.grounded, off))
		_check(off > 0 and land[id] > off, PADS[id] + " a jump lands", [off, land[id]])
	var best := [-1, -1]
	for early in [0, 1, 4 * step, 7 * step, 14 * step]:
		var events := _tap(0, &"jump")
		for id in 2:
			events += _tap(land[id] - early, &"jump", id)
		var rows := await _play(events, maxi(land[0], land[1]) + 12 * step)
		for id in 2:
			var again := _first(rows, id, func(s): return not s.grounded, land[id] + step)
			if early == 0:
				best[id] = again
				_check(again > 0, PADS[id] + " Cross on the landing tick jumps", again)
			else:
				_check(again == (best[id] if early <= 8 * step else -1), "%s Cross %d ticks before the landing" % [PADS[id], early], [again, best[id]])


## KYnpr34hca0 f687-691 (30 fps): the shield is up 8 frames after a light hit and 16
## frames before the next blow of that string.
func _light_hit() -> void:
	var contact := []
	for striker in 2:
		var other := 1 - striker
		var name := "%s strikes %s:" % [PADS[striker], PADS[other]]
		var string := _tap(0, &"punch", striker) + _tap(18 * step, &"punch", striker)
		var open := await _play(string, 44 * step, REACH)
		var hit := _first(open, other, func(s): return s.health < 100)
		contact.append(hit)
		_check(hit > 0 and open[-1][other].health == 88, name + " two blows land on a player who does nothing", [hit, open[-1][other].health])
		var rows := await _play(string + _hold(hit + 1, &"guard", other), 44 * step, REACH)
		var up := (_first(rows, other, func(s): return s.blocks) - hit) / float(step)
		_check(up >= 7 and up <= 9, name + " Circle brings the guard up 8 frames after the hit", up)
		_check(rows[-1][other].health == 94, name + " and blocks the second blow", rows[-1][other].health)
		_check(rows.all(func(row): return row[striker].hit < 0), name + " which is a block and no parry")
	# Circle was down before the blow and stays down. A blow from behind takes the guard away for as long.
	var turn := func(tick: int) -> void:
		if tick == 0:
			pads.simulate_motion(1, JOY_AXIS_LEFT_X, -arena.fighters[1].facing)
		elif tick == 2 * step:
			pads.simulate_motion(1, JOY_AXIS_LEFT_X, 0)
			pads.simulate_button(1, JOY_BUTTON_B, true)
	var back := await _play(_tap(12 * step, &"punch", 0), 34 * step, REACH, turn)
	var struck := _first(back, 1, func(s): return s.health < 100)
	_check(struck > 0 and back[struck - 1][1].blocks and not back[struck][1].blocks, "a blow from behind takes a held guard down", struck)
	var again := (_first(back, 1, func(s): return s.blocks, struck) - struck) / float(step)
	_check(again >= 7 and again <= 9, "a held Circle brings it back 8 frames later", again)
	_check(range(struck, back.size()).all(func(i): return not (back[i][1].blocks and back[i][1].parries)), "without a free parry")
	# The player who parries keeps the time that the parry wins.
	for striker in 2:
		var other := 1 - striker
		var parry := await _play(_tap(0, &"punch", striker) + _hold(contact[striker] - 5 * step, &"guard", other)
				+ _hold(contact[striker] + step, &"guard", striker), 60 * step, REACH)
		var beaten := _first(parry, striker, func(s): return s.hit == Fighter.HitTier.LIGHT)
		var up := (_first(parry, striker, func(s): return s.blocks) - beaten) / float(step)
		_check(beaten > 0 and parry[-1][other].health == 100 and up >= 24, PADS[striker] + " a parried striker cannot guard at once", [beaten, up])


## Cross and a second button on one tick, in both orders. Both of them act.
func _same_tick() -> void:
	for other in [&"punch", &"kick", &"grab"]:
		for pair in [[&"jump", other], [other, &"jump"]]:
			var rows := await _play(_tap(0, pair[0]) + _tap(0, pair[1]), 10 * step)
			for id in 2:
				var name := "%s %s with %s:" % [PADS[id], pair[0], pair[1]]
				var off := _first(rows, id, func(s): return not s.grounded)
				_check(off >= 0 and off <= 8 * step, name + " leaves the floor", off)
				_check(rows[1][id].move == other, name + " the other button follows on the next tick", rows[1][id].move)
	# Both go down and up between two ticks, as after a hitch. No guard may stay behind.
	for pair in [[&"jump", &"guard"], [&"guard", &"jump"], [&"punch", &"guard"]]:
		var events := [[0, pair[0], true, -1], [0, pair[1], true, -1], [0, pair[0], false, -1], [0, pair[1], false, -1]]
		var rows := await _play(events, 24 * step)
		for id in 2:
			_check(not rows[-1][id].hold and rows[-1][id].move != &"guard", "%s %s and %s inside one tick leave no guard" % [PADS[id], pair[0], pair[1]], rows[-1][id])


## Cross and Square on one tick during a hit, then Triangle. The newest press counts. The
## Square used to come out as a punch by itself after the kick.
func _newer_press() -> void:
	for striker in 2:
		var other := 1 - striker
		var hit := _first(await _play(_tap(0, &"punch", striker), 20 * step, REACH), other, func(s): return s.health < 100)
		var at := hit + 18 * step
		var rows := await _play(_tap(0, &"punch", striker) + _tap(at, &"jump", other) + _tap(at, &"punch", other)
				+ _tap(at + 1, &"kick", other), at + 60 * step, REACH)
		_check(rows[at - 1][other].hit >= 0 and _start_of(rows, other, &"kick", at) > 0, PADS[other] + " Triangle after a hit kicks", hit)
		_check(_start_of(rows, other, &"punch", at) < 0 and _start_of(rows, other, &"jump", at) < 0,
				PADS[other] + " and the older presses are gone", [_start_of(rows, other, &"punch", at), _start_of(rows, other, &"jump", at)])


## Rapid mashing breaks the combo, while blows on the target beat
## (16 to 20 frames for punches, 22 to 26 for kicks) always finish it.
func _strings() -> void:
	for case in [[&"punch", 3, false], [&"punch", 4, false], [&"punch", 16, true], [&"punch", 18, true], [&"punch", 20, true],
			[&"kick", 4, false], [&"kick", 22, true], [&"kick", 24, true], [&"kick", 26, true]]:
		var striker := int(case[0] == &"kick")
		var events := []
		var at := 0
		while at < 90:
			events.append([at * step, case[0], true, striker])
			events.append([(at + mini(TAP, case[1] - 1)) * step, case[0], false, striker])
			at += case[1]
		var rows := await _play(events, (62 if case[0] == &"punch" else 92) * step, REACH)
		var launched := _first(rows, 1 - striker, func(s): return s.hit == Fighter.HitTier.LAUNCH) >= 0
		_check(launched == case[2], "%s every %d frames: finisher %s" % [case[0], case[1], case[2]], launched)
		_check(rows[-1][1 - striker].health < 100, "%s every %d frames: the first blow lands" % [case[0], case[1]])


## Eight frames between two presses are a rhythm, seven are mashing.
func _mash_border() -> void:
	for every in [7, 8]:
		var events := []
		for at in range(0, 56, every):
			events += _tap(at * step, &"punch", 0)
		var rows := await _play(events, 62 * step, REACH)
		var launched := _first(rows, 1, func(s): return s.hit == Fighter.HitTier.LAUNCH) >= 0
		_check(launched == (every == 8), "a punch every %d frames: finisher" % every, launched)


## A second press, meant for the empty hands, must not let go of what they caught.
func _catches() -> void:
	var staffs := []
	var lay := func(tick: int) -> void:
		if tick > 0:
			return
		for item in staffs:
			if is_instance_valid(item):
				item.free()
		staffs.clear()
		for f: Fighter in arena.fighters:
			var item := STAFF.instantiate()
			arena.add_child(item)
			item.global_position = f._floor_point() + Vector3(f.facing * .55, .1, 0)
			staffs.append(item)
	var once := await _play(_tap(0, &"grab"), 40 * step, 0, lay)
	var caught := _first(once, 0, func(s): return s.prop)
	var free := _first(once, 0, func(s): return s.move == &"", caught)
	_check(caught > 0 and free > 0 and once[-1][0].prop, "R1 picks a staff up", [caught, free])
	var twice := await _play(_tap(0, &"grab") + _tap(maxi(TAP * step + 1, free - 5 * step), &"grab"), 40 * step, 0, lay)
	for id in 2:
		_check(twice[-1][id].prop, PADS[id] + " a double tap on R1 keeps the staff")
	for item in staffs:
		if is_instance_valid(item):
			item.free()
	var hang := _tap(0, &"jump") + _hold(4 * step, &"grab")
	var up := await _play(hang, 40 * step)
	var grip := _first(up, 0, func(s): return s.grip)
	_check(grip > 0 and up[-1][0].grip, "R1 held in the air hangs from the deck", grip)
	var tapped := await _play(hang + _tap(grip - 3 * step, &"jump"), 40 * step)
	_check(tapped[-1][0].grip, "Cross just before the catch does not let go again")


## R1 a little before the end of a move drops what he held all the time. The hands caught
## nothing new, so this press is no slip.
func _lets_go() -> void:
	for case in [[&"kick", preload("res://scenes/props/crate.tscn")], [&"guard", STAFF]]:
		var move: StringName = case[0]
		var props := []
		var take := func(tick: int) -> void:
			if tick > 0:
				return
			for item in props:
				if is_instance_valid(item):
					item.free()
			props.clear()
			for f: Fighter in arena.fighters:
				var item: WeaponProp = case[1].instantiate()
				arena.add_child(item)
				item.global_position = f.pelvis.global_position
				item.pickup(f)
				props.append(item)
		var alone := await _play(_tap(2 * step, move), 44 * step, 0, take)
		var free := _first(alone, 0, func(s): return s.move == &"", 4 * step)
		_check(alone[2 * step][0].move == move and alone[-1][0].prop, "%s with full hands" % move, [free, alone[2 * step][0].move])
		for early in [1, 3 * step, 7 * step]:
			var rows := await _play(_tap(2 * step, move) + _tap(free + 1 - early, &"grab"), 44 * step, 0, take)
			for id in 2:
				_check(rows[free - early][id].prop and not rows[free + 2][id].prop, "%s R1 %d ticks before the end of a %s empties the hands" % [PADS[id], early, move],
						_first(rows, id, func(s): return not s.prop))
		for item in props:
			if is_instance_valid(item):
				item.free()


## Bots and direct callers get what they always got: now or never. A pause forgets.
func _others() -> void:
	var direct := func(tick: int) -> void:
		if tick == 21 * step:
			for f: Fighter in arena.fighters:
				f.press(&"jump")
	var rows := await _play(_tap(0, &"punch"), 40 * step, 0, direct)
	for id in 2:
		_check(rows[21 * step][id].waits == &"" and _start_of(rows, id, &"jump", 21 * step) < 0, "a direct press never waits", id)
	var pause := func(tick: int) -> void:
		if tick == 22 * step:
			for id in 2:
				arena._stop_input(id)
	rows = await _play(_tap(0, &"punch") + _hold(21 * step, &"jump"), 40 * step, 0, pause)
	for id in 2:
		_check(rows[21 * step][id].waits == &"jump" and _start_of(rows, id, &"jump", 21 * step) < 0, PADS[id] + " a pause forgets the press that waits")


## Cross waits for the end of a punch, or for the next tick, when Options stops the game.
## Nobody wants the jump after the menu. A guard whose button stays down is still up.
func _pause() -> void:
	for case in [["in a punch", JOY_BUTTON_START], ["in a punch", JOY_BUTTON_A], ["between two ticks", JOY_BUTTON_START]]:
		var punches: bool = case[0] == "in a punch"
		await _play((_tap(0, &"punch", 0) if punches else []) + _hold(0, &"guard", 1), 21 * step)
		if not punches:
			await process_frame
		for button in [JOY_BUTTON_A, JOY_BUTTON_START]:
			pads.simulate_button(0, button, true)
			if punches:
				await physics_frame
		_check(paused, "Options stops the game, Cross %s" % case[0])
		for i in 10:
			await process_frame
		for button in [JOY_BUTTON_START, JOY_BUTTON_A]:
			pads.simulate_button(0, button, false)
		pads.simulate_button(0, case[1], true)
		pads.simulate_button(0, case[1], false)
		_check(not paused, "the game goes on, closed with button %d" % case[1])
		var left := false
		for i in 30 * step:
			await physics_frame
			left = left or not arena.fighters[0].grounded
		_check(not left, "no jump after the menu, Cross %s, closed with button %d" % case)
		_check(_state(arena.fighters[1]).blocks, "the guard of the other player stays up", _state(arena.fighters[1]))


## R1 a little too early still takes the ball.
func _ball() -> void:
	var near := func(_tick: int) -> void:
		if arena.mode.carrier < 0:
			arena.mode.thrower = -1
			arena.mode.prop.linear_velocity = Vector3.ZERO
			arena.mode.prop.global_position = arena.fighters[0].pelvis.global_position + Vector3(.5, 0, 0)
	var rows := await _play(_tap(0, &"punch", 0) + _tap(20 * step, &"grab", 0), 20 * step, 0, near)
	_check(arena.mode.carrier == -1, "no hand is free during the punch", arena.mode.carrier)
	rows = await _play(_tap(0, &"punch", 0) + _tap(20 * step, &"grab", 0), 34 * step, 0, near)
	_check(arena.mode.carrier == 0 and _start_of(rows, 0, &"grab", 20 * step) < 0, "R1 at the end of a punch takes the ball", arena.mode.carrier)


## Circle goes down during "3, 2, 1" and stays down: the guard is up from "Go!" on.
func _go() -> void:
	for down: bool in [true, false]:
		arena = MATCH.instantiate()
		arena.introduce = true
		root.add_child(arena)
		await _frames(SETTLE)
		_check(arena.intro != null, "the introduction runs")
		for id in 2:
			pads.simulate_button(id, JOY_BUTTON_B, true)
		await _frames(SETTLE)
		if not down:
			for id in 2:
				pads.simulate_button(id, JOY_BUTTON_B, false)
		_check(arena.fighters.all(func(f): return f.action == &""), "nobody guards before Go")
		var waited := 0
		while arena.intro and waited < 900:
			await _frames(1)
			waited += 1
		_check(not arena.intro, "the introduction ends", waited)
		await _frames(6)
		for id in 2:
			_check(_state(arena.fighters[id]).blocks == down, "%s Circle %s at Go" % [PADS[id], "down" if down else "up"], _state(arena.fighters[id]))
			_neutral(id)
		arena.free()


## The solo modes send their moves straight to the fighter.
func _solo() -> void:
	var solo: Node = SOLO.instantiate()
	root.add_child(solo)
	solo.setup("glade")
	var player: Fighter = solo.player
	for i in SETTLE * step:
		await physics_frame
		solo.tick()
	solo.control(&"punch", true)
	solo.control(&"punch", false)
	var left := -1
	for i in 40 * step:
		if i == 20 * step:
			solo.control(&"jump", true)
		await physics_frame
		solo.tick()
		if left < 0 and not player.grounded:
			left = i
	_check(left > 20 * step, "solo: Cross at the end of a punch jumps", left)
	solo.free()
