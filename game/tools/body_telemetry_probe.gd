extends SceneTree
## Deterministic full-body joint telemetry probe for ActiveRagdollFighter.
## Runs 6 full-body physics scenarios at the active fixed-fps rate (60 or 120 Hz),
## resampled onto aligned 60 Hz ticks so 60 Hz and 120 Hz runs compare directly.
##
## Usage:
##   ./play.sh --headless --fixed-fps 60 --script res://tools/body_telemetry_probe.gd -- \
##       --out=/tmp/body_baseline_telemetry_60.json
##   ./play.sh --headless --fixed-fps 120 --script res://tools/body_telemetry_probe.gd -- \
##       --out=/tmp/body_baseline_telemetry_120.json \
##       --compare=/tmp/body_baseline_telemetry_60.json

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")
const ClayPotScene := preload("res://scenes/props/clay_pot.tscn")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")

const BODY_NAMES: Array[String] = [
	"Pelvis", "Torso", "Head",
	"UpperArmR", "ForearmR", "ThighR", "ShinR",
	"UpperArmL", "ForearmL", "ThighL", "ShinL",
]
const NODE_NAMES: Array[StringName] = [
	&"Pelvis", &"Torso", &"Head",
	&"UpperArmR", &"LowerArmR", &"ThighR", &"ShinR",
	&"UpperArmL", &"LowerArmL", &"ThighL", &"ShinL",
]
const PARENTS: Array[int] = [-1, 0, 1, 1, 3, 0, 5, 1, 7, 0, 9]
const JOINT_LIMITS_DEG: Array[float] = [
	180.0, 40.0, 48.0, 175.0, 148.0, 128.0, 140.0, 175.0, 148.0, 128.0, 140.0,
]
const SCENARIO_ORDER: Array[String] = [
	"idle_puppet",
	"punch_kick_chain",
	"hit_reactions_limp",
	"walk_run_jump_upper",
	"grab_carry_throw",
	"chi_getup",
]


## Shared deterministic scenario harness reused by both the telemetry probe and
## fullbody_physics_regression_test.gd.
class Harness extends RefCounted:
	var tree: SceneTree
	var hz: int = 60
	var step: int = 1
	var arena: Node3D
	var a: ActiveRagdollFighter
	var b: ActiveRagdollFighter
	var prop: WeaponProp

	func _init(scene_tree: SceneTree, physics_hz: int) -> void:
		tree = scene_tree
		hz = physics_hz
		step = maxi(1, hz / 60)

	static func _r(val: float, digits: int) -> float:
		var scale := pow(10.0, digits)
		return roundf(val * scale) / scale

	static func _world_z_deg(body: RigidBody3D) -> float:
		var bx := body.global_basis.x
		return rad_to_deg(atan2(bx.y, bx.x))

	static func _local_z_deg(body: RigidBody3D, parent: RigidBody3D) -> float:
		if parent == null:
			return _world_z_deg(body)
		return rad_to_deg(parent.global_basis.x.signed_angle_to(body.global_basis.x, Vector3.BACK))

	func cleanup() -> void:
		if is_instance_valid(arena):
			arena.free()
		arena = null
		a = null
		b = null
		prop = null

	func _setup_arena(spawn_b: bool, b_x := 4.0, b_facing := -1) -> void:
		cleanup()
		seed(42)
		Motion.directed_take = &""
		arena = Node3D.new()
		arena.name = "TelemetryArena"
		tree.root.add_child(arena)
		var floor_body := StaticBody3D.new()
		floor_body.name = "Floor"
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(120, 1, 6)
		collider.shape = shape
		floor_body.add_child(collider)
		floor_body.position = Vector3(0, -0.5, 0)
		arena.add_child(floor_body)
		a = FighterScene.instantiate()
		a.name = "FighterA"
		a.position = Vector3.ZERO
		a.facing = 1
		arena.add_child(a)
		if spawn_b:
			b = FighterScene.instantiate()
			b.name = "FighterB"
			b.position = Vector3(b_x, 0, 0)
			b.facing = b_facing
			arena.add_child(b)

	func _wait_60hz(frames_60: int) -> void:
		for _i in range(frames_60 * step):
			await tree.physics_frame

	func _sample_fighter(f: ActiveRagdollFighter, f60: int, sub_label: String = "") -> Dictionary:
		var world_z: Array[float] = []
		var local_z: Array[float] = []
		var ang_vel: Array[float] = []
		var all_finite := true
		var max_abs_z := 0.0
		var max_lin_v := 0.0
		var max_ang_v := 0.0
		var stop_violations: Array[String] = []
		var knee_violations: Array[String] = []

		for i in range(NODE_NAMES.size()):
			var body: RigidBody3D = f.bodies[NODE_NAMES[i]]
			var parent: RigidBody3D = null if PARENTS[i] < 0 else f.bodies[NODE_NAMES[PARENTS[i]]]
			var finite := body.global_transform.is_finite() and body.linear_velocity.is_finite() and body.angular_velocity.is_finite()
			all_finite = all_finite and finite
			var wz := _world_z_deg(body) if finite else 0.0
			var lz := _local_z_deg(body, parent) if finite else 0.0
			var av := rad_to_deg(body.angular_velocity.z) if finite else 0.0
			world_z.append(_r(wz, 2))
			local_z.append(_r(lz, 2))
			ang_vel.append(_r(av, 1))
			if finite:
				max_abs_z = maxf(max_abs_z, absf(body.global_position.z))
				max_lin_v = maxf(max_lin_v, body.linear_velocity.length())
				max_ang_v = maxf(max_ang_v, absf(av))
				if i > 0:
					var limit := JOINT_LIMITS_DEG[i] + 0.5
					if absf(lz) > limit:
						stop_violations.append("%s:%.2f" % [BODY_NAMES[i], lz])
					if i in [6, 10]:
						var knee_signed := lz * f.facing
						if knee_signed > 8.5:
							knee_violations.append("%s:%.2f" % [BODY_NAMES[i], knee_signed])

		var clip_name := String(f._motion.clip) if f._motion != null else ""
		var phase_name := String(f._motion.phase) if f._motion != null else ""
		var clip_tick := _r(f._motion.tick, 2) if f._motion != null else 0.0
		var driven_clip := f._motion != null and f._motion.clip in [
			Motion.GRAB, Motion.BLOCK, Motion.CARRY, Motion.PROP_THROW,
			Motion.LIGHTNING, Motion.MEDITATE, Motion.TAUNT,
		]
		var driving := (f.action == &"" or f._strike != &"" or driven_clip) and not f.free_pose and not f.holding_prop
		var passive := f.knocked_down or f.health == 0 or is_instance_valid(f.held_by)
		var eff_stiff := 0.0 if passive else (f._motion.stiffness if (driving and f._motion != null) else 1.0)
		var eff_damp := 0.0 if passive else (f._motion.damping if (driving and f._motion != null) else 0.72)
		var motor_mode := "passive" if passive else ("free_pose" if (f.free_pose and f.action == &"") else "active")
		var ppos := f.pelvis.global_position
		var pvel := f.pelvis.linear_velocity

		var rec := {
			"f60": f60,
			"t": _r(float(f60 + 1) / 60.0, 4),
			"pelvis_pos": [_r(ppos.x, 4), _r(ppos.y, 4), _r(ppos.z, 4)],
			"pelvis_vel": [_r(pvel.x, 3), _r(pvel.y, 3), _r(pvel.z, 3)],
			"world_z_deg": world_z,
			"local_z_deg": local_z,
			"ang_vel_dps": ang_vel,
			"clip": clip_name,
			"clip_tick": clip_tick,
			"action": String(f.action),
			"phase": phase_name,
			"facing": f.facing,
			"grounded": f.grounded,
			"knocked_down": f.knocked_down,
			"hit_state": f._hit_state,
			"motor_mode": motor_mode,
			"stiffness": _r(eff_stiff, 3),
			"damping": _r(eff_damp, 3),
			"motor_strength": _r(f._motor_strength(), 3),
			"finite": all_finite,
			"max_abs_z": _r(max_abs_z, 5),
			"max_lin_vel": _r(max_lin_v, 3),
			"max_ang_vel_dps": _r(max_ang_v, 1),
		}
		if sub_label != "":
			rec["segment"] = sub_label
		if not stop_violations.is_empty():
			rec["stop_violations"] = stop_violations
		if not knee_violations.is_empty():
			rec["knee_violations"] = knee_violations
		return rec

	func _step_and_record(
			f: ActiveRagdollFighter,
			samples: Array,
			f60: int,
			sub_label: String = "",
			per_subtick: Callable = Callable(),
			extra_check: Callable = Callable()
	) -> void:
		for sub in range(step):
			if per_subtick.is_valid():
				per_subtick.call(f60, sub)
			await tree.physics_frame
			if extra_check.is_valid():
				extra_check.call(f60, sub)
		samples.append(_sample_fighter(f, f60, sub_label))

	func run_all(check_cb: Callable = Callable()) -> Dictionary:
		var scenarios := {}
		scenarios["idle_puppet"] = await run_idle_puppet(check_cb)
		scenarios["punch_kick_chain"] = await run_punch_kick_chain(check_cb)
		scenarios["hit_reactions_limp"] = await run_hit_reactions_limp(check_cb)
		scenarios["walk_run_jump_upper"] = await run_walk_run_jump_upper(check_cb)
		scenarios["grab_carry_throw"] = await run_grab_carry_throw(check_cb)
		scenarios["chi_getup"] = await run_chi_getup(check_cb)
		cleanup()
		return {
			"schema_version": 1,
			"hz": hz,
			"sample_hz": 60,
			"bodies": BODY_NAMES,
			"body_node_names": Array(NODE_NAMES).map(func(n): return String(n)),
			"body_map": {"ForearmR": "LowerArmR", "ForearmL": "LowerArmL"},
			"parents": PARENTS,
			"joint_limits_deg": JOINT_LIMITS_DEG,
			"scenario_order": SCENARIO_ORDER,
			"scenarios": scenarios,
		}

	# 1. idle_puppet: 1.5s (90f) idle sway, then 1.5s (90f) right-stick puppet arm wave.
	func run_idle_puppet(check_cb: Callable = Callable()) -> Dictionary:
		_setup_arena(false)
		await _wait_60hz(30)
		var samples: Array = []
		for f60 in range(180):
			var seg := "idle_sway" if f60 < 90 else "puppet_wave"
			if f60 == 90:
				a.free_pose = true
			var subtick := func(frame60: int, sub: int) -> void:
				if frame60 >= 90:
					var t_p := (float(frame60 - 90) + float(sub) / float(step)) / 60.0
					# Sweep lead (UpperArmL when facing=1) and rear (UpperArmR) smoothly.
					a.pose_sticks = Vector2(
						55.0 + 75.0 * sin(TAU * t_p / 0.75),
						-20.0 + 65.0 * cos(TAU * t_p / 0.75)
					)
			await _step_and_record(a, samples, f60, seg, subtick, check_cb)
		a.free_pose = false
		a.pose_sticks = Vector2.ZERO
		return _finalize_scenario("idle_puppet", samples, _metrics_idle_puppet(samples))

	# 2. punch_kick_chain: light punch -> heavy punch -> light kick -> heavy kick.
	func run_punch_kick_chain(check_cb: Callable = Callable()) -> Dictionary:
		_setup_arena(false)
		await _wait_60hz(30)
		var samples: Array = []
		var triggers := {
			0: [&"punch", Vector2.RIGHT, "punch_light"],
			36: [&"heavy_punch", Vector2.RIGHT, "punch_heavy"],
			80: [&"kick", Vector2.RIGHT, "kick_light"],
			116: [&"heavy_kick", Vector2.RIGHT, "kick_heavy"],
		}
		var seg := "punch_light"
		for f60 in range(160):
			if triggers.has(f60):
				var entry: Array = triggers[f60]
				seg = entry[2]
				a.press(entry[0], entry[1])
			await _step_and_record(a, samples, f60, seg, Callable(), check_cb)
		return _finalize_scenario("punch_kick_chain", samples, _metrics_punch_kick_chain(samples))

	# 3. hit_reactions_limp: light hit, heavy stagger, launch tumble, sweep knockdown.
	func run_hit_reactions_limp(check_cb: Callable = Callable()) -> Dictionary:
		_setup_arena(true, 4.0, -1)
		await _wait_60hz(30)
		var samples: Array = []
		var seg := "light_hit"
		for f60 in range(300):
			if f60 == 0:
				seg = "light_hit"
				a.health = 100
				a.receive_hit(b, 6, Vector3(-2.4, 0.8, 0), false, false, Fighter.HitTier.LIGHT, Vector3.RIGHT)
			elif f60 == 34:
				seg = "heavy_stagger"
				a.health = 100
				a.receive_hit(b, 10, Vector3(-3.4, 0.5, 0), false, false, Fighter.HitTier.HEAVY_STAGGER, Vector3.RIGHT)
			elif f60 == 92:
				seg = "launch_tumble"
				a.health = 100
				a.receive_hit(b, 12, Vector3(-4.2, 9.2, 0), false, false, Fighter.HitTier.LAUNCH, Vector3.RIGHT)
			elif f60 == 210:
				seg = "sweep_knockdown"
				a.health = 100
				a.receive_hit(b, 14, Vector3(-6.2, 0.2, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN, Vector3.RIGHT)
			await _step_and_record(a, samples, f60, seg, Callable(), check_cb)
		return _finalize_scenario("hit_reactions_limp", samples, _metrics_hit_reactions(samples))

	# 4. walk_run_jump_upper: walk -> run -> jump -> land -> settle.
	func run_walk_run_jump_upper(check_cb: Callable = Callable()) -> Dictionary:
		_setup_arena(false)
		await _wait_60hz(30)
		var samples: Array = []
		var seg := "walk"
		for f60 in range(228):
			if f60 == 0:
				seg = "walk"
				a.set_move(1.0, false)
			elif f60 == 60:
				seg = "run"
				a.set_move(1.0, true)
			elif f60 == 120:
				seg = "jump_land"
				a.press(&"jump")
			elif f60 == 148:
				# Ease off sprint near apex so landing compression and head lag are clean.
				a.set_move(0.0, false)
			elif f60 == 196:
				seg = "settle"
			await _step_and_record(a, samples, f60, seg, Callable(), check_cb)
		return _finalize_scenario("walk_run_jump_upper", samples, _metrics_walk_run_jump(samples))

	# 5. grab_carry_throw: chest-cradle clay pot carry + directional throw,
	#    then fighter grab + carry walk + directional throw.
	func run_grab_carry_throw(check_cb: Callable = Callable()) -> Dictionary:
		# Spawn distant opponent so WeaponProp.pickup() enables braced chest-cradle carry.
		_setup_arena(true, 10.0, -1)
		prop = ClayPotScene.instantiate()
		prop.chest_carry = true
		prop.position = Vector3(0.55, 0.42, 0)
		arena.add_child(prop)
		await _wait_60hz(30)
		var samples: Array = []
		var picked_pot := false
		var grabbed_fighter := false
		var seg := "pot_pickup"
		for f60 in range(230):
			if f60 == 0:
				seg = "pot_pickup"
				picked_pot = prop.pickup(a)
			elif f60 == 18:
				seg = "pot_chest_carry_walk"
				a.set_move(1.0, false)
			elif f60 == 52:
				seg = "pot_throw"
				a.set_move(0.0, false)
				a.press(&"throw", Vector2(1.0, 0.25))
			elif f60 == 88:
				# Stage fighter grab cleanly in front of FighterA at exact contact distance.
				seg = "fighter_grab_lift"
				if is_instance_valid(prop):
					prop.free()
					prop = null
				if is_instance_valid(b):
					b.free()
				b = FighterScene.instantiate()
				b.name = "FighterB"
				b.position = Vector3(a.pelvis.global_position.x + 0.86, 0, 0)
				b.facing = -1
				arena.add_child(b)
			elif f60 == 104:
				a.press(&"grab")
			elif f60 == 148:
				seg = "fighter_carry_walk"
				grabbed_fighter = a.carrying == b
				a.set_move(1.0, false)
			elif f60 == 176:
				seg = "fighter_throw"
				a.set_move(0.0, false)
				a.press(&"throw", Vector2(1.0, 0.25))
			await _step_and_record(a, samples, f60, seg, Callable(), check_cb)
		var extra := _metrics_grab_carry_throw(samples, picked_pot, grabbed_fighter)
		return _finalize_scenario("grab_carry_throw", samples, extra)

	# 6. chi_getup: supine knockdown -> getup, plus meditate & chi slam.
	func run_chi_getup(check_cb: Callable = Callable()) -> Dictionary:
		_setup_arena(true, 4.0, -1)
		a.chi = 5
		a.health = 50
		await _wait_60hz(30)
		var samples: Array = []
		var seg := "supine_knockdown_getup"
		for f60 in range(320):
			if f60 == 0:
				seg = "supine_knockdown_getup"
				a.receive_hit(b, 10, Vector3(-3.6, 2.2, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN, Vector3.RIGHT)
			elif f60 == 124:
				seg = "chi_meditate"
				a.health = 50
				a.chi = 5
				a.press(&"meditate", Vector2.ZERO, true)
			elif f60 == 200:
				a.release_action()
			elif f60 == 228:
				seg = "chi_slam"
				a.chi = 5
				a.press(&"slam")
			await _step_and_record(a, samples, f60, seg, Callable(), check_cb)
		return _finalize_scenario("chi_getup", samples, _metrics_chi_getup(samples))

	func _finalize_scenario(name: String, samples: Array, extra_metrics: Dictionary) -> Dictionary:
		var all_finite := true
		var max_abs_z := 0.0
		var max_lin_vel := 0.0
		var max_ang_vel := 0.0
		var stop_count := 0
		var knee_count := 0
		var peak_local_deg: Array[float] = []
		var peak_ang_vel_dps: Array[float] = []
		peak_local_deg.resize(BODY_NAMES.size())
		peak_ang_vel_dps.resize(BODY_NAMES.size())
		var clips_seen := {}
		var actions_seen := {}

		for s in samples:
			all_finite = all_finite and s["finite"]
			max_abs_z = maxf(max_abs_z, s["max_abs_z"])
			max_lin_vel = maxf(max_lin_vel, s["max_lin_vel"])
			max_ang_vel = maxf(max_ang_vel, s["max_ang_vel_dps"])
			stop_count += s.get("stop_violations", []).size()
			knee_count += s.get("knee_violations", []).size()
			if s["clip"] != "":
				clips_seen[s["clip"]] = clips_seen.get(s["clip"], 0) + 1
			if s["action"] != "":
				actions_seen[s["action"]] = actions_seen.get(s["action"], 0) + 1
			var lz: Array = s["local_z_deg"]
			var av: Array = s["ang_vel_dps"]
			for i in range(BODY_NAMES.size()):
				peak_local_deg[i] = maxf(peak_local_deg[i], absf(lz[i]))
				peak_ang_vel_dps[i] = maxf(peak_ang_vel_dps[i], absf(av[i]))

		var peak_local_map := {}
		var peak_av_map := {}
		for i in range(BODY_NAMES.size()):
			peak_local_map[BODY_NAMES[i]] = _r(peak_local_deg[i], 2)
			peak_av_map[BODY_NAMES[i]] = _r(peak_ang_vel_dps[i], 1)

		var metrics := {
			"frames_60hz": samples.size(),
			"duration_s": _r(float(samples.size()) / 60.0, 3),
			"all_finite": all_finite,
			"max_abs_z": _r(max_abs_z, 5),
			"max_lin_vel": _r(max_lin_vel, 3),
			"max_ang_vel_dps": _r(max_ang_vel, 1),
			"stop_violations": stop_count,
			"knee_violations": knee_count,
			"clips_seen": clips_seen,
			"actions_seen": actions_seen,
			"peak_local_deg": peak_local_map,
			"peak_ang_vel_dps": peak_av_map,
		}
		metrics.merge(extra_metrics, true)
		return {
			"name": name,
			"metrics": metrics,
			"samples": samples,
		}

	func _range_stats(samples: Array, start_f: int, end_f: int, body_idx: int, key := "world_z_deg") -> Dictionary:
		var lo := INF
		var hi := -INF
		var sum_val := 0.0
		var count := 0
		for i in range(maxi(0, start_f), mini(samples.size(), end_f)):
			var v: float = samples[i][key][body_idx]
			lo = minf(lo, v)
			hi = maxf(hi, v)
			sum_val += v
			count += 1
		if count == 0:
			return {"min": 0.0, "max": 0.0, "span": 0.0, "mean": 0.0}
		return {
			"min": _r(lo, 2),
			"max": _r(hi, 2),
			"span": _r(hi - lo, 2),
			"mean": _r(sum_val / count, 2),
		}

	func _peak_av_frame(samples: Array, start_f: int, end_f: int, body_idx: int) -> Dictionary:
		var best_val := -1.0
		var best_f := -1
		for i in range(maxi(0, start_f), mini(samples.size(), end_f)):
			var v := absf(float(samples[i]["ang_vel_dps"][body_idx]))
			if v > best_val:
				best_val = v
				best_f = i - start_f
		return {"peak_dps": _r(best_val, 1), "offset_f60": best_f}

	func _metrics_idle_puppet(samples: Array) -> Dictionary:
		return {
			"idle_torso_world_deg": _range_stats(samples, 0, 90, 1),
			"idle_head_local_deg": _range_stats(samples, 0, 90, 2, "local_z_deg"),
			"idle_lead_forearm_local_deg": _range_stats(samples, 0, 90, 8, "local_z_deg"),
			"puppet_lead_upper_world_deg": _range_stats(samples, 90, 180, 7),
			"puppet_lead_forearm_world_deg": _range_stats(samples, 90, 180, 8),
			"puppet_rear_upper_world_deg": _range_stats(samples, 90, 180, 3),
			"puppet_torso_counter_deg": _range_stats(samples, 90, 180, 1),
			"puppet_head_local_deg": _range_stats(samples, 90, 180, 2, "local_z_deg"),
		}

	func _metrics_punch_kick_chain(samples: Array) -> Dictionary:
		var windows := {
			"punch_light": [0, 36, 7, 8],
			"punch_heavy": [36, 80, 7, 8],
			"kick_light": [80, 116, 9, 10],
			"kick_heavy": [116, 160, 9, 10],
		}
		var out := {}
		for k in windows:
			var w: Array = windows[k]
			var prox := _peak_av_frame(samples, w[0], w[1], w[2])
			var dist := _peak_av_frame(samples, w[0], w[1], w[3])
			var head := _peak_av_frame(samples, w[0], w[1], 2)
			var torso := _peak_av_frame(samples, w[0], w[1], 1)
			out[k] = {
				"proximal_peak": prox,
				"distal_peak": dist,
				"torso_peak": torso,
				"head_peak": head,
				"distal_minus_proximal_lag_f60": dist["offset_f60"] - prox["offset_f60"],
				"head_minus_proximal_lag_f60": head["offset_f60"] - prox["offset_f60"],
				"head_local_span_deg": _range_stats(samples, w[0], w[1], 2, "local_z_deg")["span"],
				"torso_world_span_deg": _range_stats(samples, w[0], w[1], 1)["span"],
			}
		return {"strikes": out}

	func _metrics_hit_reactions(samples: Array) -> Dictionary:
		var segs := {
			"light_hit": [0, 34],
			"heavy_stagger": [34, 92],
			"launch_tumble": [92, 210],
			"sweep_knockdown": [210, 300],
		}
		var out := {}
		for k in segs:
			var s0: int = segs[k][0]
			var s1: int = segs[k][1]
			var torso_pk := _peak_av_frame(samples, s0, s1, 1)
			var head_pk := _peak_av_frame(samples, s0, s1, 2)
			var neck_span := _range_stats(samples, s0, s1, 2, "local_z_deg")
			var max_pelvis_y := -INF
			var min_pelvis_y := INF
			var limp_frames := 0
			for i in range(s0, mini(samples.size(), s1)):
				var py: float = samples[i]["pelvis_pos"][1]
				max_pelvis_y = maxf(max_pelvis_y, py)
				min_pelvis_y = minf(min_pelvis_y, py)
				if samples[i]["knocked_down"]:
					limp_frames += 1
			out[k] = {
				"torso_peak_av": torso_pk,
				"head_peak_av": head_pk,
				"head_minus_torso_lag_f60": head_pk["offset_f60"] - torso_pk["offset_f60"],
				"neck_local_deg": neck_span,
				"pelvis_y_min_m": _r(min_pelvis_y, 3),
				"pelvis_y_max_m": _r(max_pelvis_y, 3),
				"knocked_down_frames": limp_frames,
			}
		return {"tiers": out}

	func _metrics_walk_run_jump(samples: Array) -> Dictionary:
		var apex_y := -INF
		var apex_f := -1
		var land_f := -1
		var was_air := false
		for i in range(120, mini(samples.size(), 210)):
			var py: float = samples[i]["pelvis_pos"][1]
			if py > apex_y:
				apex_y = py
				apex_f = i - 120
			if not samples[i]["grounded"]:
				was_air = true
			elif was_air and land_f < 0:
				land_f = i - 120
		var head_land_lag := -1
		var land_spine_min := INF
		if land_f >= 0:
			var land_idx := 120 + land_f
			var best_head_pitch := INF
			for i in range(land_idx, mini(samples.size(), land_idx + 24)):
				var tw: float = samples[i]["world_z_deg"][1]
				land_spine_min = minf(land_spine_min, tw)
				var hl: float = samples[i]["local_z_deg"][2]
				if hl < best_head_pitch:
					best_head_pitch = hl
					head_land_lag = i - land_idx
		return {
			"walk_spine_world_deg": _range_stats(samples, 10, 60, 1),
			"walk_lead_arm_span_deg": _range_stats(samples, 10, 60, 7)["span"],
			"walk_rear_arm_span_deg": _range_stats(samples, 10, 60, 3)["span"],
			"run_spine_world_deg": _range_stats(samples, 70, 120, 1),
			"run_lead_arm_span_deg": _range_stats(samples, 70, 120, 7)["span"],
			"run_rear_arm_span_deg": _range_stats(samples, 70, 120, 3)["span"],
			"jump_apex_y_m": _r(apex_y, 3),
			"jump_apex_offset_f60": apex_f,
			"jump_land_offset_f60": land_f,
			"landing_min_spine_deg": _r(land_spine_min, 2) if is_finite(land_spine_min) else 0.0,
			"head_landing_lag_f60": head_land_lag,
		}

	func _metrics_grab_carry_throw(samples: Array, picked_pot: bool, grabbed_fighter: bool) -> Dictionary:
		return {
			"picked_pot": picked_pot,
			"grabbed_fighter": grabbed_fighter,
			"pot_carry_torso_deg": _range_stats(samples, 18, 52, 1),
			"pot_carry_lead_forearm_local_deg": _range_stats(samples, 18, 52, 8, "local_z_deg"),
			"pot_throw_torso_peak_av": _peak_av_frame(samples, 52, 88, 1),
			"fighter_carry_torso_deg": _range_stats(samples, 148, 176, 1),
			"fighter_throw_torso_peak_av": _peak_av_frame(samples, 176, 230, 1),
			"fighter_throw_head_peak_av": _peak_av_frame(samples, 176, 230, 2),
		}

	func _metrics_chi_getup(samples: Array) -> Dictionary:
		var saw_supine := false
		var saw_prone := false
		var rise_end := -1
		var max_meditate_y := -INF
		for i in range(0, mini(samples.size(), 124)):
			if samples[i]["clip"] == String(Motion.SUPINE):
				saw_supine = true
			elif samples[i]["clip"] == String(Motion.PRONE):
				saw_prone = true
			if (saw_supine or saw_prone) and rise_end < 0 and samples[i]["clip"] == String(Motion.IDLE):
				rise_end = i
		for i in range(124, mini(samples.size(), 228)):
			max_meditate_y = maxf(max_meditate_y, float(samples[i]["pelvis_pos"][1]))
		return {
			"saw_supine_getup": saw_supine,
			"saw_prone_getup": saw_prone,
			"getup_complete_f60": rise_end,
			"meditate_peak_y_m": _r(max_meditate_y, 3),
			"meditate_torso_deg": _range_stats(samples, 148, 200, 1),
			"slam_torso_peak_av": _peak_av_frame(samples, 228, 320, 1),
			"slam_lead_arm_peak_av": _peak_av_frame(samples, 228, 320, 7),
		}


static func compare_runs(run_a: Dictionary, run_b: Dictionary) -> Dictionary:
	var global_max_world := {}
	var global_max_local := {}
	for bname in BODY_NAMES:
		global_max_world[bname] = 0.0
		global_max_local[bname] = 0.0
	var per_scenario := {}
	var global_max_pelvis := 0.0

	for sname in SCENARIO_ORDER:
		var sa: Array = run_a["scenarios"][sname]["samples"]
		var sb: Array = run_b["scenarios"][sname]["samples"]
		var n := mini(sa.size(), sb.size())
		var max_w: Array[float] = []
		var max_l: Array[float] = []
		var sum_sq_l: Array[float] = []
		max_w.resize(BODY_NAMES.size())
		max_l.resize(BODY_NAMES.size())
		sum_sq_l.resize(BODY_NAMES.size())
		var max_pelvis := 0.0
		var worst_frame := -1
		var worst_joint := ""
		var worst_diff := -1.0

		for i in range(n):
			var pa: Array = sa[i]["pelvis_pos"]
			var pb: Array = sb[i]["pelvis_pos"]
			var dp := Vector3(pa[0] - pb[0], pa[1] - pb[1], pa[2] - pb[2]).length()
			max_pelvis = maxf(max_pelvis, dp)
			var wa: Array = sa[i]["world_z_deg"]
			var wb: Array = sb[i]["world_z_deg"]
			var la: Array = sa[i]["local_z_deg"]
			var lb: Array = sb[i]["local_z_deg"]
			for j in range(BODY_NAMES.size()):
				var dw := absf(wrapf(float(wa[j]) - float(wb[j]), -180.0, 180.0))
				var dl := absf(wrapf(float(la[j]) - float(lb[j]), -180.0, 180.0))
				max_w[j] = maxf(max_w[j], dw)
				max_l[j] = maxf(max_l[j], dl)
				sum_sq_l[j] += dl * dl
				if dl > worst_diff:
					worst_diff = dl
					worst_frame = i
					worst_joint = BODY_NAMES[j]

		var max_w_map := {}
		var max_l_map := {}
		var rms_l_map := {}
		for j in range(BODY_NAMES.size()):
			var bn := BODY_NAMES[j]
			max_w_map[bn] = Harness._r(max_w[j], 2)
			max_l_map[bn] = Harness._r(max_l[j], 2)
			rms_l_map[bn] = Harness._r(sqrt(sum_sq_l[j] / maxf(1.0, float(n))), 2)
			global_max_world[bn] = Harness._r(maxf(global_max_world[bn], max_w[j]), 2)
			global_max_local[bn] = Harness._r(maxf(global_max_local[bn], max_l[j]), 2)
		global_max_pelvis = maxf(global_max_pelvis, max_pelvis)
		per_scenario[sname] = {
			"frames_compared": n,
			"max_pelvis_pos_diff_m": Harness._r(max_pelvis, 4),
			"worst_local_joint": worst_joint,
			"worst_local_diff_deg": Harness._r(worst_diff, 2),
			"worst_local_frame_60hz": worst_frame,
			"max_world_diff_deg": max_w_map,
			"max_local_diff_deg": max_l_map,
			"rms_local_diff_deg": rms_l_map,
		}

	return {
		"hz_a": run_a.get("hz", 0),
		"hz_b": run_b.get("hz", 0),
		"global_max_pelvis_pos_diff_m": Harness._r(global_max_pelvis, 4),
		"global_max_world_diff_deg": global_max_world,
		"global_max_local_diff_deg": global_max_local,
		"scenarios": per_scenario,
	}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var out_path := ""
	var compare_path := ""
	var hz_override := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--compare="):
			compare_path = arg.substr(10)
		elif arg.begins_with("--hz="):
			hz_override = int(arg.substr(5))

	var hz := hz_override if hz_override > 0 else roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[BODY_PROBE] FAIL expected --fixed-fps 60 or 120, got ", hz)
		quit(1)
		return
	if root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[BODY_PROBE] FAIL requires Jolt physics backend")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame

	if out_path == "":
		out_path = OS.get_temp_dir().path_join("body_baseline_telemetry_%d.json" % hz)

	var harness := Harness.new(self, hz)
	var data := await harness.run_all()
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if not file:
		printerr("[BODY_PROBE] FAIL cannot open output path: ", out_path)
		quit(1)
		return
	file.store_string(JSON.stringify(data))
	file.close()

	var total_frames := 0
	var total_stops := 0
	var total_knees := 0
	for sname in SCENARIO_ORDER:
		var m: Dictionary = data["scenarios"][sname]["metrics"]
		total_frames += int(m["frames_60hz"])
		total_stops += int(m["stop_violations"])
		total_knees += int(m["knee_violations"])
		print("[BODY_PROBE] %dHz %-20s frames=%3d finite=%s max_z=%.5f max_v=%.2f stops=%d knees=%d" % [
			hz, sname, int(m["frames_60hz"]), str(m["all_finite"]),
			float(m["max_abs_z"]), float(m["max_lin_vel"]),
			int(m["stop_violations"]), int(m["knee_violations"]),
		])
	print("[BODY_PROBE] WROTE %s (%dHz, %d frames, stops=%d, knees=%d)" % [
		out_path, hz, total_frames, total_stops, total_knees
	])

	if compare_path != "":
		if not FileAccess.file_exists(compare_path):
			printerr("[BODY_PROBE] FAIL compare file missing: ", compare_path)
			quit(1)
			return
		var other = JSON.parse_string(FileAccess.get_file_as_string(compare_path))
		if not other is Dictionary:
			printerr("[BODY_PROBE] FAIL invalid compare JSON: ", compare_path)
			quit(1)
			return
		var diff := compare_runs(other, data)
		print("[BODY_PROBE] DRIFT %dHz vs %dHz max_pelvis=%.4fm" % [
			int(diff["hz_a"]), int(diff["hz_b"]), float(diff["global_max_pelvis_pos_diff_m"])
		])
		for sname in SCENARIO_ORDER:
			var sd: Dictionary = diff["scenarios"][sname]
			print("[BODY_PROBE]   %-20s pelvis=%.4fm worst_local=%s(%.2f deg @f%d)" % [
				sname, float(sd["max_pelvis_pos_diff_m"]),
				String(sd["worst_local_joint"]), float(sd["worst_local_diff_deg"]),
				int(sd["worst_local_frame_60hz"]),
			])
		print("[BODY_PROBE]   GLOBAL MAX LOCAL DIFF (deg): ", JSON.stringify(diff["global_max_local_diff_deg"]))
		print("[BODY_PROBE]   GLOBAL MAX WORLD DIFF (deg): ", JSON.stringify(diff["global_max_world_diff_deg"]))
	quit(0)
