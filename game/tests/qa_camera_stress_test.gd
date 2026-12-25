extends SceneTree
## Engineering QA of ArenaCamera by internal consistency only: finite and
## non-degenerate transform, in-limit framing, bounded frame-to-frame motion,
## no stale references, and 60 Hz vs 120 Hz equivalence on all eight stages.
## The camera is driven manually (dt = 1 / hz) so every run is deterministic.

const CAMERA := preload("res://scripts/camera/arena_camera.gd")
const H := 1.70
const STAGES := ["glade", "city_park", "lion_temple", "ninja_hideout", "staring_forest",
		"village", "whale_restaurant", "windmill"]
const RATES := [60, 120]

class Fighter extends Node3D:
	signal impact(knockout: bool)
	signal combat_cue(kind: StringName, point: Vector3)
	var health := 100
	var grounded := true
	var knocked_down := false
	var pelvis: Node3D = self

	func place(p: Vector3) -> void:
		global_position = p

class RigFighter extends Fighter:
	var bodies := {}
	var _hit_state := 0

	func _init() -> void:
		for part in ["Head", "Foot"]:
			var body := RigidBody3D.new()
			body.freeze = true
			body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			bodies[part] = body
			add_child(body)

	func place(p: Vector3) -> void:
		global_position = p
		bodies.Head.global_position = p + Vector3(0, 0.55, 0)
		bodies.Foot.global_position = p - Vector3(0.1, 0.9, 0)

var checks := 0
var failures := 0
var seen := {}
var rate := 60
var dt := 1.0 / 60.0
var tag := ""
var stage: Node3D
var cam: ArenaCamera
var fighters: Array = []
var opening := Vector3.ZERO
var prev_pos := Vector3.INF
var max_step := 0.0
var ticks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		var key := "%s %d Hz %s" % [tag, rate, label]
		if not seen.has(key):
			seen[key] = true
			printerr("[QA_CAMERA] FAIL ", key)


func _run() -> void:
	var traces := {}
	for name: String in STAGES:
		tag = name
		var scene := load("res://scenes/stages/%s.tscn" % name) as PackedScene
		_check(scene != null, "stage scene loads")
		if scene == null:
			continue
		stage = scene.instantiate()
		stage.scale = Vector3.ONE * H
		var node := stage.get_node("Camera3D")
		node.set_script(CAMERA)
		cam = node
		root.add_child(stage)
		cam.set_physics_process(false)
		opening = cam.global_position - Vector3(cam.h_offset, cam.v_offset, 0)
		for hz: int in RATES:
			rate = hz
			dt = 1.0 / hz
			Engine.physics_ticks_per_second = hz
			_static_matrix()
			_extremes()
			_overlap()
			_teleports()
			_fall_and_respawn()
			_far_offscreen()
			_launch_duel()
			_pause_and_spikes()
			_rematch_and_free()
			_opening_cut()
			_round_start()
			_dt0_mid_motion()
			_ko_window()
			_winner_framing()
			_freed_extras()
			traces[[name, hz, "blend"]] = _mid_blend_rest()
			traces[[name, hz]] = _walk_trace()
			traces[[name, hz, 3]] = _walk_trace(3)
		_compare(traces[[name, 60]], traces[[name, 120]], "2P walk")
		_compare(traces[[name, 60, 3]], traces[[name, 120, 3]], "3P walk")
		# At rest the springs have converged, so the rates must agree closely.
		_compare(traces[[name, 60, "blend"]], traces[[name, 120, "blend"]], "2P mid-blend rest", 0.02)
		root.remove_child(stage)
		stage.free()
	if failures == 0:
		print("[QA_CAMERA] PASS %d checks" % checks)
	else:
		printerr("[QA_CAMERA] %d of %d checks failed" % [failures, checks])
	quit(1 if failures else 0)


# ---- helpers ---------------------------------------------------------------

# Stages with is_out_of_bounds() compare kill_x/kill_y as world offsets; the
# StageContacts stages compare stage.to_local(), i.e. unscaled stage units.
func _unit() -> float:
	return 1.0 if stage.has_method(&"is_out_of_bounds") else stage.global_basis.x.length()


func _half_width() -> float:
	return stage.kill_x * _unit()


func _kill_height() -> float:
	return stage.global_position.y + stage.kill_y * _unit()


func _spawn(i: int) -> Vector3:
	return stage.get_node("SpawnP%d" % (i % 2 + 1)).global_position


func _make(count: int, rig: bool) -> void:
	for f in fighters:
		if is_instance_valid(f):
			f.free()
	fighters.clear()
	for i in count:
		var f: Fighter = RigFighter.new() if rig else Fighter.new()
		stage.add_child(f)
		fighters.append(f)
	_reset()


func _reset() -> void:
	cam.hold_opening = false
	cam.set_fighters(fighters)
	cam.reset_tracking(opening)
	prev_pos = Vector3.INF
	max_step = 0.0
	var spread := stage.global_position.x
	for i in fighters.size():
		var s := _spawn(i)
		fighters[i].health = 100
		fighters[i].knocked_down = false
		fighters[i].place(Vector3(s.x + 0.4 * H * i * (1 if i % 2 else -1), s.y + 1.0, 0))
	cam.frame_opening()
	prev_pos = Vector3.INF


func _tick() -> void:
	cam._physics_process(dt)
	ticks += 1
	checks += 1
	var p := cam.global_position
	if not (p.is_finite() and cam.global_basis.is_finite() and cam.fov > 0.0 and is_finite(cam.v_offset)):
		_check(false, "transform finite")
	if not cam.global_basis.is_equal_approx(Basis.IDENTITY):
		_check(false, "camera never rotates")
	if not (p.z > 0.5 and p.z <= cam.max_distance + 0.001):
		_check(false, "depth within (0.5, max_distance]")
	if not (cam._center.is_finite() and cam._velocity.is_finite()):
		_check(false, "spring state finite")
	if not (is_finite(cam._barrier_dz) and is_finite(cam._barrier_dv)):
		_check(false, "barrier state finite")
	if prev_pos.is_finite() and p.is_finite():
		max_step = maxf(max_step, p.distance_to(prev_pos))
	prev_pos = p


func _run_ticks(n: int) -> void:
	for i in n:
		_tick()


func _visible(world: Vector3) -> bool:
	if cam.is_position_behind(world):
		return false
	var uv := cam.unproject_position(world)
	var size := cam.get_viewport().get_visible_rect().size
	return uv.is_finite() and uv.x >= 0 and uv.y >= 0 and uv.x <= size.x and uv.y <= size.y


func _in_limits(f: Fighter) -> bool:
	var x := f.global_position.x - stage.global_position.x
	return absf(x) <= _half_width() and f.global_position.y >= _kill_height()


func _all_visible(label: String) -> void:
	for f: Fighter in fighters:
		if f.health > 0 and _in_limits(f):
			_check(_visible(f.global_position), label + " belt in frame")


# Cannot pan or dolly beyond what the stage can show: the optical centre stays
# inside the stage's own horizontal safety extent.
func _stage_limits(label: String) -> void:
	var x := cam.global_position.x - stage.global_position.x
	_check(absf(x) <= _half_width() + 0.05, label + " camera x inside kill_x, got %.2f of %.2f" % [x, _half_width()])


# ---- scenarios -------------------------------------------------------------

func _static_matrix() -> void:
	for rig in [false, true]:
		for count in [0, 1, 2, 3, 4]:
			_make(count, rig)
			var label := "static n=%d rig=%s" % [count, rig]
			_run_ticks(rate * 6)
			if count > 0:
				_all_visible(label)
			_stage_limits(label)
			# Settled and untouched: no drift or buzz at all.
			max_step = 0.0
			_run_ticks(rate)
			_check(max_step < 0.0005, label + " static jitter %.5f" % max_step)
			# Millimetre belt noise must stay inside the dead zones.
			max_step = 0.0
			for i in rate * 2:
				for f: Fighter in fighters:
					var q := f.global_position
					f.place(Vector3(q.x + (0.001 if i % 2 == 0 else -0.001), q.y, q.z))
				_tick()
			_check(max_step < 0.01, label + " noise jitter %.5f" % max_step)


func _extremes() -> void:
	var edge := _half_width() * 0.97
	var ox := stage.global_position.x
	var y := _spawn(0).y + 1.0
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var label := "extremes n=%d rig=%s" % [count, rig]
			for i in count:
				var x := ox - edge if i % 2 == 0 else ox + edge
				fighters[i].place(Vector3(x, y, 0))
			_run_ticks(rate * 8)
			_all_visible(label + " both walls")
			_stage_limits(label)
			# Everyone on the same extreme wall.
			for sign in [-1.0, 1.0]:
				for f: Fighter in fighters:
					f.place(Vector3(ox + sign * edge, y, 0))
				_run_ticks(rate * 8)
				_all_visible(label + " one wall")
				_stage_limits(label + " one wall")
				_check(cam.global_position.z >= 1.0, label + " one wall depth")


func _overlap() -> void:
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var p := _spawn(0) + Vector3(0, 1.0, 0)
			for f: Fighter in fighters:
				f.place(p)
			var label := "overlap n=%d rig=%s" % [count, rig]
			_run_ticks(rate * 4)
			_all_visible(label)
			max_step = 0.0
			_run_ticks(rate)
			_check(max_step < 0.0005, label + " jitter %.5f" % max_step)
			# Exact exchange of positions (cross-up through the same point).
			for i in rate:
				var u := float(i) / rate
				for k in count:
					var sgn := 1.0 if k % 2 == 0 else -1.0
					fighters[k].place(p + Vector3(sgn * lerpf(2.0, -2.0, u), 0, 0))
				_tick()
			_check(cam.global_position.is_finite(), label + " cross-up finite")


func _teleports() -> void:
	var ox := stage.global_position.x
	var half := _half_width() * 0.9
	for rig in [false, true]:
		for count in [1, 2, 3, 4]:
			_make(count, rig)
			var label := "teleport n=%d rig=%s" % [count, rig]
			var worst := 0.0
			var before := cam.global_position
			for i in rate * 4:
				for k in count:
					var side := 1.0 if (i / 3 + k) % 2 == 0 else -1.0
					fighters[k].place(Vector3(ox + side * half * (0.2 + 0.8 * ((i * 7 + k * 3) % 5) / 4.0),
							_spawn(k).y + 1.0 + ((i + k) % 4) * 1.2, 0))
				_tick()
				worst = maxf(worst, cam.global_position.distance_to(before))
				before = cam.global_position
			_check(worst < 2.0 * _half_width(),
					label + " teleport step %.3f exceeds stage width" % worst)
			_stage_limits(label)
			for f: Fighter in fighters:
				f.place(_spawn(0) + Vector3(0, 1.0, 0))
			_run_ticks(rate * 8)
			_all_visible(label + " recovered")


func _fall_and_respawn() -> void:
	var ky := _kill_height()
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var label := "fall n=%d rig=%s" % [count, rig]
			_run_ticks(rate * 3)
			var f: Fighter = fighters[count - 1]
			var vy := 0.0
			var low_cam := INF
			var killed := false
			for i in rate * 5:
				vy -= 9.8 * dt
				var q := f.global_position
				f.place(Vector3(q.x, q.y + vy * dt, q.z))
				if not killed and f.global_position.y < ky:
					killed = true
					f.health = 0
					f.impact.emit(true)
				_tick()
				low_cam = minf(low_cam, cam.global_position.y)
			_check(killed, label + " reached kill zone")
			# After the KO window the dead fighter is ignored entirely.
			_check(low_cam > ky - 12.0 * H, label + " camera follows the corpse down to %.1f (kill %.1f)" % [low_cam, ky])
			var y_after := cam.global_position.y
			_run_ticks(rate)
			_check(absf(cam.global_position.y - y_after) < 0.5, label + " does not keep sinking")
			# Respawn: teleport back up with fresh health.
			f.health = 100
			f.place(_spawn(0) + Vector3(0, 1.0, 0))
			_run_ticks(rate * 6)
			_all_visible(label + " respawn")
			_check(cam.global_position.y > ky, label + " camera back above kill plane")
			# All fall (everyone dead): camera must hold still, not NaN.
			for g: Fighter in fighters:
				g.health = 0
				g.impact.emit(true)
			_run_ticks(rate * 3)
			var hold := cam.global_position
			_run_ticks(rate)
			_check(cam.global_position.distance_to(hold) < 0.01, label + " frozen when nobody is alive")


func _far_offscreen() -> void:
	var ox := stage.global_position.x
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var label := "far n=%d rig=%s" % [count, rig]
			_run_ticks(rate * 2)
			for dist in [3.0, 30.0, 1000.0]:
				fighters[0].place(Vector3(ox + _half_width() + dist, _spawn(0).y + 1.0, 0))
				_run_ticks(rate * 3)
				_check(cam.global_position.z <= cam.max_distance + 0.001, label + " depth bounded")
				_check(absf(cam.global_position.x - ox) <= _half_width() + 0.05,
						label + " camera x %.1f leaves stage (kill_x %.1f) chasing fighter %.0f m out" % [
						cam.global_position.x - ox, _half_width(), dist])
			fighters[0].place(Vector3(ox - 1e5, 1e5, 0))
			_run_ticks(rate)
			_check(cam.global_position.is_finite(), label + " extreme coordinates finite")
			fighters[0].place(_spawn(0) + Vector3(0, 1.0, 0))
			_run_ticks(rate * 10)
			_all_visible(label + " recovers after return")


func _launch_duel() -> void:
	var ox := stage.global_position.x
	_make(2, true)
	var label := "launch duel"
	_run_ticks(rate * 3)
	var v: Fighter = fighters[1]
	for rep in 3:
		v.knocked_down = true
		v._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
		v.impact.emit(false)
		var start := v.global_position
		var vx := 9.0 * (1 if rep % 2 == 0 else -1)
		var vy := 12.0
		for i in rate * 3:
			vy -= 9.8 * dt
			var q := v.global_position
			v.place(Vector3(clampf(q.x + vx * dt, ox - _half_width(), ox + _half_width()), maxf(start.y, q.y + vy * dt), 0))
			_tick()
			if i > rate / 4:
				_check(_visible(v.global_position) or v.global_position.y > start.y + 4.0 or absf(v.global_position.x - ox) >= _half_width() - 0.01,
						label + " victim stays framed")
		_check(cam.launch_kick() >= 0.0, label + " kick non-negative")
		v.knocked_down = false
		v.place(start)
		_run_ticks(rate * 4)
	_all_visible(label + " settled")
	_stage_limits(label)


func _pause_and_spikes() -> void:
	for count in [2, 3, 4]:
		_make(count, true)
		var label := "pause n=%d" % count
		_run_ticks(rate * 2)
		var held := cam.global_position
		paused = true
		_check(not cam.can_process(), label + " camera stops processing while the tree is paused")
		paused = false
		# Paused frames deliver dt == 0: nothing may move, nothing may divide by zero.
		for i in 10:
			cam._physics_process(0.0)
		_check(cam.global_position.is_finite(), label + " dt=0 finite")
		_check(cam.global_position.distance_to(held) < 0.01,
				label + " dt=0 holds still, moved %.3f" % cam.global_position.distance_to(held))
		# Long hitch after unpause (focus loss), then a negative-free tiny dt.
		for spike in [0.25, 1.0, 5.0]:
			fighters[0].place(fighters[0].global_position + Vector3(2.0, 0, 0))
			cam._physics_process(spike)
			var p := cam.global_position
			_check(p.is_finite() and p.z > 0.5 and p.z <= cam.max_distance + 0.001, label + " dt spike %.2f" % spike)
			cam._physics_process(1e-6)
			_check(cam.global_position.is_finite(), label + " tiny dt finite")
		_run_ticks(rate * 6)
		_all_visible(label + " recovered")
		# Shake while paused-and-resumed stays finite and decays.
		cam.shake_tier(&"pot")
		_run_ticks(rate)
		var settle := cam.global_position
		_run_ticks(rate)
		_check(cam.global_position.distance_to(settle) < 0.01, label + " shake decayed")
		for tier in [&"light", &"heavy", &"slam", &"wall_slam", &"ko", &"bogus"]:
			cam.shake_tier(tier)
			cam._physics_process(0.0)
			_check(cam.global_position.is_finite(), label + " shake %s" % tier)
		_run_ticks(rate)


func _rematch_and_free() -> void:
	# Free a fighter mid-round: no stale target, camera keeps working.
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var label := "free n=%d rig=%s" % [count, rig]
			_run_ticks(rate)
			var victim: Fighter = fighters.pop_back()
			victim.free()
			_run_ticks(rate)
			for key in cam._subjects.keys():
				_check(is_instance_valid(key), label + " no stale subject")
			_check(cam._subjects.size() <= fighters.size(), label + " subjects pruned")
			# Rematch: camera resets with a new roster, nothing carries over.
			cam.set_fighters([])
			cam.reset_tracking(opening)
			_check(cam._subjects.is_empty(), label + " reset clears subjects")
			_check(cam.global_position.is_equal_approx(opening), label + " reset recentres")
			_reset()
			_run_ticks(rate * 4)
			_check(cam.global_position.is_finite(), label + " rematch finite")
			# Second reset in the same frame is harmless.
			cam.reset_tracking(opening)
			cam.reset_tracking(opening)
			_run_ticks(rate)
	# Free every fighter, camera tick with an all-freed roster.
	_make(3, true)
	_run_ticks(rate)
	for f in fighters:
		f.free()
	_run_ticks(rate)
	_check(cam._subjects.is_empty(), "all freed leaves no subjects")
	_check(cam.global_position.is_finite(), "all freed finite")
	fighters.clear()
	# Winner hold then rematch.
	_make(4, true)
	_run_ticks(rate * 2)
	cam.hold_winner()
	_check(cam.global_position.is_finite() and cam.global_position.z > 0.5, "winner hold finite")
	_run_ticks(rate)
	cam.reset_tracking(opening)
	_check(not cam._held and cam.global_position.is_equal_approx(opening), "reset clears the winner hold")
	_run_ticks(rate * 2)
	_check(cam.global_position.is_finite(), "post-winner tracking resumes")


# Continuous-time script, sampled every 0.25 s, to compare the two tick rates.
func _walk_trace(count := 2) -> PackedVector3Array:
	_make(count, true)
	var out := PackedVector3Array()
	var ox := stage.global_position.x
	var y := _spawn(0).y + 1.0
	var span := minf(_half_width() * 0.5, 6.0)
	var per := rate / 4
	max_step = 0.0
	for s in 32:
		for i in per:
			var t := (s * per + i + 1) * dt
			for k in count:
				fighters[k].place(Vector3(ox + span * sin(t * (0.55 + 0.17 * k) + k * 1.7),
						y + 0.6 * (1.0 + sin(t * 1.9 + k)), 0))
			_tick()
		out.append(cam.global_position)
	# Scripted fighters move below ~6 m/s; zoom adds more, but a smooth camera stays under 36 m/s (teleport snaps are 100+).
	_check(max_step <= 36.0 * dt, "walk n=%d camera step %.4f m/tick exceeds smooth bound" % [count, max_step])
	return out


func _compare(a: PackedVector3Array, b: PackedVector3Array, label: String, limit := 0.35) -> void:
	tag = tag
	rate = 0
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	print("[QA_CAMERA] info %s %s 60/120 Hz max divergence %.3f m" % [tag, label, worst])
	_check(worst < limit, "%s 60/120 Hz traces diverge by %.3f m" % [label, worst])


# Put the fighters across the stage on two decks, alternating sides.
func _spread(frac: float, lift := 3.0) -> void:
	var ox := stage.global_position.x
	var y := _spawn(0).y + 1.0
	for i in fighters.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		fighters[i].place(Vector3(ox + side * _half_width() * frac * (1.0 - 0.2 * (i / 2)),
				y + lift * (i % 3), 0))


# The 3P/4P opening cut must already show everyone, and the first live tick
# must not jump away from it.
func _opening_cut() -> void:
	for rig in [false, true]:
		for count in [3, 4]:
			_make(count, rig)
			var label := "opening cut n=%d rig=%s" % [count, rig]
			_spread(0.9, 4.0)
			cam.reset_tracking(opening)
			cam.frame_opening()
			_all_visible(label)
			var cut := cam.global_position
			_tick()
			var jump := cam.global_position.distance_to(cut)
			_check(jump < 0.05, label + " first tick jumps %.2f m" % jump)


# Every 2P round start and respawn resets to the authored shot. The first
# ticks must ease away from it, not snap.
func _round_start() -> void:
	for rig in [false, true]:
		_make(2, rig)
		cam.reset_tracking(opening)
		var before := cam.global_position
		var worst := 0.0
		for i in rate / 4:
			_tick()
			worst = maxf(worst, cam.global_position.distance_to(before))
			before = cam.global_position
		_check(worst <= 36.0 * dt, "round start rig=%s step %.2f m in one tick" % [rig, worst])


# A zero-length step with unchanged fighters must reproduce the previous
# picture, including mid-blend and while the visibility clamp is working.
func _dt0_mid_motion() -> void:
	var ox := stage.global_position.x
	var y := _spawn(0).y + 1.0
	for count in [2, 3, 4]:
		_make(count, true)
		var label := "dt=0 mid-motion n=%d" % count
		_run_ticks(rate * 3)
		var worst := 0.0
		for i in rate * 2:
			var t := float(i) / rate
			for k in count:
				var side := -1.0 if k % 2 == 0 else 1.0
				# 2P spacing sweeps the 3.5-4.1 H duel blend band and beyond.
				fighters[k].place(Vector3(ox + side * H * (1.6 + 0.6 * t + 0.1 * k),
						y + (3.0 * t if k == 1 else 0.0), 0))
			_tick()
			if i % (rate / 10) == 0:
				var shown := cam.global_position
				cam._physics_process(0.0)
				worst = maxf(worst, cam.global_position.distance_to(shown))
				cam.global_position = shown
		_check(worst < 0.01, label + " pops %.3f m" % worst)


# Static 2P shots inside the duel blend band, one fighter on a high deck.
func _mid_blend_rest() -> PackedVector3Array:
	var out := PackedVector3Array()
	var ox := stage.global_position.x
	var y := _spawn(0).y + 1.0
	_make(2, true)
	for spacing in [3.6, 3.8, 4.0]:
		for lift in [0.0, 3.5, 6.0]:
			_reset()
			fighters[0].place(Vector3(ox - spacing * H * 0.5, y, 0))
			fighters[1].place(Vector3(ox + spacing * H * 0.5, y + lift, 0))
			_run_ticks(rate * 8)
			_all_visible("mid-blend rest %.1f H lift %.1f" % [spacing, lift])
			out.append(cam.global_position)
	return out


# KO with the body flying out, the focus window expiring before the respawn
# (up to 3 s in matches), then the respawn.
func _ko_window() -> void:
	var ox := stage.global_position.x
	for rig in [false, true]:
		for count in [2, 3, 4]:
			_make(count, rig)
			var label := "ko n=%d rig=%s" % [count, rig]
			_spread(0.5, 1.0)
			_run_ticks(rate * 4)
			var victim: Fighter = fighters[count - 1]
			victim.health = 0
			victim.impact.emit(true)
			var side := signf(victim.global_position.x - ox)
			var worst := 0.0
			var before := cam.global_position
			for i in rate * 3:
				if i < rate / 2:
					victim.place(victim.global_position + Vector3(side * 20.0 * dt, 4.0 * dt, 0))
				_tick()
				worst = maxf(worst, cam.global_position.distance_to(before))
				before = cam.global_position
				_check(absf(cam.global_position.x - ox) <= _half_width() + 0.05, label + " stays on stage")
			_check(worst <= 36.0 * dt, label + " step %.2f m in one tick" % worst)
			_all_visible(label + " survivors")
			victim.health = 100
			victim.place(_spawn(0) + Vector3(0, 1.0, 0))
			_run_ticks(rate * 6)
			_all_visible(label + " respawned")


# The winner punch-in is held on screen: every survivor must be inside it.
func _winner_framing() -> void:
	for rig in [false, true]:
		for count in [2, 3, 4]:
			for ko in [false, true]:
				_make(count, rig)
				var label := "winner n=%d rig=%s ko=%s" % [count, rig, ko]
				_spread(0.85)
				_run_ticks(rate * 6)
				if ko:
					var loser: Fighter = fighters[count - 1]
					loser.health = 0
					loser.impact.emit(true)
					_tick()
				cam.hold_winner()
				_all_visible(label)
				var held := cam.global_position
				_run_ticks(rate / 2)
				_check(cam.global_position.is_equal_approx(held), label + " holds still")


# A body freed during its KO window, and a freed or detached objective.
func _freed_extras() -> void:
	for count in [2, 3, 4]:
		_make(count, true)
		var label := "freed extras n=%d" % count
		var objective := Node3D.new()
		stage.add_child(objective)
		objective.global_position = _spawn(0) + Vector3(0, 2.0, 0)
		cam.objectives.assign([objective])
		_run_ticks(rate)
		var victim: Fighter = fighters.pop_back()
		victim.health = 0
		victim.impact.emit(true)
		_tick()
		victim.free()
		_run_ticks(rate)
		_check(cam._subjects.size() <= fighters.size(), label + " freed during KO pruned")
		stage.remove_child(objective)
		_run_ticks(rate)
		objective.free()
		_run_ticks(rate * 4)
		_all_visible(label)
		cam.objectives.clear()
