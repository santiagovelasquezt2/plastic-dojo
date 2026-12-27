extends SceneTree
## How soon a pad moves the body. DualSense in seat 1, Xbox pad in seat 2, both
## used at the same moment in a real match. Each case runs from the same spawn
## with and without the input. The simulation is deterministic, so the first
## difference is the exact first response. Baseline before this suite: buttons 1
## tick, sticks 2 ticks, plus one whole frame that the engine held every event
## (compare/fp1224/controls-response).

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Challenges := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const MAIN := preload("res://scenes/main.tscn")
const PADS := ["DualSense Wireless Controller", "Xbox Series X Controller"]
const SETTLE := 45 # 60 Hz frames after the spawn.
const RUN_UP := 24
const WATCH := 5 # Ticks.

var pads: Router
var hz := 60
var checks := 0
var failures := 0
var main: Node
var arena: Node
var ahead := [1, 1] # Toward the other fighter.
var _still := {} # Run-up to the rows without any input.


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, got = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[LATENCY] FAIL %d Hz %s got %s" % [hz, label, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	pads = root.get_node("Pads")
	pads.deadzone = 0
	for id in 2:
		pads.simulate_connect(id, PADS[id], "guid%d" % id)
		pads.join(id, id)
	_check(pads.seat_kinds.slice(0, 2) == [&"playstation", &"xbox"], "one PS5 pad and one Xbox pad", pads.seat_kinds)
	await _engine_buffer()
	Engine.physics_ticks_per_second = hz
	main = MAIN.instantiate()
	root.add_child(main)
	main.player_count = 2
	main.bot_seats.clear()
	main._start_match("Glade", "Deathmatch", false, 600, 0, false)
	arena = main.get_node("GladeMatch")
	# Loose equipment would lie in the way of some runs and not of others.
	arena._pickups = arena.Pickups.new(1)
	arena._pickups._ticks = 1 << 40
	await _record(0, Callable()) # The first spawn of a match differs from the rest.
	ahead = [arena.fighters[0].facing, arena.fighters[1].facing]
	await _first_response()
	await _moving_jump()
	await _match_buffer()
	main.free()
	await _solo()
	for id in 2:
		_neutral(id)
		pads.leave(id)
		pads.simulate_disconnect(id)
	print("[LATENCY] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _stick(id: int, v: Vector2, right := false) -> void:
	pads.simulate_motion(id, JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(id, JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y, -v.y)


func _neutral(id: int) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_RIGHT]:
		if Input.get_joy_axis(id, axis) != 0:
			pads.simulate_motion(id, axis, 0)
	for button in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER]:
		if Input.is_joy_button_pressed(id, button):
			pads.simulate_button(id, button, false)


## Two physics steps in one picture, as at 60 fps with the shipped 120 Hz physics.
## An event that arrives before the second step must reach the game in that step.
## The engine default holds it until the next picture.
func _engine_buffer() -> void:
	Engine.physics_ticks_per_second = hz * 2
	await process_frame
	for id in 2:
		await _first_step()
		var picture := Engine.get_process_frames()
		_send_button(id, JOY_BUTTON_X, true)
		_send_motion(id, JOY_AXIS_LEFT_X, .7)
		await physics_frame
		_check(Engine.get_process_frames() == picture, "two physics steps in one picture")
		_check(Input.is_joy_button_pressed(id, JOY_BUTTON_X), PADS[id] + " button waits for the next picture")
		_check(is_equal_approx(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), .7), PADS[id] + " stick waits for the next picture")
		await process_frame
		_neutral(id)
	await process_frame


func _first_step() -> void:
	var picture := Engine.get_process_frames()
	while Engine.get_process_frames() == picture:
		await physics_frame


# What SDL does: hand the event over without flushing the buffer.
func _send_button(id: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)


func _send_motion(id: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _record(run_up: int, act: Callable, ticks := WATCH) -> Array:
	for id in 2:
		_neutral(id)
	arena._spawn_pair()
	for i in SETTLE * hz / 60:
		await physics_frame
	if run_up:
		for id in 2:
			_stick(id, Vector2(ahead[id], 0))
		for i in run_up * hz / 60:
			await physics_frame
	if act.is_valid():
		for id in 2:
			act.call(id)
	var rows := []
	for i in ticks + 1:
		var row := []
		for f: Fighter in arena.fighters:
			var parts := PackedVector3Array()
			for part in f._parts:
				parts.append(part.global_position)
			row.append({parts = parts, grounded = f.grounded, action = f.action})
		rows.append(row)
		await physics_frame
	return rows


static func _apart(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var most := 0.0
	for i in a.size():
		most = maxf(most, a[i].distance_to(b[i]))
	return most


## Every input that a player can feel moves the body on the next physics tick.
func _first_response() -> void:
	var cases := {
		"run": [0, func(id): _stick(id, Vector2(ahead[id], 0))],
		"walk": [0, func(id): _stick(id, Vector2(.65 * ahead[id], 0))],
		"lean": [0, func(id): _stick(id, Vector2(.40 * ahead[id], 0))],
		"free pose": [0, func(id):
			pads.simulate_motion(id, JOY_AXIS_TRIGGER_RIGHT, 1.0)
			_stick(id, Vector2(0, 1))
			_stick(id, Vector2(0, 1), true)],
		"punch": [0, func(id): pads.simulate_button(id, JOY_BUTTON_X, true)],
		"kick": [0, func(id): pads.simulate_button(id, JOY_BUTTON_Y, true)],
		"guard": [0, func(id): pads.simulate_button(id, JOY_BUTTON_B, true)],
		"grab": [0, func(id): pads.simulate_button(id, JOY_BUTTON_RIGHT_SHOULDER, true)],
		"jump": [0, func(id): pads.simulate_button(id, JOY_BUTTON_A, true)],
		"reverse out of a run": [RUN_UP, func(id): _stick(id, Vector2(-ahead[id], 0))],
		"stop out of a run": [RUN_UP, func(id): _stick(id, Vector2.ZERO)],
		"slow from a run to a walk": [RUN_UP, func(id): _stick(id, Vector2(.65 * ahead[id], 0))],
		"guard out of a run": [RUN_UP, func(id): pads.simulate_button(id, JOY_BUTTON_B, true)],
		"punch out of a run": [RUN_UP, func(id): pads.simulate_button(id, JOY_BUTTON_X, true)],
		"jump out of a run": [RUN_UP, func(id): pads.simulate_button(id, JOY_BUTTON_A, true)],
	}
	for run_up in [0, RUN_UP]:
		_still[run_up] = await _record(run_up, Callable())
	for label: String in cases:
		var still: Array = _still[cases[label][0]]
		var moved: Array = await _record(cases[label][0], cases[label][1])
		for id in 2:
			_check(_apart(still[0][id].parts, moved[0][id].parts) == 0, "%s %s: same start" % [PADS[id], label])
			var first := -1
			for i in moved.size():
				if _apart(still[i][id].parts, moved[i][id].parts) > 1e-6:
					first = i
					break
			_check(first == 1, "%s %s: ticks to the first motion" % [PADS[id], label], first)


## The stick and Cross on the same tick are a moving jump. With the stick one tick
## late, the body took the six-frame squat of a standing jump first.
func _moving_jump() -> void:
	var rows := await _record(0, func(id):
		_stick(id, Vector2(ahead[id], 0))
		pads.simulate_button(id, JOY_BUTTON_A, true))
	for id in 2:
		_check(rows[0][id].grounded and not rows[2][id].grounded, PADS[id] + " stick with Cross leaves the floor at once",
				rows.map(func(row): return row[id].grounded))


## The same two-step picture inside a match: both pads press between the steps, and
## both fighters strike in the second one.
func _match_buffer() -> void:
	await _record(0, Callable())
	Engine.physics_ticks_per_second = hz * 2
	await process_frame
	await _first_step()
	var picture := Engine.get_process_frames()
	for id in 2:
		_send_button(id, JOY_BUTTON_X, true)
		_send_motion(id, JOY_AXIS_LEFT_X, ahead[id])
	await physics_frame # The first step ran without the events.
	_check(Engine.get_process_frames() == picture, "match: two physics steps in one picture")
	_check(arena.fighters.all(func(f): return f.action == &""), "match: events were not there for the first step")
	await physics_frame
	for id in 2:
		var f: Fighter = arena.fighters[id]
		_check(f.action == &"punch" and f._axis * ahead[id] > .9, PADS[id] + " strikes in the second step of the picture",
				[f.action, f._axis])
	Engine.physics_ticks_per_second = hz
	for id in 2:
		_neutral(id)
	await process_frame


## The solo modes use the same rule: the sticks act on the tick that reads them.
func _solo() -> void:
	var solo: Node = Challenges.instantiate()
	solo.save_path = "" # Never the player's own progress.
	root.add_child(solo)
	solo.start_challenge(Game.Mode.SHARPSHOOTER)
	var player: Fighter = solo.arena.player
	for i in SETTLE * hz / 60:
		await physics_frame
	_check(solo.active and player.grounded and player._axis == 0, "solo: at rest", [solo.active, player.grounded, player._axis])
	var before := player._velocity().x
	_stick(0, Vector2(1, 0))
	await physics_frame # The tick that read the stick has moved the body.
	_check(player._axis == 1 and player._run, "solo: stick read", [player._axis, player._run])
	_check(player._velocity().x - before > .3, "solo: first motion on the tick of the stick", player._velocity().x - before)
	_stick(0, Vector2.ZERO)
	await physics_frame
	_check(player._axis == 0, "solo: release read", player._axis)
	solo.free()
