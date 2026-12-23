extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backend := root.world_3d.direct_space_state.get_class()
	if backend != "JoltPhysicsDirectSpaceState3D":
		_fail("Expected Jolt Physics, got " + backend)
		return
	if Engine.physics_ticks_per_second != 120 or not physics_interpolation:
		_fail("Expected 120 Hz with physics interpolation enabled")
		return

	# --fixed-fps controls the frame clock. Exercise both simulation rates on each run.
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		if not await _test_fall(rate):
			_fail("Invalid free fall at %d Hz" % rate)
			return
	print("[BOOTSTRAP] PASS")
	quit()


func _test_fall(rate: int) -> bool:
	var body := RigidBody3D.new()
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	var collider := CollisionShape3D.new()
	collider.shape = SphereShape3D.new()
	body.add_child(collider)
	root.add_child(body)
	await physics_frame
	var start_y := body.position.y
	var start_speed := body.linear_velocity.y
	var previous_y := start_y
	for tick in range(rate / 2):
		await physics_frame
		if not body.transform.is_finite() or not body.linear_velocity.is_finite():
			return false
		if body.position.y >= previous_y:
			return false
		previous_y = body.position.y

	# Half a second at 20 units/s², allowing one tick of integration error.
	var drop := start_y - body.position.y
	var speed_gain := start_speed - body.linear_velocity.y
	body.queue_free()
	print("[BOOTSTRAP] Jolt %d Hz: drop=%.4f delta_v=%.4f" % [rate, drop, speed_gain])
	return absf(drop - (2.5 - 0.5 * start_speed)) <= 10.0 / rate and is_equal_approx(speed_gain, 10.0)


func _fail(reason: String) -> void:
	printerr("[BOOTSTRAP] FAIL ", reason)
	quit(1)
