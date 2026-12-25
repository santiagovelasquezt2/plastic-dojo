extends "res://tools/record_gameplay_sbs.gd"
## Run the actual recorder inputs and inspect the live Jolt rig after each
## step. Report frames are 30 fps, action ticks are 60 Hz.
const H := ActiveRagdollFighter.H
const VFX := preload("res://scenes/vfx/combat_vfx.tscn")
const PREROLL := {"meditate": 15, "victory": 38, "village": 24, "ninja_hideout": 40}
var hz: int
var checks := 0
var failures := 0
var completed: Array[String] = []
var video_frame: int
var contacts: Array[int] = []
var cues: Array[StringName] = []


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[W2A] FAIL ", shot, " f=", video_frame, " ", label, " ", value)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	var fighter_script: Script = preload("res://scripts/physics/active_ragdoll_fighter.gd")
	if not fighter_script.can_instantiate():
		printerr("[W2A] FAIL fighter script unavailable")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_flash()
	await _lotus()
	await _victory()
	await _taunt()
	await _combo()
	for stage in SHOWCASE:
		await _stage(stage)
	_check(completed == ["meditate", "victory", "taunt", "combo"] + SHOWCASE, "completed replays", completed)
	Motion.directed_take = &""
	print("[W2A] %s %d Hz checks=%d failures=%d" % ["FAIL" if failures else "PASS", hz, checks, failures])
	quit(int(failures > 0))


func _flash() -> void:
	# Matches reference rACwTMDssIE 109.95s @ 60 fps (Reviews 89-91): ~11.5 F60 soft
	# orange-gold bloom wash bounded under 1.0 H (with lateral embers decaying after).
	var fx: CombatVFX = VFX.instantiate()
	root.add_child(fx)
	var widest := 0.0
	for move in [&"punch", &"kick"]:
		for pos: Vector3 in [Vector3(2, .22, 0), Vector3(-2, 3, 0)]:
			fx.trigger(move, pos)
			for i in range(4 * hz / 60):
				fx.advance(1.0 / hz)
				var box := fx.mesh.get_aabb()
				widest = maxf(widest, maxf(box.size.x, box.size.y))
				_check(box.size.x > 0 and box.size.y > 0 and widest < H, "flash extent", box)
				var center := box.get_center() - pos
				_check(Vector2(center.x, center.y).length() < .02, "flash anchor", center)
			fx.advance(1.0 / hz)
			_check(fx.mesh.get_aabb().size.y < H, "wash bounded after four 60 Hz frames")
			for i in range(8 * hz / 60):
				fx.advance(1.0 / hz)
			_check(fx.mesh.get_aabb().size.y < .5 * H, "only embers after twelve 60 Hz frames")
			fx.clear()
	fx.free()
	print("[W2A] melee max extent %.3f H" % (widest / H))


func _begin(scenario: String) -> void:
	seed(42)
	_start_shot(scenario)
	video_frame = -int(PREROLL.get(shot, 2))
	contacts.clear()
	cues.clear()
	while video_frame < 0:
		await _step()


func _step() -> void:
	for i in 2 * ticks_per_frame:
		_drive()
		await physics_frame
	video_frame += 1


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind in [&"punch", &"kick", &"block", &"grab", &"lightning_explosion"]:
		cues.append(kind)
		contacts.append(video_frame)


# The hand limits below were set from a hip node 10.4 build units above the physics hip, where
# the legs were built 8% too long. The node is on the pivot now. Measure from the same body point.
const HAND_DATUM := 10.4 * 1.70 / 335.0


func _lotus() -> void:
	await _begin("meditate")
	var hips := p1.get_node("FighterP1/Pelvis") as Node3D
	var heights: Array[float] = []
	var min_fold := 180.0
	var lift := -1
	for f in 39:
		var y := p1.pelvis.global_position.y - p1._ground_y
		heights.append(y)
		if lift < 0 and y > .3 * H:
			lift = f
		_check(p1.action == &"meditate" and not p2.visible, "single held meditation")
		for side in ["L", "R"]:
			var shin := hips.get_node("Thigh%s/Shin%s" % [side, side]) as Node3D
			var foot := shin.get_node("Foot" + side) as Node3D
			var hand := hips.get_node("Torso/UpperArm%s/LowerArm%s/Hand%s" % [side, side, side]) as Node3D
			var relative := hand.global_position.y - hips.global_position.y - HAND_DATUM
			min_fold = minf(min_fold, absf(shin.rotation_degrees.z))
			_check((foot.global_position.x - hips.global_position.x) * (1 if side == "L" else -1) < 0, "crossed ankles")
			_check(hand.global_position.y < p1.bodies.Head.global_position.y, "hand below head", relative)
			if f <= 7:
				_check(hand.global_position.distance_to(shin.global_position) < .29, "hand on knee", relative)
			if f >= 20:
				_check(relative > .22 and relative < .5, "chest height", relative)
			if f == 15:
				_check(relative > .25 if side == "R" else relative < .12, "right hand leads", relative)
			if f >= 12:
				_check(foot.global_position.y - p1._ground_y > .19, "foot clears ground")
		if f >= 9:
			_check(y >= heights[f - 1] - .005, "monotonic hover", y)
		await _step()
	var rise := heights[30] - heights[0]
	_check(heights[5] < .3 * H and absf(heights[8] - heights[0]) < .05, "seated start", heights[5])
	_check(lift >= 8 and lift <= 12 and rise >= .4 and rise <= .6, "lift and apex", [lift, rise])
	_check(heights[32] - heights[29] < .1 and heights[38] >= heights[0] + .95 * rise, "apex held")
	_check(min_fold > 100 and not p1.grounded, "floating lotus", min_fold)
	print("[W2A] lotus seated=%.3f m lift=%d rise=%.3f m min fold=%.1f" % [heights[5], lift, rise, min_fold])
	completed.append(shot)
	arena.free()


func _victory() -> void:
	await _begin("victory")
	var tips: Array[Vector3] = []
	var smallest := 1.0
	var torso := p1.get_node("FighterP1/Pelvis/Torso") as Node3D
	for f in 41:
		var hip := p1.pelvis.global_position
		var tip := staff_model.to_global(Vector3.RIGHT * Flourish.HALF_LENGTH)
		tips.append(tip - hip)
		var top := arena.camera.unproject_position(p1.bodies.Head.global_position + Vector3.UP * .18)
		var base := arena.camera.unproject_position(Vector3(hip.x, p1._ground_y, 0))
		var viewport := root.get_visible_rect().size
		_check(Rect2(Vector2.ZERO, viewport).has_point(arena.camera.unproject_position(tip)), "staff in frame", tip)
		smallest = minf(smallest, (base.y - top.y) / viewport.y)
		_check(p1.action == &"victory" and top.y > 0 and base.y < viewport.y, "full body visible")
		if f in [6, 16]:
			var yaw := rad_to_deg(atan2(torso.global_basis.z.x, torso.global_basis.z.z))
			_check(absf(yaw - (-60 if f == 6 else 30)) < 6, "torso yaw", yaw)
		await _step()
	var swing := tips[16].x - tips[6].x
	var repeat := tips[36].distance_to(tips[0])
	_check(tips[6].x < 0 and tips[16].x > 0 and swing >= .8, "staff crosses body", swing)
	_check(tips[12].y > 1 and tips[27].x > 0 and tips[27].y < 0, "overhead to down-right")
	_check(repeat <= .1 and smallest >= .4, "loop and framing", [repeat, smallest])
	print("[W2A] victory arc=%.2f m loop error=%.3f m min height=%.1f%%" % [swing, repeat, smallest * 100])
	completed.append(shot)
	arena.free()


func _taunt() -> void:
	await _begin("taunt")
	var start := p2.pelvis.global_position.x
	var camera_start := arena.camera.global_transform
	var widest := 0.0
	var peak_tick := -1.0
	var strength := 0.0
	var drift := 0.0
	for i in 57 * ticks_per_frame:
		video_frame = i / (2 * ticks_per_frame)
		_drive()
		await physics_frame
		var t := float(i + 1) / ticks_per_frame
		_check(p1.action != &"taunt" and p2.action == (&"taunt" if t < 57 else &""), "57 tick P2 taunt", t)
		var pos := p2.pelvis.global_position
		drift = maxf(drift, absf(pos.x - start))
		var uv := arena.camera.unproject_position(pos) / root.get_visible_rect().size
		_check(arena.camera.global_transform == camera_start and uv.distance_to(Vector2(.5, .5)) < .08, "static center", uv)
		var size := H / (2 * arena.camera.global_position.z * tan(deg_to_rad(arena.camera.fov * .5)))
		_check(size >= .08 and size <= .105, "wide taunt framing", size)
		var tip := Vector3.DOWN * 42 * p2.PX
		var span := p2.bodies.LowerArmL.to_global(tip).distance_to(p2.bodies.LowerArmR.to_global(tip))
		if span > widest:
			peak_tick = t
			widest = span
		if t == 16:
			_check(p2._motion.clip == Motion.TAUNT and absf(p2._motion.tick - 16) <= 1, "pointing beat")
		if t == 36:
			_check(span < 1.25, "compact hold", span)
		if t >= 18 and t <= 25:
			var glow: CombatVFX.Effect = arena.vfx._tracked.get(p2.get_instance_id())
			if glow and glow.kind == &"taunt":
				strength = maxf(strength, glow.strength)
	_check(drift <= .02 and widest >= 1.4 and strength >= .9, "planted peak", [drift, widest, strength])
	_check(peak_tick >= 18 and peak_tick <= 25, "peak span timing", peak_tick)
	_check(arena.mode.scores[1] == 37, "taunt score", arena.mode.scores[1])
	_check(p2.frame == 57 and not arena.vfx._tracked.has(p2.get_instance_id()), "taunt recovery ends", p2.frame)
	print("[W2A] taunt ticks=%d drift=%.3f m span=%.2f m aura=%.2f" % [p2.frame, drift, widest, strength])
	completed.append(shot)
	arena.free()


func _combo() -> void:
	await _begin("combo")
	var peak := 0.0
	var distance := 0.0
	var speed := 0.0
	for f in 105:
		await _step()
		if p2.knocked_down:
			if contacts.size() == 6 and f - contacts.back() <= 2:
				speed = maxf(speed, p2._velocity().length())
			if f >= 87 and f <= 100:
				# The short support probe keeps its last sample while airborne.
				# Measure to the sloped Glade floor below the travelling hip.
				var pos := p2.pelvis.global_position
				var ray := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * 8, p2.WORLD)
				var floor_hit := root.world_3d.direct_space_state.intersect_ray(ray)
				if not floor_hit.is_empty():
					peak = maxf(peak, pos.y - floor_hit.position.y)
				distance = maxf(distance, p2.pelvis.global_position.x - p1.pelvis.global_position.x)
	_check(cues == [&"punch", &"punch", &"kick", &"punch", &"punch", &"kick"], "hit order", cues)
	_check(contacts.size() == 6 and contacts[0] >= 15 and contacts[0] <= 18 and abs(contacts[5] - 77) <= 2,
			"first contact and finisher", contacts)
	_check(speed > 6 and distance >= 3 and peak >= 2 and p2.health == 56, "diagonal launch", [speed, distance, peak])
	print("[W2A] combo contacts=", contacts, " dx=%.2f m peak above floor=%.2f m" % [distance, peak])
	completed.append(shot)
	arena.free()


func _stage(stage: String) -> void:
	await _begin(stage)
	var beats: Array[int] = []
	var start := p1.pelvis.global_position
	for f in 45:
		var previous := target_hits
		await _step()
		if target_hits > previous or (stage == "ninja_hideout" and observed.has("ledge") and beats.is_empty()):
			beats.append(f)
		if stage != "ninja_hideout":
			_check(p1.grounded, "grounded attack", f)
		if stage == "village" and f == 40:
			_check(p1.action == &"kick" and p1.pelvis.global_position.x > start.x + .5, "kick lunge")
		if stage == "staring_forest":
			_check(p1._on_deck and absf(p1.pelvis.global_position.x - start.x) < .05, "planted on beam")
	match stage:
		"glade":
			_check(beats.size() == 1 and beats[0] in [17, 18] and p1.pelvis.global_position.x < start.x, "left strike", beats)
		"staring_forest":
			_check(arena.fighters.size() == 1 and beats.size() == 3 and beats[0] in range(2, 6)
					and beats[1] in [31, 32] and beats[2] in range(33, 36) and solo_score == 2020, "target breaks", beats)
		"ninja_hideout":
			_check(arena.fighters.size() == 1 and beats.size() == 1 and abs(beats[0] - 24) <= 2
					and solo_score == 30225 and p1.pelvis.global_position.y > start.y + 4.5, "ledge pickup", beats)
		"city_park":
			_check(cues == [&"punch", &"block", &"grab"] and contacts[0] in range(1, 5)
					and contacts[1] in range(23, 27) and contacts[2] in range(39, 43) and p2.held_by == p1, "clinch", contacts)
		"village":
			_check(p1.chi == 0 and p2.health == 84 and contacts.size() == 1 and abs(contacts[0] - 29) <= 2,
					"second projectile connects", contacts)
	print("[W2A] ", shot, " events=", beats if beats else contacts)
	completed.append(shot)
	arena.free()
