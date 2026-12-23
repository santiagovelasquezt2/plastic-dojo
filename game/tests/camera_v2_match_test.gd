extends SceneTree
## Replay measured belt motion through ArenaCamera, without Jolt or a renderer.
## --fixed-fps changes render cadence, so explicitly exercise both physics rates.

const Camera := preload("res://scripts/camera/arena_camera.gd")
const STUDY := "res://../research/motion/camera_tracking_smoothing/keyposes.json"
const PIXELS_PER_METRE := 115.0

class Stage extends Node3D:
	var kill_x := 8.0

class Fighter extends Node3D:
	signal impact(knockout: bool)
	var health := 100
	var grounded := true
	var pelvis := self

var rate: int
var checks := 0
var failures := 0
var study: Dictionary
var stage: Stage
var camera: Camera
var player: Fighter
var tutor: Fighter


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[CAMERA] FAIL %d Hz %s" % [rate, label])


func _run() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(STUDY)))
	if not data is Dictionary or data.get("keyframes", []).size() != 20:
		printerr("[CAMERA] FAIL missing or incomplete study")
		quit(1)
		return
	study = data
	var traces := {}
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = rate
		await physics_frame # Drain the step scheduled before the tick-rate switch.
		await physics_frame
		var start := checks
		var failed_before := failures
		_setup()
		traces[rate] = await _jump()
		_score(traces[rate])
		_steps()
		_targets()
		_edge()
		stage.free()
		print("[CAMERA] %d Hz %d/%d checks passed" % [
				hz, checks - start - (failures - failed_before), checks - start])
	_compare_rates(traces[60], traces[120])
	if not failures:
		print("[CAMERA] PASS %d checks" % checks)
	quit(1 if failures else 0)


func _setup() -> void:
	stage = Stage.new()
	root.add_child(stage)
	player = Fighter.new()
	tutor = Fighter.new()
	camera = Camera.new()
	stage.add_child(player)
	stage.add_child(tutor)
	stage.add_child(camera)
	camera.set_fighters([player, tutor])


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


# Shape-preserving Hermite interpolation between the measured belt marks.
func _slope(i: int, axis: int) -> float:
	var keys: Array = study.keyframes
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


func _belt(tick: float, i: int) -> Vector3:
	var a: Dictionary = study.keyframes[i]
	var b: Dictionary = study.keyframes[i + 1]
	var duration: float = b.frame_60hz - a.frame_60hz
	var u: float = (tick - a.frame_60hz) / duration
	var belt := _vec(a.root_pos_m).lerp(_vec(b.root_pos_m), u * u * (3 - 2 * u))
	for axis in 2:
		belt[axis] += duration * u * (1 - u) * ((1 - u) * _slope(i, axis) - u * _slope(i + 1, axis))
	return belt


func _jump() -> PackedVector3Array:
	var keys: Array = study.keyframes
	# The JSON tracks only the jumper. Estimate the stationary tutor at
	# (1028,336) and the stage axis left of centre in opening frame 12832.
	stage.position.x = -1.7
	tutor.global_position = Vector3(3.4, 1.30, 0)
	player.global_position = _vec(keys[0].root_pos_m)
	camera.reset_tracking(_vec(keys[0].camera.pos_m))
	camera._physics_process(0.0)
	# The shot starts mid-pan. Use the study's zero-lead initial velocities
	# and the first two distance marks for residual dolly speed.
	var dz: float = keys[1].camera.pos_m[2] - keys[0].camera.pos_m[2]
	camera._velocity = Vector3(-73.61 / PIXELS_PER_METRE, 22.34 / PIXELS_PER_METRE,
			dz * 60 / keys[1].frame_60hz)
	var trace := PackedVector3Array([camera.global_position])
	var i := 0
	for step in range(1, int((study.total_frames_60hz - 1) * rate / 60) + 1):
		var tick := step * 60.0 / rate
		while tick > keys[i + 1].frame_60hz:
			i += 1
		player.global_position = _belt(tick, i)
		player.grounded = tick <= study.phases[0].end_frame
		await physics_frame
		trace.append(camera.global_position)
	camera.set_physics_process(false)
	return trace


func _score(trace: PackedVector3Array) -> void:
	var crest := 0
	var widest := 0
	var bounded := true
	for i in trace.size():
		if trace[i].y > trace[crest].y:
			crest = i
		if trace[i].z > trace[widest].z:
			widest = i
		bounded = bounded and trace[i].z >= camera.min_distance and trace[i].z <= camera.max_distance
	var stride := rate / 60
	var tolerance: float = study.tolerances.timing_frames_60hz
	var peak_error := 0.0
	var squared := Vector2.ZERO
	for key in study.keyframes:
		var tick := int(key.frame_60hz)
		var pos := trace[tick * stride]
		var ref := _vec(key.camera.pos_m)
		var target := _vec(key.camera.target_m)
		var delta := Vector2(pos.x - target.x, pos.y - target.y)
		squared += delta * delta
		_check(pos.distance_to(ref) <= study.tolerances.root_pos_m,
				"tick %d position %s expected %s" % [tick, pos, ref])
		var belt := _vec(key.root_pos_m)
		var focal := 691.0 / (2 * tan(deg_to_rad(key.camera.fov_deg * 0.5)))
		var measured := (belt - target) * focal / ref.z
		var projected := (belt - Vector3(pos.x, pos.y, 0)) * focal / pos.z
		var error := projected.distance_to(measured)
		peak_error = maxf(error, peak_error)
		_check(error <= 11.0, "tick %d belt reprojection %.2f px" % [tick, error])
	var rms := Vector2(sqrt(squared.x), sqrt(squared.y)) * (PIXELS_PER_METRE / sqrt(study.keyframes.size()))
	_check(rms.x < 5 and rms.y < 4, "pan and elevation RMS %s px" % rms)
	_check(camera.fov == study.keyframes[0].camera.fov_deg and camera.keep_aspect == Camera3D.KEEP_HEIGHT
			and camera.global_basis.is_equal_approx(Basis.IDENTITY), "level, fixed vertical lens")
	_check(bounded, "jump distance bounds")
	_check(absf(crest / float(stride) - 49) <= tolerance, "late camera crest")
	_check(absf(widest / float(stride) - 52) <= tolerance and widest > crest, "delayed widest view")
	_check(absf(trace[0].z / trace[widest].z - 0.656) < 0.008, "minimum scale")
	_check(trace[10 * stride].y <= trace[9 * stride].y + 0.002
			and trace[12 * stride].y - trace[10 * stride].y < 0.02, "takeoff lag")
	_check(trace[40 * stride].y < trace[crest].y - 0.08 and trace[-1].y < trace[crest].y - 0.18,
			"rise beyond belt apex then descend")
	_check(trace[-1].z < trace[widest].z - 0.4, "push in after widest frame")
	var drift := trace[0].x - trace[6 * stride].x
	var slow := trace[20 * stride].x - trace[26 * stride].x
	_check(drift > 0.08 and slow > 0 and slow < 0.04 and trace[56 * stride].x - trace[-1].x > 0.18,
			"residual pan, slowdown, acceleration")
	print("[CAMERA] %d Hz crest %.1f widest %.1f scale %.4f RMS %s px max belt %.2f px" % [
			rate, crest / float(stride), widest / float(stride), trace[0].z / trace[widest].z, rms, peak_error])


func _steps() -> void:
	stage.position = Vector3.ZERO
	tutor.health = 0
	player.grounded = true
	player.position = Vector3(0, 1, 0)
	var home := Vector3(0, 1 + Camera.H * 0.23, camera.min_distance)
	camera.reset_tracking(home)
	camera._physics_process(0.0)
	player.position += Vector3(0.006, 0.002, 0)
	for i in rate:
		camera._physics_process(1.0 / rate)
	_check(camera.position.distance_to(home) < 0.0001, "dead zone and KO exclusion")
	player.position = Vector3(2, 3, 0)
	for i in range(1, rate / 2 + 1):
		camera._physics_process(1.0 / rate)
		if i % (rate / 10) == 0:
			var t := float(i) / rate
			var x := (2 - 0.012) * _response(10.795, t)
			var y := home.y + (2 - 0.003) * _response(10.6964, t)
			_check(camera.position.distance_to(Vector3(x, y, home.z)) < 0.0002,
					"critical pan and lift step at %.1fs" % t)
	tutor.health = 100
	tutor.position = Vector3(-30, 3, 0)
	for opening in [true, false]:
		var start := camera.min_distance if opening else camera.max_distance
		var end := camera.max_distance if opening else camera.min_distance
		var omega := 8.4 if opening else 10.0
		if not opening:
			tutor.position = player.position
		var bounded := true
		for i in range(1, rate * 2 + 1):
			camera._physics_process(1.0 / rate)
			bounded = bounded and camera.position.z >= camera.min_distance and camera.position.z <= camera.max_distance
			if i == rate / 5:
				var expected := lerpf(start, end, _response(omega, 0.2))
				_check(absf(camera.position.z - expected) < 0.001, "zoom step to %.2f" % end)
		_check(bounded and absf(camera.position.z - end) < 0.001, "zoom limit %.2f" % end)
	player.impact.emit(true)
	camera.reset_tracking(home)
	_check(camera.position == home and camera._velocity.is_zero_approx(), "round reset")


func _response(omega: float, seconds: float) -> float:
	return 1.0 - (1.0 + omega * seconds) * exp(-omega * seconds)


func _targets() -> void:
	player.position = Vector3(3.5, 1, 0)
	tutor.position = Vector3(-3.5, 1, 0)
	player.add_to_group(&"ragdoll_fighters")
	tutor.add_to_group(&"ragdoll_fighters")
	camera.set_fighters([])
	for i in rate * 2:
		camera._physics_process(1.0 / rate)
	var width := root.get_visible_rect().size.x
	var left := camera.unproject_position(tutor.position).x / width
	var right := camera.unproject_position(player.position).x / width
	_check(absf(left - 0.15) < 0.001 and absf(right - 0.85) < 0.001, "group framing")
	camera.set_fighters([player])
	for i in rate * 2:
		camera._physics_process(1.0 / rate)
	_check(absf(camera.position.x - player.position.x) < 0.015
			and not tutor.impact.is_connected(camera.shake), "subset and signal disconnect")
	var objective := Node3D.new()
	stage.add_child(objective)
	objective.position = tutor.position
	camera.objectives.append(objective)
	for i in rate * 2:
		camera._physics_process(1.0 / rate)
	_check(absf(camera.position.x) < 0.015 and camera.position.z > 8.8, "objective in frame")
	var settled := camera.position
	player.impact.emit(true)
	camera._physics_process(1.0 / rate)
	_check(camera.position.distance_to(settled) > 0.01, "knockout shake")
	camera.reset_tracking(settled)
	camera._physics_process(1.0 / rate)
	_check(camera.position.distance_to(settled) < 0.001, "reset clears shake and velocity")
	camera.objectives.clear()
	objective.free()


func _edge() -> void:
	# qDTqTf1FLE8, horizontal only. Hold the tutorial's wide lens to isolate
	# pan. The marker is a proxy for the belt in this independent take.
	var marks := [[0, 882, 0.0], [12, 881, 0.05], [36, 955, 0.87], [48, 1027, 1.27],
			[60, 1090, 2.24], [72, 1110, 8.11], [76, 1113, 9.29]]
	var ppm := 95.0
	camera.set_fighters([player, tutor])
	camera.min_distance = 360 / (ppm * tan(deg_to_rad(17.5)))
	var origin := stage.kill_x - (1113 - 640) / ppm
	for side in [-1.0, 1.0]:
		tutor.position = Vector3(side * (origin + 435 / ppm), 1, 0)
		camera.reset_tracking(Vector3(side * origin, 1.3, camera.min_distance))
		var i := 0
		for step in range(76 * rate / 60 + 1):
			var tick := step * 60.0 / rate
			while tick > marks[i + 1][0]:
				i += 1
			var u := inverse_lerp(marks[i][0], marks[i + 1][0], tick)
			var px := lerpf(marks[i][1], marks[i + 1][1], u)
			player.position = Vector3(side * (origin + (px - 640) / ppm), 1, 0)
			camera._physics_process(1.0 / rate)
			var drift: float = (camera.position.x * side - origin) * ppm
			if tick == marks[i + 1][0]:
				var expected: float = marks[i + 1][2]
				_check(absf(drift - expected) < 2.0,
						"edge at tick %d drift %.2f px expected %.2f" % [tick, drift, expected])


func _compare_rates(a: PackedVector3Array, b: PackedVector3Array) -> void:
	var peak := Vector3.ZERO
	for i in a.size():
		peak = peak.max((a[i] - b[2 * i]).abs())
	_check(peak.x < 0.015 and peak.y < 0.02 and peak.z < 0.07, "60/120 Hz delta %s" % peak)
	print("[CAMERA] maximum 60/120 Hz difference %s m" % peak)
