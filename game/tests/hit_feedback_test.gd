extends SceneTree
## Hit sparks, the pot flash and their place on the victim.
## The multiplier badge has its own rules in multiplier_badge_test.gd.

const FX := preload("res://scripts/vfx/combat_vfx.gd")
const Match := preload("res://scripts/matches/glade_match.gd")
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
		printerr("[HIT_FEEDBACK] FAIL %d Hz %s%s" % [
			Engine.physics_ticks_per_second, msg, "" if extra == null else " (%s)" % str(extra)
		])


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		_test_vfx_sparks_and_pot_orb(hz)
		await _test_hit_anchor_heights(hz)
		if _failures > 0:
			break
		print("[HIT_FEEDBACK] %d Hz passed (%d checks so far)" % [hz, _checks])
	if _failures == 0:
		print("[HIT_FEEDBACK] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)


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

	# Follow-up strike on a thrown victim: a narrow plume rising to about 1.5 H
	# that still holds at f=8.
	vfx.trigger(&"punch", Vector3.ZERO)
	(vfx._bursts.back() as FX.Effect).follow_up = true
	# Snaps to near-full height on the impact frame itself.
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

	# Broad translucent torso-enveloping pot_hit wash.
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
			"pot_hit spans wider fiery wash envelope", max_pot_w)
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
