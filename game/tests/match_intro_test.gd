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
		_check(absf(at.x / view.x - .5) < .03 and absf(at.y / view.y - .5) < .06, "fighter %d centred, at %s of %s" % [seat + 1, at, view])
		_check(intro.global_position.z < wide - 1, "close-up %d is nearer than the wide shot" % (seat + 1))
		for i in 4:
			_check(arena.fighters[i].free_pose == (i == seat and seat > 0), "only the introduced CPU poses, seat %d on turn %d" % [i, seat])
		if seat == 0:
			# An attack does nothing. Triggers plus sticks pose.
			var hp: float = arena.fighters[1].health
			_tap(arena, KEY_F)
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


func _tap(_arena_node: Node, key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event)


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
	arena.free()
	for i in 5:
		await physics_frame
	_check(root.get_node_or_null("GladeMatch") == null, "leaving mid-introduction is clean")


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
