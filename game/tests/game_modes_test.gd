extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const MAIN := preload("res://scenes/main.tscn")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[GAME_MODES] FAIL %d Hz " % Engine.physics_ticks_per_second, message)
		failed = true


func _run() -> void:
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		await _launch_matrix()
		await physics_frame
		await _deathmatch(rate)
		await _hill(rate)
		await _fish(rate)
		await _ball(rate, false)
		await _ball(rate, true)
		if not failed:
			print("[GAME_MODES] %d Hz OK" % rate)
	if not failed:
		print("[GAME_MODES] PASS")
	quit(1 if failed else 0)


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


## A real key hold. The pad router reads holds from the physical key state.
func _hold(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _launch_matrix() -> void:
	var main := MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var menu: Control = main.menu
	var launches := 0
	for i in menu.STAGES.size():
		var stage: String = menu.STAGES[i]
		var path: String = menu.stage_path(stage)
		if not ResourceLoader.exists(path):
			continue
		for j in menu.MODES.size():
			menu.stage_index = i
			menu.mode_index = 0
			menu.accept()
			for step in j:
				menu.move_cursor(1)
			menu.accept()
			menu.move_cursor(1)
			menu.change_setting(1)
			var seconds: int = menu.time_limits[menu.time_index]
			menu.move_cursor(1)
			menu.change_setting(1)
			menu.accept()
			await physics_frame
			await physics_frame
			var arena := main.get_node_or_null("GladeMatch")
			var label := "%s / %s" % [stage, menu.MODES[j]]
			_check(arena != null and arena.stage.scene_file_path == path and arena.mode_name == menu.MODES[j], label)
			if arena:
				launches += 1
				_check(root.get_camera_3d() == arena.camera and arena.hud.seconds_left < seconds
						and arena.hud.seconds_left > seconds - 1 and arena.mode.limit == menu.score_limit,
						label + " camera, clock and limit")
				if stage == "Whale Restaurant":
					_check(arena.stage.show_basket == (j == 2), label + " single basket")
				_tap(KEY_ESCAPE)
			await process_frame
			await process_frame
			_check(menu.visible and not main.has_node("GladeMatch"), label + " exit")
	_check(launches >= 20, "all four modes on each merged stage")
	main.free()


func _arena(mode: String, p1: Vector3, p2: Vector3, limit := 0, seconds := 30) -> Node:
	var arena := MATCH.instantiate()
	arena.mode_name = mode
	arena.score_limit = limit
	arena.seconds = seconds
	arena.get_node("Glade/SpawnP1").position = p1
	arena.get_node("Glade/SpawnP2").position = p2
	root.add_child(arena)
	return arena


func _deathmatch(rate: int) -> void:
	var arena := _arena("Deathmatch", Vector3(1,.11,0), Vector3(-3.1,.21,0), 1)
	arena.fighters[1].health = 0
	await physics_frame
	_check(arena.hud.scores[0] == 1 and arena.mode.winner == 1 and arena.hud.result == -1, "KO limit before reveal")
	for tick in range(rate / 2):
		await physics_frame
	_check(arena.hud.result == 1, "winner reveal")
	arena.free()
	arena = _arena("Deathmatch", Vector3(1,.11,0), Vector3(-3.1,.21,0), 0, 1)
	arena.mode.damage_scoring = true
	arena.fighters[0].health -= 7
	await physics_frame
	_check(arena.hud.scores[1] == 0, "fractional damage")
	arena.fighters[0].health -= 6
	await physics_frame
	_check(arena.hud.scores[1] == 1, "accumulated damage")
	for tick in range(rate - 2):
		await physics_frame
	_check(arena.hud.seconds_left == 0 and arena.mode.winner == 2, "timed winner")
	arena.free()
	arena = _arena("Deathmatch", Vector3(1,.11,0), Vector3(-3.1,.21,0), 1)
	for fighter in arena.fighters:
		fighter.health = 0
	await physics_frame
	_check(arena.mode.winner == 0 and arena.hud.result == -1, "simultaneous KO tie")
	for tick in range(rate / 2):
		await physics_frame
	_check(arena.hud.result == 0, "tie reveal")
	arena.free()


func _hill(rate: int) -> void:
	var arena := _arena("King of the Hill", Vector3(1.46,2.4,0), Vector3(-3.1,.21,0))
	for tick in rate:
		await physics_frame
	_check(arena.mode.holder == 0 and arena.hud.scores[0] == 2, "sole occupant")
	arena.free()
	arena = _arena("King of the Hill", Vector3(1,2.345,0), Vector3(2,2.464,0))
	for tick in rate:
		await physics_frame
	_check(arena.mode.holder == -1 and arena.hud.scores[0] + arena.hud.scores[1] == 0, "contested")
	arena.free()
	await _hill_cadence(rate)
	for place: Array in HILLS:
		await _hill_place(rate, place)


## Each tick on which P1's score changed during `seconds`, and the largest
## number of crowns in the air in that time.
func _score_ticks(arena: Node, seconds: float, rate: int) -> Dictionary:
	var ticks := PackedInt32Array()
	var last: int = arena.hud.scores[0]
	var crowns := 0
	for tick in roundi(seconds * rate):
		await physics_frame
		if arena.hud.scores[0] != last:
			_check(arena.hud.scores[0] == last + 1, "the hill gives one point at a time")
			last = arena.hud.scores[0]
			ticks.append(tick)
		crowns = maxi(crowns, arena.mode.zone.crowns().size())
	return {ticks = ticks, crowns = crowns}


func _steady(ticks: PackedInt32Array, gap: int) -> bool:
	for i in range(1, ticks.size()):
		if ticks[i] - ticks[i - 1] != gap:
			return false
	return ticks.size() >= 4


## Reference cadence, 1ueveCIqD-Q at 29.97 fps. Plain hold: frames 1356-1417,
## 52 -> 57 in 2.035 s (2.46 points per second, one point each 0.4 s). Free
## Pose: frames 1108-1174, 32 -> 43 in 2.203 s (4.99 points per second, one
## point each 0.2 s). Gold crowns rise from the holder only at the pose rate
## (36-39 s, 50-53 s, gYKXwta95RE 633 s; none at 00:51 in research frame 0015).
func _hill_cadence(rate: int) -> void:
	var arena := _arena("King of the Hill", Vector3(1.46,2.4,0), Vector3(-3.1,.21,0))
	var plain: Dictionary = await _score_ticks(arena, 2.0, rate)
	_check(_steady(plain.ticks, roundi(.4 * rate)), "one point each 0.4 s on the hill: %s" % [plain.ticks])
	_check(plain.crowns == 0, "no crowns at the plain rate: %d" % plain.crowns)
	# Free Pose is the pose button with a stick direction. The fighter stays put.
	var x: float = arena.fighters[0].pelvis.global_position.x
	_hold(KEY_E, true)
	_hold(KEY_D, true)
	var posed: Dictionary = await _score_ticks(arena, 2.0, rate)
	_check(arena.fighters[0].free_pose and absf(arena.fighters[0].pelvis.global_position.x - x) < .3,
			"Free Pose holds the fighter on the hill")
	posed.ticks.remove_at(0) # The point in progress when the pose started.
	_check(_steady(posed.ticks, roundi(.2 * rate)), "one point each 0.2 s in a Free Pose: %s" % [posed.ticks])
	_check(posed.crowns >= 3 and posed.crowns <= 4, "three or four crowns over a posing holder: %d" % posed.crowns)
	var head: Vector3 = arena.fighters[0].bodies.Head.global_position
	for crown: Node3D in arena.mode.zone.crowns():
		var rise := crown.global_position.y - head.y
		_check(absf(crown.global_position.x - head.x) < .45 and rise > .1 and rise < 1.5,
				"crowns rise over the holder's head: %s" % [crown.global_position - head])
	_hold(KEY_E, false)
	_hold(KEY_D, false)
	var after: Dictionary = await _score_ticks(arena, 2.0, rate)
	_check(not arena.fighters[0].free_pose, "pose release")
	after.ticks.remove_at(0)
	_check(_steady(after.ticks, roundi(.4 * rate)), "the plain rate returns after the pose: %s" % [after.ticks])
	_check(arena.mode.zone.crowns().is_empty(), "crowns stop with the pose")
	arena.free()


# Stage file, hill centre x and deck height, width (fighter heights), then
# three spawn points in fighter heights: one on the hill where the old 3 H
# hill at the stage origin did not reach, one for P2 off the hill (null = the
# stage's own P2 spawn), and one on that old hill which reference does not score
# (null = the old hill was in the air, or inside the reference hill).
const HILLS := [
	# Audit O5. 1ueveCIqD-Q 38.4 s: the strip covers the paved lane between the
	# benches, about 5.9 H. The old hill was 3.0 H wide.
	["city_park", Vector2(-0.492, 0), 5.8, Vector2(1.95, .05), Vector2(2.95, .45), null],
	# Audit O6. ItGUEhym2Q0 and gYKXwta95RE 633 s: the hanging beam in front of
	# the stone face. The old hill was in the air at the stage origin.
	["staring_forest", Vector2(-0.378, 2.867), 3.06, Vector2(.9, 2.95), null, null],
	# Audit O6. qrnCbBZ-pWc 1830 s and 7e9uzJ1p0DY 120 s: the left end of the
	# upper balcony of the right tower. The old hill was on the low bridge.
	["ninja_hideout", Vector2(2.147, 180.0 / 34), 2.46, Vector2(1.3, 5.35), null, Vector2(.4, .1)],
]


## A match on another stage. Spawn points are in fighter heights.
func _stage_arena(file: String, mode: String, p1: Vector2, p2: Variant = null) -> Node:
	var arena := MATCH.instantiate()
	arena.mode_name = mode
	arena.seconds = 30
	arena.select_stage(load("res://scenes/stages/%s.tscn" % file))
	# Staring Forest alone is authored in metres and drops the stage scale.
	var unit := 1.7 if file == "staring_forest" else 1.0
	arena.stage.get_node("SpawnP1").position = Vector3(p1.x, p1.y, 0) * unit
	if p2 != null:
		arena.stage.get_node("SpawnP2").position = Vector3(p2.x, p2.y, 0) * unit
	root.add_child(arena)
	return arena


func _hill_place(rate: int, place: Array) -> void:
	var file: String = place[0]
	var arena := _stage_arena(file, "King of the Hill", place[3], place[4])
	var zone: Node3D = arena.mode.zone
	var h: float = arena.fighters[0].H
	_check(zone.global_position.distance_to(Vector3(place[1].x, place[1].y, 0) * h) < .02
			and absf(zone.width - place[2] * h) < .02, "%s hill place and width: %s %s" % [file, zone.global_position / h, zone.width / h])
	# The hill is a deck that a fighter can stand on, along its whole width.
	await physics_frame
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for along in [-.45, 0.0, .45]:
		var top: Vector3 = zone.to_global(Vector3(along * zone.width, .6, 0))
		var query := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 1.2, 3)
		_check(not space.intersect_ray(query).is_empty(), "%s hill has a deck under it at %.2f" % [file, along])
	for tick in rate - 1:
		await physics_frame
	_check(arena.mode.holder == 0 and arena.hud.scores[0] == 2 and arena.hud.scores[1] == 0,
			"%s: a fighter on the reference hill scores: %s" % [file, arena.hud.scores])
	arena.free()
	if place[5] == null:
		return
	arena = _stage_arena(file, "King of the Hill", place[5], place[4])
	for tick in rate:
		await physics_frame
	_check(arena.fighters[0].grounded and arena.mode.holder == -1 and arena.hud.scores[0] == 0,
			"%s: the old hill place does not score: %s" % [file, arena.hud.scores])
	arena.free()


func _pickup(arena: Node, rate: int) -> void:
	for tick in range(rate / 4):
		await physics_frame
	_tap(KEY_H)
	for tick in range(rate / 4):
		await physics_frame
	_check(arena.mode.carrier == 0 and arena.mode.prop.freeze and
			arena.mode.prop.global_position.distance_to(arena.fighters[0].hand_position()) < .05,
			arena.mode_name + " pickup follows hand")


func _fish(rate: int) -> void:
	# Face right under the elevated rim. A vertical throw must go up through
	# the mouth, then score only on the descending crossing.
	var arena := _arena("Capture the Fish", Vector3(.55,.059,0), Vector3(3,.195,0))
	var fish := arena.mode.prop as WeaponProp
	_check(fish != null and fish.scene_file_path == "res://scenes/props/fish.tscn"
			and fish.kind == &"fish", "mode uses the shared Fish prop")
	_check(fish != null and fish.collision_mask == WeaponProp.WORLD
			and not fish.is_in_group(WeaponProp.GROUP) and not fish.available(),
			"only the mode can grab the objective")
	await _pickup(arena, rate)
	_check(arena.fighters[0].held_prop == null and arena.fighters[0].holding_prop,
			"mode carry has no weapon grip")
	arena.fighters[0].press(&"punch", Vector2(0, 1))
	var above := false
	for tick in rate * 2:
		await physics_frame
		if arena.mode.prop.global_position.y > arena.mode.basket.global_position.y:
			above = true
			_check(arena.hud.scores[0] == 0, "ascending shot")
		if arena.hud.scores[0] > 0:
			break
	_check(above and arena.hud.scores[0] == 10 and arena.mode.thrower == -1, "fish basket score and reset")
	for tick in rate:
		await physics_frame
	_check(arena.hud.scores[0] == 10 and arena.mode.carrier == -1
			and arena.mode.prop.global_position.distance_to(arena.mode.origin) < 1.2, "fish available after goal")
	_tap(KEY_H)
	_check(arena.mode.carrier == 0, "reclaim fish")
	_tap(KEY_H)
	_check(arena.mode.carrier == -1 and arena.mode.thrower == 0 and not arena.mode.prop.freeze,
			"deliberate drop retains scoring credit")
	_tap(KEY_H)
	_check(arena.mode.carrier == 0, "reclaim dropped fish")
	arena.fighters[0].receive_hit(arena.fighters[1], 10, Vector3.UP)
	await physics_frame
	_check(arena.mode.carrier == -1 and arena.mode.thrower == -1 and not arena.mode.prop.freeze,
			"hit knocks fish loose without scoring credit")
	arena.free()


func _ball(rate: int, guard: bool) -> void:
	var arena := _arena("Dodgeball", Vector3(.2,.02,0), Vector3(2.35,.18,0), 5)
	await _pickup(arena, rate)
	if guard:
		arena.fighters[1].press(&"guard", Vector2.LEFT, true)
	_tap(KEY_F)
	for tick in rate:
		await physics_frame
		if arena.mode.winner >= 0:
			break
	var scorer := 1 if guard else 0
	_check(arena.fighters[1 - scorer].health == 0 and arena.hud.scores[scorer] == 5
			and arena.mode.winner == scorer + 1, "ball elimination, guard=%s" % guard)
	arena.free()
