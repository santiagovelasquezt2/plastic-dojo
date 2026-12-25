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
