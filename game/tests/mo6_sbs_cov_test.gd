extends "res://tools/record_gameplay_sbs.gd"
## Check the recorded inputs in a real match and probe both signs of the
## separation and stagger motors. Fixed-fps selects the Jolt rate for the lab.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FX := preload("res://scenes/vfx/combat_vfx.tscn")
const TUTORIAL := preload("res://scenes/challenges/solo_tutorial.tscn")
var checks := 0
var failures := 0
var hz: int
var step: int
var events: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	seed(42)
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	await physics_frame
	_spacing()
	_glow()
	await _rises(-1)
	await _rises(1)
	await _heavy()
	await _guard()
	await _lesson_strikes()
	# The movie driver always steps Jolt at 120, including 30/60 fps output.
	Engine.physics_ticks_per_second = 120
	await physics_frame
	await _short_takes()
	await _two_strings()
	print("[MO6_SBS_COV] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _pair(gap: float, side: int) -> Node3D:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 5)
	floor_body.position.y = -.5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	p1 = Fighter.new()
	p2 = Fighter.new()
	p1.facing = side
	p2.position.x = gap * side
	p2.facing = -side
	lab.add_child(p1)
	lab.add_child(p2)
	events.clear()
	for fighter in [p1, p2]:
		fighter.combat_cue.connect(func(kind, _point): events.append(kind))
	return lab


func _spacing() -> void:
	for side: int in [-1, 1]:
		var lab := _pair(.9, side)
		p1.grounded = true
		p2.grounded = false
		for distance in [.10, .28, .45, .6, .71, .79]:
			for height in [.02, .34, .67, 1.08, 1.11, 1.7]:
				p2.pelvis.global_position = p1.pelvis.global_position + Vector3(side * distance, height, 0)
				p2.pelvis.linear_velocity.y = -6
				var repel := -side * p1._separation()
				_check(is_equal_approx(repel, side * p2._separation()), "paired push", [distance, height])
				if height > .65 * Fighter.H:
					_check(repel == 0, "clear cross-under")
				else:
					_check(repel > 8 and repel <= 68, "bounded landing push", [distance, height, repel])
					p2.pelvis.linear_velocity.y = 3
					_check(repel > -side * p1._separation(), "ascent stays clear")
		p2.pelvis.global_position.x = 4
		for frame_index in range(24 * step, 73 * step):
			p1._motion = Motion.sample(Motion.HIT, float(frame_index) / step)
			var speed := p1._motion.velocity.x
			var recoil := Vector3(-side * 2.5, 0, 0)
			var accel := p1._drive_root(1.0 / hz, recoil, 20)
			var next := (recoil.x + accel.x / hz) * side
			_check(next < 0, "stagger preserves retreat", [frame_index, next])
			if speed >= 0:
				_check(next < -1.8, "no one-tick brake", [frame_index, next])
			elif speed < -2.5:
				_check(next < -2.5 and next >= speed, "follow retreat without overshoot")
		lab.free()


func _glow() -> void:
	var fx: CombatVFX = FX.instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	var at := Vector3(1.6, .4, 0)
	for cue in [&"recovery_ring", &"punch", &"kick"]:
		fx.trigger(cue, at)
		var width := 0.0
		for i in (24 if cue == &"recovery_ring" else 16) * step:
			fx.advance(1.0 / hz)
			_check(fx.mesh.get_surface_count() == 1, "visible effect", [cue, i])
			if fx.mesh.get_surface_count() != 1:
				continue
			var bounds := fx.mesh.get_aabb()
			var mat := fx.mesh.surface_get_material(0) as StandardMaterial3D
			_check(mat.no_depth_test and mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD,
				"glow clears platforms", [cue, i])
			_check(bounds.is_finite() and bounds.size.x > .01, "finite glow geometry")
			if cue == &"recovery_ring":
				if i < 8 * step:
					_check(bounds.size.x >= width, "opening halo grows")
				width = bounds.size.x
				if i == 5 * step:
					_check(width > Fighter.H * 1.25, "halo extent", width)
					var atlas := mat.albedo_texture.get_image()
					var y := CombatVFX.CELL * 6 + CombatVFX.CELL / 2
					var bright := 0
					for x in CombatVFX.CELL / 2:
						if atlas.get_pixel(x, y).a > .2:
							bright += 1
					_check(bright >= 8, "feathered radial band", bright)
			else:
				_check(bounds.size.x < Fighter.H and bounds.size.y < Fighter.H, "compact contact", bounds.size)
				if i <= 4 * step:
					_check(absf(bounds.get_center().x - at.x) < .06, "socket-centred flash")
		fx.advance(1.0 / hz)
		_check(fx.mesh.get_surface_count() == 0, "no lingering geometry", cue)
	# Review 104: the mid-air righting halo hugs the curled fighter (reference
	# ~.55 H across) and is much softer than the ground ring. Same cue, airborne flag.
	var ground_widest := 0.0
	fx.trigger(&"recovery_ring", at)
	for i in 24 * step:
		fx.advance(1.0 / hz)
		if fx.mesh.get_surface_count() == 1:
			ground_widest = maxf(ground_widest, fx.mesh.get_aabb().size.x)
	fx.trigger(&"recovery_ring", at)
	(fx._bursts.back() as CombatVFX.Effect).airborne = true
	var widest := 0.0
	var peak := 0.0
	for i in 24 * step:
		fx.advance(1.0 / hz)
		if fx.mesh.get_surface_count() == 1:
			widest = maxf(widest, fx.mesh.get_aabb().size.x)
			var colors: PackedColorArray = fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for c in colors:
				peak = maxf(peak, c.a)
	_check(widest > .25 * ground_widest and widest < .6 * ground_widest, "air halo is compact", [widest, ground_widest])
	_check(peak < .7, "air halo is soft", peak)
	fx.free()


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _rises(facing: int) -> void:
	for side: int in [-1, 1]:
		var lab := _pair(5, facing)
		await _wait(30)
		p1.receive_hit(p2, 14, Vector3(-3 * side * facing, 3, 0), false)
		var enter := -1
		var ring := -1
		var last := 0.0
		var clip: StringName
		for i in 110 * step:
			await physics_frame
			if ring < 0 and &"recovery_ring" in events:
				ring = i
			if p1.knocked_down:
				last = p1.bodies.Torso.rotation.z
			if p1._motion.clip not in [Motion.PRONE, Motion.SUPINE]:
				continue
			if enter < 0:
				enter = i
				clip = p1._motion.clip
				_check(absf(angle_difference(last, p1.bodies.Torso.rotation.z)) < .4, "settled entry")
			for index in [3, 4, 7, 8]:
				var parent: int = Motion.PARENT[index]
				var bend := angle_difference(p1._last_angles[parent], p1._last_angles[index])
				_check(absf(rad_to_deg(bend)) <= Motion.MARGIN_LIMIT[index] + .001, "safe arm target", [clip, index])
			if clip == Motion.PRONE and p1._motion.tick < 4:
				_check(absf(angle_difference(last, p1.bodies.Torso.rotation.z)) < PI / 4, "no entry flip")
		_check(clip == (Motion.PRONE if side < 0 else Motion.SUPINE), "physical orientation", clip)
		# Non-sweep supine opens the reference ring at clip tick 3 (qDT 13993 / rACw 3832);
		# prone knockdowns keep the ring ahead of the rise.
		var ring_ok: bool = ring >= 0 and (ring >= enter and ring <= enter + 4 * step if clip == Motion.SUPINE else ring < enter)
		_check(ring_ok and events.count(&"recovery_ring") == 1, "one reference-timed recovery halo", [clip, ring, enter])
		_check(p1.grounded and not p1.in_hitstun(), "standing")
		lab.free()


func _heavy() -> void:
	for side: int in [-1, 1]:
		for move in [&"heavy_punch", &"heavy_kick", &"flying"]:
			var flying: bool = move == &"flying"
			var lab := _pair(8 if flying else .86, side)
			await _wait(30)
			p1.press(&"heavy_kick" if flying else move, Vector2(0, 1) if flying else Vector2(side, 0))
			var start := p1.pelvis.global_position
			var reach := 0.0
			var apex := 0.0
			for i in (85 if flying else 29) * step:
				await physics_frame
				apex = maxf(apex, p1.pelvis.global_position.y - start.y)
				if p1._strike == &"":
					continue
				_check(p1._flying == flying, "correct heavy branch")
				var t := float(i) / step
				if flying and t >= 5 and t < 31:
					_check(not p1.grounded, "flying clearance")
				elif not flying and t < 10:
					_check(p1.grounded, "grounded pivot")
				var win := p1._window()
				if t >= win.x and t <= win.x + win.y:
					reach = maxf(reach, (p1._tip().x - start.x) * side)
				var tip := p1._tip() - p1.pelvis.global_position
				if move == &"heavy_punch" and i + 1 == 16 * step:
					_check(tip.x * side > .76 and tip.y > .19, "follow-through stays at chest", tip)
				if move == &"heavy_kick" and i + 1 == 9 * step:
					_check(tip.x * side > .8 and tip.y > .27, "boot above belt", tip)
					_check(side * p1.bodies.Torso.rotation_degrees.z > 40, "support counterlean")
				if flying and i + 1 == 28 * step:
					var rear := 5 if side > 0 else 9
					var knee := angle_difference(p1._parts[rear].rotation.z, p1._parts[rear + 1].rotation.z)
					_check(rad_to_deg(knee) * side < -64, "trailing leg folded", knee)
					_check(tip.x * side > .8 and absf(tip.y) < .22, "level flying impact", tip)
			if flying:
				_check(apex > 1.7 and apex < 2.2 and p1.grounded, "flight and return", apex)
				_check(reach > 3, "flying reach", reach)
			else:
				_check(reach > .65 and p2.knocked_down, "launch through contact", [move, reach])
				_check(events.count(&"punch" if move == &"heavy_punch" else &"kick") == 1, "one contact")
			lab.free()


func _guard() -> void:
	for side: int in [-1, 1]:
		var lab := _pair(1.25, side)
		var fx: CombatVFX = FX.instantiate()
		lab.add_child(fx)
		await _wait(20)
		p1.press(&"guard", Vector2(side, 0))
		await _wait(5)
		_check(not p1.receive_hit(p2, 8, Vector3.LEFT * side), "melee parry")
		_check(p2.in_hitstun() and events.count(&"parry") == 1, "parry recoil")
		for i in 56 * step:
			var aim := Vector2(side, 0).rotated(side * PI * .5 * sin(PI * i / (56 * step)))
			p1.set_aim(aim)
			await physics_frame
			var effect: CombatVFX.Effect = fx._tracked.get(p1.get_instance_id())
			_check(effect != null and p1.grounded, "held shield")
			if effect:
				var normal := Vector2(effect.facing, 0).rotated(effect.angle)
				_check(normal.dot(aim) > .99, "dome follows palms")
				_check(effect.origin.distance_to(p1.bodies.Torso.global_position) < .8, "guard anchored")
		_check(not p1.receive_hit(p2, 8, Vector3.LEFT * side) and p1._guard_hp == 22, "late block")
		p1.release_action()
		await _wait(8)
		_check(fx._tracked.is_empty(), "shield released")
		lab.free()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _lesson_strikes() -> void:
	for code in [KEY_F, KEY_G, KEY_V]:
		var tutorial := TUTORIAL.instantiate()
		root.add_child(tutorial)
		var punching: bool = code == KEY_F
		tutorial.step = tutorial.STEPS.find(&"punch" if punching else &"kick")
		tutorial._resume()
		await _wait(22)
		var player: Fighter = tutorial.player
		var discs: Node3D = tutorial.targets
		# Keep the disc over the tip through startup. Only an active
		# fist or shoe should break it, including the flying window.
		discs.place(player._tip())
		if code != KEY_V:
			_key(KEY_UP, true)
		_key(code, true)
		await _wait(2)
		_check(player.action == (&"heavy_punch" if punching else &"heavy_kick"),
			"tutorial heavy input", [code, player.action])
		_check(player._flying == (code == KEY_G), "rising aim selects flight", code)
		_key(code, false)
		_key(KEY_UP, false)
		var startup := 25 if code == KEY_G else (6 if punching else 4)
		for i in (startup + 4) * step:
			if discs.discs.is_empty():
				break
			discs.discs[0].global_position = player._tip()
			await physics_frame
			if player.frame <= startup:
				_check(discs.discs.size() == 1, "startup cannot break a disc", [code, player.frame])
		_check(discs.discs.is_empty() and tutorial.arena.frozen, "heavy completes lesson", code)
		tutorial.free()
		await physics_frame


func _begin_take(id: String) -> void:
	seed(42)
	shot = id
	tick = 0
	down = false
	last_tip = Vector3.ZERO
	observed.clear()
	events.clear()
	_start_take()
	if id == "getup_prone":
		_check(move_shot and arena.fighters.size() == 4 and p2.name == &"P4", "red pointer")
	else:
		_check(move_shot and arena.fighters.size() == 2, "match ready", id)
	if id in LESSON_SHOTS:
		var bounce := arena.stage.get_node("Bounce") as DirectionalLight3D
		_check(bounce.light_energy > .8 and p2.has_node("MasterBao"), "instructor fill", id)
		_check(arena.hud.tutorial, "single-player HUD", id)
	p1.combat_cue.connect(func(kind, _point): events.append(kind))
	p2.combat_cue.connect(func(kind, _point): events.append(kind))


func _short_takes() -> void:
	var takes := {
		"punch_heavy": [74, "punch_heavy", "break"],
		"kick_heavy_ground": [60, "kick_heavy_ground"],
		"kick_heavy_flying": [78, "kick_heavy_flying", "break", "upper_deck"],
		"block": [92, "side_guard", "high_guard", "side_return"],
		"getup_prone": [90, "getup_prone", "standing"]
	}
	for id in takes:
		_begin_take(id)
		for i in 2 * takes[id][0]:
			_drive()
			await physics_frame
			_check(arena.camera.position.is_finite(), "finite framing", id)
			if id == "punch_heavy" and i == 40:
				_check(not p1.grounded, "punch entry descends")
			if id == "kick_heavy_ground" and i == 43:
				_check(p2.pelvis.global_position.x - p1.pelvis.global_position.x > 1.0, "room for boot")
		for event in takes[id].slice(1):
			_check(observed.has(event), "missing take event", [id, event, observed])
		match id:
			"kick_heavy_ground":
				_check(p2.knocked_down and p2.health == 86, "grounded kick connects")
			"block":
				_check(p1.health == 100 and events.count(&"block") == 1, "live block")
			"getup_prone":
				_check(events.count(&"recovery_ring") == 1, "visible recovery")
				_check(p1.health == 92 and p2.health == 86, "independent dock contacts")
		arena.free()
		await physics_frame


func _two_strings() -> void:
	_begin_take("combo_launch")
	var peak := 0.0
	var turn := 0.0
	var tilt := 0.0
	for i in 490:
		_drive()
		await physics_frame
		if i in [235, 456]:
			_check(events.count(&"recovery_ring") == (1 if i == 235 else 2), "halo before landing", [i, events])
		if i in [195, 422]:
			_check(events.count(&"recovery_ring") == (0 if i == 195 else 1), "no halo on liftoff", [i, events])
		if i >= 290 and i <= 304:
			var arch := p2.bodies.Torso.rotation_degrees.z * p2.facing
			_check(p2._caught_on_landing and arch > 65 and arch < 100, "landing kick bends torso", [i, arch])
		if i >= 320 and i < 380:
			_check(not p2._caught_on_landing, "next impact releases the arch")
		var gap := p2.pelvis.global_position - p1.pelvis.global_position
		if i >= 234 and i <= 380:
			_check(gap.x >= .55, "drop-in clearance", [i, gap])
		if p1._combo_extended and p1._combo_step == 3:
			tilt = maxf(tilt, p1.bodies.Torso.rotation_degrees.z)
		if p2.knocked_down:
			turn = maxf(turn, absf(p2.bodies.Torso.rotation_degrees.z))
			peak = maxf(peak, p2.pelvis.global_position.y)
	_check(observed.has("cross_under") and observed.has("canopy"), "two launch profiles", observed)
	_check(events.count(&"punch") == 5 and events.count(&"kick") == 2 and p2.health == 44, "seven contacts", events)
	_check(events.count(&"recovery_ring") == 2, "one halo per launch")
	_check(turn >= 100 and tilt >= 40 and peak > 2.75 * Fighter.H, "tumble, kick, canopy", [turn, tilt, peak])
	arena.free()
