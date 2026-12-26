extends SceneTree
## Compare the live rigs against the external study. Run with --fixed-fps 60
## and 120 so process, physics and the interpolated half-ticks are all covered.
const EDITOR := preload("res://scenes/ui/character_editor.tscn")
const LESSON := preload("res://scenes/challenges/solo_tutorial.tscn")
const SOURCE := "../research/motion/menu_editor_poses/keyposes.json"
const Editor := preload("res://scripts/ui/character_editor.gd")
const PAD := 4
# The editor turn (https://www.youtube.com/watch?v=cOZJkHw1MEw 563.50 to
# 566.83 s, study ticks 101 to 301) is three eased approaches: to +52 degrees
# from tick 108, to -57 degrees from tick 180 and to the front from tick 231.
# That is a held direction, not a clip: the figure faces the front at 520,
# 523, 543 and 563 s of the same page. The test thus plays the inferred stick
# and compares the figure with every measured sample. The study's own turn
# estimate is good to 1.44 degrees, and its tolerance is 12 degrees.
const TURN_FIT := 6.0
const TURN_RMS := 2.0

var hz: int
var step: int
var keys: Array
var tolerance: Dictionary
var checks := 0
var failures := 0
var max_bearing := 0.0
var max_position := 0.0
var max_turn := 0.0
var turn_squares := 0.0
var turn_samples := 0
var registration := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 15:
			printerr("[MENU_EDITOR_POSES] FAIL ", label, " got ", actual)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	var path := ProjectSettings.globalize_path("res://").path_join(SOURCE)
	var study = JSON.parse_string(FileAccess.get_file_as_string(path))
	if hz not in [60, 120] or not study is Dictionary:
		printerr("Requires --fixed-fps 60 or 120 and ", path)
		quit(1)
		return
	keys = study.keyframes
	tolerance = study.tolerances
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	await _editor()
	await _tutorial()
	print("[MENU_EDITOR_POSES] %s %d Hz checks=%d failures=%d max bearing=%.3f deg max root=%.4f m max turn=%.2f deg" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, failures, max_bearing, max_position, max_turn])
	quit(int(failures > 0))


func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _yaw(key: Dictionary) -> float:
	var orbit := _vector(key.camera.pos_m) - _vector(key.camera.target_m)
	return atan2(-orbit.x, orbit.z)


# Reconstruct the measured directions independently of the runtime tables.
# Check the projected bearing too, since pitch foreshortens the visible link.
func _direction(actual: Vector3, axis: Vector3, degrees: Vector3, label: String, planted := false) -> void:
	var target := axis.rotated(Vector3.RIGHT, deg_to_rad(degrees.x))
	target = target.rotated(Vector3.UP, deg_to_rad(degrees.y)).rotated(Vector3.BACK, deg_to_rad(degrees.z))
	var error := rad_to_deg(actual.angle_to(target))
	if axis != Vector3.BACK:
		var xy := Vector2(actual.x, actual.y)
		error = maxf(error, absf(rad_to_deg(xy.angle_to(Vector2(target.x, target.y)))))
	max_bearing = maxf(max_bearing, error)
	_check(error <= (tolerance.joint_angle_deg if planted else .01), label, error)


func _pose(rig: Node3D, tick: float, anchor := 0.0) -> void:
	var i := 0
	while i + 1 < keys.size() and keys[i + 1].frame_60hz <= tick:
		i += 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[mini(i + 1, keys.size() - 1)]
	var t := 0.0
	# Step the flash and both editorial cuts. Never tween between excerpts.
	if int(b.frame_60hz) not in [65, 101, 302, 348] and b.frame_60hz > a.frame_60hz:
		t = inverse_lerp(a.frame_60hz, b.frame_60hz, tick)
	var label := "tick %.1f " % tick
	var pelvis := rig.get_node("Pelvis") as Node3D
	var torso := pelvis.get_node("Torso") as Node3D
	var head := torso.get_node("Head") as Node3D
	var expected := _vector(a.root_pos_m).lerp(_vector(b.root_pos_m), t)
	var actual := pelvis.position - Vector3.RIGHT * anchor
	if tick < 302:
		actual += rig.position # Include registration to the case floor.
		var turn := rad_to_deg(rig.global_rotation.y)
		var error := absf(turn - rad_to_deg(lerpf(_yaw(a), _yaw(b), t)))
		if tick <= 101:
			# The slot list and the first frame of the parts page face the front.
			_check(error < .001, label + "front", turn)
		else:
			max_turn = maxf(max_turn, error)
			turn_squares += error * error
			turn_samples += 1
			_check(error <= TURN_FIT, label + "turn", turn)
	else:
		# The fixed height correction for each shot must preserve even the
		# small 71 mm rise of the belt and the horizontal sway.
		var shot := "entry" if tick < 348 else "guard"
		if not registration.has(shot):
			registration[shot] = actual.y - expected.y
		var corrected: Vector3 = actual - Vector3.UP * registration[shot]
		_check(corrected.distance_to(expected) < .0001, label + "belt motion", corrected)
	var offset := actual.distance_to(expected)
	max_position = maxf(max_position, offset)
	_check(offset < tolerance.root_pos_m, label + "belt", offset)
	var local := rig.global_basis.inverse()
	var angles := {}
	for name in a.joints_deg:
		angles[name] = _vector(a.joints_deg[name]).lerp(_vector(b.joints_deg[name]), t)
	_direction(local * head.global_basis.y, Vector3.UP, angles.head, label + "head")
	_direction(local * torso.global_basis.y, Vector3.UP, angles.spine, label + "spine")
	for side in ["L", "R"]:
		var arm := torso.get_node("UpperArm" + side) as Node3D
		var forearm := arm.get_node("LowerArm" + side) as Node3D
		var hand := forearm.get_node("Hand" + side) as Node3D
		var thigh := pelvis.get_node("Thigh" + side) as Node3D
		var shin := thigh.get_node("Shin" + side) as Node3D
		var foot := shin.get_node("Foot" + side) as Node3D
		for link in [[arm, forearm, "shoulder_"], [forearm, hand, "elbow_"],
				[thigh, shin, "hip_"], [shin, foot, "knee_"]]:
			var key: String = link[2] + side
			var ray: Vector3 = link[1].global_position - link[0].global_position
			var planted: bool = tick >= 302 and (link[0] == thigh or link[0] == shin) \
					and a.foot_plants["left" if side == "L" else "right"]
			_direction(local * ray, Vector3.DOWN, angles[key], label + key, planted)
		# Editor wrists continue along the angled donor socket. Master Bao uses
		# a separate wrist rotation referenced to the canonical down axis.
		var wrist := hand.global_basis * (hand.position.normalized() if tick < 302 else Vector3.DOWN)
		_direction(local * wrist, Vector3.DOWN, angles["wrist_" + side], label + "wrist " + side)
		_direction(local * foot.global_basis.z, Vector3.BACK, angles["ankle_" + side], label + "toe " + side)
		_check(foot.global_basis.is_conformal() and is_equal_approx(foot.global_basis.determinant(), 1.0),
				label + "rigid " + side)


# The raw right-stick value that gives this share of a full deflection.
func _stick_for(editor: Editor, pads: Node, level: float) -> float:
	var low := 0.0
	var high := 1.0
	for i in 24:
		var mid := (low + high) * .5
		pads.simulate_motion(PAD, JOY_AXIS_RIGHT_X, mid)
		if editor.turn_input() < level:
			low = mid
		else:
			high = mid
	pads.simulate_motion(PAD, JOY_AXIS_RIGHT_X, 0.0)
	return high


func _hold(pads: Node, value: float, ticks: int) -> void:
	pads.simulate_motion(PAD, JOY_AXIS_RIGHT_X, value)
	for i in ticks * step:
		await process_frame


func _editor() -> void:
	var pads := root.get_node("Pads")
	pads.simulate_connect(PAD, "Xbox")
	var seat: int = pads.join(PAD) # The page reads the right stick of a seated pad.
	_check(seat >= 0, "pad takes a seat")
	var editor := EDITOR.instantiate()
	editor.start_in_slots = true
	editor.save_path = OS.get_temp_dir().path_join("pose_%d.cfg" % OS.get_process_id())
	root.add_child(editor)
	var partial := _stick_for(editor, pads, 52.0 / rad_to_deg(Editor.TURN_LIMIT))
	var left := editor.fighter.get_node("Pelvis/ThighL/ShinL/FootL") as Node3D
	var right := editor.fighter.get_node("Pelvis/ThighR/ShinR/FootR") as Node3D
	var floor_y := left.global_position.y
	for frame in 301 * step + 1:
		var tick := float(frame) / step
		if tick == 64:
			editor.accept()
		# The inferred stick of the capture: right, hard left, released.
		if tick in [108.0, 180.0, 231.0]:
			pads.simulate_motion(PAD, JOY_AXIS_RIGHT_X, {108.0: partial, 180.0: -1.0, 231.0: 0.0}[tick])
		_pose(editor.fighter, tick)
		if tick < 101:
			_check(absf(left.global_position.y - floor_y) < .001, "support foot")
			_check((right.global_position.y > floor_y + .2) == (tick >= 65), "step at 65", tick)
		await process_frame
	_check(turn_samples == 200 * step and sqrt(turn_squares / turn_samples) <= TURN_RMS,
		"turn fit RMS", sqrt(turn_squares / maxi(1, turn_samples)))
	editor.equip(5)
	_pose(editor.fighter, 301)

	# A full deflection approaches the limit with one time constant at any
	# frame rate, and the figure holds the view while the stick is held.
	await _hold(pads, 0.0, 90)
	_check(editor.preview_turn() == 0.0, "rest at the front", editor.preview_turn())
	var before: Basis = editor.fighter.global_basis
	await _hold(pads, 1.0, 30)
	var eased := Editor.TURN_LIMIT * (1.0 - exp(-.5 / Editor.TURN_TIME))
	_check(absf(editor.preview_turn() - eased) < .0002, "eased approach after 30 ticks", rad_to_deg(editor.preview_turn()))
	await _hold(pads, 1.0, 150)
	_check(is_equal_approx(editor.preview_turn(), Editor.TURN_LIMIT), "held view at the limit", rad_to_deg(editor.preview_turn()))
	# A new part must not reset the view: the new figure has the turned basis
	# of the figure that it replaces.
	editor.equip(0)
	await process_frame
	_check(is_equal_approx(editor.fighter.global_rotation.y, Editor.TURN_LIMIT), "equip keeps turn",
		rad_to_deg(editor.fighter.global_rotation.y))
	_check(editor.fighter.global_basis.is_equal_approx(Basis(Vector3.UP, Editor.TURN_LIMIT) * before), "equip keeps turn")
	await _hold(pads, -1.0, 180)
	_check(is_equal_approx(editor.preview_turn(), -Editor.TURN_LIMIT), "other side", rad_to_deg(editor.preview_turn()))
	await _hold(pads, 0.0, 180)
	_check(editor.fighter.global_rotation.y == 0.0, "release returns to the front", editor.fighter.global_rotation.y)

	# The page has no turn of its own: cOZJkHw1MEw 520 to 563 s and
	# rACwTMDssIE 263 to 343 s face the front between the two held turns.
	editor.show_slots()
	editor.accept()
	editor.accept()
	_check(editor.page == Editor.Page.PARTS, "parts page")
	for i in 200 * step:
		await process_frame
		if editor.fighter.global_rotation.y != 0.0:
			_check(false, "no turn without input", editor.fighter.global_rotation.y)
			break
	editor.free()
	pads.leave(seat)
	pads.simulate_disconnect(PAD)


func _tutorial() -> void:
	await physics_frame
	var lesson := LESSON.instantiate()
	root.add_child(lesson)
	var bao = lesson.bao
	var rig := bao.get_node("MasterBao") as Node3D
	var frozen: Transform3D = bao.pelvis.transform
	var plants := {}
	for frame in (396 - 302 + 48) * step + 1:
		var tick := 302.0 + float(frame) / step
		if tick > 396:
			tick -= 48
		_pose(rig, tick, frozen.origin.x)
		_check(bao.pelvis.transform.is_equal_approx(frozen), "card leaves Jolt frozen")
		for side in ["L", "R"]:
			var foot := rig.get_node("Pelvis/Thigh%s/Shin%s/Foot%s" % [side, side, side]) as Node3D
			var key: String = side + ("entry" if tick < 348 else "loop")
			if side == "R" and tick < 304:
				_check(foot.position.is_finite() and rig.to_local(foot.global_position).y > .21, "lifted foot")
				continue
			if not plants.has(key):
				plants[key] = foot.global_position
			_check(foot.global_position.distance_to(plants[key]) < .001, "plant " + key, tick)
		await physics_frame
	lesson._resume()
	for i in 10:
		await physics_frame
	var live := {}
	for node: Node3D in rig.find_children("*", "Node3D", true, false):
		if not node is MeshInstance3D:
			live[node] = node.transform
	lesson._show_card(4)
	_pose(rig, 348, bao.pelvis.position.x)
	lesson._resume()
	for node in live:
		_check(node.transform.is_equal_approx(live[node]), "resume " + node.name)
	lesson.free()
