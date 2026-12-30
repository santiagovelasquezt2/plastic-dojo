extends SceneTree
## Adversarial restart and cleanup soak for the solo challenges.
## Each pass dirties a run, then restarts or leaves it from that state. The
## test then looks for leaks, carried-over state and fighters below the floor.
## Both physics rates run in one process, with or without --fixed-fps.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")

const ROWS := [Game.Mode.TUTORIAL, Game.Mode.SURVIVAL, Game.Mode.SHARPSHOOTER, Game.Mode.ACROBATICS]
const CYCLES := 3
const CLOCK_TICKS := 6
const SETTLE := 0.6
## The ambience bed fades for 0.55 s after its arena leaves.
const DRAIN := 0.65
const SOLID := Fighter.WORLD | Fighter.PLATFORM | Fighter.ONE_WAY_SOLID

var failures := 0
var rate := 60
var solo: Game


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr("[QA_CHALLENGES_SOAK] FAIL %d Hz " % rate, reason)


func _ticks(seconds: float) -> void:
	for i in ceili(rate * seconds):
		await physics_frame


## Two process frames flush queue_free and deferred calls.
func _flush() -> void:
	await process_frame
	await process_frame
	await physics_frame


func _key(key: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	root.push_input(event)


func _run() -> void:
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = hz
		await _flush()
		await _soak()
		print("[QA_CHALLENGES_SOAK] %d Hz complete, %d failures" % [hz, failures])
	if failures == 0:
		print("[QA_CHALLENGES_SOAK] PASS")
	quit(1 if failures else 0)


func _soak() -> void:
	var outside := _census()
	solo = SOLO.instantiate()
	solo.save_path = "" # Never the player's own progress.
	root.add_child(solo)
	await _flush()

	# Warmup fills the one-time caches: stages, meshes and the voice pool.
	for row in ROWS:
		solo.start_challenge(row)
		await _ticks(.2)
		solo.show_menu()
	await _drain()
	var baseline := _census()
	var resources := 0

	for cycle in CYCLES:
		await _direct_restarts()
		await _restart_storm()
		await _dirty_survival()
		await _dirty_sharpshooter()
		await _dirty_acrobatics()
		await _dirty_tutorial()
		await _paused_restart()
		solo.show_menu()
		await _drain()
		_check_menu("cycle %d" % cycle)
		_check_census(baseline, _census(), "cycle %d" % cycle)
		# The first cycle can still load debris and result assets.
		var now := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		if cycle > 0:
			_check(now <= resources + 8, "resources grow %d -> %d in cycle %d" % [resources, now, cycle])
		resources = now

	solo.queue_free()
	solo = null
	await _drain()
	var after := _census()
	for key: String in outside:
		# The warmed voice pool stays in the autoload for the process life.
		if key != "voice_players":
			_check(after[key] == outside[key], "teardown %s %d -> %d" % [key, outside[key], after[key]])


func _drain() -> void:
	await _flush()
	await _ticks(DRAIN)
	await _flush()


## Counts that must return to the same value each time the menu is idle.
func _census() -> Dictionary:
	var voices := root.get_node("Voices")
	var pool := voices.find_children("*", "", true, false).size()
	return {
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - pool,
		"voice_players": pool,
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"tweens": get_processed_tweens().size(),
		"timers": root.find_children("*", "Timer", true, false).size(),
		"pad_links": _links(root.get_node("Pads")),
		"voice_links": _links(voices),
		"tree_links": _links(self),
		"window_links": _links(root),
	}


func _links(source: Object) -> int:
	var total := 0
	for info in source.get_signal_list():
		for link in source.get_signal_connection_list(info.name):
			# The test's own awaits are one-shot links on the tree.
			if not link.flags & CONNECT_ONE_SHOT:
				total += 1
	return total


func _check_census(want: Dictionary, got: Dictionary, label: String) -> void:
	for key: String in want:
		if key == "voice_players":
			var cap := 0
			for limit: int in VoiceBank.LIMIT.values():
				cap += limit
			_check(got[key] <= cap, "%s: voice pool %d over %d" % [label, got[key], cap])
		else:
			_check(got[key] == want[key], "%s: %s %d -> %d" % [label, key, want[key], got[key]])


func _check_menu(label: String) -> void:
	_check(solo.mode == -1 and not solo.active and solo.menu.visible, label + ": menu state")
	_check(solo.arena == null and solo.tutorial == null, label + ": scene references cleared")
	_check(solo.get_child_count() == 1, label + ": only the Overlay stays under the root")
	_check(not paused, label + ": tree stays paused")
	_check(solo._hold_dir == 0 and solo._hold_owner == -2 and solo._hold_timer == 0, label + ": cursor hold")
	var voices := root.get_node("Voices")
	_check(voices._pending.is_empty(), label + ": %d delayed cues wait" % voices._pending.size())
	_check(voices._beds.is_empty(), label + ": ambience bed still loaded")


func _arena() -> Node:
	return solo.tutorial.arena if solo.tutorial else solo.arena


## Start a row and compare everything a restart must reset.
func _start_fresh(row: int, label: String) -> void:
	await physics_frame
	solo.start_challenge(row)
	var what := "%s row %d" % [label, row]
	var arena := _arena()
	_check(arena != null and solo.mode == row and not solo.menu.visible, what + ": launch")
	_check(solo.score == 0 and solo.combo == 0 and solo.longest_combo == 0 and solo.defeats == 0
			and solo.medal == Game.Medal.NONE, what + ": score state")
	_check(solo._respawn == 0 and solo._shot == null and not solo._throwing
			and solo._last_platform == null, what + ": pending action state")
	_check(solo._hits == [0, 0, 0] and solo._lightning_hits == 0 and solo._firefly_hits == 0
			and solo._first_wave, what + ": hit counters")
	var player: Fighter = arena.player
	_check(player.chi == 1 and player.taunt_charge == 0, what + ": Chi %d" % player.chi)
	_check(player.health == 100 and player.action == &"" and player.grip == null
			and not player.carrying, what + ": player state")
	_check(not arena.hud.results, what + ": HUD results")
	_check(arena.badges.tosses.is_empty() and arena.badges.get_child_count() == 0
			and arena._juggled == PackedInt32Array([0, 0, 0, 0]), what + ": badges and juggles")
	_check(arena.hud.scores[0] == 0 and arena.hud.medal == 0, what + ": HUD score")
	_check(arena.fighters.size() == (2 if row in [Game.Mode.TUTORIAL, Game.Mode.SURVIVAL] else 1),
			what + ": %d fighters" % arena.fighters.size())
	_check(_live_arenas() == 1, what + ": %d arenas in the tree" % _live_arenas())
	if row == Game.Mode.TUTORIAL:
		_check(solo.tutorial.step == 0 and solo.tutorial.slam_hits == 0 and arena.frozen
				and not solo.active, what + ": lesson state")
		return
	var duration: int = Game.DURATIONS[row]
	_check(solo.active and not arena.frozen and solo.seconds_left == duration, what + ": clock start")
	_check(arena.hud.seconds_left == duration, what + ": HUD clock start")
	for i in CLOCK_TICKS:
		await physics_frame
	var want := duration - float(CLOCK_TICKS) / rate
	_check(absf(solo.seconds_left - want) < .0001, what + ": clock %.5f, want %.5f" % [solo.seconds_left, want])
	_check(arena.hud.seconds_left == solo.seconds_left, what + ": HUD clock follows")
	_check(arena.hud.chi[0] == 1.0, what + ": HUD Chi %.2f" % arena.hud.chi[0])
	_check(arena.hud.health[0] == 1.0, what + ": HUD health")
	if row == Game.Mode.SHARPSHOOTER:
		_check(solo.targets.discs.size() == Game.ARC.size() and solo.targets.radius == .85,
				what + ": target arc")


func _live_arenas() -> int:
	return root.find_children("*Arena*", "Node3D", true, false).size()


## Hold the run for a time. No body may pass through the surface below it.
func _stand(seconds: float, label: String) -> void:
	var arena := _arena()
	for tick in ceili(rate * seconds):
		await physics_frame
		for fighter: Fighter in arena.fighters:
			var floor_y := _floor_under(fighter)
			if is_nan(floor_y):
				_check(false, "%s: no floor under %s at %s" % [label, fighter.name, fighter.pelvis.global_position])
				return
			var lowest := INF
			for body: RigidBody3D in fighter.bodies.values():
				lowest = minf(lowest, body.global_position.y)
			if fighter.pelvis.global_position.y <= floor_y or lowest < floor_y - .15 * Fighter.H:
				_check(false, "%s: %s sinks, lowest %.3f, floor %.3f" % [label, fighter.name, lowest, floor_y])
				return


func _floor_under(fighter: Fighter) -> float:
	var from := fighter.pelvis.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20 * Fighter.H, SOLID)
	var hit := fighter.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else NAN


## Restart over a live run without the menu step between.
func _direct_restarts() -> void:
	for row in ROWS:
		for attempt in 2:
			await _start_fresh(row, "direct %d" % attempt)
			if row == Game.Mode.TUTORIAL:
				# The first card freezes the lesson. Accept it to run physics.
				_key(KEY_ENTER)
				_key(KEY_ENTER, false)
			await _stand(SETTLE if attempt == 0 else SETTLE * .25, "spawn row %d" % row)


## Many starts and exits in one tick, before any queued free can run.
func _restart_storm() -> void:
	await physics_frame
	for i in 3:
		for row in ROWS:
			solo.start_challenge(row)
			_check(_live_arenas() == 1, "storm row %d: %d arenas in the tree" % [row, _live_arenas()])
		solo.show_menu()
		solo.show_menu()
		_check(_live_arenas() == 0, "storm: arena survives the menu")
	await _flush()
	await _start_fresh(Game.Mode.SURVIVAL, "after storm")
	for row in [-1, 9, 99]: # 3 to 8 are playable now
		var arena: Node = solo.arena
		solo.start_challenge(row)
		_check(solo.arena == arena and solo.mode == Game.Mode.SURVIVAL and solo.active,
				"invalid row %d disturbs the run" % row)
	solo.show_menu()


func _dirty_survival() -> void:
	await _start_fresh(Game.Mode.SURVIVAL, "survival")
	solo.arena.player.chi = 5
	solo.arena.player.health = 41
	solo.arena.fighters[1].health = 0
	await _ticks(.1)
	_check(solo.defeats == 1 and solo._respawn > 0 and solo.score > 0, "survival: KO leaves a respawn pending")
	# Restart inside the respawn delay. The old timer must not add a fighter.
	await _start_fresh(Game.Mode.SURVIVAL, "mid respawn")
	var enemy: Fighter = solo.arena.fighters[1]
	await _ticks(1.6)
	_check(solo.arena.fighters.size() == 2 and solo.arena.fighters[1] == enemy and solo.defeats == 0,
			"mid respawn: stale respawn fires")
	# A replaced enemy is a second spawn path.
	enemy.health = 0
	await _ticks(1.6)
	_check(solo.arena.fighters.size() == 2 and solo.arena.fighters[1].health == 100, "survival: replacement")
	await _stand(SETTLE, "replacement enemy")
	solo.arena.player.health = 0
	await physics_frame
	_check(not solo.active and solo.arena.frozen and solo.arena.hud.results, "survival: result card")
	var clock: float = solo.seconds_left
	await _ticks(.2)
	_check(solo.seconds_left == clock, "survival: clock runs on the result card")
	await _start_fresh(Game.Mode.SURVIVAL, "from results")
	await _stand(SETTLE, "from results")
	solo.seconds_left = .5 / rate
	await _ticks(.05)
	_check(solo.seconds_left == 0 and not solo.active, "survival: timeout")
	# Leave the result card through real input.
	# Results, Statistics, then Quit to Menu (4FBm7_KmQbI 629-635 s).
	for key in [KEY_ENTER, KEY_ENTER, KEY_DOWN, KEY_ENTER]:
		_check(solo.arena != null, "survival: result pages stay up")
		_key(key)
		_key(key, false)
	_check(solo.menu.visible and solo.arena == null, "survival: result card returns to menu")


func _dirty_sharpshooter() -> void:
	await _start_fresh(Game.Mode.SHARPSHOOTER, "sharpshooter")
	_key(KEY_F)
	_key(KEY_F, false)
	for tick in rate:
		await physics_frame
		if solo._shot:
			break
	_check(solo._shot != null, "sharpshooter: shuriken in flight")
	solo.combo = 7
	solo.longest_combo = 7
	solo._award(6000)
	solo.targets.discs[0].set_meta(&"hits", 2)
	solo.targets.strike(solo.targets.discs[0].global_position, solo.targets.discs[0].global_position, .1)
	solo.targets.strike(solo.targets.discs[1].global_position, solo.targets.discs[1].global_position, .1)
	_check(not get_processed_tweens().is_empty(), "sharpshooter: target tweens are live")
	# Restart with a shot in the air, a wobble and falling fragments.
	await _start_fresh(Game.Mode.SHARPSHOOTER, "mid flight")
	await _ticks(.3)
	_check(get_processed_tweens().is_empty(), "mid flight: old tweens survive")
	_check(solo.score == 0 and solo.targets.discs.size() == Game.ARC.size(), "mid flight: old shot scores")
	# Restart between the button press and the release frame.
	_key(KEY_F)
	_key(KEY_F, false)
	_check(solo._throwing, "sharpshooter: throw starts")
	await _start_fresh(Game.Mode.SHARPSHOOTER, "mid windup")
	await _ticks(.4)
	_check(solo._shot == null and solo.score == 0, "mid windup: stale throw releases")
	await _stand(SETTLE, "forest branch")
	solo.show_menu()


## Move the whole ragdoll, joints intact, and stop it.
func _place(fighter: Fighter, pelvis_at: Vector3) -> void:
	var move := pelvis_at - fighter.pelvis.global_position
	for body: RigidBody3D in fighter.bodies.values():
		body.global_position += move
		body.linear_velocity = Vector3.ZERO


func _dirty_acrobatics() -> void:
	await _start_fresh(Game.Mode.ACROBATICS, "acrobatics")
	var first_marker: Node = solo._deck_marker
	var player: Fighter = solo.arena.player
	# Hang the ragdoll under UpperRight (x 1.55..8.95, y 9), then use the real
	# grab. A jump into the deck depends on arc timing and is not the subject.
	await _ticks(.1)
	_place(player, Vector3(6.4, 8.8, 0))
	player.grounded = false
	await physics_frame
	player.press(&"grab", Vector2.UP, true)
	for tick in ceili(rate * .2):
		await physics_frame
		if player.grip:
			break
	await physics_frame
	_check(player.grip != null and solo.combo == 1 and solo.score == 50, "acrobatics: grab a deck")
	# Restart while the fist holds the deck.
	await _start_fresh(Game.Mode.ACROBATICS, "mid grip")
	_check(solo.arena.hud.lip.size() == 2 and solo._lip_world.size() == 2, "mid grip: one deck lip")
	_check(is_instance_valid(solo._deck_marker) and solo._deck_marker.get_parent() == solo.arena
			and solo._deck_marker != first_marker, "mid grip: marker belongs to the new arena")
	await _stand(SETTLE, "hideout spawn")
	# Drop the whole ragdoll below the stage. The run must end, not continue.
	player = solo.arena.player
	_place(player, Vector3(player.pelvis.global_position.x, -6, 0))
	await _ticks(.05)
	_check(not solo.active and solo.arena.hud.results, "acrobatics: fall ends the run")
	await _start_fresh(Game.Mode.ACROBATICS, "after fall")
	await _stand(SETTLE, "after fall")
	solo.show_menu()


func _dirty_tutorial() -> void:
	await _start_fresh(Game.Mode.TUTORIAL, "tutorial")
	var lesson: Node = solo.tutorial
	while lesson.lesson != &"slam":
		lesson._next()
	lesson.slam_hits = 1
	_check(lesson.player.chi == 5, "tutorial: late lessons fill Chi")
	await _start_fresh(Game.Mode.TUTORIAL, "late lesson")
	lesson = solo.tutorial
	while lesson.lesson != &"complete":
		lesson._next()
	_check(solo.menu.awards.get(Game.Mode.TUTORIAL) == Game.Medal.PLASTIC, "tutorial: award")
	await _start_fresh(Game.Mode.TUTORIAL, "from completion")
	# A lesson hands its Chi and freeze to no challenge.
	solo.tutorial.arena.player.chi = 5
	await _start_fresh(Game.Mode.SURVIVAL, "after tutorial")
	await _start_fresh(Game.Mode.TUTORIAL, "back to tutorial")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	_check(solo.menu.visible and solo.tutorial == null, "tutorial: input returns to menu")


## The pause card pauses the whole tree. Leaving from it must release that.
func _paused_restart() -> void:
	for row in ROWS:
		for direct in [true, false]:
			await _start_fresh(row, "before pause")
			var arena := _arena()
			arena._pause.pause()
			_check(paused, "row %d: pause card pauses" % row)
			if direct:
				await _start_fresh(row, "from pause")
			else:
				# The card's own exit signal, as its menu row emits it.
				arena._pause.exit_requested.emit()
				_check(solo.menu.visible, "row %d: pause exit reaches the menu" % row)
			_check(not paused, "row %d: tree stays paused" % row)
			await _flush()
			_check(not is_instance_valid(arena), "row %d: paused arena is not freed" % row)
	solo.show_menu()
