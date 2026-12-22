extends SceneTree
## Script P1 at 120 Hz. P2 runs the normal fighter AI physics loop.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[BOT] FAIL ", label)


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	for level in 4:
		await _duel(level, "pursuit")
		if level >= 2:
			await _duel(level, "shuriken")
			await _duel(level, "pinned")
	await _duel(3, "rescue")
	print("[BOT] failures=", failures)
	quit(int(failures > 0))


func _duel(level: int, task: String) -> void:
	seed(410 + level)
	var room := Node3D.new()
	root.add_child(room)
	var player := RagdollFighter.new()
	var bot := RagdollFighter.new()
	player.setup(0, Color.WHITE, Vector3(-3, 1.3, 0))
	bot.setup(1, Color.BLUE, Vector3(3, 1.3, 0), true, 0)
	room.add_child(player)
	room.add_child(bot)
	var stash: ShurikenWeapon
	if task in ["shuriken", "pinned"]:
		stash = preload("res://scenes/weapons/shuriken.tscn").instantiate()
		stash.position = Vector3(2, 0.3, 0)
		if task == "pinned":
			# Synthetic inaccessible loot directly under the bot's feet.
			stash.freeze = true
			stash.position = Vector3(3, -0.18, 0)
		room.add_child(stash)
	for i in 170:
		await physics_frame
	bot.ai_level = level
	if task == "rescue":
		bot.respawn_at(Vector3(-11.2, 0.5, 0))
	var closest := INF
	var rescued := false
	var dashed := false
	var fired := false
	var picked := false
	var duration: int = {"pursuit": 720, "rescue": 360, "shuriken": 120, "pinned": 720}[task]
	for tick in duration:
		var input := InputIntent.new()
		if task == "pursuit":
			input.move = Vector2.RIGHT if tick < 36 else Vector2.ZERO
			input.punch_pressed = tick % 90 == 70
		player.apply_intent(input, 1.0 / 120)
		await physics_frame
		var pos := bot.get_focus_position()
		closest = minf(closest, pos.distance_to(player.get_focus_position()))
		dashed = dashed or bot.chi_system.is_in_firefly()
		rescued = rescued or (bot.is_grounded() and pos.x > -9 and pos.y > 0)
		if is_instance_valid(stash):
			picked = picked or stash.holder == bot
			fired = fired or stash.ammo < 8
		if not bot.is_alive or not player.is_alive:
			break
	var label := "%s L%d" % [task, level]
	print("[BOT] ", label, " closest=", closest, " P1 HP=", player.health, " P2=", bot.get_focus_position())
	match task:
		"rescue":
			print("[BOT] dash=", dashed, " landed=", rescued)
			_check(dashed and rescued and bot.is_alive, label)
		"shuriken":
			print("[BOT] picked=", picked, " fired=", fired)
			_check(picked and fired and closest > 1.65 and player.health < 100, label)
		"pinned":
			_check(not picked and not fired and player.health < 100, label)
		"pursuit":
			if level == 0:
				_check(absf(bot.get_focus_position().x - 3) < 0.15 and player.health == 100, label)
			else:
				_check(closest < 1.25 and player.health < 100, label)
	room.queue_free()
	await physics_frame
