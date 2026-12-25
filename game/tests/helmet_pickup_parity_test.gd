extends SceneTree
## wpn_helmet: pickup, head and body damage routing, the hit budget, pop-off
## physics and despawn. Every figure here must hold at 60 and 120 Hz.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Helmet := preload("res://scripts/props/helmet_pickup.gd")

var checks := 0
var failures := 0
var hz: int


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] expected --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_model()
	await _routing()
	await _flight()
	await _rules()
	await _fighters()
	# A script error ends a section early. Do not let that read as a pass.
	_check(checks >= 60, "every section ran", checks)
	print("[HELMET] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _ticks(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame


func _arena() -> Node3D:
	var arena := Node3D.new()
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 4)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -.5
	arena.add_child(floor_body)
	root.add_child(arena)
	return arena


func _spawn(arena: Node3D, at: Vector3) -> HelmetPickup:
	var helmet := Helmet.new()
	helmet.position = at
	arena.add_child(helmet)
	return helmet


## A helmet on a bare seat at head height.
func _worn(arena: Node3D, seat := 7001, at := Vector3(0, 1.65, 0)) -> HelmetPickup:
	var helmet := _spawn(arena, Vector3(8, .2, 0))
	_check(helmet.equip_to(seat, at), "equip bare seat")
	return helmet


func _model() -> void:
	var arena := _arena()
	var helmet := _spawn(arena, Vector3(0, 1, 0))
	var model := helmet.get_model()
	for id in ["Shell", "Liner", "RimTrim", "Band", "CrestRidge", "CrestKnob", "Visor", "Rivet0"]:
		var part := model.get_node_or_null(id) as MeshInstance3D
		_check(part != null, "mesh part", id)
		if part:
			var paint := part.material_override as StandardMaterial3D
			_check(paint != null and (id == "Liner" or paint.roughness < .35 and paint.clearcoat_enabled),
					"glossy vinyl", id)
	var shell: AABB = model.get_node("Shell").get_aabb()
	_check(absf(shell.size.x - 2 * Helmet.BRIM_RADIUS) < .01 and shell.size.x * Helmet.SIZE < .5
			and shell.end.y > .2, "shell size", shell)
	# Back-face culling hides any triangle wound the wrong way.
	for id in ["Shell", "Liner", "CrestRidge", "Visor"]:
		var arrays: Array = model.get_node(id).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var wrong := 0
		for i in range(0, v.size(), 3):
			var face := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
			if face.length() > 1e-7 and face.dot(n[i] + n[i + 1] + n[i + 2]) <= 0:
				wrong += 1
		_check(wrong == 0, "triangle winding " + id, wrong)
	arena.free()


func _routing() -> void:
	var arena := _arena()
	var helmet := _spawn(arena, Vector3(8, .2, 0))
	_check(helmet.get_state() == "loose", "spawns loose")
	var bare := helmet.absorb_hit(10, 50.0, true)
	_check(bare.passthrough_damage == 10 and bare.absorbed_damage == 0 and not bare.popped_off,
			"loose helmet guards nothing", bare)
	_check(helmet.equip_to(7001, Vector3(0, 1.65, 0)) and helmet.get_state() == "equipped", "equip")
	_check(helmet.get_model().global_position.is_equal_approx(Vector3(0, 1.65, 0)), "bare seat point")
	var body := helmet.absorb_hit(10, 5.0, false)
	_check(body == {"absorbed_damage": 0, "passthrough_damage": 10, "popped_off": false,
			"remaining_hits": 3}, "body hit passes through", body)
	var nothing := helmet.absorb_hit(0, 0.0, true)
	_check(nothing.remaining_hits == 3, "empty hit keeps the budget", nothing)
	var first := helmet.absorb_hit(10, 5.0, true)
	_check(first == {"absorbed_damage": 5, "passthrough_damage": 5, "popped_off": false,
			"remaining_hits": 2}, "first head hit", first)
	var odd := helmet.absorb_hit(7, 5.0, true)
	_check(odd.absorbed_damage == 4 and odd.passthrough_damage == 3 and odd.remaining_hits == 1,
			"odd damage rounds to the shell", odd)
	var last := helmet.absorb_hit(10, 5.0, true)
	_check(last.absorbed_damage == 5 and last.popped_off and last.remaining_hits == 0,
			"third hit breaks it", last)
	_check(helmet.get_state() == "popped", "popped state")
	var after := helmet.absorb_hit(10, 5.0, true)
	_check(after.passthrough_damage == 10 and after.absorbed_damage == 0, "no armor after pop", after)
	_check(not helmet.can_be_picked_up() and not helmet.equip_to(7002, Vector3.ZERO), "broken stays off")

	for blow: Array in [[20, 2.0, true, 10, 2], [6, 18.0, true, 3, 2], [8, 30.0, false, 0, 3]]:
		var other := _worn(arena)
		var hit := other.absorb_hit(blow[0], blow[1], blow[2])
		_check(hit.popped_off and hit.absorbed_damage == blow[3] and hit.remaining_hits == blow[4]
				and hit.passthrough_damage == blow[0] - blow[3], "heavy blow knocks loose", [blow, hit])
		_check(other.can_be_picked_up(), "knocked loose is reusable", blow)
		other.free()
	await physics_frame
	arena.free()


func _flight() -> void:
	var arena := _arena()
	var helmet := _worn(arena)
	await physics_frame
	var cues := [0]
	helmet.combat_cue.connect(func(_kind: StringName, _point: Vector3) -> void: cues[0] += 1)
	helmet.pop_off(Vector3(3, 0, 0))
	_check(helmet.linear_velocity.y > 5 and helmet.linear_velocity.x > 1, "launch up and away",
			helmet.linear_velocity)
	_check(helmet.angular_velocity.z < -10, "comedic spin", helmet.angular_velocity)
	var peak := 0.0
	var spun := 0.0
	var turn := helmet.rotation.z
	var landed_at := -1.0
	var rebound := 0.0
	var settled_at := -1.0
	var lowest := 9.0
	var ticks := 0
	var shrink := 1.0
	while is_instance_valid(helmet) and not helmet.is_queued_for_deletion() and ticks < 10 * hz:
		await physics_frame
		ticks += 1
		if not is_instance_valid(helmet) or helmet.is_queued_for_deletion():
			break
		var t := float(ticks) / hz
		peak = maxf(peak, helmet.position.y)
		spun += absf(angle_difference(turn, helmet.rotation.z))
		turn = helmet.rotation.z
		lowest = minf(lowest, helmet.position.y)
		if landed_at < 0 and t > .2 and helmet.linear_velocity.y > 0:
			landed_at = t
		if landed_at > 0:
			rebound = maxf(rebound, helmet.linear_velocity.y)
		if settled_at < 0 and helmet.get_state() == "settled":
			settled_at = t
		_check_quiet(absf(helmet.position.z) < .001, "stays in the fighting plane", helmet.position)
		shrink = minf(shrink, helmet.get_model().scale.x)
	var lifetime := float(ticks) / hz
	print("[HELMET] %d Hz peak=%.3f spun=%.2f bounce=%.3f@%.3f settled=%.3f low=%.3f life=%.3f" % [
			hz, peak, spun, rebound, landed_at, settled_at, lowest, lifetime])
	# Rise from the seat is v^2 / 2g, about .75 m.
	_check(peak > 2.25 and peak < 2.5, "peak height", peak)
	_check(spun > TAU, "tumbles at least one turn", spun)
	_check(rebound > .8, "bounces off the floor", rebound)
	_check(settled_at > 0 and settled_at < 4.5, "settles", settled_at)
	_check(lowest > -.02, "never sinks through the floor", lowest)
	_check(absf(lifetime - Helmet.LIFETIME) <= 2.0 / hz + .001, "despawn at lifetime", lifetime)
	_check(shrink < .1, "shrinks away", shrink)
	_check(cues[0] >= 2, "plastic clacks", cues[0])
	await process_frame
	_check(not is_instance_valid(helmet) and get_nodes_in_group(Helmet.GROUP).is_empty(),
			"freed after despawn")

	# It comes to rest still, on the floor, the same at both rates.
	var rest := _worn(arena)
	rest.pop_off(Vector3(-3, 0, 0))
	await _ticks(4.5)
	var held := rest.position
	await _ticks(.5)
	_check(rest.get_state() == "settled" and rest.position.distance_to(held) < .005
			and rest.linear_velocity.length() < .05, "clean rest", [rest.position, held])
	_check(rest.position.y > -.02 and rest.position.y < .35 and rest.position.x < -.5,
			"rests on the floor behind the blow", rest.position)
	arena.free()

	# Every blow strength and direction ends rim-down.
	arena = _arena()
	var thrown: Array[HelmetPickup] = []
	for i in 8:
		var one := _spawn(arena, Vector3(8, .2, 0))
		one.equip_to(8000 + i, Vector3(i * 1.5 - 6, 1.65, 0))
		one.pop_off(Vector3([-12, -7, -3, -.5, .5, 3, 7, 12][i], 0, 0))
		thrown.append(one)
	await _ticks(4.5)
	for one in thrown:
		_check(one.get_state() == "settled" and absf(one.rotation.z) < .2 and one.position.y < .1
				and one.position.y > -.02, "settles rim-down", [one.rotation.z, one.position, one.get_state()])
	arena.free()


var _quiet_failed: Dictionary[String, bool] = {}


func _check_quiet(ok: bool, label: String, detail = null) -> void:
	if not ok and not _quiet_failed.has(label):
		_quiet_failed[label] = true
		_check(false, label, detail)


func _rules() -> void:
	var arena := _arena()
	var fresh := _spawn(arena, Vector3(4, 1, 0))
	await _ticks(Helmet.LIFETIME + 1.0)
	_check(is_instance_valid(fresh) and fresh.get_state() == "loose" and fresh.position.y < .35
			and fresh.position.y > -.02, "a fresh drop falls and waits", fresh.position)
	fresh.free()

	var helmet := _worn(arena)
	var spare := _spawn(arena, Vector3(5, .2, 0))
	_check(not spare.equip_to(7001, Vector3.ZERO), "one helmet per head")
	_check(not helmet.equip_to(7002, Vector3.ZERO), "worn helmet cannot be taken")
	helmet.absorb_hit(10, 2.0, true)
	helmet.pop_off(Vector3(2, 0, 0))
	_check(not helmet.equip_to(7001, Vector3.ZERO), "regrab lockout")
	await _ticks(Helmet.REGRAB_LOCKOUT + .05)
	_check(helmet.equip_to(7001, Vector3(0, 1.65, 0)) and helmet.remaining_hits == 2,
			"regrab keeps the damage")
	await _ticks(Helmet.LIFETIME + .5)
	_check(is_instance_valid(helmet) and helmet.get_state() == "equipped", "pickup cancels despawn")
	arena.free()


func _fighters() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	await _ticks(.5)
	var f: ActiveRagdollFighter = arena.fighters[0]
	var head: RigidBody3D = f.bodies.Head
	var helmet := Helmet.new()
	arena.add_child(helmet)
	helmet.global_position = f.bodies.ShinL.global_position + Vector3(3, 0, 0)
	_check(not helmet.try_pickup(f), "out of reach")
	helmet.queue_free()
	helmet = Helmet.new()
	helmet.position = arena.to_local(Vector3(f.pelvis.global_position.x, f.pelvis.global_position.y, 0))
	arena.add_child(helmet)
	_check(helmet.try_pickup(f) and helmet.holder_id == f.get_instance_id(), "pickup in reach")
	var model := helmet.get_model()
	var rig_head: Node3D = f.get_node("FighterP1/Pelvis/Torso/Head")
	_check(rig_head.is_ancestor_of(model), "worn on the visible head", model.get_parent())
	var hat: Node3D = rig_head.find_child("BellHat", true, false)
	_check(hat != null and not hat.visible, "helmet replaces the hat")
	var face: MeshInstance3D = rig_head.find_child("PaintedFace", true, false)
	var seat := model.position
	var health := f.health
	var moved := 0.0
	var start := head.global_position
	f.receive_hit(arena.fighters[1], 5, Vector3(3, 0, 0), false)
	for i in hz:
		await physics_frame
		moved = maxf(moved, head.global_position.distance_to(start))
		var crown: AABB = face.global_transform * face.get_aabb()
		_check_quiet(model.position.is_equal_approx(seat), "seated on the head", model.position)
		_check_quiet(model.global_position.distance_to(crown.get_center()) < .2, "stays at the face",
				model.global_position - crown.get_center())
		_check_quiet(model.global_basis.x.dot(rig_head.global_basis.z) > .95, "visor faces forward")
		_check_quiet(helmet.global_position.distance_to(model.global_position) < .25, "body tracks model")
	_check(moved > .02, "the head moved during the follow check", moved)
	var hit := helmet.absorb_hit(10, 4.0, true)
	_check(hit.passthrough_damage == 5 and f.health == health - 5, "module leaves health to the caller", hit)

	# A knockout throws the helmet off.
	f.health = 0
	await physics_frame
	await physics_frame
	_check(helmet.get_state() == "popped" and model.get_parent() == helmet and hat.visible,
			"KO pops it off and the hat returns", [helmet.get_state(), hat.visible])

	# A freed wearer must not take the helmet's model along.
	var other := Node3D.new()
	other.position = Vector3(0, 1.6, 0)
	arena.add_child(other)
	var second := Helmet.new()
	arena.add_child(second)
	_check(second.equip_to(other.get_instance_id(), Vector3.ZERO), "equip a plain node")
	other.free()
	await physics_frame
	await physics_frame
	_check(second.get_state() == "popped" and is_instance_valid(second.get_model())
			and second.get_model().get_parent() == second, "survives a freed wearer", second.get_state())

	# A freed helmet leaves no model on the head.
	f.health = 100
	var third := Helmet.new()
	arena.add_child(third)
	third.equip_to(f.get_instance_id(), Vector3.ZERO)
	_check(not hat.visible, "hat hidden again")
	third.free()
	await process_frame
	await process_frame
	_check(rig_head.find_child("HelmetModel", true, false) == null and hat.visible,
			"no orphan model, hat restored")
	arena.free()
