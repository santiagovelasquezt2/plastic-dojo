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
	await _duel(2, "lip")
	await _duel(1, "stall")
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
	if task == "stall":
		await _stall(bot, player)
		room.queue_free()
		await physics_frame
		return
	if task == "rescue":
		bot.respawn_at(Vector3(-11.2, 0.5, 0))
	if task == "lip":
		# Hold the seed 403 wedged position constant for half a second.
		bot.respawn_at(Vector3(-10.38, -0.28, 0) - bot._rest_offsets.torso)
		for i in 50:
			var output := bot.bot_controller.compute_intent(bot, 1.0 / 120)
			if i == 49:
				_check(output.move.x < 0, "pull free of the cliff")
	var closest := INF
	var rescued := false
	var dashed := false
	var fired := false
	var picked := false
	var duration: int = {"pursuit": 720, "rescue": 360, "shuriken": 120, "pinned": 720, "lip": 600}[task]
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
		"lip":
			_check(rescued and dashed, label)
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


func _stall(bot: RagdollFighter, player: RagdollFighter) -> void:
	# Keep the two torsos 0.9 m apart, as in the seed 401 weapon deadlock.
	# Suppress normal attacks, then let any escape inputs drive real physics.
	player.respawn_at(Vector3(2.1, 1.3, 0))
	var brain := bot.bot_controller
	var start := bot.get_focus_position()
	var jumped := -1
	for tick in 430:
		var intent := brain.compute_intent(bot, 1.0 / 120)
		if jumped < 0 and intent.jump_pressed:
			jumped = tick
			_check(intent.move.x > 0, "back off from nearby opponent")
		bot.apply_intent(intent if jumped >= 0 else null, 1.0 / 120)
		await physics_frame
	var dx := bot.get_focus_position().x - start.x
	print("[BOT] stall jump=", jumped, " dx=", dx)
	_check(jumped in range(350, 380) and dx > 0.5, "reposition after three seconds")
	for state in ["dummy", "stunned", "grabbed", "ally"]:
		brain._reset_substates()
		bot.ai_level = 0 if state == "dummy" else 2
		bot.state = RagdollFighter.FighterState.STUNNED if state == "stunned" else RagdollFighter.FighterState.IDLE
		bot._grabbed_by = player if state == "grabbed" else null
		bot.team_id = 1
		player.team_id = 1 if state == "ally" else 0
		for tick in 390:
			var intent := brain.compute_intent(bot, 1.0 / 120)
			if intent.jump_pressed or (state != "ally" and intent.move != Vector2.ZERO):
				_check(false, "no forced movement during " + state)
				break
		_check(brain._target_node == null, "no enemy during " + state)
