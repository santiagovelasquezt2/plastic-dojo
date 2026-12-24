extends SceneTree
## Engineering soak of every versus mode on every stage (bot vs bot to a
## declared result and back to the menu), rematch leak counts, pause
## ownership, scoring invariants and the three solo challenges (win + fail).

const MAIN := preload("res://scenes/main.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const ROUND_SECONDS := 2
const REMATCHES := 4
var rate := 60
var failed := false
var _ended := 0
var _finished := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("[QA_MODES] FAIL %d Hz " % rate, reason)
		failed = true


func _run() -> void:
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await physics_frame
		await _matrix()
		await _rematch_leaks()
		await _limit_and_scores()
		await _pause_flow()
		await _solo()
		if failed:
			quit(1)
			return
		print("[QA_MODES] %d Hz complete" % hz)
	print("[QA_MODES] PASS")
	quit()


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
		if not ResourceLoader.exists(main.menu.stage_path(stage)):
			continue
		for mode: String in main.menu.MODES:
			var r := await _play(main, stage, mode)
			runs += int(r.ok)
	_check(runs >= 20, "matrix ran %d combos" % runs)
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
		arena.fighters[0].health = 0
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


func _solo() -> void:
	var solo := SOLO.instantiate()
	root.add_child(solo)
	await process_frame
	for row in [Game.Mode.SURVIVAL, Game.Mode.SHARPSHOOTER, Game.Mode.ACROBATICS]:
		var cuts: Array = Game.CUTS[row]
		# Fail: nothing scored, clock runs out -> no medal, record still sane.
		solo.start_challenge(row)
		_check(solo.active and solo.score == 0 and solo.medal == Game.Medal.NONE, "row %d fresh start" % row)
		await _ticks(2)
		solo.seconds_left = 0.01
		await _ticks(3)
		_check(not solo.active and solo.medal == Game.Medal.NONE and solo.score == 0, "row %d timeout fails" % row)
		_check(solo.menu.records.get(row, 0) >= 0, "row %d record not negative" % row)
		var gold_before: int = solo.menu.awards.get(row, 0)
		# Win: reach gold, clock out.
		solo.start_challenge(row)
		await _ticks(2)
		solo._award(cuts[2])
		_check(solo.medal == Game.Medal.GOLD, "row %d gold reachable" % row)
		solo._award(cuts[3] - cuts[2])
		_check(solo.medal == Game.Medal.PLASTIC and solo.score == cuts[3], "row %d plastic at cut" % row)
		solo.seconds_left = 0.01
		await _ticks(3)
		_check(not solo.active and solo.menu.awards.get(row, 0) == Game.Medal.PLASTIC, "row %d win recorded" % row)
		_check(solo.menu.records.get(row, 0) == cuts[3], "row %d record %d" % [row, solo.menu.records.get(row, 0)])
		_check(solo.menu.awards.get(row, 0) >= gold_before, "row %d medal never downgrades" % row)
		# A worse follow-up run keeps record and medal.
		solo.start_challenge(row)
		await _ticks(2)
		solo.seconds_left = 0.01
		await _ticks(3)
		_check(solo.menu.records.get(row, 0) == cuts[3] and solo.menu.awards.get(row, 0) == Game.Medal.PLASTIC,
				"row %d later poor run keeps best" % row)
		# Fail by KO / fall-out, where the mode has one.
		solo.start_challenge(row)
		await _ticks(2)
		solo.arena.player.health = 0
		await _ticks(3)
		_check(not solo.active and solo.arena.hud.results, "row %d player KO ends the run" % row)
		var s: int = solo.score
		solo._award(1000)
		_check(solo.score == s, "row %d no scoring after end" % row)
	# Restart leak check: many launches must not accumulate nodes.
	solo.start_challenge(Game.Mode.SURVIVAL)
	solo.show_menu()
	await _ticks(rate / 2)
	var before := _snapshot()
	for i in 4:
		solo.start_challenge(Game.Mode.SHARPSHOOTER)
		await _ticks(2)
		solo.show_menu()
		await _ticks(2)
	await _ticks(rate / 2)
	var after := _snapshot()
	_check(after.nodes <= before.nodes + 2, "solo relaunch leaked nodes %d -> %d" % [before.nodes, after.nodes])
	_check(after.orphans <= before.orphans + 2, "solo relaunch leaked orphans")
	_check(not paused, "solo leaves tree unpaused")
	solo.free()
	await process_frame
