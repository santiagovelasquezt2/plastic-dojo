extends SceneTree
## Measure both ends of the load relative to the moving carrier, including
## the late idle loop, the plant after a carry jump and release under load.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const VFX := preload("res://scenes/vfx/combat_vfx.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")

var hz: int
var step: int
var checks := 0
var failures := 0
var lab: Node3D
var a: Fighter
var b: Fighter


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(618)
	await physics_frame
	for side in [-1, 1]:
		await _hold(side)
		await _cast(side)
		for kind in ["clay_pot", "gold_pot", "crate"]:
			await _bracket(side, kind)
	lab.free()
	_effects()
	_fragments()
	await _wardrobe()
	await _reach_and_guard()
	_group_throw_framing()
	print("[MO6_GRAB_THROW] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[FAIL] ", label, " ", detail)


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	lab.add_child(body)


func _pair(side: int, gap := .86) -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)
	_box(Vector3.DOWN * .5, Vector3(90, 1, 5))
	a = Fighter.new()
	b = Fighter.new()
	a.facing = side
	b.facing = -side
	b.position.x = gap * side
	lab.add_child(a)
	lab.add_child(b)
	await _wait(30)


func _clearance() -> float:
	return minf(b.pelvis.global_position.y, b.bodies.Head.global_position.y) - a.bodies.Head.global_position.y


func _hold(side: int) -> void:
	await _pair(side)
	var cues: Array[StringName] = []
	a.combat_cue.connect(func(id, _where): cues.append(id))
	a.press(&"grab", Vector2(side, 0))
	await _wait(12)
	_check(not a.carrying, "grip before extension")
	var fold := 0.0
	var apex := 0.0
	for i in 190 * step:
		if i == 65 * step:
			a.set_move(side)
		if i == 90 * step:
			a.press(&"jump")
		if i == 98 * step:
			a.set_move(0)
		await physics_frame
		_check(a.carrying == b and b.held_by == a, "grip continuity", i)
		if i < 22 * step:
			fold = minf(fold, side * a.bodies.Torso.rotation_degrees.z)
		if i < 28 * step:
			continue
		var axis := b.bodies.Head.global_position - b.pelvis.global_position
		_check(_clearance() > .24, "crown clearance", [side, i, _clearance()])
		_check(-side * axis.x > .36 and absf(axis.y) < .31, "head and belt level", [i, axis])
		apex = maxf(apex, a.pelvis.global_position.y)
	_check(fold < -48, "loaded forward stumble", fold)
	_check(apex > 2.5 and a.grounded, "land with grip", apex)
	_check(cues.count(&"grab") == 1, "single latch glint", cues)
	a.press(&"kick")
	var low := INF
	for i in 45 * step:
		await physics_frame
		low = minf(low, b.bodies.Head.global_position.y)
		_check(b.held_by == a, "retained sweep", i)
	_check(low < .55 and cues.count(&"hit") == 1, "sweep contact", [low, cues])
	_check(_clearance() > .24, "reload after sweep", _clearance())
	# The load swings back up and stays there. It never goes round the carrier.
	var turned := 0.0
	var axis := b.bodies.Head.global_position - b.pelvis.global_position
	var lowest := INF
	for i in 45 * step:
		await physics_frame
		var now := b.bodies.Head.global_position - b.pelvis.global_position
		turned += axis.signed_angle_to(now, Vector3.BACK)
		axis = now
		lowest = minf(lowest, _clearance())
	_check(absf(turned) < PI, "no full turn after a sweep", [side, rad_to_deg(turned)])
	_check(lowest > .0, "load stays above the carrier", [side, lowest])
	for tap in 4:
		b.press(&"punch")
		await physics_frame
		if tap < 3:
			_check(b.held_by == a and is_equal_approx(b._escape_meter, (tap + 1) * .25), "struggle", tap)
	_check(not a.carrying and not b.held_by, "release on fourth struggle")
	_check(b._velocity().x * side > 3 and b._velocity().y > 3.5, "outward breakout", b._velocity())


func _cast(side: int) -> void:
	await _pair(side)
	var cues: Array[StringName] = []
	b.combat_cue.connect(func(id, _where): cues.append(id))
	a.press(&"grab")
	await _wait(60)
	var wall := a.pelvis.global_position.x + side * 2.3
	_box(Vector3(wall, 3, 0), Vector3(.2, 8, 3))
	a.press(&"throw", Vector2(side, 0))
	for i in 19 * step:
		await physics_frame
		_check(b.held_by == a and _clearance() > .24, "windup stays above brim", [i, _clearance()])
	var apex := 0.0
	var crossed := false
	var landed := false
	# The slower supine recovery takes 51 ticks after the slide.
	for i in 160 * step:
		await physics_frame
		if not b._wall_slammed and not landed:
			continue
		if b._high_rebound and b._rebound_clock >= 34 and b._rebound_clock < 42:
			var speed := -b._velocity().x * side
			_check(speed > 4.2 and speed < 4.95, "rising return before crossover", speed)
		var center := (b.pelvis.global_position + b.bodies.Head.global_position) * .5
		apex = maxf(apex, center.y)
		if center.y > 2.25 and (center.x - a.pelvis.global_position.x) * side < 0:
			crossed = true
		landed = landed or b._sliding
		_check(b.bodies.Head.global_position.y > -.01 and b.bodies.Torso.global_position.y > -.01,
			"crown and shoulders above floor", [side, i, center])
	_check(cues.count(&"wall_slam") == 1 and cues.count(&"smoke") == 1, "single trunk impact", cues)
	_check(b._wall_hit_pos.y > 2 and absf(b._wall_hit_pos.x - wall) < .15, "high trunk", b._wall_hit_pos)
	_check(apex > 2.75 and crossed, "arc back over carrier", [side, apex])
	_check(landed and not b._throw_flight and not b._throw_roll, "slide and stand", b._motion.clip)


func _bracket(side: int, kind: String) -> void:
	await _pair(side, 18)
	var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	lab.add_child(prop)
	var shell := prop.get_node("Model") as Node3D
	var hull := prop.get_node("Collision") as Node3D
	_check(prop.pickup(a), "grip", kind)
	await _wait(30)
	for i in 58 * step:
		if i == 24 * step:
			a.set_move(side)
		await physics_frame
		if not is_instance_valid(prop):
			_check(false, "shattered against carrier", kind)
			return
		var center := shell.global_position - a.pelvis.global_position
		var rim := prop.global_position - a.pelvis.global_position
		_check(prop.holder == a and prop.grip != null, "retained bracket", [kind, i])
		_check(shell.global_position.is_equal_approx(hull.global_position), "shell and hull together", kind)
		_check(shell.basis.y.is_equal_approx(Vector3.BACK) and shell.basis.is_equal_approx(hull.basis),
			"mouth or lid faces camera", kind)
		_check(rim.y - center.y > (.41 if kind == "crate" else (.29 if kind == "clay_pot" else .33)), "brim clearance", kind)
		_check(center.y > .12 and center.y < .59 and center.z > .34, "sternum height", [kind, i, center])
		_check(rim.y > .48 and rim.y < .88 and absf(rim.x) < .37, "rim below brim", [kind, i, rim])
	a.press(&"throw", Vector2(side, .12))
	await _wait(10)
	_check(prop._thrown and not prop.holder and not a.held_prop, "release", kind)
	_check(shell.position.is_zero_approx() and hull.position.is_zero_approx(), "free body pivot", kind)
	_check(shell.basis.is_equal_approx(Basis.IDENTITY) and hull.basis.is_equal_approx(Basis.IDENTITY),
		"release restores free spin axes", kind)
	_check(absf(prop.global_position.z) < .01 and prop.linear_velocity.x * side > 6, "combat plane", kind)


func _effects() -> void:
	var fx: CombatVFX = VFX.instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	var origin := Vector3(2, 2.5, 0)
	fx.trigger(&"grab", origin)
	fx.trigger(&"wall_slam", origin)
	for i in 2 * step:
		fx.advance(1.0 / hz)
	fx.trigger(&"hit", origin)
	fx.trigger(&"smoke", origin)
	fx.trigger(&"smoke", origin + Vector3.RIGHT)
	_check(fx._bursts.size() == 4, "one flash per impact")
	for i in 44 * step:
		var names := fx._bursts.map(func(effect): return effect.kind)
		if i > 0 and i <= 41 * step:
			_check(names.count(&"wall_dust") == 1, "dust through recovery", i)
		if i <= 7 * step:
			_check(names.has(&"grab") and names.count(&"smoke") == 1, "independent sparks and trail", i)
		if i > 23 * step:
			_check(not names.has(&"wall_slam"), "flash cleared before dust", i)
		fx.advance(1.0 / hz)
	_check(fx._bursts.is_empty(), "dust clears")
	fx.free()


func _fragments() -> void:
	for kind in ["crate", "clay_pot", "gold_pot"]:
		var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		var debris := preload("res://scripts/props/prop_debris.gd").new()
		root.add_child(debris)
		debris.scatter(prop.fragments, Transform3D.IDENTITY, Vector3.RIGHT * 9, kind == "crate")
		var count := 0
		for part in debris.get_children():
			if part is RigidBody3D:
				var collider := part.get_child(0) as CollisionShape3D
				var mesh := part.get_child(1) as MeshInstance3D
				var shape := collider.shape as ConvexPolygonShape3D
				var base_size: float = 1.0 if kind == "crate" else debris.CHIP_SCALE
				var chunk_mul: float = debris.HALF_SCALE if kind != "crate" and count in debris.HALF_INDICES else 1.0
				_check(mesh.scale.is_equal_approx(Vector3.ONE * base_size * chunk_mul), "chip dimensions", [kind, count])
				_check(collider.scale.is_equal_approx(Vector3.ONE * chunk_mul), "chip collider scale", [kind, count])
				# The simplified convex envelope extends past some curved
				# faces. Compare to the same envelope in mesh coordinates.
				var envelope := mesh.mesh.create_convex_shape(true, true)
				_check(envelope.points.size() == shape.points.size(), "chip vertices", kind)
				for i in mini(envelope.points.size(), shape.points.size()):
					_check(shape.points[i].is_equal_approx(envelope.points[i] * base_size), "chip hull scale", kind)
				count += 1
		_check(count > 0, "physical fragments", kind)
		debris.free()
		prop.free()


func _wardrobe() -> void:
	var arena := MATCH.instantiate()
	arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
	root.add_child(arena)
	for index in 2:
		var fighter: Fighter = arena.fighters[index]
		var kind := "crate" if index == 0 else "clay_pot"
		var prop: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		arena.add_child(prop)
		_check(prop.pickup(fighter), "outfit pickup", index)
		await _wait(40)
		var torso: Node3D = arena._stances[index]._torso
		for i in 10 * step:
			await physics_frame
			var center: Vector3 = prop.get_node("Model").global_position
			for side in ["L", "R"]:
				var palm: Node3D = torso.get_node("UpperArm%s/LowerArm%s/Hand%s" % [side, side, side])
				var offset := palm.global_position - center
				_check(offset.x * (1 if side == "L" else -1) > .15 and absf(offset.y) < .18,
					"opposing palms at shell", [index, side, offset])
	arena.free()


func _reach_and_guard() -> void:
	var arena := MATCH.instantiate()
	arena.get_node("Glade/SpawnP1").position = Vector3(-.5, .02, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(.02, .005, 0)
	root.add_child(arena)
	await _wait(30)
	var fighter: Fighter = arena.fighters[0]
	var stance = arena._stances[0]
	var torso: Node3D = stance._torso
	var left: Node3D = torso.get_node("UpperArmL/LowerArmL/HandL")
	var right: Node3D = torso.get_node("UpperArmR/LowerArmR/HandR")
	fighter.press(&"grab", Vector2.RIGHT)
	await _wait(12)
	_check(right.global_position.y > left.global_position.y + .15, "separate face and belt contacts")
	# The far shoulder starts behind the belt. Measure each reach
	# from its own socket on the yawed torso.
	for palm in [left, right]:
		var shoulder: Node3D = palm.get_parent().get_parent()
		_check(palm.global_position.x - shoulder.global_position.x > .33, "arm extends before latch")
	await _wait(48)
	_check(fighter.carrying == arena.fighters[1], "first reach latched")
	fighter.press(&"throw", Vector2.RIGHT)
	await _wait(40)
	for i in 12 * step:
		await physics_frame
		var width: float = absf(stance._legs[0].foot.global_position.x - stance._legs[1].foot.global_position.x)
		_check(stance._frontal > .95 and width > .5, "wide guard after release", width)
		_check(left.global_position.y > torso.global_position.y + .25, "guard hand raised")
	fighter.set_move(1)
	await _wait(9)
	_check(stance._frontal == 0 and stance._throw_guard == 0, "step out of guard")
	arena.free()


# When the other pair is grappling on the opposite side, the head of a
# horizontal victim can cross the safe edge a tick before the belt.
func _group_throw_framing() -> void:
	var arena := MATCH.instantiate()
	arena.player_count = 4
	root.add_child(arena)
	var camera: Camera3D = arena.camera
	for side in [-1, 1]:
		camera.reset_tracking(Vector3(-side * 3, 1.6, 12))
		for i in 4:
			var fighter: Fighter = arena.fighters[i]
			var x := float(side) * (8.0 if i == 3 else i - 2.0)
			fighter.pelvis.global_position = Vector3(x, 1, 0)
			fighter.bodies.Head.global_position = Vector3(x, 1.65, 0)
		var head: Node3D = arena.fighters[3].bodies.Head
		for tick in 12:
			head.global_position = Vector3(side * (8.54 + .01 * tick), 1.1, 0)
			camera._physics_process(1.0 / hz)
			# Allow another 20 cm for the next physics step before tracking.
			var next: Vector3 = head.global_position + Vector3.RIGHT * side * .2
			var u := camera.unproject_position(next).x / root.get_visible_rect().size.x
			_check(u >= .05 and u <= .95, "horizontal throw in group frame", [side, tick, u])
	arena.free()
