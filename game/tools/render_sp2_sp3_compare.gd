extends SceneTree
## Renders key frames for SP-2 (prototype bot defence vs punch spam) and
## SP-3 (spawn protection window on respawn) into the output directory passed
## after --. Intended to be wrapped with with_render_slot.sh.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const HIDEOUT := preload("res://scenes/stages/ninja_hideout.tscn")
const WINDMILL := preload("res://scenes/stages/windmill.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 120
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[-1]):
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	var out: String = args[-1]
	await _capture_sp2_defence(out)
	await _capture_sp3_respawn(out)
	quit()


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.get_width() > 640:
		img.resize(640, roundi(640.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
	print("[RENDER] saved ", path)


func _capture_sp2_defence(out: String) -> void:
	# Stage Ninja Hideout to match reference Survival S 27975-28030 framing.
	var arena := MATCH.instantiate()
	arena.bot_seed = 7
	arena.bot_seats.assign([1])
	arena.bot_difficulty.assign([0, BotProfiles.Tier.HARD])
	arena.roster_locked = true
	arena.select_stage(HIDEOUT)
	root.add_child(arena)
	await physics_frame
	await physics_frame
	var masher: Fighter = arena.fighters[0]
	var bot: Fighter = arena.fighters[1]
	var guard_frames := []
	var cues := []
	bot.combat_cue.connect(func(cue: StringName, _pos: Vector3) -> void:
		if cue in [&"block", &"parry"]:
			cues.append([Engine.get_physics_frames(), cue]))
	var start_tick := Engine.get_physics_frames()
	var saved := {}
	var last_guard_state := false
	var first_guard_tick := -1
	var first_block_tick := -1
	var drop_tick := -1
	for tick in 600:
		var dx := bot.pelvis.global_position.x - masher.pelvis.global_position.x
		masher.set_move(signf(dx) if absf(dx) > 0.90 else 0.0, false)
		masher.set_aim(Vector2(signf(dx), 0))
		if absf(dx) < 1.25 and masher.action == &"" and tick % 12 == 0:
			masher.press(&"heavy_punch", Vector2(signf(dx), 0), false)
		await physics_frame
		# Capture key beats: initial windup, guard raise, guard block/hold, guard drop, follow-up.
		if not saved.has("windup") and masher.action == &"heavy_punch" and absf(dx) < 1.5:
			saved["windup"] = tick
			await _save(out.path_join("sp2_0_windup.png"))
		if bot.action == &"guard" and not last_guard_state and first_guard_tick < 0:
			first_guard_tick = tick
			saved["guard_on"] = tick
			await _save(out.path_join("sp2_1_guard_on.png"))
		if not cues.is_empty() and first_block_tick < 0:
			first_block_tick = tick
			saved["block"] = tick
			await _save(out.path_join("sp2_2_block.png"))
		if bot.action == &"guard" and first_guard_tick >= 0 and tick >= first_guard_tick + 12 and not saved.has("hold"):
			saved["hold"] = tick
			await _save(out.path_join("sp2_3_hold.png"))
		if last_guard_state and bot.action != &"guard" and first_guard_tick >= 0 and drop_tick < 0:
			drop_tick = tick
			saved["drop"] = tick
			await _save(out.path_join("sp2_4_drop.png"))
		last_guard_state = bot.action == &"guard"
		if saved.size() == 5:
			break
	# Fallback captures so all 5 tiles always exist cleanly.
	for pair in [["windup", "sp2_0_windup.png"], ["guard_on", "sp2_1_guard_on.png"],
			["block", "sp2_2_block.png"], ["hold", "sp2_3_hold.png"], ["drop", "sp2_4_drop.png"]]:
		if not saved.has(pair[0]):
			await _save(out.path_join(pair[1]))
	print("[RENDER] SP-2 saved=%s cues=%s start=%d" % [saved, cues, start_tick])
	arena.free()
	await process_frame


func _capture_sp3_respawn(out: String) -> void:
	# Stage Windmill to match reference Deathmatch M 14369-14508.
	var arena := MATCH.instantiate()
	arena.bot_seed = 7
	arena.bot_seats.assign([])
	arena.roster_locked = true
	arena.select_stage(WINDMILL)
	root.add_child(arena)
	await physics_frame
	await physics_frame
	# KO P2 to trigger real Deathmatch respawn.
	arena.fighters[1].health = 0
	var captured := {}
	var respawn_tick := -1
	for tick in 720:
		await physics_frame
		if not captured.has("ko") and arena._reset_delay > 0 and tick >= 8:
			captured["ko"] = tick
			await _save(out.path_join("sp3_0_ko.png"))
		if arena.fighters[1].spawn_shield > 0.0 and respawn_tick < 0:
			respawn_tick = tick
			captured["respawn_halo"] = tick
			await _save(out.path_join("sp3_1_respawn_halo.png"))
		if respawn_tick >= 0:
			var a: Fighter = arena.fighters[0]
			var b: Fighter = arena.fighters[1]
			var dt_ticks := tick - respawn_tick
			if dt_ticks >= 14 and not captured.has("shield_block"):
				var before := b.health
				var landed := b.receive_hit(a, 20, Vector3.RIGHT * 4.0, true, false, Fighter.HitTier.LIGHT)
				print("[RENDER] SP-3 hit during shield: landed=%s hp=%d->%d shield=%.2f" %
					[landed, before, b.health, b.spawn_shield])
				captured["shield_block"] = tick
				await _save(out.path_join("sp3_2_shield_block.png"))
			if dt_ticks >= 90 and not captured.has("mid_shield"):
				captured["mid_shield"] = tick
				await _save(out.path_join("sp3_3_mid_shield.png"))
			if b.spawn_shield == 0.0 and not captured.has("post_shield_hit"):
				var before := b.health
				var landed := b.receive_hit(a, 25, Vector3.RIGHT * 4.0, true, false, Fighter.HitTier.LIGHT)
				print("[RENDER] SP-3 hit after shield: landed=%s hp=%d->%d shield=%.2f" %
					[landed, before, b.health, b.spawn_shield])
				captured["post_shield_hit"] = tick
				await _save(out.path_join("sp3_4_post_shield_hit.png"))
				break
	print("[RENDER] SP-3 saved=%s" % [captured])
	arena.free()
	await process_frame
