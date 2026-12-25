extends SceneTree
## Live Jolt matrix at the requested presentation and physics rate.
const MAIN := preload("res://scenes/main.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const ROUND := 2
const SAFE := Rect2(.05, .05, .9, .9)

var hz: int
var cases := 0
var failures := 0
var live_usec := 0
var live_ticks := 0
var launches := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures < 24:
			printerr("[4P] FAIL ", label)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120] and root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt rate")
	await physics_frame
	_duel_reference()
	_brawl()
	await _matrix()
	_check(launches == 81, "27 reference pairs x 3 lineups")
	print("[4P] %d Hz, %d full rounds, %d active four-seat ticks, mean %.3f ms/tick" % [
			hz, launches, live_ticks, live_usec / maxf(1, live_ticks) / 1000.0])
	if not failures:
		print("[4P] PASS %d cases" % cases)
	quit(int(failures > 0))


# Measured from origin/main d8f3a9a, Glade at 16:9. Drive the actual pair
# through guard hold, release, separation, jump, slam and recovery.
# Ticks 30-180 are from the fp1224 camera lane 09.
# - The slam at tick 114 no longer moves the lens. Reference has no impact shake
#   (largest fast residual 0.96 px at 720p with no oscillator or decay,
#   research/motion/camera_impact_shake/study.md; 4RphqKqOZOE 36.2-36.8 s).
# - A wide pair is framed as at reference: the belts 67-76% of the width apart
#   (rACwTMDssIE 214.08 s, 5bfIZyc1oE0 363 s and 376.68 s), not 54-59%, and a
#   jump opens the lens to scale 0.656 (rACwTMDssIE 214.95 s), not 0.54.
const DUEL := {
	0: Vector3(-1.785000205, 1.462000251, 8.908001900),
	19: Vector3(-1.785000205, 1.462000251, 8.908001900),
	30: Vector3(-0.954258442, 1.443748116, 10.442523003),
	53: Vector3(0.191962421, 1.542541146, 15.227006912),
	72: Vector3(0.466109961, 2.203272104, 17.706472397),
	102: Vector3(0.541279197, 2.292452812, 18.671697617),
	117: Vector3(0.386662900, 1.811786771, 19.086120605),
	140: Vector3(0.626970053, 1.483663917, 18.898984909),
	180: Vector3(1.461411595, 1.398301721, 16.428970337),
}


func _duel_reference() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var camera: Camera3D = arena.camera
	for tick in 181:
		for i in 2:
			var fighter := arena.fighters[i]
			fighter.grounded = i == 1 or tick < 40 or tick > 99
			var height := 0.0 if fighter.grounded else 3.6 * sin(PI * (tick - 40) / 60)
			var spread := 3.6 + 4.8 * sin(PI * tick / 180)
			fighter.pelvis.global_position = Vector3((1 - i * 2) * spread + tick * .01, 1 + height, 0)
		if tick == 20:
			camera.hold_opening = false
		if tick == 114:
			camera.shake_tier(&"slam")
		camera._physics_process(1.0 / 120)
		if tick in DUEL:
			_check(camera.global_position.distance_to(DUEL[tick]) < .00001, "duel baseline tick %d" % tick)
	arena.free()


func _brawl() -> void:
	for count: int in [3, 4]:
		var arena: Arena = MATCH.instantiate()
		arena.player_count = count
		root.add_child(arena)
		var camera: Camera3D = arena.camera
		for tick in 6 * hz:
			var t := float(tick) / hz
			for i in count:
				var fighter := arena.fighters[i]
				var phase := t * 2.6 + TAU * i / count
				var x := 10.5 * sin(phase) * sin(t * 1.8)
				var y := 1.0 + 7.5 * maxf(0, sin(phase * 1.6))
				fighter.pelvis.global_position = Vector3(x, y, 0)
				fighter.bodies.Head.global_position = Vector3(x, y + .72, 0)
			if tick % hz == 0:
				camera.shake_tier(&"slam")
			camera._physics_process(1.0 / hz)
			_check(_framed(arena), "%dP brawl tick %d" % [count, tick])
		var hud := arena.hud
		for i in count:
			hud.set_marker(i + 1, hud.size * .5)
		hud._layout_markers()
		for i in count:
			for j in i:
				var gap: Vector2 = hud._marker_layout[i + 1] - hud._marker_layout[j + 1]
				_check(absf(gap.x) >= 32 or absf(gap.y) >= 46, "stacked markers")
		arena.free()


func _framed(arena: Arena) -> bool:
	var camera := arena.camera
	var size := root.get_visible_rect().size
	for fighter in arena.fighters:
		if fighter.health <= 0:
			continue
		for part: Node3D in [fighter.pelvis, fighter.bodies.Head]:
			if not SAFE.has_point(camera.unproject_position(part.global_position) / size):
				return false
	return camera.global_position.z >= camera.min_distance - .001 and camera.global_position.z <= camera.max_distance + .001


func _matrix() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	var menu: Control = host.menu
	menu.time_limits = PackedInt32Array([ROUND])
	menu.bot_seed = 7
	menu.bot_difficulty.assign([1, 2, 3, 4])
	menu.damage_scoring = true
	for stage in menu.STAGES.size():
		for game in menu.MODES.size():
			# Reference fades five pairs. game_modes_test checks that they cannot be picked.
			if not menu.is_mode_available(stage, game):
				continue
			for count in range(2, 5):
				menu.stage_index = stage
				menu.mode_index = game
				menu.player_count = count
				menu.bot_seats.assign(range(1, count))
				var label := "%s / %s / %dP" % [menu.STAGES[stage], menu.MODES[game], count]
				for step in 3:
					menu.accept()
				var arena: Arena = host.get_node("GladeMatch")
				_check(arena.mode_name == menu.MODES[game] and arena.stage.scene_file_path ==
						menu.stage_path(menu.STAGES[stage]), label + " selection")
				_opening(arena, count, label)
				var lineup := arena.seat_config
				await _play_round(arena, label)
				await process_frame
				await process_frame
				_check(menu.visible and not host.has_node("GladeMatch"), label + " return")
				for step in 3:
					menu.accept()
				var again: Arena = host.get_node("GladeMatch")
				_check(again.seat_config == lineup and again.bot_seed == 7 and again.mode.scores.count(0) == count
						and again.mode.winner == -1, label + " rematch")
				again._finish()
				await process_frame
				await process_frame
				launches += 1
		print("[4P] ", menu.STAGES[stage], " complete")
	host.free()


func _opening(arena: Arena, count: int, label: String) -> void:
	_check(arena.fighters.size() == count and arena._stances.size() == count
			and arena._pending_inputs.size() == count and arena._pause.players == count, label + " lineup")
	var hud := arena.hud
	_check(hud.player_count == count and hud._markers.size() == count, label + " HUD")
	for i in count:
		var f := arena.fighters[i]
		var rig := f.get_node("FighterP%d" % (i + 1))
		var mark := arena.stage.get_node("SpawnP%d" % (i + 1)) as Marker3D
		# 5bf 362.5: in the two-player Glade duel the masked fighter wears his second
		# costume, the ochre jacket over off-white trousers. Everywhere else, the red one.
		var duel: bool = i == 1 and count == 2 and arena.stage.name == &"Glade"
		_check(rig.scene_file_path == ("res://scenes/characters/fighter_p2_duel.tscn" if duel
				else "res://scenes/characters/fighter_p%d.tscn" % (i + 1))
				and f.global_position.is_equal_approx(mark.global_position) and f.opening_guard,
				label + " outfit, guard and spawn %d" % i)
		_check(hud.ORBS[i].size() == 5 and hud._markers.has(i + 1) and hud.chi[i] == 1
				and hud.health[i] == 1 and hud.scores[i] == 0, label + " slot %d" % i)
		if count > 2:
			_check(f.position.x * f.facing < 0, label + " facing")
		for j in i:
			_check(f.position.distance_to(arena.fighters[j].position) > 1.2, label + " separation")
			_check(hud.POINTERS[i] - hud.POINTERS[j] > 190, label + " HUD spacing")
	if count > 2:
		_check(_framed(arena), label + " opening bounds")
	match arena.mode_name:
		"King of the Hill":
			_check(arena.mode.focus == [arena.mode.zone], label + " hill")
		"Capture the Fish":
			_check(arena.mode.focus == [arena.mode.basket, arena.mode.prop] and arena.mode.prop.mode_managed, label + " fish")
		"Dodgeball":
			_check(arena.mode.focus == [arena.mode.prop] and not arena.mode.is_armed(), label + " ball")


func _play_round(arena: Arena, label: String) -> void:
	var count := arena.player_count
	var active := true
	var framed := true
	var decisions := [0, 0, 0, 0]
	var idle := [0, 0, 0, 0]
	var worst_idle := 0
	var start := Time.get_ticks_usec()
	for tick in (ROUND + 1) * hz:
		await physics_frame
		if arena.mode.winner >= 0:
			break
		if count > 2 and not _framed(arena):
			framed = false
		for i in count:
			var fighter := arena.fighters[i]
			active = active and fighter.pelvis.global_transform.is_finite() and fighter.pelvis.linear_velocity.is_finite()
			if i > 0 and arena._brains.has(i):
				var brain: BotBrain = arena._brains[i]
				decisions[i] = maxi(decisions[i], brain.decisions)
				active = active and brain.seat == i and brain.difficulty == i + 1
				if arena._reset_delay > 0 or absf(brain.move) > .01 or brain.pose or brain.button != &"" \
						or fighter.action != &"" or fighter.knocked_down or fighter.in_hitstun():
					idle[i] = 0
				else:
					idle[i] += 1
					worst_idle = maxi(worst_idle, idle[i])
		if count == 4:
			live_ticks += 1
	if count == 4:
		live_usec += Time.get_ticks_usec() - start
	_check(active and 0 not in arena._brains, label + " finite simulation, P1 human and correct AI seats")
	_check(framed, label + " active camera bounds")
	_check(worst_idle < hz * 1.5, label + " longest CPU idle %d ticks" % worst_idle)
	_check(arena.mode.remaining == 0 and arena.mode.winner in range(count + 1), label + " timer")
	for i in count:
		var score := arena.mode.scores[i]
		_check(score in range(51) and score == arena.hud.scores[i], label + " score")
		if i > 0:
			_check(decisions[i] >= 6, label + " bot decisions P%d" % (i + 1))
	for tick in hz:
		await physics_frame
	_check(arena.hud.result == arena.mode.winner, label + " reveal")
	for tick in 3 * hz:
		if not is_instance_valid(arena) or arena.is_queued_for_deletion():
			return
		await physics_frame
	_check(false, label + " return timeout")
