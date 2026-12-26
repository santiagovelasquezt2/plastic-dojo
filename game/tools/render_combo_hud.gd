extends SceneTree
## Renders small PNG frames (no .avi) for Combo HUD + Hit Feedback side-by-sides:
##   --mode=badges    -> 1x..5x + lifetime strip over Glade/dark backing
##   --mode=vfx       -> mid-combo punch/kick + pot_hit at f=0,2,4,6,8,10
##   --mode=combo     -> live Glade 2P combo string (640x360 keyframes)
##   --mode=recovery  -> live Glade gold-pot hit + knockdown (640x360 keyframes)
##   --mode=pot_pair    -> live SoloHud ceramic pot throw + 2x badge (640x360 keyframes)
##   --mode=pot_shatter -> gold_pot + clay_pot shatter p00,p01,p03,p06,p09,p12 (640x360)

const Hud := preload("res://scripts/ui/combat_hud.gd")
const SoloHud := preload("res://scripts/challenges/solo_hud.gd")
const FX := preload("res://scripts/vfx/combat_vfx.gd")
const Match := preload("res://scripts/matches/glade_match.gd")
const HUD_SCENE := preload("res://scenes/ui/combat_hud.tscn")
const VFX_SCENE := preload("res://scenes/vfx/combat_vfx.tscn")
const MATCH_SCENE := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	var prefix := "--" + name + "="
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return fallback


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	if err != OK:
		printerr("[RENDER] save failed: ", path, " ", err)
		quit(1)
	print("[RENDER] saved ", path, " ", img.get_size())


func _run() -> void:
	var mode := _arg("mode", "badges")
	var out_dir := _arg("out", ProjectSettings.globalize_path("res://../compare/combo_hud").simplify_path())
	match mode:
		"badges":
			await _render_badges(out_dir)
		"vfx":
			await _render_vfx(out_dir)
		"combo":
			await _render_live_combo(out_dir)
		"recovery":
			await _render_live_recovery(out_dir)
		"pot_pair":
			await _render_live_pot_pair(out_dir)
		"pot_shatter":
			await _render_pot_shatter(out_dir, "gold_pot")
			await _render_pot_shatter(out_dir, "clay_pot")
		_:
			printerr("Unknown mode: ", mode)
			quit(1)
			return
	quit()


class BadgeCanvas extends Hud:
	func _draw() -> void:
		# Left half: dark tree bark (#1f1912), right half: bright Glade sky (#f7e69b)
		draw_rect(Rect2(0, 0, 640, 720), Color("1f1912"))
		draw_rect(Rect2(640, 0, 640, 720), Color("f7e69b"))
		var row1 := [1, 2, 3, 4, 5]
		for i in row1.size():
			draw_combo_badge(Vector2(120.0 + i * 240.0, 145), row1[i], 0.22)
		var row2 := [6, 7, 8, 9, 10, 11]
		for i in row2.size():
			draw_combo_badge(Vector2(105.0 + i * 212.0, 320), row2[i], 0.22)
		var ages := [0.02, 0.14, 0.30, 0.50, 0.64]
		for i in ages.size():
			draw_combo_badge(Vector2(120.0 + i * 240.0, 495), 6, ages[i])
		# Coexisting 1x + 2x (5bfIZyc1oE0) and Yeah! + Woah! (XWpCd-M4ljI)
		draw_combo_badge(Vector2(200, 620), 1, 0.20)
		draw_combo_badge(Vector2(300, 655), 2, 0.08)
		draw_combo_badge(Vector2(820, 620), 10, 0.22)
		draw_combo_badge(Vector2(980, 650), 11, 0.08)


func _render_badges(out_dir: String) -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var pads_node := root.get_node_or_null("Pads")
	if pads_node:
		pads_node.overscan = 0
	var canvas := BadgeCanvas.new()
	canvas.show_start = false
	canvas.size = Vector2(1280, 720)
	root.add_child(canvas)
	await process_frame
	for i in 4:
		canvas.queue_redraw()
		await RenderingServer.frame_post_draw
	_save(out_dir.path_join("badges_plate.png"))


func _render_vfx(out_dir: String) -> void:
	root.size = Vector2i(960, 540)
	var bg := Node3D.new()
	root.add_child(bg)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1f1912")
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.2
	env.environment = e
	bg.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.position = Vector3(0, 0, 10.5)
	bg.add_child(cam)
	cam.make_current()

	var vfx: FX = VFX_SCENE.instantiate()
	bg.add_child(vfx)
	vfx.set_physics_process(false)
	var cues := [&"punch", &"kick", &"pot_hit"]
	var ages := [0, 2, 4, 6, 8, 10]
	for r in cues.size():
		for c in ages.size():
			var cue: StringName = cues[r]
			var target_f: int = ages[c]
			var pos := Vector3((c - 2.5) * 1.9, (1.0 - r) * 1.85, 0.0)
			vfx.trigger(cue, pos)
			var eff: FX.Effect = vfx._bursts.back()
			eff.frame = float(target_f)
	# Freeze render loop and redraw at exact target frames so physics ticks do not age bursts.
	await process_frame
	RenderingServer.render_loop_enabled = false
	vfx.advance(0.0)
	_snap(out_dir.path_join("vfx_plate.png"))
	RenderingServer.render_loop_enabled = true


func _snap(path: String) -> void:
	RenderingServer.force_draw(true)
	_save(path)


func _render_live_combo(out_dir: String) -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 60
	var arena: Match = MATCH_SCENE.instantiate()
	arena.player_count = 2
	arena.bot_seats = []
	arena.get_node("Glade/SpawnP1").position = Vector3(-2.3, .08, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(-1.45, .03, 0)
	arena.get_node("Glade/Camera3D").position = Vector3(-1.84, .82, 3.9)
	root.add_child(arena)
	arena.pads.overscan = 0
	current_scene = arena
	await physics_frame
	RenderingServer.render_loop_enabled = false
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	var out_sub := out_dir.path_join("frames_combo")
	DirAccess.make_dir_recursive_absolute(out_sub)
	var hit_ticks := []
	p2.damaged_by.connect(func(_s, _a):
		hit_ticks.append(Engine.get_physics_frames())
		print("[COMBO] hit #", hit_ticks.size(), " at pf=", hit_ticks.back(), " hp=", p2.health))
	var start_pf := Engine.get_physics_frames()
	var saved := {}
	for f in range(180):
		var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
		var toward := signf(gap) if absf(gap) > .65 else 0.0
		p1.set_move(toward if f >= 12 and f < 165 else 0.0, true)
		if f in [30, 49, 88, 102, 121, 141]:
			p1.press(&"kick" if f in [88, 141] else &"punch", Vector2.RIGHT)
		await physics_frame
		arena.hud.advance_combo_badges(1.0 / 60.0)
		var pf := Engine.get_physics_frames()
		for ht in hit_ticks:
			var df: int = pf - int(ht)
			if df in [1, 4, 8, 16] and not saved.has(pf):
				saved[pf] = true
				arena.hud.queue_redraw()
				_snap(out_sub.path_join("f_%03d_h%d_d%02d.png" % [f, hit_ticks.size(), df]))
	RenderingServer.render_loop_enabled = true


func _render_live_recovery(out_dir: String) -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 60
	var arena: Match = MATCH_SCENE.instantiate()
	arena.player_count = 2
	arena.bot_seats = []
	arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	root.add_child(arena)
	arena.pads.overscan = 0
	current_scene = arena
	await physics_frame
	RenderingServer.render_loop_enabled = false
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	var equip := func() -> void:
		var item: WeaponProp = load("res://scenes/props/gold_pot.tscn").instantiate()
		arena.add_child(item)
		item.pickup(p1)
	equip.call()
	var out_sub := out_dir.path_join("frames_recovery")
	DirAccess.make_dir_recursive_absolute(out_sub)
	var hits := []
	p2.damaged_by.connect(func(_s, _a):
		hits.append(Engine.get_physics_frames())
		print("[REC] hit #", hits.size(), " at pf=", hits.back(), " hp=", p2.health))
	var saved := {}
	for f in range(210):
		var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
		p1.set_move(1.0 if f > 80 and gap > 2.7 else 0.0)
		p2.set_move(-1.0 if f > 90 and gap > 2.9 else 0.0)
		if f == 86:
			equip.call()
		if f in [44, 108]:
			p1.press(&"throw", Vector2(1, -.1))
		await physics_frame
		arena.hud.advance_combo_badges(1.0 / 60.0)
		var pf := Engine.get_physics_frames()
		for ht in hits:
			var df: int = pf - int(ht)
			if df in [0, 2, 5, 10, 18, 28] and not saved.has(pf):
				saved[pf] = true
				arena.hud.queue_redraw()
				_snap(out_sub.path_join("f_%03d_h%d_d%02d.png" % [f, hits.size(), df]))
	RenderingServer.render_loop_enabled = true


func _render_live_pot_pair(out_dir: String) -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 60
	var arena: Match = MATCH_SCENE.instantiate()
	arena.player_count = 2
	arena.bot_seats = []
	arena.outfits = arena.outfits.duplicate()
	arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
	var overlay := arena.get_node("Overlay/CombatHUD")
	overlay.set_script(SoloHud)
	overlay.show_start = false
	overlay.tutorial = true
	overlay.combo_marker = 2
	root.add_child(arena)
	arena.pads.overscan = 0
	current_scene = arena
	await physics_frame
	RenderingServer.render_loop_enabled = false
	arena.hud.player_count = 1
	arena.hud.countdown = false
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	var pot: WeaponProp = load("res://scenes/props/clay_pot.tscn").instantiate()
	arena.add_child(pot)
	pot.position = p1.pelvis.global_position + Vector3(0.4, 0.36, 0)
	pot.tumble_on_hit = true
	pot.throw_speed = 15.1
	pot.pickup(p1)
	var out_sub := out_dir.path_join("frames_pot_pair")
	DirAccess.make_dir_recursive_absolute(out_sub)
	var hit_f := -1
	p2.damaged_by.connect(func(_s, _a):
		if hit_f < 0:
			hit_f = Engine.get_physics_frames()
			arena.hud.combo = 2
			arena.hud.combo_age = 0.0
			print("[POT_PAIR] hit at pf=", hit_f))
	for f in range(90):
		if f == 20:
			p1.press(&"throw", Vector2(1, -0.05))
		await physics_frame
		if hit_f >= 0:
			var df := Engine.get_physics_frames() - hit_f
			if df in [0, 2, 5, 10, 16, 24]:
				arena.hud.queue_redraw()
				_snap(out_sub.path_join("df_%02d.png" % df))
	RenderingServer.render_loop_enabled = true


func _render_pot_shatter(out_dir: String, pot_kind: String) -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 60
	physics_interpolation = false
	var arena: Match = MATCH_SCENE.instantiate()
	arena.player_count = 2
	arena.bot_seats = []
	arena.get_node("Glade/SpawnP1").position = Vector3(-1.35, .04, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(.55, .06, 0)
	root.add_child(arena)
	arena.pads.overscan = 0
	current_scene = arena
	await physics_frame
	RenderingServer.render_loop_enabled = false
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	var pot: WeaponProp = load("res://scenes/props/%s.tscn" % pot_kind).instantiate()
	arena.add_child(pot)
	pot.pickup(p1)
	var out_sub := out_dir.path_join("frames_" + pot_kind)
	DirAccess.make_dir_recursive_absolute(out_sub)
	var hit_pf := [-1]
	var on_hit := func(_s, _a) -> void:
		if hit_pf[0] < 0:
			hit_pf[0] = Engine.get_physics_frames()
			print("[SHATTER %s] hit at pf=%d" % [pot_kind, hit_pf[0]])
	p2.damaged_by.connect(on_hit)
	var pre_imgs := []
	var prev_pot_pos := Vector3.ZERO
	for f in range(110):
		if f == 24:
			p1.press(&"throw", Vector2(1, -.06))
		await physics_frame
		arena.hud.advance_combo_badges(1.0 / 60.0)
		var pf := Engine.get_physics_frames()
		if hit_pf[0] < 0:
			if is_instance_valid(pot):
				prev_pot_pos = pot.global_position
				if prev_pot_pos.x >= p2.pelvis.global_position.x - 0.85:
					_snap_silent(pre_imgs)
					pre_imgs.back().save_png(out_sub.path_join("p00.png"))
		else:
			var df: int = pf - hit_pf[0]
			if df == 0:
				_snap(out_sub.path_join("p00.png"))
			if df in [1, 3, 6, 9, 12]:
				arena.hud.queue_redraw()
				print("[SHATTER %s] p%02d p2=%s" % [pot_kind, df, p2.pelvis.global_position.snapped(Vector3(.01, .01, .01))])
				_snap(out_sub.path_join("p%02d.png" % df))
			if df > 12:
				break
	if hit_pf[0] < 0:
		printerr("[SHATTER %s] no hit detected!" % pot_kind)
	RenderingServer.render_loop_enabled = true
	arena.free()
	await physics_frame


func _snap_silent(pre_imgs: Array) -> void:
	RenderingServer.force_draw(true)
	pre_imgs.append(root.get_texture().get_image())
	if pre_imgs.size() > 2:
		pre_imgs.pop_front()
