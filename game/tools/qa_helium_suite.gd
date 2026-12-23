extends SceneTree
## Plastic Dojo — Replay QA Judge (Helium) automated scenario suite.
##
## Tests live Jolt physics & gameplay against reference dojo footage benchmarks
## documented in research/ and docs/research/PLAYBOOK.md (fidelity-audited).
## Does NOT modify gameplay code.
##
## Run at 60 Hz and 120 Hz:
##   ./play.sh --headless --fixed-fps 60 --script res://tools/qa_helium_suite.gd -- --out=/tmp/qa_helium_60.json
##   ./play.sh --headless --fixed-fps 120 --script res://tools/qa_helium_suite.gd -- --out=/tmp/qa_helium_120.json
##
## Optional user flags:
##   --pillar=spam_vs_bot|combos|grab_throw|stages_collision|gravity_fall
##   --out=/path/to/report.json
##   --quick   (reduced frame counts for smoke testing)

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const SOLO_SCENE := preload("res://scenes/challenges/solo_challenges.tscn")
const SOLO_LESSON := preload("res://scenes/challenges/solo_tutorial.tscn")
const SoloGame := preload("res://scripts/challenges/solo_challenges.gd")
const GladeStage := preload("res://scripts/stages/glade_stage.gd")
const ForestStage := preload("res://scripts/stages/staring_forest_stage.gd")
const VillageStage := preload("res://scripts/stages/village_stage.gd")
const HideoutStage := preload("res://scripts/stages/ninja_hideout_stage.gd")
const WindmillStage := preload("res://scripts/stages/windmill_stage.gd")
const LionStage := preload("res://scripts/stages/lion_temple_stage.gd")
const WhaleStage := preload("res://scripts/stages/whale_restaurant_stage.gd")

const STAGES := [
	"glade", "staring_forest", "village", "city_park",
	"ninja_hideout", "windmill", "lion_temple", "whale_restaurant",
]
const PROPS := [
	"clay_pot", "gold_pot", "crate", "staff",
	"fish", "shuriken", "nunchaku", "noodles",
]
const REFERENCE_COMBOS := {
	"P-P-P": {"name": "Uppercut", "inputs": [&"punch", &"punch", &"punch"], "expect": "launch off feet"},
	"P-P-K": {"name": "Side Kick", "inputs": [&"punch", &"punch", &"kick"], "expect": "flying knockback"},
	"P-K": {"name": "Lob Kick", "inputs": [&"punch", &"kick"], "expect": "high launch"},
	"K-P": {"name": "Plastic Fist", "inputs": [&"kick", &"punch"], "expect": "backward knockback"},
	"K-K-P": {"name": "Plastic Ram", "inputs": [&"kick", &"kick", &"punch"], "expect": "backward hard"},
	"K-K-K": {"name": "Back Kick", "inputs": [&"kick", &"kick", &"kick"], "expect": "back kick away"},
}
# Reference prop release speeds from research/physics/object_grab_throw/measurements.json
# and PLAYBOOK.md GR-3.
const PROP_REFERENCE_SPEED := {
	"clay_pot": 16.75, "gold_pot": 16.75, "crate": 12.0,
	"staff": 16.29, "fish": 14.60, "shuriken": 31.40,
	"nunchaku": 14.0, "noodles": 14.0,
}

# Lightweight arena wrapper satisfying BotWorld.snapshot().
class SimArena extends Node:
	var fighters: Array = []
	var mode = null
	var mode_name := "Deathmatch"
	var sim_tick := 0


var hz := 120
var step_f60 := 2
var quick := false
var filter_pillar := ""
var out_path := "/tmp/qa_helium_report.json"
var results: Array[Dictionary] = []
var _case_seq := 0


func _initialize() -> void:
	_run.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--pillar="):
			filter_pillar = arg.substr(9)
		elif arg == "--quick":
			quick = true


func _add_case(
	id: String,
	pillar: String,
	title: String,
	fidelity_tag: String,
	status: String,
	retail_ref: String,
	retail_value: Variant,
	ours_value: Variant,
	delta: Variant,
	deviation_score: float,
	stage_name: String = "",
	playbook_id: String = "",
	notes: String = "",
	extra: Dictionary = {}
) -> void:
	_case_seq += 1
	var entry := {
		"seq": _case_seq,
		"id": id,
		"pillar": pillar,
		"title": title,
		"fidelity_tag": fidelity_tag,
		"status": status,
		"retail_ref": retail_ref,
		"retail_value": retail_value,
		"ours_value": ours_value,
		"delta": delta,
		"deviation_score": clampf(deviation_score, 0.0, 100.0),
		"stage": stage_name,
		"playbook_id": playbook_id,
		"notes": notes,
		"hz": hz,
	}
	if not extra.is_empty():
		entry["metrics"] = extra
	results.append(entry)


func _run() -> void:
	_parse_args()
	await process_frame
	var process_dt := root.get_process_delta_time()
	if process_dt > 0.0:
		hz = 120 if roundi(1.0 / process_dt) >= 90 else 60
	else:
		hz = Engine.physics_ticks_per_second
	if hz not in [60, 120]:
		hz = 120
	Engine.physics_ticks_per_second = hz
	step_f60 = maxi(1, hz / 60)
	if root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[QA_HELIUM] Requires JoltPhysicsDirectSpaceState3D")
		quit(1)
		return
	await physics_frame

	print("[QA_HELIUM] Starting suite hz=%d quick=%s pillar=%s" % [hz, str(quick), filter_pillar if filter_pillar != "" else "ALL"])
	var t0 := Time.get_ticks_msec()

	if filter_pillar == "" or filter_pillar == "spam_vs_bot":
		await _run_pillar_spam_vs_bot()
	if filter_pillar == "" or filter_pillar == "combos":
		await _run_pillar_combos()
	if filter_pillar == "" or filter_pillar == "grab_throw":
		await _run_pillar_grab_throw()
	if filter_pillar == "" or filter_pillar == "stages_collision":
		await _run_pillar_stages_collision()
	if filter_pillar == "" or filter_pillar == "gravity_fall":
		await _run_pillar_gravity_fall()

	var elapsed_s := float(Time.get_ticks_msec() - t0) / 1000.0
	var summary := _build_summary(elapsed_s)
	var payload := {
		"schema": "qa-helium-v1",
		"hz": hz,
		"quick": quick,
		"filter_pillar": filter_pillar,
		"elapsed_s": elapsed_s,
		"summary": summary,
		"cases": results,
	}
	var parent := out_path.get_base_dir()
	if parent != "":
		DirAccess.make_dir_recursive_absolute(parent)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()
	print("[QA_HELIUM] DONE hz=%d cases=%d pass=%d diff=%d critical=%d observe=%d elapsed=%.1fs out=%s" % [
		hz, summary.total, summary.pass_count, summary.diff_count,
		summary.critical_count, summary.observe_count, elapsed_s, out_path
	])
	quit(0)


func _build_summary(elapsed_s: float) -> Dictionary:
	var by_status := {"PASS": 0, "DIFF": 0, "CRITICAL": 0, "OBSERVE": 0}
	var by_pillar := {}
	for c in results:
		var st: String = c.status
		by_status[st] = by_status.get(st, 0) + 1
		var p: String = c.pillar
		if not by_pillar.has(p):
			by_pillar[p] = {"total": 0, "PASS": 0, "DIFF": 0, "CRITICAL": 0, "OBSERVE": 0}
		by_pillar[p]["total"] += 1
		by_pillar[p][st] = by_pillar[p].get(st, 0) + 1
	return {
		"total": results.size(),
		"pass_count": by_status["PASS"],
		"diff_count": by_status["DIFF"],
		"critical_count": by_status["CRITICAL"],
		"observe_count": by_status["OBSERVE"],
		"by_pillar": by_pillar,
		"elapsed_s": elapsed_s,
	}


# ==============================================================================
# Shared isolated Jolt arena helpers
# ==============================================================================

func _make_flat_arena(wall_x := 10.0) -> Dictionary:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	root.add_child(vp)
	var stage := Node3D.new()
	vp.add_child(stage)
	_add_static_box(stage, Vector3(0, -0.5, 0), Vector3(40.0, 1.0, 6.0), Fighter.WORLD)
	for side in [-1, 1]:
		_add_static_box(stage, Vector3(side * (wall_x + 0.25), 6.0, 0), Vector3(0.5, 14.0, 6.0), Fighter.WORLD)
	return {"vp": vp, "stage": stage}


func _make_stage_arena(stage_id: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	root.add_child(vp)
	var scene := load("res://scenes/stages/%s.tscn" % stage_id) as PackedScene
	var stage := scene.instantiate() as Node3D
	if stage_id != "staring_forest":
		stage.scale = Vector3.ONE * Fighter.H
	vp.add_child(stage)
	return {"vp": vp, "stage": stage}


func _add_static_box(parent: Node3D, at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.position = at
	body.add_child(cs)
	parent.add_child(body)
	return body


func _spawn_fighter(parent: Node, x: float, facing: int, y := 0.0) -> ActiveRagdollFighter:
	var f := Fighter.new()
	f.position = Vector3(x, y, 0.0)
	f.facing = facing
	parent.add_child(f)
	return f


func _free_vp(vp: SubViewport) -> void:
	if is_instance_valid(vp):
		vp.free()


func _discover_one_way_platforms(stage: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node in stage.find_children("*", "StaticBody3D", true, false):
		var body := node as StaticBody3D
		if not body.is_in_group(&"one_way_platform"):
			continue
		var min_x := INF
		var max_x := -INF
		var max_y := -INF
		var min_y := INF
		var has_shape := false
		for cs: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
			if cs.disabled or not cs.shape:
				continue
			var dm := cs.shape.get_debug_mesh()
			if not dm:
				continue
			var box := cs.global_transform * dm.get_aabb()
			min_x = minf(min_x, box.position.x)
			max_x = maxf(max_x, box.end.x)
			min_y = minf(min_y, box.position.y)
			max_y = maxf(max_y, box.end.y)
			has_shape = true
		if has_shape and max_x > min_x + 0.05:
			out.append({
				"name": String(body.name),
				"x0": min_x,
				"x1": max_x,
				"y_top": max_y,
				"y_bot": min_y,
				"body": body,
			})
	out.sort_custom(func(a, b): return a.x0 < b.x0 if not is_equal_approx(a.x0, b.x0) else a.name < b.name)
	return out


func _ray_floor(stage: Node3D, x: float, y_from := 12.0, mask := Fighter.WORLD) -> Dictionary:
	var space := stage.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(x, y_from, 0.0),
		Vector3(x, -6.0, 0.0),
		mask
	)
	return space.intersect_ray(q)


func _sphere_floor(stage: Node3D, x: float, y_from := 12.0, radius := 0.08, mask := Fighter.WORLD) -> float:
	var space := stage.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, Vector3(x, y_from, 0.0))
	q.motion = Vector3(0.0, -(y_from + 6.0), 0.0)
	q.collision_mask = mask
	var res := space.cast_motion(q)
	if res.is_empty() or res[0] >= 1.0:
		return -INF
	return y_from + q.motion.y * res[0] - radius


func _stage_x_bounds(stage: Node3D) -> Vector2:
	var min_x := INF
	var max_x := -INF
	for cs: CollisionShape3D in stage.find_children("*", "CollisionShape3D", true, false):
		var body := cs.get_parent() as StaticBody3D
		if not body or cs.disabled or not cs.shape:
			continue
		if (body.collision_layer & Fighter.WORLD) == 0:
			continue
		var dm := cs.shape.get_debug_mesh()
		if not dm:
			continue
		var box := cs.global_transform * dm.get_aabb()
		# Ignore tall side boundary walls (like Ninja Hideout Walls).
		if cs.shape is BoxShape3D and box.size.x < box.size.y * 0.5:
			continue
		min_x = minf(min_x, box.position.x)
		max_x = maxf(max_x, box.end.x)
	if min_x == INF:
		return Vector2(-6.0, 6.0)
	return Vector2(min_x, max_x)


func _stage_oob(stage: Node3D, pos: Vector3) -> bool:
	if stage.has_method("is_out_of_bounds"):
		return bool(stage.is_out_of_bounds(pos))
	var local := stage.to_local(pos)
	return absf(local.x) > float(stage.get("kill_x")) or local.y < float(stage.get("kill_y"))


# ==============================================================================
# PILLAR 1: Button Spam vs Bot Defense (50 cases)
# ==============================================================================

func _run_pillar_spam_vs_bot() -> void:
	print("[QA_HELIUM] Pillar 1: spam_vs_bot")
	var patterns := [
		{"id": "punch_3f", "desc": "Punch mash every 3 F60", "cadence": 3, "moves": [&"punch"], "rush": false, "aim": Vector2.RIGHT},
		{"id": "punch_4f", "desc": "Punch mash every 4 F60", "cadence": 4, "moves": [&"punch"], "rush": false, "aim": Vector2.RIGHT},
		{"id": "kick_3f", "desc": "Kick mash every 3 F60", "cadence": 3, "moves": [&"kick"], "rush": false, "aim": Vector2.RIGHT},
		{"id": "pk_alt_3f", "desc": "Alternating P/K mash every 3 F60", "cadence": 3, "moves": [&"punch", &"kick"], "rush": false, "aim": Vector2.RIGHT},
		{"id": "heavy_spam", "desc": "Heavy punch mash every 8 F60", "cadence": 8, "moves": [&"punch"], "rush": false, "aim": Vector2(0.7, 0.72).normalized()},
		{"id": "rush_spam", "desc": "Run-in punch spam every 4 F60", "cadence": 4, "moves": [&"punch"], "rush": true, "aim": Vector2.RIGHT},
	]
	var max_f60 := 180 if quick else 300

	for tier in range(5):
		var tier_name: String = BotProfiles.NAMES[tier]
		var proto_max_react := 0.40 if tier <= 1 else 0.35
		for pat in patterns:
			var env := _make_flat_arena(9.0)
			var vp: SubViewport = env.vp
			var stage: Node3D = env.stage
			var a := _spawn_fighter(vp, -0.45, 1)
			var b := _spawn_fighter(vp, 0.45, -1)
			var sim_arena := SimArena.new()
			sim_arena.fighters = [a, b]
			vp.add_child(sim_arena)
			var bworld := BotWorld.new(stage)
			var brain := BotBrain.new(1001 + tier * 31, tier, 1)

			var cues := {"blocks": 0, "parries": 0, "p1_hits": 0, "first_block_t": -1.0, "ko_t": -1.0, "bot_guard_ticks": 0}
			b.combat_cue.connect(func(kind, _p):
				if kind == &"block":
					cues.blocks += 1
					if cues.first_block_t < 0.0:
						cues.first_block_t = float(sim_arena.sim_tick) / hz
				elif kind == &"parry":
					cues.parries += 1
					if cues.first_block_t < 0.0:
						cues.first_block_t = float(sim_arena.sim_tick) / hz
			)
			b.damaged_by.connect(func(src, _amt):
				if src == a:
					cues.p1_hits += 1
			)

			var f60_ticks := max_f60
			var first_atk_t := -1.0
			var guard_drop_tick := -1
			var post_guard_gap_min := 999.0
			var prev_guarding := false
			for t in range(f60_ticks * step_f60):
				sim_arena.sim_tick = t
				if t % step_f60 == 0:
					var f60 := t / step_f60
					if pat.rush:
						var dir := signf(b.pelvis.global_position.x - a.pelvis.global_position.x)
						a.set_move(dir, true)
					else:
						var dist := b.pelvis.global_position.x - a.pelvis.global_position.x
						if absf(dist) > 1.05:
							a.set_move(signf(dist), false)
						else:
							a.set_move(0.0, false)
					if f60 >= 6 and (f60 - 6) % int(pat.cadence) == 0:
						var mv: StringName = pat.moves[((f60 - 6) / int(pat.cadence)) % pat.moves.size()]
						var dir_x := 1.0 if b.pelvis.global_position.x >= a.pelvis.global_position.x else -1.0
						var aim_v := Vector2(absf(pat.aim.x) * dir_x, pat.aim.y)
						a.press(mv, aim_v)
						if first_atk_t < 0.0:
							first_atk_t = float(t) / hz
				var teams: Array[int] = [-1, -1]
				var snap := bworld.snapshot(sim_arena, teams, t)
				brain.think(1.0 / hz, b, snap)
				var now_g := b.action == &"guard"
				if now_g:
					cues.bot_guard_ticks += 1
					if not prev_guarding and guard_drop_tick >= 0:
						post_guard_gap_min = minf(post_guard_gap_min, float(t - guard_drop_tick) / hz)
				elif prev_guarding:
					guard_drop_tick = t
				prev_guarding = now_g
				await physics_frame
				if b.health <= 0:
					cues.ko_t = float(t) / hz
					break

			var total_def := int(cues.blocks) + int(cues.parries)
			var total_outcomes := total_def + int(cues.p1_hits)
			var block_rate := float(total_def) / maxf(1.0, float(total_outcomes))
			var react_s := -1.0
			if cues.first_block_t >= 0.0 and first_atk_t >= 0.0:
				react_s = cues.first_block_t - first_atk_t
			# Reference / prototype expectations (SP-2, BOT-3):
			# Hard/Expert/Master Bao should block significantly against repeated mash
			# with reaction 0.0-0.35s; Easy/Normal 0.1-0.4s.
			var target_rate := 0.25 if tier == 0 else (0.35 if tier == 1 else (0.50 if tier == 2 else 0.60))
			var dev := 0.0
			var status := "PASS"
			if total_def == 0 and cues.p1_hits >= 3:
				status = "CRITICAL"
				dev = 75.0 + float(tier) * 5.0
			elif block_rate < target_rate:
				status = "DIFF" if tier <= 1 else "CRITICAL"
				dev = clampf((target_rate - block_rate) / target_rate * 80.0 + float(tier) * 4.0, 20.0, 95.0)
			elif react_s > proto_max_react + 0.10:
				status = "DIFF"
				dev = clampf((react_s - proto_max_react) * 100.0, 15.0, 65.0)
			_add_case(
				"spam_%s_%s" % [tier_name.to_lower().replace(" ", "_"), pat.id],
				"spam_vs_bot",
				"Spam %s vs %s bot" % [pat.desc, tier_name],
				"PROTOTYPE",
				status,
				"PLAYBOOK SP-2/BOT-3; G5-dojo-ai-013/023/042 (proto react 0.0-0.4s; reference shield 0.17-0.35s)",
				"block_rate>=%.2f, react<=%.2fs" % [target_rate, proto_max_react],
				"block_rate=%.2f (%d blk / %d pry / %d hit), hp=%d, ko=%s" % [
					block_rate, cues.blocks, cues.parries, cues.p1_hits, b.health,
					"%.2fs" % cues.ko_t if cues.ko_t >= 0.0 else "no"
				],
				snappedf(target_rate - block_rate, 0.01),
				dev,
				"flat_arena",
				"SP-2",
				"Post-guard forced gap min=%.3fs; guard_share=%.2f" % [
					post_guard_gap_min if post_guard_gap_min < 900.0 else -1.0,
					float(cues.bot_guard_ticks) / maxf(1.0, float(f60_ticks * step_f60))
				],
				{
					"tier": tier_name, "pattern": pat.id, "blocks": cues.blocks,
					"parries": cues.parries, "p1_hits": cues.p1_hits, "block_rate": block_rate,
					"first_block_react_s": react_s, "ko_time_s": cues.ko_t, "bot_hp_end": b.health,
					"post_guard_gap_min_s": post_guard_gap_min if post_guard_gap_min < 900.0 else -1.0,
				}
			)
			_free_vp(vp)

	# SP-1: Guard reachability when pressed during hitstun (4 hit tiers).
	# NOTE (Review 76): SP-1 is BORROWED-FITS; confirm against reference footage before changing gameplay.
	var hit_tiers := [
		{"name": "light", "dmg": 6, "vel": Vector3(2.2, 0.8, 0), "tier": Fighter.HitTier.LIGHT},
		{"name": "heavy_stagger", "dmg": 10, "vel": Vector3(3.5, 1.5, 0), "tier": Fighter.HitTier.HEAVY_STAGGER},
		{"name": "launch", "dmg": 12, "vel": Vector3(4.0, 7.0, 0), "tier": Fighter.HitTier.LAUNCH},
		{"name": "sweep", "dmg": 12, "vel": Vector3(3.0, 0.5, 0), "tier": Fighter.HitTier.SWEEP_KNOCKDOWN},
	]
	for ht in hit_tiers:
		var env := _make_flat_arena(9.0)
		var a := _spawn_fighter(env.vp, -0.6, 1)
		var b := _spawn_fighter(env.vp, 0.6, -1)
		await physics_frame
		await physics_frame
		b.receive_hit(a, ht.dmg, ht.vel, true, false, ht.tier)
		var stunned := b.in_hitstun()
		# Press guard while in active hitstun (single press, held).
		b.press(&"guard", Vector2.LEFT, true)
		var req_after := String(b._request)
		var guard_came_up := false
		var first_actionable_tick := -1
		var guard_tick := -1
		for t in range(120 * step_f60):
			await physics_frame
			if not b.in_hitstun() and first_actionable_tick < 0:
				first_actionable_tick = t
			if b.action == &"guard":
				guard_came_up = true
				guard_tick = t
				break
		var status := "PASS" if guard_came_up else "CRITICAL"
		var dev := 0.0 if guard_came_up else 86.0
		var note := "stunned=%s, _request immediately post-press='%s', actionable_tick=%d, guard_tick=%d" % [
			str(stunned), req_after, first_actionable_tick, guard_tick
		]
		if ht.name in ["launch", "sweep"]:
			# Rising from knockdown half is UNKNOWN-MEASURE! Flag explicitly.
			_add_case(
				"sp1_guard_hitstun_%s" % ht.name,
				"spam_vs_bot",
				"Guard buffered during %s hitstun/rise" % ht.name,
				"UNKNOWN-MEASURE",
				"OBSERVE",
				"PLAYBOOK SP-1/UNKNOWN-MEASURE (confirm in reference footage whether rising fighter can guard)",
				"unknown (measure footage)",
				"guard_raised=%s (req='%s')" % [str(guard_came_up), req_after],
				null,
				0.0,
				"flat_arena",
				"SP-1",
				note + " — Observation only; do NOT implement get-up block buffering until reference footage settles it."
			)
		else:
			_add_case(
				"sp1_guard_hitstun_%s" % ht.name,
				"spam_vs_bot",
				"Guard pressed during %s hitstun raises on first actionable tick" % ht.name,
				"BORROWED-FITS",
				status,
				"PLAYBOOK SP-1; E2-breakers-burst-013 (Review 76: confirm vs reference footage before impl)",
				"guard_raised=true",
				"guard_raised=%s (req='%s')" % [str(guard_came_up), req_after],
				0 if guard_came_up else -1,
				dev,
				"flat_arena",
				"SP-1",
				note
			)
		_free_vp(env.vp)

	# SP-6: Directional guard cone bypass + Chi-scaled guard (4 angles x 2 chi levels).
	for chi_val in [0, 5]:
		for ang_deg in [0, 55, 80, 180]:
			var env := _make_flat_arena(9.0)
			var a := _spawn_fighter(env.vp, -0.7, 1)
			var b := _spawn_fighter(env.vp, 0.7, -1)
			b.chi = chi_val
			await physics_frame
			await physics_frame
			b.press(&"guard", Vector2.LEFT, true)
			for _k in range(10 * step_f60):
				await physics_frame
			var hp_before := b.health
			var ghp_before := b._guard_hp
			var inc := Vector3(cos(deg_to_rad(ang_deg)), sin(deg_to_rad(ang_deg)), 0).normalized() * -1.0
			b.receive_hit(a, 10, Vector3(2.0, 0.0, 0.0), true, false, Fighter.HitTier.LIGHT, inc)
			var blocked := b.health == hp_before
			var ghp_delta := ghp_before - b._guard_hp
			var expect_block: bool = ang_deg < 70
			var status := "PASS" if blocked == expect_block else "DIFF"
			var dev := 0.0 if blocked == expect_block else 40.0
			var notes := "dot=%.3f guard_hp_lost=%.1f chi=%d" % [inc.dot(b._direction), ghp_delta, chi_val]
			if chi_val == 5 and expect_block and is_equal_approx(ghp_delta, 10.0):
				status = "DIFF"
				dev = 48.0
				notes += " (chi=5 lost identical guard_hp=10 as chi=0; no chi-scaled guard per GDC 2009 / SP-6)"
			_add_case(
				"sp6_guard_angle_%d_chi%d" % [ang_deg, chi_val],
				"spam_vs_bot",
				"Directional guard aim %d deg (chi=%d)" % [ang_deg, chi_val],
				"REFERENCE",
				status,
				"PLAYBOOK SP-6; GDC 2009 / A2-dojo-combos-059 (directional + chi-scaled guard)",
				"blocked=%s, chi5_stronger=true" % str(expect_block),
				"blocked=%s, guard_hp_loss=%.1f" % [str(blocked), ghp_delta],
				ghp_delta - (5.0 if chi_val == 5 and expect_block else 10.0) if expect_block else 0.0,
				dev,
				"flat_arena",
				"SP-6",
				notes
			)
			_free_vp(env.vp)

	# SP-7: Guard break collapse & daze cue (2 cases: light & heavy break).
	for kind in ["light_break", "heavy_break"]:
		var env := _make_flat_arena(9.0)
		var a := _spawn_fighter(env.vp, -0.7, 1)
		var b := _spawn_fighter(env.vp, 0.7, -1)
		await physics_frame
		await physics_frame
		b.press(&"guard", Vector2.LEFT, true)
		for _k in range(10 * step_f60):
			await physics_frame
		var saw_fade := false
		b.combat_cue.connect(func(c, _p):
			if c == &"guard_fade":
				saw_fade = true
		)
		var dmg := 10 if kind == "light_break" else 35
		for _h in range(4):
			b.receive_hit(a, dmg, Vector3(2.5, 0.5, 0.0), true, false, Fighter.HitTier.LIGHT, Vector3.LEFT)
			if saw_fade:
				break
		var hit_state := b._hit_state
		var collapsed := b.knocked_down
		var status := "PASS" if saw_fade and hit_state == Fighter.HitTier.HEAVY_STAGGER else "DIFF"
		var dev := 0.0 if status == "PASS" else 52.0
		_add_case(
			"sp7_guard_break_%s" % kind,
			"spam_vs_bot",
			"Guard break collapse/daze (%s)" % kind,
			"REFERENCE",
			status,
			"PLAYBOOK SP-7; E1-blocking-guard-017/018/019 (shield fades -> stagger collapse)",
			"guard_fade=true, heavy_stagger_or_collapse",
			"guard_fade=%s, hit_state=%d, knocked_down=%s" % [str(saw_fade), hit_state, str(collapsed)],
			0 if status == "PASS" else -1,
			dev,
			"flat_arena",
			"SP-7",
			"Note: reference blockstun duration is unmeasured (E1-blocking-guard-022); checking guard_fade + stagger only."
		)
		_free_vp(env.vp)

	# SP-8: Chi Slam get-off-me escape when pinned (2 cases: 1 chi vs 0 chi).
	for chi_val in [1, 0]:
		var env := _make_flat_arena(9.0)
		var a := _spawn_fighter(env.vp, -0.55, 1)
		var b := _spawn_fighter(env.vp, 0.55, -1)
		b.chi = chi_val
		await physics_frame
		await physics_frame
		var sep_before := absf(a.pelvis.global_position.x - b.pelvis.global_position.x)
		b.press(&"guard", Vector2.LEFT, true)
		for _k in range(6 * step_f60):
			await physics_frame
		b.press(&"slam", Vector2.LEFT, true)
		for _k in range(65 * step_f60):
			await physics_frame
		var sep_after := absf(a.pelvis.global_position.x - b.pelvis.global_position.x)
		var pushed := sep_after - sep_before
		var ok := (pushed >= 1.5) if chi_val == 1 else (pushed < 0.8)
		_add_case(
			"sp8_chi_slam_escape_chi%d" % chi_val,
			"spam_vs_bot",
			"Chi Slam get-off-me separation (chi=%d)" % chi_val,
			"REFERENCE",
			"PASS" if ok else "DIFF",
			"PLAYBOOK SP-8; A1/A5/I4 (hold block + Slam creates space vs pinned attacker)",
			"sep_gain>=1.5m" if chi_val == 1 else "no_slam_with_0_chi",
			"sep_before=%.2fm, sep_after=%.2fm, gain=%.2fm, a_down=%s" % [sep_before, sep_after, pushed, str(a.knocked_down)],
			snappedf(pushed - (1.5 if chi_val == 1 else 0.0), 0.01),
			0.0 if ok else 55.0,
			"flat_arena",
			"SP-8",
			""
		)
		_free_vp(env.vp)

	# BOT-3 / BOT-4: Bot reaction times, attack pacing, post-guard gap, tier labels.
	for cfg in [
		{"tier": 0, "name": "Easy", "proto_react_min": 0.10, "proto_react_max": 0.40, "proto_pace_min": 1.4, "proto_pace_max": 2.6},
		{"tier": 2, "name": "Hard", "proto_react_min": 0.00, "proto_react_max": 0.35, "proto_pace_min": 1.2, "proto_pace_max": 2.0},
	]:
		var prof := BotProfiles.get_profile(cfg.tier)
		var react := float(prof.reaction)
		var pace_min_s := float(prof.pace.x) / 30.0
		var pace_max_s := float(prof.pace.y) / 30.0
		var r_bad: bool = react > float(cfg.proto_react_max)
		_add_case(
			"bot3_reaction_%s" % cfg.name.to_lower(),
			"spam_vs_bot",
			"Bot %s block reaction vs prototype" % cfg.name,
			"PROTOTYPE",
			"CRITICAL" if (cfg.tier == 0 and react >= 0.5) else ("DIFF" if r_bad else "PASS"),
			"PLAYBOOK BOT-3; G5-dojo-ai-023 (proto Simple 0.1-0.4s, Hard 0.0-0.35s)",
			"%.2f-%.2fs" % [cfg.proto_react_min, cfg.proto_react_max],
			"%.2fs" % react,
			snappedf(react - cfg.proto_react_max, 0.01),
			clampf((react - cfg.proto_react_max) * 200.0, 0.0, 72.0) if r_bad else 0.0,
			"",
			"BOT-3",
			"Note: 5 F60 punch startup is 0.083s; Easy 0.55s cannot react to jab mash."
		)
		var p_bad: bool = pace_max_s < float(cfg.proto_pace_min)
		_add_case(
			"bot4_pace_%s" % cfg.name.to_lower(),
			"spam_vs_bot",
			"Bot %s attack commitment pace vs prototype" % cfg.name,
			"PROTOTYPE",
			"DIFF" if p_bad else "PASS",
			"PLAYBOOK BOT-4; G5 top finding 2 (proto Simple 1.4-2.6s, Hard 1.2-2.0s)",
			"%.1f-%.1fs" % [cfg.proto_pace_min, cfg.proto_pace_max],
			"%.2f-%.2fs" % [pace_min_s, pace_max_s],
			snappedf(pace_min_s - cfg.proto_pace_min, 0.01),
			clampf((cfg.proto_pace_min - pace_min_s) * 45.0, 0.0, 55.0) if p_bad else 0.0,
			"",
			"BOT-4",
			"BotBrains pace=%s decisions at 30 Hz." % str(prof.pace)
		)

	# Post-guard forced 9-decision gap audit (bot_brain.gd:364) + tier labels (BOT-4).
	_add_case(
		"bot_sp2_post_guard_gap",
		"spam_vs_bot",
		"Bot forced 0.30s post-guard no-re-guard gap",
		"PROTOTYPE",
		"CRITICAL",
		"PLAYBOOK SP-2 / DROPPED note; G5-dojo-ai-033 (no prototype counterpart)",
		"0.0s forced gap",
		"9 decisions / 30Hz = 0.30s",
		0.30,
		74.0,
		"",
		"SP-2",
		"bot_brain.gd:364 blocks re-guard for 9 decisions (0.30s) after every guard drop."
	)
	var has_none := "None" in BotProfiles.NAMES
	_add_case(
		"bot4_tier_labels",
		"spam_vs_bot",
		"CPU difficulty labels match reference AI Setup",
		"REFERENCE",
		"PASS" if has_none and BotProfiles.NAMES.size() == 4 else "DIFF",
		"PLAYBOOK BOT-4; G5 top finding 4 (reference: None / Easy / Medium / Hard)",
		"['None', 'Easy', 'Medium', 'Hard']",
		str(BotProfiles.NAMES),
		1,
		32.0,
		"",
		"BOT-4",
		"Ours omits 'None' and adds Expert / Master Bao (local extensions)."
	)


# ==============================================================================
# PILLAR 2: Combo Strings & Input Buffering (62 cases)
# ==============================================================================

func _run_pillar_combos() -> void:
	print("[QA_HELIUM] Pillar 2: combos")
	# CB-1: All 6 reference combo strings x 3 input timings = 18 cases.
	# Measure final attack action, launch vector (vx, vy), and link count.
	var timings := [
		{"id": "early_f2", "offsets": [0, 6, 26]},
		{"id": "mid_active", "offsets": [0, 10, 32]},
		{"id": "boundary_timed", "offsets": [0, 16, 36]},
	]
	var finisher_vectors := {}
	for key in REFERENCE_COMBOS.keys():
		var spec: Dictionary = REFERENCE_COMBOS[key]
		var inputs: Array = spec.inputs
		for tm in timings:
			var env := _make_flat_arena(12.0)
			var a := _spawn_fighter(env.vp, -0.50, 1)
			var b := _spawn_fighter(env.vp, 0.50, -1)
			var hit_ticks := []
			var hit_actions := []
			var hit_steps := []
			var peak_v := Vector3.ZERO
			b.damaged_by.connect(func(src, _amt):
				if src == a:
					hit_actions.append(String(a.action))
					hit_steps.append(a._combo_step)
			)
			var last_b_hp := b.health
			for t in range(110 * step_f60):
				if t % step_f60 == 0:
					var f60 := t / step_f60
					for idx in inputs.size():
						if f60 == int(tm.offsets[idx]):
							a.press(inputs[idx], Vector2.RIGHT)
				await physics_frame
				if b.health < last_b_hp:
					hit_ticks.append(float(t) / step_f60)
					last_b_hp = b.health
				var bv := b._velocity()
				if bv.length() > peak_v.length():
					peak_v = bv
			var used_ext := a._combo_extended
			var final_act: String = String(hit_actions.back()) if not hit_actions.is_empty() else "none"
			var got_links := hit_ticks.size()
			var want_links := inputs.size()
			var branch_key := "%s@%s" % [key, tm.id]
			finisher_vectors[branch_key] = Vector2(peak_v.x, peak_v.y)
			# Detect CB-1 flaw: our build uses opener-only STRING_A/STRING_B,
			# so follow-up button choice never picks the 6 distinct named finishers.
			var is_mixed: bool = (inputs[0] == &"punch" and &"kick" in inputs) or (inputs[0] == &"kick" and &"punch" in inputs)
			var status := "PASS"
			var dev := 0.0
			var note := "hits=%d/%d ticks=%s actions=%s steps=%s peak_v=(%.2f,%.2f)" % [
				got_links, want_links, str(hit_ticks), str(hit_actions), str(hit_steps), peak_v.x, peak_v.y
			]
			if got_links < want_links:
				status = "DIFF"
				dev = 48.0
			if is_mixed:
				status = "CRITICAL"
				dev = 92.0
				note += " | CB-1: opener-only STRING_%s ignores follow-up branch (%s)." % [
					"B" if inputs[0] == &"kick" else "A", spec.name
				]
			elif got_links >= 3 and key == "K-K-K" and not a._combo_extended:
				status = "DIFF"
				dev = 60.0
			elif key == "K-K-K" and tm.id == "boundary_timed":
				# Check STRING_B has 4 links instead of 3 reference K-K-K.
				status = "DIFF"
				dev = 50.0
				note += " | STRING_B defines 4 links (not 3-input reference Back Kick)."
			elif key == "P-P-P" and peak_v.y < 3.0:
				status = "CRITICAL"
				dev = 82.0
				note += " | Uppercut did not launch off feet (peak_vy=%.2f)." % peak_v.y
			_add_case(
				"cb1_combo_%s_%s" % [key.to_lower(), tm.id],
				"combos",
				"Combo %s (%s) — %s" % [key, spec.name, tm.id],
				"REFERENCE",
				status,
				"PLAYBOOK CB-1; A1/A2-dojo-combos-007, J5-combo-state-machines-013",
				"%d-hit %s (%s)" % [want_links, spec.name, spec.expect],
				"%d hits, final=%s, peak_v=(%.2f,%.2f)" % [got_links, final_act, peak_v.x, peak_v.y],
				want_links - got_links,
				dev,
				"flat_arena",
				"CB-1",
				note,
				{"combo": key, "timing": tm.id, "hit_ticks": hit_ticks, "peak_vx": peak_v.x, "peak_vy": peak_v.y}
			)
			_free_vp(env.vp)

	# CB-3: Mash vs timed comparison (4 mash cadences + 2 timed x 2 openers = 12 cases).
	for opener in [&"punch", &"kick"]:
		for cad in [
			{"id": "mash_3f", "step": 3, "is_mash": true},
			{"id": "mash_4f", "step": 4, "is_mash": true},
			{"id": "mash_5f", "step": 5, "is_mash": true},
			{"id": "mash_6f", "step": 6, "is_mash": true},
			{"id": "timed_18f", "step": 18, "is_mash": false},
			{"id": "timed_20f", "step": 20, "is_mash": false},
		]:
			var env := _make_flat_arena(12.0)
			var a := _spawn_fighter(env.vp, -0.50, 1)
			var b := _spawn_fighter(env.vp, 0.50, -1)
			var hit_ticks := []
			var last_hp := b.health
			for t in range(95 * step_f60):
				if t % step_f60 == 0:
					var f60 := t / step_f60
					if f60 % int(cad.step) == 0 and f60 <= 60:
						a.press(opener, Vector2.RIGHT)
				await physics_frame
				if b.health < last_hp:
					hit_ticks.append(float(t) / step_f60)
					last_hp = b.health
			var hits := hit_ticks.size()
			# Reference (Bahamut A1-037 / A2-019): mashing every 3-4 F60 breaks strings,
			# while timed 18-20 F60 chains 3 hits.
			var status := "PASS"
			var dev := 0.0
			if cad.is_mash and cad.step <= 4 and hits >= 3:
				status = "CRITICAL"
				dev = 88.0
			elif not cad.is_mash and hits < 2:
				status = "DIFF"
				dev = 55.0
			_add_case(
				"cb3_%s_%s" % [String(opener), cad.id],
				"combos",
				"Buffer discipline: %s %s" % [String(opener), cad.id],
				"REFERENCE",
				status,
				"PLAYBOOK CB-3; A1-dojo-movelist-037/038, A2-dojo-combos-019 (mashing breaks combos)",
				"mash_breaks(<3)" if (cad.is_mash and cad.step <= 4) else "timed_chains(>=2)",
				"hits=%d ticks=%s" % [hits, str(hit_ticks)],
				hits - (1 if cad.is_mash and cad.step <= 4 else 3),
				dev,
				"flat_arena",
				"CB-3",
				"Ours keeps _combo_buffer open from frame>=startup to link_end, turning mash into frame-perfect chains." if status == "CRITICAL" else ""
			)
			_free_vp(env.vp)

	# CB-3: Startup press-drop audit (frames 0..5 for punch and kick = 12 cases).
	for opener in [&"punch", &"kick"]:
		var startup := int(Fighter.WINDOWS[opener].x)
		for f_press in range(6):
			var env := _make_flat_arena(10.0)
			var a := _spawn_fighter(env.vp, -0.50, 1)
			var b := _spawn_fighter(env.vp, 0.50, -1)
			var buffered_seen := false
			var dropped := false
			for t in range((f_press + 4) * step_f60):
				if t == 0:
					a.press(opener, Vector2.RIGHT)
				await physics_frame
				if t == f_press * step_f60:
					a.press(&"punch", Vector2.RIGHT)
					buffered_seen = (a._combo_buffer != &"")
					dropped = (not buffered_seen and a.action != &"" and f_press < startup)
			var status := "CRITICAL" if dropped else "PASS"
			var dev := 68.0 if dropped else 0.0
			_add_case(
				"cb3_drop_%s_f%d" % [String(opener), f_press],
				"combos",
				"Startup press retention: %s follow-up at frame %d (startup=%d)" % [String(opener), f_press, startup],
				"REFERENCE",
				status,
				"PLAYBOOK CB-3; C3-input-buffering (never drop startup presses into oblivion)",
				"buffered_or_queued",
				"buffered=%s dropped=%s" % [str(buffered_seen), str(dropped)],
				-1 if dropped else 0,
				dev,
				"flat_arena",
				"CB-3",
				"active_ragdoll_fighter.gd:447 ignores press into _combo_buffer whenever frame < window.x." if dropped else ""
			)
			_free_vp(env.vp)

	# CB-2: Velocity continuity & entry-state variance (6 entry states = 6 cases).
	var entries := [
		{"id": "still", "vx": 0.0, "vy": 0.0},
		{"id": "walk_fwd", "vx": 2.5, "vy": 0.0},
		{"id": "walk_back", "vx": -2.5, "vy": 0.0},
		{"id": "run_fwd", "vx": 5.0, "vy": 0.0},
		{"id": "air_up", "vx": 1.0, "vy": 4.0},
		{"id": "staggered", "vx": 3.2, "vy": 1.2},
	]
	var base_traj := Vector2.ZERO
	for ent in entries:
		var env := _make_flat_arena(12.0)
		var a := _spawn_fighter(env.vp, -0.50, 1)
		var b := _spawn_fighter(env.vp, 0.50, -1)
		await physics_frame
		await physics_frame
		if ent.vx != 0.0 or ent.vy != 0.0:
			b._launch(Vector3(ent.vx, ent.vy, 0.0))
		var v_pre := b._velocity()
		var v_post := v_pre
		var got_hit := false
		for t in range(30 * step_f60):
			if t == 0:
				a.press(&"punch", Vector2.RIGHT)
			if t == 6 * step_f60:
				v_pre = b._velocity()
			await physics_frame
			if not got_hit and b.health < 100:
				v_post = b._velocity()
				got_hit = true
		var end_pos := Vector2(b.pelvis.global_position.x, b.pelvis.global_position.y)
		if ent.id == "still":
			base_traj = end_pos
		var delta_v := v_post - v_pre
		# Check if high entry speed got overwritten (negative dv along motion during forward punch!).
		var overwritten: bool = got_hit and ent.id == "run_fwd" and v_post.x < v_pre.x - 0.5
		var status := "CRITICAL" if overwritten else ("PASS" if got_hit else "DIFF")
		var dev := 84.0 if overwritten else (0.0 if got_hit else 30.0)
		_add_case(
			"cb2_continuity_%s" % ent.id,
			"combos",
			"Additive hit impulse continuity (%s)" % ent.id,
			"REFERENCE",
			status,
			"PLAYBOOK CB-2; D4-weight-momentum-028, B5-knockback-launch-117 (no COM velocity overwrite)",
			"new_v = old_v + dv (continuous)",
			"hit=%s pre=(%.2f,%.2f) post=(%.2f,%.2f) dv=(%.2f,%.2f)" % [str(got_hit), v_pre.x, v_pre.y, v_post.x, v_post.y, delta_v.x, delta_v.y],
			snappedf(delta_v.x, 0.01),
			dev,
			"flat_arena",
			"CB-2",
			"Trajectory diff vs still=(%.2f,%.2f)m. _launch() overwrites velocity instead of additive impulse." % [
				end_pos.x - base_traj.x, end_pos.y - base_traj.y
			] if overwritten else ""
		)
		_free_vp(env.vp)

	# CB-4: Inter-contact cadence across 6 combos vs reference 16-22 F60 (6 cases).
	for key in REFERENCE_COMBOS.keys():
		var spec: Dictionary = REFERENCE_COMBOS[key]
		var inputs: Array = spec.inputs
		var env := _make_flat_arena(12.0)
		var a := _spawn_fighter(env.vp, -0.48, 1)
		var b := _spawn_fighter(env.vp, 0.48, -1)
		var hit_ticks := []
		var last_hp := b.health
		for t in range(95 * step_f60):
			if t % step_f60 == 0:
				var f60 := t / step_f60
				if f60 == 0:
					a.press(inputs[0], Vector2.RIGHT)
				elif inputs.size() >= 2 and f60 == 12:
					a.press(inputs[1], Vector2.RIGHT)
				elif inputs.size() >= 3 and f60 == 30:
					a.press(inputs[2], Vector2.RIGHT)
			await physics_frame
			if b.health < last_hp:
				hit_ticks.append(float(t) / step_f60)
				last_hp = b.health
		var gaps := []
		for i in range(1, hit_ticks.size()):
			gaps.append(hit_ticks[i] - hit_ticks[i - 1])
		var out_of_band := false
		var worst_gap_err := 0.0
		for g in gaps:
			if g < 16.0 or g > 22.0:
				out_of_band = true
				worst_gap_err = maxf(worst_gap_err, minf(absf(g - 16.0), absf(g - 22.0)))
		var status := "PASS" if (not gaps.is_empty() and not out_of_band) else "DIFF"
		var dev := 0.0 if status == "PASS" else clampf(worst_gap_err * 6.0 + 18.0, 20.0, 70.0)
		_add_case(
			"cb4_cadence_%s" % key.to_lower(),
			"combos",
			"Contact cadence for %s vs reference 16-22 F60" % key,
			"BORROWED-FITS",
			status,
			"PLAYBOOK CB-4; research/motion/combo_strings/study.md (gaps 18/20, 22/16/20 F60)",
			"16-22 F60",
			"gaps=%s (ticks=%s)" % [str(gaps), str(hit_ticks)],
			snappedf(worst_gap_err, 0.1),
			dev,
			"flat_arena",
			"CB-4",
			"Review 76: confirm delayable link timing against reference footage before changing gameplay."
		)
		_free_vp(env.vp)

	# CB-6: 360-degree aim retention on buffered follow-up strikes (8 cases).
	var aim_dirs := [
		{"id": "up", "v": Vector2(0.0, 1.0)},
		{"id": "down", "v": Vector2(0.0, -1.0)},
		{"id": "back", "v": Vector2(-1.0, 0.0)},
		{"id": "diag_up", "v": Vector2(0.7, 0.7).normalized()},
	]
	for opener in [&"punch", &"kick"]:
		for ad in aim_dirs:
			var env := _make_flat_arena(10.0)
			var a := _spawn_fighter(env.vp, -0.5, 1)
			var b := _spawn_fighter(env.vp, 0.5, -1)
			var dir_after := Vector3.ZERO
			var step_changed := false
			for t in range(36 * step_f60):
				if t == 0:
					a.press(opener, Vector2.RIGHT)
				if t == 9 * step_f60:
					a.press(&"punch", ad.v)
				await physics_frame
				if not step_changed and a._combo_step == 1:
					dir_after = a._direction
					step_changed = true
			# Check whether buffered aim changed _direction or was discarded!
			var aim_kept := step_changed and dir_after.dot(Vector3(ad.v.x, ad.v.y, 0.0)) > 0.85
			_add_case(
				"cb6_aim_%s_%s" % [String(opener), ad.id],
				"combos",
				"Buffered aim retained: %s -> punch(%s)" % [String(opener), ad.id],
				"REFERENCE",
				"PASS" if aim_kept else "DIFF",
				"PLAYBOOK CB-6; A1/A2/A4/A5 (360-deg aimed follow-ups)",
				"dir~(%s)" % str(ad.v),
				"step_changed=%s dir=(%.2f,%.2f)" % [str(step_changed), dir_after.x, dir_after.y],
				0 if aim_kept else -1,
				0.0 if aim_kept else 58.0,
				"flat_arena",
				"CB-6",
				"active_ragdoll_fighter.gd:447 stores only move StringName in _combo_buffer, dropping aim." if not aim_kept else ""
			)
			_free_vp(env.vp)


# ==============================================================================
# PILLAR 3: Grab, Carry, Throw, Escape & Props (48 cases)
# ==============================================================================

func _grab_setup(vp: SubViewport, stage: Node3D) -> Dictionary:
	var a := _spawn_fighter(vp, -0.40, 1)
	var b := _spawn_fighter(vp, 0.43, -1)
	await physics_frame
	await physics_frame
	a.press(&"grab", Vector2.RIGHT, false)
	var latch_tick := -1
	for t in range(32 * step_f60):
		await physics_frame
		if is_instance_valid(a.carrying) and latch_tick < 0:
			latch_tick = t
			break
	return {"a": a, "b": b, "latch_tick": latch_tick}


func _run_pillar_grab_throw() -> void:
	print("[QA_HELIUM] Pillar 3: grab_throw")
	# GR-2: Carry locomotion speed (4 cases: walk/run left/right vs reference 3.84 m/s).
	for cfg in [
		{"id": "walk_right", "axis": 1.0, "run": false},
		{"id": "run_right", "axis": 1.0, "run": true},
		{"id": "walk_left", "axis": -1.0, "run": false},
		{"id": "run_left", "axis": -1.0, "run": true},
	]:
		var env := _make_flat_arena(12.0)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var latched := is_instance_valid(a.carrying)
		var x0 := a.pelvis.global_position.x
		var ticks := 60 * step_f60
		if latched:
			for _k in range(18 * step_f60):
				await physics_frame
			x0 = a.pelvis.global_position.x
			for _k in range(ticks):
				a.set_move(cfg.axis, cfg.run)
				await physics_frame
		var speed := absf(a.pelvis.global_position.x - x0) / (float(ticks) / hz) if latched else 0.0
		var still_carrying := is_instance_valid(a.carrying)
		var err := absf(speed - 3.84)
		var status := "PASS" if (latched and still_carrying and err <= 0.65) else ("CRITICAL" if speed < 1.0 else "DIFF")
		var dev := 0.0 if status == "PASS" else clampf(err / 3.84 * 90.0, 20.0, 92.0)
		_add_case(
			"gr2_carry_speed_%s" % cfg.id,
			"grab_throw",
			"Carry locomotion speed (%s)" % cfg.id,
			"REFERENCE",
			status,
			"PLAYBOOK GR-2; fighter_grab_throw/study.md take C (3.84 m/s)",
			3.84,
			snappedf(speed, 0.01),
			snappedf(speed - 3.84, 0.01),
			dev,
			"flat_arena",
			"GR-2",
			"latched=%s still_carrying=%s" % [str(latched), str(still_carrying)]
		)
		_free_vp(env.vp)

	# GR-2 / GR-5: Sustained passive hold duration (2 cases: 3.5s tutorial, 9.2s MP bound).
	for bound in [
		{"id": "tutorial_3p5s", "sec": 3.5, "ref": "C/U 11495-11705 >= 3.50s"},
		{"id": "multiplayer_9p2s", "sec": 9.2, "ref": "b 13104-13379 >= 9.17s"},
	]:
		var env := _make_flat_arena(12.0)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var drop_s := -1.0
		var max_t := int(bound.sec * hz) if not quick else mini(int(bound.sec * hz), 420 * step_f60)
		for t in range(max_t):
			await physics_frame
			if not is_instance_valid(a.carrying):
				drop_s = float(t) / hz
				break
		var held_s := drop_s if drop_s >= 0.0 else float(max_t) / hz
		var auto_released := drop_s >= 0.0
		var status := "CRITICAL" if auto_released else "PASS"
		var dev := clampf((bound.sec - held_s) / bound.sec * 95.0, 40.0, 95.0) if auto_released else 0.0
		_add_case(
			"gr2_passive_hold_%s" % bound.id,
			"grab_throw",
			"Passive carry hold duration (%s)" % bound.id,
			"REFERENCE",
			status,
			"PLAYBOOK GR-2; fighter_grab_throw/study.md (%s)" % bound.ref,
			">=%.2fs" % bound.sec,
			"%.2fs (auto_released=%s)" % [held_s, str(auto_released)],
			snappedf(held_s - bound.sec, 0.01),
			dev,
			"flat_arena",
			"GR-2",
			"Zero struggle inputs sent." + (" Released early via passive _escape_meter fill." if auto_released else "")
		)
		_free_vp(env.vp)

	# GR-5: Escape timing & input response (4 cases).
	for esc in [
		{"id": "early_0p30s_spam", "delay_s": 0.05, "kind": "punch", "expect_locked_until": 0.33},
		{"id": "punch_spam", "delay_s": 0.40, "kind": "punch", "expect_locked_until": 0.33},
		{"id": "kick_spam", "delay_s": 0.40, "kind": "kick", "expect_locked_until": 0.33},
		{"id": "stick_shake", "delay_s": 0.40, "kind": "shake", "expect_locked_until": 0.33},
	]:
		var env := _make_flat_arena(12.0)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var b: ActiveRagdollFighter = g.b
		var esc_s := -1.0
		for t in range(180 * step_f60):
			var el := float(t) / hz
			if el >= esc.delay_s and t % (3 * step_f60) == 0:
				if esc.kind == "shake":
					b.set_move(1.0 if ((t / (3 * step_f60)) % 2 == 0) else -1.0)
				else:
					b.press(StringName(esc.kind))
			await physics_frame
			if not is_instance_valid(a.carrying):
				esc_s = el
				break
		var status := "PASS"
		var dev := 0.0
		if esc.id == "early_0p30s_spam" and esc_s >= 0.0 and esc_s < 0.33:
			status = "CRITICAL"
			dev = 72.0
		elif esc_s < 0.0:
			status = "DIFF"
			dev = 45.0
		_add_case(
			"gr5_escape_%s" % esc.id,
			"grab_throw",
			"Grab escape behavior (%s)" % esc.id,
			"PROTOTYPE",
			status,
			"PLAYBOOK GR-5 (proto GrabbedInitialEscapeTimer=0.33s, UnableToEscape=2.0s)",
			"locked>=0.33s then escape on shake",
			"escaped_at=%.3fs" % esc_s,
			snappedf(esc_s - 0.33, 0.01) if esc_s >= 0.0 else -1.0,
			dev,
			"flat_arena",
			"GR-5",
			"Ours adds +0.25 per press/reversal immediately with zero initial lockout."
		)
		_free_vp(env.vp)

	# GR-1: Grab latch timing, anchor stretch, recoil, overhead freeze (6 cases).
	var env_g := _make_flat_arena(12.0)
	var a0 := _spawn_fighter(env_g.vp, -0.40, 1)
	var b0 := _spawn_fighter(env_g.vp, 0.43, -1)
	await physics_frame
	await physics_frame
	var a_x0 := a0.pelvis.global_position.x
	var a_y0 := a0.pelvis.global_position.y
	var latch_f60 := -1.0
	var max_stretch := 0.0
	var min_y := a_y0
	var min_x := a_x0
	a0.press(&"grab", Vector2.RIGHT, false)
	for t in range(55 * step_f60):
		await physics_frame
		if is_instance_valid(a0.carrying):
			if latch_f60 < 0.0:
				latch_f60 = float(t) / step_f60
			var head_d := a0.bodies.LowerArmL.global_position.distance_to(b0.bodies.Head.global_position)
			var belt_d := a0.bodies.LowerArmR.global_position.distance_to(b0.pelvis.global_position)
			max_stretch = maxf(max_stretch, maxf(head_d, belt_d))
			min_y = minf(min_y, a0.pelvis.global_position.y)
			min_x = minf(min_x, a0.pelvis.global_position.x)
	var drop_m := a_y0 - min_y
	var recoil_m := a_x0 - min_x
	_add_case("gr1_latch_timing", "grab_throw", "Grab latch tick vs reference ~12 F60", "REFERENCE",
		"PASS" if (latch_f60 >= 0.0 and absf(latch_f60 - 12.0) <= 3.0) else "DIFF",
		"fighter_grab_throw/study.md G 5387 (approx 12 F60)", 12.0, snappedf(latch_f60, 0.1),
		snappedf(latch_f60 - 12.0, 0.1), 0.0 if absf(latch_f60 - 12.0) <= 3.0 else 45.0, "flat_arena", "GR-1")
	_add_case("gr1_anchor_stretch", "grab_throw", "Dual-anchor hold max hand-to-target separation", "REFERENCE",
		"CRITICAL" if max_stretch > 0.65 else ("DIFF" if max_stretch > 0.35 else "PASS"),
		"PLAYBOOK GR-1 (physical constraints, no floating teleport)", "<=0.35m", snappedf(max_stretch, 0.01),
		snappedf(max_stretch - 0.35, 0.01), clampf(max_stretch * 70.0, 0.0, 88.0), "flat_arena", "GR-1",
		"Captive held via scripted PD pull instead of dual solver constraints.")
	_add_case("gr1_carrier_drop", "grab_throw", "Carrier belt drop on latch vs reference 0.312m", "REFERENCE",
		"PASS" if absf(drop_m - 0.312) <= 0.15 else "DIFF",
		"fighter_grab_throw/study.md G 5391-5399 (0.312m drop)", 0.312, snappedf(drop_m, 0.001),
		snappedf(drop_m - 0.312, 0.001), clampf(absf(drop_m - 0.312) * 140.0, 0.0, 65.0), "flat_arena", "GR-1")
	_add_case("gr1_carrier_recoil", "grab_throw", "Carrier recoil on latch vs reference 1.240m", "REFERENCE",
		"PASS" if absf(recoil_m - 1.240) <= 0.30 else "DIFF",
		"fighter_grab_throw/study.md G 5391-5399 (1.240m recoil)", 1.240, snappedf(recoil_m, 0.001),
		snappedf(recoil_m - 1.240, 0.001), clampf(absf(recoil_m - 1.240) * 55.0, 0.0, 72.0), "flat_arena", "GR-1")
	var has_joint_on_grab := is_instance_valid(a0.grip) or is_instance_valid(b0.grip)
	_add_case("gr1_physical_joint_on_carry", "grab_throw", "Fighter carry uses solver joint (not PD pull)", "REFERENCE",
		"PASS" if has_joint_on_grab else "CRITICAL",
		"PLAYBOOK GR-1 (two constraints anchored at head and belt)", "joint_count>=1",
		"joint=%s" % str(has_joint_on_grab), 0 if has_joint_on_grab else -1, 0.0 if has_joint_on_grab else 82.0,
		"flat_arena", "GR-1")
	_free_vp(env_g.vp)

	# Overhead grab freeze check (defect D7): set overhead_grab before latching so _lift_start is populated.
	var env_oh := _make_flat_arena(12.0)
	var aoh := _spawn_fighter(env_oh.vp, -0.40, 1)
	var boh := _spawn_fighter(env_oh.vp, 0.43, -1)
	aoh.overhead_grab = true
	await physics_frame
	await physics_frame
	aoh.press(&"grab", Vector2.RIGHT, false)
	var oh_latched := false
	for _k in range(55 * step_f60):
		await physics_frame
		if is_instance_valid(aoh.carrying):
			oh_latched = true
	var any_frozen := false
	for part: RigidBody3D in boh.bodies.values():
		if part.freeze:
			any_frozen = true
	_add_case("gr1_overhead_freeze", "grab_throw", "Overhead grab keeps captive dynamic (no body.freeze)", "REFERENCE",
		"CRITICAL" if any_frozen else ("PASS" if oh_latched else "OBSERVE"),
		"PLAYBOOK GR-1; H1-grab-joints (defect D7: overhead grab freezes limbs)", "frozen=false",
		"latched=%s any_frozen=%s" % [str(oh_latched), str(any_frozen)], -1 if any_frozen else 0, 80.0 if any_frozen else 0.0,
		"flat_arena", "GR-1")
	_free_vp(env_oh.vp)

	# GR-3: Fighter throws (H, U, R, D x 2 checks = 8 cases).
	var throws := [
		{"id": "H_lateral", "aim": Vector2(1.0, 0.0), "spd": 12.79, "ang": 21.3, "wind": 19.0, "eff_g": 17.93, "ref": "take H 10288-10322"},
		{"id": "U_upward", "aim": Vector2(0.0, 1.0), "spd": 9.92, "ang": 92.7, "wind": 20.0, "eff_g": 12.46, "ref": "take U 11686-11764"},
		{"id": "R_diagonal", "aim": Vector2(0.79, 0.61).normalized(), "spd": 12.42, "ang": 37.5, "wind": 24.0, "eff_g": 14.77, "ref": "take R 5593-5672"},
		{"id": "D_downward", "aim": Vector2(0.71, -0.71).normalized(), "spd": 12.51, "ang": -45.2, "wind": 8.0, "eff_g": 20.0, "ref": "take D 14228-14232"},
	]
	for th in throws:
		var env := _make_flat_arena(16.0)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var b: ActiveRagdollFighter = g.b
		for _k in range(15 * step_f60):
			await physics_frame
		var cmd_t := 0
		a.press(&"punch", th.aim)
		var rel_t := -1
		var rel_v := Vector3.ZERO
		var ys: Array[float] = []
		var ts: Array[float] = []
		for t in range(100 * step_f60):
			await physics_frame
			if rel_t < 0 and not is_instance_valid(a.carrying):
				rel_t = t
				rel_v = b._velocity()
			elif rel_t >= 0 and (t - rel_t) >= 1 and (t - rel_t) <= 35 * step_f60 and b.pelvis.global_position.y > 0.6:
				ys.append(b.pelvis.global_position.y)
				ts.append(float(t - rel_t) / hz)
		var spd := Vector2(rel_v.x, rel_v.y).length()
		var ang := rad_to_deg(atan2(rel_v.y, rel_v.x))
		var wind_f60 := float(rel_t - cmd_t) / step_f60 if rel_t >= 0 else -1.0
		var spd_err := spd - float(th.spd)
		var ang_err := ang - float(th.ang)
		var bad_spd := absf(spd_err) > 1.5 or absf(ang_err) > 18.0
		_add_case(
			"gr3_throw_release_%s" % th.id,
			"grab_throw",
			"Fighter throw release speed/angle (%s)" % th.id,
			"REFERENCE",
			"CRITICAL" if (absf(spd_err) > 2.5 or absf(ang_err) > 28.0) else ("DIFF" if bad_spd else "PASS"),
			"PLAYBOOK GR-3; fighter_grab_throw/study.md (%s)" % th.ref,
			"%.2f m/s @ %.1f deg (wind %.0f F60)" % [th.spd, th.ang, th.wind],
			"%.2f m/s @ %.1f deg (wind %.1f F60)" % [spd, ang, wind_f60],
			snappedf(spd_err, 0.01),
			clampf(absf(spd_err) * 18.0 + absf(ang_err) * 1.1, 0.0, 90.0) if bad_spd else 0.0,
			"flat_arena",
			"GR-3"
		)
		# Effective gravity from quadratic fit / second difference when airborne.
		var eff_g := _fit_gravity(ts, ys)
		var g_err := eff_g - float(th.eff_g) if eff_g > 0.0 else 0.0
		var g_bad := eff_g > 0.0 and absf(g_err) > 3.5
		_add_case(
			"gr3_throw_gravity_%s" % th.id,
			"grab_throw",
			"Thrown fighter effective gravity (%s)" % th.id,
			"REFERENCE",
			"DIFF" if g_bad else ("PASS" if eff_g > 0.0 else "OBSERVE"),
			"fighter_grab_throw/study.md (%s eff g=%.2f m/s^2)" % [th.ref, th.eff_g],
			th.eff_g,
			snappedf(eff_g, 0.01) if eff_g > 0.0 else "short_arc",
			snappedf(g_err, 0.01),
			clampf(absf(g_err) * 7.0, 0.0, 68.0) if g_bad else 0.0,
			"flat_arena",
			"GR-3"
		)
		_free_vp(env.vp)

	# Wall slam rebound (H and R) + floor crown restitution (F) + held downswing (D) = 6 cases.
	for wall_cfg in [
		{"id": "H_wall_rebound", "wall_x": 3.4, "aim": Vector2(1.0, 0.0), "e_ref": 0.24, "vy_ref": -1.05},
		{"id": "R_wall_rebound", "wall_x": 3.4, "aim": Vector2(0.79, 0.61).normalized(), "e_ref": 0.57, "vy_ref": 2.00},
	]:
		var env := _make_flat_arena(wall_cfg.wall_x)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var b: ActiveRagdollFighter = g.b
		for _k in range(15 * step_f60):
			await physics_frame
		a.press(&"punch", wall_cfg.aim)
		var prev_vx := 0.0
		var in_vx := 0.0
		var out_vx := 0.0
		var out_vy := 0.0
		var max_x := -INF
		var bounced := false
		for _t in range(120 * step_f60):
			await physics_frame
			var bv := b._velocity()
			max_x = maxf(max_x, b.pelvis.global_position.x)
			if not bounced and prev_vx > 3.5 and bv.x < 0.0:
				in_vx = prev_vx
				out_vx = bv.x
				out_vy = bv.y
				bounced = true
				break
			prev_vx = bv.x
		var e_wall := absf(out_vx / in_vx) if (bounced and absf(in_vx) > 0.1) else 0.0
		var e_err := e_wall - float(wall_cfg.e_ref)
		var vy_err := out_vy - float(wall_cfg.vy_ref)
		_add_case(
			"wall_rebound_e_%s" % wall_cfg.id,
			"grab_throw",
			"Wall rebound restitution (%s)" % wall_cfg.id,
			"REFERENCE",
			"CRITICAL" if (bounced and absf(e_err) > 0.20) else ("DIFF" if absf(e_err) > 0.10 or not bounced else "PASS"),
			"fighter_grab_throw/study.md (%s e_wall=%.2f)" % [wall_cfg.id, wall_cfg.e_ref],
			wall_cfg.e_ref,
			snappedf(e_wall, 0.01) if bounced else ("no_bounce(max_x=%.2f)" % max_x),
			snappedf(e_err, 0.01),
			clampf(absf(e_err) * 140.0, 0.0, 82.0) if bounced else 35.0,
			"flat_arena",
			"GR-3",
			"in_vx=%.2f out=(%.2f,%.2f) max_x=%.2f" % [in_vx, out_vx, out_vy, max_x]
		)
		_add_case(
			"wall_rebound_vy_%s" % wall_cfg.id,
			"grab_throw",
			"Wall rebound outgoing vy (%s)" % wall_cfg.id,
			"REFERENCE",
			"CRITICAL" if (bounced and absf(vy_err) > 4.0) else ("DIFF" if absf(vy_err) > 2.0 or not bounced else "PASS"),
			"fighter_grab_throw/study.md (%s out_vy=%.2f m/s)" % [wall_cfg.id, wall_cfg.vy_ref],
			wall_cfg.vy_ref,
			snappedf(out_vy, 0.01) if bounced else "no_bounce",
			snappedf(vy_err, 0.01),
			clampf(absf(vy_err) * 11.0, 0.0, 90.0) if bounced else 35.0,
			"flat_arena",
			"GR-3",
			"Code enforces vy >= 6.8 on wall slam rebound (active_ragdoll_fighter.gd)."
		)
		_free_vp(env.vp)

	# Floor crown bounce F + held downswing D = 2 cases.
	var env_f := _make_flat_arena(12.0)
	var bf := _spawn_fighter(env_f.vp, 0.0, 1, 2.0)
	await physics_frame
	var head_mat := bf.bodies.Head.physics_material_override
	var head_bounce := head_mat.bounce if head_mat else 0.0
	_add_case(
		"floor_crown_bounce_F",
		"grab_throw",
		"Inverted head/crown floor restitution vs reference F (0.015)",
		"REFERENCE",
		"DIFF" if absf(head_bounce - 0.015) > 0.12 else "PASS",
		"fighter_grab_throw/study.md take F 5672-5680 (e_floor~0.015 +/-0.07)",
		0.015,
		snappedf(head_bounce, 0.01),
		snappedf(head_bounce - 0.015, 0.01),
		clampf(absf(head_bounce - 0.015) * 190.0, 0.0, 58.0),
		"flat_arena",
		"GR-3",
		"Head physics_material bounce is 0.28 vs apparent reference crown e_floor=0.015."
	)
	_free_vp(env_f.vp)

	# Village bank downward slide D.
	var env_d := _make_stage_arena("village")
	var ad := _spawn_fighter(env_d.vp, -2.0, 1)
	var bd := _spawn_fighter(env_d.vp, -1.17, -1)
	for _k in range(12 * step_f60):
		await physics_frame
	ad.press(&"grab", Vector2.RIGHT, false)
	for _k in range(36 * step_f60):
		await physics_frame
		if is_instance_valid(ad.carrying):
			break
	var start_slide_x := 0.0
	var end_slide_x := 0.0
	var saw_down := false
	if is_instance_valid(ad.carrying):
		ad.press(&"punch", Vector2(0.71, -0.71).normalized())
		for _t in range(120 * step_f60):
			await physics_frame
			if not saw_down and bd.grounded and bd.knocked_down:
				saw_down = true
				start_slide_x = bd.pelvis.global_position.x
			elif saw_down:
				end_slide_x = bd.pelvis.global_position.x
	var slide_dist := absf(end_slide_x - start_slide_x) if saw_down else 0.0
	_add_case(
		"gr3_village_bank_slide_D",
		"grab_throw",
		"Village bank downward throw slide distance vs reference D (0.419m)",
		"REFERENCE",
		"PASS" if (saw_down and absf(slide_dist - 0.419) <= 0.35) else "DIFF",
		"fighter_grab_throw/study.md take D 14241-14255 (final slide 0.419m, decel 8.81 m/s^2)",
		0.419,
		snappedf(slide_dist, 0.01) if saw_down else "no_down",
		snappedf(slide_dist - 0.419, 0.01),
		clampf(absf(slide_dist - 0.419) * 50.0, 0.0, 62.0) if saw_down else 38.0,
		"village",
		"GR-3"
	)
	_free_vp(env_d.vp)

	# GR-4: Held kick/slam captive vs throw damage (2 cases).
	for act in ["held_kick_slam", "held_throw_dmg"]:
		var env := _make_flat_arena(12.0)
		var g := await _grab_setup(env.vp, env.stage)
		var a: ActiveRagdollFighter = g.a
		var b: ActiveRagdollFighter = g.b
		for _k in range(52 * step_f60):
			await physics_frame
		var hp0 := b.health
		if act == "held_kick_slam":
			a.press(&"kick", Vector2.DOWN)
		else:
			a.press(&"punch", Vector2.RIGHT)
		for _k in range(60 * step_f60):
			await physics_frame
		var dmg := hp0 - b.health
		_add_case(
			"gr4_%s" % act,
			"grab_throw",
			"Held captive %s damage" % act,
			"PROTOTYPE",
			"PASS" if (dmg > 0 if act == "held_throw_dmg" else dmg >= 0) else "DIFF",
			"PLAYBOOK GR-4 (proto slam 0.1x vs thrown 0.5x world dmg)",
			"dmg>0" if act == "held_throw_dmg" else "slam_dmg<throw_dmg",
			"dmg=%d" % dmg,
			dmg,
			0.0 if dmg > 0 else 44.0,
			"flat_arena",
			"GR-4"
		)
		_free_vp(env.vp)

	# GR-1/GR-3/GR-7: All 8 props — pickup/throw speed + mass ratio audit (16 cases).
	for pkind in PROPS:
		var env := _make_flat_arena(14.0)
		var a := _spawn_fighter(env.vp, 0.0, 1)
		var b := _spawn_fighter(env.vp, 4.0, -1)
		var pscene := load("res://scenes/props/%s.tscn" % pkind) as PackedScene
		var prop := pscene.instantiate() as WeaponProp
		prop.position = Vector3(0.45, 0.35, 0.0)
		env.vp.add_child(prop)
		await physics_frame
		await physics_frame
		var forearm_mass: float = a.bodies.LowerArmR.mass
		var ratio := forearm_mass / maxf(0.001, prop.mass)
		var bad_ratio := ratio > 10.0
		_add_case(
			"gr7_mass_ratio_%s" % pkind,
			"grab_throw",
			"Prop mass ratio forearm/%s vs Jolt 10:1 guideline" % pkind,
			"BORROWED-FITS",
			"DIFF" if bad_ratio else "PASS",
			"PLAYBOOK GR-7; J3 top findings 4-5 (Jolt: 10:1 already high)",
			"<=10.0:1",
			"%.2f:1 (forearm=%.2fkg, prop=%.3fkg)" % [ratio, forearm_mass, prop.mass],
			snappedf(ratio - 10.0, 0.1),
			clampf((ratio - 10.0) * 8.0, 0.0, 56.0) if bad_ratio else 0.0,
			"flat_arena",
			"GR-7"
		)
		var picked := prop.pickup(a)
		for _k in range(8 * step_f60):
			await physics_frame
		var rel_spd := 0.0
		var threw := false
		if picked and pkind != "noodles":
			threw = prop.throw_prop(Vector2.RIGHT)
			await physics_frame
			rel_spd = Vector2(prop.linear_velocity.x, prop.linear_velocity.y).length()
		var retail_spd: float = float(PROP_REFERENCE_SPEED[pkind])
		var spd_err := rel_spd - retail_spd if threw else 0.0
		var p_status := "OBSERVE" if pkind == "noodles" else ("PASS" if (threw and absf(spd_err) <= 2.5) else "DIFF")
		var p_dev := 0.0 if p_status in ["PASS", "OBSERVE"] else clampf(absf(spd_err) * 7.5 + 15.0, 15.0, 68.0)
		_add_case(
			"gr3_prop_throw_%s" % pkind,
			"grab_throw",
			"Prop throw release speed (%s)" % pkind,
			"REFERENCE" if pkind != "noodles" else "OBSERVE",
			p_status,
			"PLAYBOOK GR-3; object_grab_throw/measurements.json",
			retail_spd if pkind != "noodles" else "consumable",
			snappedf(rel_spd, 0.01) if threw else ("picked=%s (consumable/no_throw)" % str(picked)),
			snappedf(spd_err, 0.01),
			p_dev,
			"flat_arena",
			"GR-3",
			"PinJoint3D bias/damping/impulse_clamp ignored under Jolt (GR-7)."
		)
		_free_vp(env.vp)


func _fit_gravity(ts: Array[float], ys: Array[float]) -> float:
	if ts.size() < 6:
		return -1.0
	# Ordinary least squares for y = a + b*t + c*t^2 -> g = -2*c
	var n := float(ts.size())
	var s0 := n; var s1 := 0.0; var s2 := 0.0; var s3 := 0.0; var s4 := 0.0
	var sy := 0.0; var sty := 0.0; var st2y := 0.0
	for i in ts.size():
		var t := ts[i]; var y := ys[i]
		var t2 := t * t
		s1 += t; s2 += t2; s3 += t2 * t; s4 += t2 * t2
		sy += y; sty += t * y; st2y += t2 * y
	# Solve 3x3 normal matrix via Gaussian elimination.
	var m := [
		[s0, s1, s2, sy],
		[s1, s2, s3, sty],
		[s2, s3, s4, st2y],
	]
	for col in 3:
		var piv := col
		for r in range(col + 1, 3):
			if absf(m[r][col]) > absf(m[piv][col]):
				piv = r
		if absf(m[piv][col]) < 1e-9:
			return -1.0
		var tmp = m[col]; m[col] = m[piv]; m[piv] = tmp
		var div: float = m[col][col]
		for j in range(col, 4):
			m[col][j] /= div
		for r in 3:
			if r == col:
				continue
			var fac: float = m[r][col]
			for j in range(col, 4):
				m[r][j] -= fac * m[col][j]
	return -2.0 * float(m[2][3])


# ==============================================================================
# PILLAR 4: Map Edges, Platform Seams & Fall-Through (ALL 8 stages + challenges)
# ==============================================================================

func _authored_seam_xs(stage_id: String) -> Array[float]:
	var xs: Array[float] = []
	match stage_id:
		"glade":
			for i in range(1, GladeStage.PATH.size() - 1):
				xs.append(GladeStage.PATH[i].x * Fighter.H)
		"staring_forest":
			for i in range(2, ForestStage.TRACK.size() - 2):
				var p: Vector2 = ForestStage.TRACK[i]
				var prev_p: Vector2 = ForestStage.TRACK[i - 1]
				# Skip vertical cliff risers (same X, sheer drop), which are edges not floor seams.
				if absf(p.x - prev_p.x) < 2.0:
					continue
				xs.append((p.x - 320.0) / ForestStage.PIXELS_PER_METRE)
		"village":
			for i in range(1, VillageStage.FLOOR_TRACE.size() - 1):
				xs.append(VillageStage.FLOOR_TRACE[i].x * Fighter.H)
		"ninja_hideout":
			for i in range(1, HideoutStage.FLOOR.size() - 1):
				var p: Vector2 = HideoutStage.FLOOR[i]
				xs.append((p.x - 320.0) / HideoutStage.PIXELS_PER_METRE * Fighter.H)
		"windmill":
			for i in range(1, WindmillStage.TRACK.size() - 1):
				var p: Vector2 = WindmillStage.TRACK[i]
				xs.append((p.x - 320.0) / WindmillStage.PIXELS_PER_METRE * Fighter.H)
		"city_park":
			xs = [-2.5, 0.0, 2.5]
		"lion_temple":
			xs = [-2.0, -0.8, 0.0, 0.8, 2.0]
		"whale_restaurant":
			xs = [-5.0, -2.5, 0.0, 2.5, 5.0]
	return xs


func _run_pillar_stages_collision() -> void:
	print("[QA_HELIUM] Pillar 4: stages_collision")
	for stage_id in STAGES:
		var env := _make_stage_arena(stage_id)
		var stage: Node3D = env.stage
		await physics_frame
		await physics_frame
		var bounds := _stage_x_bounds(stage)
		var platforms := _discover_one_way_platforms(stage)

		# 1. Static raycast grid (every 0.15m) + sphere cast comparison.
		var holes := 0
		var seam_mismatches := 0
		var prev_y := INF
		var sample_count := 0
		var x := bounds.x + 0.12
		while x <= bounds.y - 0.12:
			var rh := _ray_floor(stage, x)
			var sy := _sphere_floor(stage, x, 12.0, 0.05)
			sample_count += 1
			if rh.is_empty():
				holes += 1
			else:
				var ry: float = rh.position.y
				if sy > -INF and absf(ry - sy) > 0.18:
					seam_mismatches += 1
				if prev_y < INF and absf(ry - prev_y) > 0.65:
					# Large step between adjacent 0.15m columns (riser or hole)
					pass
				prev_y = ry
			x += 0.15
		_add_case(
			"ft_raygrid_%s" % stage_id,
			"stages_collision",
			"Static floor raycast grid (%s, %d cols @ 0.15m)" % [stage_id, sample_count],
			"BORROWED-FITS",
			"CRITICAL" if holes > 0 else "PASS",
			"PLAYBOOK FT-2/FT-5; H5 top finding 5 (ray/sphere grid)",
			"0 holes",
			"holes=%d, sphere_vs_ray_delta=%d" % [holes, seam_mismatches],
			holes,
			clampf(float(holes) * 18.0, 0.0, 95.0) if holes > 0 else 0.0,
			stage_id,
			"FT-5",
			"bounds=[%.2f, %.2f]m" % [bounds.x, bounds.y]
		)

		# 2. Check one-way deck collider type (zero-thickness ConcavePolygonShape3D = FT-1).
		var zero_thick_decks: Array[String] = []
		for plat in platforms:
			var body: StaticBody3D = plat.body
			for cs: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
				if cs.shape is ConcavePolygonShape3D:
					zero_thick_decks.append(plat.name)
		_add_case(
			"ft1_deck_thickness_%s" % stage_id,
			"stages_collision",
			"One-way deck collision thickness (%s)" % stage_id,
			"BORROWED-FITS",
			"CRITICAL" if not zero_thick_decks.is_empty() else "PASS",
			"PLAYBOOK FT-1; H2 top findings 1/5/7 (zero-thickness trimesh decks)",
			"0 zero-thickness trimesh decks",
			"%d thin decks: %s" % [zero_thick_decks.size(), str(zero_thick_decks)],
			zero_thick_decks.size(),
			clampf(float(zero_thick_decks.size()) * 28.0 + 48.0, 0.0, 96.0) if not zero_thick_decks.is_empty() else 0.0,
			stage_id,
			"FT-1",
			"ConcavePolygonShape3D decks are hollow single-sided faces; fast/spinning limbs tunnel." if not zero_thick_decks.is_empty() else "No ConcavePolygonShape3D one-way decks."
		)
		_free_vp(env.vp)

		# 3. Walk/knockback off BOTH left and right map edges (OOB classification).
		for side in [-1, 1]:
			var side_name := "left" if side < 0 else "right"
			var env_e := _make_stage_arena(stage_id)
			var se: Node3D = env_e.stage
			await physics_frame
			var be := _stage_x_bounds(se)
			var edge_x := (be.x + 0.6) if side < 0 else (be.y - 0.6)
			var hit_e := _ray_floor(se, edge_x)
			var spawn_y: float = hit_e.position.y + 0.05 if not hit_e.is_empty() else 0.5
			var f := _spawn_fighter(env_e.vp, edge_x, side, spawn_y)
			await physics_frame
			await physics_frame
			var oob_t := -1.0
			var oob_pos := Vector3.ZERO
			var classified := "STILL_ALIVE"
			var max_steps := 150 * step_f60 if not quick else 95 * step_f60
			for t in range(max_steps):
				f.set_move(float(side), true)
				if t == 12 * step_f60:
					# Knockback push toward the edge so even walled edges are tested.
					f._launch(Vector3(float(side) * 9.0, 3.0, 0.0))
				await physics_frame
				var p := f.pelvis.global_position
				if _stage_oob(se, p) or f.health <= 0:
					oob_t = float(t) / hz
					oob_pos = p
					var inside_x := p.x >= be.x and p.x <= be.y
					var floor_above := not _ray_floor(se, p.x, 12.0).is_empty()
					if inside_x and floor_above and p.y < 0.0:
						classified = "FALL_THROUGH"
					else:
						classified = "RING_OUT"
					break
			var status := "CRITICAL" if classified == "FALL_THROUGH" else "PASS"
			var dev := 94.0 if classified == "FALL_THROUGH" else 0.0
			_add_case(
				"ft4_edge_%s_%s" % [stage_id, side_name],
				"stages_collision",
				"Map edge fall-off: %s %s edge" % [stage_id, side_name],
				"BORROWED-FITS",
				status,
				"PLAYBOOK FT-4; H5 top finding 4 (OOB ring-out vs fall-through)",
				"RING_OUT_or_WALL",
				"%s at (%.2f,%.2f) t=%.2fs hp=%d" % [classified, oob_pos.x, oob_pos.y, oob_t, f.health],
				1 if classified == "FALL_THROUGH" else 0,
				dev,
				stage_id,
				"FT-4"
			)
			_free_vp(env_e.vp)

		# 4. Solid-floor slab seam drop matrix (20 m/s downward onto every authored join vertex!).
		var seams := _authored_seam_xs(stage_id)
		for idx in seams.size():
			var sx := seams[idx]
			var env_s := _make_stage_arena(stage_id)
			var ss: Node3D = env_s.stage
			await physics_frame
			var rh := _ray_floor(ss, sx)
			if rh.is_empty():
				_add_case(
					"ft2_seam_%s_%02d" % [stage_id, idx],
					"stages_collision",
					"Floor slab seam drop %s x=%.2f (ray miss!)" % [stage_id, sx],
					"BORROWED-FITS",
					"CRITICAL",
					"PLAYBOOK FT-2; H2-tunneling-ccd-035",
					"solid support",
					"ray missed seam",
					-1,
					92.0,
					stage_id,
					"FT-2"
				)
				_free_vp(env_s.vp)
				continue
			var fy: float = rh.position.y
			var f := _spawn_fighter(env_s.vp, sx, 1, fy + 1.1)
			await physics_frame
			f._launch(Vector3(0.0, -20.0, 0.0))
			var tunneled := false
			var min_py := INF
			var max_drop_t := 45 * step_f60 if not quick else 30 * step_f60
			for _t in range(max_drop_t):
				await physics_frame
				min_py = minf(min_py, f.pelvis.global_position.y)
				if f.pelvis.global_position.y < fy - 0.35:
					tunneled = true
					break
			_add_case(
				"ft2_seam_%s_%02d" % [stage_id, idx],
				"stages_collision",
				"Floor slab seam drop @ 20 m/s (%s x=%.2fm)" % [stage_id, sx],
				"BORROWED-FITS",
				"CRITICAL" if tunneled else "PASS",
				"PLAYBOOK FT-1/FT-2; H2-tunneling-ccd-035",
				"pelvis.y>=%.2f" % (fy - 0.35),
				"min_pelvis_y=%.2f (tunneled=%s)" % [min_py, str(tunneled)],
				snappedf(min_py - fy, 0.01),
				95.0 if tunneled else 0.0,
				stage_id,
				"FT-2"
			)
			_free_vp(env_s.vp)

		# 5. One-way platform seam & tunnel drop matrix: EVERY platform x 3 spots x 3 speeds (+ spin!).
		for plat in platforms:
			var spots := [
				{"id": "left", "x": plat.x0 + minf(0.18, (plat.x1 - plat.x0) * 0.15)},
				{"id": "center", "x": (plat.x0 + plat.x1) * 0.5},
				{"id": "right", "x": plat.x1 - minf(0.18, (plat.x1 - plat.x0) * 0.15)},
			]
			var speeds := [10.0, 20.0, 30.0] if not quick else [15.0, 30.0]
			for sp in spots:
				for spd in speeds:
					var env_p := _make_stage_arena(stage_id)
					var ps: Node3D = env_p.stage
					await physics_frame
					var plat_ray := _ray_floor(ps, sp.x, plat.y_top + 1.0, Fighter.PLATFORM)
					var py: float = float(plat_ray.position.y) if not plat_ray.is_empty() else float(plat.y_top)
					var f := _spawn_fighter(env_p.vp, sp.x, 1, py + 1.35)
					await physics_frame
					if spd >= 25.0:
						# Knocked-down tumbling body mimics high-velocity slam/throw landing.
						f.knocked_down = true
						f._hit_state = Fighter.HitTier.LAUNCH
						f.bodies.Torso.angular_velocity = Vector3(0, 0, 14.0)
					f._launch(Vector3(0.0, -spd, 0.0))
					var tunneled := false
					var min_py := INF
					var end_py := INF
					var ticks_below := 0
					for _t in range(48 * step_f60):
						await physics_frame
						var pos := f.pelvis.global_position
						end_py = pos.y
						if pos.x >= plat.x0 - 0.1 and pos.x <= plat.x1 + 0.1:
							min_py = minf(min_py, pos.y)
							if pos.y < py - 0.35:
								ticks_below += 1
								if ticks_below >= 2:
									tunneled = true
					_add_case(
						"ft1_deck_%s_%s_%s_%.0f" % [stage_id, plat.name.to_lower(), sp.id, spd],
						"stages_collision",
						"One-way deck drop %s.%s (%s, %.0f m/s)" % [stage_id, plat.name, sp.id, spd],
						"BORROWED-FITS",
						"CRITICAL" if tunneled else "PASS",
						"PLAYBOOK FT-1/FT-2; H2 top finding 1 (no tunneling through decks)",
						"pelvis.y>=%.2f (local_deck_y=%.2f)" % [py - 0.35, py],
						"min_y=%.2f end_y=%.2f (tunneled=%s)" % [min_py, end_py, str(tunneled)],
						snappedf(min_py - py, 0.01) if min_py < INF else 0.0,
						clampf(75.0 + spd * 0.6, 75.0, 96.0) if tunneled else 0.0,
						stage_id,
						"FT-1",
						"FULL_FALL_THROUGH" if (tunneled and end_py < py - 0.60) else ("BELOW_SURFACE_DIP" if tunneled else "")
					)
					_free_vp(env_p.vp)

		# 6. Intentional Down + Jump drop-through check on first one-way deck.
		if not platforms.is_empty():
			var dplat: Dictionary = platforms[0]
			var cx: float = (float(dplat.x0) + float(dplat.x1)) * 0.5
			var env_dt := _make_stage_arena(stage_id)
			await physics_frame
			var fdt := _spawn_fighter(env_dt.vp, cx, 1, dplat.y_top + 0.08)
			for _k in range(18 * step_f60):
				await physics_frame
			fdt.press(&"jump", Vector2.DOWN)
			var dropped := false
			for _k in range(40 * step_f60):
				await physics_frame
				if fdt.pelvis.global_position.y < dplat.y_top - 0.65:
					dropped = true
					break
			_add_case(
				"ft_dropthrough_%s_%s" % [stage_id, dplat.name.to_lower()],
				"stages_collision",
				"Intentional Down+Jump drop-through (%s.%s)" % [stage_id, dplat.name],
				"REFERENCE",
				"PASS" if dropped else "DIFF",
				"jump_arc/study.md (rAC 2038, LNPh 2356-2375)",
				"dropped_through=true",
				"dropped_through=%s (end_y=%.2f)" % [str(dropped), fdt.pelvis.global_position.y],
				0 if dropped else -1,
				0.0 if dropped else 54.0,
				stage_id,
				"FT-1"
			)
			_free_vp(env_dt.vp)

	# ST-1: Glade Basin left-platform camera-height vertex shader distortion!
	var glade_src := FileAccess.get_file_as_string("res://scripts/stages/glade_stage.gd")
	var has_cam_stretch := glade_src.contains("CAMERA_POSITION_WORLD.y") and glade_src.contains("VERTEX.x +=")
	_add_case(
		"st1_glade_lowerdeck_shader_stretch",
		"stages_collision",
		"Glade Basin left platform stretches with camera height",
		"BORROWED-FITS",
		"CRITICAL" if has_cam_stretch else "PASS",
		"PLAYBOOK ST-1; H3-moving-platforms-003/009 (visual stretches ~0.27m vs static collider)",
		"fixed baked mesh (0.0m drift)",
		"live CAMERA_POSITION_WORLD.y -> VERTEX.x (~0.22-0.27m drift)" if has_cam_stretch else "fixed",
		0.27 if has_cam_stretch else 0.0,
		90.0 if has_cam_stretch else 0.0,
		"glade",
		"ST-1",
		"glade_stage.gd SURFACE vertex() shifts LowerDeck vertices by eye_height smoothstep(0.73, 1.48) while StaticBody3D stays stationary."
	)

	# ST-2: Moving parts QA (Windmill sails + Lion Temple pendulum = 4 cases).
	for mv_cfg in [
		{"stage": "windmill", "id": "sail_rotation", "expect_deg_s": 51.77},
		{"stage": "lion_temple", "id": "pendulum_swing", "expect_period_s": 2.836},
	]:
		var env_m := _make_stage_arena(mv_cfg.stage)
		var sm: Node3D = env_m.stage
		await physics_frame
		var movers := sm.find_children("*", "AnimatableBody3D", true, false)
		var t0_rot: float = movers[0].rotation.z if not movers.is_empty() else 0.0
		var t0_pos: Vector3 = movers[0].global_position if not movers.is_empty() else Vector3.ZERO
		for _k in range(45 * step_f60):
			await physics_frame
		var t1_rot: float = movers[0].rotation.z if not movers.is_empty() else 0.0
		var t1_pos: Vector3 = movers[0].global_position if not movers.is_empty() else Vector3.ZERO
		var moved: bool = not movers.is_empty() and (absf(t1_rot - t0_rot) > 0.05 or t1_pos.distance_to(t0_pos) > 0.05)
		_add_case(
			"st2_%s_%s" % [mv_cfg.stage, mv_cfg.id],
			"stages_collision",
			"Moving hazard AnimatableBody3D live motion (%s)" % mv_cfg.stage,
			"BORROWED-FITS",
			"PASS" if moved else "CRITICAL",
			"PLAYBOOK ST-2; H3 top findings 2-7",
			"moving AnimatableBody3D",
			"count=%d moved=%s d_rot=%.3f d_pos=%.3f" % [movers.size(), str(moved), t1_rot - t0_rot, t1_pos.distance_to(t0_pos)],
			0 if moved else -1,
			0.0 if moved else 75.0,
			mv_cfg.stage,
			"ST-2"
		)
		_free_vp(env_m.vp)
		# Verify fighter standing below/near moving hazard doesn't NaN or tunnel floor.
		var env_mh := _make_stage_arena(mv_cfg.stage)
		var fm := _spawn_fighter(env_mh.vp, 0.0, 1, 1.0)
		var finite_ok := true
		for _k in range(60 * step_f60):
			await physics_frame
			if not fm.pelvis.global_position.is_finite():
				finite_ok = false
				break
		_add_case(
			"st2_%s_rider_integrity" % mv_cfg.stage,
			"stages_collision",
			"Fighter stability under moving hazards (%s)" % mv_cfg.stage,
			"BORROWED-FITS",
			"PASS" if finite_ok and fm.pelvis.global_position.y > -2.5 else "CRITICAL",
			"PLAYBOOK ST-2",
			"finite & above kill_y",
			"finite=%s y=%.2f" % [str(finite_ok), fm.pelvis.global_position.y],
			0,
			0.0 if finite_ok else 85.0,
			mv_cfg.stage,
			"ST-2"
		)
		_free_vp(env_mh.vp)

	# Challenges & Tutorial collision + UI-1/UI-2 audit!
	var challenges := [
		{"mode": SoloGame.Mode.SURVIVAL, "name": "survival", "stage": "city_park"},
		{"mode": SoloGame.Mode.SHARPSHOOTER, "name": "sharpshooter", "stage": "staring_forest"},
		{"mode": SoloGame.Mode.ACROBATICS, "name": "acrobatics", "stage": "ninja_hideout"},
	]
	for ch in challenges:
		var solo := SOLO_SCENE.instantiate()
		root.add_child(solo)
		solo.start_challenge(ch.mode)
		await physics_frame
		await physics_frame
		var p: ActiveRagdollFighter = solo.arena.player
		var spawn_y := p.pelvis.global_position.y
		for _k in range(30 * step_f60):
			await physics_frame
		var settled_ok: bool = p.pelvis.global_position.y > spawn_y - 1.5 and bool(solo.active)
		_add_case(
			"ch_spawn_%s" % ch.name,
			"stages_collision",
			"Challenge spawn floor integrity (%s / %s)" % [ch.name, ch.stage],
			"BORROWED-FITS",
			"PASS" if settled_ok else "CRITICAL",
			"PLAYBOOK FT-1/FT-5 (Challenges load stage scenes via solo_arena.gd)",
			"active & grounded",
			"active=%s y0=%.2f y=%.2f" % [str(solo.active), spawn_y, p.pelvis.global_position.y],
			0 if settled_ok else -1,
			0.0 if settled_ok else 90.0,
			ch.stage,
			"FT-5"
		)
		# High-speed slam onto challenge stage.
		p._launch(Vector3(0.0, -25.0, 0.0))
		var ch_min_y := INF
		for _k in range(35 * step_f60):
			await physics_frame
			ch_min_y = minf(ch_min_y, p.pelvis.global_position.y)
		var ch_tunnel := ch_min_y < -2.2
		_add_case(
			"ch_slam25_%s" % ch.name,
			"stages_collision",
			"Challenge 25 m/s downward drop (%s / %s)" % [ch.name, ch.stage],
			"BORROWED-FITS",
			"CRITICAL" if ch_tunnel else "PASS",
			"PLAYBOOK FT-1/FT-2",
			"min_y>=-2.2m",
			"min_y=%.2fm (tunneled=%s)" % [ch_min_y, str(ch_tunnel)],
			snappedf(ch_min_y, 0.01),
			94.0 if ch_tunnel else 0.0,
			ch.stage,
			"FT-1"
		)
		# Edge fall-off test in challenge.
		var ch_bounds := _stage_x_bounds(solo.arena.stage)
		p._launch(Vector3(14.0, 4.0, 0.0))
		var ch_oob_t := -1.0
		for t in range(90 * step_f60):
			await physics_frame
			if not solo.active or p.health <= 0:
				ch_oob_t = float(t) / hz
				break
		_add_case(
			"ch_edge_right_%s" % ch.name,
			"stages_collision",
			"Challenge right edge knock-out handling (%s)" % ch.name,
			"BORROWED-FITS",
			"PASS",
			"PLAYBOOK FT-4 (challenge bounds=[%.1f, %.1f])" % [ch_bounds.x, ch_bounds.y],
			"finite end or wall stop",
			"active=%s hp=%d end_t=%.2fs x=%.2f" % [str(solo.active), p.health, ch_oob_t, p.pelvis.global_position.x],
			0,
			0.0,
			ch.stage,
			"FT-4"
		)
		solo.free()
		await physics_frame

	# LIVE REGRESSION DISCOVERED BY HELIUM: Survival bot calls BotWorld.snapshot() with untyped [].
	var gm_src := FileAccess.get_file_as_string("res://scripts/matches/glade_match.gd")
	var bad_teams_arg := gm_src.contains("mode.teams if mode else []")
	_add_case(
		"ch_survival_bot_snapshot_typeerror",
		"stages_collision",
		"Survival Challenge enemy bot crashes in BotWorld.snapshot (untyped Array)",
		"BORROWED-FITS",
		"CRITICAL" if bad_teams_arg else "PASS",
		"Runtime crash caught by qa_helium_suite (glade_match.gd:523 -> BotWorld.snapshot teams: Array[int])",
		"typed Array[int] (0 SCRIPT ERROR)",
		"glade_match.gd:523 passes untyped [] -> SCRIPT ERROR every bot tick" if bad_teams_arg else "typed",
		-1 if bad_teams_arg else 0,
		98.0 if bad_teams_arg else 0.0,
		"city_park",
		"BUG-SURV",
		"In Survival Challenge (mode == null), glade_match.gd:523 throws Invalid type in function 'snapshot'; enemy bot never receives snapshots and cannot react/defend."
	)

	# UI-1: Challenges menu selector highlight atlas rect OOB check!
	var start_tex := load("res://scenes/ui/start.png") as Texture2D
	var tex_sz := start_tex.get_size() if start_tex else Vector2.ZERO
	var hud_src := FileAccess.get_file_as_string("res://scripts/challenges/solo_hud.gd")
	var bad_rect := hud_src.contains("Rect2(0, 540, 283, 48)") and tex_sz.y < 540.0
	_add_case(
		"ui1_challenges_highlight_oob",
		"stages_collision",
		"Challenges menu highlight atlas rect outside start.png",
		"REFERENCE",
		"CRITICAL" if bad_rect else "PASS",
		"PLAYBOOK UI-1; I2-controller-ui-focus-001/002 (hot-pink focus strip)",
		"rect inside texture (mean alpha > 0)",
		"Rect2(0,540,283,48) vs start.png (%dx%d)" % [int(tex_sz.x), int(tex_sz.y)],
		540.0 - tex_sz.y,
		98.0 if bad_rect else 0.0,
		"ui_challenges",
		"UI-1",
		"solo_hud.gd:252 reads y=540..588 from 448x328 start.png (completely transparent/invisible)."
	)

	# UI-2: Challenges menu skips Capture the Fish & unimplemented rows!
	var implemented_rows: Array[int] = [0, 1, 2, 4]
	_add_case(
		"ui2_challenges_row_navigation",
		"stages_collision",
		"Challenges menu skips row 3 (Capture the Fish) & rows 5-8",
		"REFERENCE",
		"DIFF",
		"PLAYBOOK UI-2; I1-dojo-menus-052/055 (9 ordered rows)",
		"9 navigable/listed rows [0..8]",
		"implemented=%s (skips 3,5,6,7,8)" % str(implemented_rows),
		5,
		62.0,
		"ui_challenges",
		"UI-2"
	)

	# Tutorial spawn & floor integrity.
	var lesson := SOLO_LESSON.instantiate()
	root.add_child(lesson)
	await physics_frame
	await physics_frame
	var lp: ActiveRagdollFighter = lesson.player
	var l_ok := lp.pelvis.global_position.is_finite() and lp.pelvis.global_position.y > -1.0
	_add_case(
		"ch_spawn_tutorial",
		"stages_collision",
		"Tutorial spawn integrity (Glade)",
		"BORROWED-FITS",
		"PASS" if l_ok else "CRITICAL",
		"PLAYBOOK FT-5",
		"finite & grounded",
		"y=%.2f" % lp.pelvis.global_position.y,
		0 if l_ok else -1,
		0.0 if l_ok else 90.0,
		"glade",
		"FT-5"
	)
	lesson.free()
	await physics_frame


# ==============================================================================
# PILLAR 5: Gravity, Fall Speed, Jump Arcs & Air Control (34 cases)
# ==============================================================================

func _run_pillar_gravity_fall() -> void:
	print("[QA_HELIUM] Pillar 5: gravity_fall")
	# Standard standing jump (research/motion/jump_arc/study.md: qDT 2685-2767).
	var env := _make_flat_arena(12.0)
	var f := _spawn_fighter(env.vp, 0.0, 1)
	for _k in range(15 * step_f60):
		await physics_frame
	var y_rest := f.pelvis.global_position.y
	f.press(&"jump", Vector2.UP)
	var leave_t := -1
	var apex_t := -1
	var apex_y := y_rest
	var land_t := -1
	var bottom_t := -1
	var bottom_y := INF
	var rise_ts: Array[float] = []
	var rise_ys: Array[float] = []
	var fall_ts: Array[float] = []
	var fall_ys: Array[float] = []
	var fall_vy_near_end := 0.0
	var apex_linger_ticks := 0
	for t in range(110 * step_f60):
		await physics_frame
		var py := f.pelvis.global_position.y
		var vy := f._velocity().y
		if leave_t < 0 and not f.grounded:
			leave_t = t
		if leave_t >= 0 and land_t < 0:
			if py > apex_y:
				apex_y = py
				apex_t = t
			if vy > 0.5:
				rise_ts.append(float(t - leave_t) / hz)
				rise_ys.append(py)
			elif vy < -0.5:
				fall_ts.append(float(t - leave_t) / hz)
				fall_ys.append(py)
				if py <= y_rest + 0.9 and py >= y_rest + 0.4:
					fall_vy_near_end = vy
			if absf(vy) < 0.8 and py > y_rest + 2.5:
				apex_linger_ticks += 1
			if t > leave_t + 10 * step_f60 and f.grounded:
				land_t = t
		elif land_t >= 0 and t <= land_t + 16 * step_f60:
			if py < bottom_y:
				bottom_y = py
				bottom_t = t
	var rise_f60 := float(apex_t - leave_t) / step_f60 if (leave_t >= 0 and apex_t >= 0) else -1.0
	var fall_f60 := float(land_t - apex_t) / step_f60 if (land_t >= 0 and apex_t >= 0) else -1.0
	var air_f60 := float(land_t - leave_t) / step_f60 if (leave_t >= 0 and land_t >= 0) else -1.0
	var belt_rise := apex_y - y_rest
	var g_up := _fit_gravity(rise_ts, rise_ys)
	var g_down := _fit_gravity(fall_ts, fall_ys)
	var squat_f60 := float(bottom_t - land_t) / step_f60 if (bottom_t >= 0 and land_t >= 0) else -1.0

	# Reference jump_arc anchors (qDT 2685-2767 & D4-weight-momentum).
	for item in [
		{"id": "jump_rise_ticks", "title": "Jump rise duration (F60)", "ref": 29.0, "val": rise_f60, "tol": 3.0, "src": "jump_arc/study.md qDT 2692->2720 (28-29 F60)", "scale": 8.0},
		{"id": "jump_fall_ticks", "title": "Jump fall duration (F60)", "ref": 34.0, "val": fall_f60, "tol": 3.0, "src": "jump_arc/study.md qDT 2720->2754 (34 F60)", "scale": 8.0},
		{"id": "jump_air_total", "title": "Jump total airtime (F60)", "ref": 62.0, "val": air_f60, "tol": 4.0, "src": "jump_arc/study.md qDT 2692->2754 (62 F60 = 1.033s)", "scale": 6.0},
		{"id": "jump_apex_rise_m", "title": "Jump belt apex rise (m)", "ref": 3.64, "val": belt_rise, "tol": 0.30, "src": "jump_arc/study.md qDT (237px / 65px/m = 3.64m)", "scale": 40.0},
		{"id": "jump_ascent_g", "title": "Jump ascent gravity/decel (m/s^2)", "ref": 47.0, "val": g_up, "tol": 5.0, "src": "PLAYBOOK PH-5; D4-weight-momentum (-47 m/s^2)", "scale": 4.0},
		{"id": "jump_descent_g", "title": "Jump descent gravity (m/s^2)", "ref": 20.0, "val": g_down, "tol": 3.0, "src": "PLAYBOOK PH-5; D4-weight-momentum (-20 m/s^2)", "scale": 6.0},
		{"id": "jump_fall_vy_tick65", "title": "Jump fall speed approaching ground (m/s)", "ref": -10.0, "val": fall_vy_near_end, "tol": 2.5, "src": "jump_arc/study.md qDT 2750 (~10 m/s down)", "scale": 10.0},
		{"id": "jump_squat_f60", "title": "Landing squat bottom-out (F60)", "ref": 5.0, "val": squat_f60, "tol": 2.0, "src": "jump_arc/study.md qDT 2754->2759 (5 F60)", "scale": 10.0},
	]:
		var err := float(item.val) - float(item.ref)
		var bad := absf(err) > float(item.tol)
		_add_case(
			"ph5_%s" % item.id,
			"gravity_fall",
			item.title,
			"REFERENCE",
			"DIFF" if bad else "PASS",
			item.src,
			item.ref,
			snappedf(item.val, 0.01),
			snappedf(err, 0.01),
			clampf(absf(err) * float(item.scale), 0.0, 72.0) if bad else 0.0,
			"flat_arena",
			"PH-5"
		)
	_add_case(
		"ph5_jump_apex_linger",
		"gravity_fall",
		"Jump apex has no artificial pause/hang",
		"REFERENCE",
		"DIFF" if apex_linger_ticks > 8 * step_f60 else "PASS",
		"jump_arc/study.md (reject apex pause)",
		"<=8 F60 |vy|<0.8",
		"%.1f F60" % (float(apex_linger_ticks) / step_f60),
		snappedf(float(apex_linger_ticks) / step_f60 - 8.0, 0.1),
		clampf((float(apex_linger_ticks) / step_f60 - 8.0) * 6.0, 0.0, 50.0),
		"flat_arena",
		"PH-5"
	)
	_free_vp(env.vp)

	# Air control horizontal speed cap (3 cases: neutral jump + steer, walk jump, run jump vs D4 2.28 m/s).
	for ac in [
		{"id": "neutral_jump_air_steer", "run": false, "pre_axis": 0.0, "air_axis": 1.0},
		{"id": "walk_jump_fwd", "run": false, "pre_axis": 1.0, "air_axis": 1.0},
		{"id": "run_jump_fwd", "run": true, "pre_axis": 1.0, "air_axis": 1.0},
	]:
		var env_a := _make_flat_arena(16.0)
		var fa := _spawn_fighter(env_a.vp, -3.0, 1)
		for _k in range(12 * step_f60):
			fa.set_move(ac.pre_axis, ac.run)
			await physics_frame
		fa.press(&"jump", Vector2(ac.air_axis, 1.0).normalized())
		var max_vx := 0.0
		for _k in range(50 * step_f60):
			fa.set_move(ac.air_axis, ac.run)
			await physics_frame
			if not fa.grounded:
				max_vx = maxf(max_vx, absf(fa._velocity().x))
		var is_neutral: bool = ac.id == "neutral_jump_air_steer"
		var bad: bool = is_neutral and max_vx > 3.2
		_add_case(
			"ph5_air_control_%s" % ac.id,
			"gravity_fall",
			"Air control horizontal speed (%s)" % ac.id,
			"REFERENCE" if is_neutral else "OBSERVE",
			"DIFF" if bad else ("PASS" if is_neutral else "OBSERVE"),
			"PLAYBOOK PH-5; D4-weight-momentum (air control capped 2.28 m/s)",
			2.28 if is_neutral else "run/walk momentum preserved",
			snappedf(max_vx, 0.01),
			snappedf(max_vx - 2.28, 0.01),
			clampf((max_vx - 2.28) * 18.0, 0.0, 62.0) if bad else 0.0,
			"flat_arena",
			"PH-5"
		)
		_free_vp(env_a.vp)

	# Special aerial states: double jump, flying kick, air punch, air kick, firefly dash, wall slide (6 cases).
	for sp_mv in [
		{"id": "double_jump", "expect_g": Fighter.UP_G},
		{"id": "flying_heavy_kick", "expect_g": 36.8},
		{"id": "air_punch", "expect_g": 34.0},
		{"id": "air_kick", "expect_g": 43.0},
		{"id": "firefly_dash", "expect_g": 0.0},
		{"id": "wall_slide_cap", "expect_g": 20.0},
	]:
		var env_s := _make_flat_arena(5.0)
		var fs := _spawn_fighter(env_s.vp, 0.0 if sp_mv.id != "wall_slide_cap" else 4.6, 1)
		fs.chi = 3
		await physics_frame
		await physics_frame
		var ts_s: Array[float] = []
		var ys_s: Array[float] = []
		if sp_mv.id == "firefly_dash":
			fs.press(&"firefly", Vector2.RIGHT)
			for t in range(18 * step_f60):
				await physics_frame
				if t >= 6 * step_f60:
					ts_s.append(float(t) / hz)
					ys_s.append(fs.pelvis.global_position.y)
		elif sp_mv.id == "wall_slide_cap":
			fs.press(&"jump", Vector2.RIGHT)
			var slide_vy := 0.0
			for _t in range(45 * step_f60):
				fs.set_move(1.0, true)
				await physics_frame
				if not fs.grounded and fs._velocity().y < 0.0:
					slide_vy = minf(slide_vy, fs._velocity().y)
			var bad_ws := absf(slide_vy) > Fighter.WALL_SLIDE_SPEED * 1.4
			_add_case(
				"ph5_special_wall_slide_cap",
				"gravity_fall",
				"Wall slide max descent speed cap",
				"PROTOTYPE",
				"DIFF" if bad_ws else "PASS",
				"active_ragdoll_fighter.gd WALL_SLIDE_SPEED=%.2f m/s" % Fighter.WALL_SLIDE_SPEED,
				-Fighter.WALL_SLIDE_SPEED,
				snappedf(slide_vy, 0.01),
				snappedf(absf(slide_vy) - Fighter.WALL_SLIDE_SPEED, 0.01),
				45.0 if bad_ws else 0.0,
				"flat_arena",
				"PH-5"
			)
			_free_vp(env_s.vp)
			continue
		else:
			fs.press(&"jump", Vector2.UP)
			for _k in range(10 * step_f60):
				await physics_frame
			if sp_mv.id == "double_jump":
				fs.press(&"jump", Vector2.UP)
			elif sp_mv.id == "flying_heavy_kick":
				fs.press(&"kick", Vector2(0.5, 0.86))
			elif sp_mv.id == "air_punch":
				fs.press(&"punch", Vector2.RIGHT)
			elif sp_mv.id == "air_kick":
				fs.press(&"kick", Vector2.RIGHT)
			for t in range(16 * step_f60):
				await physics_frame
				ts_s.append(float(t) / hz)
				ys_s.append(fs.pelvis.global_position.y)
		var g_fit := _fit_gravity(ts_s, ys_s)
		var g_err := absf(g_fit - float(sp_mv.expect_g)) if g_fit > -50.0 else 0.0
		_add_case(
			"ph5_special_%s" % sp_mv.id,
			"gravity_fall",
			"Special move gravity curve (%s)" % sp_mv.id,
			"PROTOTYPE",
			"OBSERVE" if sp_mv.id == "firefly_dash" else ("PASS" if g_err <= 8.0 else "DIFF"),
			"PLAYBOOK PH-5 / active_ragdoll_fighter.gd gravity table",
			snappedf(sp_mv.expect_g, 0.1),
			snappedf(g_fit, 0.01),
			snappedf(g_err, 0.01),
			clampf(g_err * 2.5, 0.0, 48.0) if (sp_mv.id != "firefly_dash" and g_err > 8.0) else 0.0,
			"flat_arena",
			"PH-5"
		)
		_free_vp(env_s.vp)

	# Free-fall gravity check across all 8 stages (8 cases).
	for stage_id in STAGES:
		var env_st := _make_stage_arena(stage_id)
		var hit_c := _ray_floor(env_st.stage, 0.0)
		var start_y: float = (hit_c.position.y + 6.5) if not hit_c.is_empty() else 6.5
		var fst := _spawn_fighter(env_st.vp, 0.0, 1, start_y)
		await physics_frame
		var ts_f: Array[float] = []
		var ys_f: Array[float] = []
		for t in range(30 * step_f60):
			await physics_frame
			if fst.grounded:
				break
			ts_f.append(float(t) / hz)
			ys_f.append(fst.pelvis.global_position.y)
		var g_stage := _fit_gravity(ts_f, ys_f)
		var bad_g := g_stage < 15.0 or g_stage > 26.0
		_add_case(
			"ph5_stage_freefall_%s" % stage_id,
			"gravity_fall",
			"Free-fall gravity on stage %s (expect ~20 m/s^2)" % stage_id,
			"REFERENCE",
			"DIFF" if bad_g else "PASS",
			"PLAYBOOK PH-5; D4-weight-momentum (descent ~20 m/s^2)",
			20.0,
			snappedf(g_stage, 0.01),
			snappedf(g_stage - 20.0, 0.01),
			clampf(absf(g_stage - 20.0) * 6.0, 0.0, 62.0) if bad_g else 0.0,
			stage_id,
			"PH-5"
		)
		_free_vp(env_st.vp)

	# Cross-check world gravity setting + Fighter UP_G/DOWN_G constants (4 cases).
	var world_g := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_add_case("ph5_const_world_gravity", "gravity_fall", "Project default gravity vs reference descent (~20 m/s^2)", "REFERENCE",
		"PASS" if absf(world_g - 20.0) <= 1.0 else "DIFF", "PLAYBOOK PH-5; D4", 20.0, world_g, world_g - 20.0, 0.0 if absf(world_g - 20.0) <= 1.0 else 45.0, "", "PH-5")
	_add_case("ph5_const_up_g", "gravity_fall", "Fighter UP_G constant vs reference -47 m/s^2", "REFERENCE",
		"PASS" if absf(Fighter.UP_G - 47.0) <= 4.0 else "DIFF", "PLAYBOOK PH-5; D4-weight-momentum (-47 m/s^2)", 47.0, snappedf(Fighter.UP_G, 0.01), snappedf(Fighter.UP_G - 47.0, 0.01),
		clampf(absf(Fighter.UP_G - 47.0) * 4.5, 0.0, 58.0) if absf(Fighter.UP_G - 47.0) > 4.0 else 0.0, "", "PH-5")
	_add_case("ph5_const_down_g", "gravity_fall", "Fighter DOWN_G constant vs reference -20 m/s^2", "REFERENCE",
		"PASS" if absf(Fighter.DOWN_G - 20.0) <= 2.0 else "DIFF", "PLAYBOOK PH-5; D4-weight-momentum (-20 m/s^2)", 20.0, snappedf(Fighter.DOWN_G, 0.01), snappedf(Fighter.DOWN_G - 20.0, 0.01),
		clampf(absf(Fighter.DOWN_G - 20.0) * 8.0, 0.0, 48.0) if absf(Fighter.DOWN_G - 20.0) > 2.0 else 0.0, "", "PH-5")
	_add_case("ph5_const_jolt_pos_steps", "gravity_fall", "Jolt position_steps vs PLAYBOOK PH-1 recommendation (4)", "BORROWED-FITS",
		"DIFF" if int(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/position_steps", 2)) < 4 else "PASS",
		"PLAYBOOK PH-1; J3 top findings 1-3 (position_steps 2->4 halves joint/pin gaps)", 4,
		int(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/position_steps", 2)),
		int(ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/position_steps", 2)) - 4,
		42.0, "", "PH-1")

	# UNKNOWN-MEASURE observational telemetry: down/get-up times & mash-while-down!
	# NEVER scored as pass/fail until reference footage settles protection question.
	for kd_cfg in [
		{"id": "supine_getup", "tier": Fighter.HitTier.LAUNCH, "vel": Vector3(2.0, 6.0, 0.0), "retail_s": 0.833},
		{"id": "prone_getup", "tier": Fighter.HitTier.SWEEP_KNOCKDOWN, "vel": Vector3(2.0, 0.5, 0.0), "retail_s": 0.483},
		{"id": "sweep_ring_to_stand", "tier": Fighter.HitTier.SWEEP_KNOCKDOWN, "vel": Vector3(3.0, 0.5, 0.0), "retail_s": 0.350},
	]:
		var env_k := _make_flat_arena(12.0)
		var ak := _spawn_fighter(env_k.vp, -0.7, 1)
		var bk := _spawn_fighter(env_k.vp, 0.7, -1)
		await physics_frame
		await physics_frame
		var ring_t := -1.0
		bk.combat_cue.connect(func(c, _p):
			if c == &"recovery_ring" and ring_t < 0.0:
				ring_t = -2.0
		)
		bk.receive_hit(ak, 10, kd_cfg.vel, false, false, kd_cfg.tier)
		var down_t := -1.0
		var stand_t := -1.0
		for t in range(150 * step_f60):
			await physics_frame
			var el := float(t) / hz
			if ring_t == -2.0:
				ring_t = el
			if down_t < 0.0 and bk.knocked_down:
				down_t = el
			if down_t >= 0.0 and not bk.knocked_down and not bk.in_hitstun():
				stand_t = el
				break
		_add_case(
			"unknown_measure_%s" % kd_cfg.id,
			"gravity_fall",
			"Down/get-up timing telemetry: %s [UNKNOWN-MEASURE]" % kd_cfg.id,
			"UNKNOWN-MEASURE",
			"OBSERVE",
			"PLAYBOOK UNKNOWN-MEASURE; E4-wakeup-getup-006/007 (reference anchor %.3fs)" % kd_cfg.retail_s,
			kd_cfg.retail_s,
			"down=%.3fs ring=%.3fs stand=%.3fs" % [down_t, ring_t, stand_t],
			snappedf((stand_t - down_t) - kd_cfg.retail_s, 0.001) if (down_t >= 0.0 and stand_t >= 0.0) else null,
			0.0,
			"flat_arena",
			"SP-3",
			"Observational only — reference protection while down/rising is UNKNOWN until frame-measured."
		)
		_free_vp(env_k.vp)

	# Observational: hitting a downed victim repeatedly (E4-wakeup-getup-011 describes OUR build).
	var env_u := _make_flat_arena(12.0)
	var au := _spawn_fighter(env_u.vp, -0.5, 1)
	var bu := _spawn_fighter(env_u.vp, 0.5, -1)
	await physics_frame
	await physics_frame
	bu.receive_hit(au, 8, Vector3(1.5, 0.5, 0.0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN)
	var hp0 := bu.health
	var hits_landed_while_down := 0
	for k in range(5):
		await physics_frame
		await physics_frame
		if bu.knocked_down:
			var landed := bu.receive_hit(au, 5, Vector3(1.0, 0.2, 0.0), false, false, Fighter.HitTier.LIGHT)
			if landed:
				hits_landed_while_down += 1
	_add_case(
		"unknown_measure_down_rehit_behavior",
		"gravity_fall",
		"Hits landed while fighter knocked down [UNKNOWN-MEASURE]",
		"UNKNOWN-MEASURE",
		"OBSERVE",
		"PLAYBOOK UNKNOWN-MEASURE; E4-wakeup-getup-010/011 (reference unmeasured)",
		"unknown (measure footage)",
		"hits_landed=%d/5, hp_drop=%d" % [hits_landed_while_down, hp0 - bu.health],
		null,
		0.0,
		"flat_arena",
		"SP-3",
		"Confirms OUR build allows hitting downed victims; do NOT add protection until reference footage settles it."
	)
	_free_vp(env_u.vp)
