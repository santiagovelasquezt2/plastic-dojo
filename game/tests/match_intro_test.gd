extends SceneTree
## Fighter introductions before "Go!", reference 4RphqKqOZOE 0-12 s and
## cOZJkHw1MEw 60-72 s. Run at --fixed-fps 60 and 120.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const MAIN := preload("res://scenes/main.tscn")
var cases := 0
var failures := 0
var hz := 60
var pads: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[INTRO] FAIL ", what)


func _arena(count: int, bots: Array[int], mode := "Deathmatch") -> Node:
	var arena := MATCH.instantiate()
	arena.player_count = count
	arena.bot_seats.assign(bots)
	arena.roster_locked = true
	arena.mode_name = mode
	arena.seconds = 60
	arena.introduce = true
	root.add_child(arena)
	return arena


func _until(arena: Node, seconds: float) -> void:
	while arena.intro and arena.intro.age < seconds - .001:
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	await _four()
	await _pair()
	await _held_pose()
	await _opening_shot()
	await _interrupted()
	await _front()
	print("[INTRO] %s %d cases, %d failures at %d Hz" % ["PASS" if failures == 0 else "FAIL", cases, failures, hz])
	quit(1 if failures else 0)


func _four() -> void:
	var arena := _arena(4, [1, 2, 3])
	var intro: Camera3D = arena.intro
	var starts: Array[Vector3] = []
	for f in arena.fighters:
		starts.append(f.pelvis.global_position)
	_check(intro.is_current() and arena.hud.introducing and arena.hud.banner == "", "opens on the wide shot without Go or the clock")
	await process_frame
	_check(intro._caption.size.is_equal_approx(root.get_visible_rect().size), "captions cover the screen, size %s" % intro._caption.size)
	await _until(arena, 1.5)
	_check(intro.seat == -1, "no caption in the first 1.5 s")
	var wide: float = intro.global_position.z
	for seat in 4:
		var begin := 1.65 + 2.0 * seat
		await _until(arena, begin + .1)
		_check(intro.seat == seat, "caption %d on at %.2f s, seat is %d" % [seat + 1, begin, intro.seat])
		await _until(arena, begin + 1.0)
		var at: Vector2 = intro.unproject_position(arena.fighters[seat].pelvis.global_position)
		var view := root.get_visible_rect().size
		_check(absf(at.x / view.x - .5) < .03 and absf(at.y / view.y - .56) < .04, "fighter %d framed, at %s of %s" % [seat + 1, at, view])
		var words: float = intro.unproject_position(intro.caption_point()).y / view.y
		_check(absf(words - .84) < .03, "caption %d under the feet, at %.3f" % [seat + 1, words])
		_check(intro.global_position.z < wide - 1, "close-up %d is nearer than the wide shot" % (seat + 1))
		for i in 4:
			_check(arena.fighters[i].free_pose == (i == seat and seat > 0), "only the introduced CPU poses, seat %d on turn %d" % [i, seat])
		if seat == 0:
			# An attack does nothing. Triggers plus sticks pose.
			var hp: float = arena.fighters[1].health
			_tap(KEY_F)
			await physics_frame
			await physics_frame
			_check(arena.fighters[0].action == &"" and arena.fighters[1].health == hp, "attacks wait for Go")
		await _until(arena, begin + 1.9)
		_check(intro.seat == seat, "caption %d still on after 1.9 s" % (seat + 1))
	_check(arena.mode.remaining == 60.0 and arena.sim_tick == 0, "the clock has not started")
	for i in 4:
		var drift: float = absf(arena.fighters[i].pelvis.global_position.x - starts[i].x)
		_check(drift < .35, "fighter %d stayed on its spawn, drift %.2f" % [i + 1, drift])
	await _until(arena, 9.8)
	_check(intro.seat == -1, "last caption is off by 9.8 s")
	await _until(arena, 11.2)
	_check(arena.intro != null, "Go is not early")
	for i in ceili(.2 * hz):
		await physics_frame
	_check(arena.intro == null and arena.hud.banner == "Go!" and not arena.hud.introducing, "Go and the clock at 11.35 s")
	_check(arena.camera.is_current(), "play resumes on the arena camera")
	for i in hz:
		await physics_frame
	_check(arena.mode.remaining < 59.2 and arena.mode.remaining > 58.7, "the clock runs from Go, %.2f left" % arena.mode.remaining)
	for f in arena.fighters:
		_check(not f.free_pose, "poses end with the introduction")
	arena.free()


func _tap(key: Key) -> void:
	_hold(key, true)
	_hold(key, false)


func _pair() -> void:
	var arena := _arena(2, [0, 1], "King of the Hill")
	var ticks := 0
	while arena.intro and ticks < 20 * hz:
		await physics_frame
		ticks += 1
	_check(absf(ticks / float(hz) - 7.35) < .06, "two fighters take 7.35 s, took %.2f" % (ticks / float(hz)))
	_check(arena.mode.score_for(0) == 0 and arena.mode.score_for(1) == 0, "nobody scores before Go")
	# Leaving during an introduction must not leave anything behind.
	arena.free()
	arena = _arena(2, [0, 1])
	await _until(arena, 2.0)
	var intro: WeakRef = weakref(arena.intro)
	var caption: WeakRef = weakref(arena.intro._caption)
	arena.free()
	for i in 5:
		await physics_frame
	_check(intro.get_ref() == null and caption.get_ref() == null, "leaving mid-introduction frees its camera and caption")
	arena = _arena(2, [0, 1])
	_check(root.get_camera_3d() == arena.intro and arena.hud.introducing, "the next match introduces from the start")
	arena.free()


func _front() -> void:
	for on in [true, false]:
		var host := MAIN.instantiate()
		root.add_child(host)
		host.introductions = on
		host.begin_title()
		await process_frame
		host._start_match("Glade", "Deathmatch", false, 60, 0, false)
		await process_frame
		var arena := host.get_node_or_null("GladeMatch")
		_check(arena != null and (arena.intro != null) == on, "front end %s introductions" % ("shows" if on else "omits"))
		if on:
			host.front.replaying = true
			arena.free()
			host._start_match("Glade", "Deathmatch", false, 60, 0, false)
			await process_frame
			arena = host.get_node_or_null("GladeMatch")
			_check(arena != null and arena.intro == null, "a rematch goes straight to Go")
		host.free()
		await process_frame


func _hold(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	# The router believes only keys the engine also sees as held.
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## A pose still held at "Go!" must not take the controls away.
func _held_pose() -> void:
	for mode in ["Deathmatch", "Capture the Fish", "Dodgeball", "King of the Hill"]:
		var arena := _arena(2, [], mode)
		await _until(arena, 5.0)
		_hold(KEY_E, true)
		_hold(KEY_A, true)
		for i in 5:
			await physics_frame
		var player = arena.fighters[0]
		_check(player.free_pose, mode + ": a player poses during the introduction")
		await process_frame
		_check(arena.intro._caption.hint.get("kind") == &"keyboard", mode + ": the hint shows keys to a keyboard player")
		while arena.intro:
			await physics_frame
		for i in ceili(.2 * hz):
			await physics_frame
		# Free Pose is a general move, not a hill rule: n7a2gDxcmUo 29:18 shows its card in the Tutorial.
		_check(player.free_pose, mode + ": a held pose lasts after Go")
		_hold(KEY_E, false)
		var from: float = player.pelvis.global_position.x
		for i in hz / 2:
			await physics_frame
		var walked: float = from - player.pelvis.global_position.x
		_check(not player.free_pose and walked > .4, "%s: walks after a held pose, moved %.2f" % [mode, walked])
		_hold(KEY_A, false)
		arena.free()
		await physics_frame


## CPU poses do not end the held opening picture. Acting or walking does.
func _opening_shot() -> void:
	var arena := _arena(2, [])
	_check(arena.camera.hold_opening, "a Glade duel opens on a held picture")
	await _until(arena, 4.0)
	_hold(KEY_E, true)
	_hold(KEY_A, true)
	for i in ceili(.3 * hz):
		await physics_frame
	_hold(KEY_E, false)
	_hold(KEY_A, false)
	while arena.intro:
		await physics_frame
	for i in hz / 4:
		await physics_frame
	_check(arena._stances[0].released and arena.camera.hold_opening, "a pose keeps the opening picture")
	arena._intro_poses[1] = arena.fighters[1].pelvis.global_position.x
	arena._stances[1].release()
	await physics_frame
	_check(arena.camera.hold_opening and arena._still_posed(1), "standing after a pose still holds it")
	arena.fighters[1].grounded = false
	_check(not arena._still_posed(1), "a jump ends the hold")
	arena.fighters[1].grounded = true
	_hold(KEY_D, true)
	for i in hz:
		await physics_frame
	_hold(KEY_D, false)
	_check(not arena.camera.hold_opening, "walking lets the camera go")
	arena.free()
	await physics_frame


func _plug(id: int, unit: int) -> void:
	pads.simulate_connect(id, "Xbox Wireless Controller", "030000005e040000130b000011050000", 0x045e, 0x0b13, "unit-%d" % unit)


func _interrupted() -> void:
	for id in 2:
		_plug(id, id)
		pads.join(id, id)
	var arena := _arena(2, [])
	await _until(arena, 2.5)
	await process_frame
	var unit: float = root.get_visible_rect().size.y / 720
	var hint: Dictionary = arena.intro._caption.hint
	_check(hint.get("kind") == &"xbox" and hint.player == 0, "the hint shows a pad to a pad player")
	var margin: int = pads.overscan
	for step in [0, 4]: # Adjust Screen at 0 and 10 percent.
		pads.overscan = step
		await process_frame
		await process_frame
		var place: Transform2D = arena.intro._caption.hint.place
		var inset: Vector2 = Vector2(128, 72) * unit * (step / 4.0)
		_check(is_equal_approx(place.get_scale().x, unit * (1 - .2 * step / 4.0)) and place.origin.x >= inset.x
				and (place * Vector2(0, 90)).y <= root.get_visible_rect().size.y - inset.y, "the hint stays in the safe area, step %d at %s" % [step, place])
	pads.overscan = margin
	var age: float = arena.intro.age
	arena._pause.pause()
	for i in hz / 2:
		await process_frame
	_check(paused and arena.intro.age == age, "a pause stops the introduction")
	_check(not arena.intro._caption.visible, "nothing is drawn over the pause card")
	arena._pause.resume()
	await process_frame
	await process_frame
	_check(not paused and arena.intro._caption.visible, "the caption returns after a pause")
	# Losing a pad mid-pose.
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1.0)
	pads.simulate_motion(0, JOY_AXIS_TRIGGER_LEFT, 1.0)
	for i in 4:
		await physics_frame
	_check(arena.fighters[0].free_pose, "a pad poses")
	pads.simulate_disconnect(0)
	await process_frame
	await process_frame
	# Reference has no card for a lost pad. The match goes on, and nobody is left posing.
	_check(not paused and arena.intro._caption.visible, "a lost pad neither pauses nor hides the caption")
	for i in 4:
		await physics_frame
	_check(not arena.fighters[0].free_pose, "a lost pad lets go of the pose")
	_plug(7, 0)
	for i in maxi(4, hz / 10):
		await process_frame
	_check(not paused and arena.intro != null, "a returning pad does not disturb the introduction")
	pads.simulate_motion(7, JOY_AXIS_LEFT_X, 1.0)
	pads.simulate_motion(7, JOY_AXIS_TRIGGER_LEFT, 1.0)
	for i in 4:
		await physics_frame
	_check(arena.fighters[0].free_pose, "a returning pad has its seat back and poses")
	pads.simulate_motion(7, JOY_AXIS_LEFT_X, 0.0)
	pads.simulate_motion(7, JOY_AXIS_TRIGGER_LEFT, 0.0)
	while arena.intro:
		await physics_frame
	await physics_frame
	_check(not arena.fighters[0].free_pose and not arena.hud.introducing, "and the match starts normally")
	arena.free()
	for id in 2:
		pads.leave(id)
		pads.simulate_disconnect([7, 1][id])
	await physics_frame
