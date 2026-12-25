extends SceneTree
## Ownership, custom outfits, attribution, objective scoring and ties.
const MAIN := preload("res://scenes/main.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")
var pads: Router
var cases := 0
var failures := 0
var hz: int


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	cases += 1
	if not ok:
		printerr("[SEATS] FAIL ", label)
		failures += 1


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	await physics_frame
	await _controllers()
	await _keyboard()
	await _keyboard_and_three_pads()
	_custom()
	_crowd()
	_missing_markers()
	await _scores()
	await _buzzer()
	if failures == 0:
		print("[SEATS] PASS %d cases" % cases)
	quit(int(failures > 0))


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _controllers() -> void:
	for i in 4:
		pads.simulate_connect(i, "Xbox", "seat%d" % i)
	var host := MAIN.instantiate()
	root.add_child(host)
	_check(host.player_count == 4 and host.bot_seats.is_empty(), "four pads at boot")
	for step in 3:
		host.menu.accept()
	var arena: Arena = host.get_node("GladeMatch")
	for i in 4:
		_tap(3 - i, JOY_BUTTON_START)
		_tap(3 - i, JOY_BUTTON_Y if i % 2 else JOY_BUTTON_X)
	await physics_frame
	for i in 4:
		_check(pads.seat_device(i) == 3 - i, "join order")
		_check(arena.fighters[i].action == (&"kick" if i % 2 else &"punch"), "independent combat P%d" % (i + 1))
		_tap(3 - i, JOY_BUTTON_START)
		_check(paused, "pause from P%d" % (i + 1))
		_tap(i, JOY_BUTTON_START)
		_check(not paused, "resume")
	pads.simulate_disconnect(0)
	_check(not paused and pads.disconnected(3), "P4 hot unplug keeps the match and seat")
	pads.simulate_connect(4, "Xbox", "seat0")
	_check(not paused and pads.seat_device(3) == 4, "P4 reconnect")
	arena._finish()
	await process_frame
	await process_frame
	for step in 3:
		host.menu.accept()
	arena = host.get_node("GladeMatch")
	_check(arena.player_count == 4 and arena.bot_seats.is_empty(), "four humans on rematch")
	for i in 4:
		_check(pads.seat_device(i) == (4 if i == 3 else 3 - i), "owner retained")
	host.free()
	for i in 4:
		pads.simulate_disconnect(pads.seat_device(i))
		pads.leave(i)


func _keyboard() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=4", "--keyboard", "--bots=1", "--difficulty=0,4,2,3",
			"--mode=Capture the Fish", "--stage=City Park", "--seed=7", "--teams"]))
	var arena: Arena = host.get_node("GladeMatch")
	_check(arena.player_count == 4 and arena.stage.name == &"CityPark" and arena.mode_name == "Capture the Fish"
			and arena.bot_seed == 7 and arena.mode.teams == [0, 1, 0, 1], "debug arguments")
	for i in 2:
		pads.simulate_connect(i, "DualSense", "pad%d" % i)
		_tap(i, JOY_BUTTON_A)
		_tap(i, JOY_BUTTON_X)
	await physics_frame
	await physics_frame
	_check(pads.seat_device(0) == -1 and pads.seat_device(1) == -1 and pads.seat_device(2) == 0
			and pads.seat_device(3) == 1, "join beside keyboard and CPU")
	_check(arena._brains.keys() == [1] and arena._brains[1].difficulty == 4, "per-seat tier")
	_check(arena.fighters[2].action == &"punch" and arena.fighters[3].action == &"punch", "P3 and P4 queues")
	pads.simulate_connect(2, "Xbox", "spare")
	pads.join(2, 1)
	_tap(2, JOY_BUTTON_Y)
	await physics_frame
	_check(arena.fighters[1].action != &"kick", "CPU ignores pad attacks")
	pads.simulate_disconnect(2)
	_check(not paused, "unused CPU pad can disconnect")
	host.free()
	for i in 2:
		pads.simulate_disconnect(i)
	for i in 4:
		pads.leave(i)


func _keyboard_and_three_pads() -> void:
	for i in 3:
		pads.simulate_connect(i, "Xbox", "pad%d" % i)
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=4", "--keyboard"]))
	var arena: Arena = host.get_node("GladeMatch")
	var punch := InputEventKey.new()
	punch.physical_keycode = KEY_F
	punch.pressed = true
	root.push_input(punch)
	punch.pressed = false
	root.push_input(punch)
	for i in 3:
		_tap(i, JOY_BUTTON_START)
		_tap(i, JOY_BUTTON_Y)
	await physics_frame
	await physics_frame
	_check(arena.fighters[0].action == &"punch" and arena._brains.is_empty(), "keyboard and three human pads")
	for i in 3:
		_check(arena.fighters[i + 1].action == &"kick" and pads.seat_device(i + 1) == i, "independent pad %d" % i)
	host.free()
	for i in 3:
		pads.simulate_disconnect(i)
		pads.leave(i + 1)


func _custom() -> void:
	var arena: Arena = MATCH.instantiate()
	var config := ConfigFile.new()
	var path := OS.get_temp_dir().path_join("match4p-%d.cfg" % OS.get_process_id())
	var outfit: Array = Parts.PRESETS[2].duplicate()
	outfit[Parts.HAIR] = 6
	config.set_value("custom", "2", outfit)
	config.set_value("custom", "1", [999])
	_check(config.save(path) == OK, "write isolated editor preset")
	arena.seat_config = [{bot = false, custom_slot = 2}, {bot = true, difficulty = 4, custom_slot = 1},
			{bot = true, difficulty = 2, custom_slot = 4}, {bot = true, custom_slot = 2}]
	arena.editor_save_path = path
	root.add_child(arena)
	_check(arena.player_count == 4 and arena.bot_seats == [1, 2, 3] and arena.bot_difficulty == [1, 4, 2, 1],
			"seat_config to absolute seats")
	_check(arena._custom_parts.keys() == [0, 2, 3], "valid slots, invalid slot fallback")
	for seat in [0, 3]:
		var rig := arena.fighters[seat].get_node("FighterP%d" % (seat + 1))
		_check(rig.has_node("Pelvis/Torso/Head/Headwear/Brim"), "saved hat P%d" % (seat + 1))
	_check(arena.fighters[1].get_node("FighterP2").scene_file_path.ends_with("fighter_p2.tscn"), "fallback")
	arena.bot_enabled = false
	_check(not arena.seat_config[1].bot and arena.seat_config[1].difficulty == 4, "takeover keeps tier")
	arena.free()
	DirAccess.remove_absolute(path)


func _crowd() -> void:
	var hud := preload("res://scenes/ui/combat_hud.tscn").instantiate()
	root.add_child(hud)
	for edge in [0, 1]:
		for gap in [0, 12, 17, 30]:
			for i in 4:
				var x: int = [0, 2, 4, 1][i] * gap + 40
				var pos := Vector2(x if edge == 0 else 1280 - x, 128)
				hud.set_marker(i + 1, pos * hud.size / hud.BASE)
			hud._layout_markers()
			for i in 4:
				var p: Vector2 = hud._marker_layout[i + 1]
				_check(p.x >= 40 and p.x <= 1240 and p.y >= 134, "edge pointer bounds")
				for j in i:
					_check(absf(hud._marker_layout[j + 1].x - p.x) >= 32, "crowded edge pointers")
	hud.free()


func _missing_markers() -> void:
	for stage in Menu.STAGES:
		for missing in [[3], [4], [3, 4]]:
			var arena: Arena = MATCH.instantiate()
			arena.player_count = 4
			if stage != "Glade":
				arena.select_stage(load(Menu.stage_path(stage)))
			var level := arena.get_node(stage.replace(" ", ""))
			for i in missing:
				level.get_node("SpawnP%d" % i).free()
			root.add_child(arena)
			var starts := []
			var label := "%s missing %s " % [stage, missing]
			for fighter in arena.fighters:
				var point := fighter.global_position
				if fighter.name.trim_prefix("P").to_int() in missing:
					var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN, 1)
					var hit := root.world_3d.direct_space_state.intersect_ray(ray)
					_check(hit and point.distance_to(hit.position) < .03, label + "fallback on floor %s" % point)
				for other in starts:
					_check(point.distance_to(other) > 1.2, label + "fallback distinct")
				starts.append(point)
			arena._spawn_pair()
			for i in 4:
				_check(starts[i].is_equal_approx(arena.fighters[i].global_position), label + "repeat spawn")
			arena.free()


func _scores() -> void:
	for teams in [false, true]:
		for title in Arena.MODES:
			var arena: Arena = MATCH.instantiate()
			arena.mode_name = title
			arena.player_count = 4
			arena.team = teams
			arena.bot_seats.assign([1, 2, 3])
			arena.bot_difficulty.assign([0, 1, 3, 4])
			root.add_child(arena)
			for frame in hz / 3:
				await physics_frame
			for i in range(1, 4):
				var brain: BotBrain = arena._brains[i]
				_check(brain.team == (i % 2 if teams else -1), "bot team")
				_check(not teams or brain.target < 0 or brain.target % 2 != i % 2, "enemy target")
			var mode := arena.mode
			var fighters := arena.fighters
			var points := 0
			if teams:
				_check(not fighters[1].receive_hit(fighters[3], 100, Vector3.UP, false), "no friendly damage")
			match title:
				"Deathmatch":
					fighters[2].receive_hit(fighters[3], 100, Vector3.UP, false)
					points = 1
				"King of the Hill":
					mode._set_holder(-1)
					mode.scores.fill(0)
					for i in 4:
						fighters[i].grounded = true
						fighters[i].pelvis.global_position = mode.zone.to_global(Vector3(8, .795, 0))
					fighters[3].pelvis.global_position = mode.zone.to_global(Vector3(0, .795, 0))
					if teams:
						fighters[1].pelvis.global_position = mode.zone.to_global(Vector3(-.7, .795, 0))
					fighters[3].free_pose = true
					mode.play(.5)
					_check(mode.holder == 3, "P4 hill holder")
					points = 2
				"Capture the Fish":
					mode.prop.global_position = fighters[3].pelvis.global_position
					_check(mode.handle_input(3, &"grab", Vector2.ZERO), "P4 fish pickup")
					mode.drop(3)
					mode.previous = mode.basket.to_global(Vector3.UP * .2)
					mode.prop.global_position = mode.basket.to_global(Vector3.DOWN * .2)
					points = 10
				"Dodgeball":
					var point := fighters[2].pelvis.global_position
					mode.thrower = 3
					mode.previous = point + Vector3.LEFT * .3
					mode.prop.global_position = point
					mode.prop.linear_velocity = Vector3.RIGHT * 10
					points = 5
			mode.limit = points
			arena._physics_process(1.0 / hz)
			_check(mode.scores[3] == points and arena.hud.scores[3] == points, title + " P4 points")
			_check(mode.winner == (2 if teams else 4) and mode.winners == ([2, 4] if teams else [4]), title + " winners")
			_check(mode.ranks[3] == 1 and mode.ranks[2] == 2 and arena.hud.scores[1] == (points if teams else 0),
					title + " ranks and HUD totals")
			arena.free()
	for count in range(2, 5):
		var arena: Arena = MATCH.instantiate()
		arena.player_count = count
		arena.score_limit = 1
		root.add_child(arena)
		var fighters := arena.fighters
		fighters[-1].receive_hit(fighters[0], 100, Vector3.UP, false)
		fighters[0].receive_hit(fighters[-1], 100, Vector3.UP, false)
		arena.mode.tick(1.0 / hz, false)
		_check(arena.mode.winner == 0 and arena.mode.winners.is_empty() and arena.mode.ranks[0] == 1
				and arena.mode.ranks[-1] == 1, "same-tick tie %dP" % count)
		arena.free()
	var arena: Arena = MATCH.instantiate()
	arena.player_count = 4
	arena.damage_scoring = true
	root.add_child(arena)
	arena.fighters[1].receive_hit(arena.fighters[2], 12, Vector3.UP, false)
	arena.fighters[1].receive_hit(arena.fighters[3], 21, Vector3.UP, false)
	arena.mode.tick(1.0 / hz, false)
	_check(arena.mode.scores == PackedInt32Array([0, 0, 1, 2]), "two attackers share a tick")
	arena.fighters[1].receive_hit(arena.fighters[2], 100, Vector3.UP, false)
	await physics_frame
	_check(arena.mode.scores == PackedInt32Array([0, 0, 10, 2]), "damage remainder and knockout")
	var others := [arena.fighters[0], arena.fighters[2], arena.fighters[3]]
	for frame in 4 * hz:
		if arena._bot_life > 0:
			break
		await physics_frame
	_check(arena._bot_life == 1 and arena.fighters.size() == 4 and arena.hud.health[1] == 1, "KO'd seat respawn")
	_check([arena.fighters[0], arena.fighters[2], arena.fighters[3]] == others, "the other three are not replaced")
	arena.fighters[2].receive_hit(arena.fighters[3], 9, Vector3.UP, false)
	await physics_frame
	_check(arena.mode.scores[3] == 3, "P4 damage remainder survives respawn")
	arena.free()

# A throw can be pending when the timer expires. The loser no longer has
# a Jolt space during the reveal, so the grip must end before that cut.
func _buzzer() -> void:
	for teams in [false, true]:
		var arena: Arena = MATCH.instantiate()
		arena.player_count = 4
		arena.team = teams
		root.add_child(arena)
		await physics_frame
		var winner := arena.fighters[3]
		var loser := arena.fighters[2]
		winner.carrying = loser
		loser.held_by = winner
		winner.press(&"throw", Vector2.RIGHT)
		arena.mode.scores[3] = 1
		arena.mode.remaining = 1.0 / hz
		await physics_frame
		_check(winner.carrying == null and loser.held_by == null, "release at buzzer")
		for tick in hz:
			await physics_frame
		_check(winner.can_process() and not loser.can_process() and loser.health == 100, "safe winner reveal")
		_check(arena.fighters[1].can_process() == teams, "partner reveal")
		arena.free()
