extends SceneTree
## Six consecutive reactions, with the same settled pose and input for each.
## Optional reel frames: set DOJO_FRAME_DIR and run graphically at --fixed-fps 120
## with -- --frames. Four physics ticks per frame gives 30 fps playback.

const START := Vector3(-2, 1.3, 0)
const HIT := Vector3(10, 11, 0)
const TRIALS := 6
var failures := 0
var max_penetration := 0.0
var initial_pose: Array[Transform3D] = []
var output := OS.get_environment("DOJO_FRAME_DIR")
var camera: Camera3D


class Reaction:
	var peaks := Vector4.ZERO # left/right forearm, left/right shin relative to torso
	var head_arc := 0.0
	var landing := PackedFloat32Array() # torso and the same four relative angles

	# Compare radians, independent of world translation and sequence number.
	func distinct(other: Reaction) -> bool:
		if absf(head_arc - other.head_arc) >= deg_to_rad(15):
			return true
		var diff := (peaks - other.peaks).abs()
		if diff[diff.max_axis_index()] >= deg_to_rad(20):
			return true
		var squared := 0.0
		for i in landing.size():
			squared += pow(angle_difference(landing[i], other.landing[i]), 2)
		return sqrt(squared / landing.size()) >= deg_to_rad(20)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[VARIANCE] FAIL ", label)


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	if "--frames" in OS.get_cmdline_user_args():
		if output.is_empty() or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(output) != OK:
			quit(2)
			return
		RenderingServer.render_loop_enabled = false
		root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		camera = Camera3D.new()
		camera.fov = 41
		root.add_child(camera)

	_check(Engine.physics_ticks_per_second == 120, "120 Hz physics")
	var unique: Array[Reaction] = []
	var toy := RagdollFighter.new()
	toy.setup(0, Color.GREEN, START)
	root.add_child(toy)
	for trial in TRIALS:
		toy.respawn_at(START)
		var result := await _trial(toy, trial)
		if not result.landing.is_empty() and unique.all(result.distinct):
			unique.append(result)
	_check(unique.size() >= 5, "at least five pairwise distinct reactions")
	print("[VARIANCE] distinct=%d/%d max_penetration_m=%.4f failures=%d" % [
		unique.size(), TRIALS, max_penetration, failures])
	if camera:
		RenderingServer.render_loop_enabled = true
		await process_frame
	quit(int(failures > 0))


func _trial(toy: RagdollFighter, trial: int) -> Reaction:
	var bodies := toy.get_ragdoll_bodies()
	for tick in 180:
		await physics_frame
	# Eliminate tiny solver residuals while preserving the live hit sequence.
	for i in bodies.size():
		var body := bodies[i]
		if trial == 0:
			initial_pose.append(body.global_transform)
		body.global_transform = initial_pose[i]
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	_check(toy.is_grounded(), "grounded start")

	var result := Reaction.new()
	var previous := toy._head.rotation.z
	var start_angles := _limbs(toy)
	toy.receive_hit(20, HIT, null, true, "melee")
	_check(toy.is_stunned() and toy.health == 80, "same hit accepted")
	var airborne := false
	for tick in 180:
		await physics_frame
		var clearance := INF
		for body in bodies:
			if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite():
				_check(false, "nonfinite %s at tick %d" % [body.name, tick])
				return result
			clearance = minf(clearance, _bottom(body))
			var pos := body.global_position
			_check(pos.y > 0 and absf(pos.z) < 0.05 and absf(pos.x) < 10, "over main deck")
		# Allow shallow solver overlap but never let a body centre cross the deck.
		max_penetration = maxf(max_penetration, -clearance)
		_check(clearance > -0.05, "deck penetration %.3f m at tick %d" % [-clearance, tick])
		if result.landing.is_empty():
			airborne = airborne or clearance > 0.1
			result.head_arc += angle_difference(previous, toy._head.rotation.z)
			previous = toy._head.rotation.z
			var angles := _limbs(toy)
			for i in 4:
				result.peaks[i] = maxf(result.peaks[i], absf(angle_difference(start_angles[i], angles[i])))
			if airborne and clearance <= 0.01:
				result.landing.append(toy._torso.rotation.z)
				for i in 4:
					result.landing.append(angles[i])
		if camera and tick % 4 == 0:
			camera.position = Vector3(toy._torso.global_position.x, 1.55, 4.8)
			camera.force_update_transform()
			_capture.call_deferred(trial, tick / 4)

	_check(not result.landing.is_empty(), "lift and land")
	var landing_deg := PackedInt32Array()
	for angle in result.landing:
		landing_deg.append(roundi(rad_to_deg(wrapf(angle, -PI, PI))))
	print("[VARIANCE] %d peak_deg=%s head_deg=%.1f landing_deg=%s" % [
		trial + 1, (result.peaks * (180 / PI)).round(), rad_to_deg(result.head_arc), landing_deg])
	return result


func _limbs(toy: RagdollFighter) -> Vector4:
	return Vector4(toy._lower_arm_l.rotation.z, toy._lower_arm_r.rotation.z,
		toy._lower_leg_l.rotation.z, toy._lower_leg_r.rotation.z) - Vector4.ONE * toy._torso.rotation.z


# Project the entire rotating collider onto Y. The main deck surface is y=0.
func _bottom(body: RigidBody3D) -> float:
	var shape := (body.get_child(0) as CollisionShape3D).shape
	if shape is SphereShape3D:
		return body.global_position.y - shape.radius
	var cap := shape as CapsuleShape3D
	return body.global_position.y - cap.radius - (cap.height * 0.5 - cap.radius) * absf(body.global_basis.y.y)


func _capture(trial: int, frame: int) -> void:
	RenderingServer.force_draw()
	var path := output.path_join("%d_%03d.png" % [trial, frame])
	_check(root.get_texture().get_image().save_png(path) == OK, "save frame")
