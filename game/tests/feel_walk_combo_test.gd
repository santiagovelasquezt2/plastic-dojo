extends SceneTree
## Tests playbook items CB-1 (reference 6-combo prefix tree), CB-2 (additive
## contact-point hit impulses + live-pose transitions), CB-3 (footage-measured
## bounded input buffer + mash breaks combos), and SP-1 (buffered guard during
## standing hitstun, never across knockdown/get-up rise) at 60 and 120 Hz.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const ComboTree := preload("res://scripts/physics/combo_tree.gd")
const Scene := preload("res://scenes/combat/ragdoll_fighter.tscn")

var hz := 60
var step := 1
var checks := 0
var failures := 0
var floor_body: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[FEEL_COMBO] FAIL %d Hz %s got %s" % [hz, label, detail])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FEEL_COMBO] FAIL requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	floor_body = StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	col.shape = box
	floor_body.add_child(col)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	await physics_frame

	_test_tree_data()
	await _test_all_six_combos()
	await _test_last_press_branch_switch()
	await _test_additive_impulses_and_live_pose()
	await _test_buffer_and_mash_break()
	await _test_blocked_no_chain()
	await _test_post_window_length()
	await _test_sp1_guard_buffer()

	print("[FEEL_COMBO] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, checks, failures])
	quit(int(failures > 0))


func _pair(gap := 0.86) -> Array[Fighter]:
	var a: Fighter = Scene.instantiate()
	var b: Fighter = Scene.instantiate()
	a.facing = 1
	b.facing = -1
	b.position.x = gap
	root.add_child(a)
	root.add_child(b)
	for i in 28 * step:
		await physics_frame
	return [a, b]


func _free_pair(pair: Array[Fighter]) -> void:
	for f in pair:
		f.free()
	await physics_frame


func _test_tree_data() -> void:
	var expected := {
		&"KP": "Plastic Fist",
		&"KKP": "Plastic Ram",
		&"KKK": "Back Kick",
		&"PK": "Lob Kick",
		&"PPK": "Side Kick",
		&"PPP": "Uppercut",
	}
	var seen_vecs: Dictionary[String, bool] = {}
	for id: StringName in expected:
		var node := ComboTree.get_move(id)
		_check(node != null and node.is_finisher and node.display_name == expected[id], "tree node " + str(id), node)
		var v := node.launch
		var key := "%.2f,%.2f" % [v.x, v.y]
		_check(not seen_vecs.has(key), "distinct launch vector " + str(id), v)
		seen_vecs[key] = true
	# Kick-led knock away (horizontal > vertical); punch-led launch steeply.
	for id: StringName in [&"KP", &"KKP", &"KKK"]:
		var v := ComboTree.get_move(id).launch
		_check(v.x > v.y, "kick-led knocks away " + str(id), v)
	_check(ComboTree.get_move(&"KKP").launch.length() > ComboTree.get_move(&"KP").launch.length(),
		"Plastic Ram stronger than Plastic Fist")
	for id: StringName in [&"PK", &"PPK", &"PPP"]:
		var v := ComboTree.get_move(id).launch
		_check(rad_to_deg(atan2(v.y, v.x)) >= 38.0, "punch-led launches " + str(id), v)
	_check(ComboTree.POST_WINDOW_F60 < 11.0, "shortened post window", ComboTree.POST_WINDOW_F60)


func _run_sequence(seq: Array, aim := Vector2.RIGHT) -> Dictionary:
	var pair := await _pair(0.84)
	var a := pair[0]
	var b := pair[1]
	var named: Array[String] = []
	var hit_ticks: Array[int] = []
	var joints_trace: Array[float] = []
	var launch_v := Vector3.ZERO
	a.combo_named.connect(func(n: String, _p: Vector3): named.append(n))
	var prev_hp := b.health
	var step_idx := 0
	var sent_next := false
	a.press(seq[0], aim)
	for f in range(1, 95):
		for s in step:
			await physics_frame
		# Track attacking distance gently on flat ground so multi-step strings stay in reach.
		if not b.knocked_down:
			var gap := b.pelvis.global_position.x - a.pelvis.global_position.x
			a.set_move(1.0 if gap > 0.80 else 0.0, false)
		else:
			a.set_move(0.0, false)
		if b.health < prev_hp:
			hit_ticks.append(f)
			prev_hp = b.health
			if b.knocked_down and launch_v == Vector3.ZERO:
				launch_v = b._velocity()
		if a._combo_step == step_idx and not sent_next and step_idx + 1 < seq.size():
			var node := a._combo_node()
			var next_btn: StringName = seq[step_idx + 1]
			var edge := node.edge_for(next_btn) if node else null
			if edge != null and a.frame >= edge.link_end - 3.0:
				a.press(next_btn, aim)
				sent_next = true
		elif a._combo_step > step_idx:
			step_idx = a._combo_step
			sent_next = false
		joints_trace.append(a.bodies.LowerArmL.rotation.z)
		if b.knocked_down and not named.is_empty():
			break
	await _free_pair(pair)
	return {named = named, hits = hit_ticks, launch_v = launch_v, joints = joints_trace}


func _test_all_six_combos() -> void:
	var cases := [
		{seq = [&"kick", &"punch"], name = "Plastic Fist", kind = "away"},
		{seq = [&"kick", &"kick", &"punch"], name = "Plastic Ram", kind = "away"},
		{seq = [&"kick", &"kick", &"kick"], name = "Back Kick", kind = "away"},
		{seq = [&"punch", &"kick"], name = "Lob Kick", kind = "launch"},
		{seq = [&"punch", &"punch", &"kick"], name = "Side Kick", kind = "fly"},
		{seq = [&"punch", &"punch", &"punch"], name = "Uppercut", kind = "launch"},
	]
	var fist_speed := 0.0
	var ram_speed := 0.0
	for c in cases:
		var res := await _run_sequence(c.seq)
		_check(res.named.has(c.name), "combo name " + c.name, [c.seq, res.named, res.hits])
		var lv: Vector3 = res.launch_v
		_check(res.hits.size() == c.seq.size(), "hit count " + c.name, res.hits)
		for i in range(1, res.hits.size()):
			var gap: int = res.hits[i] - res.hits[i - 1]
			_check(gap >= 12 and gap <= 28, "reference cadence gap " + c.name, gap)
		if c.name == "Plastic Fist":
			fist_speed = lv.length()
		elif c.name == "Plastic Ram":
			ram_speed = lv.length()
		if c.kind == "away":
			_check(lv.x > lv.y, c.name + " launches more away than up", lv)
		elif c.kind == "launch":
			_check(lv.y > lv.x, c.name + " launches steeply upward", lv)
		elif c.kind == "fly":
			_check(lv.x > 6.0 and lv.y > 5.0, c.name + " sends flying", lv)
	_check(ram_speed > fist_speed, "live Plastic Ram faster than Plastic Fist", [ram_speed, fist_speed])


func _test_last_press_branch_switch() -> void:
	# Pressing P then switching to K inside the pre-window selects Lob Kick (last-press-wins).
	var pair := await _pair(0.84)
	var a := pair[0]
	var b := pair[1]
	var named: Array[String] = []
	a.combo_named.connect(func(n: String, _p: Vector3): named.append(n))
	a.press(&"punch", Vector2.RIGHT)
	for f in range(1, 55):
		for s in step:
			await physics_frame
		if f == 16:
			a.press(&"punch", Vector2.RIGHT)
		elif f == 19:
			a.press(&"kick", Vector2(0.5, 0.85))
		if b.knocked_down:
			break
	_check(a._combo_id == &"PK" or named.has("Lob Kick"), "last-press-wins branch switch to Lob Kick", [a._combo_id, named])
	await _free_pair(pair)


func _test_additive_impulses_and_live_pose() -> void:
	# Same punch from rest vs moving target: post-hit velocity must preserve entry momentum.
	var pair_rest := await _pair(0.95)
	var a0 := pair_rest[0]
	var b0 := pair_rest[1]
	var dv_expected := Vector3(4.0, 1.0, 0.0)
	b0.receive_hit(a0, 6, dv_expected, true, false, Fighter.HitTier.LIGHT, Vector3.LEFT, 0.0, b0.bodies.Torso, b0.bodies.Torso.global_position, 2.0)
	await physics_frame
	var v_rest := b0._velocity()
	await _free_pair(pair_rest)

	var pair_moving := await _pair(0.95)
	var a1 := pair_moving[0]
	var b1 := pair_moving[1]
	var pre_v := Vector3(2.5, 0.5, 0.0)
	b1._launch(pre_v)
	await physics_frame
	var before_v := b1._velocity()
	b1.receive_hit(a1, 6, dv_expected, true, false, Fighter.HitTier.LIGHT, Vector3.LEFT, 0.0, b1.bodies.Torso, b1.bodies.Torso.global_position, 2.0)
	await physics_frame
	var v_moving := b1._velocity()
	await _free_pair(pair_moving)
	var dt_tick := 1.0 / float(hz)
	var grav_drop := float(ProjectSettings.get_setting("physics/3d/default_gravity")) * dt_tick
	_check(v_moving.x > v_rest.x + 1.5, "additive impulse preserves vx momentum", [v_rest, v_moving, before_v])
	_check(v_moving.y > v_rest.y + before_v.y - grav_drop - 0.15, "additive impulse preserves vy momentum", [v_rest, v_moving, before_v])

	# Struck limb spin: hitting Head imparts higher head angular impulse than hitting Torso.
	var pair_head := await _pair(0.95)
	var bh := pair_head[1]
	var pt_h := bh.bodies.Head.global_position + Vector3(0.0, 0.22, 0.0)
	bh.receive_hit(pair_head[0], 6, Vector3(5.0, 0.0, 0.0), false, false, Fighter.HitTier.LIGHT, Vector3.LEFT, 0.0, bh.bodies.Head, pt_h, 4.0)
	await physics_frame
	var omega_head := absf(bh.bodies.Head.angular_velocity.z)
	await _free_pair(pair_head)

	var pair_torso := await _pair(0.95)
	var bt := pair_torso[1]
	var pt_t := bt.bodies.Torso.global_position
	bt.receive_hit(pair_torso[0], 6, Vector3(5.0, 0.0, 0.0), false, false, Fighter.HitTier.LIGHT, Vector3.LEFT, 0.0, bt.bodies.Torso, pt_t, 4.0)
	await physics_frame
	var omega_torso_head := absf(bt.bodies.Head.angular_velocity.z)
	await _free_pair(pair_torso)
	_check(omega_head > omega_torso_head + 0.5, "35% contact-point head whip > torso hit", [omega_head, omega_torso_head])

	# Different entry states yield different live joint trajectories (no canned pose snap).
	var r1 := await _run_sequence([&"punch", &"punch", &"punch"], Vector2.RIGHT)
	var r2 := await _run_sequence([&"punch", &"punch", &"punch"], Vector2(0.85, 0.5).normalized())
	var diff_sum := 0.0
	for i in mini(r1.joints.size(), r2.joints.size()):
		diff_sum += absf(r1.joints[i] - r2.joints[i])
	_check(diff_sum > 0.2, "aim/entry changes live joint trajectory", diff_sum)


func _test_buffer_and_mash_break() -> void:
	# 1) Startup press is recorded (never dropped) and cleanly expired.
	var pair := await _pair(0.84)
	var a := pair[0]
	a.press(&"punch", Vector2.RIGHT)
	for s in step:
		await physics_frame
	a.press(&"punch", Vector2.RIGHT)  # frame 1 (inside startup 0..5)
	for s in 3 * step:
		await physics_frame
	var saw_record := false
	var saw_expire := false
	for ev in a._buffer_events:
		if ev.kind == &"record": saw_record = true
		if ev.kind == &"expire": saw_expire = true
	_check(saw_record and saw_expire, "startup press recorded then expired", a._buffer_events)
	await _free_pair(pair)

	# 2) Mashing every 3 F60 and every 4 F60 breaks the string before finisher.
	for interval in [3, 4]:
		var mp := await _pair(0.84)
		var ma := mp[0]
		var mb := mp[1]
		var named: Array[String] = []
		ma.combo_named.connect(func(n: String, _p: Vector3): named.append(n))
		ma.press(&"punch", Vector2.RIGHT)
		var broke := false
		for f in range(1, 55):
			for s in step:
				await physics_frame
			if f % interval == 0:
				ma.press(&"punch", Vector2.RIGHT)
			if ma._combo_broken:
				broke = true
		_check(broke, "mash interval %d breaks string" % interval, [ma._combo_id, ma._buffer_events.size()])
		_check(named.is_empty() and not mb.knocked_down, "mash interval %d does not finish Uppercut" % interval, [named, mb.health])
		await _free_pair(mp)


func _test_blocked_no_chain() -> void:
	var pair := await _pair(0.86)
	var a := pair[0]
	var b := pair[1]
	b.press(&"guard", Vector2.LEFT)
	for i in 6 * step:
		await physics_frame
	a.press(&"punch", Vector2.RIGHT)
	for f in range(1, 36):
		for s in step:
			await physics_frame
		if f == 19:
			a.press(&"punch", Vector2.RIGHT)
	_check(a._combo_step == 0 and b.health == 100 and b._guard_hp < 30,
		"blocked strike does not advance combo", [a._combo_step, b.health, b._guard_hp])
	await _free_pair(pair)


func _test_post_window_length() -> void:
	# Verify shortened post-move window (6 F60, down from 11 F60).
	var pair := await _pair(0.86)
	var a := pair[0]
	var b := pair[1]
	a.press(&"punch", Vector2.RIGHT)
	for f in range(1, 40):
		for s in step:
			await physics_frame
		if a.action == &"":
			break
	var start_win := a._combo_window
	_check(start_win > 0.0 and start_win <= ComboTree.POST_WINDOW_F60 + 0.01, "post window <= 6 F60", start_win)
	for i in 8 * step:
		await physics_frame
	_check(a._combo_window == 0.0 and a._combo_pending_id == &"", "post window expires by 8 F60", [a._combo_window, a._combo_pending_id])
	await _free_pair(pair)


func _test_sp1_guard_buffer() -> void:
	# 1) Pressing guard during standing hitstun buffers it and raises guard on first actionable tick.
	var pair := await _pair(0.95)
	var a := pair[0]
	var b := pair[1]
	b.receive_hit(a, 6, Vector3(2.0, 0.0, 0.0), false, false, Fighter.HitTier.LIGHT)
	_check(b.in_hitstun(), "victim entered light hitstun")
	b.press(&"guard", Vector2.LEFT)
	_check(b._guard_buffer and b.action == &"", "guard buffered, does not cancel hitstun", [b._guard_buffer, b.action])
	# Second light hit refreshes hitstun; guard buffer stays alive.
	b.receive_hit(a, 6, Vector3(2.0, 0.0, 0.0), false, false, Fighter.HitTier.LIGHT)
	_check(b._guard_buffer, "guard buffer survives second standing hit")
	var guard_started := -1
	var blocking_at := -1
	for f in range(1, 40):
		for s in step:
			await physics_frame
		if guard_started < 0 and b.action == &"guard":
			guard_started = f
		if blocking_at < 0 and b._blocking(Vector3.LEFT):
			blocking_at = f
			break
	_check(guard_started > 0 and guard_started <= 26, "guard starts on first actionable tick", guard_started)
	_check(blocking_at > guard_started and blocking_at - guard_started <= 5, "guard becomes active ~3 F60 after start", [guard_started, blocking_at])
	await _free_pair(pair)

	# 2) release_action() cancels buffered guard while in hitstun.
	var p2 := await _pair(0.95)
	var b2 := p2[1]
	b2.receive_hit(p2[0], 6, Vector3(2.0, 0.0, 0.0), false, false, Fighter.HitTier.LIGHT)
	b2.press(&"guard", Vector2.LEFT)
	b2.release_action()
	_check(not b2._guard_buffer, "release_action clears buffered guard")
	await _free_pair(p2)

	# 3) Do NOT buffer guard during knockdown / get-up rise (UNKNOWN-MEASURE).
	var p3 := await _pair(0.95)
	var b3 := p3[1]
	b3.receive_hit(p3[0], 12, Vector3(2.0, 9.0, 0.0), false, false, Fighter.HitTier.LAUNCH)
	_check(b3.knocked_down, "victim knocked down")
	b3.press(&"guard", Vector2.LEFT)
	_check(not b3._guard_buffer, "no guard buffer while knocked down")
	b3._hit_state = -1
	b3.knocked_down = false
	b3._getup_clip = &"getup_supine"
	b3._getup_clock = 5.0
	b3.press(&"guard", Vector2.LEFT)
	_check(not b3._guard_buffer, "no guard buffer during get-up rise (UNKNOWN-MEASURE)")
	await _free_pair(p3)
