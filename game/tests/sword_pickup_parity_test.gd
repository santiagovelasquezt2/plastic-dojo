extends SceneTree
## wpn_sword (GAP-276): mesh, state changes, strikes, wear, world bounds and
## exact 60 / 120 Hz parity. One run covers both rates.
const Sword := preload("res://scripts/props/sword_pickup.gd")
const RATES: Array[int] = [60, 120]
const WORLD := 1
const PLATFORM := 2

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[SWORD] [FAIL] ", hz, " Hz ", label, " ", value)


## Waits a span of simulated time, so both rates see the same duration.
## `seconds` must be a whole number of 60 Hz frames.
func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0) * (hz / 60):
		await physics_frame


func _block(at: Vector3, size: Vector3, layer := WORLD) -> void:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	block.collision_layer = layer
	block.collision_mask = 0
	root.add_child(block)


## A stage deck: top face only, same winding as the authored stages.
func _deck(y: float) -> void:
	var deck := StaticBody3D.new()
	deck.collision_layer = PLATFORM
	deck.collision_mask = 0
	var a := Vector3(-30, y, -2)
	var b := Vector3(30, y, -2)
	var across := Vector3(0, 0, 4)
	var top := ConcavePolygonShape3D.new()
	top.set_faces(PackedVector3Array([a, b, b + across, a + across, a, b + across]))
	top.backface_collision = false
	var shape := CollisionShape3D.new()
	shape.shape = top
	deck.add_child(shape)
	root.add_child(deck)


func _sword(at: Vector3) -> Sword:
	var sword := Sword.new()
	sword.position = at
	root.add_child(sword)
	return sword


func _held(at: Vector3, facing := 1, id := 1) -> Sword:
	var sword := _sword(at)
	sword.pickup(id)
	sword.set_holder_pose(at, facing)
	return sword


func _clear() -> void:
	# The Pads and Voices autoloads stay.
	for node in root.get_children():
		if node is Sword or node is StaticBody3D:
			node.queue_free()
	await physics_frame
	await physics_frame


func _finite(sword: Sword) -> bool:
	return sword.global_position.is_finite() and sword.velocity.is_finite() \
			and sword.rotation.is_finite() and is_finite(sword.spin)


func _lowest(sword: Sword) -> float:
	var low := INF
	for part: MeshInstance3D in sword.build_mesh().get_children():
		var box := part.global_transform * part.get_aabb()
		low = minf(low, box.position.y)
	return low


func _mesh_case() -> void:
	var sword := Sword.new()
	var model := sword.build_mesh()
	_check(model == sword.build_mesh() and sword.get_child_count() == 1, "mesh builds once")
	var materials := {}
	for part_name in ["Blade", "Spine", "Guard", "Grip", "Pommel"]:
		var part := model.get_node_or_null(part_name) as MeshInstance3D
		_check(part != null and part.mesh != null and part.mesh.get_surface_count() > 0, "part", part_name)
		if part:
			materials[part.material_override] = true
	_check(materials.size() == 5, "five distinct materials", materials.size())
	var blade: AABB = model.get_node("Blade").get_aabb()
	_check(absf(blade.end.x - Sword.TIP_X) < .01, "blade reaches the tip", blade.end.x)
	_check(blade.end.y > .12, "spine curves up to the tip", blade.end.y)
	_check(blade.size.z > .05 and blade.size.z < .09, "chunky toy thickness", blade.size.z)
	var guard: StandardMaterial3D = model.get_node("Guard").material_override
	var grip: StandardMaterial3D = model.get_node("Grip").material_override
	var steel: StandardMaterial3D = model.get_node("Blade").material_override
	_check(guard.albedo_color.r > guard.albedo_color.b * 2, "gold guard", guard.albedo_color)
	_check(grip.albedo_color.r > grip.albedo_color.g * 3, "crimson grip", grip.albedo_color)
	_check(steel.metallic < .6 and steel.clearcoat_enabled, "plastic sheen, not steel", steel.metallic)
	# Outward faces: every blade normal on a flat points away from z = 0.
	var arrays := (model.get_node("Blade") as MeshInstance3D).mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inward := 0
	for i in vertices.size():
		if absf(vertices[i].z) > .02 and absf(normals[i].z) > .5 and vertices[i].z * normals[i].z < 0:
			inward += 1
	_check(inward == 0, "blade normals face out", inward)
	sword.free()


func _state_case() -> void:
	var sword := _sword(Vector3(0, 2, 0))
	sword.set_physics_process(false)
	_check(sword.get_state() == "loose" and not sword.is_broken(), "starts loose")
	_check(not sword.drop() and not sword.throw_weapon(Vector3.RIGHT) and not sword.swing(), "loose refuses holder actions")
	_check(sword.register_strike(Vector3.ONE).damage == 0, "loose cannot strike")
	_check(not sword.pickup(-1), "invalid holder")
	_check(sword.pickup(3) and sword.get_state() == "held" and sword.holder_id == 3, "pickup")
	_check(not sword.pickup(4), "held cannot be stolen")
	_check(sword.drop(Vector3(2, 3, 9)) and sword.get_state() == "loose", "drop")
	_check(sword.velocity == Vector3(2, 3, 0) and sword.holder_id == -1, "drop keeps the fight plane", sword.velocity)
	_check(not sword.pickup(3), "dropper is locked out")
	_check(sword.pickup(4), "others can take it at once")
	_check(sword.throw_weapon(Vector3.LEFT, 500.0) and sword.get_state() == "thrown", "throw")
	_check(is_equal_approx(sword.velocity.x, -Sword.MAX_SPEED) and sword.spin > 0, "speed is capped, tip turns forward", [sword.velocity, sword.spin])
	_check(not sword.pickup(5), "cannot catch a thrown sword")
	sword.set_physics_process(true)
	await _wait(.1)
	sword.queue_free()
	await _clear()


func _strike_case() -> void:
	var sword := _held(Vector3(0, 3, 0))
	var target := Vector3(.9, 3, 0)
	var first: Dictionary = sword.register_strike(target)
	_check(first.damage == Sword.SWING_DAMAGE and first.damage > 12, "beats a heavy fist", first)
	_check(first.knockback.x > 0 and first.knockback.y > 0, "knockback away and up", first)
	_check(first.remaining_durability == Sword.MAX_DURABILITY - 1 and not first.broke, "one wear", first)
	_check(sword.register_strike(target).damage == 0, "cooldown blocks a double hit")
	await _wait(Sword.STRIKE_COOLDOWN - .05)
	_check(sword.register_strike(target).damage == 0, "still cooling")
	await _wait(.1)
	var left: Dictionary = sword.register_strike(Vector3(-.9, 3, 0))
	_check(left.damage > 0 and left.knockback.x < 0, "mirrored knockback", left)
	for i in Sword.MAX_DURABILITY - 3:
		await _wait(.35)
		_check(not sword.register_strike(target).broke, "not yet broken", i)
	await _wait(.35)
	var breaks := [0]
	sword.shattered.connect(func(_p: Vector3) -> void: breaks[0] += 1)
	var last: Dictionary = sword.register_strike(target)
	_check(last.broke and last.remaining_durability == 0, "last strike breaks", last)
	_check(sword.is_broken() and sword.get_state() == "broken" and breaks[0] == 1, "broken once", breaks)
	_check(sword.register_strike(target).damage == 0 and not sword.pickup(2) and not sword.drop(), "broken is inert")
	_check(not sword.get_hitbox_segment().active, "broken has no hitbox")
	_check(sword.find_children("*", "RigidBody3D", true, false).size() >= 8, "toy pieces fly")
	var id := sword.get_instance_id()
	await _wait(Sword.BREAK_LIFETIME + .1)
	_check(not is_instance_id_valid(id), "despawns after the break")
	await _clear()


func _swing_case() -> void:
	for facing in [1, -1]:
		var sword := _held(Vector3(0, 3, 0), facing)
		_check(not sword.get_hitbox_segment().active, "idle blade is safe")
		_check(sword.swing() and not sword.swing(), "one swing at a time")
		var active := 0
		var lo := INF
		var hi := -INF
		var front := 0.0
		for i in roundi(.6 * hz):
			await physics_frame
			var segment: Dictionary = sword.get_hitbox_segment()
			if segment.active:
				active += 1
				var along: Vector3 = segment.end - sword.global_position
				var angle := atan2(along.y, along.x * facing)
				lo = minf(lo, angle)
				hi = maxf(hi, angle)
				front = maxf(front, along.x * facing)
		_check(absf(active / float(hz) - Sword.ACTIVE) <= 1.5 / hz, "active window", active / float(hz))
		_check(rad_to_deg(hi - lo) > 150, "wide arc", rad_to_deg(hi - lo))
		_check(front > 1.1, "reach past a fist", front)
		_check(not sword.is_swinging(), "swing ends")
		sword.queue_free()
	await _clear()


## Fastest throws and drops against thin world pieces.
func _bounds_case() -> void:
	_block(Vector3(0, -.05, 0), Vector3(40, .1, 4))
	_block(Vector3(4, 4, 0), Vector3(.05, 8, 4))
	_block(Vector3(-4, 4, 0), Vector3(.05, 8, 4))
	await _clear_frames()
	for aim: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(1, -1, 0), Vector3(-1, -3, 0),
			Vector3(1, 1, 0), Vector3(0, -1, 0), Vector3(.2, -1, 0)]:
		var sword := _held(Vector3(2.2 * signf(aim.x), 1.6, 0), 1 if aim.x >= 0 else -1)
		sword.throw_weapon(aim, Sword.MAX_SPEED)
		var low := INF
		var widest := 0.0
		var finite := true
		for i in 4 * hz:
			await physics_frame
			if sword.is_broken():
				break
			finite = finite and _finite(sword)
			low = minf(low, sword.global_position.y)
			widest = maxf(widest, absf(sword.global_position.x))
		_check(finite, "no NaN", aim)
		_check(low > 0 and widest < 4, "grip never crosses floor or wall", [aim, low, widest])
		if not sword.is_broken():
			_check(sword.is_resting() and sword.get_state() == "loose", "comes to rest", [aim, sword.velocity, sword.spin])
			_check(_lowest(sword) > -.03, "mesh rests on top of the floor", [aim, _lowest(sword)])
			_check(sword.global_position.y < .3, "lies flat", [aim, sword.global_position.y])
		sword.queue_free()
		await physics_frame
	await _clear()


func _clear_frames() -> void:
	await physics_frame
	await physics_frame


func _platform_case() -> void:
	_deck(2.0)
	await _clear_frames()
	var rising := _held(Vector3(0, .8, 0))
	rising.throw_weapon(Vector3.UP, 12.0)
	var peak := 0.0
	for i in 3 * hz:
		await physics_frame
		peak = maxf(peak, rising.global_position.y)
	_check(peak > 3.0, "rises through a one-way deck", peak)
	_check(rising.global_position.y > 2.0 and rising.is_resting(), "lands on top", rising.global_position)
	await _clear()


func _wear_case() -> void:
	_block(Vector3(3, 3, 0), Vector3(.1, 8, 4))
	await _clear_frames()
	var sword := _held(Vector3(0, 3, 0))
	var expect := Sword.MAX_DURABILITY
	for i in 3:
		if i > 0:
			sword.global_position = Vector3(0, 3, 0)
			sword.velocity = Vector3.ZERO
			await _wait(.6)
			sword.kill_y = -1000
			_check(sword.pickup(1), "pick up again", [i, sword.get_state()])
			sword.set_holder_pose(Vector3(0, 3, 0), 1)
		sword.throw_weapon(Vector3.RIGHT, 20.0)
		await _wait(.3)
		expect -= Sword.HARD_IMPACT_WEAR
		_check(sword.durability == expect, "hard wall wear", [i, sword.durability])
	_check(sword.is_broken(), "third hard impact breaks it")
	await _clear()
	_block(Vector3(3, 3, 0), Vector3(.1, 8, 4))
	await _clear_frames()
	var soft := _held(Vector3(2, 3, 0), -1)
	soft.throw_weapon(Vector3.RIGHT, 5.0)
	await _wait(.4)
	_check(soft.durability == Sword.MAX_DURABILITY and soft.get_state() == "loose", "soft bump costs nothing", soft.durability)
	await _clear()


func _thrown_strike_case() -> void:
	var sword := _held(Vector3(0, 3, 0))
	sword.throw_weapon(Vector3.RIGHT)
	await _wait(.1)
	_check(sword.get_hitbox_segment().active, "flying blade is live")
	var hit: Dictionary = sword.register_strike(sword.global_position + Vector3(.5, 0, 0))
	_check(hit.damage == Sword.THROW_DAMAGE and hit.knockback.x > 0, "thrown hit", hit)
	_check(sword.get_state() == "loose" and sword.velocity.x < 0, "deflects", sword.velocity)
	_check(sword.register_strike(Vector3.ONE).damage == 0, "one hit per throw")
	await _clear()


func _bad_input_case() -> void:
	var sword := _held(Vector3(0, 3, 0))
	var nan := Vector3(NAN, INF, 0)
	sword.set_holder_pose(nan, 1)
	_check(sword.register_strike(nan).damage == 0, "NaN target")
	_check(not sword.throw_weapon(Vector3.RIGHT, NAN) and not sword.throw_weapon(Vector3.RIGHT, -3), "bad speed")
	_check(sword.throw_weapon(nan, 10) and sword.velocity == Vector3(10, 0, 0), "bad aim uses facing", sword.velocity)
	await _wait(.1)
	sword.velocity = Vector3.ZERO
	await _wait(.6)
	sword.pickup(1)
	sword.drop(nan)
	await _wait(.5)
	_check(_finite(sword), "stays finite", [sword.global_position, sword.velocity])
	sword.kill_y = 100
	var id := sword.get_instance_id()
	await _wait(.1)
	_check(not is_instance_id_valid(id), "kill plane removes it")
	await _clear()


## One scripted flight with a wall, a floor, a swing and a strike.
func _trace() -> Array:
	_block(Vector3(0, -.5, 0), Vector3(40, 1, 4))
	_block(Vector3(3, 3, 0), Vector3(.1, 8, 4))
	await _clear_frames()
	var sword := _held(Vector3(0, 2, 0))
	var out := []
	var sample := func() -> void:
		out.append([sword.global_position, sword.rotation.z, sword.velocity, sword.spin,
				sword.durability, sword.get_state(), sword.get_hitbox_segment().active])
	sword.swing()
	for i in 12:
		await _wait(.05)
		sample.call()
	out.append(sword.register_strike(Vector3(1, 2, 0)))
	sword.throw_weapon(Vector3(1, .4, 0), 14.0)
	for i in 40:
		await _wait(.05)
		sample.call()
	await _clear()
	return out


func _same(a, b) -> bool:
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Vector3:
		return a.distance_to(b) < 1e-4
	if a is float:
		return absf(a - b) < 1e-4
	return a == b


func _run() -> void:
	var traces := []
	for rate in RATES:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await _clear_frames()
		_mesh_case()
		await _state_case()
		await _strike_case()
		await _swing_case()
		await _bounds_case()
		await _platform_case()
		await _wear_case()
		await _thrown_strike_case()
		await _bad_input_case()
		traces.append(await _trace())
	_check(traces[0].size() == 53, "trace length", traces[0].size())
	for i in mini(traces[0].size(), traces[1].size()):
		if not _same(traces[0][i], traces[1][i]):
			_check(false, "60/120 parity at sample %d" % i, [traces[0][i], traces[1][i]])
			break
	_check(_same(traces[0], traces[1]), "60 and 120 Hz traces match")
	if failures == 0:
		print("[SWORD] PASS ", checks, " checks")
	quit(1 if failures else 0)
