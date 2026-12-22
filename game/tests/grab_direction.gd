extends SceneTree

const START := Vector3(-5.8, 4.35, 0.0)
var a := RagdollFighter.new()
var b := RagdollFighter.new()
var staff := preload("res://scenes/weapons/staff.tscn").instantiate() as WeaponBase
var p := InputIntent.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _step(steps := 1) -> void:
	for i in steps:
		a.apply_intent(p, 1.0 / 120.0)
		b.apply_intent(null, 1.0 / 120.0)
		p.reset_edge_flags()
		await physics_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[CHOICE] FAIL ", label)


func _target() -> String:
	if a.state == RagdollFighter.FighterState.SWINGING:
		return "beam"
	if b.is_grabbed():
		return "opponent"
	if staff.holder == a:
		return "staff"
	return "none"


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	a.setup(0, Color.GREEN, START)
	b.setup(1, Color.BLUE, START + Vector3.RIGHT * 0.7)
	root.add_child(a)
	root.add_child(b)
	root.add_child(staff)
	await physics_frame
	for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2(0, 1)]:
		p.clear()
		a.reset_for_match(START)
		b.reset_for_match(START + Vector3.RIGHT * 0.70)
		staff.global_position = START + Vector3(-0.72, 0.30, 0)
		staff.linear_velocity = Vector3.ZERO
		staff.regrab_lock_timer = 0.0
		await _step(2)
		p.move = direction
		p.grab_pressed = true
		p.grab_held = true
		await _step()
		var expected := "beam"
		if direction.x > 0:
			expected = "opponent"
		elif direction.x < 0:
			expected = "staff"
		_check(_target() == expected, "initial " + expected)
		p.move = Vector2(0, 1) if direction.x != 0 else Vector2.LEFT
		await _step(8)
		print("[CHOICE] direction=", direction, " held=", _target())
		_check(_target() == expected, "hold " + expected + " through aim change")
		if expected == "staff":
			p.punch_pressed = true
			await _step(2)
			_check(_target() == "none" and staff.is_thrown, "throw without auto-grabbing a beam")
			p.grab_held = false
			await _step()
			p.grab_held = true
			p.grab_pressed = true
			await _step()
			_check(_target() == "beam", "fresh press selects beam")
		a.release_controls()
		_check(_target() == "none", "disconnect releases " + expected)
	staff.queue_free()
	for heading: float in [1.0, -1.0]:
		p.clear()
		a.reset_for_match(Vector3(-2 * heading, 1.3, 0))
		b.reset_for_match(Vector3(10 * heading, 1.3, 0))
		await _step(240)
		p.move = Vector2(heading, 0)
		p.punch_held = true
		p.chi_mod_pressed = true
		await _step(28)
		var hands := a._get_left_hand_tip().distance_to(a._get_right_hand_tip())
		var feet := a._lower_leg_l.position.distance_to(a._lower_leg_r.position)
		var reach := (a._get_right_hand_tip().x - a.get_focus_position().x) * heading
		print("[DASH] heading=", heading, " hands=", hands, " feet=", feet, " reach=", reach)
		_check(a.chi_system.is_in_firefly() and hands > 0.2 and feet > 0.2 and reach > 0.5, "staggered dash")
		a.release_controls()
		_check(not a.chi_system.is_busy(), "disconnect clears dash")
	# A third fighter can rescue a captive. Holding the button must not
	# pin the stunned victim or immediately switch to a new target.
	p.clear()
	a.reset_for_match(Vector3(-1, 1.3, 0))
	b.reset_for_match(Vector3(-0.2, 1.3, 0))
	var rival := RagdollFighter.new()
	rival.setup(2, Color.YELLOW, Vector3(3, 1.3, 0))
	root.add_child(rival)
	await _step(240)
	p.grab_pressed = true
	p.grab_held = true
	await _step(15)
	_check(a.is_holding_fighter() and b.is_grabbed(), "rescue setup")
	b.receive_hit(16, Vector3(6, 8, 0), rival, true)
	_check(b.is_stunned() and not b.is_grabbed() and not a.is_holding_fighter(), "knockdown breaks both ends of grip")
	await _step(360)
	print("[RESCUE] grabbed=", b.is_grabbed(), " stunned=", b.is_stunned(), " timer=", b._stun_timer)
	_check(not b.is_stunned() and not b.is_grabbed() and b.is_grounded() and b.is_alive, "recovered after rescue")
	print("[CHOICE] failures=", failures)
	quit(1 if failures else 0)
