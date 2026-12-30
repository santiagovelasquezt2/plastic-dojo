extends SceneTree

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const LESSON := preload("res://scenes/challenges/solo_tutorial.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var failed := false
var rate := 60


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("[SOLO_CHALLENGES] FAIL %d Hz " % rate, reason)
		failed = true


func _counts(badges: Node3D) -> Array:
	return badges.tosses.map(func(badge): return badge.count)


func _ticks(seconds: float) -> void:
	for i in ceili(rate * seconds):
		await physics_frame


## Counts that appear in this time. Each badge must leave the chest of this fighter.
func _new_badges(seconds: float, badges: Node3D, fighter: Fighter) -> Array:
	var known: Array = badges.tosses.duplicate()
	var counts := []
	for i in ceili(rate * seconds):
		await physics_frame
		for badge in badges.tosses:
			if badge not in known:
				known.append(badge)
				counts.append(badge.count)
				_check(badge.origin.distance_to(fighter.bodies.Torso.global_position) < .35, "%dx leaves the chest" % badge.count)
	return counts


func _input_key(key: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	root.push_input(event)


func _run() -> void:
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await physics_frame
		_boundaries()
		await _menu_nav()
		await _challenges()
		await _tutorial()
		if failed:
			quit(1)
			return
		print("[SOLO_CHALLENGES] %d Hz complete" % rate)
	print("[SOLO_CHALLENGES] PASS")
	quit()


func _boundaries() -> void:
	var cuts := {1: [1500, 5000, 12500, 20000], 2: [5000, 15000, 30000, 40000], 4: [500, 3500, 15000, 35000]}
	for row in cuts:
		for i in 4:
			var score: int = cuts[row][i]
			_check(Game.medal_for(row, score - 1) == i and Game.medal_for(row, score) == i + 1
				and Game.medal_for(row, score + 1) == i + 1, "threshold %d in row %d" % [score, row])


## UI-1 / UI-2: the pink focus strip exists and the cursor walks all nine rows.
func _menu_nav() -> void:
	var solo := SOLO.instantiate()
	solo.save_path = "" # Never the player's own progress.
	root.add_child(solo)
	var menu = solo.menu
	var bar: Image = menu.OPTIONS.get_image()
	var region: Rect2i = Rect2i(menu.HIGHLIGHT)
	_check(Rect2i(Vector2i.ZERO, bar.get_size()).encloses(region), "focus strip source rect inside its texture")
	var opaque := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			opaque += int(bar.get_pixel(x, y).a > .9)
	_check(opaque > region.get_area() * .8, "focus strip source is solid pixels")
	var pink := bar.get_pixel(region.position.x + region.size.x / 2, region.position.y + region.size.y / 2)
	_check(pink.r > .9 and pink.g < .4 and pink.b > .5, "focus strip is hot pink")
	_check(menu.selection == 0 and menu.ROWS.size() == 9, "focus starts on Tutorial, nine rows")
	for want in range(1, 9):
		_input_key(KEY_DOWN)
		_check(menu.selection == want, "cursor lands on row %d" % want)
	_input_key(KEY_DOWN)
	_check(menu.selection == 0, "cursor wraps to Tutorial")
	_input_key(KEY_UP)
	_check(menu.selection == 8, "cursor wraps up to the last row")
	_input_key(KEY_ENTER)
	_check(solo.mode == -1 and menu.visible and solo.tutorial == null, "grey row does not launch")
	await _ticks(.2)
	_check(absf(menu._bar_row - 8.0) < 0.05, "strip eases to the focused row")
	# Hold Down on Tutorial: repeats after the delay, not before.
	menu.selection = 0
	menu._bar_row = 0.0
	_input_key(KEY_DOWN)
	await _ticks(solo.REPEAT_DELAY * .5)
	_check(menu.selection == 1, "no repeat before the hold delay")
	await _ticks(solo.REPEAT_DELAY + solo.REPEAT_INTERVAL * 2.5)
	_check(menu.selection >= 3, "hold repeats after the delay (%d)" % menu.selection)
	_input_key(KEY_DOWN, false)
	var held: int = menu.selection
	await _ticks(solo.REPEAT_INTERVAL * 3)
	_check(menu.selection == held, "release stops repeat")
	solo.queue_free()
	await physics_frame


func _challenges() -> void:
	var solo := SOLO.instantiate()
	solo.save_path = "" # Never the player's own progress.
	root.add_child(solo)
	_input_key(KEY_ENTER)
	_check(solo.tutorial != null, "menu launches Tutorial")
	_input_key(KEY_ESCAPE)
	_check(solo.menu.visible and solo.tutorial == null, "tutorial return")
	_input_key(KEY_DOWN)
	_input_key(KEY_ENTER)
	_check(not solo.briefing and solo.menu.visible, "Survival waits for the Tutorial")
	_input_key(KEY_UP)
	solo.menu.awards = {0: 4}
	_input_key(KEY_DOWN)
	_input_key(KEY_ENTER)
	_check(solo.briefing and not solo.active, "objective card first")
	_input_key(KEY_ENTER)
	_check(solo.mode == Game.Mode.SURVIVAL and solo.seconds_left == 600, "Survival selection")
	await _ticks(.25)
	_check(is_equal_approx(solo.seconds_left, 599.75), "clock %.5f" % solo.seconds_left)
	solo.arena.fighters[1].health = 70
	await physics_frame
	_check(solo.score == 30, "damage")
	solo.arena.fighters[1].health = 0
	await _ticks(.1)
	_check(solo.defeats == 1 and solo.score == 250, "single KO")
	await _ticks(1.6)
	_check(solo.arena.fighters[1].health == 100 and solo.score == 250, "enemy replacement")
	solo.arena.player.health = 0
	await physics_frame
	_check(not solo.active and solo.arena.hud.results, "player KO")
	_input_key(KEY_ENTER)
	_check(solo.arena.hud.run_statistics.get("Enemies Defeated") == 1, "statistics page")
	_input_key(KEY_ENTER)
	_input_key(KEY_DOWN)
	_input_key(KEY_ENTER)
	_check(solo.menu.visible and solo.menu.records.get(1) == 250, "result and record")
	solo.start_challenge(Game.Mode.SHARPSHOOTER)
	_check(solo.seconds_left == 180 and solo.targets.discs.size() == 5, "Sharpshooter setup")
	await _ticks(.15)
	var badges = solo.arena.badges
	for expected in [100, 250]:
		solo.targets.discs[0].global_position = solo.arena.player.pelvis.global_position + Vector3(2.4, .24, 0)
		_input_key(KEY_F)
		await _ticks(.5)
		_check(solo.score == expected, "shuriken score %d, got %d" % [expected, solo.score])
		# The count leaves the thrower, not the target.
		var badge = badges.tosses.back()
		_check(badge and badge.count == solo.combo and badge.age < .5
				and badge.origin.distance_to(solo.arena.player.bodies.Torso.global_position) < .5,
				"%dx rises over the thrower" % solo.combo)
	_check(solo.combo == 2 and solo.targets.discs.size() == 3, "one break per throw")
	_input_key(KEY_F)
	await _ticks(.7)
	_check(solo.combo == 0 and solo.score == 250, "miss resets combo")
	var reset = badges.tosses.back()
	_check(reset and reset.count == 0
			and reset.origin.distance_to(solo.arena.player.bodies.Torso.global_position) < .5,
			"the miss tosses a 0x over the thrower")
	await _ticks(1)
	_input_key(KEY_F)
	await _ticks(.7)
	_check(solo._shot == null and badges.tosses.is_empty(), "no 0x without a combo to lose")
	solo._award(4750)
	_check(solo.medal == Game.Medal.BRONZE and solo.arena.hud.medal == 1, "Bronze")
	solo.seconds_left = 1.0
	await _ticks(1)
	_check(solo.seconds_left == 0 and not solo.active and solo.menu.awards.get(2) == 1, "timeout")
	solo._award(50000)
	_check(solo.score == 5000, "score sealed")
	solo.start_challenge(Game.Mode.ACROBATICS)
	_check(solo.seconds_left == 150 and solo.score == 0 and solo.medal == 0, "Acrobatics setup")
	await _ticks(.1)
	var player: Fighter = solo.arena.player
	_input_key(KEY_W)
	await _ticks(.08)
	player.press(&"grab", Vector2(0, 1), true)
	await _ticks(.55)
	_check(player.grip != null and solo.score == 50, "jump into a Jolt grip")
	badges = solo.arena.badges
	_check(_counts(badges) == [1], "1x at the first grip")
	if not player.grip:
		solo.free()
		return
	var caught := player.grip.get_node(player.grip.node_b)
	var decks := get_nodes_in_group(&"one_way_platform")
	decks.erase(caught)
	player.release_action()
	# Swap the support once, then sample the same joint twice.
	var joint := PinJoint3D.new()
	player.add_child(joint)
	joint.node_a = joint.get_path_to(player.bodies.LowerArmL)
	joint.node_b = joint.get_path_to(decks[0])
	player.grip = joint
	player.grounded = false
	solo._acrobatics()
	solo._acrobatics()
	player.release_action()
	_check(solo.combo == 2 and solo.score == 125, "two distinct platforms, no repeat credit")
	_check(_counts(badges) == [1, 2]
			and badges.tosses[1].origin == player.bodies.Torso.global_position,
			"2x leaves the chest of the player")
	_check(not solo.arena.vfx.audio._voices.any(func(voice) -> bool: return voice.token > 0 and voice.event == &"combo_ping"),
			"a pad rings its own bell only")
	player.grounded = true
	solo._acrobatics()
	_check(solo.combo == 0 and solo.score == 125, "landing resets streak")
	_check(_counts(badges) == [1, 2], "no 0x at the landing")
	solo.free()
	await process_frame


func _tutorial() -> void:
	var lesson := LESSON.instantiate()
	root.add_child(lesson)
	var player: Fighter = lesson.player
	_check(lesson.lesson == &"move" and lesson.bao.has_node("MasterBao"), "opening lesson")
	_input_key(KEY_F)
	await _ticks(.1)
	_check(player.action == &"" and lesson.step == 0, "card blocks action")
	_input_key(KEY_ENTER)
	for tick in rate:
		player.set_move(1, true)
		await physics_frame
		if lesson.step > 0:
			break
	_check(lesson.lesson == &"jump", "actual movement")
	_input_key(KEY_ENTER)
	_input_key(KEY_TAB)
	_check(lesson.arena.frozen and lesson.lesson == &"jump", "review")
	_input_key(KEY_ENTER)
	_input_key(KEY_W)
	await _ticks(.12)
	_check(lesson.lesson == &"punch", "jump")
	_input_key(KEY_ENTER)
	await _ticks(1.3)
	var badges = lesson.arena.badges
	_check(badges.tosses.is_empty(), "no badge before the first target")
	var broken := 0
	# Align targets with the live limb/projectile for deterministic contacts.
	# The player must still perform the action and enter its active window.
	for move in [&"punch", &"kick", &"lightning_ball", &"firefly"]:
		if move == &"lightning_ball":
			_check(lesson.lesson == &"staff", "staff lesson")
			_input_key(KEY_ENTER)
			await _ticks(.4)
			lesson.staff.global_position = player.pelvis.global_position + Vector3.RIGHT * 3
			_input_key(KEY_H)
			await _ticks(.35)
			_input_key(KEY_H, false)
			_check(lesson.lesson == &"staff" and not lesson.staff_held, "out-of-range staff")
			await _ticks(.45)
			lesson.staff.global_position = player.pelvis.global_position + Vector3.DOWN * .72
			_input_key(KEY_H)
			await _ticks(.35)
			_check(lesson.staff_held, "staff pickup")
			_input_key(KEY_H, false)
		_check(lesson.lesson == move, "expected %s, got %s" % [move, lesson.lesson])
		if failed:
			lesson.free()
			return
		if lesson.arena.frozen:
			_input_key(KEY_ENTER)
		await _ticks(.6)
		var count: int = lesson.targets.discs.size()
		if move != &"kick": # Punch and kick share seven targets.
			broken = 0
		for i in count:
			if lesson.lesson != move:
				break
			var disc: Node3D = lesson.targets.discs[0]
			disc.global_position = player.pelvis.global_position + Vector3(.6 * player.facing, .18, 0)
			_input_key({&"punch": KEY_F, &"kick": KEY_G, &"lightning_ball": KEY_Q, &"firefly": KEY_E}[move])
			if move == &"lightning_ball":
				_input_key(KEY_Q, false)
			# The count is the targets of the lesson. A kick can break two that hang close together.
			var counts := await _new_badges(.95, badges, player)
			_check(counts.size() > 0 and counts == range(broken + 1, broken + 1 + counts.size()),
					"%s after %d targets: %s" % [move, broken, counts])
			broken += counts.size()
		_check(broken == {&"punch": 1, &"kick": 7, &"lightning_ball": 5, &"firefly": 3}[move],
				"%s counts every target: %d" % [move, broken])
	_check(lesson.lesson == &"slam", "slam lesson")
	if failed:
		lesson.free()
		return
	_input_key(KEY_ENTER)
	await _ticks(1.3)
	for i in 2:
		var offset: Vector3 = lesson.bao.pelvis.global_position + Vector3.LEFT * 1.2 - player.pelvis.global_position
		for body in player.bodies.values():
			body.global_position += offset
			body.linear_velocity = Vector3.ZERO
		await _ticks(.45)
		_input_key(KEY_C)
		# 2x over Master Bao for the second Slam of the lesson.
		var counts := await _new_badges(2.4, badges, lesson.bao)
		_check(lesson.slam_hits == i + 1 and counts == [i + 1], "slam hit %d: %s" % [i, counts])
	_check(lesson.lesson == &"complete" and lesson.arena.hud.medal == 4, "tutorial completion")
	lesson.free()
	await process_frame
