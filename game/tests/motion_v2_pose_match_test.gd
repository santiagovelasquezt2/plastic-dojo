extends SceneTree
## Source-space comparisons cover every key, including the run cut and
## hidden channels. A second pass samples physical bodies after Jolt steps.
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Shadow := preload("res://scenes/characters/contact_shadow.gd")
const MOVES := {
	"idle_stance": "", "walk_cycle": "walk", "run_cycle": "run", "jump_arc": "jump",
	"punch_light": "punch", "punch_heavy": "heavy_punch",
	"kick_light": "kick", "kick_heavy": "heavy_kick",
}
const REACTIONS := [Motion.HIT, Motion.FLOP, Motion.SUPINE, Motion.PRONE,
	Motion.COMBO, Motion.BLOCK, Motion.GRAB, Motion.THROW, Motion.STAFF]
const SPECIAL := [Motion.AERIAL, Motion.SWING, Motion.LIGHTNING, Motion.MEDITATE,
	Motion.WHIP, Motion.PROP_THROW, Motion.CARRY, Motion.TAUNT]
var snaps := 0
var duel: Array[Fighter] = []
var knees := 0
var stops := 0
var samples := 0
var keys := 0
var hz: int
var step: int
var checks := 0
var failures := 0
var studies := {}
var live_clips := {}
var live_knees := 0
var live_stops := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 50:
			printerr("[MOTION] FAIL ", label, " got ", actual)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[MOTION] FAIL requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	for id in MOVES.keys() + REACTIONS + SPECIAL:
		var path := ProjectSettings.globalize_path("res://").path_join("../research/motion/%s/keyposes.json" % id)
		studies[id] = JSON.parse_string(FileAccess.get_file_as_string(path))
		_source(id, studies[id])
		_anatomy(id)
	_check(studies.size() == 25 and Motion.CLIP_SPEC.size() == 25, "fighter clip coverage")
	_check(knees == 0, "flamingo knees", knees)
	_check(stops == 0, "joint stops", stops)
	print("[MOTION] clips=", studies.size(), " keys=", keys, " poses=", samples, " knees=", knees, " stops=", stops, " snaps=", snaps)
	_check(snaps == 0, "single-tick snaps", snaps)
	_seams()
	var sampled := checks
	await physics_frame
	physics_frame.connect(_observe)
	await _live()
	physics_frame.disconnect(_observe)
	print("[MOTION] live clips=", live_clips.size(), " knees=", live_knees, " stops=", live_stops)
	_check(live_knees == 0 and live_stops == 0, "live Jolt hinge limits")
	for id in studies:
		_check(live_clips.get(id, 0) >= 3 * step, id + " live coverage")
	print("[MOTION] %s %d Hz total=%d source=%d live=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, checks, sampled, checks - sampled, failures])
	quit(int(failures > 0))


func _anatomy(id: StringName) -> void:
	var study: Dictionary = studies[id]
	keys += study.keyframes.size()
	var limits := [0, 38, 45, 172, 144, 124, 136, 172, 144, 124, 136]
	var parents := [-1, 0, 1, 1, 3, 0, 5, 1, 7, 0, 9]
	var prev: Array[float] = []
	var prior_take: Array = []
	for i in int(study.total_frames_60hz) * step:
		var pose := Motion.sample(id, float(i) / step)
		var angles := pose.targets()
		var frontal := (id == Motion.MEDITATE and pose.tick >= 12 and pose.tick <= 192) \
			or (id == Motion.TAUNT and pose.tick < 140) or (id == Motion.LIGHTNING and pose.tick >= 73)
		_check(pose.is_frontal_pose() == frontal, id + " frontal window", pose.tick)
		if frontal:
			_frontal_targets(pose, angles)
		if prior_take == pose.take:
			for j in angles.size():
				var change := absf(wrapf(angles[j] - prev[j], -180, 180))
				# World bearings wrap. A stopped hinge has to unwind through
				# zero, so compare its local commands without modulo too.
				if j > 0:
					var parent: int = parents[j]
					var bend := angles[j] - angles[parent]
					var last := prev[j] - prev[parent]
					snaps += int(absf(bend - last) > 55)
					if id == Motion.PRONE and pose.tick <= 15 and j in [3, 4, 7, 8]:
						_check(change < 45 and absf(bend - last) < 45, "prone arm continuity", [pose.tick, j, last, bend])
					_check(absf(bend - last) <= 55, "%s local %d" % [id, j], [pose.tick, last, bend])
				snaps += int(change > 55)
				_check(change <= 55, "%s target %d" % [id, j], [pose.tick, change])
		prev = angles
		prior_take = pose.take
		samples += 1
		for j in range(1, 11):
			var angle := wrapf(angles[j] - angles[parents[j]], -180, 180)
			var safe: bool = is_finite(angle) and absf(angle) <= limits[j]
			stops += int(not safe)
			_check(safe, "%s hinge %d" % [id, j], [i, angle])
			if j in [6, 10]:
				if frontal and j == 6:
					angle = -angle
				_check(angle <= 0.001, "%s reflected flexion %d" % [id, j], [pose.tick, angle])
				knees += int(angle > 8)
				_check(angle <= 8, "%s knee %d" % [id, j], [i, angle])
	for take in Motion.CLIP_SPEC[id].takes:
		var end := Motion.sample(id, take[1])
		_check(Motion.sample(id, take[1] + 0.5).velocity == end.velocity, id + " take boundary")


func _frontal_targets(pose: Motion.Pose, angles: Array[float]) -> void:
	var rear := angles[6] - angles[5]
	var lead := angles[10] - angles[9]
	var clamped := Motion.Pose._clamp_anatomical(angles.duplicate(), true)
	_check(is_equal_approx(clamped[6], angles[6]), "frontal clamp", pose.tick)
	if pose.clip == Motion.MEDITATE and pose.tick >= 24 and pose.tick <= 186:
		_check(rear > 85 and lead < -85 and absf(rear + lead) < 8, "lotus inward", [pose.tick, rear, lead])
		_check(angles[5] < -45 and angles[9] > 45 and angles[6] > 35 and angles[10] < -35,
			"lotus crossed", [pose.tick, angles])
	elif pose.clip == Motion.TAUNT:
		if pose.tick < 57:
			_check(angles[5] < -40 and rear > 70 and lead < 0, "taunt base", pose.tick)
		elif pose.tick == 75 or pose.tick == 117:
			_check(pose.root.y < -0.38 and angles[5] < 0 and rear > 60 and lead < -90, "victory dip", pose.tick)
		elif pose.tick >= 95 and pose.tick <= 103:
			_check(angles[3] - angles[1] > 160, "victory overhead sweep", pose.tick)
	elif pose.clip == Motion.LIGHTNING and pose.tick >= 85 and pose.tick <= 108:
		_check(angles[5] < -25 and angles[9] > 25 and rear > 8 and lead < -5, "slam stance", pose.tick)


func _point(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _source(id: String, study: Dictionary) -> void:
	var tol: Dictionary = study.tolerances
	var first: Dictionary = study.keyframes[0]
	var previous: Dictionary = {}
	var start := 0
	for key in study.keyframes:
		# A camera cut can skip hundreds of frames in the same video.
		if key.source_video != first.source_video or (previous and absf(
				(key.pts_sec - previous.pts_sec) * 60 - (key.frame_60hz - previous.frame_60hz)) > 1):
			first = key
			start = int(key.frame_60hz)
		# Quantize PTS once on the capture clock before upsampling.
		# _between checks the intervening half ticks at 120 Hz.
		var index := (roundi((key.pts_sec - first.pts_sec) * 60) + start) * step
		var p := Motion.sample(id, float(index) / step)
		var tag := "%s F%d " % [id, key.frame_60hz]
		_check(absf(p.tick - key.frame_60hz) <= tol.timing_frames_60hz, tag + "PTS", p.tick)
		_check(p.phase == StringName(key.phase), tag + "phase", p.phase)
		_check(p.root.distance_to(_point(key.root_pos_m)) <= tol.root_pos_m, tag + "belt", p.root)
		_check(p.velocity.is_equal_approx(_point(key.root_vel_mps)), tag + "velocity", p.velocity)
		_check(p.left == key.foot_plants.left and p.right == key.foot_plants.right, tag + "plants")
		_check(is_equal_approx(p.overshoot, key.overshoot_deg), tag + "overshoot")
		for joint in key.joints_deg:
			var diff := p.joints[joint] - _point(key.joints_deg[joint])
			var error := 0.0
			for axis in 3:
				error = maxf(error, absf(wrapf(diff[axis], -180, 180)))
			_check(error <= tol.joint_angle_deg, tag + joint, error)
		if previous and key.frame_60hz != start:
			_between(id, previous, key)
		previous = key
	for phase in study.phases:
		for tick in [phase.start_frame, phase.end_frame]:
			_check(Motion.sample(id, tick).phase == StringName(phase.name), id + " boundary", tick)


func _between(id: String, a: Dictionary, b: Dictionary) -> void:
	var span := int(b.frame_60hz - a.frame_60hz) * step
	for i in range(1, span):
		var t := float(i) / span
		var p := Motion.sample(id, a.frame_60hz + float(i) / step)
		var plants: Dictionary = b.foot_plants if id == "punch_heavy" and 2 * i >= span else a.foot_plants
		_check(p.left == plants.left and p.right == plants.right, id + " plant interval", p.tick)
		var expected := _point(a.root_pos_m).lerp(_point(b.root_pos_m), t)
		_check(p.root.distance_to(expected) < 0.001, id + " interpolated root", p.tick)
		var worst := 0.0
		for joint in a.joints_deg:
			var axis := 0 if id == "run_cycle" else 2
			var start := deg_to_rad(a.joints_deg[joint][axis])
			var end := deg_to_rad(b.joints_deg[joint][axis])
			var actual := deg_to_rad(p.joints[joint][axis])
			worst = maxf(worst, absf(angle_difference(actual, lerp_angle(start, end, t))))
		_check(worst < 0.001, id + " angular interpolation", p.tick)


func _seams() -> void:
	for key in [[104, -18.4], [105, -49.85], [106, -81.3]]:
		var spine := Motion.sample(Motion.AERIAL, key[0]).targets()[1]
		_check(absf(spine - key[1]) < 0.1, "two-tick dive", [key[0], spine])
	for tick in [0, 2, 3, 11, 15]:
		var prone := Motion.sample(Motion.PRONE, tick)
		var arms := prone.targets()
		_check(absf(arms[7] + prone.bearing("shoulder_L")) < 1, "mirrored lead arm", tick)
		_check(absf(arms[8] + prone.bearing("elbow_L")) < 6, "mirrored lead forearm", tick)
		if tick <= 3:
			_check(absf(wrapf(arms[3] + prone.bearing("shoulder_R"), -180, 180)) < 1,
				"mirrored rear arm", tick)
	var waist := Motion.sample(Motion.IDLE, 26)
	var right := Motion.sample(Motion.IDLE, 27)
	var left := Motion.sample(Motion.IDLE, 29)
	_check(waist.root.y > right.root.y and right.root.y > left.root.y, "waist crest")
	_check(right.bearing("wrist_R") > maxf(waist.bearing("wrist_R"), left.bearing("wrist_R")), "right fist trails waist")
	var rear := left.targets()
	_check(rear[4] - rear[3] > right.targets()[4] - right.targets()[3] and rear[4] - rear[3] < 140, "rear guard breath")
	_check(Motion.sample(Motion.JUMP, 74).targets()[1] < -35, "forward landing compression")
	_check(absf(Motion.sample(Motion.PRONE, 0).targets()[1] + 87) < 2, "face-down entry")
	_check(Motion.loop_tick("idle_stance", 49) == 0, "idle seam")
	_check(Motion.loop_tick("walk_cycle", 24) == 1, "walk excludes stop")
	_check(Motion.loop_tick("run_cycle", 20) == 35, "run split")
	var cut := Motion.sample("run_cycle", 34.5)
	_check(cut.velocity == Motion.sample("run_cycle", 34).velocity, "no cross-take blend")
	_check(cut.velocity != Motion.sample("run_cycle", 35).velocity, "new take velocity")
	_check(Motion.sample("kick_light", 9).stiffness > Motion.sample("kick_light", 15).stiffness, "leg release")
	_check(Motion.sample("jump_arc", 77).damping < Motion.sample("jump_arc", 35).damping, "landing recoil")


func _live() -> void:
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 1, 50)
	collider.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(collider)
	root.add_child(floor_body)
	for id in MOVES:
		var f := Fighter.new()
		root.add_child(f)
		for i in 49 * step:
			await physics_frame
		var origin := f.pelvis.global_position
		var start := 0
		var end := int(studies[id].total_frames_60hz)
		if id in ["punch_light", "punch_heavy", "kick_light"]:
			var win: Vector3i = Fighter.WINDOWS[MOVES[id]]
			end = win.x + win.y + win.z
		var walk_phase := 0.0
		match id:
			"walk_cycle":
				f.set_move(1)
				start = 1
				end = 39
			"run_cycle":
				f.set_move(1, true)
				start = 35
				end = 55
			"kick_heavy":
				f.press(&"heavy_kick", Vector2(0, 1))
			"idle_stance":
				pass
			_:
				f.press(MOVES[id])
		var lift := -1.0
		var land := -1.0
		for i in (end - start) * step:
			var cadence := clampf(absf(f._velocity().x) / 4.2, 0.45, 1.25)
			await physics_frame
			if id == "walk_cycle":
				var expected := Motion.walk(walk_phase)
				_check(absf(expected.tick - f._motion.tick) < 0.1 and expected.mirror_legs == f._motion.mirror_legs, "walk cadence", f._motion.tick)
				_check(f._plants.has(10) == expected.lead_planted() and f._plants.has(6) == expected.rear_planted(), "walk support")
				_check(absf(f.pelvis.position.y - expected.root.y) <= 0.15, "walk belt")
				walk_phase += cadence / step
				continue
			var tick := start + float(i) / step
			if not f.grounded and lift < 0:
				lift = tick
			if f.grounded and lift >= 0 and land < 0:
				land = tick
			if i % step == 0 and id == "kick_heavy" and tick >= 33:
				_check(f._motion.tick == 33 if not f.grounded else f._motion.clip != &"kick_heavy" or f._motion.tick >= 35, "hold until landing", f._motion.tick)
			elif id == "jump_arc" and tick >= end - 1 and f._motion.clip == Motion.IDLE:
				_check(f.grounded and f._jump_clock < 0 and f._motion.tick < 2, "grounded return to idle")
			elif i == (end - start) * step - 1 and id in ["punch_light", "punch_heavy", "kick_light"]:
				_check(f._strike == &"" and f.action == &"", id + " no stale strike")
			elif i % step == 0:
				_landmark(f, id, int(tick), origin)
		if id == "jump_arc":
			var tol: float = studies[id].tolerances.timing_frames_60hz
			_check(absf(lift - 7) <= tol, "standing release", lift)
			_check(absf(land - 69) <= tol, "first contact", land)
		if id == "walk_cycle":
			f.set_move(0)
			for i in 14 * step:
				await physics_frame
				if i % step == 0:
					_check(f._motion.tick == 15 + i / step, "walk brake", f._motion.tick)
			await physics_frame
			_check(f._motion.clip == &"idle_stance", "exit double support")
		if id == "run_cycle":
			await _reverse(f)
		f.free()
	await _interactions()
	await _impact_lag()
	await _special_actions()
	floor_body.free()
	await _deck_getup()
	await _match_input()
	await _glade_frontal()


func _glade_frontal() -> void:
	# Check both fighters from opening guard through the return to combat.
	# The action clock advances before sampling on the last update.
	for row in [[&"taunt", 56, 64], [&"victory", 80, 92], [&"meditate", 180, 220], [&"slam", 80, 96]]:
		var arena := preload("res://scenes/matches/glade_match.tscn").instantiate()
		root.add_child(arena)
		await _wait(30)
		var move: StringName = row[0]
		var previous: Dictionary[Node3D, Quaternion] = {}
		for f: Fighter in arena.fighters:
			f.chi = 3
			f.health = 40
			f.press(move, Vector2.ZERO, move == &"meditate")
		for i in range(row[2] * step):
			await physics_frame
			for f: Fighter in arena.fighters:
				var hips := f.get_node("Fighter%s/Pelvis" % f.name) as Node3D
				for side in ["L", "R"]:
					var shin := hips.get_node("Thigh%s/Shin%s" % [side, side]) as Node3D
					for part: Node3D in [shin, shin.get_parent()]:
						var rotation := part.global_basis.get_rotation_quaternion()
						if previous.has(part):
							var change := rad_to_deg(previous[part].angle_to(rotation))
							_check(change <= 55, move + " visual snap", [i, part.name, change])
						previous[part] = rotation
				if i <= row[1] * step:
					_check_frontal_rig(f, hips, move, float(i) / step)
				elif i == row[2] * step - 1:
					var torso := hips.get_node("Torso") as Node3D
					_check(torso.global_basis.z.x * f.facing > 0.35, move + " combat yaw restored")
		arena.free()


func _check_frontal_rig(f: Fighter, hips: Node3D, move: StringName, tick: float) -> void:
	var pose := f._motion
	var ending := move == &"taunt" and tick + 1.0 / step >= 57
	var frontal := not ending and (move != &"meditate" or tick >= 12)
	_check(pose.is_frontal_pose() == frontal, move + " playback", [tick, pose.tick])
	var settled := frontal and tick >= (18 if move == &"meditate" else 6)
	if settled:
		for part: Node3D in [hips, hips.get_node("Torso"), hips.get_node("Torso/Head")]:
			_check(part.global_basis.z.dot(Vector3.BACK) > 0.999, move + " faces +Z", [tick, part.name])
	for side in ["L", "R"]:
		var shin := hips.get_node("Thigh%s/Shin%s" % [side, side]) as Node3D
		if move == &"taunt":
			var foot := shin.get_node("Foot" + side) as Node3D
			var height := foot.to_global(Shadow.SOLE).y - f._ground_y
			_check(absf(height) < 0.12, "taunt sole", [f.name, side, tick, height])
		if settled:
			var fold := rad_to_deg(shin.rotation.z) * (1 if side == "R" else -1)
			_check(fold >= -0.001 and fold <= 135.001, move + " visual knee", [tick, side, fold])
			if move == &"meditate" and tick >= 24:
				_check(fold > 85, "visible lotus", [tick, side, fold])


func _match_input() -> void:
	var arena := preload("res://scenes/matches/glade_match.tscn").instantiate()
	root.add_child(arena)
	await _wait(12)
	var f: Fighter = arena.fighters[0]
	var press := InputEventKey.new()
	press.pressed = true
	press.physical_keycode = KEY_F
	press.shift_pressed = true
	arena._unhandled_input(press)
	await physics_frame
	_check(f.action == &"punch", "sprint modifier keeps jab light")
	await _wait(28)
	var staff: WeaponProp = preload("res://scenes/props/staff.tscn").instantiate()
	arena.add_child(staff)
	_check(staff.pickup(f), "P1 staff grip")
	arena._unhandled_input(press)
	await _wait(4)
	_check(f._staff_turn and f._motion.clip == Motion.STAFF, "keyboard full turn")
	press.physical_keycode = KEY_C
	arena._unhandled_input(press)
	await _wait(10)
	_check(not f.held_prop and staff.linear_velocity.x * f.facing > 5, "keyboard staff throw")
	arena.free()


func _deck_getup() -> void:
	var stage := preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * Fighter.H
	root.add_child(stage)
	var fighter := Fighter.new()
	fighter.position = stage.to_global(Vector3(-1.465, 2.02, 0))
	root.add_child(fighter)
	var cues := []
	fighter.combat_cue.connect(func(kind, _point): cues.append(kind))
	fighter.knocked_down = true
	fighter._down_time = 0.4
	for part in fighter.bodies.values():
		part.linear_velocity = Vector3.DOWN * 12
	var rolled := false
	for i in 110 * step:
		await physics_frame
		if fighter._motion.clip in [Motion.SUPINE, Motion.PRONE]:
			rolled = true
			_check(fighter.pelvis.linear_velocity.y <= 2.6, "deck rise speed", fighter.pelvis.linear_velocity.y)
	_check(rolled and cues.count(&"recovery_ring") == 1 and fighter._on_deck and fighter.grounded,
		"LowerDeck recovery", [rolled, cues, fighter.pelvis.global_position])
	fighter.free()
	stage.free()


func _reverse(f: Fighter) -> void:
	# The turn and sprint are independent takes. Check the cut, then
	# compare one full leftward stride at take B's measured mean speed.
	var study: Dictionary = studies.run_cycle
	var tol: Dictionary = study.tolerances
	f.set_move(-5.93 / Fighter.RUN, true)
	for i in 35 * step:
		await physics_frame
		if i % step == 0:
			_check(f._motion.tick == i / step, "reversal", f._motion.tick)
	for i in 20 * step:
		await physics_frame
	var x := f.pelvis.global_position.x
	var first := 0.0
	for i in 20 * step + 1:
		if i > 0:
			await physics_frame
		if i % step:
			continue
		var tick := 35 + i / step
		for key in study.keyframes:
			if key.frame_60hz != tick:
				continue
			if tick == 35:
				first = key.root_pos_m[0]
			var distance := f.pelvis.global_position.x - x
			_check(absf(distance - (key.root_pos_m[0] - first)) <= tol.root_pos_m,
				"left stride F%d" % tick, distance)


func _landmark(f: Fighter, id: String, tick: int, origin: Vector3) -> void:
	var tag := "%s F%d " % [id, tick]
	var p := f._motion
	_check(p.clip == StringName(id) and absf(p.tick - tick) <= studies[id].tolerances.timing_frames_60hz,
		tag + "driver", [p.clip, p.tick])
	var key: Dictionary = {}
	for row in studies[id].keyframes:
		if row.frame_60hz == tick:
			key = row
			break
	if key.is_empty():
		return
	var tol: Dictionary = studies[id].tolerances
	var belt := f.pelvis.global_position
	var pos := _point(key.root_pos_m)
	var j: Dictionary = key.joints_deg
	var torso := f.bodies.Torso.rotation_degrees.z
	var shin := f.bodies.ShinL.rotation_degrees.z
	var thigh := f.bodies.ThighL.rotation_degrees.z
	var arm := f.bodies.UpperArmL.rotation_degrees.z
	var forearm := f.bodies.LowerArmL.rotation_degrees.z
	var front := f.bodies.ShinL.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
	var rear := f.bodies.ShinR.to_global(Vector3.DOWN * 53.5 * Fighter.PX)
	var left_leads := id in ["jump_arc", "punch_light", "punch_heavy", "kick_light"]
	var plants: Dictionary = key.foot_plants
	if id == "jump_arc" and tick >= 65:
		# Landing advances on the actual floor probe, within the timing tolerance.
		plants = {"left": p.left, "right": p.right}
	var lead: bool = plants.left if left_leads else plants.right
	var trail: bool = plants.right if left_leads else plants.left
	_check(f._plants.has(10) == (f.grounded and lead), tag + "front anchor")
	_check(f._plants.has(6) == (f.grounded and (trail or id == "punch_heavy" and tick <= 11 or id == "kick_heavy")), tag + "rear anchor")
	match id:
		"idle_stance":
			_check(belt.distance_to(Vector3(-pos.x, pos.y, 0)) <= tol.root_pos_m, tag + "idle belt", belt)
			_check(maxf(absf(front.y), absf(rear.y)) <= tol.root_pos_m, tag + "sole clearance")
			_angle(torso, -j.spine[2], tol, tag + "spine")
		"walk_cycle", "run_cycle":
			var sprint := id == "run_cycle"
			var flat_y := pos.y + (tick - 35) * 0.0096 if sprint else pos.y
			_check(absf(belt.y - flat_y) <= tol.root_pos_m, tag + "flat belt", belt.y)
			_angle(torso, j.spine[0] if sprint else -j.spine[2], tol, tag + "spine")
			if tick in [5, 9, 15, 37, 41, 47, 49]:
				var support := front if key.foot_plants.right else rear
				_check(absf(support.y) <= tol.root_pos_m, tag + "support", support.y)
		"jump_arc":
			if tick >= 18 and tick <= 65:
				_check(not f.grounded and minf(front.y, rear.y) > 0, tag + "airborne")
				_check(absf(belt.y - pos.y) <= tol.root_pos_m, tag + "flight height", belt.y)
				_angle(thigh, -j.hip_L[2] if tick >= 59 else j.hip_L[2], tol, tag + "tuck")
			if tick in [72, 74, 77, 80]:
				_check(f.grounded and absf(belt.y - pos.y) <= tol.root_pos_m, tag + "compression", belt.y)
		"punch_light", "punch_heavy":
			if tick == 11 or (id == "punch_light" and tick in [13, 14]):
				_angle(arm, -j.spine[2] - j.shoulder_L[2], tol, tag + "upper")
				_angle(forearm - arm, -j.elbow_L[2], tol, tag + "extension")
				_check(absf(belt.x - origin.x + pos.x) <= tol.root_pos_m, tag + "lunge", belt.x - origin.x)
		"kick_light":
			if tick in [9, 10, 11]:
				_angle(shin, -j.knee_L[2], tol, tag + "absolute shin")
				_check(absf(rear.y) <= tol.root_pos_m, tag + "pivot", rear.y)
				_check(absf(belt.x - origin.x + pos.x) <= tol.root_pos_m, tag + "shift", belt.x - origin.x)
		"kick_heavy":
			if tick in [12, 16, 21, 22, 23, 25, 26, 27, 28]:
				_check(not f.grounded and (belt - origin).distance_to(pos) <= tol.root_pos_m, tag + "arc", belt - origin)
			if tick == 28:
				_angle(shin - thigh, j.knee_R[2], tol, tag + "boot extension")


func _angle(actual: float, expected: float, tol: Dictionary, tag: String) -> void:
	_check(absf(wrapf(actual - expected, -180, 180)) <= tol.joint_angle_deg, tag, [actual, expected])


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _fighter(x: float, side: int) -> Fighter:
	var f := Fighter.new()
	f.position.x = x
	f.facing = side
	root.add_child(f)
	return f


func _interactions() -> void:
	var a := _fighter(0, 1)
	var b := _fighter(4, -1)
	await _wait(30)
	a.set_move(1, true)
	b.set_move(-1, true)
	duel = [a, b]
	await _wait(40)
	duel.clear()
	a.free()
	b.free()

	a = _fighter(0, 1)
	b = _fighter(0.86, -1)
	await _wait(30)
	duel = [a, b]
	a.press(&"punch")
	await _wait(12)
	_check(b.health == 94 and b._hit_state == Fighter.HitTier.LIGHT and not b.knocked_down, "standing flinch")
	await _wait(7)
	a.press(&"punch")
	await _wait(8)
	_check(a._motion.clip == Motion.COMBO and a._limb() == a.bodies.LowerArmR, "cross")
	_check(b._hit_state == Fighter.HitTier.HEAVY_STAGGER and b.health == 88, "stagger", b.health)
	await _wait(12)
	a.press(&"punch")
	await _wait(12)
	_check(a._motion.clip == Motion.COMBO and a._limb() == a.bodies.LowerArmL, "uppercut")
	_check(b.health == 76 and b._hit_state == Fighter.HitTier.LAUNCH and not b.grounded, "finisher", b.health)
	duel.clear()
	var cues: Array[StringName] = []
	b.combat_cue.connect(func(kind, _at): cues.append(kind))
	await _wait(32)
	_check(b.knocked_down and b._hit_clock > 102, "continuous launch tumble", b._hit_clock)
	await _wait(68)
	_check(cues.count(&"recovery_ring") == 1 and not b.knocked_down, "launch toe catch", cues)
	a.free()
	b.free()

	a = _fighter(0, 1)
	b = _fighter(1, -1)
	await _wait(30)
	cues.clear()
	b.combat_cue.connect(func(kind, _at): cues.append(kind))
	b.press(&"guard")
	await _wait(4)
	_check(not b.receive_hit(a, 6, Vector3.RIGHT) and a.in_hitstun() and &"parry" in cues, "parry")
	b.set_aim(Vector2(0, 1))
	await _wait(24)
	_check(b._motion.clip == Motion.BLOCK and b._direction == Vector3.UP and b._plants.size() == 2, "high guard")
	_check(not b._blocking(Vector3.LEFT) and b._blocking(Vector3.UP), "directional coverage")
	b.set_aim(Vector2.LEFT)
	_check(not b.receive_hit(a, 10, Vector3.RIGHT) and b._guard_hp == 20 and &"block" in cues, "guard recoil")
	_check(b.receive_hit(a, 20, Vector3.RIGHT) and b._hit_state == Fighter.HitTier.HEAVY_STAGGER, "break")
	a.free()
	b.free()

	a = _fighter(0, 1)
	b = _fighter(0.86, -1)
	await _wait(30)
	a.press(&"punch")
	await _wait(10)
	a.press(&"kick")
	await _wait(9)
	_check(a.action == &"kick" and a._limb() == a.bodies.ShinR and a._motion.clip == Motion.COMBO, "buffered kick link")
	a.free()
	b.free()

	a = _fighter(0, 1)
	await _wait(30)
	a.press(&"guard")
	await _wait(4)
	_check(a._motion.tick == 3 or a._motion.tick == 3.5, "guard catch")
	await _wait(24)
	var near_hand := a.hand_position()
	var far_hand := a.bodies.LowerArmR.to_global(Vector3.DOWN * 40 * Fighter.PX)
	_check(absf(near_hand.y - far_hand.y - 0.17) < 0.08 and a._plants.size() == 2, "guard wrists and soles", near_hand.y - far_hand.y)
	a.set_aim(Vector2(-0.08, 1))
	_check(a.facing == 1 and a._blocking(Vector3.UP), "overhead facing hysteresis")
	a.release_action()
	_check(not a._blocking(Vector3.UP), "immediate guard release")
	await _wait(10)
	a.press(&"heavy_kick", Vector2.RIGHT)
	await _wait(6)
	_check(a.grounded and not a._flying and a._motion.clip == &"kick_heavy" and a._plants.has(6)
		and a._tip().x > a.pelvis.position.x + 0.5, "grounded heavy kick", a._tip())
	a.free()

	for escape in [true, false]:
		a = _fighter(0, 1)
		b = _fighter(0.86, -1)
		await _wait(30)
		cues.clear()
		b.combat_cue.connect(func(kind, _at): cues.append(kind))
		a.press(&"grab")
		await _wait(12)
		_check(not a.carrying and a._motion.tick < 12, "pre-latch")
		await _wait(2)
		_check(a.carrying == b and b.held_by == a, "grip")
		await _wait(11)
		_check(a._motion.clip == Motion.GRAB and a.bodies.Torso.rotation_degrees.z * a.facing < -55
			and a.pelvis.position.x < -0.25, "loaded stumble", a.bodies.Torso.rotation_degrees.z)
		await _wait(35)
		_check(a._motion.tick >= 48 and a._plants.size() == 2 and b.pelvis.position.y > 1.1, "overhead hold", b.pelvis.position)
		if escape:
			for i in 4:
				b.press(&"kick")
			await _wait(4)
			_check(not b.held_by and not a.carrying and b._velocity().x > a._velocity().x, "escape")
		else:
			var wall := StaticBody3D.new()
			var collider := CollisionShape3D.new()
			collider.shape = BoxShape3D.new()
			collider.shape.size = Vector3(0.25, 9, 3)
			wall.add_child(collider)
			wall.position.x = a.pelvis.position.x + 2.6
			root.add_child(wall)
			a.press(&"throw")
			await _wait(20)
			_check(b.held_by == a, "wind-up")
			await _wait(3)
			_check(not b.held_by and b.health == 86 and b._velocity().x > 5, "release")
			await _wait(15)
			_check(b._wall_slammed and b.health == 76 and b._velocity().x < 0, "wall rebound", b.health)
			_check(cues.count(&"wall_slam") == 1 and cues.count(&"smoke") == 1 and cues.count(&"hit") == 1 and b._motion.clip == Motion.THROW, "single wall impact", cues)
			wall.free()
		a.free()
		b.free()

	for side in [-1, 1]:
		a = _fighter(0, 1)
		b = _fighter(-5, 1)
		await _wait(30)
		cues.clear()
		a.combat_cue.connect(func(kind, _at): cues.append(kind))
		a.receive_hit(b, 14, Vector3(3 * side, 3, 0), false)
		await _wait(8)
		_check(a.knocked_down and a._motion.clip == Motion.FLOP and a._down_time >= 0.22, "airborne flop")
		var folded := false
		var rise: StringName
		var plant := -1.0
		var prone_entry := 0.0
		for tick in 106 * step:
			await physics_frame
			if a.knocked_down:
				var knee := angle_difference(a.bodies.ThighL.rotation.z, a.bodies.ShinL.rotation.z)
				prone_entry = a.bodies.Torso.rotation.z
				folded = folded or rad_to_deg(knee) * a.facing < -90
			elif a._motion.clip in [Motion.SUPINE, Motion.PRONE]:
				rise = a._motion.clip
				if a._plants and plant < 0:
					plant = a._motion.tick
				if rise == Motion.PRONE and a._motion.tick <= 3:
					_check(absf(angle_difference(prone_entry, a.bodies.Torso.rotation.z)) < PI / 4, "prone continuity")
				_check(a._velocity().y < 3.85, "no getup launch of centre of mass", a._velocity().y)
				_check(a.pelvis.linear_velocity.y <= 2.6, "no getup launch", [rise, a._motion.tick, a.pelvis.linear_velocity.y])
		_check(folded, "passive knee bend")
		_check(rise == (Motion.PRONE if side < 0 else Motion.SUPINE), "down orientation", [side, rise])
		_check(plant == (3 if rise == Motion.SUPINE else 9), "first sole", plant)
		_check(cues.count(&"recovery_ring") == 1 and a.grounded and not a.in_hitstun(), "recovered", cues)
		a.free()
		b.free()

	a = _fighter(0, 1)
	await _wait(30)
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	root.add_child(staff)
	_check(staff.pickup(a), "staff pickup")
	a.swing_prop(Vector2.UP, true)
	var milestones := {0: 0, 13: 91, 23: 156, 37: 261, 49: 431}
	for i in 50 * step:
		await physics_frame
		if i % step or not milestones.has(i / step):
			continue
		var tick := i / step
		var delta := angle_difference(staff.rotation.z, deg_to_rad(milestones[tick]))
		_check(absf(rad_to_deg(delta)) < 15 and staff.position.z > 0.13, "staff shaft F%d" % tick, staff.rotation_degrees)
		if tick > 0:
			var other := a.bodies.LowerArmR.to_global(Vector3.DOWN * 40 * Fighter.PX)
			var span := a.hand_position().distance_to(other)
			_check(span >= 0.55 and span <= 0.85, "staff hand spacing F%d" % tick, span)
		if tick == 23:
			_check(a._motion.clip == Motion.STAFF and a._motion.phase == &"active", "shaft sweep")
	_check(a._motion.phase == &"overshoot", "shaft recoil")
	await _wait(4)
	a.press(&"throw", Vector2(1, -0.08))
	await _wait(8)
	var release := staff.position
	await _wait(10)
	_check(not a.held_prop and staff.position.x - release.x > 2.0 and absf(staff.position.z) < 0.001
		and staff.position.y - absf(sin(staff.rotation.z)) * 1.36 > 0, "staff throw clears floor", staff.position)
	a.free()
	staff.free()

# Measure simulated bones independently of the input keyframe channels.
func _impact_lag() -> void:
	var f := _fighter(0, 1)
	var source := _fighter(-4, 1)
	await _wait(30)
	f.receive_hit(source, 6, Vector3.ZERO, false)
	var neck := 0.0
	var spine := 0.0
	var snap := -1
	var lean := -1
	for tick in 24 * step:
		await physics_frame
		var angle := angle_difference(f.bodies.Torso.rotation.z, f.bodies.Head.rotation.z) * f.facing
		if angle < neck:
			neck = angle
			snap = tick
		if f.bodies.Torso.rotation.z * f.facing > spine:
			spine = f.bodies.Torso.rotation.z * f.facing
			lean = tick
		_check(f._motion.clip == Motion.HIT and f.grounded and not f.knocked_down, "unblockable flinch")
	var lead := float(lean - snap) / step
	_check(snap >= 0 and absf(lead - 6) <= 2, "neck leads spine", lead)
	f.free()

	f = _fighter(0, 1)
	await _wait(30)
	f.receive_hit(source, 14, Vector3.RIGHT * 9, false)
	var hip := -1
	var skull := -1
	for tick in 35 * step:
		await physics_frame
		# Shell clearances in metres, relative to this test's y=0 floor.
		if hip < 0 and f.pelvis.position.y <= 0.11:
			hip = tick
		if skull < 0 and f.bodies.Head.position.y <= 0.18:
			skull = tick
	var lag := float(skull - hip) / step
	_check(hip >= 0 and skull >= 0 and absf(lag - 8) <= 2, "pelvis before skull", lag)
	print("[MOTION] neck_lead=", lead, " hip_lead=", lag, " (60 Hz frames)")
	f.free()
	source.free()


# Observe the actual bodies after the solver, including interactions and
# passive falls. Check the final motor commands after aim, blends and IK too.
func _observe() -> void:
	if duel:
		var gap := duel[1].pelvis.global_position.x - duel[0].pelvis.global_position.x
		_check(gap >= 0.55, "duel spacing", gap)
	for f: Fighter in get_nodes_in_group(Fighter.GROUP):
		if not f._motion:
			continue
		var id := f._motion.clip
		live_clips[id] = live_clips.get(id, 0) + 1
		var finite := true
		var safe := true
		for i in f._parts.size():
			var b := f._parts[i]
			finite = finite and b.global_transform.is_finite() and b.linear_velocity.is_finite() and b.angular_velocity.is_finite()
			if i == 0:
				continue
			var parent := f._parents[i]
			var angle := rad_to_deg(angle_difference(f._parts[parent].rotation.z, b.rotation.z)) * f.facing
			var joint: Generic6DOFJoint3D = f.get_node(str(f._parts[parent].name, "_", b.name))
			var stop := rad_to_deg(joint.get("angular_limit_z/upper_angle"))
			var crossed := not is_finite(angle) or absf(angle) > stop
			live_stops += int(crossed)
			_check(not crossed, id + " live " + b.name, [f._motion.tick, angle, stop])
			if i in [6, 10]:
				live_knees += int(angle > 8)
				_check(angle <= 8, id + " live knee", [f._motion.tick, angle])
			if f._last_angles:
				var goal := rad_to_deg(angle_difference(f._last_angles[parent], f._last_angles[i])) * f.facing
				safe = safe and absf(goal) <= Motion.MARGIN_LIMIT[i] + 0.001 and (i not in [6, 10] or goal <= 8)
		_check(finite, id + " Jolt bodies")
		_check(safe, id + " motor limits")


func _special_actions() -> void:
	# Input, clip, contact offset, expected source tick at that offset.
	for row in [
		[&"punch", Motion.AERIAL, 5, 12], [&"kick", Motion.AERIAL, 7, 39],
		[&"dive", Motion.AERIAL, 38, 106], [&"lightning_ball", Motion.LIGHTNING, 24, 55],
		[&"slam", Motion.LIGHTNING, 60, 105], [&"meditate", Motion.MEDITATE, 60, 60],
		[&"firefly", Motion.MEDITATE, 4, 253], [&"taunt", Motion.TAUNT, 16, 16],
		[&"victory", Motion.TAUNT, 18, 75]]:
		var f := _fighter(0, 1)
		var move: StringName = row[0]
		await _wait(30)
		if row[1] == Motion.AERIAL:
			f.press(&"jump")
			await _wait(17)
		f.health = 40
		f.chi = 3
		if move == &"dive":
			f.press(&"punch", Vector2(0, -1))
		else:
			f.press(move, Vector2.ZERO, move in [&"victory", &"meditate"])
		await _wait(row[2])
		await physics_frame
		_check(f._motion.clip == row[1] and is_equal_approx(f._motion.tick, row[3]),
			move + " event", [f._motion.clip, f._motion.tick])
		match move:
			&"lightning_ball":
				_check(f._projectiles.size() == 1, "cast release")
			&"meditate":
				_check(f.pelvis.position.y > 1.2 and not f.grounded, "levitation")
				await _wait(130)
				_check(f.health == 100 and f._motion.tick >= 188, "meditation release")
			&"victory":
				await _wait(82)
				_check(f._motion.tick == 75, "celebration repeat")
				f.release_action()
			&"firefly":
				await _wait(16)
				_check(f.pelvis.position.x > 1.5, "dash")
			&"slam":
				_check(f.grounded and f._phase_started, "ground wave")
		await _wait(70)
		_check(f.action == &"" and f._motion.clip != row[1], move + " exit")
		f.free()
	await _jumps()
	await _props()


func _jumps() -> void:
	for move in [&"double_jump", &"wall_jump", &"grab"]:
		var f := _fighter(0, 1)
		var platform := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var ledge: bool = move == &"grab"
		box.size = Vector3(3, 0.15, 1) if ledge else Vector3(0.1, 8, 1)
		collider.shape = box
		platform.add_child(collider)
		platform.position = Vector3(0, 2.8, 0) if ledge else Vector3(0.48 if move == &"wall_jump" else 8, 4, 0)
		platform.collision_layer = Fighter.PLATFORM if ledge else Fighter.WORLD
		platform.collision_mask = 0
		root.add_child(platform)
		await _wait(30)
		f.press(&"jump")
		await _wait(3 if ledge else 22)
		f.press(move, Vector2(0, 1), ledge)
		await _wait(56 if ledge else 5)
		_check(f._motion.clip == Motion.SWING, move + " motion", f._motion.clip)
		if ledge:
			_check(is_instance_valid(f.grip) and f._motion.tick >= 180, "ledge suspension")
			f.press(&"jump")
			await _wait(5)
			_check(not f.grip and f._motion.tick >= 365 and f._velocity().y > 0, "swing release")
		elif move == &"wall_jump":
			_check(f._motion.tick < 52 and f._velocity().x < -2, "wall rebound")
		else:
			_check(f._motion.tick >= 163 and f._motion.tick <= 175 and f._velocity().y > 10, "second launch")
		f.free()
		platform.free()


func _props() -> void:
	for kind in ["nunchaku", "fish", "clay_pot", "crate", "shuriken"]:
		var f := _fighter(0, 1)
		await _wait(30)
		var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		root.add_child(prop)
		_check(prop.pickup(f), kind + " pickup")
		await _wait(30)
		if kind in ["nunchaku", "fish"]:
			f.swing_prop(Vector2(0, 1))
			await _wait(13 if kind == "nunchaku" else 10)
			_check(f._motion.clip == Motion.WHIP and f._motion.phase == &"active"
				and (f._motion.tick >= 40) == (kind == "fish"), kind + " sweep")
			await _wait(30)
			_check(f._motion.clip != Motion.WHIP, kind + " recovery")
		else:
			if kind != "shuriken":
				_check(f._motion.clip == Motion.CARRY and f._motion.tick >= 22, kind + " idle")
				for walking in [false, true]:
					f.set_move(1 if walking else 0)
					for i in 24 * step:
						await physics_frame
						if walking:
							_check(absf(f.bodies.Torso.rotation_degrees.z) < 22, kind + " carry brace", f.bodies.Torso.rotation_degrees.z)
						var hand := f.bodies.LowerArmR.to_global(Vector3.DOWN * 40 * Fighter.PX)
						var height := prop.global_position.y - f._ground_y
						var front := (prop.global_position.x - f.pelvis.global_position.x) * f.facing
						_check(height > .6 and height < .55 * Fighter.H and front > .2
							and prop.global_position.y + .4 < f.bodies.Head.global_position.y,
							kind + " belly carry", [height, front])
						_check(hand.distance_to(prop.position) < 0.35, kind + " support hand")
				_check(f._motion.clip == Motion.CARRY and f.pelvis.position.x > 0.5, kind + " walk")
			f.press(&"throw", Vector2.RIGHT)
			await _wait(8)
			_check(f.held_prop == prop and f._motion.clip == Motion.PROP_THROW, kind + " windup")
			await physics_frame
			_check(not f.held_prop and f._motion.tick == (55 if kind == "shuriken" else 16), kind + " release")
			await _wait(8)
			_check(f._motion.clip == Motion.PROP_THROW and f._motion.phase == &"overshoot", kind + " follow-through")
		f.free()
		if is_instance_valid(prop):
			prop.free()
