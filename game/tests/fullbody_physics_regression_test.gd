extends SceneTree
## Deterministic full-body physics regression test for ActiveRagdollFighter.
## Reuses body_telemetry_probe.gd's 6-scenario Harness to verify:
##   1. All 11 bodies and 10 Generic6DOFJoint3D joints exist and stay intact.
##   2. Zero NaN/Inf, planar 2D Z-lock, bounded velocities, and bounded anchor gap
##      on every physics subtick across both FighterA and FighterB.
##   3. Zero angular stop violations and zero knee hyperextensions on every subtick.
##   4. Functional scenario invariants (puppet wave, 4 strikes, 4 hit tiers,
##      walk/run/jump/land, pot & fighter grab/carry/throw, supine getup/chi).
##   5. 60 Hz vs 120 Hz cross-rate trajectory and kinematic stability.
##
## Run at both rates to verify:
##   ./play.sh --headless --fixed-fps 60 --script res://tests/fullbody_physics_regression_test.gd
##   ./play.sh --headless --fixed-fps 120 --script res://tests/fullbody_physics_regression_test.gd

const Probe := preload("res://tools/body_telemetry_probe.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")

const EXPECTED_FRAMES := {
	"idle_puppet": 180,
	"punch_kick_chain": 160,
	"hit_reactions_limp": 300,
	"walk_run_jump_upper": 228,
	"grab_carry_throw": 230,
	"chi_getup": 320,
}

const MAX_Z_DRIFT_M := 0.002
const MAX_TILT_ERR := 0.01
const MAX_LIN_VEL_MPS := 35.0
const MAX_ANG_VEL_DPS := 3200.0
const MIN_BODY_Y_M := -1.0
const MAX_BODY_Y_M := 15.0
const MAX_ACTIVE_ANCHOR_GAP_M := 0.30
const MAX_LIMP_ANCHOR_GAP_M := 0.85
const STOP_TOL_DEG := 0.6
const KNEE_MAX_DEG := 8.5

var failures := 0
var _subtick_checks := 0
var _subtick_worst_z := 0.0
var _subtick_worst_lin_v := 0.0
var _subtick_worst_ang_v := 0.0
var _subtick_worst_active_gap := 0.0
var _subtick_worst_limp_gap := 0.0
var _subtick_errors: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FULLBODY_PHYSICS] FAIL ", label)


func _record_subtick_err(key: String, detail: String) -> void:
	if not _subtick_errors.has(key):
		_subtick_errors[key] = detail


func _verify_fighter_subtick(f: ActiveRagdollFighter, hz: int, tag: String) -> void:
	if not is_instance_valid(f):
		return
	if f.bodies.size() != 11:
		_record_subtick_err("%dHz:%s:body_count" % [hz, tag], "bodies=%d" % f.bodies.size())
		return
	var joints := f.find_children("*", "Generic6DOFJoint3D", false, false)
	if joints.size() != 10:
		_record_subtick_err("%dHz:%s:joint_count" % [hz, tag], "joints=%d" % joints.size())

	var parts: Array[RigidBody3D] = []
	parts.resize(Probe.NODE_NAMES.size())
	for i in range(Probe.NODE_NAMES.size()):
		var nname: StringName = Probe.NODE_NAMES[i]
		if not f.bodies.has(nname) or not is_instance_valid(f.bodies[nname]):
			_record_subtick_err("%dHz:%s:missing_%s" % [hz, tag, String(nname)], "missing body")
			return
		parts[i] = f.bodies[nname]

	for i in range(parts.size()):
		var body: RigidBody3D = parts[i]
		var bname: String = Probe.BODY_NAMES[i]
		if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite():
			_record_subtick_err("%dHz:%s:nan_%s" % [hz, tag, bname], "non-finite state")
			continue

		var abs_z := absf(body.global_position.z)
		_subtick_worst_z = maxf(_subtick_worst_z, abs_z)
		if abs_z > MAX_Z_DRIFT_M:
			_record_subtick_err("%dHz:%s:z_%s" % [hz, tag, bname], "z=%.5f" % body.global_position.z)

		var tilt_err := absf(body.global_basis.z.dot(Vector3.BACK) - 1.0)
		if tilt_err > MAX_TILT_ERR:
			_record_subtick_err("%dHz:%s:tilt_%s" % [hz, tag, bname], "tilt_err=%.5f" % tilt_err)

		var py := body.global_position.y
		if py < MIN_BODY_Y_M or py > MAX_BODY_Y_M:
			_record_subtick_err("%dHz:%s:y_%s" % [hz, tag, bname], "y=%.3f" % py)

		var lin_v := body.linear_velocity.length()
		_subtick_worst_lin_v = maxf(_subtick_worst_lin_v, lin_v)
		if lin_v > MAX_LIN_VEL_MPS:
			_record_subtick_err("%dHz:%s:linv_%s" % [hz, tag, bname], "v=%.2f" % lin_v)

		var ang_v := absf(rad_to_deg(body.angular_velocity.z))
		_subtick_worst_ang_v = maxf(_subtick_worst_ang_v, ang_v)
		if ang_v > MAX_ANG_VEL_DPS:
			_record_subtick_err("%dHz:%s:angv_%s" % [hz, tag, bname], "av=%.1f" % ang_v)

		if i > 0:
			var parent: RigidBody3D = parts[Probe.PARENTS[i]]
			var lz := Probe.Harness._local_z_deg(body, parent)
			var lim: float = Probe.JOINT_LIMITS_DEG[i] + STOP_TOL_DEG
			if absf(lz) > lim:
				_record_subtick_err("%dHz:%s:stop_%s" % [hz, tag, bname], "local=%.2f limit=%.1f" % [lz, lim])
			if i in [6, 10]:
				var knee_signed := lz * f.facing
				if knee_signed > KNEE_MAX_DEG:
					_record_subtick_err("%dHz:%s:knee_%s" % [hz, tag, bname], "knee=%.2f" % knee_signed)
			# Verify parent/child joint anchors do not tear apart.
			# Passive/thrown impact frames intentionally skip translation projection
			# (see Link._project in active_ragdoll_fighter.gd), so allow wider transient
			# solver slack there while keeping active fighters tightly bound.
			var p_idx: int = f._parts.find(parent)
			var c_idx: int = f._parts.find(body)
			if p_idx >= 0 and c_idx >= 0 and c_idx < f._anchors.size():
				var rest_anchor: Vector3 = f._anchors[c_idx]
				var p_world := parent.to_global(rest_anchor - f._rest[p_idx])
				var c_world := body.to_global(rest_anchor - f._rest[c_idx])
				var gap := p_world.distance_to(c_world)
				var limp_or_thrown := f.knocked_down or f.in_hitstun() or is_instance_valid(f.held_by) or f._throw_flight or f._throw_roll
				if limp_or_thrown:
					_subtick_worst_limp_gap = maxf(_subtick_worst_limp_gap, gap)
					if gap > MAX_LIMP_ANCHOR_GAP_M:
						_record_subtick_err("%dHz:%s:limp_gap_%s" % [hz, tag, bname], "gap=%.4fm" % gap)
				else:
					_subtick_worst_active_gap = maxf(_subtick_worst_active_gap, gap)
					if gap > MAX_ACTIVE_ANCHOR_GAP_M:
						_record_subtick_err("%dHz:%s:active_gap_%s" % [hz, tag, bname], "gap=%.4fm" % gap)


func _verify_rate_run(hz: int, data: Dictionary) -> void:
	_check(int(data.get("hz", 0)) == hz, "%dHz metadata hz" % hz)
	_check(data.get("bodies", []).size() == 11, "%dHz 11 bodies schema" % hz)
	var scenarios: Dictionary = data.get("scenarios", {})
	for sname in Probe.SCENARIO_ORDER:
		_check(scenarios.has(sname), "%dHz scenario present %s" % [hz, sname])
		if not scenarios.has(sname):
			continue
		var s: Dictionary = scenarios[sname]
		var m: Dictionary = s["metrics"]
		_check(int(m["frames_60hz"]) == EXPECTED_FRAMES[sname], "%dHz %s frame count" % [hz, sname])
		_check(bool(m["all_finite"]), "%dHz %s all_finite" % [hz, sname])
		_check(float(m["max_abs_z"]) <= MAX_Z_DRIFT_M, "%dHz %s max_abs_z=%.5f" % [hz, sname, float(m["max_abs_z"])])
		_check(float(m["max_lin_vel"]) <= MAX_LIN_VEL_MPS, "%dHz %s max_lin_vel=%.2f" % [hz, sname, float(m["max_lin_vel"])])
		_check(float(m["max_ang_vel_dps"]) <= MAX_ANG_VEL_DPS, "%dHz %s max_ang_vel=%.1f" % [hz, sname, float(m["max_ang_vel_dps"])])
		_check(int(m["stop_violations"]) == 0, "%dHz %s stop_violations=%d" % [hz, sname, int(m["stop_violations"])])
		_check(int(m["knee_violations"]) == 0, "%dHz %s knee_violations=%d" % [hz, sname, int(m["knee_violations"])])

	# Per-scenario functional physics assertions.
	var m_idle: Dictionary = scenarios["idle_puppet"]["metrics"]
	_check(float(m_idle["idle_torso_world_deg"]["span"]) < 15.0, "%dHz idle torso stable" % hz)
	_check(float(m_idle["puppet_lead_upper_world_deg"]["span"]) > 150.0, "%dHz puppet wave range" % hz)

	var m_pk: Dictionary = scenarios["punch_kick_chain"]["metrics"]
	for strike_key in ["punch_light", "punch_heavy", "kick_light", "kick_heavy"]:
		var st: Dictionary = m_pk["strikes"][strike_key]
		_check(float(st["distal_peak"]["peak_dps"]) > 500.0, "%dHz %s distal swing" % [hz, strike_key])

	var m_hit: Dictionary = scenarios["hit_reactions_limp"]["metrics"]
	var tiers: Dictionary = m_hit["tiers"]
	_check(int(tiers["light_hit"]["knocked_down_frames"]) == 0, "%dHz light_hit stays standing" % hz)
	_check(int(tiers["heavy_stagger"]["knocked_down_frames"]) == 0, "%dHz heavy_stagger stays standing" % hz)
	_check(float(tiers["launch_tumble"]["pelvis_y_max_m"]) > 2.0, "%dHz launch_tumble airborne" % hz)
	_check(int(tiers["launch_tumble"]["knocked_down_frames"]) >= 25, "%dHz launch_tumble knockdown" % hz)
	_check(int(tiers["sweep_knockdown"]["knocked_down_frames"]) >= 25, "%dHz sweep_knockdown knockdown" % hz)

	var m_move: Dictionary = scenarios["walk_run_jump_upper"]["metrics"]
	var apex_y := float(m_move["jump_apex_y_m"])
	var land_f := int(m_move["jump_land_offset_f60"])
	_check(apex_y >= 4.0 and apex_y <= 4.6, "%dHz jump apex=%.3fm" % [hz, apex_y])
	_check(land_f >= 55 and land_f <= 68, "%dHz jump land=%df" % [hz, land_f])

	var m_grab: Dictionary = scenarios["grab_carry_throw"]["metrics"]
	_check(bool(m_grab["picked_pot"]), "%dHz grab_carry_throw picked_pot" % hz)
	_check(bool(m_grab["grabbed_fighter"]), "%dHz grab_carry_throw grabbed_fighter" % hz)

	var m_chi: Dictionary = scenarios["chi_getup"]["metrics"]
	_check(bool(m_chi["saw_supine_getup"]), "%dHz chi_getup saw_supine_getup" % hz)
	var getup_f := int(m_chi["getup_complete_f60"])
	_check(getup_f > 0 and getup_f <= 120, "%dHz chi_getup complete=%df" % [hz, getup_f])
	_check(float(m_chi["meditate_peak_y_m"]) > 1.4, "%dHz chi_getup meditate levitate" % hz)


func _core_rms_max(sd: Dictionary) -> float:
	var rms: Dictionary = sd["rms_local_diff_deg"]
	return maxf(float(rms["Pelvis"]), maxf(float(rms["Torso"]), float(rms["Head"])))


func _verify_60_vs_120(run_60: Dictionary, run_120: Dictionary) -> void:
	var diff: Dictionary = Probe.compare_runs(run_60, run_120)
	var sc: Dictionary = diff["scenarios"]

	# Pelvis trajectory ceilings across all 6 scenarios (tight on driven motion,
	# wider on chaotic passive ragdoll bounce).
	var pelvis_limits := {
		"idle_puppet": 0.05,
		"punch_kick_chain": 0.15,
		"walk_run_jump_upper": 0.15,
		"grab_carry_throw": 0.15,
		"chi_getup": 0.30,
		"hit_reactions_limp": 0.65,
	}
	for sname in Probe.SCENARIO_ORDER:
		var dp := float(sc[sname]["max_pelvis_pos_diff_m"])
		_check(dp <= float(pelvis_limits[sname]),
			"60v120 %s pelvis=%.4fm <= %.2fm" % [sname, dp, float(pelvis_limits[sname])])

	# Core chain (Pelvis, Torso, Head) RMS orientation stability on driven scenarios.
	_check(_core_rms_max(sc["idle_puppet"]) <= 5.0,
		"60v120 idle_puppet core_rms=%.2fdeg" % _core_rms_max(sc["idle_puppet"]))
	_check(_core_rms_max(sc["walk_run_jump_upper"]) <= 8.0,
		"60v120 walk_run_jump_upper core_rms=%.2fdeg" % _core_rms_max(sc["walk_run_jump_upper"]))
	_check(_core_rms_max(sc["punch_kick_chain"]) <= 12.0,
		"60v120 punch_kick_chain core_rms=%.2fdeg" % _core_rms_max(sc["punch_kick_chain"]))
	_check(_core_rms_max(sc["grab_carry_throw"]) <= 12.0,
		"60v120 grab_carry_throw core_rms=%.2fdeg" % _core_rms_max(sc["grab_carry_throw"]))
	_check(_core_rms_max(sc["chi_getup"]) <= 18.0,
		"60v120 chi_getup core_rms=%.2fdeg" % _core_rms_max(sc["chi_getup"]))

	# High-level cross-rate kinematic parity checks.
	var move60: Dictionary = run_60["scenarios"]["walk_run_jump_upper"]["metrics"]
	var move120: Dictionary = run_120["scenarios"]["walk_run_jump_upper"]["metrics"]
	_check(absf(float(move60["jump_apex_y_m"]) - float(move120["jump_apex_y_m"])) <= 0.10,
		"60v120 jump apex parity")
	_check(abs(int(move60["jump_land_offset_f60"]) - int(move120["jump_land_offset_f60"])) <= 3,
		"60v120 jump landing timing parity")

	var chi60: Dictionary = run_60["scenarios"]["chi_getup"]["metrics"]
	var chi120: Dictionary = run_120["scenarios"]["chi_getup"]["metrics"]
	_check(abs(int(chi60["getup_complete_f60"]) - int(chi120["getup_complete_f60"])) <= 6,
		"60v120 getup timing parity")
	_check(absf(float(chi60["meditate_peak_y_m"]) - float(chi120["meditate_peak_y_m"])) <= 0.10,
		"60v120 meditate peak parity")

	var hit60: Dictionary = run_60["scenarios"]["hit_reactions_limp"]["metrics"]["tiers"]
	var hit120: Dictionary = run_120["scenarios"]["hit_reactions_limp"]["metrics"]["tiers"]
	_check(absf(float(hit60["launch_tumble"]["pelvis_y_max_m"]) - float(hit120["launch_tumble"]["pelvis_y_max_m"])) <= 0.25,
		"60v120 launch apex parity")
	_check(abs(int(hit60["launch_tumble"]["knocked_down_frames"]) - int(hit120["launch_tumble"]["knocked_down_frames"])) <= 10,
		"60v120 launch knockdown parity")
	_check(abs(int(hit60["sweep_knockdown"]["knocked_down_frames"]) - int(hit120["sweep_knockdown"]["knocked_down_frames"])) <= 12,
		"60v120 sweep knockdown parity")

	var global_p := float(diff["global_max_pelvis_pos_diff_m"])
	_check(global_p <= 0.65, "60v120 global max pelvis diff=%.4fm" % global_p)

	print("[FULLBODY_PHYSICS] 60v120 max_pelvis=%.4fm idle=%.4fm move=%.4fm pk=%.4fm grab=%.4fm chi=%.4fm hit=%.4fm" % [
		global_p,
		float(sc["idle_puppet"]["max_pelvis_pos_diff_m"]),
		float(sc["walk_run_jump_upper"]["max_pelvis_pos_diff_m"]),
		float(sc["punch_kick_chain"]["max_pelvis_pos_diff_m"]),
		float(sc["grab_carry_throw"]["max_pelvis_pos_diff_m"]),
		float(sc["chi_getup"]["max_pelvis_pos_diff_m"]),
		float(sc["hit_reactions_limp"]["max_pelvis_pos_diff_m"]),
	])


func _run() -> void:
	await process_frame
	var frame_hz := roundi(1.0 / maxf(0.0001, root.get_process_delta_time()))
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt backend")

	var runs := {}
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var harness := Probe.Harness.new(self, hz)
		var cb := func(_f60: int, _sub: int) -> void:
			_subtick_checks += 1
			_verify_fighter_subtick(harness.a, hz, "A")
			if is_instance_valid(harness.b):
				_verify_fighter_subtick(harness.b, hz, "B")
		var data: Dictionary = await harness.run_all(cb)
		runs[hz] = data
		_verify_rate_run(hz, data)

	for err_key in _subtick_errors:
		_check(false, "subtick %s (%s)" % [err_key, _subtick_errors[err_key]])

	_verify_60_vs_120(runs[60], runs[120])

	print("[FULLBODY_PHYSICS] frame_hz=%d subticks=%d max_z=%.5f max_v=%.2f max_av=%.1f active_gap=%.4fm limp_gap=%.4fm" % [
		frame_hz, _subtick_checks, _subtick_worst_z, _subtick_worst_lin_v,
		_subtick_worst_ang_v, _subtick_worst_active_gap, _subtick_worst_limp_gap,
	])

	if failures > 0:
		printerr("[FULLBODY_PHYSICS] FAIL (%d failures)" % failures)
		quit(1)
	else:
		print("[FULLBODY_PHYSICS] PASS")
		quit(0)
