extends SceneTree

const START := Vector3(-2, 1.3, 0)
const SPRING := Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING
var toy := RagdollFighter.new()
var failures := 0
var peak_gap := 0.0
var peak_speed := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FLOP] FAIL ", label)


func _sample() -> void:
	for body in toy.get_ragdoll_bodies():
		_check(body.global_transform.is_finite() and body.linear_velocity.is_finite() and body.angular_velocity.is_finite(), "finite body")
		_check(body.global_position.y > -0.05 and body.global_position.x < 11.55, "deck and wall")
		peak_speed = maxf(peak_speed, body.linear_velocity.length())
	for spec in toy._joint_specs:
		var a: Vector3 = toy._bodies[spec.a].to_global(spec.anchor - toy._rest_offsets[spec.a])
		var b: Vector3 = toy._bodies[spec.b].to_global(spec.anchor - toy._rest_offsets[spec.b])
		peak_gap = maxf(peak_gap, a.distance_to(b))


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	toy.setup(0, Color.GREEN, START)
	root.add_child(toy)
	for tick in 180:
		await physics_frame
	# No launch impulse. Gravity and deck contact alone must fold the guard.
	var guard := toy._lower_arm_l.rotation.z - toy._torso.rotation.z
	toy._trigger_ko(null, "gravity")
	var fold := 0.0
	for tick in 150:
		await physics_frame
		_sample()
		fold = maxf(fold, absf(angle_difference(guard, toy._lower_arm_l.rotation.z - toy._torso.rotation.z)))
	for joint in toy._joints.values():
		_check(not joint.get_flag_z(SPRING), "limp joints")
	_check(fold > 0.55 and toy._torso.global_position.y < 0.7, "gravity collapse")
	for tag in ["melee", "chi_ball_lv5", "firefly", "chi_slam"]:
		toy.respawn_at(START)
		for tick in 165:
			await physics_frame
		_check(toy.is_alive and toy.health == 100 and toy._torso.global_position.y > 0.9 and absf(toy._torso.rotation.z) < 0.25, "upright respawn")
		for joint in toy._joints.values():
			_check(joint.get_flag_z(SPRING), "restored drive")
		toy.receive_hit(20, Vector3(10, 11, 0), null, true, tag)
		var spin := 0.0
		var arc := 0.0
		for tick in 180:
			await physics_frame
			_sample()
			if tick > 2 and tick < 45:
				spin = maxf(spin, absf(toy._torso.angular_velocity.z))
				arc += toy._torso.angular_velocity.z / 120.0
		print("[FLOP] ", tag, " spin=", spin, " arc=", arc)
		_check(spin > 2 and absf(arc) > 0.55 and spin < 35, tag + " tumble")
	print("[FLOP] fold=", fold, " gap=", peak_gap, " speed=", peak_speed)
	_check(peak_gap < 0.025 and peak_speed < 40, "joint and velocity bounds")
	quit(int(failures > 0))
