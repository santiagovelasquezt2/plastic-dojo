extends SceneTree
## Quantitative feel suite for knockdown flop, prone/supine get-up, recovery
## ring VFX, wake-up control return, mirror symmetry, and byte determinism.
## Spec: docs/feel/getup_feel.md. Runs at --fixed-fps 60 and --fixed-fps 120.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const Combat := preload("res://scripts/physics/ground_combat.gd")
const FX := preload("res://scenes/vfx/combat_vfx.tscn")

var hz := 60
var step := 1
var checks := 0
var failures := 0
var _now := 0.0  # lambdas capture locals by value, so cues read this member


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[FAIL] ", label, " ", detail)


func _knee(f: Fighter, limb: String) -> float:
	var thigh: RigidBody3D = f.bodies["Thigh" + limb]
	var shin: RigidBody3D = f.bodies["Shin" + limb]
	return absf(rad_to_deg(angle_difference(thigh.rotation.z, shin.rotation.z)))


func _hip(f: Fighter, limb: String) -> float:
	var thigh: RigidBody3D = f.bodies["Thigh" + limb]
	return rad_to_deg(angle_difference(f.pelvis.rotation.z, thigh.rotation.z)) * f.facing


func _pair(side: int) -> Dictionary:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 4)
	floor_body.position.y = -0.5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	var p1 := Fighter.new()
	p1.facing = side
	p1.position.x = -4.0 * side
	lab.add_child(p1)
	var p2 := Fighter.new()
	p2.facing = -side
	lab.add_child(p2)
	for i in 30 * step:
		await physics_frame
	return {"lab": lab, "p1": p1, "p2": p2}


func _apply_scenario(name: String, p1: Fighter, p2: Fighter, side: int) -> void:
	match name:
		"plain":
			p2.receive_hit(p2, 10, Vector3(5.5 * side, 3.0, 0), false)
		"hazard_back":
			p2.receive_hit(p2, 10, Vector3(-5.5 * side, 3.0, 0), false)
		"ceramic":
			p2.receive_hit(p1, 10, Vector3(4.08 * side, 3.96, 0), false, true)
		"sweep_prone":
			p2.receive_hit(p1, 10, Vector3(5.95 * side, 2.45, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN)
		"staff":
			p2.receive_hit(p1, 10, Vector3(8.66 * side, 0, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN)
		"launch":
			p2.receive_hit(p1, 12, Vector3(3.0 * side, 6.2, 0) * Fighter.H, true, false, Fighter.HitTier.LAUNCH)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt with --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(77)
	await physics_frame

	_check_keypose_and_combat_curves()
	await _check_recovery_vfx()
	var left_summary := await _check_flop_and_rises(-1)
	var right_summary := await _check_flop_and_rises(1)
	_check_mirror_symmetry(left_summary, right_summary)
	for side in [-1, 1]:
		await _check_prone_quadruped_and_slide(side)
		await _check_supine_crest_leads_lean(side)
		await _check_control_return_and_wakeup(side)
	await _check_determinism()

	print("[FEEL_GETUP] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _check_keypose_and_combat_curves() -> void:
	# Motion.PRONE must never collapse knees straight or zero hip split across ticks 0..15.
	for tick in range(0, 16):
		var pose := Motion.sample(Motion.PRONE, float(tick))
		var t := pose.targets()
		var lead_knee := absf(t[10] - t[9])
		var rear_knee := absf(t[6] - t[5])
		_check(lead_knee >= 60.0 and lead_knee <= 135.1, "prone keypose lead knee tucked", [tick, lead_knee])
		_check(rear_knee >= 45.0 and rear_knee <= 135.1, "prone keypose rear knee tucked", [tick, rear_knee])
		if tick >= 5 and tick <= 15:
			var split := absf(t[9] - t[5])
			_check(split >= 45.0, "prone keypose asymmetric hip split", [tick, split])
	# Combat.rise prone quadruped push-up and post-turn stride checks.
	var p0 := Combat.rise(0.0, true, false)
	_check(absf(p0[6] - p0[5]) >= 85.0 and absf(p0[10] - p0[9]) >= 85.0, "combat prone scorpion entry", p0)
	var p10 := Combat.rise(10.0, true, false)
	_check(absf(p10[5] - p10[9]) >= 60.0, "combat prone staggered tuck at t10", p10)
	var p28 := Combat.rise(28.0, true, true)
	_check(p28[1] < 0.0 and p28[1] > -18.0, "combat prone post-turn forward lunge pitch", p28[1])
	_check(p28[3] >= -35.0, "combat prone trail arm clamped <= 35 deg back", p28[3])
	_check(p28[7] >= 55.0, "combat prone lead arm forward reach", p28[7])
	# Combat.rise supine pre-turn uprightness and post-turn forward lean.
	var s11 := Combat.rise(11.0, false, false)
	# T 13990-14040: the trunk is upright and the planted foot near vertical, but
	# the lead knee stays curled (~100 deg) until tick ~14 before it unfolds.
	_check(absf(s11[1]) < 8.0 and absf(s11[5]) < 20.0, "combat supine near-vertical before tick-13 turn", s11)
	_check(s11[9] - s11[10] >= 85.0, "combat supine lead knee still curled at t11", s11)
	var s23 := Combat.rise(23.0, false, false)
	_check(s23[9] - s23[10] <= 40.0 and absf(s23[9]) < 25.0, "combat supine lead leg unfolded by t23", s23)
	var s20 := Combat.rise(20.0, false, true)
	var s27 := Combat.rise(27.0, false, true)
	_check(s20[1] < s27[1] - 6.0, "combat supine post-turn forward lean peaks then settles", [s20[1], s27[1]])


func _check_recovery_vfx() -> void:
	var fx: CombatVFX = FX.instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	# Verify HALO atlas radial softness, inner mist fill, and clean bottom floor fade.
	var atlas: Image = CombatVFX._atlas.get_image()
	var cell := CombatVFX.CELL
	var y0 := (CombatVFX.HALO >> 1) * cell
	var rim_peak := 0.0
	var inner_sum := 0.0
	var inner_n := 0
	var mid_bright := 0
	var bot_max := 0.0
	for y in cell:
		for x in cell:
			var a := atlas.get_pixel(x, y0 + y).a
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * cell * 0.5) / (cell * 0.49)
			if y >= cell / 2:
				if r >= 0.62 and r <= 0.84:
					rim_peak = maxf(rim_peak, a)
				if r >= 0.12 and r <= 0.52:
					inner_sum += a
					inner_n += 1
			if y == cell / 2 and x < cell / 2 and a > 0.20:
				mid_bright += 1
			if y < int(cell * 0.10):
				bot_max = maxf(bot_max, a)
	var inner_ratio := (inner_sum / maxf(1, inner_n)) / maxf(0.001, rim_peak)
	_check(rim_peak >= 0.55 and rim_peak <= 1.0, "halo atlas valid rim peak", rim_peak)
	_check(inner_ratio >= 0.35, "halo atlas mist-filled interior (no hollow moat)", inner_ratio)
	_check(mid_bright >= 16, "halo atlas soft wide radial feather", mid_bright)
	_check(bot_max <= 0.05, "halo atlas clean bottom floor fade", bot_max)

	# Non-floor and floor_recovery lifecycles.
	var pair := await _pair(1)
	var p2: Fighter = pair.p2
	p2.knocked_down = true
	p2._sweep_rise = true
	# Face-up: the compact floor orb. (Face-down gets the prone wash below.)
	p2.bodies.Torso.rotation.z = .6 * p2.facing
	for floor_mode in [false, true]:
		fx.trigger(&"recovery_ring", Vector3(0.0, 0.8, 0.0), p2 if floor_mode else null)
		var prev_w := 0.0
		for i in CombatVFX.LENGTH[&"recovery_ring"] * step:
			fx.advance(1.0 / hz)
			var age := float(i + 1) / step
			_check(fx.mesh.get_surface_count() == 1, "vfx continuous surface", [floor_mode, age])
			if fx.mesh.get_surface_count() != 1:
				continue
			var bounds := fx.mesh.get_aabb()
			var colors: PackedColorArray = fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if not floor_mode and i < 8 * step:
				_check(bounds.size.x >= prev_w - 0.001, "non-floor halo grows monotonically", [age, prev_w, bounds.size.x])
			prev_w = bounds.size.x
			if not floor_mode and i == 5 * step:
				_check(bounds.size.x > Fighter.H * 1.25, "non-floor halo extent at t5", bounds.size.x)
			if floor_mode and age >= 2.0 and age <= 6.0:
				_check(bounds.size.x < 1.24 * Fighter.H, "compact floor orb", [age, bounds.size.x])
				_check(colors.size() >= 15 * 6, "orb + mist + rising wisps quads", [age, colors.size() / 6])
			if age >= 14.0 and age <= 22.0:
				_check(bounds.size.x < (Fighter.H if floor_mode else 2.0), "lingering mist compact", [floor_mode, age, bounds.size.x])
				_check(colors.size() >= 10 * 6, "diffuse mist persists through late decay", [floor_mode, age, colors.size() / 6])
			if i % (4 * step) == 0:
				for c in colors:
					_check(c.a <= 0.50, "translucent recovery vertex alpha", [floor_mode, age, c.a])
					_check(c.g > c.r * 1.20 and c.g > c.b * 1.20, "emerald green tint dominance", [floor_mode, age, c])
		fx.advance(1.0 / hz)
		_check(fx.mesh.get_surface_count() == 0 and fx._bursts.is_empty(), "recovery cue retired cleanly", floor_mode)
	# Review 108: a face-down get-up shows a larger, soft, translucent sphere
	# with a visible green mist still hanging over the deck late in the clip.
	p2.bodies.Torso.rotation.z = -.6 * p2.facing
	fx.trigger(&"recovery_ring", Vector3(0.0, 0.8, 0.0), p2)
	var peak_w := 0.0
	for i in CombatVFX.LENGTH[&"recovery_ring"] * step:
		fx.advance(1.0 / hz)
		var age := float(i + 1) / step
		if fx.mesh.get_surface_count() != 1:
			continue
		var bounds := fx.mesh.get_aabb()
		var colors: PackedColorArray = fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		peak_w = maxf(peak_w, bounds.size.x)
		if age >= 14.0 and age <= 20.0:
			_check(colors.size() >= 5 * 6, "prone wash residual mist visible", [age, colors.size() / 6])
		if i % (4 * step) == 0:
			for c in colors:
				_check(c.a <= 0.50, "prone wash translucent alpha", [age, c.a])
				_check(c.g > c.r * 1.20 and c.g > c.b * 1.20, "prone wash emerald tint", [age, c])
	_check(peak_w >= 1.5 * Fighter.H, "prone wash is a large sphere", peak_w)
	fx.advance(1.0 / hz)
	_check(fx.mesh.get_surface_count() == 0 and fx._bursts.is_empty(), "prone wash retired cleanly")
	pair.lab.free()
	fx.free()


func _check_flop_and_rises(side: int) -> Dictionary:
	var summary := {}
	for name in ["plain", "ceramic", "sweep_prone", "staff", "hazard_back", "launch"]:
		var pair := await _pair(side)
		var p1: Fighter = pair.p1
		var p2: Fighter = pair.p2
		var rings: Array[float] = []
		p2.combat_cue.connect(func(kind, _at):
			if kind == &"recovery_ring":
				rings.append(_now))
		_apply_scenario(name, p1, p2, side)
		var max_kL := 0.0
		var max_kR := 0.0
		var enter := -1.0
		var control := -1.0
		var rise_clip := &""
		var max_y := -INF
		for i in 120 * step:
			var t_now := float(i + 1) / step
			_now = t_now
			await physics_frame
			var pos := p2.pelvis.global_position
			var y := pos.y - p2._ground_y
			max_y = maxf(max_y, y)
			_check(pos.is_finite() and absf(pos.z) < 0.01 and y > -0.05 and y < (4.5 if name == "launch" else 1.35),
				"bounded knockdown/getup trajectory", [name, side, t_now, pos])
			var kL := _knee(p2, "L")
			var kR := _knee(p2, "R")
			_check(kL <= 140.2 and kR <= 140.2, "knee within anatomical passive stop", [name, side, t_now, kL, kR])
			if p2.knocked_down:
				max_kL = maxf(max_kL, kL)
				max_kR = maxf(max_kR, kR)
			elif enter < 0 and p2._motion and p2._motion.clip in [Motion.PRONE, Motion.SUPINE]:
				enter = t_now
				rise_clip = p2._motion.clip
			if control < 0 and not p2.in_hitstun() and i > 4 * step:
				control = t_now
		_check(rings.size() == 1, "single recovery ring", [name, side, rings])
		_check(control > 0 and p2.grounded and not p2.in_hitstun(), "returns to grounded control", [name, side, control])
		if name != "launch":
			# Reference: the green ring opens at tick 3 of the face-up rise (T 13993 / rACw 3832),
			# before the hips have left the dirt. Other knockdowns keep it ahead of the rise.
			var late_ring: bool = name in ["plain", "staff"]
			var ring_ok: bool = enter > 0 and rings.size() == 1 and (rings[0] >= enter - 1.0 and rings[0] <= enter + 5.0 if late_ring else rings[0] < enter)
			_check(ring_ok, "ring timing vs rise entry", [name, side, rings, enter])
			var expected_clip := Motion.PRONE if name in ["sweep_prone", "hazard_back"] else Motion.SUPINE
			_check(rise_clip == expected_clip, "correct prone/supine orientation", [name, side, rise_clip, expected_clip])
			var min_curl := 95.0 if name == "ceramic" else 85.0
			_check(max_kL >= min_curl and max_kR >= min_curl, "bilateral tucked knee curl in flop", [name, side, max_kL, max_kR])
		else:
			_check(max_kL >= 50.0 and max_kR >= 50.0, "launch aerial knee curl (baseline hung one leg at 13-21 deg)", [side, max_kL, max_kR])
		if name == "staff":
			_check(rings.size() == 1 and rings[0] <= 46.0, "staff low-sweep settles near console timing", [side, rings])
			_check(control <= 94.0, "staff total recovery brisk", [side, control])
		summary[name] = {
			"ring": rings[0] if not rings.is_empty() else -1.0,
			"enter": enter, "control": control,
			"dx": p2.pelvis.global_position.x,
		}
		pair.lab.free()
	return summary


func _check_mirror_symmetry(left: Dictionary, right: Dictionary) -> void:
	for name in left:
		var a: Dictionary = left[name]
		var b: Dictionary = right[name]
		_check(absf(a.ring - b.ring) <= 2.0, "mirror symmetry ring timing", [name, a.ring, b.ring])
		_check(absf(a.control - b.control) <= 2.5, "mirror symmetry control timing", [name, a.control, b.control])
		_check(absf(a.dx + b.dx) <= 0.35, "mirror symmetry signed displacement", [name, a.dx, b.dx])


func _check_prone_quadruped_and_slide(side: int) -> void:
	for variant: String in ["sweep_prone", "hazard_back"]:
		var pair := await _pair(side)
		var p1: Fighter = pair.p1
		var p2: Fighter = pair.p2
		var sweep := variant == "sweep_prone"
		_apply_scenario(variant, p1, p2, side)
		var enter := -1.0
		var exit := -1.0
		var origin_x := 0.0
		var last_x := -INF
		var y_at_t8 := 0.0
		var min_lead_knee_early := INF
		var max_split := 0.0
		var entry_pitch_jump := 0.0
		var last_flop_rot := 0.0
		var max_pelvis_vy := 0.0
		var max_com_vy := 0.0
		var trail_arm_ext := 0.0
		for i in 90 * step:
			var t_now := float(i + 1) / step
			if sweep and i == 33 * step:
				p2.set_move(side, true)
			await physics_frame
			var clip: StringName = p2._motion.clip if p2._motion else &""
			if p2.knocked_down:
				last_flop_rot = p2.bodies.Torso.rotation.z
			elif clip == Motion.PRONE:
				var ct := p2._motion.tick
				var x := p2.pelvis.global_position.x * side
				var y := p2.pelvis.global_position.y - p2._ground_y
				var pitch := p2.bodies.Torso.rotation_degrees.z * side
				if enter < 0:
					enter = t_now
					origin_x = x
					entry_pitch_jump = absf(rad_to_deg(angle_difference(last_flop_rot, p2.bodies.Torso.rotation.z)))
					_check(_knee(p2, "L") >= 50.0 and _knee(p2, "R") >= 50.0,
						"prone scorpion flop knee bend at entry", [variant, side, _knee(p2, "L"), _knee(p2, "R")])
				if sweep:
					_check(x >= last_x - 0.015, "monotonic prone slide forward", [side, ct, x, last_x])
					last_x = x
				if ct >= 7.5 and ct <= 8.5:
					y_at_t8 = maxf(y_at_t8, y)
				if ct >= 3.0 and ct <= 12.0:
					var lead_k := _knee(p2, "L") if side > 0 else _knee(p2, "R")
					min_lead_knee_early = minf(min_lead_knee_early, lead_k)
				if ct >= 9.0 and ct <= 19.0:
					var split := absf(rad_to_deg(angle_difference(p2.bodies.ThighL.rotation.z, p2.bodies.ThighR.rotation.z)))
					max_split = maxf(max_split, split)
				max_pelvis_vy = maxf(max_pelvis_vy, p2.pelvis.linear_velocity.y)
				max_com_vy = maxf(max_com_vy, p2._velocity().y)
				if sweep and ct >= 24.0:
					_check(absf(pitch) < 26.0 and y > 0.53, "prone upright by t24", [side, ct, pitch, y])
					var trail_arm: RigidBody3D = p2.bodies.UpperArmR if p2.facing > 0 else p2.bodies.UpperArmL
					var back := -rad_to_deg(angle_difference(p2.bodies.Torso.rotation.z, trail_arm.rotation.z)) * p2.facing
					trail_arm_ext = maxf(trail_arm_ext, back)
			elif enter > 0 and exit < 0:
				exit = t_now
		_check(enter > 0 and exit > enter and exit - enter <= 31.0, "prone rise within 31 ticks", [variant, side, enter, exit])
		_check(entry_pitch_jump < 45.0, "prone smooth flop-to-rise entry", [variant, side, entry_pitch_jump])
		_check(y_at_t8 >= 0.22, "prone quadruped push-up lifts pelvis by tick 8", [variant, side, y_at_t8])
		_check(min_lead_knee_early >= 45.0, "prone no straight-knee plank collapse ticks 3..12", [variant, side, min_lead_knee_early])
		_check(max_split >= (48.0 if sweep else 38.0), "prone staggered split crouch", [variant, side, max_split])
		_check(max_com_vy < 3.85, "prone bounded COM lift velocity", [variant, side, max_com_vy])
		if not sweep:
			_check(max_pelvis_vy <= 2.6, "plain prone no vault pop", [side, max_pelvis_vy])
		else:
			_check(last_x - origin_x > 2.0, "sweep prone slide distance through rise", [side, last_x - origin_x])
			_check(trail_arm_ext <= 140.0, "sweep prone arm stays inside its hinge range", [side, trail_arm_ext])
		pair.lab.free()


func _check_supine_crest_leads_lean(side: int) -> void:
	for variant: String in ["plain", "ceramic"]:
		var pair := await _pair(side)
		var p1: Fighter = pair.p1
		var p2: Fighter = pair.p2
		var ceramic := variant == "ceramic"
		_apply_scenario(variant, p1, p2, side)
		var enter := -1.0
		var exit := -1.0
		var origin_x := 0.0
		var crest_y := -INF
		var crest_tick := -1.0
		var peak_fwd_lean := -INF
		var lean_tick := -1.0
		var head_entry_y := INF
		var max_pelvis_vy := 0.0
		var end_kL := 0.0
		var end_kR := 0.0
		var end_pitch := 0.0
		for i in 105 * step:
			var t_now := float(i + 1) / step
			await physics_frame
			var clip: StringName = p2._motion.clip if p2._motion else &""
			if clip == Motion.SUPINE:
				var ct := p2._motion.tick
				var y := p2.pelvis.global_position.y - p2._ground_y
				var x := p2.pelvis.global_position.x
				# Forward lean relative to final standing facing (-side): positive = leaning forward.
				var fwd_lean := -p2.bodies.Torso.rotation_degrees.z * (-side)
				if enter < 0:
					enter = t_now
					origin_x = x
				if ct <= 3.0:
					head_entry_y = minf(head_entry_y, p2.bodies.Head.global_position.y - p2._ground_y)
				if y > crest_y:
					crest_y = y
					crest_tick = ct
				if ct >= (16.0 if ceramic else 20.0):
					if fwd_lean > peak_fwd_lean:
						peak_fwd_lean = fwd_lean
						lean_tick = ct
				if ceramic:
					_check(absf(x - origin_x) < 0.50, "ceramic supine stays over landing X", [side, ct, x - origin_x])
				max_pelvis_vy = maxf(max_pelvis_vy, p2.pelvis.linear_velocity.y)
				end_kL = _knee(p2, "L")
				end_kR = _knee(p2, "R")
				end_pitch = absf(p2.bodies.Torso.rotation_degrees.z)
			elif enter > 0 and exit < 0:
				exit = t_now
		var lag := lean_tick - crest_tick
		_check(enter > 0 and exit > enter, "supine entered and exited", [variant, side, enter, exit])
		_check(exit - enter <= (29.0 if ceramic else 52.0), "supine duration within spec", [variant, side, exit - enter])
		_check(head_entry_y > 0.08, "supine head stays clear of floor", [variant, side, head_entry_y])
		_check(crest_y >= 0.78, "supine pelvis reaches standing crest", [variant, side, crest_y])
		_check(lag >= 3.0 and lag <= 12.0, "supine pelvis crest leads peak forward lean (~7 ticks)",
			[variant, side, crest_tick, lean_tick, lag, peak_fwd_lean])
		_check(end_pitch <= 18.0, "supine exits upright", [variant, side, end_pitch])
		if not ceramic:
			_check(max_pelvis_vy <= 2.6, "plain supine no vertical launch pop", [side, max_pelvis_vy])
		else:
			_check(end_kL <= 68.0 and end_kR <= 68.0, "ceramic supine exits in compact guard", [side, end_kL, end_kR])
		pair.lab.free()


func _check_control_return_and_wakeup(side: int) -> void:
	# 1. Event ordering & input lockout (existing behaviour, unchanged) on plain supine.
	var pair := await _pair(side)
	var p1: Fighter = pair.p1
	var p2: Fighter = pair.p2
	var t_now := 0.0
	var t_hip_min := -1.0
	var min_hip_y := INF
	var t_ring := -1.0
	var t_rise := -1.0
	var t_plant := -1.0
	var t_upright := -1.0
	var t_control_neutral := -1.0
	var ev := {"ring": -1.0}
	p2.combat_cue.connect(func(kind, _at):
		if kind == &"recovery_ring" and ev.ring < 0:
			ev.ring = _now)
	_apply_scenario("plain", p1, p2, side)
	for i in 105 * step:
		t_now = float(i + 1) / step
		_now = t_now
		# Press punch during knockdown and very early rise — must NOT fire prematurely.
		if i == 10 * step or (t_rise > 0 and t_now == t_rise + 5.0):
			p2.press(&"punch", Vector2(-side, 0))
		await physics_frame
		var y := p2.pelvis.global_position.y - p2._ground_y
		if p2.knocked_down and y < min_hip_y:
			min_hip_y = y
			t_hip_min = t_now
		if p2.knocked_down or (p2._getup_clip != &"" and p2._getup_clock < 20.0):
			_check(p2.action == &"", "input locked during knockdown and early rise", [side, t_now, p2.action])
		if t_rise < 0 and p2._getup_clip == Motion.SUPINE:
			t_rise = t_now
		if t_rise > 0 and t_plant < 0 and not p2._plants.is_empty():
			t_plant = t_now
		if t_rise > 0 and t_upright < 0 and absf(p2.bodies.Torso.rotation_degrees.z) < 22.0 and y > 0.60:
			t_upright = t_now
		if t_control_neutral < 0 and not p2.in_hitstun() and i > 4 * step:
			t_control_neutral = t_now
	t_ring = ev.ring
	_check(t_hip_min > 0 and t_rise > t_hip_min and t_ring >= t_rise and t_ring - t_rise <= 5.0,
		"event order hip_min -> rise -> ring (tick 3)", [side, t_hip_min, t_rise, t_ring])
	_check(t_plant >= t_rise and t_upright > t_plant and t_control_neutral >= t_upright,
		"event order rise -> plant -> upright -> control", [side, t_rise, t_plant, t_upright, t_control_neutral])
	pair.lab.free()


func _record_trace(scenario: String) -> PackedByteArray:
	seed(91)
	var pair := await _pair(1)
	var p1: Fighter = pair.p1
	var p2: Fighter = pair.p2
	_apply_scenario(scenario, p1, p2, 1)
	var out := PackedByteArray()
	for i in 95 * step:
		if scenario == "sweep_prone" and i == 33 * step:
			p2.set_move(1, true)
		await physics_frame
		var row := PackedFloat32Array([
			float(int(p2.knocked_down)), float(int(p2.in_hitstun())),
			float(p2.facing), float(p2.action == &"punch"),
		])
		for part in p2._parts:
			row.append_array([part.global_position.x, part.global_position.y, part.rotation.z, part.angular_velocity.z])
		out.append_array(row.to_byte_array())
	pair.lab.free()
	return out


func _check_determinism() -> void:
	for scenario in ["plain", "ceramic", "sweep_prone"]:
		var a := await _record_trace(scenario)
		var b := await _record_trace(scenario)
		_check(a.size() > 0 and a == b, "byte-identical getup determinism", [scenario, a.size()])
