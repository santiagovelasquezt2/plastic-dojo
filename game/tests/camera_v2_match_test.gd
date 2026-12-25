extends SceneTree
## Replay measured belt motion through ArenaCamera, then verify the live match reveal.
## --fixed-fps changes render cadence, so explicitly exercise both physics rates.

const Camera := preload("res://scripts/camera/arena_camera.gd")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const POT := preload("res://scenes/props/clay_pot.tscn")
const STUDY := "res://../research/motion/camera_%s/keyposes.json"
const PIXELS_PER_METRE := 115.0

class Stage extends Node3D:
	var kill_x := 8.0

class Fighter extends Node3D:
	signal impact(knockout: bool)
	signal combat_cue(kind: StringName, point: Vector3)
	var health := 100
	var grounded := true
	var knocked_down := false
	var pelvis: Node3D = self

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


func _study(name: String, count: int) -> Dictionary:
	var path := ProjectSettings.globalize_path(STUDY % name)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("keyframes", []).size() != count:
		_check(false, "missing or incomplete " + name)
		return {}
	return data


func _run() -> void:
	study = _study("tracking_smoothing", 20)
	var framing := _study("framing_zoom", 127)
	var impacts := _study("impact_shake", 160)
	var slowmo := _study("slowmo_timing", 20)
	if failures:
		quit(1)
		return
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
		_framing(framing.keyframes)
		_no_shake(impacts.keyframes)
		_timing(slowmo)
		_edge()
		await _wall()
		stage.free()
		await _winner()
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
	_check(is_equal_approx(camera.min_distance, 5.6 * Camera.H), "combat zoom floor")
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
		# Two fighters at one place are held at the usual shot distance. The old
		# value, 2.45 H / 0.68 of picture height, came with the padded framing.
		var end := camera.max_distance if opening else camera.min_distance
		var omega := 8.4 if opening else 4.2
		if not opening:
			tutor.position = player.position
		var bounded := true
		for i in range(1, rate * 3 + 1):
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
	# Reference frames a pair of about 7 m at 9.5 m, the belts 67% of the width
	# apart (rACwTMDssIE 214.08 s, 7.18 m at 9.53 m; Glade after "Go!" 69%,
	# 5bfIZyc1oE0 363 s; 74% held before it, 362.0 s). The old value here was
	# 54.7%: 1.15 H of side padding that only the game, never a replay, had.
	var gap := 0.5 - 3.5 / (camera.min_distance * _aperture() * root.get_visible_rect().size.aspect())
	_check(absf(left - gap) < 0.001 and absf(right - (1 - gap)) < 0.001, "wide pair framing")
	_check(right - left > 0.62 and right - left < 0.76, "wide pair fills 62-76% of the width")
	camera.set_fighters([player])
	for i in rate * 2:
		camera._physics_process(1.0 / rate)
	_check(absf(camera.position.x - player.position.x) < 0.015
			and not tutor.impact.has_connections() and not tutor.combat_cue.has_connections(), "subset and signal disconnect")
	var objective := Node3D.new()
	stage.add_child(objective)
	objective.position = tutor.position
	camera.objectives.append(objective)
	for i in rate * 2:
		camera._physics_process(1.0 / rate)
	_check(absf(camera.position.x) < 0.015 and camera.position.z > 8.8, "objective in frame")
	var settled := camera.position
	# Reference has no KO zoom pulse: the scale stays at 0.993-1.007 through the
	# KO at 4RphqKqOZOE 36.2-36.8 s (audit row 9).
	player.health = 0
	player.impact.emit(true)
	camera._physics_process(1.0 / rate)
	_check(camera.position.distance_to(settled) < 0.001, "a KO starts no zoom pulse")
	player.health = 100
	camera.reset_tracking(settled)
	camera._physics_process(1.0 / rate)
	_check(camera.position.distance_to(settled) < 0.001, "reset clears velocity")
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


func _aperture() -> float:
	return 2 * tan(deg_to_rad(17.5))


# Only Blue is digitized in the JSON. Recover the other extreme belts
# from study.md's measured L/R/T/B percentages at each marked tick.
const MARGINS := [
	[[0,6,18,44,25], [3,7,18,46,23], [12,11,18,53,26], [16,13,19,57,26],
	[24,15,20,68,25], [30,16,21,74,22], [42,19,22,72,23], [48,19,20,70,28], [54,19,20,54,28]],
	[[55,34,36,29,20], [69,32,34,38,24], [79,29,31,49,26], [81,28,31,52,26],
	[85,27,29,50,28], [89,26,27,47,29], [97,25,25,41,31], [107,24,23,39,34], [125,21,21,38,34]],
	[[126,16,21,53,45], [140,17,18,34,43], [146,18,18,25,38], [150,20,21,20,35],
	[158,23,26,19,30], [162,26,30,22,28], [170,30,34,17,24], [174,32,36,16,23],
	[184,36,37,19,20], [196,37,38,22,18]],
]


func _gaps(mark: Array) -> Vector4:
	return Vector4(mark[1], mark[2], mark[3], mark[4]) * 0.01


func _framing(keys: Array) -> void:
	stage.kill_x = 20
	var cast := [player, tutor]
	var index := 0
	for marks in MARGINS:
		if index > 0:
			var extra := Fighter.new()
			stage.add_child(extra)
			cast.append(extra)
		camera.set_fighters(cast)
		var start := _vec(keys[index].camera.pos_m)
		camera.reset_tracking(start)
		var next: Dictionary = keys[index + 1]
		camera._velocity.z = (next.camera.pos_m[2] - start.z) * 60 / (next.frame_60hz - marks[0][0])
		tutor.grounded = cast.size() != 2
		var mark := 0
		var peak_error := Vector4.ZERO
		var scale_error := 0.0
		var scales := PackedFloat32Array()
		var stride := rate / 60
		for step in range((marks[-1][0] - marks[0][0]) * stride + 1):
			var tick: float = marks[0][0] + float(step) / stride
			while tick > keys[index + 1].frame_60hz:
				index += 1
			while tick > marks[mark + 1][0]:
				mark += 1
			var a: Dictionary = keys[index]
			var b: Dictionary = keys[index + 1]
			var t := inverse_lerp(a.frame_60hz, b.frame_60hz, tick)
			var ref := _vec(a.camera.pos_m).lerp(_vec(b.camera.pos_m), t)
			var u := inverse_lerp(marks[mark][0], marks[mark + 1][0], tick)
			var gaps := _gaps(marks[mark]).lerp(_gaps(marks[mark + 1]), u)
			var height := ref.z * _aperture()
			var width := height * 16 / 9
			player.position = _vec(a.root_pos_m).lerp(_vec(b.root_pos_m), t)
			var top := ref.y + (0.5 - gaps.z) * height
			var bottom := ref.y + (gaps.w - 0.5) * height
			tutor.position = Vector3(ref.x + (0.5 - gaps.y) * width, top, 0)
			if cast.size() == 2 and absf(player.position.y - bottom) > absf(player.position.y - top):
				tutor.position.y = bottom
			if cast.size() >= 3:
				cast[2].position = Vector3(ref.x, bottom, 0)
			if cast.size() == 4:
				cast[3].position = Vector3(ref.x, top, 0)
				tutor.position.y = (top + bottom) * 0.5
			camera._physics_process(0 if step == 0 else 1.0 / rate)
			var scale_now := start.z / camera.position.z
			scales.append(scale_now)
			scale_error = maxf(scale_error, absf(scale_now - start.z / ref.z))
			if u == 1 or step == 0:
				var actual := Vector4.ONE
				for fighter in cast:
					var p := camera.unproject_position(fighter.position) / root.get_visible_rect().size
					actual = actual.min(Vector4(p.x, 1 - p.x, p.y, 1 - p.y))
				peak_error = peak_error.max((actual - gaps).abs())
		index += 2 # Next shot starts after the last interpolation pair.
		print("[CAMERA] %dP scale error %.3f margins %s" % [cast.size(), scale_error, peak_error])
		_check(scale_error < 0.06, "scale trajectory %dP" % cast.size())
		_check(peak_error[peak_error.max_axis_index()] < 0.04,
				"pelvis margins %dP" % cast.size())
		match cast.size():
			2:
				_check(scales[42 * stride] < 0.93 and scales[-1] > scales[42 * stride], "2P reversal")
			3:
				_check(scales[-1] > 1.42 and scales[-1] > scales[42 * stride], "3P tightening")
			4:
				_check(scales[14 * stride] > 1 and scales[-1] < 0.60, "4P vertical pullback")
	tutor.grounded = true
	camera.set_fighters([player, tutor])
	stage.kill_x = 8
	for i in [2, 3]:
		cast[i].free()


# Reference has no impact shake (audit row 24). The study's own residuals stay
# under one 720p pixel for every event class (largest 0.96 px, with 0.08-0.38 px
# of baseline noise) and show "No stable oscillator or exponential decay".
# The lens must therefore stay exactly on its tracking springs through a
# light hit, a heavy hit, a Chi Slam cue, a wall-slam cue and a knockout.
func _no_shake(keys: Array) -> void:
	camera.set_fighters([player])
	player.position = Vector3.ZERO
	var events := [&"light", &"heavy", &"pot", &"slam", &"ko"]
	for block in events.size():
		var event: StringName = events[block]
		var measured_peak := 0.0
		var anchor := block * 32 + 8
		for i in range(anchor, anchor + 24):
			var lens: Dictionary = keys[i].camera
			measured_peak = maxf(measured_peak, _vec(lens.shake_m).length() * 720 / (_aperture() * lens.pos_m[2]))
		_check(measured_peak < 1.0, "%s reference residual %.2f px is sub-pixel" % [event, measured_peak])
		var start := Vector3(0, Camera.H * 0.23, keys[anchor].camera.pos_m[2])
		camera.reset_tracking(start)
		player.health = 100
		camera._physics_process(0)
		var peak := 0.0
		var stride := rate / 60
		for step in range(31 * stride + 1):
			if step == 8 * stride:
				match event:
					&"light", &"heavy":
						player.health -= 6 if event == &"light" else 14
						player.impact.emit(false)
					&"slam":
						player.combat_cue.emit(&"slam", Vector3.ZERO)
						player.combat_cue.emit(&"wall_slam", Vector3.ZERO)
					&"ko":
						player.impact.emit(true)
			camera._physics_process(0 if step == 8 * stride else 1.0 / rate)
			var delta := camera.position - camera._center
			peak = maxf(peak, Vector2(delta.x, delta.y).length() * 720 / (_aperture() * camera.position.z))
		print("[CAMERA] %s lens offset %.4f px, reference residual %.3f px" % [event, peak, measured_peak])
		_check(peak < 0.001, "%s adds no shake" % event)
	player.health = 100


# Replays the KO of camera_slowmo_timing (4FBm7_KmQbI 457.40-458.40 s) with a
# survivor two metres to the right. Reference keeps the clock at 1.0x, has no KO
# zoom pulse (4RphqKqOZOE 36.2-36.8 s: scale 0.993-1.007; the study's zoom-in
# starts 0.4 s before the flash, so it is tracking), does not hold the dead
# fighter as a target (5bfIZyc1oE0 347.25 s: victim already out of frame) and
# reframes the survivor in about two seconds (5bfIZyc1oE0 114.8-117.0 s).
func _timing(data: Dictionary) -> void:
	var keys: Array = data.keyframes
	var flash := int(data.phases[2].start_frame)
	var stride := rate / 60
	player.health = 100
	tutor.position = Vector3(2, 0, 0)
	camera.set_fighters([player, tutor])
	camera.reset_tracking(Vector3(1, 0.3, keys[0].camera.pos_m[2]))
	var previous := Vector3.INF
	var at_ko := Vector3.INF
	var nearest := INF
	var widest := 0.0
	var fastest := 0.0
	var i := 0
	for step in range(int(data.total_frames_60hz - 1) * stride + 1):
		var tick := float(step) / stride
		while tick > keys[i + 1].frame_60hz:
			i += 1
		var t := inverse_lerp(keys[i].frame_60hz, keys[i + 1].frame_60hz, tick)
		player.position = _vec(keys[i].root_pos_m).lerp(_vec(keys[i + 1].root_pos_m), t)
		if tick == flash:
			player.health = 0
			player.impact.emit(true)
		camera._physics_process(0 if step == 0 else 1.0 / rate)
		_check(Engine.time_scale == keys[i].camera.time_scale and Engine.time_scale == 1.0, "KO clock")
		_check(previous != camera.position, "no frozen picture at %.1f" % tick)
		_check(is_equal_approx(camera._center.z, camera.position.z), "no KO lens on top of tracking at %.1f" % tick)
		if tick == flash:
			at_ko = camera.position
			_check(camera.position.distance_to(previous + camera._velocity / rate) < 0.01,
					"the KO tick continues the motion of the shot")
		elif tick > flash:
			nearest = minf(nearest, camera.position.z)
			widest = maxf(widest, camera.position.z)
			fastest = maxf(fastest, camera.position.distance_to(previous) * rate)
			# The body flies 2.3 m to the left. The shot never goes with it.
			_check(camera.position.x > at_ko.x - 0.002, "the dead fighter is no target at %.1f" % tick)
		previous = camera.position
	_check(player.position.x < -2.0, "the replay covers the flight of the body")
	# Two seconds after the KO the survivor has the shot to himself.
	for step in rate * 2:
		camera._physics_process(1.0 / rate)
		nearest = minf(nearest, camera.position.z)
		widest = maxf(widest, camera.position.z)
		fastest = maxf(fastest, camera.position.distance_to(previous) * rate)
		previous = camera.position
	var alone := camera.position
	_check(absf(alone.x - tutor.position.x) < 0.05, "survivor reframed two seconds after the KO")
	# One eased move from the shot at the KO to the survivor: no pulse in or
	# out on the way, and never a cut.
	_check(nearest > minf(at_ko.z, alone.z) - 0.02 and widest < maxf(at_ko.z, alone.z) + 0.02,
			"no KO zoom pulse (%.3f to %.3f m, lens %.3f to %.3f m)" % [at_ko.z, alone.z, nearest, widest])
	_check(fastest < 3.0, "eased reframe, fastest %.2f m/s" % fastest)
	print("[CAMERA] %d Hz KO reframe: lens %.3f -> %.3f m, x %.3f -> %.3f m, fastest %.2f m/s" % [
			rate, at_ko.z, alone.z, at_ko.x, alone.x, fastest])
	player.health = 100


# A knocked-down body that Jolt stops dead against a wall moves the picture
# only through tracking: no camera-side slam kick (audit row 24).
func _wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	wall.add_child(shape)
	stage.add_child(wall)
	var belt := RigidBody3D.new()
	belt.gravity_scale = 0
	belt.collision_layer = 4
	belt.position.x = -2
	shape = CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	belt.add_child(shape)
	stage.add_child(belt)
	player.pelvis = belt
	player.knocked_down = true
	camera.set_fighters([player])
	camera.reset_tracking(Vector3(0, 0, camera.min_distance))
	camera.set_physics_process(true)
	belt.linear_velocity.x = 8
	var stopped := false
	var offset := 0.0
	for step in range(rate / 2):
		await physics_frame
		stopped = stopped or absf(belt.linear_velocity.x) < 2
		var delta := camera.position - camera._center
		offset = maxf(offset, Vector2(delta.x, delta.y).length())
	_check(stopped and offset < 0.000001, "Jolt wall stop adds no shake")
	camera.set_physics_process(false)
	player.pelvis = player
	belt.queue_free()
	wall.queue_free()


func _winner() -> void:
	var arena := MATCH.instantiate()
	arena.score_limit = 1
	root.add_child(arena)
	await physics_frame
	var pot := POT.instantiate()
	arena.add_child(pot)
	pot.shattered.emit(Vector3.ZERO, 10)
	var play: Vector3 = arena.camera.global_position
	arena.fighters[1].health = 0
	await physics_frame
	var held: Vector3 = arena.camera.global_position
	var belt: Vector3 = arena.fighters[0].pelvis.global_position
	# Reference has no step in the zoom when a match ends (4RphqKqOZOE: 00:00 from
	# 70.44 s, the view closes smoothly from 71.47 s; 5bfIZyc1oE0 346.6-348.4 s
	# "smooth, no dip"). The check here was an instant 1.2x punch-in.
	_check(held.distance_to(play) < 0.01, "no zoom step at the end of the match")
	for step in range(rate / 2):
		_check(arena.hud.result == -1 and arena.camera.global_position == held
				and arena.fighters[0].pelvis.global_position == belt
				and not arena.fighters[0].can_process(), "winner hold tick %d" % step)
		await physics_frame
	_check(arena.hud.result == 1 and arena.fighters[0].can_process()
			and not arena.fighters[1].can_process() and arena.vfx._bursts.size() == 1,
			"winner released after exactly half a second")
	_check(not is_instance_valid(pot) or pot.is_queued_for_deletion(), "clear props before reveal")
	for step in range(rate * 5 / 2 - 1):
		await physics_frame
	_check(arena.can_process() and arena.fighters[0].pelvis.global_position.is_finite(),
			"winner stays live during reveal")
	await physics_frame
	_check(not arena.can_process(), "match ends after 2.5 seconds of reveal")
	arena.free()
