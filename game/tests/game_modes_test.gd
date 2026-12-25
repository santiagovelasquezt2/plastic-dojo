extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const MAIN := preload("res://scenes/main.tscn")
## Reference fades these five pairs: cOZJkHw1MEw 18.5-28.5 s.
const FADED := [["Glade", "Capture the Fish"], ["Village", "King of the Hill"],
		["City Park", "Capture the Fish"], ["City Park", "Dodgeball"], ["Ninja Hideout", "Dodgeball"]]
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
			for step in menu.MODES.size():
				if menu.mode_index == j:
					break
				menu.move_cursor(1)
			if [stage, menu.MODES[j]] in FADED:
				_check(menu.mode_index != j, "%s / %s is faded and cannot be picked" % [stage, menu.MODES[j]])
				menu.back()
				continue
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
	_check(launches == 27, "every pair reference offers launches: %d" % launches)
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
	await _hill_routes(rate)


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
## point each 0.2 s). A gold crown rises for each point at both rates (45.2-47.2 s
## in a fight, 36-39 s in a pose).
func _hill_cadence(rate: int) -> void:
	var arena := _arena("King of the Hill", Vector3(1.46,2.4,0), Vector3(-3.1,.21,0))
	var plain: Dictionary = await _score_ticks(arena, 2.0, rate)
	_check(_steady(plain.ticks, roundi(.4 * rate)), "one point each 0.4 s on the hill: %s" % [plain.ticks])
	_check(plain.crowns >= 1 and plain.crowns <= 2, "a crown for each point at the plain rate: %d" % plain.crowns)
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
	_check(arena.mode.zone.crowns().size() <= 2, "fewer crowns after the pose")
	arena.mode.points_per_second = 0
	await _score_ticks(arena, .8, rate)
	_check(arena.mode.zone.crowns().is_empty(), "crowns stop with the points")
	arena.free()


# Stage file, hill centre x and deck height, width (fighter heights), then
# three spawn points in fighter heights: one on the hill where the old 3 H
# hill at the stage origin did not reach, one for P2 off the hill (null = the
# stage's own P2 spawn), and one on that old hill which reference does not score
# (null = the old hill was inside the reference hill).
const HILLS := [
	# Audit O5. 1ueveCIqD-Q 29 and 38.4 s: the strip runs from wall to wall, 1.18
	# times the gap between the eaves. The old hill was 3.0 H wide.
	["city_park", Vector2(-0.492, 0), 6.766, Vector2(1.95, .05), Vector2(3.9, 2.5), null], # P2 waits on the right roof.
	# Audit O6. ItGUEhym2Q0 and gYKXwta95RE 633 s: the hanging beam in front of
	# the stone face. The old hill was on the floor below the beam.
	["staring_forest", Vector2(-0.378, 2.867), 3.06, Vector2(.9, 2.95), null, Vector2(0, .1)],
	# Audit O6. qrnCbBZ-pWc 1830 s and 7e9uzJ1p0DY 120 s: the left end of the
	# upper balcony of the right tower. The old hill was on the low bridge.
	["ninja_hideout", Vector2(2.147, 180.0 / 34), 2.46, Vector2(1.3, 5.35), null, Vector2(.4, .1)],
]


## A match on another stage. Spawn points are in fighter heights. A null
## point keeps the spawn of the stage.
func _stage_arena(file: String, mode: String, p1: Variant, p2: Variant = null) -> Node:
	var arena := MATCH.instantiate()
	arena.mode_name = mode
	arena.seconds = 30
	arena.select_stage(load("res://scenes/stages/%s.tscn" % file))
	# Staring Forest alone is authored in metres and drops the stage scale.
	var unit := 1.7 if file == "staring_forest" else 1.0
	if p1 != null:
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


## Hold `keys` until `done` is true for P1. The step fails after `limit` s.
## The route checks are about the decks: loose gear leaves the round, because
## a grab takes a pot on the deck above before it takes the deck.
func _drive(arena: Node, keys: Array, done: Callable, limit: float, rate: int, what: String) -> void:
	for key: Key in keys:
		_hold(key, true)
	var ticks := 0
	while not done.call(arena.fighters[0]) and ticks < limit * rate:
		await physics_frame
		ticks += 1
		for prop: Node in get_nodes_in_group(WeaponProp.GROUP):
			if arena.is_ancestor_of(prop):
				prop.queue_free()
	for key: Key in keys:
		_hold(key, false)
	_check(ticks < limit * rate, "%s. P1 is at %s" % [what, arena.fighters[0].pelvis.global_position])


## One press of the jump key.
func _jump_key(rate: int) -> void:
	_hold(KEY_W, true)
	for tick in rate / 20:
		await physics_frame
	_hold(KEY_W, false)


## The reference way up to a high deck. rACwTMDssIE 203 s, lesson card "Grabbing
## Platforms": "GRAB the high platform [...] RELEASE by PRESSING X when
## swinging upwards." A jump, a held grab that catches the deck above, then a
## jump from the grip. `toward` is the stick direction on the way up.
func _climb(arena: Node, rate: int, toward: Key, what: String) -> void:
	await _drive(arena, [], func(f: Node) -> bool: return f.grounded and absf(f.pelvis.linear_velocity.x) < .4, 2.0, rate,
			"%s: P1 stands below the deck" % what)
	var below: float = arena.fighters[0].pelvis.global_position.y
	await _jump_key(rate)
	_hold(KEY_H, true)
	await _drive(arena, [], func(f: Node) -> bool: return is_instance_valid(f.grip), 2.0, rate,
			"%s: a jump and a held grab catch the deck above" % what)
	if toward != KEY_NONE:
		_hold(toward, true)
	for tick in rate / 5:
		await physics_frame
	await _jump_key(rate)
	_hold(KEY_H, false)
	await _drive(arena, [], func(f: Node) -> bool: return f.grounded and f.pelvis.global_position.y > below + 3.0, 4.0, rate,
			"%s: a jump from the grip puts P1 on the deck" % what)
	if toward != KEY_NONE:
		_hold(toward, false)


## P1 must hold the hill and get a point within two seconds.
func _takes_hill(arena: Node, rate: int, what: String) -> void:
	var points: int = arena.hud.scores[0]
	await _drive(arena, [], func(_f: Node) -> bool: return arena.mode.holder == 0 and arena.hud.scores[0] > points, 2.0, rate,
			"%s: P1 holds the hill and scores" % what)


## The reference hills on Staring Forest and Ninja Hideout are on high decks. A
## jump needs the floor or a grip (there is no second jump in the air), so a
## fighter must get from its own spawn to each hill with the reference moves.
## Real keys move P1. P2 does not move.
func _hill_routes(rate: int) -> void:
	# gYKXwta95RE 633 s: the holder is on the hanging beam, 4.9 m above the
	# floor. One climb from the floor below it.
	var arena := _stage_arena("staring_forest", "King of the Hill", null)
	var hill: Node3D = arena.mode.zone
	await _drive(arena, [], func(f: Node) -> bool: return f.grounded, 2.0, rate, "forest: P1 stands at its spawn")
	_check(arena.fighters[0].pelvis.global_position.y < hill.global_position.y - 2.5 and arena.mode.holder == -1,
			"forest: the spawn is on the floor below the hill")
	await _drive(arena, [KEY_D], func(f: Node) -> bool: return f.pelvis.global_position.x > hill.global_position.x - 1.4, 4.0, rate,
			"forest: P1 walks below the beam")
	await _climb(arena, rate, KEY_NONE, "forest")
	await _takes_hill(arena, rate, "forest")
	arena.free()
	# The upper balcony of the right tower, 9.0 m above the floor. P1 starts
	# on the left cliff. Two climbs: floor to the lower right balcony, then
	# that balcony to the hill.
	arena = _stage_arena("ninja_hideout", "King of the Hill", null)
	hill = arena.mode.zone
	await _drive(arena, [], func(f: Node) -> bool: return f.grounded, 2.0, rate, "ninja: P1 stands at its spawn")
	_check(arena.fighters[0].pelvis.global_position.y < hill.global_position.y - 2.5 and arena.mode.holder == -1,
			"ninja: the spawn is below the hill")
	var at_tower := func(f: Node) -> bool:
		var at: Vector3 = f.pelvis.global_position
		return f.grounded and at.x > hill.global_position.x - 1.05 and at.y < 1.5
	await _drive(arena, [KEY_D], at_tower, 10.0, rate, "ninja: P1 walks off the cliff and along the floor to the right tower")
	await _climb(arena, rate, KEY_D, "ninja, lower balcony")
	_check(arena.mode.holder == -1 and arena.hud.scores[0] == 0, "ninja: the lower balcony is not the hill")
	# The hand goes ahead of the body: come to the hill side with the face to the left.
	await _drive(arena, [KEY_D], func(f: Node) -> bool: return f.pelvis.global_position.x > hill.global_position.x + 3.75, 4.0, rate,
			"ninja: P1 walks along the lower balcony")
	await _drive(arena, [KEY_A], func(f: Node) -> bool: return f.pelvis.global_position.x < hill.global_position.x + 3.35, 4.0, rate,
			"ninja: P1 turns below the hill")
	await _climb(arena, rate, KEY_A, "ninja, upper balcony")
	await _takes_hill(arena, rate, "ninja")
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
	await _fish_return(arena, rate)
	_check(arena.hud.scores[0] == 10 and arena.mode.carrier == -1, "fish available after its return")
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
	# f7fM3VLyGVg 23 s: "Score!" for P2 is under the P2 panel, x 444 to 517.
	_dunk(arena, 1)
	await physics_frame
	await physics_frame
	var callout: Control = arena.mode.callout
	_check(arena.hud.scores[1] == 10 and callout.visible and callout.seat == 1
			and absf(callout.box().position.x - 444) < 4 and absf(callout.box().end.x - 517) < 4,
			"Score! moves under the panel of the seat that scored: %s" % callout.box())
	arena.free()
	await _fish_ko(rate)
	await _fish_last_goal(rate)
	for place: Array in FISH_PLACES:
		await _fish_place(rate, place)


## A deliberate drop through the mouth, with credit for `seat`.
func _dunk(arena: Node, seat: int) -> void:
	var mode: Node = arena.mode
	mode.reset_prop()
	mode.prop.global_position = arena.fighters[seat].pelvis.global_position
	mode.handle_input(seat, &"grab", Vector2.ZERO)
	mode.drop(seat)
	mode.previous = mode.basket.to_global(Vector3.UP * .2)
	mode.prop.global_position = mode.basket.to_global(Vector3.DOWN * .2)


## Reference clocks from the two Windmill goals of f7fM3VLyGVg (29.97 fps):
## - "Score!" shows from frame 2351 to 2426 and from 2751 to 2826: 2.503 s.
##   It is white, under the panel of the scorer: x 135 to 212, y 103 to 138 at
##   1280x720 (research frame 0015). There is no label at the bowl.
## - 47 to 48 s (stages_all M4, windmill_4.jpg) and 79 s: the cavity of the
##   bowl glows warm white at a goal. 23 s: no glow later in the "Score!" time.
## - The fish is gone in that time. It then falls from above the picture: it
##   is in view by frame 2433 (2.736 s) and at ground level at frames 2465 to
##   2466 and 2866 to 2867 (3.804 to 3.871 s after the goal).
## - Frames 2868 to 2880: the body stays near the ground. 83 s: it lies where
##   it fell.
func _fish_return(arena: Node, rate: int) -> void:
	var mode: Node = arena.mode
	var fish: RigidBody3D = mode.prop
	var callout: Control = mode.callout
	var goal_tick: int = arena.sim_tick
	_check(not fish.visible and mode.carrier == -1, "the goal takes the fish out of play")
	_check(callout.visible and callout.seat == 0 and callout.text == "Score!" and callout.ink == Color.WHITE
			and callout.get_parent() == arena.hud, "white Score! on the HUD of the scorer")
	var box: Rect2 = callout.box()
	_check(absf(box.position.x - 135) < 4 and absf(box.end.x - 212) < 4
			and absf(box.position.y - 103) < 4 and absf(box.end.y - 138) < 4, "Score! is under the P1 panel: %s" % box)
	_check(mode.basket.find_children("*", "Label3D", true, false).is_empty(), "no label at the bowl")
	var light: MeshInstance3D = mode.basket.get_node("Flash")
	var glow: Color = light.material_override.albedo_color
	var across: float = mode.basket.rim_radius() * 2.0
	_check(light.visible and mode.basket.flash_strength() > .9 and glow.a > .9
			and glow.r > .95 and glow.g > .9 and glow.b > .7 and glow.b < glow.g
			and light.material_override.blend_mode == BaseMaterial3D.BLEND_MODE_ADD,
			"the bowl glows warm white at the goal: %s" % glow)
	_check(light.mesh.size.x < across * 1.3 and light.mesh.size.y < across
			and light.position.length() < .2, "the light stays at the mouth of the bowl: %s" % light.mesh.size)
	_tap(KEY_H)
	await physics_frame
	_check(mode.carrier == -1 and not arena.fighters[0].holding_prop, "no fish to grab while it is away")
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var ground: float = space.intersect_ray(PhysicsRayQueryParameters3D.create(
			mode.origin, mode.origin + Vector3.DOWN * 3, 3)).position.y
	var label_off := -1.0
	var back := -1.0
	var landed := -1.0
	var hidden_with_label := true
	var light_at_half := -1.0
	var light_off := -1.0
	var rebound := 0.0
	var drift := 0.0
	var elapsed := 0.0
	while elapsed < 4.6:
		await physics_frame
		elapsed = float(arena.sim_tick - goal_tick) / rate
		if label_off < 0 and not callout.visible:
			label_off = elapsed
		if light_at_half < 0 and elapsed >= .5:
			light_at_half = mode.basket.flash_strength()
		if light_off < 0 and not light.visible:
			light_off = elapsed
		if back < 0 and fish.visible:
			back = elapsed
			_check(fish.global_position.y > mode.basket.global_position.y + 4.0 and fish.linear_velocity.y <= 0,
					"the fish comes back from above the picture: %s" % fish.global_position)
		if back < 0 and label_off < 0 and fish.visible:
			hidden_with_label = false
		if back >= 0 and landed < 0 and fish.global_position.y < ground + .45:
			landed = elapsed
		if landed >= 0:
			rebound = maxf(rebound, fish.global_position.y - ground)
			drift = maxf(drift, absf(fish.global_position.x - mode.origin.x))
	var tick := 1.5 / rate
	_check(absf(label_off - 2.503) < .05, "Score! shows for 2.5 s: %.3f" % label_off)
	_check(light_at_half > .3 and light_at_half < .7 and light_off > .8 and light_off < label_off - 1.0,
			"the goal light fades and is out before Score! goes: %.2f at 0.5 s, off at %.2f s" % [light_at_half, light_off])
	_check(hidden_with_label and back >= label_off - tick and back <= 2.736 + tick,
			"the fish is away while Score! shows and is in view by 2.736 s: %.3f" % back)
	_check(landed >= 3.804 - tick and landed <= 3.871 + tick, "the fish is on the ground 3.80 to 3.87 s after the goal: %.3f" % landed)
	_check(rebound < .6 and drift < .5, "the fish stays where it falls: rebound %.2f m, drift %.2f m" % [rebound, drift])


## f7fM3VLyGVg research frames 0007 to 0009: P2 goes 10 -> 13 while P1 dies and
## returns. Frame 0013 shows 13. gYKXwta95RE 318 s shows 33. A KO gives 3.
func _fish_ko(rate: int) -> void:
	for attacked in [true, false]:
		var arena := MATCH.instantiate()
		arena.mode_name = "Capture the Fish"
		arena.player_count = 4
		arena.seconds = 30
		root.add_child(arena)
		for tick in rate / 2:
			await physics_frame
		var victim: Node = arena.fighters[1]
		if attacked:
			victim.health = 5
			victim.receive_hit(arena.fighters[2], 10, Vector3.UP)
		else:
			victim.health = 0
		for tick in 3:
			await physics_frame
		var want := PackedInt32Array([0, 0, 3 if attacked else 0, 0])
		_check(victim.health == 0 and arena.mode.scores == want and arena.hud.scores[2] == want[2],
				"a KO gives the attacker 3 points, a death with no attacker gives none: %s" % arena.mode.scores)
		arena.free()


## The goal that ends the round shows its "Score!" with the last picture. The
## result screen replaces the player panels, so the text goes with them.
func _fish_last_goal(rate: int) -> void:
	var arena := MATCH.instantiate()
	arena.mode_name = "Capture the Fish"
	arena.seconds = 30
	arena.score_limit = 10
	root.add_child(arena)
	for tick in rate / 2:
		await physics_frame
	_dunk(arena, 0)
	for tick in 3:
		await physics_frame
	var callout: Control = arena.mode.callout
	_check(arena.mode.winner == 1 and callout.visible and callout.seat == 0,
			"the goal that wins the round shows Score!: winner %d" % arena.mode.winner)
	for tick in 8 * rate:
		await physics_frame
		if arena.hud.result >= 0:
			break
	for tick in 3:
		await physics_frame
	_check(arena.hud.result == 1 and not callout.visible, "no Score! on the result screen")
	arena.free()


## Stage, rim centre and fish start in fighter heights, angle of the bowl,
## and if the stage is under the base of the bowl.
const FISH_PLACES := [
	# f7fM3VLyGVg 43 s and 83 s: bowl on the mill deck, fish in the left field.
	["windmill", Vector2(-1.6, 4.2), 0.0, Vector2(-5.5, 0.4), true],
	# gYKXwta95RE 318 s: the fish is on the low bridge by the right tower.
	# The reference bowl is on the left face of the left cliff with its mouth
	# over the drop, (-6.4, 0.24) at 90 degrees. Our stage has a wall 0.6 H in
	# front of that mouth, so no throw can go in. The bowl keeps the default
	# place, with no support, until the stage has the open lane.
	["ninja_hideout", Vector2(0, 2), 0.0, Vector2(0.45, 0.4), false],
	# No reference capture. Inferred: bowl on the left ledge, fish on the right.
	["staring_forest", Vector2(-6.1, 3.37), 0.0, Vector2(5.6, 2.35), true],
]


func _fish_place(rate: int, place: Array) -> void:
	var file: String = place[0]
	var arena := MATCH.instantiate()
	arena.mode_name = "Capture the Fish"
	arena.seconds = 30
	arena.select_stage(load("res://scenes/stages/%s.tscn" % file))
	root.add_child(arena)
	var mode: Node = arena.mode
	var bowl: Node3D = mode.basket
	var h: float = arena.fighters[0].H
	_check(bowl.global_position.distance_to(Vector3(place[1].x, place[1].y, 0) * h) < .02
			and absf(bowl.rotation.z - place[2]) < .001, "%s bowl place: %s" % [file, bowl.global_position / h])
	_check(mode.origin.distance_to(Vector3(place[3].x, place[3].y, 0) * h) < .02, "%s fish start: %s" % [file, mode.origin / h])
	for tick in rate:
		await physics_frame
	# The bowl does not float: the stage is at its base or holds it.
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var rim: Vector3 = bowl.global_position
	var into: Vector3 = bowl.global_transform.basis.y * -1.0
	if place[4]:
		var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(rim, rim + into * (bowl.depth() + .1), 3))
		_check(not support.is_empty(), "%s bowl has the stage under its base" % file)
	# A throw needs room in front of the mouth for a fighter and its arm. The
	# reference place on Ninja Hideout has our stage wall at 1.02 m: 2 goals in 14
	# scripted leaps, each a rebound.
	var front := space.intersect_ray(PhysicsRayQueryParameters3D.create(rim - into * .1, rim - into * 1.6, 1))
	_check(front.is_empty(), "%s: free space in front of the mouth of the bowl" % file)
	_check(bowl.rim_radius() * 2 / h > 1.5 and bowl.rim_radius() * 2 / h < 1.6
			and bowl.depth() / (bowl.rim_radius() * 2) > .42 and bowl.depth() / (bowl.rim_radius() * 2) < .5,
			"%s bowl is 1.52 to 1.58 H across and 0.43 to 0.5 as deep" % file)
	# The fish lies on the ground at its start.
	var fish: RigidBody3D = mode.prop
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(mode.origin, mode.origin + Vector3.DOWN * 3, 3))
	_check(not ground.is_empty() and absf(fish.global_position.x - mode.origin.x) < .35
			and fish.global_position.y - ground.position.y < .45 and fish.linear_velocity.length() < .5,
			"%s fish lies at its start: %s" % [file, fish.global_position / h])
	# A fish that flies into the mouth scores. Hold it, drop it and let it
	# fly from 0.8 m in front of the rim.
	mode.prop.global_position = arena.fighters[0].pelvis.global_position
	mode.handle_input(0, &"grab", Vector2.ZERO)
	mode.drop(0)
	mode.prop.global_position = rim - into * .8
	mode.prop.linear_velocity = into * 6.0
	mode.previous = mode.prop.global_position
	for tick in rate / 2:
		await physics_frame
		if arena.hud.scores[0] > 0:
			break
	_check(arena.hud.scores[0] == 10 and not fish.visible, "%s: a fish that flies into the mouth scores: %s" % [file, arena.hud.scores])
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
