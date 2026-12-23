extends SceneTree
## Source-space comparisons cover every key, including the run cut and
## hidden channels. A second pass samples physical bodies after Jolt steps.
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const MOVES := {
	"idle_stance": "", "walk_cycle": "walk", "run_cycle": "run", "jump_arc": "jump",
	"punch_light": "punch", "punch_heavy": "heavy_punch",
	"kick_light": "kick", "kick_heavy": "heavy_kick",
}
var hz: int
var step: int
var checks := 0
var failures := 0
var studies := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[MOTION] FAIL ", label, " got ", actual)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[MOTION] FAIL requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	for id in MOVES:
		var path := ProjectSettings.globalize_path("res://").path_join("../research/motion/%s/keyposes.json" % id)
		studies[id] = JSON.parse_string(FileAccess.get_file_as_string(path))
		_source(id, studies[id])
	_seams()
	var sampled := checks
	await physics_frame
	await _live()
	print("[MOTION] %s %d Hz total=%d source=%d live=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, sampled, checks - sampled, failures])
	quit(int(failures > 0))


func _point(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _source(id: String, study: Dictionary) -> void:
	var tol: Dictionary = study.tolerances
	var first: Dictionary = study.keyframes[0]
	var previous: Dictionary = {}
	var start := 0
	for key in study.keyframes:
		if key.source_video != first.source_video:
			first = key
			start = int(key.frame_60hz)
		# Derive the simulation index independently from presentation times.
		var index := roundi((key.pts_sec - first.pts_sec) * hz) + start * step
		var p := Motion.sample(id, float(index) / step)
		var tag := "%s F%d " % [id, key.frame_60hz]
		_check(absf(p.tick - key.frame_60hz) <= tol.timing_frames_60hz, tag + "PTS", p.tick)
		_check(p.phase == StringName(key.phase), tag + "phase", p.phase)
		_check(p.root.distance_to(_point(key.root_pos_m)) <= tol.root_pos_m, tag + "belt", p.root)
		_check(p.velocity.is_equal_approx(_point(key.root_vel_mps)), tag + "velocity", p.velocity)
		_check(p.left == key.foot_plants.left and p.right == key.foot_plants.right, tag + "plants")
		_check(is_equal_approx(p.overshoot, key.overshoot_deg), tag + "overshoot")
		for joint in key.joints_deg:
			var diff := p.joints[joint] - _point(key.joints_deg[joint])
			var error := 0.0
			for axis in 3:
				error = maxf(error, absf(wrapf(diff[axis], -180, 180)))
			_check(error <= tol.joint_angle_deg, tag + joint, error)
		if previous and previous.source_video == key.source_video:
			_between(id, previous, key)
		previous = key
	for phase in study.phases:
		for tick in [phase.start_frame, phase.end_frame]:
			_check(Motion.sample(id, tick).phase == StringName(phase.name), id + " boundary", tick)


func _between(id: String, a: Dictionary, b: Dictionary) -> void:
	var span := int(b.frame_60hz - a.frame_60hz) * step
	for i in range(1, span):
		var t := float(i) / span
		var p := Motion.sample(id, a.frame_60hz + float(i) / step)
		var plants: Dictionary = b.foot_plants if id == "punch_heavy" and 2 * i >= span else a.foot_plants
		_check(p.left == plants.left and p.right == plants.right, id + " plant interval", p.tick)
		var expected := _point(a.root_pos_m).lerp(_point(b.root_pos_m), t)
		_check(p.root.distance_to(expected) < 0.001, id + " interpolated root", p.tick)
		var worst := 0.0
		for joint in a.joints_deg:
			var axis := 0 if id == "run_cycle" else 2
			var start := deg_to_rad(a.joints_deg[joint][axis])
			var end := deg_to_rad(b.joints_deg[joint][axis])
			var actual := deg_to_rad(p.joints[joint][axis])
			worst = maxf(worst, absf(angle_difference(actual, lerp_angle(start, end, t))))
		_check(worst < 0.001, id + " angular interpolation", p.tick)


func _seams() -> void:
	_check(Motion.loop_tick("idle_stance", 49) == 0, "idle seam")
	_check(Motion.loop_tick("walk_cycle", 22) == 1, "walk excludes stop")
	_check(Motion.loop_tick("run_cycle", 20) == 35, "run split")
	var cut := Motion.sample("run_cycle", 34.5)
	_check(cut.velocity == Motion.sample("run_cycle", 34).velocity, "no cross-take blend")
	_check(cut.velocity != Motion.sample("run_cycle", 35).velocity, "new take velocity")
	_check(Motion.sample("kick_light", 9).stiffness > Motion.sample("kick_light", 15).stiffness, "leg release")
	_check(Motion.sample("jump_arc", 77).damping < Motion.sample("jump_arc", 35).damping, "landing recoil")


func _live() -> void:
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 1, 50)
	collider.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(collider)
	root.add_child(floor_body)
	for id in MOVES:
		var f := Fighter.new()
		root.add_child(f)
		for i in 49 * step:
			await physics_frame
		var origin := f.pelvis.global_position
		var start := 0
		var end := int(studies[id].total_frames_60hz)
		match id:
			"walk_cycle":
				f.set_move(1)
				start = 1
				end = 23
			"run_cycle":
				f.set_move(1, true)
				start = 35
				end = 55
			"kick_heavy":
				f.press(&"heavy_kick", Vector2(0, 1))
			"idle_stance":
				pass
			_:
				f.press(MOVES[id])
		var lift := -1.0
		var land := -1.0
		for i in (end - start) * step:
			await physics_frame
			var tick := start + float(i) / step
			if not f.grounded and lift < 0:
				lift = tick
			if f.grounded and lift >= 0 and land < 0:
				land = tick
			if i % step == 0:
				_landmark(f, id, int(tick), origin)
		if id == "jump_arc":
			var tol: float = studies[id].tolerances.timing_frames_60hz
			_check(absf(lift - 7) <= tol, "standing release", lift)
			_check(absf(land - 69) <= tol, "first contact", land)
		if id == "walk_cycle":
			f.set_move(0)
			for i in 14 * step:
				await physics_frame
				if i % step == 0:
					_check(f._motion.tick == 15 + i / step, "walk brake", f._motion.tick)
			await physics_frame
			_check(f._motion.clip == &"idle_stance", "exit double support")
		if id == "run_cycle":
			await _reverse(f)
		f.free()
	floor_body.free()


func _reverse(f: Fighter) -> void:
	# The turn and sprint are independent takes. Check the cut, then
	# compare one full leftward stride at take B's measured mean speed.
	var study: Dictionary = studies.run_cycle
	var tol: Dictionary = study.tolerances
	f.set_move(-5.93 / Fighter.RUN, true)
	for i in 35 * step:
		await physics_frame
		if i % step == 0:
			_check(f._motion.tick == i / step, "reversal", f._motion.tick)
	for i in 20 * step:
		await physics_frame
	var x := f.pelvis.global_position.x
	var first := 0.0
	for i in 20 * step + 1:
		if i > 0:
			await physics_frame
		if i % step:
			continue
		var tick := 35 + i / step
		for key in study.keyframes:
			if key.frame_60hz != tick:
				continue
			if tick == 35:
				first = key.root_pos_m[0]
			var distance := f.pelvis.global_position.x - x
			_check(absf(distance - (key.root_pos_m[0] - first)) <= tol.root_pos_m,
				"left stride F%d" % tick, distance)


func _landmark(f: Fighter, id: String, tick: int, origin: Vector3) -> void:
	var tag := "%s F%d " % [id, tick]
	var p := f._motion
	_check(p.clip == StringName(id) and absf(p.tick - tick) <= studies[id].tolerances.timing_frames_60hz,
		tag + "driver", [p.clip, p.tick])
	var key: Dictionary = {}
	for row in studies[id].keyframes:
		if row.frame_60hz == tick:
			key = row
			break
	if key.is_empty():
		return
	var tol: Dictionary = studies[id].tolerances
	var belt := f.pelvis.global_position
	var pos := _point(key.root_pos_m)
	var j: Dictionary = key.joints_deg
	var torso := f.bodies.Torso.rotation_degrees.z
	var shin := f.bodies.ShinL.rotation_degrees.z
	var thigh := f.bodies.ThighL.rotation_degrees.z
	var arm := f.bodies.UpperArmL.rotation_degrees.z
	var forearm := f.bodies.LowerArmL.rotation_degrees.z
	var front := f.bodies.ShinL.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
	var rear := f.bodies.ShinR.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
	var left_leads := id in ["jump_arc", "punch_light", "punch_heavy", "kick_light"]
	var plants: Dictionary = key.foot_plants
	var lead: bool = plants.left if left_leads else plants.right
	var trail: bool = plants.right if left_leads else plants.left
	_check(f._plants.has(10) == (f.grounded and lead), tag + "front anchor")
	_check(f._plants.has(6) == (f.grounded and trail), tag + "rear anchor")
	match id:
		"idle_stance":
			_check(belt.distance_to(Vector3(-pos.x, pos.y, 0)) <= tol.root_pos_m, tag + "idle belt", belt)
			_check(maxf(absf(front.y), absf(rear.y)) <= tol.root_pos_m, tag + "sole clearance")
			_angle(torso, -j.spine[2], tol, tag + "spine")
		"walk_cycle", "run_cycle":
			var sprint := id == "run_cycle"
			var flat_y := pos.y + (tick - 35) * 0.0096 if sprint else pos.y
			_check(absf(belt.y - flat_y) <= tol.root_pos_m, tag + "flat belt", belt.y)
			_angle(torso, j.spine[0] if sprint else -j.spine[2], tol, tag + "spine")
			if tick in [5, 9, 15, 37, 41, 47, 49]:
				var support := front if key.foot_plants.right else rear
				_check(absf(support.y) <= tol.root_pos_m, tag + "support", support.y)
		"jump_arc":
			if tick >= 18 and tick <= 65:
				_check(not f.grounded and minf(front.y, rear.y) > 0, tag + "airborne")
				_check(absf(belt.y - pos.y) <= tol.root_pos_m, tag + "flight height", belt.y)
				_angle(thigh, j.hip_L[2], tol, tag + "tuck")
			if tick in [72, 74, 77, 80]:
				_check(f.grounded and absf(belt.y - pos.y) <= tol.root_pos_m, tag + "compression", belt.y)
		"punch_light", "punch_heavy":
			if tick == 11 or (id == "punch_light" and tick in [13, 14]):
				_angle(arm, -j.spine[2] - j.shoulder_L[2], tol, tag + "upper")
				_angle(forearm - arm, -j.elbow_L[2], tol, tag + "extension")
				_check(absf(belt.x - origin.x + pos.x) <= tol.root_pos_m, tag + "lunge", belt.x - origin.x)
		"kick_light":
			if tick in [9, 10, 11]:
				_angle(shin, -j.knee_L[2], tol, tag + "absolute shin")
				_check(absf(rear.y) <= tol.root_pos_m, tag + "pivot", rear.y)
				_check(absf(belt.x - origin.x + pos.x) <= tol.root_pos_m, tag + "shift", belt.x - origin.x)
		"kick_heavy":
			if tick in [12, 16, 21, 22, 23, 25, 26, 27, 28]:
				_check(not f.grounded and (belt - origin).distance_to(pos) <= tol.root_pos_m, tag + "arc", belt - origin)
			if tick == 28:
				_angle(shin - thigh, j.knee_R[2], tol, tag + "boot extension")


func _angle(actual: float, expected: float, tol: Dictionary, tag: String) -> void:
	_check(absf(wrapf(actual - expected, -180, 180)) <= tol.joint_angle_deg, tag, [actual, expected])
