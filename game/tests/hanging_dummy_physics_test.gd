extends SceneTree
## GAP-272. Rope-hung training dummy: strike response, damping, symmetry,
## bounded energy under spam, floor clearance and 60/120 Hz parity.

const Dummy := preload("res://scripts/props/hanging_training_dummy.gd")
const PIVOT := Vector3(-2.663, 6.07, -0.58)
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const RATES := [60, 120]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[HANGING_DUMMY] FAIL %d Hz " % Engine.physics_ticks_per_second, reason)


func _make(at := PIVOT, stepped := false) -> Node3D:
	var dummy := Dummy.new()
	dummy.position = at
	root.add_child(dummy)
	# Deterministic cases drive step_pendulum by hand.
	dummy.set_physics_process(stepped)
	return dummy


func _mid(dummy: Node3D) -> float:
	return dummy.global_position.y - dummy.body_distance()


# Peak and trace of one blow, sampled every 0.1 s.
func _swing_trace(rate: int, impulse: Vector3, seconds: float) -> Dictionary:
	var dummy := _make()
	var response: Dictionary = dummy.apply_strike(impulse, _mid(dummy))
	var samples := PackedVector2Array()
	var peak := 0.0
	for i in int(seconds * rate):
		dummy.step_pendulum(1.0 / rate)
		peak = maxf(peak, rad_to_deg(dummy.angle.length()))
		if (i + 1) % (rate / 10) == 0:
			samples.append(dummy.angle)
	var out := {response = response, peak = peak, samples = samples,
		angle = dummy.angle, speed = dummy.angular_velocity.length()}
	dummy.free()
	return out


func _run() -> void:
	_parity()
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		_model()
		_strikes(rate)
		_damping(rate)
		_symmetry(rate)
		_spam(rate)
		_floor(rate)
		_bad_input(rate)
		await _engine_contacts(rate)
		await _fighter_contacts(rate)
		_audio()
		print("[HANGING_DUMMY] %d Hz done, %d checks, %d failures" % [rate, checks, failures])
	if failures:
		quit(1)
		return
	print("[HANGING_DUMMY] PASS %d checks" % checks)
	quit()


func _model() -> void:
	var dummy := _make()
	var drum: Node3D = dummy.get_node("Swing/Body")
	for part in ["Base", "TorsoLow", "TorsoMid", "TorsoTop", "Lip", "Cap",
			"Socket", "Hollow", "Peg0", "Peg1", "Peg2", "Peg3", "Eye"]:
		_check(drum.has_node(part), "Model part " + part)
	_check(dummy.has_node("Swing/Rope0") and dummy.has_node("Swing/Rope1"), "Rope strands")
	var rope: AABB = (dummy.get_node("Swing/Rope0") as MeshInstance3D).mesh.get_aabb()
	_check(absf(rope.end.y) < 0.02, "Rope reaches the pivot %s" % rope)
	_check(absf(rope.position.y + dummy.body_distance() - 0.66) < 0.03, "Rope reaches the eye %s" % rope)
	_check(absf(dummy.body_position().y - 2.54) < 0.05, "Drum sits where the baked dummy was %s" % dummy.body_position())
	var span := 0.0
	for i in 4:
		var peg := drum.get_node("Peg%d" % i) as MeshInstance3D
		var box := peg.transform * peg.mesh.get_aabb()
		span = maxf(span, maxf(absf(box.position.x), absf(box.end.x)))
	_check(span > 0.7 and span <= Dummy.PEG_REACH, "Peg span %.3f" % span)
	dummy.free()


func _strikes(rate: int) -> void:
	var dummy := _make()
	var clacks: Array[float] = []
	var cues: Array[StringName] = []
	dummy.hit.connect(func(_p: Vector3, s: float): clacks.append(s))
	dummy.combat_cue.connect(func(kind: StringName, _p: Vector3): cues.append(kind))
	var response: Dictionary = dummy.apply_strike(Vector3(21, 0, 0), _mid(dummy))
	_check(response.keys().has("angular_impulse") and response.keys().has("hit_strength")
		and response.keys().has("swing_angle_deg"), "Response keys")
	_check(response.angular_impulse > 60.0, "Angular impulse %s" % response)
	_check(absf(response.hit_strength - 0.7) < 0.01, "Strength %s" % response)
	_check(response.swing_angle_deg > 12.0 and response.swing_angle_deg < 30.0, "Solid kick angle %s" % response)
	_check(clacks.size() == 1 and cues == [&"wood_clack"], "One clack per blow")
	for i in rate / 2:
		dummy.step_pendulum(1.0 / rate)
	_check(dummy.angle.x > 0.1 and absf(dummy.angle.y) < 0.0001, "Swings away from the blow %s" % dummy.angle)
	_check(dummy.body_position().x > PIVOT.x + 0.4, "Drum moves toward +X")
	dummy.free()

	var light := _make()
	var tap: Dictionary = light.apply_strike(Vector3(1.5, 0, 0), _mid(light))
	_check(tap.swing_angle_deg > 0.3 and tap.swing_angle_deg < 3.0 and light.hit_count == 0,
		"A brush only nudges %s" % tap)
	light.free()

	var low := _make()
	var high := _make()
	var a: Dictionary = low.apply_strike(Vector3(15, 0, 0), _mid(low) - 0.5)
	var b: Dictionary = high.apply_strike(Vector3(15, 0, 0), _mid(high) + 0.5)
	_check(a.angular_impulse > b.angular_impulse and a.swing_angle_deg > b.swing_angle_deg,
		"Lower blow has the longer lever %s %s" % [a, b])
	low.free()
	high.free()

	var depth := _make()
	depth.apply_strike(Vector3(0, 0, 15), _mid(depth))
	for i in rate / 2:
		depth.step_pendulum(1.0 / rate)
	_check(depth.angle.y > 0.05 and absf(depth.angle.x) < 0.0001, "Second axis swings in depth")
	_check(depth.body_position().z > PIVOT.z + 0.15, "Depth moves toward +Z")
	depth.free()

	var turned := _make()
	turned.rotation.y = PI / 2
	turned.apply_strike(Vector3(15, 0, 0), _mid(turned))
	for i in rate / 2:
		turned.step_pendulum(1.0 / rate)
	_check(turned.body_position().x > PIVOT.x + 0.2, "World impulse holds on a rotated prop")
	turned.free()


func _damping(rate: int) -> void:
	var dummy := _make()
	dummy.apply_strike(Vector3(25, 0, 8), _mid(dummy))
	var peaks: Array[float] = []
	var window := 0.0
	var previous: float = dummy.energy()
	var rose := 0.0
	var crossings := 0
	var last_x := 0.0
	for i in 40 * rate:
		dummy.step_pendulum(1.0 / rate)
		window = maxf(window, dummy.angle.length())
		rose = maxf(rose, dummy.energy() - previous)
		previous = dummy.energy()
		if last_x < 0.0 and dummy.angle.x >= 0.0:
			crossings += 1
		last_x = dummy.angle.x
		if (i + 1) % (4 * rate) == 0:
			peaks.append(window)
			window = 0.0
	for i in range(1, 6):
		_check(peaks[i] < peaks[i - 1] * 0.6, "Amplitude decays %s" % [peaks])
	_check(rose < 0.002, "Free swing never gains energy %f" % rose)
	_check(crossings >= 4, "It oscillates, not overdamped (%d)" % crossings)
	_check(dummy.angle == Vector2.ZERO and dummy.angular_velocity == Vector2.ZERO,
		"Returns to a true rest %s %s" % [dummy.angle, dummy.angular_velocity])
	# Ambient sway keeps it alive at rest, gently.
	var low := INF
	var high := -INF
	for i in 8 * rate:
		dummy.step_pendulum(1.0 / rate)
		var x := rad_to_deg(dummy.display_angle().x)
		low = minf(low, x)
		high = maxf(high, x)
	_check(high - low > 0.8 and high - low < 2.0, "Idle sway range %.2f deg" % (high - low))
	_check(dummy.angle == Vector2.ZERO, "Idle sway adds no simulated motion")
	dummy.free()


func _symmetry(rate: int) -> void:
	var left := _swing_trace(rate, Vector3(-22, 0, 0), 4.0)
	var right := _swing_trace(rate, Vector3(22, 0, 0), 4.0)
	_check(is_equal_approx(left.response.swing_angle_deg, right.response.swing_angle_deg)
		and is_equal_approx(left.response.hit_strength, right.response.hit_strength)
		and is_equal_approx(left.response.angular_impulse, right.response.angular_impulse),
		"Mirrored responses %s %s" % [left.response, right.response])
	var worst := 0.0
	for i in left.samples.size():
		worst = maxf(worst, (left.samples[i] + right.samples[i]).length())
	_check(left.samples.size() == 40 and worst < 0.0001, "Mirrored swing %f" % worst)
	_check(right.peak <= right.response.swing_angle_deg and right.peak > right.response.swing_angle_deg * 0.8,
		"Predicted peak %.2f actual %.2f (drag only lowers it)" % [right.response.swing_angle_deg, right.peak])


func _spam(rate: int) -> void:
	var dummy := _make()
	var rng := RandomNumberGenerator.new()
	rng.seed = 272
	var bound: float = dummy.gravity / dummy.body_distance() * (1.0 - cos(deg_to_rad(dummy.max_angle_deg))) + 0.01
	var worst_angle := 0.0
	var worst_energy := 0.0
	var finite := true
	for i in 6 * rate:
		# Several blows every tick, some of them absurd.
		for n in 4:
			var impulse := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
			impulse *= 1e9 if n == 3 else 60.0
			var response: Dictionary = dummy.apply_strike(impulse, rng.randf_range(0.0, 9.0))
			finite = finite and is_finite(response.swing_angle_deg) and is_finite(response.angular_impulse) \
				and response.swing_angle_deg <= dummy.max_angle_deg + 0.001
		dummy.step_pendulum(1.0 / rate)
		finite = finite and dummy.angle.is_finite() and dummy.angular_velocity.is_finite() \
			and dummy.body_position().is_finite()
		worst_angle = maxf(worst_angle, rad_to_deg(dummy.angle.length()))
		worst_energy = maxf(worst_energy, dummy.energy())
	_check(finite, "Spam stays finite")
	_check(worst_angle <= dummy.max_angle_deg + 0.001, "Angle clamp %.3f" % worst_angle)
	_check(worst_energy <= bound, "Energy bound %.4f <= %.4f" % [worst_energy, bound])
	# Pumping one way reaches the stop and still comes home.
	for i in 2 * rate:
		dummy.apply_strike(Vector3(500, 0, 0), _mid(dummy))
		dummy.step_pendulum(1.0 / rate)
		worst_angle = maxf(worst_angle, rad_to_deg(dummy.angle.length()))
	_check(worst_angle > dummy.max_angle_deg - 3.0 and worst_angle <= dummy.max_angle_deg + 0.001,
		"One-way spam reaches the stop only %.3f" % worst_angle)
	for i in 40 * rate:
		dummy.step_pendulum(1.0 / rate)
	_check(dummy.angle == Vector2.ZERO, "Recovers after spam %s" % dummy.angle)
	dummy.free()


func _floor(rate: int) -> void:
	# A pivot far too low for the authored rope, at full swing.
	for at: Vector3 in [PIVOT, Vector3(0, 2.6, 0)]:
		var dummy := _make(at)
		var lowest := INF
		var meshes := dummy.find_children("*", "MeshInstance3D", true, false)
		for i in 3 * rate:
			dummy.apply_strike(Vector3(400, 0, 400 if i % rate < rate / 2 else -400), _mid(dummy))
			dummy.step_pendulum(1.0 / rate)
			for mesh: MeshInstance3D in meshes:
				lowest = minf(lowest, (mesh.global_transform * mesh.mesh.get_aabb()).position.y)
		_check(lowest > dummy.floor_y, "Never reaches the floor from %s, lowest %.3f" % [at, lowest])
		dummy.free()


func _bad_input(rate: int) -> void:
	var dummy := _make()
	for impulse: Vector3 in [Vector3(NAN, 0, 0), Vector3(INF, 0, 0), Vector3.ZERO]:
		var response: Dictionary = dummy.apply_strike(impulse, 2.5)
		_check(response.angular_impulse == 0.0 and response.hit_strength == 0.0, "Rejects %s" % impulse)
	dummy.apply_strike(Vector3(10, 0, 0), NAN)
	for dt: float in [NAN, INF, -1.0, 0.0]:
		dummy.step_pendulum(dt)
	_check(dummy.angle == Vector2.ZERO and dummy.angular_velocity == Vector2.ZERO, "Bad input is inert")
	dummy.apply_strike(Vector3(20, 0, 0), _mid(dummy))
	dummy.step_pendulum(30.0)
	_check(dummy.angle.is_finite() and dummy.angle.length() < 1.0, "A long hitch stays bounded")
	dummy.free()


func _parity() -> void:
	for impulse: Vector3 in [Vector3(6, 0, 0), Vector3(22, 0, 0), Vector3(-30, 8, 12), Vector3(500, 0, 0)]:
		var slow := _swing_trace(60, impulse, 6.0)
		var fast := _swing_trace(120, impulse, 6.0)
		var worst := 0.0
		for i in slow.samples.size():
			worst = maxf(worst, rad_to_deg((slow.samples[i] - fast.samples[i]).length()))
		_check(slow.samples.size() == fast.samples.size() and worst < 0.05,
			"60/120 angle parity %s worst %.4f deg" % [impulse, worst])
		_check(absf(slow.peak - fast.peak) < 0.1, "60/120 peak %.3f %.3f" % [slow.peak, fast.peak])


func _ball(at: Vector3, velocity: Vector3) -> RigidBody3D:
	var ball := RigidBody3D.new()
	ball.collision_layer = 16
	ball.collision_mask = 0
	ball.mass = 0.65
	ball.gravity_scale = 0.0
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.linear_damp = 0.0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	shape.shape = sphere
	ball.add_child(shape)
	ball.position = at
	root.add_child(ball)
	ball.linear_velocity = velocity
	return ball


# Real Jolt contacts, ticked by the engine at the active physics rate.
func _engine_contacts(rate: int) -> void:
	var peaks := {}
	for side: float in [-1.0, 1.0]:
		var dummy := _make(PIVOT, true)
		await physics_frame
		# The prop flies on z = 0, in front of the drum, as match props do.
		var ball := _ball(Vector3(PIVOT.x - side * 1.5, _mid(dummy), 0.0), Vector3(side * 16.0, 0, 0))
		var peak := 0.0
		for i in rate:
			await physics_frame
			peak = maxf(peak, rad_to_deg(dummy.angle.x * side))
		_check(dummy.hit_count == 1, "Thrown prop strikes once (%d), side %d" % [dummy.hit_count, side])
		_check(peak > 4.0 and peak < 25.0, "Thrown prop swing %.2f deg" % peak)
		_check(ball.linear_velocity.x * side < 12.0, "The wood takes speed off the prop %s" % ball.linear_velocity)
		peaks[side] = peak
		ball.free()
		dummy.free()
	_check(absf(peaks[-1.0] - peaks[1.0]) < 0.8, "Contact symmetry %s" % peaks)

	var idle := _make(PIVOT, true)
	await physics_frame
	var resting := _ball(Vector3(PIVOT.x, _mid(idle), 0.0), Vector3.ZERO)
	for i in rate / 2:
		await physics_frame
	_check(idle.hit_count == 0 and idle.angle.length() < 0.001, "A still body does not strike")
	resting.free()
	idle.free()


# No reference clip shows a hanging dummy being hit, so it has no studied sound
# (cloud-reference-audit row 6). The only sound it had was the borrowed kung-fu
# film thock, which is not in reference (audio audit C3, PLAYBOOK AU-1/AU-2).
# Inside a level with a sound bank the blow stays a signal and plays nothing.
func _audio() -> void:
	var level := Node3D.new()
	var bank := AudioBank.new()
	bank.name = "AudioBank"
	level.add_child(bank)
	var dummy := Dummy.new()
	dummy.position = PIVOT
	level.add_child(dummy)
	root.add_child(level)
	dummy.set_physics_process(false)
	var cues: Array[StringName] = []
	dummy.combat_cue.connect(func(kind: StringName, _p: Vector3): cues.append(kind))
	dummy.apply_strike(Vector3(1.0, 0, 0), _mid(dummy))
	_check(cues.is_empty() and bank.get_child_count() == 0, "A brush is silent")
	dummy.apply_strike(Vector3(21, 0, 0), _mid(dummy))
	_check(cues == [&"wood_clack"], "A blow is still signalled")
	_check(bank.get_child_count() == 0 and not AudioBank.manifest.has(&"wood_thump"),
		"A blow plays no borrowed film thock")
	bank.stop_all()
	level.free()


# A real ragdoll: many limbs arrive, but one blow is one clack.
func _fighter_contacts(rate: int) -> void:
	var dummy := _make(PIVOT, true)
	var fighter: Node3D = FIGHTER.instantiate()
	fighter.position = Vector3(PIVOT.x - 1.4, _mid(dummy) - 0.9, 0.0)
	root.add_child(fighter)
	fighter.set_physics_process(false)
	await physics_frame
	for part: RigidBody3D in fighter.bodies.values():
		part.gravity_scale = 0.0
		part.linear_velocity = Vector3(9.0, 0, 0)
	var peak := 0.0
	for i in int(rate * 0.2):
		await physics_frame
	var early: int = dummy.hit_count
	for i in rate:
		await physics_frame
		peak = maxf(peak, rad_to_deg(dummy.angle.x))
	_check(early == 1, "One flying body, one clack (%d)" % early)
	_check(peak > 10.0 and peak <= dummy.max_angle_deg, "Fighter swings the dummy %.2f deg" % peak)
	fighter.free()
	dummy.free()
