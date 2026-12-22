extends SceneTree
## P1 uses the keyboard slot, with three standard bots and a real match clock.
var game := MatchManager.new()
var entities := Node3D.new()
var failures := 0
var winner := -2


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("[ROUND] FAIL ", label)
		failures += 1


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(entities)
	root.add_child(game)
	game.configure(entities, null, null)
	game.match_ended.connect(func(id, _rows): winner = id)
	var full := "--long" in OS.get_cmdline_user_args()
	var seconds := 180 if full else 20
	for mode in ["four_way", "beacon", "kiteball", "ricochet"]:
		seed(861)
		game._rng.seed = 72
		game.start_match(mode, 4, false, true)
		winner = -2
		game.time_remaining = seconds
		var first: RagdollFighter = game.fighters[0]
		_check(not first.is_ai and game.fighters.slice(1).all(func(f): return f.is_ai), "mixed roster")
		_check(first.is_ally(game.fighters[2]) and not first.is_ally(game.fighters[1]), "pair assignment")
		for fighter in game.fighters:
			var band := fighter.find_child("TeamBand", true, false) as MeshInstance3D
			_check(band != null and band.is_visible_in_tree() and fighter.player_color == MatchManager.TEAM_COLORS[fighter.team_id], "visible team colors")
			if band != null:
				var stripe := band.material_override as StandardMaterial3D
				_check(stripe != null and stripe not in fighter._plastic_materials and is_equal_approx(stripe.albedo_color.h, fighter.player_color.h), "team stripe keeps its hue independently of hit flash")
		var key := InputEventKey.new()
		key.keycode = KEY_D
		key.pressed = true
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		var tick := 0
		while game.state == MatchManager.MatchState.PLAYING and tick < seconds * 120 + 10:
			await physics_frame
			tick += 1
			if tick == 65:
				key.pressed = false
				Input.parse_input_event(key)
				Input.flush_buffered_events()
			if tick % 120 == 0:
				for f in game.fighters:
					_check(f.get_focus_position().is_finite(), "finite")
					_check(f.score == game.fighters[(f.player_id + 2) % 4].score, "shared score")
		var red := first.score
		var blue: int = game.fighters[1].score
		print("[ROUND] ", mode, " ticks=", tick, " totals=", [red, blue], " winner=", winner)
		_check(red + blue > 0, mode + " CPU scoring")
		_check(game.state == MatchManager.MatchState.FINISHED, "timer")
		_check(winner == (-1 if red == blue else (0 if red > blue else 1)), "winner")
		game.restart_match()
		_check(game.pairs and game.current_mode == mode and game.fighters.all(func(f): return f.score == 0), "fresh rematch")
		var a: RagdollFighter = game.fighters[0]
		a._invuln_timer = 0
		a.receive_hit(100, Vector3.ZERO, game.fighters[2], true)
		_check(a.health == 100, "ally safe")
		if mode == "ricochet":
			var chi := InputEventKey.new()
			chi.keycode = KEY_I
			chi.pressed = true
			Input.parse_input_event(chi)
			Input.flush_buffered_events()
			for i in 5:
				await physics_frame
			var spare := a.get_held_weapon()
			_check(spare is PartyBall and spare.lethal and a.chi == 0 and not a.chi_system.is_holding_ball(), "Chi creates one spare")
			chi.pressed = false
			Input.parse_input_event(chi)
			Input.flush_buffered_events()
			var launch := InputEventKey.new()
			launch.keycode = KEY_J
			launch.pressed = true
			Input.parse_input_event(launch)
			Input.flush_buffered_events()
			for i in 3:
				await physics_frame
			_check(is_instance_valid(spare) and spare.is_thrown and spare.holder == null, "punch throws spare")
			launch.pressed = false
			Input.parse_input_event(launch)
			Input.flush_buffered_events()
		game._finish_match()
		_check(winner == -1, "pair tie")
		game.return_to_menu()
		await process_frame
		_check(entities.get_child_count() == 0 and get_nodes_in_group("weapons").is_empty(), "clean menu")
	print("[ROUND] failures=", failures)
	quit(int(failures > 0))
