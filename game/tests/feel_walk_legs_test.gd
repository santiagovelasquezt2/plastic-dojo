extends SceneTree
## Walk, run, brake and turn-around feel against docs/feel/walk_legs.md.
## Every case drives a fresh fighter on flat ground with the stick only and
## samples the Jolt bodies once per 60 Hz frame. Reference values come from
## rACwTMDssIE (T), qDTqTf1FLE8 (V2) and 4FBm7_KmQbI (S); see the doc.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const H := 1.70
const GROUND := 0.03
# [frames, axis, run]
const PLANS := {
	"walk": [[30, 0.0, false], [150, 1.0, false], [45, 0.0, false]],
	"run": [[30, 0.0, false], [150, 1.0, true], [45, 0.0, false]],
	"turn": [[30, 0.0, false], [70, 1.0, true], [80, -1.0, true], [45, 0.0, false]],
	"walkturn": [[30, 0.0, false], [70, 1.0, false], [70, -1.0, false], [45, 0.0, false]],
	"footsies": [[30, 0.0, false], [18, 1.0, false], [14, 0.0, false], [16, -1.0, false],
		[14, 0.0, false], [20, 1.0, false], [30, 0.0, false]],
}

var hz := 60
var step := 1
var checks := 0
var failures := 0
var floor_body: StaticBody3D


class Sample:
	var axis: float
	var run: bool
	var pelvis: Vector3
	var vx: float
	var soles: Array[Vector3] = []
	var knees: Array[float] = []
	var thighs: Array[float] = []
	var torso: float
	var head: float
	var facing: int
	var clip: StringName
	var tick: float
	var plants: Array[bool] = []
	var ankles: Array[float] = []

	func key() -> String:
		return "%s|%s|%s|%s|%s|%d|%s" % [pelvis, soles, knees, thighs, torso, facing, ankles]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 60:
			printerr("[FEEL_WALK] FAIL %d Hz %s got %s" % [hz, label, actual])


func _run() -> void:
	await process_frame
	var native := roundi(1.0 / root.get_process_delta_time())
	if native not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FEEL_WALK] FAIL requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	floor_body = StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var traces := {}
	# Native rate first, then the other rate for cross-rate parity.
	for rate in [native, 180 - native]:
		hz = rate
		step = hz / 60
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var by_rate := {}
		for id in PLANS:
			by_rate[id] = await _trace(id)
		traces[hz] = by_rate
		var native_rate: bool = rate == native
		_walk(by_rate.walk, native_rate)
		_run_cycle(by_rate.run, native_rate)
		_brake(by_rate.walk, false, native_rate)
		_brake(by_rate.run, true, native_rate)
		_turn(by_rate.turn, true)
		_turn(by_rate.walkturn, false)
		_footsies(by_rate.footsies)
		_continuity(by_rate)
		if native_rate:
			# Byte-identical replay at the native rate.
			for id in ["walk", "turn", "walkturn"]:
				var again: Array = await _trace(id)
				var same: bool = again.size() == by_rate[id].size()
				for i in mini(again.size(), by_rate[id].size()):
					same = same and again[i].key() == by_rate[id][i].key()
				_check(same, id + " deterministic replay")
	_seams()
	_parity(traces[60], traces[120])
	Engine.physics_ticks_per_second = native
	print("[FEEL_WALK] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", native, checks, failures])
	quit(int(failures > 0))


func _trace(id: String) -> Array:
	var f: Fighter = Scene.instantiate()
	root.add_child(f)
	for i in 49 * step:
		await physics_frame
	var out: Array = []
	for seg in PLANS[id]:
		f.set_move(seg[1], seg[2])
		for i in int(seg[0]) * step:
			await physics_frame
			if i % step:
				continue
			var s := Sample.new()
			s.axis = seg[1]
			s.run = seg[2]
			s.pelvis = f.pelvis.global_position
			s.vx = f.pelvis.linear_velocity.x
			for side in ["L", "R"]:
				var shin: RigidBody3D = f.bodies["Shin" + side]
				var thigh: RigidBody3D = f.bodies["Thigh" + side]
				s.soles.append(shin.to_global(Vector3.DOWN * 53.5 * Fighter.PX))
				# Positive flexion folds the shin behind the facing direction.
				s.knees.append(-rad_to_deg(angle_difference(thigh.rotation.z, shin.rotation.z)) * f.facing)
				s.thighs.append(rad_to_deg(thigh.rotation.z) * f.facing)
				s.ankles.append(rad_to_deg(shin.rotation.z) * f.facing)
			s.torso = f.bodies.Torso.rotation_degrees.z * f.facing
			s.head = f.bodies.Head.rotation_degrees.z * f.facing
			s.facing = f.facing
			s.clip = f._motion.clip
			s.tick = f._motion.tick
			s.plants = [f._plants.has(10), f._plants.has(6)]
			out.append(s)
	f.free()
	await physics_frame
	return out


# Contact events: touchdown index, lift index, sole x at touchdown and lift.
func _stances(trace: Array, side: int, lo: int, hi: int) -> Array:
	var out := []
	var down: bool = trace[lo].soles[side].y < GROUND
	var start := -1
	var air := 0 if down else 3
	for i in range(lo, hi):
		var on: bool = trace[i].soles[side].y < GROUND
		if on:
			if not down and air >= 3:
				start = i
			down = true
			air = 0
		else:
			air += 1
			if down and air >= 3:
				if start >= 0:
					out.append([start, i - air + 1, trace[start].soles[side].x, trace[i - air].soles[side].x])
				down = false
	return out


func _seams() -> void:
	# Loop closure keeps mirrored walk half-cycle and sprint loop seams exact.
	for t0 in [12.0, 24.0]:
		var a: Array[float] = Motion.walk(t0 - 0.001).targets()
		var b: Array[float] = Motion.walk(t0).targets()
		for i in a.size():
			_check(absf(b[i] - a[i]) < 0.5, "walk seam %.0f j%d" % [t0, i], b[i] - a[i])
	var ra: Array[float] = Motion.sample(Motion.RUN, Motion.loop_tick(Motion.RUN, 19.999)).targets()
	var rb: Array[float] = Motion.sample(Motion.RUN, Motion.loop_tick(Motion.RUN, 20.0)).targets()
	for i in ra.size():
		_check(absf(rb[i] - ra[i]) < 0.5, "run seam j%d" % i, rb[i] - ra[i])


func _walk(trace: Array, strict: bool) -> void:
	var vx_sum := 0.0
	var py_min := INF
	var py_max := -INF
	var max_knee_step := 0.0
	for i in range(60, 175):
		var s: Sample = trace[i]
		vx_sum += s.vx
		py_min = minf(py_min, s.pelvis.y)
		py_max = maxf(py_max, s.pelvis.y)
		if i > 60:
			var p: Sample = trace[i - 1]
			for side in 2:
				max_knee_step = maxf(max_knee_step, absf(s.knees[side] - p.knees[side]))
		_check(s.pelvis.y > 0.65 and s.pelvis.y < 0.88, "walk pelvis height %d" % i, s.pelvis.y)
		_check(s.soles[0].y > -0.05 and s.soles[1].y > -0.05, "walk sole above floor %d" % i, [s.soles[0].y, s.soles[1].y])
	var mean_vx := vx_sum / 115.0
	_check(mean_vx > 3.2 and mean_vx < 5.0, "walk steady mean vx", mean_vx)
	_check(py_max - py_min < 0.14, "walk pelvis bob", py_max - py_min)
	_check(max_knee_step < 34.0, "walk max knee step deg/tick", max_knee_step)
	if strict:
		for side in 2:
			var stances := _stances(trace, side, 55, 175)
			_check(stances.size() >= 3, "walk stances side %d" % side, stances.size())
			for k in range(1, stances.size()):
				var gap: int = stances[k][0] - stances[k - 1][0]
				_check(gap >= 21 and gap <= 27, "walk cadence side %d" % side, gap)


func _run_cycle(trace: Array, strict: bool) -> void:
	var vx_sum := 0.0
	var max_knee_step := 0.0
	for i in range(60, 175):
		var s: Sample = trace[i]
		vx_sum += s.vx
		if i > 60:
			var p: Sample = trace[i - 1]
			for side in 2:
				max_knee_step = maxf(max_knee_step, absf(s.knees[side] - p.knees[side]))
		_check(s.pelvis.y > 0.68 and s.pelvis.y < 0.90, "run pelvis height %d" % i, s.pelvis.y)
	var mean_vx := vx_sum / 115.0
	_check(mean_vx > 5.5 and mean_vx < 8.0, "run steady mean vx", mean_vx)
	_check(max_knee_step < 32.0, "run max knee step deg/tick", max_knee_step)
	if strict:
		for side in 2:
			var stances := _stances(trace, side, 40, 175)
			_check(stances.size() >= 4, "run stances side %d" % side, stances.size())
			for k in range(1, stances.size()):
				var gap: int = stances[k][0] - stances[k - 1][0]
				_check(gap >= 17 and gap <= 23, "run cadence side %d" % side, gap)


func _brake(trace: Array, sprint: bool, strict: bool) -> void:
	var tag := "run brake" if sprint else "walk brake"
	var start_x: float = trace[180].pelvis.x
	var end_s: Sample = trace[trace.size() - 1]
	_check(absf(end_s.vx) < 0.65, tag + " settles near zero", end_s.vx)
	var dx := end_s.pelvis.x - start_x
	_check(dx > 0.0 and dx < (2.4 if sprint else 1.4), tag + " stopping distance", dx)
	if strict:
		var both_ok := end_s.soles[0].y < 0.14 and end_s.soles[1].y < 0.14
		_check(both_ok, tag + " both feet settle near floor", [end_s.soles[0].y, end_s.soles[1].y])


func _turn(trace: Array, sprint: bool) -> void:
	var tag := "run turn" if sprint else "walk turn"
	var flipped_at := -1
	var py_min := INF
	var py_max := -INF
	for i in range(95, 165):
		var s: Sample = trace[i]
		py_min = minf(py_min, s.pelvis.y)
		py_max = maxf(py_max, s.pelvis.y)
		if flipped_at < 0 and s.facing < 0:
			flipped_at = i
	_check(flipped_at > 95 and flipped_at < 145, tag + " facing flip tick", flipped_at)
	if sprint:
		# console run_cycle/study.md: belt rises ~0.18 m through the gathered turn.
		var rise := py_max - py_min
		_check(rise >= 0.11 and rise <= 0.28, tag + " belt rise m", rise)
	var end_vx: float = trace[170].vx
	_check(end_vx < (-4.5 if sprint else -2.5), tag + " accelerates opposite", end_vx)


func _footsies(trace: Array) -> void:
	var flips := 0
	for i in range(1, trace.size()):
		if trace[i].facing != trace[i - 1].facing:
			flips += 1
		var s: Sample = trace[i]
		_check(s.pelvis.y > 0.62 and s.pelvis.y < 0.96, "footsies pelvis height %d" % i, s.pelvis.y)
		_check(absf(s.torso) < 55.0, "footsies torso upright %d" % i, s.torso)
	_check(flips >= 2, "footsies flips facing", flips)


func _continuity(by_rate: Dictionary) -> void:
	for id in by_rate:
		var trace: Array = by_rate[id]
		var worst_knee := 0.0
		var worst_at := ""
		for i in range(1, trace.size()):
			var a: Sample = trace[i - 1]
			var b: Sample = trace[i]
			if a.facing != b.facing:
				continue
			for side in 2:
				var d := absf(b.knees[side] - a.knees[side])
				if d > worst_knee:
					worst_knee = d
					worst_at = "%s f=%d side=%d %s %.1f" % [id, i, side, b.clip, b.tick]
		_check(worst_knee < 40.0, "%s max knee delta (%s)" % [id, worst_at], worst_knee)


func _parity(a: Dictionary, b: Dictionary) -> void:
	for id in PLANS:
		var ta: Array = a[id]
		var tb: Array = b[id]
		_check(ta.size() == tb.size(), id + " parity length", [ta.size(), tb.size()])
		var max_px := 0.0
		for i in mini(ta.size(), tb.size()):
			max_px = maxf(max_px, absf(ta[i].pelvis.x - tb[i].pelvis.x))
		_check(max_px < 0.35, id + " 60/120Hz pelvis x parity", max_px)
