extends SceneTree

const Hud := preload("res://scripts/ui/combat_hud.gd")
const SoloHud := preload("res://scripts/challenges/solo_hud.gd")
const FX := preload("res://scripts/vfx/combat_vfx.gd")
const Match := preload("res://scripts/matches/glade_match.gd")
const HUD_SCENE := preload("res://scenes/ui/combat_hud.tscn")
const VFX_SCENE := preload("res://scenes/vfx/combat_vfx.tscn")
const MATCH_SCENE := preload("res://scenes/matches/glade_match.tscn")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, msg: String, extra: Variant = null) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("[COMBO_HUD] FAIL %d Hz %s%s" % [
			Engine.physics_ticks_per_second, msg, "" if extra == null else " (%s)" % str(extra)
		])


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		await _test_multi_badges()
		await _test_badge_colors_and_bounds()
		await _test_solo_hud_compat()
		await _test_match_combo_trigger(hz)
		_test_vfx_sparks_and_pot_orb(hz)
		await _test_hit_anchor_heights(hz)
		if _failures > 0:
			break
		print("[COMBO_HUD] %d Hz passed (%d checks so far)" % [hz, _checks])
	if _failures == 0:
		print("[COMBO_HUD] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)


func _test_multi_badges() -> void:
	var hud: Hud = HUD_SCENE.instantiate()
	hud.show_start = false
	root.add_child(hud)
	await process_frame
	hud.spawn_combo_badge(1, Vector2(640, 360), 20.0)
	hud.advance_combo_badges(0.18)
	hud.spawn_combo_badge(2, Vector2(680, 390), 25.0)
	_expect(hud._combo_badges.size() == 2, "coexisting 1x and 2x badges")
	var off1 := hud.combo_badge_offset(0.0)
	var off2 := hud.combo_badge_offset(0.25)
	var off3 := hud.combo_badge_offset(0.55)
	_expect(off1 == Vector2.ZERO and off2.y < off1.y and off3.y < off2.y,
			"badge rises monotonically", [off1, off2, off3])
	_expect((off3.y - off2.y) / 0.30 > (off2.y - off1.y) / 0.25,
			"rise decelerates smoothly")
	_expect(hud.combo_badge_scale(0.0) < hud.combo_badge_scale(0.06), "initial pop-in")
	_expect(hud.combo_badge_scale(0.55) > hud.combo_badge_scale(0.14), "gentle reference swell")
	_expect(hud.combo_badge_alpha(0.0) == 1.0 and hud.combo_badge_alpha(0.20) > 0.99 and hud.combo_badge_alpha(0.72) == 0.0,
			"opaque frame-0 pop then hold and fade-out")
	# Advance past 1x expiry (0.72s total) while 2x is still alive (0.56s).
	hud.advance_combo_badges(0.56)
	_expect(hud._combo_badges.size() == 1 and int(hud._combo_badges[0]["count"]) == 2,
			"1x expires independently of 2x", hud._combo_badges)
	hud.advance_combo_badges(0.20)
	_expect(hud._combo_badges.is_empty(), "2x expires cleanly at COMBO_LIFETIME")
	for k in 20:
		hud.spawn_combo_badge(k + 1, Vector2(640, 360))
	_expect(hud._combo_badges.size() == Hud.COMBO_MAX_BADGES, "badge cap enforced")
	hud.clear_combo_badges()
	_expect(hud._combo_badges.is_empty(), "clear_combo_badges empties array")
	hud.spawn_combo_badge(4, Vector2(640, 360))
	hud.show_result(1)
	_expect(hud._combo_badges.is_empty(), "show_result clears stray combo badges")
	# Reference shows 1x-9x numeric (6x/7x in rACwTMDssIE, 1x-9x in XWpCd-M4ljI), then Yeah! (10) / Woah! (11+).
	_expect(Hud.combo_badge_label(6) == "6x" and Hud.combo_badge_label(7) == "7x" and Hud.combo_badge_label(9) == "9x",
			"reference numeric badges continue through 9x")
	_expect(Hud.combo_badge_label(10) == "Yeah!" and Hud.combo_badge_label(11) == "Woah!" and Hud.combo_badge_label(14) == "Woah!",
			"reference switches from 9x to Yeah!/Woah! at 10+")
	# Colors match measured reference 1280x720 palette.
	_expect(Hud.COMBO_FILL.r > 0.95 and Hud.COMBO_FILL.g > 0.80 and Hud.COMBO_FILL.b < 0.55,
			"reference warm yellow face", Hud.COMBO_FILL)
	_expect(Hud.COMBO_OUTLINE.r > 0.70 and Hud.COMBO_OUTLINE.b > 0.70 and Hud.COMBO_OUTLINE.g < 0.45,
			"reference magenta neon outline", Hud.COMBO_OUTLINE)
	hud.free()


func _test_badge_colors_and_bounds() -> void:
	# Verify draw calls emit yellow glyph + magenta outline pixels in headless mode too
	# (dummy renderer won't rasterize, so verify geometry/metrics via FontVariation).
	var hud: Hud = HUD_SCENE.instantiate()
	hud.show_start = false
	root.add_child(hud)
	await process_frame
	hud.spawn_combo_badge(3, Vector2(920, 340), 0.0)
	hud.advance_combo_badges(0.20)
	var num_sz := hud._combo_font.get_string_size("3", HORIZONTAL_ALIGNMENT_LEFT, -1, Hud.COMBO_FONT_SIZE)
	var x_sz := hud._combo_font.get_string_size("x", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(Hud.COMBO_FONT_SIZE * 0.84))
	var gap := maxf(4.0, Hud.COMBO_FONT_SIZE * 0.14)
	var est_w := num_sz.x + gap + x_sz.x + 13.0
	var est_h := Hud.COMBO_FONT_SIZE + 13.0
	_expect(hud._combo_font.variation_transform.x.x >= 1.05,
			"combo badge glyphs are wide rather than condensed", hud._combo_font.variation_transform.x.x)
	_expect(est_w >= 56.0 and est_w <= 102.0, "reference 3x badge width envelope", est_w)
	_expect(est_h >= 46.0 and est_h <= 72.0, "reference 3x badge height envelope", est_h)
	hud.free()


func _test_solo_hud_compat() -> void:
	var hud := SoloHud.new()
	hud.size = Hud.BASE
	hud.show_start = false
	hud.tutorial = true
	hud.combo_marker = 2
	hud.combo = 2
	hud.combo_age = 0.2
	hud.set_marker(2, Vector2(820, 320))
	root.add_child(hud)
	await process_frame
	_expect(hud.has_method("draw_combo_badge"), "SoloHud inherits shared badge drawer")
	_expect(hud.combo == 2 and hud.combo_marker == 2, "SoloHud properties preserved")
	hud.queue_redraw()
	await process_frame
	hud.free()


func _test_match_combo_trigger(hz: int) -> void:
	var match_node: Match = MATCH_SCENE.instantiate()
	match_node.player_count = 2
	match_node.bot_seats = []
	root.add_child(match_node)
	await physics_frame
	var p1 := match_node.fighters[0]
	var p2 := match_node.fighters[1]
	# Self-damage does not trigger a badge.
	p2.damaged_by.emit(p2, 10)
	_expect(match_node.hud._combo_badges.is_empty(), "self-damage emits no badge")
	# Zero-amount hit does not trigger a badge.
	p2.damaged_by.emit(p1, 0)
	_expect(match_node.hud._combo_badges.is_empty(), "zero-damage emits no badge")
	# Two consecutive hits spawn coexisting 1x and 2x badges.
	p2.damaged_by.emit(p1, 8)
	_expect(match_node.hud._combo_badges.size() == 1 and int(match_node.hud._combo_badges[0]["count"]) == 1,
			"first hit spawns 1x badge")
	for i in roundi(0.25 * hz):
		match_node._physics_process(1.0 / hz)
	p2.damaged_by.emit(p1, 10)
	_expect(match_node.hud._combo_badges.size() == 2 and int(match_node.hud._combo_badges[1]["count"]) == 2,
			"second hit within combo window spawns 2x badge", match_node._combo_counts)
	# Wait past COMBO_RESET_TIME (1.5 s) -> next hit resets to 1x.
	for i in roundi(1.6 * hz):
		match_node._physics_process(1.0 / hz)
	_expect(match_node._combo_counts[0] == 0, "combo count resets after COMBO_RESET_TIME")
	p2.damaged_by.emit(p1, 8)
	_expect(int(match_node.hud._combo_badges.back()["count"]) == 1, "post-reset hit starts at 1x")
	match_node.free()


func _test_vfx_sparks_and_pot_orb(hz: int) -> void:
	var vfx: FX = VFX_SCENE.instantiate()
	root.add_child(vfx)
	var step := 1.0 / hz
	var ticks := hz / 60

	# Mid-combo non-heavy punch spark: rich flare visible across f=0..9, < 1.0 H at f=4.
	vfx.trigger(&"punch", Vector3.ZERO)
	for i in range(4 * ticks + 1):
		vfx.advance(step)
	var p4 := vfx.mesh.get_aabb()
	_expect(p4.size.x >= 0.40 * FX.H and p4.size.x < FX.H,
			"mid-combo punch spark visible and bounded at f=4", p4.size.x / FX.H)
	for i in range(4 * ticks):
		vfx.advance(step)
	var p8 := vfx.mesh.get_aabb()
	_expect(p8.size.x >= 0.40 * FX.H,
			"mid-combo punch spark persists through f=8", p8.size.x / FX.H)
	vfx.clear()

	# Mid-combo non-heavy kick spark: slightly larger than punch, embers clear +/-0.5 H at f=10.
	vfx.trigger(&"kick", Vector3.ZERO)
	for i in range(4 * ticks + 1):
		vfx.advance(step)
	var k4 := vfx.mesh.get_aabb()
	_expect(k4.size.x > p4.size.x and k4.size.x < FX.H,
			"mid-combo kick spark stronger than punch at f=4", [k4.size.x / FX.H, p4.size.x / FX.H])
	for i in range(6 * ticks):
		vfx.advance(step)
	var k10 := vfx.mesh.get_aabb()
	_expect(k10.position.x < -0.5 * FX.H and k10.end.x > 0.5 * FX.H,
			"mid-combo kick embers clear +/-0.5 H at f=10")
	vfx.clear()

	# Follow-up strike on a thrown victim (reference qDTqTf1FLE8 n=123 to 127): a
	# narrow plume rising to about 1.5 H that still holds at f=8 (frame 127).
	vfx.trigger(&"punch", Vector3.ZERO)
	(vfx._bursts.back() as FX.Effect).follow_up = true
	# Review 118: reference snaps to near-full height on the impact frame itself.
	vfx.advance(step)
	var u0 := vfx.mesh.get_aabb()
	_expect(u0.size.y >= 0.95 * FX.H and u0.size.x < 0.8 * FX.H,
			"follow-up plume near full height on the impact frame", Vector2(u0.size.x, u0.size.y) / FX.H)
	for i in range(4 * ticks):
		vfx.advance(step)
	var u4 := vfx.mesh.get_aabb()
	_expect(u4.size.x < FX.H and u4.size.y >= 1.0 * FX.H and u4.size.y <= 1.5 * FX.H,
			"follow-up plume tall (1.0-1.5 H) and narrow at f=4", Vector2(u4.size.x, u4.size.y) / FX.H)
	for i in range(4 * ticks):
		vfx.advance(step)
	var u8 := vfx.mesh.get_aabb()
	_expect(u8.size.y >= 0.9 * FX.H, "follow-up plume still large at f=8", u8.size.y / FX.H)
	vfx.clear()

	# Broad translucent torso-enveloping pot_hit wash matching reference rAC f3801-3810 & S f79950-79963.
	# Must draw immediately on trigger() (impact frame onset) without waiting 1 physics tick.
	vfx.trigger(&"pot_hit", Vector3.ZERO)
	_expect(vfx.mesh.get_surface_count() > 0, "pot_hit blooms immediately on impact trigger")
	var max_pot_w := 0.0
	var pot_mat: StandardMaterial3D
	for i in range(12 * ticks):
		vfx.advance(step)
		if vfx.mesh.get_surface_count() > 0:
			max_pot_w = maxf(max_pot_w, vfx.mesh.get_aabb().size.x / FX.H)
			if i == 3 * ticks:
				pot_mat = vfx.mesh.surface_get_material(0) as StandardMaterial3D
	_expect(max_pot_w >= 1.50 and max_pot_w <= 2.05,
			"pot_hit spans wider reference fiery wash envelope", max_pot_w)
	_expect(pot_mat != null and not pot_mat.no_depth_test,
			"pot_hit uses depth-tested _light so foreground shards stay visible")
	vfx.advance(step)
	_expect(vfx.mesh.get_surface_count() == 0, "pot_hit expires cleanly after 12 F60")
	vfx.free()


func _test_hit_anchor_heights(hz: int) -> void:
	var arena: Match = MATCH_SCENE.instantiate()
	arena.player_count = 2
	arena.bot_seats = []
	arena.get_node("Glade/SpawnP1").position = Vector3(-2.3, .08, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(-1.45, .03, 0)
	root.add_child(arena)
	await physics_frame
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	var melee_cues: Array[Dictionary] = []
	p1.combat_cue.connect(func(kind: StringName, pt: Vector3) -> void:
		if kind in [&"punch", &"kick"]:
			melee_cues.append({
				"kind": kind,
				"pt": pt,
				"torso": p2.bodies.Torso.global_position,
			}))
	for f in range(roundi(1.8 * hz)):
		var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
		var toward := signf(gap) if absf(gap) > .65 else 0.0
		var f60 := f * 60.0 / hz
		p1.set_move(toward if f60 >= 12.0 and f60 < 105.0 else 0.0, true)
		if absi(f - roundi(30.0 * hz / 60.0)) == 0 or absi(f - roundi(49.0 * hz / 60.0)) == 0:
			p1.press(&"punch", Vector2.RIGHT)
		elif absi(f - roundi(88.0 * hz / 60.0)) == 0:
			p1.press(&"kick", Vector2.RIGHT)
		await physics_frame
	_expect(not melee_cues.is_empty(), "live combo emitted punch/kick cues")
	for c in melee_cues:
		var pt: Vector3 = c["pt"]
		var torso: Vector3 = c["torso"]
		_expect(pt.y >= torso.y - 0.05 and absf(pt.x - torso.x) <= 0.30,
				"melee %s spark anchors at chest/upper-torso" % c["kind"], [pt, torso])
	arena.free()
	await physics_frame

	var pot_arena: Match = MATCH_SCENE.instantiate()
	pot_arena.player_count = 2
	pot_arena.bot_seats = []
	pot_arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
	pot_arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	root.add_child(pot_arena)
	await physics_frame
	var tp1 := pot_arena.fighters[0]
	var tp2 := pot_arena.fighters[1]
	var pot_cues: Array[Dictionary] = []
	tp1.combat_cue.connect(func(kind: StringName, pt: Vector3) -> void:
		if kind == &"pot_hit":
			pot_cues.append({
				"pt": pt,
				"torso": tp2.bodies.Torso.global_position,
			}))
	var pot: WeaponProp = load("res://scenes/props/gold_pot.tscn").instantiate()
	pot_arena.add_child(pot)
	pot.pickup(tp1)
	for f in range(roundi(1.2 * hz)):
		if f == roundi(44.0 * hz / 60.0):
			tp1.press(&"throw", Vector2(1, -.1))
		await physics_frame
	_expect(not pot_cues.is_empty(), "live gold pot emitted pot_hit cue")
	for c in pot_cues:
		var pt: Vector3 = c["pt"]
		var torso: Vector3 = c["torso"]
		_expect(pt.y >= torso.y - 0.05 and absf(pt.x - torso.x) <= 0.25,
				"pot_hit wash anchors around victim torso/head", [pt, torso])
	pot_arena.free()
	await physics_frame
