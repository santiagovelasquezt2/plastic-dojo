extends SceneTree
## Isolate hit response from hit detection. Inject a knockback at the same
## point in each trial, then measure live Jolt bodies at 120 Hz.
const DT := 1.0 / 120
var f := RagdollFighter.new()
var camera: Camera3D
var output := OS.get_environment("DOJO_FRAME_DIR")
var failures := 0
var blocks := 0
var peak_gap := 0.0
var longest_gap := 0
var invalid := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[REACTION] FAIL ", label)


func _run() -> void:
	seed(423)
	var arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	if "--frames" in OS.get_cmdline_user_args():
		if output.is_empty() or DisplayServer.get_name() == "headless":
			quit(2)
			return
		RenderingServer.render_loop_enabled = false
		DirAccess.make_dir_recursive_absolute(output)
		var world := WorldEnvironment.new()
		world.name = "WorldEnvironment"
		root.add_child(world)
		camera = Camera3D.new()
		camera.fov = 39
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(camera)
	root.add_child(arena)
	if camera:
		arena.get_node("ArenaModel").hide()
		arena.get_node("FallbackVisuals").show()
		arena.get_node("Lighting/SunLight").shadow_enabled = false
	f.setup(0, Color.WHITE, Vector3(0, 1.3, 0))
	root.add_child(f)
	f.sfx_event.connect(func(sound, _pos):
		if sound == "block":
			blocks += 1
	)
	await _trial("idle", Vector2.ZERO)
	await _trial("guard", Vector2(-9, 4), false, true)
	await _trial("rear", Vector2(9, 4), false, true)
	await _trial("left", Vector2(-9, 4))
	await _trial("right", Vector2(9, 4))
	await _trial("lift", Vector2(0, 13))
	await _trial("diagonal", Vector2(-7, 10))
	await _trial("air-down", Vector2(4, -10), true)
	await _trial("air-up", Vector2(4, 8), true)
	_check(not invalid and peak_gap < 0.15 and longest_gap < 12, "finite planar bodies and connected joints")
	print("[REACTION] peak gap m=", peak_gap, " sustained ticks=", longest_gap, " failures=", failures)
	quit(int(failures > 0))


func _gap() -> float:
	for body in f.get_ragdoll_bodies():
		if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite() or absf(body.global_position.z) > 0.05:
			invalid = true
	var worst := 0.0
	for spec in f._joint_specs:
		var a: RigidBody3D = f._bodies[spec.a]
		var b: RigidBody3D = f._bodies[spec.b]
		var one := a.to_global(spec.anchor - f._rest_offsets[spec.a])
		var two := b.to_global(spec.anchor - f._rest_offsets[spec.b])
		worst = maxf(worst, one.distance_to(two))
	return worst


func _trial(label: String, force: Vector2, airborne := false, guarding := false) -> void:
	f.respawn_at(Vector3(0, 1.3, 0))
	var intent := InputIntent.new()
	for i in 240:
		intent.jump_pressed = airborne and i == 204
		intent.block_held = guarding and i >= 210
		f.apply_intent(intent, DT)
		await physics_frame
	_check(f.is_grounded() != airborne and (not airborne or f.get_focus_position().y > 2.5), label + " start")
	var start := f.get_focus_position()
	var initial_pose := f._head.global_position - f._pelvis.global_position
	var initial_hand := f._get_right_hand_tip() - start
	var hit := label not in ["guard", "idle"]
	blocks = 0
	if force != Vector2.ZERO:
		f.receive_hit(16, Vector3(force.x, force.y, 0), null, true)
	_check(f.is_stunned() == hit and f.health == (84 if hit else 100), label + " damage")
	_check(blocks == int(label == "guard"), label + " directional guard")
	intent.clear()
	var early := Vector3.ZERO
	var apex := 0.0
	var tilt := 0.0
	var hand := 0.0
	var recovered := -1
	var gap := 0.0
	var gapped := 0
	for tick in range(1, 361):
		f.apply_intent(intent, DT)
		await physics_frame
		if camera and tick in [12, 46, 103, 180]:
			var focus := f.get_focus_position()
			camera.position = Vector3(focus.x, maxf(1.26, focus.y), 4.7)
			camera.force_update_transform()
			camera.reset_physics_interpolation()
			_capture.call_deferred(label, tick)
		var separation := _gap()
		gap = maxf(gap, separation)
		gapped = gapped + 1 if separation > 0.10 else 0
		longest_gap = maxi(longest_gap, gapped)
		var delta := f.get_focus_position() - start
		if tick == 12:
			early = delta
		apex = maxf(apex, delta.y)
		var axis := f._head.global_position - f._pelvis.global_position
		tilt = maxf(tilt, rad_to_deg(initial_pose.angle_to(axis)))
		hand = maxf(hand, initial_hand.distance_to(f._get_right_hand_tip() - f.get_focus_position()))
		if recovered < 0 and not f.is_stunned() and f.is_grounded() and axis.normalized().y > 0.94:
			recovered = tick
	peak_gap = maxf(peak_gap, gap)
	print("[REACTION] %s 100ms=(%.3f,%.3f) rise=%.3f tilt_deg=%.1f hand_m=%.3f upright_tick=%d gap_m=%.4f" % [label, early.x, early.y, apex, tilt, hand, recovered, gap])
	_check(recovered >= 0 and recovered < 240 and f.is_grounded() and f.is_alive, label + " recovery")
	if hit:
		_check(recovered >= 115, label + " knockdown")
		_check(Vector2(early.x, early.y).dot(force.normalized()) > 0.18, label + " direction")
		_check(tilt > 50 and hand > 0.18, label + " articulated recoil")
	else:
		_check(early.length() < 0.08 and recovered <= 3 and tilt < 12, label + " stable")
	match label:
		"left", "right", "rear":
			_check(early.x * signf(force.x) > 0.3 and apex < 0.2, label + " lateral")
		"lift":
			_check(absf(early.x) < 0.12 and apex > 0.4, "vertical launch")
		"diagonal":
			_check(early.x < -0.2 and early.y > 0.15, "rising diagonal")
		"air-up", "air-down":
			_check(early.x > 0.12 and early.y * signf(force.y) > 0.2, label + " vertical response")
	# Confirm the recovered fighter can actually move under player control.
	var before := f.get_focus_position().x
	intent.move.x = -1 if before > 0 else 1
	for tick in 45:
		f.apply_intent(intent, DT)
		await physics_frame
	_check((f.get_focus_position().x - before) * intent.move.x > 0.8, label + " control")


# Render once the camera transform has reached the server, without advancing
# another simulation tick. Use --fixed-fps 120 for the optional stills.
func _capture(label: String, tick: int) -> void:
	RenderingServer.force_draw()
	var frame := root.get_texture().get_image()
	_check(frame.save_png(output.path_join("%s_%03d.png" % [label, tick])) == OK, "capture")
