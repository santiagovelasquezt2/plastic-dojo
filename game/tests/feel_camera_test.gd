extends SceneTree
## Quantitative camera feel verification suite (docs/feel/camera_motion.md).
## Verifies C1-smooth visibility barriers, KO and respawn framing, progressive 2P duel
## framing, zoom stillness/hysteresis, 150-235 ms jump apex lag, knockdown
## launch protection, 4P wide framing, live bot-match kinematics, byte-identical
## determinism, and 60 Hz / 120 Hz cross-rate parity.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const H := ArenaCamera.H
const SAFE := Rect2(0.05, 0.05, 0.90, 0.90)

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			var msg := "[FEEL_CAMERA] FAIL %d Hz %s" % [hz, label]
			if detail != null:
				msg += " (%s)" % str(detail)
			printerr(msg)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz != 60 and hz != 120:
		hz = 60
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_soft_barrier_calculus()
	_ko_and_respawn_duel()
	_match_end_shot()
	_close_to_mid_duel_progression()
	_zoom_hysteresis_and_stillness()
	_jump_vertical_apex_lag()
	_retail_jump_with_real_fighters()
	_launch_knockdown_visibility_and_smoothness()
	_launch_pullback_matches_retail()
	_brawl_4p_framing_and_smoothness()
	_scripted_bot_like_match()
	await _live_bot_match_feel_envelope()
	_determinism_and_cross_rate_parity()
	if failures == 0:
		print("[FEEL_CAMERA] PASS %d Hz %d checks" % [hz, checks])
	else:
		printerr("[FEEL_CAMERA] FAILED %d Hz %d/%d checks" % [hz, failures, checks])
	quit(1 if failures > 0 else 0)


func _aperture(fov_deg := 35.0) -> float:
	return 2.0 * tan(deg_to_rad(fov_deg * 0.5))


func _pose_fighter(f: ActiveRagdollFighter, hip: Vector3, grounded_flag: bool, kd_flag: bool) -> void:
	f.grounded = grounded_flag
	f.knocked_down = kd_flag
	f.pelvis.global_position = hip
	f.bodies.Torso.global_position = hip + Vector3(0.0, 0.36, 0.0)
	f.bodies.Head.global_position = hip + Vector3(0.0, 0.68, 0.0)
	for name_key: StringName in f.bodies.keys():
		if name_key == &"Pelvis" or name_key == &"Torso" or name_key == &"Head":
			continue
		var part: RigidBody3D = f.bodies[name_key]
		if str(name_key).begins_with("Shin") or str(name_key).begins_with("Thigh"):
			part.global_position = hip + Vector3(0.0, -0.42, 0.0)
		else:
			part.global_position = hip + Vector3(0.22 * f.facing, 0.32, 0.0)


func _soft_barrier_calculus() -> void:
	# 1. Interior identity & strict upper containment for _soft_max_bound.
	var limit := 10.0
	var cushion := 1.2
	var start := limit - cushion
	for i in 12:
		var x := start - float(i) * 0.4
		_check(is_equal_approx(ArenaCamera._soft_max_bound(x, limit, cushion), x),
				"soft_max identity %d" % i)
	# C1 continuity across start (slope = 1 from both sides).
	var eps := 0.0005
	var f_minus := ArenaCamera._soft_max_bound(start - eps, limit, cushion)
	var f_at := ArenaCamera._soft_max_bound(start, limit, cushion)
	var f_plus := ArenaCamera._soft_max_bound(start + eps, limit, cushion)
	_check(absf(f_at - start) < 1e-6, "soft_max C0 at entry")
	_check(absf((f_at - f_minus) / eps - 1.0) < 0.002, "soft_max left slope = 1")
	_check(absf((f_plus - f_at) / eps - 1.0) < 0.002, "soft_max right slope = 1")
	# Strict monotonicity and strict asymptotic bound < limit.
	var prev := start
	for i in range(1, 21):
		var x := start + float(i) * 0.5
		var y := ArenaCamera._soft_max_bound(x, limit, cushion)
		_check(y > prev and y < limit, "soft_max monotone & bounded step %d" % i, [x, y])
		prev = y
	_check(ArenaCamera._soft_max_bound(limit + 100.0, limit, cushion) < limit, "soft_max extreme bound")

	# 2. Symmetric _soft_min_bound checks.
	var floor_lim := 6.0
	var min_start := floor_lim + cushion
	for i in 10:
		var x := min_start + float(i) * 0.5
		_check(is_equal_approx(ArenaCamera._soft_min_bound(x, floor_lim, cushion), x),
				"soft_min identity %d" % i)
	var m_minus := ArenaCamera._soft_min_bound(min_start - eps, floor_lim, cushion)
	var m_at := ArenaCamera._soft_min_bound(min_start, floor_lim, cushion)
	var m_plus := ArenaCamera._soft_min_bound(min_start + eps, floor_lim, cushion)
	_check(absf((m_at - m_minus) / eps - 1.0) < 0.002, "soft_min left slope = 1")
	_check(absf((m_plus - m_at) / eps - 1.0) < 0.002, "soft_min right slope = 1")
	var prev_min := min_start
	for i in range(1, 16):
		var x := min_start - float(i) * 0.5
		var y := ArenaCamera._soft_min_bound(x, floor_lim, cushion)
		_check(y < prev_min and y > floor_lim, "soft_min monotone & bounded step %d" % i, [x, y])
		prev_min = y
	_check(ArenaCamera._soft_min_bound(floor_lim - 80.0, floor_lim, cushion) > floor_lim, "soft_min extreme bound")

	# 3. _soft_clamp_range checks.
	var lo := -3.0
	var hi := 5.0
	var rc := 1.0
	for i in 12:
		var x := lerpf(-12.0, 14.0, float(i) / 11.0)
		var y := ArenaCamera._soft_clamp_range(x, lo, hi, rc)
		_check(y > lo and y < hi, "soft_clamp_range strict interior %d" % i, [x, y])
	_check(is_equal_approx(ArenaCamera._soft_clamp_range(1.0, lo, hi, rc), 1.0), "soft_clamp_range center identity")
	_check(is_equal_approx(ArenaCamera._soft_clamp_range(1.0, 2.0, 2.0, rc), 2.0), "soft_clamp_range degenerate range")
	var r_hi := hi - rc
	var rh_l := (ArenaCamera._soft_clamp_range(r_hi, lo, hi, rc) - ArenaCamera._soft_clamp_range(r_hi - eps, lo, hi, rc)) / eps
	var rh_r := (ArenaCamera._soft_clamp_range(r_hi + eps, lo, hi, rc) - ArenaCamera._soft_clamp_range(r_hi, lo, hi, rc)) / eps
	_check(absf(rh_l - 1.0) < 0.002 and absf(rh_r - 1.0) < 0.002, "soft_clamp_range C1 upper entry")
	var r_lo := lo + rc
	var rl_l := (ArenaCamera._soft_clamp_range(r_lo, lo, hi, rc) - ArenaCamera._soft_clamp_range(r_lo - eps, lo, hi, rc)) / eps
	var rl_r := (ArenaCamera._soft_clamp_range(r_lo + eps, lo, hi, rc) - ArenaCamera._soft_clamp_range(r_lo, lo, hi, rc)) / eps
	_check(absf(rl_l - 1.0) < 0.002 and absf(rl_r - 1.0) < 0.002, "soft_clamp_range C1 lower entry")


# A KO and the return of the KO'd fighter in a live 2P match, on the match's
# own per-seat respawn. Reference:
# - no KO zoom pulse (4RphqKqOZOE 36.2-36.8 s: scale 0.993-1.007);
# - the dead fighter is no target (5bfIZyc1oE0 347.25 s: victim out of frame
#   0.25 s after the KO) and the camera stays on the survivor (112.5-114.5 s);
# - the survivor is reframed in about two seconds (114.8-117.0 s);
# - only the KO'd fighter returns, 3.0 s later, with no camera cut
#   (76.68 -> 79.68 s and 124.16 -> 127.16 s; no cut at 75-81 s).
func _ko_and_respawn_duel() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size
	# The KO'd seat returns at its spawn point. Keep the survivor on the other side.
	var side := -signf(arena._spawn_point(1).x - arena.stage.global_position.x)
	_pose_fighter(p1, Vector3(side * 0.6, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(-side * 0.6, 0.9, 0.0), true, false)
	cam.reset_tracking(Vector3(0.0, 1.3, 9.5))
	cam._initialized = false
	cam._physics_process(0.0)
	for _t in hz:
		cam._physics_process(dt)
	var duel := cam.global_position
	_check(cam._duel, "close duel framing before the KO")

	# The last hit sends the body away from the survivor at 12 m/s.
	p2.health = 0
	var previous := duel
	var out_at := -1.0
	var max_step := 0.0
	var first_step := 0.0
	for step in int(2.2 * hz):
		var t := float(step + 1) * dt
		_pose_fighter(p2, Vector3(-side * (0.6 + 12.0 * t), maxf(0.3, 0.9 + 3.0 * t - 6.0 * t * t), 0.0), false, true)
		cam._physics_process(dt)
		var pos := cam.global_position
		_check(pos.z >= previous.z - 0.0005, "no KO zoom-in at %.2f s" % t, [previous.z, pos.z])
		_check((pos.x - duel.x) * side > -0.002, "the shot never goes with the body at %.2f s" % t, pos.x)
		_check(is_equal_approx(pos.z, cam._center.z), "no KO lens on top of tracking at %.2f s" % t)
		var moved := pos.distance_to(previous) * float(hz) / 60.0
		max_step = maxf(max_step, moved)
		if step == 0:
			first_step = moved
		var uv := cam.unproject_position(p2.pelvis.global_position) / size
		if out_at < 0.0 and (uv.x > 1.0 or uv.x < 0.0 or uv.y > 1.0 or uv.y < 0.0):
			out_at = t
		var keep := cam.unproject_position(p1.pelvis.global_position) / size
		_check(SAFE.has_point(keep), "survivor stays in the shot at %.2f s" % t, keep)
		previous = pos
	_check(out_at > 0.0 and out_at <= 0.40, "dead body is out of frame within 0.4 s", out_at)
	_check(first_step < 0.01, "the KO tick does not move the picture", first_step)
	_check(max_step < 0.08, "eased reframe to the survivor (no cut)", max_step)
	var centred := cam.unproject_position(p1.pelvis.global_position).x / size.x
	_check(absf(centred - 0.5) < 0.03 and absf(previous.z - cam.min_distance) < 0.15,
			"survivor reframed 2.2 s after the KO", [centred, previous.z])
	print("[FEEL_CAMERA] info KO: body out of frame at %.2f s, lens %.2f -> %.2f m, peak step %.3f m" % [
			out_at, duel.z, previous.z, max_step])

	# The survivor walks on to the far side of the glade while the KO'd fighter waits.
	for step in int(1.35 * hz):
		_pose_fighter(p1, Vector3(side * (0.6 + 4.0 * float(step + 1) * dt), 0.9, 0.0), true, false)
		cam._physics_process(dt)
	previous = cam.global_position
	var alone := previous
	var survivor_at := p1.pelvis.global_position

	# The match returns only the KO'd seat, at a mark away from the fight, and
	# tells the camera the mark one second before (glade_match.gd
	# _step_respawns). Its own count runs here to that tick. Reference: the bar is
	# back 3.0 s after the KO and the fighter is in the picture from his first
	# visible frame, with no cut (5bfIZyc1oE0 76.760 -> 79.763 s, in view
	# 79.8-79.9 s, landed 80.163 s; cOZJkHw1MEw 106.8-108.3 s). The zoom is flat
	# through the return (cOZJkHw1MEw 107.53-107.93 s: distance x1.000-1.002;
	# 1ueveCIqD-Q 36.4-38.2 s: scale 0.985-1.00).
	var lead := roundi(cam.EXPECT_SECONDS * hz)
	arena._step_respawns(1)
	arena._step_respawns(arena._respawn_delay() - lead)
	_check(1 in arena._respawn_marks, "the match announces the mark of the return")
	var mark: Vector3 = arena._respawn_marks.get(1, arena._spawn_point(1))
	var gap := absf(mark.x - survivor_at.x)
	_check(gap > 4.1 * H, "the fighter returns far from the survivor", gap)
	var back: ActiveRagdollFighter = null
	var drop_y := 0.0
	var land_y := 0.0
	var drop_v := 0.0
	var lost := 0
	var closed := 0.0
	var near_low := INF
	var near_high := 0.0
	var before_y := 0.0
	var bump := 0.0
	max_step = 0.0
	for step in lead + 2 * hz:
		var t := float(step - lead) * dt
		if step > 0:
			arena._step_respawns(1)
		if back == null and arena.fighters[1] != p2:
			back = arena.fighters[1]
			_check(step == lead, "the fighter returns one second after the announcement", step)
			_check(arena.fighters[0] == p1 and p1.pelvis.global_position == survivor_at and p1.health > 0,
					"the respawn does not reset the survivor")
			_check(not is_instance_valid(p2) and back.health > 0, "only the KO'd seat returns")
			drop_y = back.pelvis.global_position.y
			land_y = drop_y - arena.RESPAWN_DROP
			before_y = cam.global_position.y
		if back != null:
			# He drops onto the mark.
			drop_v -= 9.8 * dt
			drop_y = maxf(land_y, drop_y + drop_v * dt)
			_pose_fighter(back, Vector3(mark.x, drop_y, 0.0), drop_y <= land_y, false)
		cam._physics_process(dt)
		var pos := cam.global_position
		var moved := pos.distance_to(previous) * float(hz) / 60.0
		max_step = maxf(max_step, moved)
		if back == null:
			closed = maxf(closed, previous.z - pos.z)
		else:
			if step == lead:
				first_step = moved
			var uv := cam.unproject_position(back.pelvis.global_position) / size
			lost += 0 if SAFE.has_point(uv) else 1
			if t <= 0.5:
				bump = maxf(bump, absf(pos.y - before_y))
		if absf(t) <= 0.2:
			near_low = minf(near_low, pos.z)
			near_high = maxf(near_high, pos.z)
		var keep := cam.unproject_position(p1.pelvis.global_position) / size
		_check(SAFE.has_point(keep), "survivor stays in the shot during the return at %.2f s" % t, keep)
		previous = pos
	_check(back != null, "the KO'd fighter returns")
	_check(closed < 0.0005, "the lens does not close while the shot opens for the return", closed)
	# A critically damped spring starts a move of d metres with a first step of
	# about d * (omega * dt)^2 / 2: centimetres here. A cut would be metres.
	_check(first_step < 0.10, "the respawn tick is no cut", first_step)
	_check(max_step < 0.60, "the shot eases to the returning fighter", max_step)
	_check(lost == 0, "the returning fighter is in the picture from his first tick", lost)
	_check(near_high / near_low < 1.01, "the zoom is flat through the return", [near_low, near_high])
	_check(bump < 0.05, "the shot does not go up with the fighter who drops in", bump)
	_check(previous.z > alone.z + 1.0, "the lens has widened for the pair", [alone.z, previous.z])
	for f: ActiveRagdollFighter in arena.fighters:
		var uv := cam.unproject_position(f.pelvis.global_position) / size
		_check(SAFE.has_point(uv), "both fighters framed after the return", uv)
	print("[FEEL_CAMERA] info respawn: gap %.2f m, lens %.2f -> %.2f m, %.3f to %.3f m within 0.2 s of the return, picture up %.3f m in the drop, peak step %.3f m" % [
			gap, alone.z, previous.z, near_low, near_high, bump, max_step])
	arena.free()


# Reference match end. 4RphqKqOZOE (4P Glade, time limit, 30000/1001 fps): the
# clock shows 00:00 from frame 2111 (70.44 s) for the last second of the match.
# There is no step in the zoom. From 71.47 s the view closes on the winner. At
# 72.4 s the winner is in the middle of the picture (49.8% across), 40-42% of
# the picture height tall, the soles 74% down, and two of the others are out of
# the frame. The picture is almost at rest at 72.907 s and stays to 73.374 s.
# 5bfIZyc1oE0 (2P, score limit): last KO at 346.88 s, then a smooth zoom-in with
# no dip to 348.4 s. cOZJkHw1MEw 255.9-257.6 s: the view closes on the fighters.
func _match_end_shot() -> void:
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size
	for count: int in [4, 2]:
		var arena: Arena = MATCH.instantiate()
		arena.player_count = count
		root.add_child(arena)
		var cam: ArenaCamera = arena.camera
		cam.hold_opening = false
		var label := "%dP match end" % count
		var winner: ActiveRagdollFighter = arena.fighters[0]
		# The reference picture at 71.2 s: winner and one opponent together on the
		# right, the others on and above the branch on the left.
		var spots: Array[Vector3] = [Vector3(3.0, 0.78, 0), Vector3(3.6, 0.78, 0),
				Vector3(-3.6, 2.7, 0), Vector3(-3.3, 4.4, 0)]
		if count == 2:
			spots = [Vector3(1.0, 0.78, 0), Vector3(-1.0, 0.78, 0)]
		for i in count:
			_pose_fighter(arena.fighters[i], spots[i], true, false)
		cam._initialized = false
		cam._physics_process(0.0)
		for _t in 2 * hz:
			cam._physics_process(dt)
		var play := cam.global_position
		if count == 2:
			# The last KO ends the match.
			arena.fighters[1].health = 0
		cam.close_on([winner])
		var previous := play
		var first_step := 0.0
		var max_step := 0.0
		var widest := play.z
		var at_096 := Vector2.ZERO
		for step in roundi(1.47 * hz):
			var t := float(step + 1) * dt
			if count == 2:
				_pose_fighter(arena.fighters[1], Vector3(-1.0 - 12.0 * t, maxf(0.3, 0.78 + 3.0 * t - 6.0 * t * t), 0), false, true)
			cam._physics_process(dt)
			var pos := cam.global_position
			var moved := pos.distance_to(previous) * float(hz) / 60.0
			if step == 0:
				first_step = moved
			max_step = maxf(max_step, moved)
			widest = maxf(widest, pos.z)
			_check(pos.z <= previous.z + 0.0005, label + ": the lens only goes in at %.2f s" % t, [previous.z, pos.z])
			if step == roundi(0.96 * hz) - 1:
				at_096 = cam.unproject_position(winner.pelvis.global_position) / size
			previous = pos
		# The old punch-in moved the lens 2.2 m on this tick. A spring that
		# starts from rest moves it less than 5 cm.
		_check(first_step < 0.05, label + ": no step in the zoom on the end tick", first_step)
		_check(max_step < 0.30, label + ": the view closes with no cut", max_step)
		var soles := cam.unproject_position(winner.pelvis.global_position - Vector3(0, 0.733, 0)) / size
		var top := cam.unproject_position(winner.pelvis.global_position + Vector3(0, H - 0.733, 0)) / size
		if count == 4:
			_check(absf(at_096.x - 0.498) < 0.03, label + ": winner in the middle 0.96 s after the end", at_096)
			_check(absf(soles.x - 0.498) < 0.015, label + ": winner in the middle of the end shot", soles)
			_check(soles.y - top.y > 0.385 and soles.y - top.y < 0.435, label + ": winner 40-42% of the picture height", soles.y - top.y)
			_check(absf(soles.y - 0.742) < 0.02, label + ": soles 74% down the picture", soles.y)
			var out := 0
			for i in range(1, count):
				var uv := cam.unproject_position(arena.fighters[i].pelvis.global_position) / size
				if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
					out += 1
			_check(out >= 2, label + ": the end shot leaves the far fighters", out)
		else:
			_check(absf(soles.x - 0.5) < 0.03 and soles.y - top.y > 0.36, label + ": the lens is on the winner 1.47 s after the last KO", [soles, top])
			_check(widest < play.z + 0.001, label + ": no dip in the zoom after the last KO", [play.z, widest])
			_check(play.z / previous.z > 1.10, label + ": smooth zoom-in after the last KO", play.z / previous.z)
		print("[FEEL_CAMERA] info %s: lens %.2f -> %.2f m at 1.47 s, winner at %.3f across, %.3f tall, soles %.3f down, peak step %.3f m" % [
				label, play.z, previous.z, soles.x, soles.y - top.y, soles.y, max_step])
		# The last picture stays for the half second of the reference freeze.
		cam.hold_winner()
		var held := cam.global_position
		for step in hz / 2:
			_pose_fighter(winner, spots[0] + Vector3(0.02 * float(step), 0, 0), true, false)
			cam._physics_process(dt)
		_check(cam.global_position == held, label + ": the picture stays in the hold")
		# A new round has the whole cast again.
		for i in count:
			arena.fighters[i].health = 100
			_pose_fighter(arena.fighters[i], spots[i], true, false)
		cam.reset_tracking(Vector3(0.0, 1.3, 12.0))
		cam.frame_opening(true)
		for _t in hz:
			cam._physics_process(dt)
		for i in count:
			var uv := cam.unproject_position(arena.fighters[i].pelvis.global_position) / size
			_check(SAFE.has_point(uv), label + ": P%d is in the shot of the next round" % (i + 1), uv)
		arena.free()


func _close_to_mid_duel_progression() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)

	# Sweep spacing from 0.6 m to 7.6 m in 0.35 m steps, settling each point.
	var gaps := PackedFloat64Array()
	var depths := PackedFloat64Array()
	var blends := PackedFloat64Array()
	for i in 21:
		var gap := 0.6 + float(i) * 0.35
		_pose_fighter(p1, Vector3(-gap * 0.5, 0.9, 0.0), true, false)
		_pose_fighter(p2, Vector3(gap * 0.5, 0.9, 0.0), true, false)
		cam.reset_tracking(Vector3(0.0, 1.3, 9.5))
		cam._initialized = false
		cam._physics_process(0.0)
		for _t in hz:
			cam._physics_process(dt)
		gaps.append(gap)
		depths.append(cam.global_position.z)
		blends.append(cam._duel_blend)
		_check(cam.global_position.z >= 5.5 and cam.global_position.z <= cam.max_distance,
				"valid duel depth at %.2fm" % gap, cam.global_position.z)
		if i > 0:
			_check(blends[i] <= blends[i - 1] + 1e-5, "duel_blend non-increasing at %.2fm" % gap)

	# Close duel framing (gap <= 1.30 m): fighter occupies ~43% of viewport height.
	var ap := _aperture()
	for i in 3:
		var h_frac := H / (depths[i] * ap)
		_check(h_frac >= 0.41 and h_frac <= 0.45, "close duel height frac at %.2fm" % gaps[i], h_frac)
	# Monotonicity and bounded gain across progressive band (no 7.7 m/m cliff!).
	var max_gain := 0.0
	for i in range(1, gaps.size()):
		var dz := depths[i] - depths[i - 1]
		var dg := gaps[i] - gaps[i - 1]
		_check(dz >= -0.02, "depth non-decreasing at gap %.2fm" % gaps[i], [depths[i - 1], depths[i]])
		if gaps[i] <= 3.5:
			max_gain = maxf(max_gain, dz / dg)
	_check(max_gain < 2.9, "progressive duel slope < 2.9 m/m (baseline cliff was 7.7)", max_gain)
	# Mid-duel framing around 3.05-3.40 m matches ragdoll_physics_test [5.6, 5.9) H.
	var z_mid := depths[7] # gap = 3.05 m
	_check(z_mid / H >= 5.6 and z_mid / H < 5.9, "mid duel framing 3.05m in [5.6, 5.9)H", z_mid / H)

	# Continuous crossing of 4.1 H (6.97 m): walk smoothly from 5.5 m to 7.8 m, zero single-tick jump!
	cam.reset_tracking(Vector3(0.0, 1.3, 10.5))
	var prev_pos := Vector3.INF
	var max_step_60 := 0.0
	for step in 2 * hz:
		var u := float(step) / float(2 * hz)
		var gap := lerpf(5.5, 7.8, u)
		_pose_fighter(p1, Vector3(-gap * 0.5, 0.9, 0.0), true, false)
		_pose_fighter(p2, Vector3(gap * 0.5, 0.9, 0.0), true, false)
		cam._physics_process(dt)
		if prev_pos.is_finite():
			var d_60 := cam.global_position.distance_to(prev_pos) * float(hz) / 60.0
			max_step_60 = maxf(max_step_60, d_60)
		prev_pos = cam.global_position
	_check(max_step_60 < 0.08, "continuous crossing of 4.1H (no mode-switch snap)", max_step_60)
	_check(is_zero_approx(cam._duel_blend) and not cam._duel, "duel blend reaches exact 0 above 4.1H")

	# Grounded melee Y-deadzone: small 0.45 m bobbing does not pump close-duel depth.
	_pose_fighter(p1, Vector3(-0.5, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.5, 0.9, 0.0), true, false)
	cam.reset_tracking(Vector3(0.0, 1.1, 6.27))
	cam._initialized = false
	cam._physics_process(0.0)
	var base_z := cam.global_position.z
	var max_bob_dz := 0.0
	for step in hz:
		var bob := 0.45 * absf(sin(TAU * float(step) / float(hz)))
		_pose_fighter(p1, Vector3(-0.5, 0.9 + bob, 0.0), true, false)
		cam._physics_process(dt)
		max_bob_dz = maxf(max_bob_dz, absf(cam.global_position.z - base_z))
	_check(max_bob_dz < 0.06, "melee Y-deadzone prevents crouch/bob zoom pump", max_bob_dz)
	arena.free()


func _zoom_hysteresis_and_stillness() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)

	# 1. Close melee micro-sway (+-6 cm) should keep zoom almost completely still.
	_pose_fighter(p1, Vector3(-0.55, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.55, 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	var still_count := 0
	var max_sway_rate := 0.0
	var prev_z := cam.global_position.z
	for step in int(1.5 * hz):
		var sway := 0.06 * sin(TAU * 2.5 * float(step) * dt)
		_pose_fighter(p1, Vector3(-0.55 + sway, 0.9, 0.0), true, false)
		_pose_fighter(p2, Vector3(0.55 - sway, 0.9, 0.0), true, false)
		cam._physics_process(dt)
		var rate := absf(log(cam.global_position.z / prev_z) / dt)
		max_sway_rate = maxf(max_sway_rate, rate)
		if rate <= 0.03:
			still_count += 1
		prev_z = cam.global_position.z
	var still_frac := float(still_count) / float(int(1.5 * hz))
	_check(still_frac >= 0.90, "close melee micro-sway stillness >= 0.90", still_frac)
	_check(max_sway_rate < 0.05, "close melee micro-sway max zoom rate < 0.05/s", max_sway_rate)

	# 2. Step pull-out vs push-in curves (1.1 m <-> 4.8 m).
	var out_peak_rate := 0.0
	var out_peak_accel := 0.0
	var out_half_t := -1.0
	_pose_fighter(p1, Vector3(-0.55, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.55, 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	var z_start_out := cam.global_position.z
	_pose_fighter(p1, Vector3(-2.4, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(2.4, 0.9, 0.0), true, false)
	var out_zs := PackedFloat64Array([z_start_out])
	for step in 2 * hz:
		cam._physics_process(dt)
		out_zs.append(cam.global_position.z)
	var z_end_out := out_zs[-1]
	var prev_r := 0.0
	for i in range(1, out_zs.size()):
		var r := absf(log(out_zs[i] / out_zs[i - 1]) / dt)
		out_peak_rate = maxf(out_peak_rate, r)
		if i > 1:
			out_peak_accel = maxf(out_peak_accel, absf(r - prev_r) / dt)
		prev_r = r
		if out_half_t < 0.0 and out_zs[i] >= lerpf(z_start_out, z_end_out, 0.5):
			out_half_t = float(i) * dt

	# Now step back in (4.8 m -> 1.1 m), grounded AND airborne.
	var in_peak_rate := 0.0
	var in_half_t := -1.0
	var z_start_in := cam.global_position.z
	_pose_fighter(p1, Vector3(-0.55, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.55, 0.9, 0.0), true, false)
	var in_zs := PackedFloat64Array([z_start_in])
	for step in 3 * hz:
		cam._physics_process(dt)
		in_zs.append(cam.global_position.z)
	var z_end_in := in_zs[-1]
	for i in range(1, in_zs.size()):
		var r := absf(log(in_zs[i] / in_zs[i - 1]) / dt)
		in_peak_rate = maxf(in_peak_rate, r)
		if in_half_t < 0.0 and in_zs[i] <= lerpf(z_start_in, z_end_in, 0.5):
			in_half_t = float(i) * dt

	_check(out_peak_rate > 0.35 and out_peak_rate < 1.35, "2P pull-out peak rate calm", out_peak_rate)
	_check(in_peak_rate > 0.30 and in_peak_rate < 0.95, "2P push-in peak rate calm", in_peak_rate)
	_check(out_half_t >= 0.20 and out_half_t <= 0.48, "2P pull-out half-time", out_half_t)
	_check(in_half_t >= 0.34 and in_half_t <= 0.60, "2P push-in half-time", in_half_t)
	_check(in_half_t >= out_half_t - 0.02, "push-in calmer than or equal to pull-out", [out_half_t, in_half_t])
	_check(out_peak_accel < 16.0, "pull-out accel bounded (no snap)", out_peak_accel)

	# Airborne close-duel push-in must NOT slam inward at 10/s!
	_pose_fighter(p1, Vector3(-2.4, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(2.4, 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	_pose_fighter(p1, Vector3(-0.55, 1.8, 0.0), false, false)
	_pose_fighter(p2, Vector3(0.55, 0.9, 0.0), true, false)
	var air_in_peak := 0.0
	var p_z := cam.global_position.z
	for step in hz:
		cam._physics_process(dt)
		air_in_peak = maxf(air_in_peak, absf(log(cam.global_position.z / p_z) / dt))
		p_z = cam.global_position.z
	_check(air_in_peak < 0.95, "airborne close duel push-in calm (< 0.95/s)", air_in_peak)
	arena.free()


func _jump_vertical_apex_lag() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size
	var jump_dur := 1.15
	var jump_rise := 3.35

	for gap: float in [1.0, 2.5, 4.5]:
		_pose_fighter(p1, Vector3(-gap * 0.5, 0.9, 0.0), true, false)
		_pose_fighter(p2, Vector3(gap * 0.5, 0.9, 0.0), true, false)
		cam.reset_tracking(Vector3(0.0, 1.3, 9.5))
		cam._initialized = false
		cam._physics_process(0.0)
		for _s in hz / 2:
			cam._physics_process(dt)
		var base_cam_y := cam.global_position.y
		var f_max_y := -999.0
		var f_apex := 0
		var c_max_y := -999.0
		var c_apex := 0
		var c_max_z := -999.0
		var c_widest := 0
		var early_rise := 0.0
		var min_head_uv := 1.0
		var max_head_uv := 0.0
		var prev_y := base_cam_y
		var prev_vy := 0.0
		var max_jump_dy_jump := 0.0
		var total_steps := int(1.8 * hz)
		for step in range(1, total_steps + 1):
			var t := float(step) * dt
			var u := t / jump_dur
			var rise := jump_rise * 4.0 * u * (1.0 - u) if u <= 1.0 else 0.0
			var air := u > 0.0 and u < 1.0
			_pose_fighter(p1, Vector3(-gap * 0.5, 0.9 + rise, 0.0), not air, false)
			_pose_fighter(p2, Vector3(gap * 0.5, 0.9, 0.0), true, false)
			cam._physics_process(dt)
			if p1.pelvis.global_position.y > f_max_y:
				f_max_y = p1.pelvis.global_position.y
				f_apex = step
			if cam.global_position.y > c_max_y:
				c_max_y = cam.global_position.y
				c_apex = step
			if cam.global_position.z > c_max_z:
				c_max_z = cam.global_position.z
				c_widest = step
			if absf(t - 0.05) < dt * 0.6:
				early_rise = cam.global_position.y - base_cam_y
			var head_uv := cam.unproject_position(p1.bodies.Head.global_position) / size
			min_head_uv = minf(min_head_uv, head_uv.y)
			max_head_uv = maxf(max_head_uv, head_uv.y)
			if step % (hz / 10) == 0:
				var p2_uv := cam.unproject_position(p2.pelvis.global_position) / size
				_check(head_uv.y > 0.02 and head_uv.y < 0.96 and p2_uv.x > 0.04 and p2_uv.x < 0.96,
						"jump framing gap=%.1f t=%.1f" % [gap, t], [head_uv, p2_uv])
			var vy := (cam.global_position.y - prev_y) / dt
			if step > 4 * (hz / 60):
				max_jump_dy_jump = maxf(max_jump_dy_jump, absf(vy - prev_vy) * 60.0 / float(hz))
			prev_vy = vy
			prev_y = cam.global_position.y
		var lag_ms := float(c_apex - f_apex) * 1000.0 / float(hz)
		_check(early_rise < 0.09, "jump takeoff lag gap=%.1f" % gap, early_rise)
		_check(lag_ms >= 150.0 and lag_ms <= 245.0, "jump apex lag [150..245]ms gap=%.1f" % gap, lag_ms)
		_check(c_widest > c_apex, "widest frame after Y crest gap=%.1f" % gap, [c_apex, c_widest])
		_check(min_head_uv > 0.02 and max_head_uv < 0.95, "jumper head in viewport gap=%.1f" % gap, [min_head_uv, max_head_uv])
		_check(max_jump_dy_jump < 1.2, "no vertical clamp velocity snap gap=%.1f" % gap, max_jump_dy_jump)
	arena.free()


## Reference jump, frame by frame (rACwTMDssIE frames 12832-12894, 214.08-215.11 s,
## research/motion/camera_tracking_smoothing). The match camera test replays it
## with two bare nodes. This is the same jump with the fighters of a real Glade
## match, so the camera of the game itself must give the reference picture.
const JUMP_STUDY := "res://../research/motion/camera_tracking_smoothing/keyposes.json"


func _study_slope(keys: Array, i: int, axis: int) -> float:
	var a: Dictionary = keys[maxi(0, i - 1)]
	var b: Dictionary = keys[i]
	var c: Dictionary = keys[mini(i + 1, keys.size() - 1)]
	var left: float = b.frame_60hz - a.frame_60hz
	var right: float = c.frame_60hz - b.frame_60hz
	if left == 0 or right == 0:
		return (c.root_pos_m[axis] - a.root_pos_m[axis]) / (left + right)
	var prev: float = (b.root_pos_m[axis] - a.root_pos_m[axis]) / left
	var next: float = (c.root_pos_m[axis] - b.root_pos_m[axis]) / right
	if prev * next <= 0.0:
		return 0.0
	return 3 * (left + right) / ((left + 2 * right) / prev + (2 * left + right) / next)


# Shape-preserving Hermite interpolation between the measured belt marks.
func _study_belt(keys: Array, tick: float, i: int) -> Vector3:
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[i + 1]
	var duration: float = b.frame_60hz - a.frame_60hz
	var u: float = (tick - a.frame_60hz) / duration
	var from := Vector3(a.root_pos_m[0], a.root_pos_m[1], 0.0)
	var to := Vector3(b.root_pos_m[0], b.root_pos_m[1], 0.0)
	var belt := from.lerp(to, u * u * (3 - 2 * u))
	for axis in 2:
		belt[axis] += duration * u * (1 - u) * ((1 - u) * _study_slope(keys, i, axis) - u * _study_slope(keys, i + 1, axis))
	return belt


func _retail_jump_with_real_fighters() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(JUMP_STUDY)))
	if not data is Dictionary or data.get("keyframes", []).size() != 20:
		_check(false, "reference jump study is missing")
		return
	var keys: Array = data.keyframes
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size
	# The study has its stage axis 1.7 m left of the picture centre, and the
	# standing tutor 7.18 m right of the jumper. Our belt stands 0.2 m higher.
	var shift := Vector3(1.7, 0.2, 0.0)
	var start := Vector3(keys[0].root_pos_m[0], keys[0].root_pos_m[1], 0.0) + shift
	var tutor := Vector3(start.x + 7.18, 0.9, 0.0)
	_pose_fighter(p1, start, true, false)
	_pose_fighter(p2, tutor, true, false)
	cam.reset_tracking(Vector3(0.0, 1.3, 9.5))
	cam._initialized = false
	cam._physics_process(0.0)
	for _s in 2 * hz:
		cam._physics_process(dt)
	var first := cam.global_position
	var retail_first: float = keys[0].camera.pos_m[2]
	# Reference holds this pair of 7.18 m at 9.53 m: the belts are 67% of the
	# picture width apart (69% on Glade after "Go!", 5bfIZyc1oE0 363 s).
	_check(absf(first.z - retail_first) < 0.02 * retail_first, "live shot of the reference pair before the jump", first.z)
	var apart := (cam.unproject_position(p2.pelvis.global_position).x - cam.unproject_position(p1.pelvis.global_position).x) / size.x
	_check(apart > 0.62 and apart < 0.76, "wide pair fills 62-76% of the width", apart)
	var stride := hz / 60
	var zs := PackedFloat64Array([first.z])
	var ys := PackedFloat64Array([first.y])
	var i := 0
	var head_low := 1.0
	for step in range(1, 62 * stride + 1):
		var tick := float(step) / stride
		while tick > keys[i + 1].frame_60hz:
			i += 1
		_pose_fighter(p1, _study_belt(keys, tick, i) + shift, tick <= 9.0, false)
		_pose_fighter(p2, tutor, true, false)
		cam._physics_process(dt)
		head_low = minf(head_low, cam.unproject_position(p1.bodies.Head.global_position).y / size.y)
		if step % stride == 0:
			zs.append(cam.global_position.z)
			ys.append(cam.global_position.y)
	arena.free()
	var worst := 0.0
	var crest := 0
	var widest := 0
	for tick in zs.size():
		if ys[tick] > ys[crest]:
			crest = tick
		if zs[tick] > zs[widest]:
			widest = tick
	for key: Dictionary in keys:
		var tick := int(key.frame_60hz)
		var reference: float = retail_first / key.camera.pos_m[2]
		var ours: float = first.z / zs[tick]
		worst = maxf(worst, absf(ours - reference))
		_check(absf(ours - reference) < 0.02, "live jump scale at reference tick %d" % tick, [ours, reference])
	print("[FEEL_CAMERA] info reference jump with real fighters: start %.2f m (reference %.2f), scale error <= %.3f, crest tick %d (reference 49), widest tick %d at scale %.3f (reference 52 at 0.656), head no higher than %.3f" % [
			first.z, retail_first, worst, crest, widest, first.z / zs[widest], head_low])
	# The lens starts to open with the first airborne frames (reference scale 0.982
	# at tick 14 and 0.940 at tick 18; takeoff is tick 10).
	_check(first.z / zs[14] < 0.992 and first.z / zs[18] < 0.955, "live jump: the lens opens from takeoff",
			[first.z / zs[14], first.z / zs[18]])
	_check(absi(widest - 52) <= 2 and widest > crest, "live jump: widest view at reference tick 52", widest)
	_check(absf(first.z / zs[widest] - 0.656) < 0.01, "live jump: reference smallest scale 0.656", first.z / zs[widest])
	# Row 27: the view goes on up after the belt's apex (ticks 36-40) and
	# crests at tick 49, 150-217 ms later.
	_check(absi(crest - 49) <= 2, "live jump: camera crest at reference tick 49", crest)
	_check(first.z / zs[62] > first.z / zs[widest] + 0.015, "live jump: the lens comes back in after the widest view",
			first.z / zs[62])
	# Reference lets the hat reach the HUD strip, and the head stays in the picture.
	_check(head_low > 0.0, "live jump: the head stays in the picture", head_low)


func _launch_knockdown_visibility_and_smoothness() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size

	# Start in a tight 0.9 m melee duel, then launch P2 high & far to the right.
	_pose_fighter(p1, Vector3(-0.45, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.45, 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	for _s in hz / 2:
		cam._physics_process(dt)

	var prev_pos := cam.global_position
	var max_step_60 := 0.0
	var max_zoom_rate := 0.0
	var framed_all := true
	var launch_ticks := int(1.6 * hz)
	for step in launch_ticks:
		var t := float(step) * dt
		var kd := t >= 0.05 and t <= 1.05
		var air_u := clampf((t - 0.05) / 0.85, 0.0, 1.0)
		var x2 := 0.45 + 5.2 * air_u
		var y2 := 0.9 + (2.1 * 4.0 * air_u * (1.0 - air_u) if t >= 0.05 and t <= 0.90 else 0.0)
		_pose_fighter(p1, Vector3(-0.45, 0.9, 0.0), true, false)
		_pose_fighter(p2, Vector3(x2, y2, 0.0), not (t >= 0.05 and t <= 0.90), kd)
		# Simulate tumbling limbs during knockdown.
		if kd:
			var ang := t * 9.0
			p2.bodies.Head.global_position = p2.pelvis.global_position + Vector3(cos(ang), sin(ang), 0.0) * 0.65
			p2.bodies.ShinL.global_position = p2.pelvis.global_position - Vector3(cos(ang), sin(ang), 0.0) * 0.65
		cam._physics_process(dt)
		var d_60 := cam.global_position.distance_to(prev_pos) * float(hz) / 60.0
		max_step_60 = maxf(max_step_60, d_60)
		max_zoom_rate = maxf(max_zoom_rate, absf(log(cam.global_position.z / prev_pos.z) / dt))
		if kd and t >= 0.14:
			for f: ActiveRagdollFighter in [p1, p2]:
				for part: RigidBody3D in f.bodies.values():
					var uv := cam.unproject_position(part.global_position) / size
					framed_all = framed_all and uv.x > 0.04 and uv.x < 0.96 and uv.y > 0.14 and uv.y < 0.96
			if step % (hz / 20) == 0:
				_check(framed_all and d_60 < 0.30, "launch smooth & framed at t=%.2f" % t, d_60)
		prev_pos = cam.global_position
	_check(framed_all, "all body parts strictly framed throughout knockdown launch")
	_check(max_step_60 < 0.30, "no launch onset or landing snap (< 0.30 m/60hz-tick)", max_step_60)
	_check(max_zoom_rate < 2.25, "launch zoom pullback rate bounded (< 2.25/s)", max_zoom_rate)
	arena.free()


# Reference Glade 5bfIZyc1oE0 (hits at 366.33 s, 372.33 s, 380.78 s): the lens
# widens within two frames of a launching hit (ln zoom -0.12 @ +0.2 s, -0.26
# @ +0.4 s, -0.37 bottom @ +0.7 s, still -0.2 @ +2 s) and the vertical pan
# rises at once to ~+0.16 view heights without overshoot.
func _launch_trace(tier: int, with_kick_flag := true) -> Dictionary:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	_pose_fighter(p1, Vector3(-0.55, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(0.55, 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	for _s in int(2.0 * hz):
		cam._physics_process(dt)
	var z0 := cam.global_position.z
	var y0 := cam.global_position.y
	var aperture := _aperture(cam.fov)
	var out := {"t": [], "lnz": [], "vy": [], "kick": [], "z0": z0}
	for step in int(4.0 * hz):
		var t := float(step) * dt
		var air := clampf(t / 0.9, 0.0, 1.0)
		var drift := clampf(t / 1.8, 0.0, 1.0)
		var x2 := 0.55 + 1.6 * 4.0 * drift * (1.0 - drift)
		var y2 := 0.9 + (1.9 * 4.0 * air * (1.0 - air) if t < 0.9 else 0.0)
		var down := t < 1.3
		_pose_fighter(p2, Vector3(x2, y2, 0.0), t >= 0.9, down)
		if t == 0.0:
			p2._hit_state = tier
		cam._physics_process(dt)
		var z := cam.global_position.z
		out.t.append(t + dt)
		out.lnz.append(log(z0 / z))
		out.vy.append((cam.global_position.y - y0) / (z * aperture))
		out.kick.append(cam.launch_kick())
	arena.free()
	return out


func _at(series: Array, t: float) -> float:
	return series[clampi(roundi(t * hz) - 1, 0, series.size() - 1)]


func _launch_pullback_matches_retail() -> void:
	var tr := _launch_trace(ActiveRagdollFighter.HitTier.LAUNCH)
	var lnz: Array = tr.lnz
	var peak_up := -INF
	var deepest := INF
	var first_push := -INF
	for i in lnz.size():
		deepest = minf(deepest, lnz[i])
		if tr.t[i] <= 0.3:
			first_push = maxf(first_push, lnz[i])
		peak_up = maxf(peak_up, tr.vy[i])
	# Immediate: no push-in on the hit, wide by +0.2 s / +0.4 s.
	_check(first_push < 0.01, "launch: no push-in during first 0.3 s", first_push)
	_check(_at(lnz, 0.2) < -0.07, "launch: ln zoom already <= -0.07 at +0.2 s (reference -0.12)", _at(lnz, 0.2))
	_check(_at(lnz, 0.4) < -0.17, "launch: ln zoom <= -0.17 at +0.4 s (reference -0.26)", _at(lnz, 0.4))
	_check(_at(lnz, 0.7) < -0.28, "launch: ln zoom <= -0.28 at +0.7 s (reference -0.37)", _at(lnz, 0.7))
	_check(deepest > -0.62, "launch: pull-back stays inside reference depth for a ground launch", deepest)
	_check(_at(lnz, 3.8) > -0.12, "launch: zoom recovers by +3.8 s", _at(lnz, 3.8))
	# Vertical pan rises at once and never exceeds reference's +0.16..+0.25.
	_check(_at(tr.vy, 0.2) > 0.02, "launch: vertical pan has begun rising by +0.2 s", _at(tr.vy, 0.2))
	_check(peak_up < 0.24, "launch: vertical pan peak below +0.24 view heights (reference +0.16..0.25)", peak_up)
	# Only a launch tier widens the lens; a sweep knockdown does not.
	var sweep := _launch_trace(ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
	var kicked := 0.0
	for k: float in sweep.kick:
		kicked = maxf(kicked, k)
	_check(kicked == 0.0, "sweep knockdown does not trigger the launch pull-back", kicked)
	var ground := 0.0
	for k: float in tr.kick:
		ground = maxf(ground, k)
	_check(is_equal_approx(ground, ArenaCamera.LAUNCH_KICK_LN), "launch tier peaks the pull-back at LAUNCH_KICK_LN", ground)
	_check(tr.kick[tr.kick.size() - 1] == 0.0, "launch pull-back fully released after 3.3 s")



func _brawl_4p_framing_and_smoothness() -> void:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = 4
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size

	# 1. Canopy vertical expansion while horizontal span shrinks (4RphqKqOZOE signature).
	var xs_start := [-4.0, -1.5, 1.5, 4.0]
	for i in 4:
		_pose_fighter(arena.fighters[i], Vector3(xs_start[i], 0.9, 0.0), true, false)
	cam._initialized = false
	cam._physics_process(0.0)
	var z_wide_flat := cam.global_position.z
	for step in int(1.5 * hz):
		var u := float(step) / float(int(1.5 * hz))
		for i in 4:
			var x := lerpf(xs_start[i], xs_start[i] * 0.45, u)
			var y := 0.9 + (5.2 * u if i == 3 else (2.6 * u if i == 2 else 0.0))
			_pose_fighter(arena.fighters[i], Vector3(x, y, 0.0), i < 2, false)
		cam._physics_process(dt)
	var z_tall_narrow := cam.global_position.z
	_check(z_tall_narrow > z_wide_flat + 1.2, "4P vertical canopy expansion widens camera even as X shrinks",
			[z_wide_flat, z_tall_narrow])

	# 2. Multi-elevation 4P brawl: check SAFE containment & smooth acceleration on every tick.
	var prev_z := cam.global_position.z
	var prev_r := 0.0
	var accels := PackedFloat64Array()
	var framed_ticks := 0
	var total := 3 * hz
	for step in total:
		var t := float(step) * dt
		for i in 4:
			var phase := t * 2.3 + TAU * float(i) / 4.0
			var x := 8.5 * sin(phase) * sin(t * 1.4)
			var y := 1.0 + 6.2 * maxf(0.0, sin(phase * 1.5))
			_pose_fighter(arena.fighters[i], Vector3(x, y, 0.0), y < 1.05, false)
		cam._physics_process(dt)
		var ok := cam.global_position.z >= cam.min_distance - 0.001 and cam.global_position.z <= cam.max_distance + 0.001
		for f: ActiveRagdollFighter in arena.fighters:
			for part: Node3D in [f.pelvis, f.bodies.Head]:
				ok = ok and SAFE.has_point(cam.unproject_position(part.global_position) / size)
		if ok:
			framed_ticks += 1
		if step % (hz / 10) == 0:
			_check(ok, "4P brawl SAFE framing at tick %d" % step)
		var r := log(cam.global_position.z / prev_z) / dt
		if step > 1:
			accels.append(absf(r - prev_r) / dt)
		prev_r = r
		prev_z = cam.global_position.z
	_check(framed_ticks == total, "4P brawl 100%% ticks inside SAFE", [framed_ticks, total])
	accels.sort()
	var p99_accel := accels[int(float(accels.size() - 1) * 0.99)]
	_check(p99_accel < 12.0, "4P brawl zoom accel p99 < 12.0/s2 (zero hard snaps)", p99_accel)
	arena.free()


const FIXTURE_SECONDS := 30.0


## Pose of the deterministic bot-like 2P fixture at time t: [p1 hip, p1 grounded,
## p2 hip, p2 grounded, p2 knocked_down]. Pure function of t (no physics, no RNG),
## so the camera-model statistics below can never drift with upstream fighter
## changes. Segments reproduce every stressor the live bots produce: close trades,
## hops, up-toss arcs, platform drops (visibility-barrier fall), launches with
## knockdown, mid-air clashes, long separations and platform hopping.
## Landing/take-off eased like a ragdoll absorbing the impact (0 at both ends).
func _arc(u: float) -> float:
	return pow(maxf(0.0, sin(PI * clampf(u, 0.0, 1.0))), 1.3)


const FIXTURE_ENDS: Array[float] = [3.0, 6.0, 9.0, 12.0, 15.0, 18.0, 21.0, 27.0, 30.0]
const FIXTURE_BLEND := 0.6


## Segment poses cross-faded over the last FIXTURE_BLEND s of each segment so the
## scripted fighters move continuously (a real fighter cannot teleport).
func _fixture_pose(t: float) -> Array:
	var seg := 0
	while seg < FIXTURE_ENDS.size() - 1 and t >= FIXTURE_ENDS[seg]:
		seg += 1
	var cur: Array = _fixture_seg(t, seg)
	var to_end: float = FIXTURE_ENDS[seg] - t
	if seg < FIXTURE_ENDS.size() - 1 and to_end < FIXTURE_BLEND:
		var w := smoothstep(0.0, 1.0, 1.0 - to_end / FIXTURE_BLEND)
		var nxt: Array = _fixture_seg(t, seg + 1)
		return [cur[0].lerp(nxt[0], w), nxt[1] if w > 0.5 else cur[1],
				cur[2].lerp(nxt[2], w), nxt[3] if w > 0.5 else cur[3], nxt[4] if w > 0.5 else cur[4]]
	return cur


func _fixture_seg(t: float, seg: int) -> Array:
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.9
	var y2 := 0.9
	var g1 := true
	var g2 := true
	var kd2 := false
	var bob := 0.5 * sin(t * 5.0)
	if seg == 0:  # approach into a close trade
		var u := smoothstep(0.0, 3.0, t)
		x1 = lerpf(-3.0, -0.55, u) + 0.12 * sin(t * 6.0)
		x2 = lerpf(3.0, 0.55, u) - 0.12 * sin(t * 6.0)
	elif seg == 1:  # p1 hops (2.8 m apex) twice
		x1 = -0.6 + 0.3 * sin(t)
		x2 = 0.6
		var u := fposmod(t - 3.0, 1.5) / 1.5
		y1 = 0.9 + 2.8 * _arc(u)
		g1 = false
	elif seg == 2:  # p2 up-toss arc (5.5 m apex, 2.2 s) over a grounded p1
		x1 = -0.5
		x2 = 0.7 + 0.5 * sin((t - 6.0) * 2.0)
		var u := clampf((t - 6.0) / 2.2, 0.0, 1.0)
		y2 = 0.9 + 5.5 * _arc(u)
		g2 = u >= 1.0
	elif seg == 3:  # platform: p1 stands on a 4.5 m ledge, walks off and falls
		x2 = 1.2
		var fall_t := t - 10.0
		if fall_t < 0.0:
			x1 = -1.0 - 0.3 * (t - 9.0)
			y1 = 4.5
		else:
			x1 = -1.3 - 0.4 * fall_t
			y1 = maxf(0.9, 4.5 - 0.5 * 18.0 * fall_t * fall_t)
			g1 = y1 <= 0.9
	elif seg == 4:  # p1 strikes, p2 launched 6 m with knockdown, p1 chases
		var u := clampf((t - 12.0) / 1.2, 0.0, 1.0)
		x1 = -0.5 + 5.2 * smoothstep(0.0, 1.0, clampf((t - 12.3) / 2.4, 0.0, 1.0))
		x2 = 0.5 + 6.0 * u
		y2 = 0.9 + 2.2 * _arc(u)
		g2 = u >= 0.95
		kd2 = u < 0.95 or t < 13.6
	elif seg == 5:  # mid-air clash: both leave the ground, out of phase
		x1 = 5.4 - 3.0 * smoothstep(0.0, 1.0, (t - 15.0) / 3.0)
		x2 = 6.5 - 3.4 * smoothstep(0.0, 1.0, (t - 15.0) / 3.0)
		var u1 := fposmod(t - 15.0, 1.4) / 1.4
		var u2 := fposmod(t - 15.7, 1.4) / 1.4
		y1 = 0.9 + 3.2 * _arc(u1)
		y2 = 0.9 + 3.2 * _arc(u2)
		g1 = false
		g2 = false
	elif seg == 6:  # long separation then rapid close
		var u := smoothstep(0.0, 1.0, (t - 18.0) / 1.5)
		var c := smoothstep(0.0, 1.0, (t - 19.5) / 1.5)
		x1 = 2.0 - 8.0 * u + 7.5 * c
		x2 = 3.2 + 4.0 * u - 6.5 * c
	elif seg == 7:  # platform hopping: stepped ledges with eased climbs
		var k := fposmod(t - 21.0, 3.0) / 3.0
		var climb := smoothstep(0.1, 0.45, k) - smoothstep(0.6, 0.85, k)
		x1 = -1.0 + 0.8 * sin(t * 1.3)
		x2 = 1.0 + 0.8 * sin(t * 1.1 + 1.0)
		y1 = 0.9 + 3.2 * climb
		y2 = 0.9 + 2.0 * climb * climb
		g1 = climb < 0.02 or climb > 0.98
		g2 = g1
	else:  # settle into a trade
		x1 = -0.5 + 0.1 * sin(t * 4.0)
		x2 = 0.5 - 0.1 * sin(t * 4.0)
		y1 = 0.9 + 0.1 * maxf(0.0, bob)
	return [Vector3(x1, y1, 0.0), g1, Vector3(x2, y2, 0.0), g2, kd2]


func _scripted_bot_like_match() -> void:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(hz)
	var size := root.get_visible_rect().size
	var pose: Array = _fixture_pose(0.0)
	_pose_fighter(p1, pose[0], pose[1], false)
	_pose_fighter(p2, pose[2], pose[3], pose[4])
	cam.reset_tracking(Vector3(0.0, 1.4, 9.6))
	cam._physics_process(0.0)
	var stride := maxi(1, hz / 60)
	var zs := PackedFloat64Array()
	var framed := 0
	var total := int(FIXTURE_SECONDS * float(hz))
	var finite_ok := true
	for step in range(1, total + 1):
		pose = _fixture_pose(float(step) * dt)
		_pose_fighter(p1, pose[0], pose[1], false)
		_pose_fighter(p2, pose[2], pose[3], pose[4])
		cam._physics_process(dt)
		finite_ok = finite_ok and cam.global_position.is_finite()
		var in_view := true
		for f: ActiveRagdollFighter in arena.fighters:
			for part: Node3D in [f.pelvis, f.bodies.Head]:
				var uv := cam.unproject_position(part.global_position) / size
				in_view = in_view and uv.x > 0.02 and uv.x < 0.98 and uv.y > 0.02 and uv.y < 0.98
		if in_view:
			framed += 1
		if step % stride == 0:
			zs.append(cam.global_position.z)
	arena.free()
	var rates := PackedFloat64Array()
	var accels := PackedFloat64Array()
	_collect_rates(zs, rates, accels)
	var zin := PackedFloat64Array()
	var zout := PackedFloat64Array()
	var still := 0
	for r in rates:
		if absf(r) <= 0.03:
			still += 1
		elif r > 0.03:
			zin.append(r)
		else:
			zout.append(-r)
	zin.sort()
	zout.sort()
	accels.sort()
	var still_ratio := float(still) / maxf(1.0, float(rates.size()))
	print("[FEEL_CAMERA] info fixture still=", still_ratio, " zin90=", _pct(zin, 0.90), " zout90=", _pct(zout, 0.90), " acc95=", _pct(accels, 0.95), " acc99=", _pct(accels, 0.99), " framed=", float(framed) / float(total))
	# Camera-model bounds: docs/feel/camera_motion.md section 6. Independent of
	# bot/physics trajectories, so a lane merge can never legitimately move them.
	_check(finite_ok, "fixture finite camera transforms")
	_check(rates.size() >= 1500, "fixture sample count", rates.size())
	_check(framed == total, "fixture: pelvis+head inside 2..98%% viewport on 100%% of ticks", [framed, total])
	_check(still_ratio >= 0.05, "fixture zoom still >= 0.05", still_ratio)
	_check(_pct(zin, 0.90) <= 0.95, "fixture push-in p90 <= 0.95/s", _pct(zin, 0.90))
	_check(_pct(zout, 0.90) <= 1.20, "fixture pull-out p90 <= 1.20/s", _pct(zout, 0.90))
	_check(_pct(accels, 0.95) <= 8.5, "fixture |d2lnS/dt2| p95 <= 8.5/s2", _pct(accels, 0.95))
	_check(_pct(accels, 0.99) <= 18.0, "fixture |d2lnS/dt2| p99 <= 18/s2 (measured 14.6-14.8 at both Hz)", _pct(accels, 0.99))


const LIVE_SEEDS: Array[int] = [3, 7, 11, 19, 23, 29]
const LIVE_SECONDS := 16


## One deterministic live 2P bot match on the real ArenaCamera. Returns the
## cut-split, 5-frame-smoothed zoom rates / accelerations sampled at a 60 Hz
## stride (so 60 and 120 Hz runs are measured identically) plus framing counts.
func _live_bot_match(seed_value: int) -> Dictionary:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = 2
	arena.mode_name = "Deathmatch"
	arena.seconds = 20
	arena.bot_seed = seed_value
	var seats: Array[int] = [0, 1]
	var levels: Array[int] = [3, 3]
	arena.bot_seats.assign(seats)
	arena.bot_difficulty.assign(levels)
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	var size := root.get_visible_rect().size
	var zs := PackedFloat64Array()
	var positions := PackedVector3Array()
	var alive_flags := PackedByteArray()
	var finite_ok := true
	var framed_ok := 0
	var total_live := 0
	for _t in LIVE_SECONDS * hz:
		await physics_frame
		finite_ok = finite_ok and cam.global_position.is_finite()
		positions.append(cam.global_position)
		zs.append(cam.global_position.z)
		var all_alive := true
		var in_view := true
		for f: ActiveRagdollFighter in arena.fighters:
			if f.health <= 0:
				all_alive = false
			else:
				var p_uv := cam.unproject_position(f.pelvis.global_position) / size
				in_view = in_view and p_uv.x > 0.02 and p_uv.x < 0.98 and p_uv.y > 0.02 and p_uv.y < 0.98
		alive_flags.append(1 if all_alive else 0)
		if all_alive:
			total_live += 1
			if in_view:
				framed_ok += 1
	var stride := maxi(1, hz / 60)
	var rates := PackedFloat64Array()
	var accels := PackedFloat64Array()
	var seg_z := PackedFloat64Array()
	for i in range(hz, positions.size(), stride):  # skip 1 s opening settle
		if alive_flags[i] == 0 or positions[i].distance_to(positions[i - stride]) > 1.5:
			_collect_rates(seg_z, rates, accels)
			seg_z.clear()
		if alive_flags[i] == 1:
			seg_z.append(zs[i])
	_collect_rates(seg_z, rates, accels)
	arena.free()
	return {"finite": finite_ok, "framed": framed_ok, "live": total_live, "rates": rates, "accels": accels}


static func _pct(sorted_values: PackedFloat64Array, q: float) -> float:
	return sorted_values[int(float(sorted_values.size() - 1) * q)] if not sorted_values.is_empty() else 0.0


func _live_bot_match_feel_envelope() -> void:
	# Pool several fixed-seed 2P matches. A single bot trajectory is chaotic
	# (any upstream physics change reshuffles which platform drops and trades
	# occur), so one 16 s match swings p90/p95 by +-30%. Pooling LIVE_SEEDS
	# matches measures the camera, not one fight. Seeds, ticks and the 60 Hz
	# sampling stride are fixed, so a given tree always gives identical numbers.
	var rates := PackedFloat64Array()
	var accels := PackedFloat64Array()
	var framed := 0
	var live := 0
	var worst_framed := 1.0
	var all_finite := true
	for seed_value in LIVE_SEEDS:
		var m: Dictionary = await _live_bot_match(seed_value)
		all_finite = all_finite and m.finite
		framed += m.framed
		live += m.live
		if m.live > 0:
			worst_framed = minf(worst_framed, float(m.framed) / float(m.live))
		rates.append_array(m.rates)
		accels.append_array(m.accels)
		var sa: PackedFloat64Array = m.accels.duplicate()
		sa.sort()
		var so := PackedFloat64Array()
		for r in m.rates:
			if r < -0.03:
				so.append(-r)
		so.sort()
		print("[FEEL_CAMERA] info seed=", seed_value, " n=", m.rates.size(), " zout90=", _pct(so, 0.90), " acc95=", _pct(sa, 0.95))
	_check(all_finite, "live 2P bot match finite camera transforms")
	_check(live > 0 and float(framed) / float(live) >= 0.98,
			"live 2P bot match fighters framed >= 98% (pooled)", [framed, live])
	_check(worst_framed >= 0.95, "live 2P bot match framed >= 95% in every seed", worst_framed)

	var still := 0
	var zin := PackedFloat64Array()
	var zout := PackedFloat64Array()
	for r in rates:
		if absf(r) <= 0.03:
			still += 1
		elif r > 0.03:
			zin.append(r)
		else:
			zout.append(-r)
	zin.sort()
	zout.sort()
	accels.sort()
	var still_ratio := float(still) / maxf(1.0, float(rates.size()))
	var zin_p90 := _pct(zin, 0.90)
	var zout_p90 := _pct(zout, 0.90)
	var acc_p95 := _pct(accels, 0.95)
	var acc_p99 := _pct(accels, 0.99)
	_check(rates.size() >= 1000, "sufficient pooled live samples collected", rates.size())
	print("[FEEL_CAMERA] info pooled still_ratio=", still_ratio, " n=", rates.size(), " zin90=", zin_p90, " zout90=", zout_p90, " acc95=", acc_p95, " acc99=", acc_p99)
	# The camera-model bounds are enforced on the deterministic fixture above
	# (_scripted_bot_like_match); this pooled live run is the end-to-end check on
	# real bot play. If a lane merge shifts bot trajectories and one of these
	# fails, FIRST compare with the fixture line: fixture green = bot-path drift,
	# fixture red = camera regression. Do not relax these; re-pool seeds instead.
	# Bounds: docs/feel/camera_motion.md section 6. Bots hop platforms far more
	# than reference players, so the pooled p90 may reach reference's own pooled p99
	# pull-out (1.17/s); the accel p95 bound is the unchanged 8.5/s2 at BOTH Hz.
	_check(still_ratio >= 0.05, "live 2P zoom still >= 0.05", still_ratio)
	_check(zin_p90 <= 0.95, "live 2P push-in p90 <= 0.95/s", zin_p90)
	_check(zout_p90 <= 1.20, "live 2P pull-out p90 <= 1.20/s", zout_p90)
	_check(acc_p95 <= 8.5, "live 2P |d2lnS/dt2| p95 <= 8.5/s2", acc_p95)
	_check(acc_p99 <= 25.0, "live 2P |d2lnS/dt2| p99 <= 25/s2 (baseline defect was 25.7)", acc_p99)


func _collect_rates(seg_z: PackedFloat64Array, rates: PackedFloat64Array, accels: PackedFloat64Array) -> void:
	if seg_z.size() < 12:
		return
	var raw := PackedFloat64Array()
	for i in range(1, seg_z.size()):
		raw.append(-log(seg_z[i] / seg_z[i - 1]) * 60.0)
	var sm := PackedFloat64Array()
	for i in raw.size():
		var acc := 0.0
		var cnt := 0
		for k in range(maxi(0, i - 2), mini(raw.size(), i + 3)):
			acc += raw[k]
			cnt += 1
		sm.append(acc / float(cnt))
	for i in range(2, sm.size() - 2):
		rates.append(sm[i])
		if i > 2:
			accels.append(absf(sm[i] - sm[i - 1]) * 60.0)


func _run_scripted_trace(sim_hz: int) -> PackedVector3Array:
	var arena: Arena = MATCH.instantiate()
	root.add_child(arena)
	var cam: ArenaCamera = arena.camera
	cam.hold_opening = false
	var p1: ActiveRagdollFighter = arena.fighters[0]
	var p2: ActiveRagdollFighter = arena.fighters[1]
	var dt := 1.0 / float(sim_hz)
	var stride := sim_hz / 60
	_pose_fighter(p1, Vector3(-1.8, 0.9, 0.0), true, false)
	_pose_fighter(p2, Vector3(1.8, 0.9, 0.0), true, false)
	cam.reset_tracking(Vector3(0.0, 1.4, 9.6))
	cam._physics_process(0.0)
	var out := PackedVector3Array([cam.global_position])
	for step in range(1, 180 * stride + 1):
		var t := float(step) * dt
		# Approach (0..1s), jump (1..2s), knockdown launch (2..3s).
		var x1 := lerpf(-1.8, -0.5, clampf(t, 0.0, 1.0))
		var x2 := lerpf(1.8, 0.5, clampf(t, 0.0, 1.0))
		var y1 := 0.9
		var y2 := 0.9
		var g1 := true
		var g2 := true
		var kd2 := false
		if t >= 1.0 and t < 2.0:
			var u := t - 1.0
			y1 = 0.9 + 2.8 * 4.0 * u * (1.0 - u)
			g1 = false
		elif t >= 2.0:
			var u := clampf(t - 2.0, 0.0, 1.0)
			x2 = 0.5 + 4.8 * u
			y2 = 0.9 + 2.4 * 4.0 * u * (1.0 - u)
			g2 = u >= 0.95
			kd2 = u < 0.95
		_pose_fighter(p1, Vector3(x1, y1, 0.0), g1, false)
		_pose_fighter(p2, Vector3(x2, y2, 0.0), g2, kd2)
		cam._physics_process(dt)
		if step % stride == 0:
			out.append(cam.global_position)
	arena.free()
	return out


func _determinism_and_cross_rate_parity() -> void:
	# 1. Byte-identical determinism at active rate.
	var run_a := _run_scripted_trace(hz)
	var run_b := _run_scripted_trace(hz)
	_check(run_a.size() == run_b.size() and run_a.size() == 181, "determinism trace length")
	var identical := true
	for i in run_a.size():
		if run_a[i] != run_b[i]:
			identical = false
			break
		if i % 15 == 0:
			_check(run_a[i] == run_b[i], "byte-identical tick %d" % i)
	_check(identical, "100% byte-identical determinism across full scripted sequence")

	# 2. 60 Hz vs 120 Hz cross-rate parity.
	var t60 := _run_scripted_trace(60)
	var t120 := _run_scripted_trace(120)
	var peak := Vector3.ZERO
	for i in t60.size():
		var d := (t60[i] - t120[i]).abs()
		peak = peak.max(d)
		if i % 15 == 0:
			_check(d.x < 0.03 and d.y < 0.03 and d.z < 0.08, "60/120 Hz parity tick %d" % i, d)
	_check(peak.x < 0.03 and peak.y < 0.03 and peak.z < 0.08, "60/120 Hz peak delta", peak)
