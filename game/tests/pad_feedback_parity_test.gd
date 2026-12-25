extends SceneTree
## Rumble envelopes, observed at the engine motor API during a live match.
## Run with --fixed-fps 60 and --fixed-fps 120.

const MAIN := preload("res://scenes/main.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const PADS := [7, 8]
# Independent oracle: weak motor, strong motor, seconds.
const EXPECTED := {
	&"hit": [Vector3(.42, .18, .08)],
	&"big_hit": [Vector3(.56, .66, .15), Vector3(.2, .34, .06)],
	&"weapon_hit": [Vector3(.85, .35, .05), Vector3(.3, .75, .12)],
	&"grab": [Vector3(.24, .14, .06), Vector3(0, 0, .04), Vector3(.4, .26, .05)],
	&"throw": [Vector3(.45, .55, .13), Vector3(.26, .2, .08)],
	&"wall_slam": [Vector3(.75, 1, .14), Vector3(.45, .6, .09), Vector3(.2, .28, .08)],
	&"chi": [Vector3(.22, .08, .08), Vector3(.46, .24, .08), Vector3(.72, .42, .1)],
	&"ko": [Vector3(1, 1, .28), Vector3(.45, .75, .11), Vector3(.14, .36, .09)],
}

var pads: Router
var host: Node
var arena: Node
var adapter: Node
var one: Fighter
var two: Fighter
var hz := 60
var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[RUMBLE] FAIL ", reason)


func _motor(seat := 0) -> Vector2:
	return Input.get_joy_vibration_strength(PADS[seat])


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
	# physics_frame fires before the nodes step. Read after them.
	await process_frame


func _seconds(time: float) -> void:
	await _ticks(ceili(time * hz))


func _idle() -> void:
	paused = false
	for fighter: Fighter in [one, two]:
		fighter.action = &""
		fighter.carrying = null
		fighter.health = 100
		fighter._hit_state = Fighter.HitTier.LIGHT
	await _seconds(.7)
	adapter.stop_all()


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	hz = Engine.physics_ticks_per_second
	print("[RUMBLE] Physics %d Hz" % hz)
	pads.rumble_enabled = true
	pads.rumble_intensity = 1.0
	for i in 2:
		pads.simulate_connect(PADS[i], ["DualSense", "Xbox Series X Controller"][i])
		pads.join(PADS[i], i)
	host = MAIN.instantiate()
	root.add_child(host)
	host.bot_seats.clear()
	host._start_match("Glade", "Deathmatch", false, 180, 0, false)
	arena = host.get_node("GladeMatch")
	adapter = arena.hud.controller.feedback
	# Freeze the simulation so that only the test changes fighter state.
	# The controller overlay, and so the adapter, always processes.
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	one = arena.fighters[0]
	two = arena.fighters[1]

	await _envelopes()
	await _scaling()
	await _priority()
	await _gameplay()
	await _stops()

	paused = false
	host.free()
	_check(_motor(0) == Vector2.ZERO and _motor(1) == Vector2.ZERO, "match exit leaves motors off")
	for i in 2:
		pads.leave(i)
		pads.simulate_disconnect(PADS[i])
	await process_frame
	if failures == 0:
		print("[RUMBLE] PASS %d cases" % cases)
	else:
		printerr("[RUMBLE] FAIL %d of %d cases" % [failures, cases])
	quit(1 if failures else 0)


func _fire(kind: StringName) -> void:
	match kind:
		&"hit":
			one.impact.emit(false)
		&"big_hit":
			one._hit_state = Fighter.HitTier.HEAVY_STAGGER
			one.impact.emit(false)
		&"weapon_hit":
			one.damaged_by.emit(two, 6)
			two.combat_cue.emit(&"weapon_hit", Vector3.ZERO)
		&"grab", &"wall_slam", &"ko":
			one.combat_cue.emit(kind, Vector3.ZERO)
		&"throw":
			one.prop_thrown.emit(Vector3.RIGHT)
		&"chi":
			one.action = &"lightning_ball"


## Sample the motor after each tick and compare with the segment timeline.
func _play(kind: StringName, scale := 1.0) -> void:
	await _idle()
	_fire(kind)
	if kind == &"chi":
		await _ticks(1)
	var segments: Array = EXPECTED[kind]
	var total := 0.0
	for segment: Vector3 in segments:
		total += segment.z
	var tick := 0
	var end := 0.0
	for segment: Vector3 in segments:
		var first := tick
		end += segment.z
		while tick < roundi(end * hz):
			var want := Vector2(segment.x, segment.y) * scale
			_check(_motor().is_equal_approx(want), "%s tick %d: %s, want %s" % [kind, tick, _motor(), want])
			if tick == first and want != Vector2.ZERO:
				_check(is_equal_approx(Input.get_joy_vibration_duration(PADS[0]), segment.z),
						"%s finite duration" % kind)
			await _ticks(1)
			tick += 1
	_check(_motor() == Vector2.ZERO, "%s stops after %.2f s" % [kind, total])
	await _ticks(3)
	_check(_motor() == Vector2.ZERO, "%s stays stopped" % kind)


func _envelopes() -> void:
	var shapes := {}
	for kind in EXPECTED:
		await _play(kind)
		shapes[str(EXPECTED[kind])] = kind
	_check(shapes.size() == 8, "eight distinct envelopes")


func _scaling() -> void:
	for level in [.25, .5, .75]:
		pads.rumble_intensity = level
		for kind in EXPECTED:
			await _play(kind, level)
	pads.rumble_intensity = 0
	for kind in EXPECTED:
		await _idle()
		_fire(kind)
		await _ticks(2)
		_check(_motor() == Vector2.ZERO, "zero intensity " + kind)
	pads.rumble_intensity = 1
	for global in [true, false]:
		for kind in EXPECTED:
			await _idle()
			if global:
				pads.rumble_enabled = false
			else:
				adapter.set_seat_enabled(0, false)
			_fire(kind)
			await _ticks(2)
			_check(_motor() == Vector2.ZERO, "muted " + kind)
			pads.rumble_enabled = true
			adapter.set_seat_enabled(0, true)
	await _idle()
	adapter.set_seat_enabled(0, false)
	two.impact.emit(false)
	_check(_motor(1) != Vector2.ZERO, "one player muted, the other not")
	adapter.set_seat_enabled(0, true)
	# Mute during an envelope, then unmute: the tail must not resume.
	for global in [true, false]:
		await _idle()
		_fire(&"ko")
		await _ticks(2)
		if global:
			pads.rumble_enabled = false
		else:
			adapter.set_seat_enabled(0, false)
		await _ticks(1)
		_check(_motor() == Vector2.ZERO, "mute stops")
		pads.rumble_enabled = true
		adapter.set_seat_enabled(0, true)
		await _seconds(.4)
		_check(_motor() == Vector2.ZERO, "no tail after unmute")


func _priority() -> void:
	var ladder := [&"chi", &"hit", &"grab", &"big_hit", &"weapon_hit", &"wall_slam", &"ko"]
	await _idle()
	for i in ladder.size():
		var kind: StringName = ladder[i]
		_fire(kind)
		if kind == &"chi":
			await _ticks(1)
			one.action = &""
		var first: Vector3 = EXPECTED[kind][0]
		_check(_motor().is_equal_approx(Vector2(first.x, first.y)), "override by " + kind)
		for lower in i + 1:
			one._hit_state = Fighter.HitTier.LIGHT
			_fire(ladder[lower])
			_check(_motor().is_equal_approx(Vector2(first.x, first.y)),
					"%s cannot replace %s" % [ladder[lower], kind])
		one.action = &""
	adapter.victory(1)
	_check(_motor().is_equal_approx(Vector2(.65, .55)), "victory is highest")
	# The quiet time ends, then a light cue plays again.
	await _idle()
	_fire(&"hit")
	await _ticks(ceili(.2 * hz) - 1)
	_fire(&"hit")
	_check(_motor() == Vector2.ZERO, "quiet time after a pulse")
	await _ticks(2)
	_fire(&"hit")
	_check(_motor() != Vector2.ZERO, "quiet time ends")


func _gameplay() -> void:
	# A real lethal hit sends impact, then KO. The bodies need a physics space.
	await _idle()
	arena.process_mode = Node.PROCESS_MODE_INHERIT
	one.health = 4
	one.spawn_shield = 0
	one.receive_hit(two, 6, Vector3(1, 1, 0), false)
	_check(one.health == 0 and _motor() == Vector2.ONE, "lethal hit plays the KO envelope")
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	# A real light hit on a standing fighter.
	await _idle()
	arena.process_mode = Node.PROCESS_MODE_INHERIT
	one.grounded = true
	one.receive_hit(two, 4, Vector3(.5, 0, 0), false, false, Fighter.HitTier.LIGHT)
	_check(_motor().is_equal_approx(Vector2(.42, .18)), "real light hit")
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	# Every chi power, through the fighter's own state.
	for move in [&"lightning_ball", &"firefly", &"slam", &"meditate"]:
		await _idle()
		one.action = move
		await _ticks(1)
		_check(_motor().is_equal_approx(Vector2(.22, .08)), "chi activation " + move)
		await _seconds(.5)
		_check(_motor() == Vector2.ZERO, "held power does not repeat " + move)
	await _idle()
	one.action = &"punch"
	await _ticks(1)
	_check(_motor() == Vector2.ZERO, "a punch is not chi")
	# Grab lock reaches both players.
	await _idle()
	one.carrying = two
	one.combat_cue.emit(&"grab", Vector3.ZERO)
	_check(_motor(0).is_equal_approx(Vector2(.24, .14)) and _motor(1).is_equal_approx(Vector2(.24, .14)),
			"grab lock on grabber and victim")
	# A carried fighter launches at release, not at wind-up.
	await _seconds(.5)
	one.action = &"throw"
	one.combat_cue.emit(&"whoosh", Vector3.ZERO)
	await _ticks(2)
	_check(_motor() == Vector2.ZERO, "no launch pulse during wind-up")
	one.carrying = null
	await _ticks(1)
	_check(_motor().is_equal_approx(Vector2(.45, .55)), "launch pulse at release")
	# A weapon cue with no damage on this tick is silent.
	await _idle()
	one.damaged_by.emit(two, 6)
	await _ticks(1)
	two.combat_cue.emit(&"weapon_hit", Vector3.ZERO)
	_check(_motor(0) == Vector2.ZERO and _motor(1) == Vector2.ZERO, "stale weapon cue")


func _stops() -> void:
	for kind in EXPECTED:
		# Manual pause, during the envelope.
		await _idle()
		_fire(kind)
		await _ticks(2)
		arena._pause.pause()
		_check(paused and _motor() == Vector2.ZERO, "pause stops " + kind)
		_fire(&"ko")
		_check(_motor() == Vector2.ZERO, "no cue while paused")
		await _seconds(.1)
		arena._pause.resume()
		await _seconds(.6)
		_check(_motor() == Vector2.ZERO, "no tail after resume " + kind)
		# Disconnect and reconnect.
		await _idle()
		_fire(kind)
		await _ticks(2)
		pads.simulate_disconnect(PADS[0])
		_check(_motor() == Vector2.ZERO, "disconnect stops " + kind)
		pads.simulate_connect(PADS[0], "DualSense")
		_check(pads.seat_device(0) == PADS[0], "pad returns")
		await _seconds(.6)
		_check(not paused and _motor() == Vector2.ZERO, "no tail after reconnect " + kind)
	# A tree pause from any source.
	await _idle()
	_fire(&"ko")
	paused = true
	await _ticks(1)
	_check(_motor() == Vector2.ZERO, "tree pause stops")
	# A deliberate pulse during the pause (Identify) is left alone.
	pads.rumble_preset(0, &"throw")
	await _ticks(3)
	_check(_motor() != Vector2.ZERO, "identify works while paused")
	pads.stop_rumble(0)
	# Match end: tie stops everyone, a win leaves only the winner's pulse.
	await _idle()
	one.impact.emit(false)
	two.combat_cue.emit(&"wall_slam", Vector3.ZERO)
	arena.mode.round_ended.emit(0)
	_check(_motor(0) == Vector2.ZERO and _motor(1) == Vector2.ZERO, "tie stops all")
	await _idle()
	two.combat_cue.emit(&"wall_slam", Vector3.ZERO)
	arena.mode.round_ended.emit(1)
	_check(_motor(0).is_equal_approx(Vector2(.65, .55)) and _motor(1) == Vector2.ZERO, "winner only")
	await _seconds(.5)
	_check(_motor(0) == Vector2.ZERO, "victory ends")
	# The KO that ends the match still decays, then stops.
	await _idle()
	two.combat_cue.emit(&"ko", Vector3.ZERO)
	arena.mode.round_ended.emit(1)
	_check(_motor(1) == Vector2.ONE, "final KO is felt")
	await _seconds(.5)
	_check(_motor(1) == Vector2.ZERO, "final KO ends")
	# A seat that turns into a CPU stops.
	await _idle()
	_fire(&"ko")
	arena.bot_seats.append(0)
	await _ticks(1)
	_check(_motor() == Vector2.ZERO, "CPU takeover stops")
	arena.bot_seats.erase(0)
	# Leaving the match during an envelope.
	await _idle()
	_fire(&"ko")
	two.combat_cue.emit(&"ko", Vector3.ZERO)
