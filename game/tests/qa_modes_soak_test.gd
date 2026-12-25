extends SceneTree
## Engineering soak of every versus mode on every stage (bot vs bot to a
## declared result and back to the menu), rematch leak counts, pause
## ownership, scoring invariants, and Challenges rows 1-8 launched through the
## title and challenge menus with a pad (win, fail, pause, quit, retry, leaks).
## Each run covers the one physics rate it was launched with (--fixed-fps).
## With no arguments everything runs. To split a run over parallel processes:
##   -- --section=_matrix --stage=Glade   or   -- --section=_challenges --row=2

const MAIN := preload("res://scenes/main.tscn")
const PAD := 0
const ROUND_SECONDS := 2
const REMATCHES := 4
var rate := 60
var failures := 0
var _ended := 0
var solo_name := "SoloChallenges"
var only := {"section": "", "stage": "", "row": ""}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("[QA_MODES] FAIL %d Hz " % rate, reason)
		failures += 1


func _run() -> void:
	await process_frame
	rate = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = rate
	_check(rate in [60, 120], "launched with --fixed-fps 60 or 120")
	await physics_frame
	await physics_frame
	var started := Time.get_ticks_msec()
	for argument in OS.get_cmdline_user_args():
		for key: String in only:
			if argument.begins_with("--%s=" % key):
				only[key] = argument.trim_prefix("--%s=" % key)
	var ran := 0
	for section: Callable in [_matrix, _rematch_leaks, _limit_and_scores, _pause_flow, _challenges]:
		if only.section != "" and section.get_method() != only.section:
			continue
		ran += 1
		await section.call()
		print("[QA_MODES] %s done, %d failures, %.0f s" % [section.get_method(), failures,
				(Time.get_ticks_msec() - started) / 1000.0])
	_check(ran > 0, "no section named '%s'" % only.section)
	if failures == 0:
		print("[QA_MODES] PASS %d Hz" % rate)
	else:
		printerr("[QA_MODES] FAIL %d checks at %d Hz" % [failures, rate])
	quit(int(failures > 0))


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _host() -> Node:
	var main := MAIN.instantiate()
	root.add_child(main)
	await process_frame
	main.player_count = 2
	main.bot_seats.assign([0, 1])
	main.bot_difficulty.assign([1, 1, 1, 1])
	main.menu.bot_seed = 7
	return main


## Start one bot duel and run it to the menu. Returns the arena's final state.
func _play(main: Node, stage: String, mode: String, limit := 0, seconds := ROUND_SECONDS,
		prep := Callable()) -> Dictionary:
	var out := {"ok": false, "winner": -2, "scores": [], "ended": 0}
	_ended = 0
	main._start_match(stage, mode, false, seconds, limit, false)
	await physics_frame
	var arena := main.get_node_or_null("GladeMatch")
	var label := "%s / %s" % [stage, mode]
	_check(arena != null, label + " starts")
	if arena == null:
		return out
	_check(arena.mode_name == mode and not main.menu.visible
			and main.menu.process_mode == Node.PROCESS_MODE_DISABLED, label + " menu hidden while playing")
	arena.mode.round_ended.connect(func(_w: int) -> void: _ended += 1)
	if prep.is_valid():
		prep.call(arena)
	# Round + winner hold + 3 s result + slack, then the match must be gone.
	var budget := (seconds + 12) * rate
	var winner_seen := false
	var last_scores: Array = []
	for t in budget:
		await physics_frame
		if not is_instance_valid(arena) or arena.is_queued_for_deletion():
			break
		for i in arena.fighters.size():
			if arena.mode.scores[i] < 0:
				_check(false, label + " negative score seat %d" % i)
		if arena.mode.winner >= 0:
			if not winner_seen:
				winner_seen = true
				last_scores = Array(arena.mode.scores)
				out.winner = arena.mode.winner
			else:
				_check(Array(arena.mode.scores) == last_scores, label + " score changed after winner")
	out.scores = last_scores
	out.ended = _ended
	_check(winner_seen, label + " declared a result")
	_check(_ended == 1, label + " round_ended fired %d times" % _ended)
	await process_frame
	await process_frame
	_check(not main.has_node("GladeMatch"), label + " arena removed (soft-lock)")
	_check(main.menu.visible and main.menu.process_mode == Node.PROCESS_MODE_INHERIT, label + " menu restored")
	_check(not paused, label + " tree left paused")
	_check(Engine.time_scale == 1.0, label + " time_scale restored")
	out.ok = winner_seen and not main.has_node("GladeMatch")
	return out


func _matrix() -> void:
	var main := await _host()
	var runs := 0
	for stage: String in main.menu.STAGES:
		if only.stage != "" and stage != only.stage:
			continue
		if not ResourceLoader.exists(main.menu.stage_path(stage)):
			continue
		for mode: String in main.menu.MODES:
			var r := await _play(main, stage, mode)
			runs += int(r.ok)
	_check(runs >= (4 if only.stage != "" else 20), "matrix ran %d combos" % runs)
	main.free()
	await process_frame


func _snapshot() -> Dictionary:
	return {
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"bodies": int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
	}


func _rematch_leaks() -> void:
	var main := await _host()
	for mode: String in main.menu.MODES:
		await _play(main, "Glade", mode)  # warm caches and one-shot autoload nodes
		await _ticks(rate / 2)
		var before := _snapshot()
		var tree_timers_before := get_processed_tweens().size() if has_method("get_processed_tweens") else 0
		for n in REMATCHES:
			await _play(main, "Glade", mode)
		await _ticks(rate / 2)
		var after := _snapshot()
		var label := "%s x%d rematches" % [mode, REMATCHES]
		_check(after.nodes <= before.nodes + 2, label + " leaked nodes %d -> %d" % [before.nodes, after.nodes])
		_check(after.orphans <= before.orphans + 2, label + " leaked orphans %d -> %d" % [before.orphans, after.orphans])
		_check(after.bodies <= before.bodies + 2, label + " leaked physics objects %d -> %d" % [before.bodies, after.bodies])
		_check(get_processed_tweens().size() <= tree_timers_before + 2, label + " leaked tweens")
	main.free()
	await process_frame


func _limit_and_scores() -> void:
	var main := await _host()
	# KO limit ends a Deathmatch long before the clock. A second KO after the
	# winner is decided must not score again.
	var ko_twice := func(arena: Node) -> void:
		arena.mode.round_ended.connect(func(_w: int) -> void:
			for f in arena.fighters:
				f.health = 0)
		arena.fighters[1].health = 0
	var r := await _play(main, "Glade", "Deathmatch", 1, 60, ko_twice)
	_check(r.winner == 1 and r.scores[0] == 1, "KO limit winner and single score: %s" % [r])
	# Simultaneous KO: tie, nobody scores a win.
	var both := func(arena: Node) -> void:
		for f in arena.fighters:
			f.health = 0
	r = await _play(main, "Glade", "Deathmatch", 1, 60, both)
	_check(r.winner == 0, "simultaneous KO tie %s" % [r])
	# Dodgeball with seat 0 eliminated must credit seat 1 exactly.
	var dodge := func(arena: Node) -> void:
		arena.fighters[0].receive_hit(arena.fighters[1], 1000, Vector3(4, 4, 0), false)
	r = await _play(main, "Glade", "Dodgeball", 1, 60, dodge)
	_check(r.winner == 2 and r.scores[1] >= 1 and r.scores[0] == 0, "dodgeball KO credit %s" % [r])
	# Zero clock and zero limit: a timed round still resolves.
	r = await _play(main, "Whale Restaurant", "King of the Hill", 0, 1)
	_check(r.winner >= 0, "1 s timed round resolves")
	main.free()
	await process_frame


func _pause_flow() -> void:
	var main := await _host()
	main._start_match("Glade", "Deathmatch", false, 30, 0, false)
	await _ticks(rate / 2)
	var arena: Node = main.get_node("GladeMatch")
	var pause = arena._pause
	var tick: int = arena.sim_tick
	var left: float = arena.mode.remaining
	pause.pause()
	_check(paused, "pause freezes the tree")
	await _ticks(rate)
	_check(arena.sim_tick == tick and is_equal_approx(arena.mode.remaining, left), "no ticks or clock while paused")
	pause.pause()  # double pause must not need two resumes
	pause.resume()
	_check(not paused, "single resume after double pause")
	await _ticks(rate / 2)
	_check(arena.sim_tick > tick and arena.mode.remaining < left, "clock resumes")
	# Pause then quit to the menu: tree unpaused, arena gone, menu usable.
	pause.pause()
	pause.quit_to_menu()
	_check(not paused, "quit from pause unpauses")
	await _ticks(2)
	await process_frame
	_check(not main.has_node("GladeMatch") and main.menu.visible, "quit from pause returns to menu")
	# Pause in the middle of the reset delay after a KO, and after the winner.
	main._start_match("Glade", "Deathmatch", false, 30, 1, false)
	await physics_frame
	arena = main.get_node("GladeMatch")
	arena.fighters[1].health = 0
	await _ticks(2)
	arena._pause.pause()
	var hold: int = arena._winner_hold
	await _ticks(rate)
	_check(arena._winner_hold == hold and arena.mode.winner == 1, "pause freezes the winner hold")
	arena._pause.resume()
	var guard := 0
	while is_instance_valid(arena) and not arena.is_queued_for_deletion() and guard < rate * 10:
		await physics_frame
		guard += 1
	await process_frame
	_check(not main.has_node("GladeMatch") and main.menu.visible and not paused, "resume then result returns to menu")
	await _rematch_choice(main, true)
	await _rematch_choice(main, false)
	main.free()
	await process_frame
	paused = false


## Results card with a rematch offer: the physics clock waits for a choice,
## Accept on the top row requests a rematch, Cancel leaves without one.
func _rematch_choice(main: Node, accept: bool) -> void:
	var label := "rematch card accept=%s" % accept
	main._start_match("Glade", "Deathmatch", false, 30, 1, false)
	await physics_frame
	var arena: Node = main.get_node("GladeMatch")
	arena.hud.controller.offer_rematch = true
	arena.fighters[1].health = 0
	var guard := 0
	while arena.hud.result < 0 and guard < rate * 8:
		await physics_frame
		guard += 1
	await _ticks(2)
	var overlay = arena.hud.controller
	_check(arena.hud.result >= 0 and overlay.visible, label + " shows choices")
	await _ticks(rate * 4)  # longer than the auto-return clock
	_check(is_instance_valid(arena) and not arena.is_queued_for_deletion(), label + " waits for input")
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER if accept else KEY_ESCAPE
	event.physical_keycode = event.keycode
	event.pressed = true
	root.push_input(event)
	await _ticks(2)
	await process_frame
	await process_frame
	_check(not main.has_node("GladeMatch") and main.menu.visible and not paused,
			label + " returns to menu (arena gone=%s)" % (not main.has_node("GladeMatch")))


# --- Challenges -------------------------------------------------------------

func _button(button: JoyButton, pressed: bool) -> void:
	root.get_node("Pads").simulate_button(PAD, button, pressed)
	Input.flush_buffered_events()


func _tap(button: JoyButton) -> void:
	_button(button, true)
	_button(button, false)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _stick(x: float) -> void:
	root.get_node("Pads").simulate_motion(PAD, JOY_AXIS_LEFT_X, x)
	Input.flush_buffered_events()


## Title -> CHALLENGES with a pad, as a player gets there.
func _open_challenges(main: Node) -> Node:
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(main.front.title.cursor == main.front.Title.Item.CHALLENGES, "title cursor on CHALLENGES")
	_tap(JOY_BUTTON_A)
	await process_frame
	for child in main.get_children():
		if child.has_method("start_challenge"):
			return child
	return null


## Move the challenge menu to a row and press accept. Earlier rows are marked
## cleared first so a progression lock cannot hide a row from this test.
func _launch(solo: Node, row: int) -> bool:
	for earlier in row:
		solo.menu.awards[earlier] = maxi(1, solo.menu.awards.get(earlier, 0))
	for i in solo.menu.ROWS.size():
		if solo.menu.selection == row:
			break
		_tap(JOY_BUTTON_DPAD_DOWN)
	_check(solo.menu.selection == row, "menu cursor reaches row %d" % row)
	_tap(JOY_BUTTON_A)
	await _ticks(2)
	# The host's objective card comes first.
	_check(solo.briefing and not solo.active, "objective card before row %d" % row)
	_tap(JOY_BUTTON_A)
	await _ticks(2)
	return solo.mode == row and solo.active and solo.arena != null and not solo.menu.visible


func _expire(solo: Node) -> void:
	solo.seconds_left = 0.01
	await _ticks(3)


## Results, Statistics, then Quit to Menu returns to the challenge list.
func _leave_results(solo: Node, label: String) -> void:
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)
	_check(solo.arena.hud.page == solo.arena.hud.Page.AGAIN, label + " statistics, then Retry or Quit")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await process_frame
	_check(solo.menu.visible and solo.arena == null and not solo.active and not paused,
			label + " results dismiss to the list")


func _challenges() -> void:
	var pads := root.get_node("Pads")
	pads.simulate_connect(PAD, "Xbox Wireless Controller")
	var main := MAIN.instantiate()
	root.add_child(main)
	await process_frame
	main.begin_title()
	_tap(JOY_BUTTON_A)
	var solo := await _open_challenges(main)
	_check(solo != null, "title opens the Challenges list")
	if solo == null:
		main.free()
		return
	_check(solo.menu.ROWS.size() == 9, "Tutorial plus eight challenges listed")
	var completed := [0]
	solo.challenge_completed.connect(func(_m: int, _s: int, _t: int) -> void: completed[0] += 1)
	var playable: Array[int] = []
	for row in range(1, 9):
		if only.row != "" and row != int(only.row):
			continue
		var label := "challenge %d '%s'" % [row, solo.menu.ROWS[row]]
		if not await _launch(solo, row):
			_check(false, label + " cannot be launched from the menu")
			if solo.mode >= 0:
				solo.show_menu()
			continue
		playable.append(row)
		await _challenge(solo, row, label, completed)
	print("[QA_MODES] playable challenge rows %s of 1-8" % [playable])
	await _challenge_leaks(solo, playable)
	# Back out of the list, then re-enter: the title must still respond.
	_tap(JOY_BUTTON_B)
	await _ticks(2)
	await process_frame
	_check(main.front.title.visible and not main.has_node(NodePath(solo_name)) and not paused,
			"Back from the Challenges list returns to the title")
	main.free()
	for seat in 4:
		pads.leave(seat)
	pads.simulate_disconnect(PAD)
	await process_frame


func _challenge(solo: Node, row: int, label: String, completed: Array) -> void:
	solo_name = solo.name
	var cuts: Array = solo.CUTS[row]
	_check(solo.score == 0 and solo.medal == 0 and solo.seconds_left > 0, label + " fresh start")
	var clock: float = solo.seconds_left
	await _ticks(rate / 2)
	_check(is_equal_approx(solo.seconds_left, clock - 0.5), label + " clock runs at real time")

	# Pause: Start freezes, Start resumes, clock does not move meanwhile.
	_tap(JOY_BUTTON_START)
	clock = solo.seconds_left
	await _ticks(rate / 2)
	_check(paused and solo.seconds_left == clock, label + " pad pause freezes the clock")
	_tap(JOY_BUTTON_START)
	await _ticks(2)
	_check(not paused and solo.seconds_left < clock, label + " pad resume")

	# Fail: clock runs out with nothing scored.
	var before: int = completed[0]
	await _expire(solo)
	_check(not solo.active and solo.arena.hud.results and solo.medal == 0 and solo.score == 0,
			label + " timeout with no score fails")
	await _ticks(rate / 2)
	solo._award(1000)
	_check(completed[0] == before + 1 and solo.score == 0, label + " ends once, score sealed")
	await _leave_results(solo, label + " fail")

	# Win: one real scoring event counted once, then up to the top medal.
	if not await _launch(solo, row):
		_check(false, label + " relaunch after a fail")
		return
	await _real_score(solo, row, label)
	solo._award(cuts[3] - solo.score)
	_check(solo.medal == 4 and solo.score == cuts[3], label + " top medal at its cut")
	before = completed[0]
	await _expire(solo)
	_check(not solo.active and completed[0] == before + 1, label + " win ends once")
	_check(solo.menu.records.get(row, 0) == cuts[3] and solo.menu.awards.get(row, 0) == 4,
			label + " win recorded")
	await _leave_results(solo, label + " win")

	# Retry that ends in a KO: keeps the best, counts once even with time up too.
	if not await _launch(solo, row):
		_check(false, label + " retry after a win")
		return
	_check(solo.score == 0 and solo.medal == 0, label + " retry starts clean")
	before = completed[0]
	solo.arena.player.health = 0
	solo.seconds_left = 0.001
	await _ticks(rate / 2)
	_check(not solo.active and completed[0] == before + 1, label + " KO on the buzzer ends once")
	_check(solo.menu.records.get(row, 0) == cuts[3] and solo.menu.awards.get(row, 0) == 4,
			label + " poor retry keeps record and medal")
	await _leave_results(solo, label + " KO")

	# Walking to either end must not leave the player below the world.
	if not await _launch(solo, row):
		_check(false, label + " launch for bounds walk")
		return
	var x: float = solo.arena.player.pelvis.global_position.x
	var travelled := 0.0
	var lowest := 0.0
	for leg in [[1.0, 3], [-1.0, 5]]:
		_stick(leg[0])
		for i in int(leg[1]) * rate:
			await physics_frame
			if not solo.active:
				break
			var at: Vector3 = solo.arena.player.pelvis.global_position
			travelled = maxf(travelled, absf(at.x - x))
			lowest = minf(lowest, at.y)
	_stick(0.0)
	_check(travelled > 0.5, label + " stick moves the player (%.2f)" % travelled)
	_check(not solo.active or lowest > -3.0, label + " player fell to y=%.1f with the run live" % lowest)

	# Quit mid-run from pause (B), then from the keyboard (Esc).
	if not solo.active:
		solo.show_menu()
		await _launch(solo, row)
	before = completed[0]
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(solo.menu.visible and solo.arena == null and not paused and completed[0] == before,
			label + " quit from pause, no result recorded")
	if await _launch(solo, row):
		_key(KEY_ESCAPE)
		await process_frame
		_check(solo.menu.visible and solo.arena == null and completed[0] == before, label + " Esc quits")
	else:
		_check(false, label + " relaunch after quitting")


## One scoring event through the challenge's own sampling, held for many ticks.
func _real_score(solo: Node, row: int, label: String) -> void:
	var player: Node3D = solo.arena.player
	match row:
		1:
			solo.arena.fighters[1].health = 0
			await _ticks(rate / 2)
			_check(solo.score == 250 and solo.defeats == 1, label + " one KO scores once: %d" % solo.score)
		2:
			solo.targets.discs[0].global_position = player.pelvis.global_position + Vector3(2.4, .24, 0)
			_key(KEY_F)
			await _ticks(rate * 7 / 10)
			_check(solo.score == 100 and solo.targets.discs.size() == 4,
					label + " one throw breaks one target once: %d" % solo.score)
		4:
			var deck: Node = get_first_node_in_group(&"one_way_platform")
			var joint := PinJoint3D.new()
			player.add_child(joint)
			joint.node_a = joint.get_path_to(player.bodies.LowerArmL)
			joint.node_b = joint.get_path_to(deck)
			player.grip = joint
			player.grounded = false
			for i in 5:
				solo._acrobatics()
			_check(solo.score == 50 and solo.combo == 1, label + " one grip scores once: %d" % solo.score)
			player.release_action()
		3:
			var fish: Node = solo.arena.mode
			fish.thrower = 0
			fish.prop.global_position = fish.basket.to_global(Vector3.UP * .1)
			fish.previous = fish.basket.to_global(Vector3.UP * .4)
			fish.prop.linear_velocity = -fish.basket.global_basis.y.normalized() * 5
			await _ticks(rate / 4)
			_check(solo.drill.fish == 1 and solo.score == 500, label + " one goal scores once: %d" % solo.score)
		5, 7:
			solo.arena.fighters[1].health = 0
			await _ticks(rate / 4)
			var king: int = solo.drill.king * 20 if row == 5 else 0
			_check(solo.drill.defeated == 1 and solo.score == 100 + king, label + " one KO scores once: %d" % solo.score)
		6:
			var disc: Node3D = solo.drill.targets.discs[0]
			player.press(&"firefly", Vector2.UP)
			for i in rate / 3:
				disc.global_position = player._tip()
				await physics_frame
				if not is_instance_valid(disc) or disc.is_queued_for_deletion():
					break
			_check(solo.score == 75 and solo.drill.broken[0] == 1, label + " one break scores once: %d" % solo.score)
		8:
			var frog: Node = solo.drill.frog
			frog.receive_hit(player, 2, Vector3(0, 9, 0), false)
			await _ticks(rate / 4)
			frog.receive_hit(player, 2, Vector3(0, 4, 0), false)
			await _ticks(rate / 4)
			_check(solo.score == 25, label + " one air hit scores once: %d" % solo.score)
		_:
			# A new row needs its own scoring probe before it counts as tested.
			_check(false, label + " has no real-scoring probe in this test")


func _challenge_leaks(solo: Node, rows: Array[int]) -> void:
	for row in rows:
		var label := "challenge %d x4 relaunches" % row
		var before := {}
		for i in 5:
			if not await _launch(solo, row):
				_check(false, label + " launch %d" % i)
				break
			await _ticks(rate / 4)
			solo.show_menu()
			await _ticks(rate / 4)
			if i == 0:
				before = _snapshot()
		var after := _snapshot()
		for key: String in before:
			_check(after[key] <= before[key] + 2, "%s leaked %s %d -> %d" % [label, key, before[key], after[key]])
