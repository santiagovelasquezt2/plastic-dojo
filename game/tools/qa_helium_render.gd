extends SceneTree
## Live Godot 1280x720 screenshot captures for the Top 10 QA Helium findings.
## Must be run under a real renderer (e.g. xvfb-run -a ./play.sh --rendering-driver opengl3)
## wrapped in /workspace/plastic-dojo-rebuild/with_render_slot.sh.
##
## Usage:
##   xvfb-run -a ./play.sh --rendering-driver opengl3 --fixed-fps 120 \
##     --script res://tools/qa_helium_render.gd -- --out=/tmp/qa_helium_ours

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const SOLO_SCENE := preload("res://scenes/challenges/solo_challenges.tscn")
const SoloGame := preload("res://scripts/challenges/solo_challenges.gd")
const MATCH_SCENE := preload("res://scenes/matches/glade_match.tscn")
const GLADE_SCENE := preload("res://scenes/stages/glade.tscn")

var out_dir := "/tmp/qa_helium_ours"
var dry_run := false
var skip_existing := false


func _initialize() -> void:
	_run.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg == "--dry-run":
			dry_run = true
		elif arg == "--skip-existing":
			skip_existing = true


func _should_skip(filename: String) -> bool:
	return skip_existing and FileAccess.file_exists(out_dir.path_join(filename))


func _wait_draw(frames := 4) -> void:
	if dry_run:
		return
	for _i in frames:
		await RenderingServer.frame_post_draw


func _snap(filename: String) -> void:
	if dry_run:
		print("[QA_HELIUM_RENDER] DRY-RUN OK ", filename)
		return
	await _wait_draw(4)
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(filename)
	var err := img.save_png(path)
	if err != OK:
		printerr("[QA_HELIUM_RENDER] FAILED saving ", path, " err=", err)
	else:
		print("[QA_HELIUM_RENDER] Saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _place_fighter(f: ActiveRagdollFighter, target_x: float, target_y := 0.0) -> void:
	var delta := Vector3(target_x, target_y, 0.0) - Vector3(f.pelvis.global_position.x, 0.0, 0.0)
	if target_y > 0.0:
		delta.y = target_y - f.pelvis.global_position.y
	for part: RigidBody3D in f.bodies.values():
		part.global_position += delta
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO
	f.reset_physics_interpolation()


func _setup_glade_duel(p1_x := -0.50, p2_x := 0.45) -> Node:
	var arena := MATCH_SCENE.instantiate()
	arena.bot_enabled = false
	arena.set_physics_process(false)
	root.add_child(arena)
	for _i in 6:
		await physics_frame
	if is_instance_valid(arena.hud):
		arena.hud.countdown = false
	if arena.fighters.size() >= 2:
		_place_fighter(arena.fighters[0], p1_x)
		_place_fighter(arena.fighters[1], p2_x)
		arena.fighters[0].facing = 1
		arena.fighters[1].facing = -1
	await physics_frame
	return arena


func _clean() -> void:
	for ch in root.get_children():
		if ch.name in ["Pads", "Voices"]:
			continue
		ch.free()
	await physics_frame
	await process_frame


func _run() -> void:
	_parse_args()
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(1280, 720)
	if DisplayServer.get_name() == "headless" and not dry_run:
		printerr("[QA_HELIUM_RENDER] Headless has no renderer! Use xvfb-run -a ... --rendering-driver opengl3")
		quit(1)
		return
	Engine.physics_ticks_per_second = 120

	# 01: UI-1 — Challenges menu invisible selector highlight (start.png OOB rect).
	if not _should_skip("01_ui1_challenges.png"):
		var solo := SOLO_SCENE.instantiate()
		root.add_child(solo)
		solo.menu.selection = 0
		solo.menu.queue_redraw()
		await _snap("01_ui1_challenges.png")
		await _clean()

	# 02: BUG-SURV — Survival Challenge enemy bot freezes/crashes (glade_match.gd:523).
	if not _should_skip("02_bug_survival_bot.png"):
		var surv := SOLO_SCENE.instantiate()
		root.add_child(surv)
		surv.start_challenge(SoloGame.Mode.SURVIVAL)
		for _t in 140:
			await physics_frame
		await _snap("02_bug_survival_bot.png")
		await _clean()

	# 03: CB-1 — Combo string non-branching (P-P-P / K-K-P opener-only STRING_A/B).
	var a3 := await _setup_glade_duel(-0.50, 0.45)
	var p1: ActiveRagdollFighter = a3.fighters[0]
	for t in 108:
		if t == 0:
			p1.press(&"punch", Vector2.RIGHT)
		elif t == 32:
			p1.press(&"punch", Vector2.RIGHT)
		elif t == 72:
			p1.press(&"kick", Vector2.RIGHT)
		await physics_frame
	await _snap("03_cb1_combo_branch.png")
	await _clean()

	# 04: CB-3 — Buffer discipline (punch mash every 3 F60 chains 3 hits).
	var a4 := await _setup_glade_duel()
	var p4a: ActiveRagdollFighter = a4.fighters[0]
	for t in 106:
		if t % 6 == 0:
			p4a.press(&"punch", Vector2.RIGHT)
		await physics_frame
	await _snap("04_cb3_mash_chain.png")
	await _clean()

	# 05: GR-1 — Dual-anchor carry stretch & missing solver joint (PD pull).
	var a5 := await _setup_glade_duel(-0.40, 0.43)
	var p5a: ActiveRagdollFighter = a5.fighters[0]
	p5a.press(&"grab", Vector2.RIGHT, false)
	for _t in 76:
		await physics_frame
	await _snap("05_gr1_grab_stretch.png")
	await _clean()

	# 06: SP-2 — Button spam vs Master Bao bot (live defense failure).
	var a6 := MATCH_SCENE.instantiate()
	a6.bot_enabled = true
	a6.bot_difficulty[1] = 4
	root.add_child(a6)
	for _i in 6:
		await physics_frame
	if is_instance_valid(a6.hud):
		a6.hud.countdown = false
	if a6.fighters.size() >= 2:
		_place_fighter(a6.fighters[0], -0.45)
		_place_fighter(a6.fighters[1], 0.45)
		a6.fighters[0].facing = 1
		a6.fighters[1].facing = -1
	for t in 180:
		if t % 6 == 0 and a6.fighters.size() >= 2:
			var dx: float = a6.fighters[1].pelvis.global_position.x - a6.fighters[0].pelvis.global_position.x
			a6.fighters[0].set_move(signf(dx) if absf(dx) > 0.9 else 0.0, true)
			a6.fighters[0].press(&"punch", Vector2(signf(dx), 0.0))
		await physics_frame
	await _snap("06_sp2_spam_vs_tang.png")
	await _clean()

	# 07: FT-1 — One-way deck tunneling on Glade LowerDeck @ 20 m/s drop.
	var a7 := await _setup_glade_duel(-2.49, 1.80)
	var p7a: ActiveRagdollFighter = a7.fighters[0]
	# Drop straight onto LowerDeck center (-1.465 * 1.7 = -2.49m, y=1.52*1.7=2.58m).
	_place_fighter(p7a, -2.49, 4.05)
	await physics_frame
	p7a._launch(Vector3(0.0, -20.0, 0.0))
	for _t in 28:
		await physics_frame
	await _snap("07_ft1_deck_tunnel.png")
	await _clean()

	# 08: ST-1 — Glade left platform shader stretch (render low eye vs high eye side-by-side).
	var g_low := GLADE_SCENE.instantiate()
	root.add_child(g_low)
	var cam_l := g_low.get_node("Camera3D") as Camera3D
	cam_l.current = true
	cam_l.position = Vector3(-1.45, 0.45, 4.2)
	cam_l.look_at(Vector3(-1.45, 1.55, 0.0), Vector3.UP)
	cam_l.reset_physics_interpolation()
	await _snap("08a_st1_glade_low.png")
	cam_l.position = Vector3(-1.45, 1.95, 4.2)
	cam_l.look_at(Vector3(-1.45, 1.55, 0.0), Vector3.UP)
	cam_l.reset_physics_interpolation()
	await _snap("08b_st1_glade_high.png")
	await _clean()

	# 09: SP-1 — Guard pressed during heavy hitstun is discarded (no shield up).
	var a9 := await _setup_glade_duel()
	var p9a: ActiveRagdollFighter = a9.fighters[0]
	var p9b: ActiveRagdollFighter = a9.fighters[1]
	p9b.receive_hit(p9a, 10, Vector3(3.2, 1.2, 0.0), true, false, Fighter.HitTier.HEAVY_STAGGER)
	p9b.press(&"guard", Vector2.LEFT, true)
	for _t in 42:
		await physics_frame
	await _snap("09_sp1_guard_dropped.png")
	await _clean()

	# 10: GR-5 — Early grab escape with zero initial lockout (0.20s vs proto 0.33s).
	var a10 := await _setup_glade_duel(-0.40, 0.43)
	var p10a: ActiveRagdollFighter = a10.fighters[0]
	var p10b: ActiveRagdollFighter = a10.fighters[1]
	p10a.press(&"grab", Vector2.RIGHT, false)
	for t in 80:
		if is_instance_valid(p10a.carrying) and t % 6 == 0:
			p10b.press(&"punch")
		await physics_frame
		if t >= 34 and not is_instance_valid(p10a.carrying):
			break
	await _snap("10_gr5_early_escape.png")
	await _clean()

	print("[QA_HELIUM_RENDER] ALL DONE -> ", out_dir)
	quit(0)
