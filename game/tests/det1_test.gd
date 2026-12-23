extends SceneTree
## Determinism and robustness checks for lane DET-1.
## Covers: locked bot-seat pad input & replay invariance, match-local sweep
## ticks across pause, deterministic PadRouter device sort, fixed physics-tick
## PadDevice settling, and deterministic _nearest_prop tie-breaking.

const MAIN := preload("res://scenes/main.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const WINDMILL := preload("res://scenes/stages/windmill.tscn")
const LION := preload("res://scenes/stages/lion_temple.tscn")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const Device := Router.Device

var pads: Router
var hz := 60
var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[DET1] FAIL (%d Hz) %s" % [hz, label])


func _clear_pads() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 8:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false
	pads.auto_join = true


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	pads = root.get_node("Pads")
	_clear_pads()
	_check(hz in [60, 120] and root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D",
			"fixed FPS and Jolt")
	await physics_frame
	await _test_locked_bot_pad_start_and_replay()
	await _test_pause_sweep_velocities()
	_test_router_device_order()
	await _test_device_physics_tick_settle()
	await _test_nearest_prop_tiebreak()
	_clear_pads()
	await process_frame
	if failures == 0:
		print("[DET1] PASS %d cases" % cases)
	else:
		printerr("[DET1] FAIL %d of %d cases" % [failures, cases])
	quit(1 if failures else 0)


func _sample_arena(arena: Node) -> PackedByteArray:
	var state := [arena.sim_tick, arena.mode.remaining, arena.mode.scores,
			arena.mode.winner, arena._reset_delay, arena.bot_seats.duplicate()]
	for f: ActiveRagdollFighter in arena.fighters:
		state.append([f.health, f.chi, f.action, f.frame, f.knocked_down])
		for ball in f._projectiles:
			state.append([ball.position, ball.velocity])
	for body: RigidBody3D in arena.find_children("*", "RigidBody3D", true, false):
		state.append([body.global_transform, body.linear_velocity, body.angular_velocity])
	return var_to_bytes(state)


func _run_direct_all_bot_replay(with_pad_start: bool) -> String:
	_clear_pads()
	if with_pad_start:
		pads.simulate_connect(0, "Xbox Wireless Controller", "050000005e040000130b000000010000", 0, 0, "det1_bot0")
		_check(pads.join(0, 0) == 0, "pre-seat pad on seat 0")
		pads.simulate_connect(1, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "det1_guest")
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(WINDMILL)
	arena.player_count = 2
	arena.bot_seats.assign([0, 1])
	arena.bot_difficulty.assign([2, 3])
	arena.bot_seed = 29
	arena.seconds = 3
	viewport.add_child(arena)
	_check(arena.roster_locked and arena._pause.roster_locked,
			"direct all-bot glade_match defaults roster_locked=true")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var total_ticks := hz * 2
	for tick in total_ticks:
		if with_pad_start and tick in [0, 1, 15, hz / 2, hz]:
			# Seated pad on bot seat 0 presses Start, Back, attack and stick.
			_tap(0, JOY_BUTTON_START)
			_tap(0, JOY_BUTTON_BACK)
			_tap(0, JOY_BUTTON_X)
			pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1.0)
			# Unseated pad 1 presses Start and confirm trying to hijack a bot seat.
			_tap(1, JOY_BUTTON_START)
			_tap(1, JOY_BUTTON_A)
			_check(not paused, "bot-seat pad Start must not pause direct locked match (tick %d)" % tick)
			_check(arena.bot_seats == [0, 1], "bot seats stay locked (tick %d)" % tick)
			_check(pads.seat_device(1) == -1, "unseated pad cannot join locked bot seat (tick %d)" % tick)
		digest.update(_sample_arena(arena))
		await physics_frame
	digest.update(_sample_arena(arena))
	viewport.free()
	_clear_pads()
	return digest.finish().hex_encode()


func _run_hosted_all_bot_replay(with_pad_start: bool) -> String:
	_clear_pads()
	if with_pad_start:
		pads.simulate_connect(0, "Xbox Wireless Controller", "050000005e040000130b000000010000", 0, 0, "det1_host0")
		_check(pads.join(0, 0) == 0, "pre-seat pad on seat 0 for hosted match")
		pads.simulate_connect(2, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "det1_host2")
	var host := MAIN.instantiate()
	root.add_child(host)
	await physics_frame
	host._debug_launch(PackedStringArray([
		"--players=4", "--bots=0,1,2,3", "--stage=Windmill",
		"--seconds=3", "--difficulty=1,0,1,2", "--seed=29",
	]))
	var arena := host.get_node("GladeMatch")
	_check(arena.roster_locked and arena._pause.roster_locked,
			"hosted seeded all-bot match locks roster")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var total_ticks := hz * 2
	for tick in total_ticks:
		if with_pad_start and tick in [0, 5, hz / 2, hz]:
			_tap(0, JOY_BUTTON_START)
			_tap(0, JOY_BUTTON_A)
			_tap(0, JOY_BUTTON_BACK)
			_tap(2, JOY_BUTTON_START)
			_tap(2, JOY_BUTTON_A)
			_check(not paused, "bot-seat pad Start must not pause hosted locked match (tick %d)" % tick)
			_check(arena.bot_seats == [0, 1, 2, 3], "hosted bot seats unchanged (tick %d)" % tick)
			_check(pads.seat_device(1) == -1 and pads.seat_device(2) == -1 and pads.seat_device(3) == -1,
					"unseated pad cannot join hosted locked all-bot match (tick %d)" % tick)
		digest.update(_sample_arena(arena))
		await physics_frame
	digest.update(_sample_arena(arena))
	host.free()
	_clear_pads()
	return digest.finish().hex_encode()


func _test_locked_bot_pad_start_and_replay() -> void:
	# Explicit roster_locked=false override and mixed default on direct glade_match.tscn.
	var unlocked := MATCH.instantiate()
	unlocked.bot_seats.assign([0, 1])
	unlocked.roster_locked = false
	root.add_child(unlocked)
	_check(not unlocked.roster_locked and not unlocked._pause.roster_locked,
			"explicit roster_locked=false respected on direct all-bot launch")
	unlocked.free()

	var mixed := MATCH.instantiate()
	mixed.bot_seats.assign([1])
	root.add_child(mixed)
	_check(not mixed.roster_locked and not mixed._pause.roster_locked,
			"direct launch with human seat keeps roster_locked=false")
	mixed.free()

	var seat_cfg := MATCH.instantiate()
	var all_bot_cfg: Array[Dictionary] = [{bot = true}, {bot = true}]
	seat_cfg.seat_config = all_bot_cfg
	root.add_child(seat_cfg)
	_check(seat_cfg.roster_locked and seat_cfg._pause.roster_locked,
			"direct all-bot seat_config defaults roster_locked=true")
	seat_cfg.free()

	var unseeded_host := MAIN.instantiate()
	root.add_child(unseeded_host)
	unseeded_host.bot_seats.assign([0, 1])
	unseeded_host._start_match("Glade", "Deathmatch", false, 3, 0, false)
	var unseeded_arena := unseeded_host.get_node("GladeMatch")
	_check(unseeded_arena.roster_locked and unseeded_arena._pause.roster_locked,
			"hosted all-bot match defaults roster_locked=true")
	unseeded_host.free()

	# Replay hash invariance at active rate (60 or 120 Hz): direct launch.
	var direct_clean := await _run_direct_all_bot_replay(false)
	var direct_pad := await _run_direct_all_bot_replay(true)
	_check(direct_clean == direct_pad,
			"direct locked all-bot replay hash identical with pad Start (%s vs %s)" % [direct_clean, direct_pad])

	# Replay hash invariance at active rate (60 or 120 Hz): hosted main.tscn launch.
	var hosted_clean := await _run_hosted_all_bot_replay(false)
	var hosted_pad := await _run_hosted_all_bot_replay(true)
	_check(hosted_clean == hosted_pad,
			"hosted locked all-bot replay hash identical with pad Start (%s vs %s)" % [hosted_clean, hosted_pad])

	# Human-owned seat still pauses normally in a locked mixed match, while a
	# pad on a bot seat cannot pause or operate the pause menu.
	_clear_pads()
	pads.simulate_connect(0, "Xbox Wireless Controller", "050000005e040000130b000000010000", 0, 0, "human0")
	pads.simulate_connect(1, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "bot1")
	_check(pads.join(0, 0) == 0 and pads.join(1, 1) == 1, "seat human P1 and bot-seat pad P2")
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=2", "--bots=1", "--seed=29"]))
	var arena := host.get_node("GladeMatch")
	await physics_frame
	_check(arena.roster_locked and arena.bot_seats == [1], "locked mixed match setup")
	_tap(1, JOY_BUTTON_START)
	_check(not paused, "pad on bot seat cannot pause locked mixed match")
	_tap(0, JOY_BUTTON_START)
	_check(paused, "human-owned seat still pauses locked mixed match")
	_tap(1, JOY_BUTTON_DPAD_DOWN)
	_tap(1, JOY_BUTTON_START)
	_tap(1, JOY_BUTTON_B)
	_check(paused and arena.hud.controller.cursor == 0 and host.has_node("GladeMatch"),
			"bot-seat pad cannot drive pause menu in locked match")
	_tap(0, JOY_BUTTON_START)
	_check(not paused, "human-owned seat resumes locked mixed match")
	host.free()
	_clear_pads()


func _measure_sweeps(stage_scene: PackedScene, pause_frames: int) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(stage_scene)
	arena.mode_name = "Capture the Fish"
	arena.bot_seats.clear()
	viewport.add_child(arena)
	var world := BotWorld.new(arena.stage)
	var step := maxi(1, hz / 30)
	for _t in range(4 * step):
		await physics_frame
	var first := world.snapshot(arena, [])
	if pause_frames > 0:
		arena._pause.pause()
		_check(paused, "arena paused before hazard sweep check")
		var tick_before: int = arena.sim_tick
		for _p in pause_frames:
			await physics_frame
		_check(arena.sim_tick == tick_before, "sim_tick frozen during pause (%d frames)" % pause_frames)
		arena._pause.resume()
		_check(not paused, "arena resumed for hazard sweep check")
	for _t in range(step):
		await physics_frame
	var second := world.snapshot(arena, [])
	var sim_tick: int = arena.sim_tick
	viewport.free()
	return {first=first.goal.get("sweeps", []), second=second.goal.get("sweeps", []), sim_tick=sim_tick}


func _test_pause_sweep_velocities() -> void:
	for entry in [["Windmill", WINDMILL], ["LionTemple", LION]]:
		var label: String = entry[0]
		var scene: PackedScene = entry[1]
		var baseline := await _measure_sweeps(scene, 0)
		var short_pause := await _measure_sweeps(scene, 2)
		var long_pause := await _measure_sweeps(scene, hz / 2)
		var sweeps: Array = baseline.second
		var max_speed := 0.0
		for s: Vector4 in sweeps:
			max_speed = maxf(max_speed, Vector2(s.z, s.w).length())
		_check(not sweeps.is_empty() and max_speed > 0.1,
				"%s moving hazard has nonzero sweep velocity (%.3f)" % [label, max_speed])
		_check(baseline.sim_tick == short_pause.sim_tick and baseline.sim_tick == long_pause.sim_tick,
				"%s sim_tick identical across pauses" % label)
		_check(baseline.second == short_pause.second,
				"%s short pause leaves sweep velocities identical" % label)
		_check(baseline.second == long_pause.second,
				"%s long pause leaves sweep velocities identical" % label)

	# Live bot match path: GladeMatch._spar() -> BotWorld.snapshot(..., sim_tick).
	var live_baseline := await _measure_live_bot_sweeps(WINDMILL, 0)
	var live_paused := await _measure_live_bot_sweeps(WINDMILL, hz / 2)
	_check(not live_baseline.sweeps.is_empty() and live_baseline.sweeps == live_paused.sweeps
			and live_baseline.sim_tick == live_paused.sim_tick,
			"live bot match _spar() sweep velocities invariant across pause")


func _measure_live_bot_sweeps(stage_scene: PackedScene, pause_frames: int) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	arena.select_stage(stage_scene)
	arena.mode_name = "Capture the Fish"
	arena.bot_seats.assign([0, 1])
	arena.bot_seed = 29
	viewport.add_child(arena)
	var step := maxi(1, hz / 30)
	for _t in range(4 * step):
		await physics_frame
	if pause_frames > 0:
		arena._pause.pause()
		for _p in pause_frames:
			await physics_frame
		arena._pause.resume()
	for _t in range(step):
		await physics_frame
	var sweeps: Array = arena._bot_snapshot.get("goal", {}).get("sweeps", []).duplicate()
	var sim_tick: int = arena.sim_tick
	viewport.free()
	return {sweeps=sweeps, sim_tick=sim_tick}


func _test_router_device_order() -> void:
	_clear_pads()
	for order in [[5, 1, 3], [1, 3, 5], [3, 5, 1]]:
		for id in order:
			pads.simulate_connect(id, "Xbox Wireless Controller", "050000005e040000130b000000010000", 0, 0, "ord%d" % id)
		_check(pads._devices.keys() == [1, 3, 5], "pad_router _devices sorted after attach %s" % [order])
		pads.simulate_disconnect(3)
		_check(pads._devices.keys() == [1, 5], "pad_router _devices sorted after detach %s" % [order])
		_clear_pads()

	# Multiple wireless fallback twins for one wired unit: _detach() must
	# always select the lowest device ID regardless of attach order.
	var usb_guid := "030000004c050000e60c000000010000"
	var bt_guid := "050000004c050000e60c000000010000"
	for bt_order in [[5, 2], [2, 5]]:
		pads.simulate_connect(0, "DualSense Wireless Controller", usb_guid, 0, 0, "twin_serial")
		_check(pads.join(0) == 0, "join wired twin")
		for id in bt_order:
			pads.simulate_connect(id, "PS5 Controller", bt_guid, 0, 0, "twin_serial")
		_check(pads._devices.keys() == [0, 2, 5], "twin _devices sorted %s" % [bt_order])
		pads.simulate_disconnect(0)
		_check(pads.seat_device(0) == 2, "deterministic _detach fallback picks lowest ID for %s" % [bt_order])
		_clear_pads()


func _test_device_physics_tick_settle() -> void:
	_clear_pads()
	var expected_ticks := maxi(1, roundi(Engine.physics_ticks_per_second / 30.0))
	var expected_for_hz := 2 if hz == 60 else 4
	_check(expected_ticks == expected_for_hz, "settle window scales to fixed 1/30 s (%d ticks at %d Hz)" % [expected_ticks, hz])

	# Fresh connect uses physics ticks, quarantines full-scale initial axis until rest.
	var start_tick := Engine.get_physics_frames()
	pads.simulate_connect(0, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "settle0")
	_check(pads.join(0) == 0, "join settle pad 0")
	var dev0: Device = pads._connected[0]
	_check(dev0._settle_until == start_tick + expected_ticks,
			"fresh _settle_until uses Engine.get_physics_frames() + %d" % expected_ticks)
	pads.simulate_motion(0, JOY_AXIS_LEFT_X, 1.0)
	_check(pads.get_move(0) == Vector2.ZERO, "initial full-scale axis quarantined during physics settle")

	# On a clean axis, full-scale motion passes once expected_ticks physics frames elapse.
	for _t in range(expected_ticks - 1):
		await physics_frame
	pads.simulate_motion(0, JOY_AXIS_RIGHT_X, 1.0)
	_check(pads.get_sweep(0) == Vector2.ZERO, "still settling at expected_ticks - 1")
	await physics_frame
	pads.simulate_motion(0, JOY_AXIS_RIGHT_Y, 1.0)
	_check(pads.get_sweep(0) == Vector2(0, -1), "clean axis active right at physics settle expiry")

	# Returning owner via remember() also uses fixed physics ticks.
	pads.simulate_disconnect(0)
	var reconnect_tick := Engine.get_physics_frames()
	pads.simulate_connect(1, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "settle0")
	_check(pads.seat_device(0) == 1, "returning owner reconnected")
	var dev1: Device = pads._connected[1]
	_check(dev1._settle_until == reconnect_tick + expected_ticks,
			"remember() _settle_until uses Engine.get_physics_frames() + %d" % expected_ticks)
	pads.simulate_motion(1, JOY_AXIS_LEFT_X, 0.6)
	_check(pads.get_move(0) == Vector2.ZERO, "returning owner wake deflection quarantined")
	for _t in range(expected_ticks):
		await physics_frame
	pads.simulate_motion(1, JOY_AXIS_RIGHT_X, 0.8)
	_check(pads.get_sweep(0).x > 0.5, "returning owner clean axis active after physics settle ticks")
	_clear_pads()

	# Production 120 Hz physics always yields 4 settle ticks regardless of render rate (60 or 120 fps).
	Engine.physics_ticks_per_second = 120
	var prod_start := Engine.get_physics_frames()
	pads.simulate_connect(2, "Xbox Wireless Controller", "050000005e040000130b000000010000", 0, 0, "prod120")
	var dev2: Device = pads._connected[2]
	_check(dev2._settle_until == prod_start + 4,
			"120 Hz physics settle window is 4 ticks independent of render fps (%d)" % hz)
	_clear_pads()
	Engine.physics_ticks_per_second = hz


func _spawn_prop(parent: Node3D, kind: String, pos: Vector3, vel: Vector3) -> WeaponProp:
	var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	prop.position = pos
	prop.freeze = true
	parent.add_child(prop)
	prop.linear_velocity = vel
	return prop


func _test_nearest_prop_tiebreak() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := Node3D.new()
	viewport.add_child(arena)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(16, 1, 4)
	floor_body.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_shape)
	arena.add_child(floor_body)
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.facing = 1
	arena.add_child(fighter)
	await physics_frame

	var point := Vector3(0.5, 0.5, 0.0)
	var cases_spec := [
		["position.x", "staff", Vector3(0.2, 0.5, 0.0), Vector3.ZERO,
				"staff", Vector3(0.8, 0.5, 0.0), Vector3.ZERO],
		["position.y", "staff", Vector3(0.5, 0.2, 0.0), Vector3.ZERO,
				"staff", Vector3(0.5, 0.8, 0.0), Vector3.ZERO],
		["kind", "crate", Vector3(0.6, 0.5, 0.0), Vector3.ZERO,
				"gold_pot", Vector3(0.6, 0.5, 0.0), Vector3.ZERO],
		["velocity.x", "staff", Vector3(0.6, 0.5, 0.0), Vector3(-1.5, 0, 0),
				"staff", Vector3(0.6, 0.5, 0.0), Vector3(1.5, 0, 0)],
		["velocity.y", "staff", Vector3(0.6, 0.5, 0.0), Vector3(0, -2.0, 0),
				"staff", Vector3(0.6, 0.5, 0.0), Vector3(0, 2.0, 0)],
	]
	for spec in cases_spec:
		for reverse in [false, true]:
			var a: WeaponProp
			var b: WeaponProp
			if reverse:
				b = _spawn_prop(arena, spec[4], spec[5], spec[6])
				a = _spawn_prop(arena, spec[1], spec[2], spec[3])
			else:
				a = _spawn_prop(arena, spec[1], spec[2], spec[3])
				b = _spawn_prop(arena, spec[4], spec[5], spec[6])
			var group := get_nodes_in_group(WeaponProp.GROUP)
			_check(group.find(a) != -1 and group.find(b) != -1 and ((group.find(b) < group.find(a)) == reverse),
					"group order reflects spawn order for %s (reverse=%s)" % [spec[0], reverse])
			var chosen := fighter._nearest_prop(point, 1.0)
			_check(chosen == a, "nearest_prop tie-break by %s (reverse=%s)" % [spec[0], reverse])
			a.free()
			b.free()

	viewport.free()
