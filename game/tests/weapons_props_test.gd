extends SceneTree

const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const ITEMS := ["clay_pot", "gold_pot", "crate", "staff", "nunchaku", "shuriken", "fish", "noodles"]
var arena: Node3D
var fighter: ActiveRagdollFighter
var rate: int
var failed := false
var impacts := 0
var breaks := 0
var last_impulse := 0.0
var cues: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		printerr("[WEAPONS_PROPS] FAIL ", rate, " Hz ", detail)


func _wait(frames: int) -> void:
	for tick in range(frames * rate / 60):
		await physics_frame


func _run() -> void:
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "backend")
	_check_v21_assets()
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = rate
		await physics_frame
		for item in ITEMS:
			await _exercise(item)
		await _duel()
		await _staff_contact()
		await _disarm()
		await _fall()
		arena.queue_free()
		await process_frame
		print("[WEAPONS_PROPS] ", rate, " Hz complete")
	if not failed:
		print("[WEAPONS_PROPS] PASS")
	quit(1 if failed else 0)


func _solid(pos: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.position = pos
	wall.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	wall.add_child(collider)
	arena.add_child(wall)


func _setup() -> void:
	if is_instance_valid(arena):
		arena.free()
	impacts = 0
	breaks = 0
	cues.clear()
	arena = Node3D.new()
	root.add_child(arena)
	_solid(Vector3.DOWN * .25, Vector3(18, .5, 3))
	_solid(Vector3(3.2, 2, 0), Vector3(.2, 5, 2))
	fighter = FIGHTER.instantiate()
	arena.add_child(fighter)
	fighter.combat_cue.connect(func(id, _point): cues.append(id))
	await _wait(22)


func _spawn(item: String, at: Vector3) -> WeaponProp:
	var prop: WeaponProp = load("res://scenes/props/" + item + ".tscn").instantiate()
	prop.position = at
	arena.add_child(prop)
	prop.struck.connect(func(_body, _point, _speed): impacts += 1)
	prop.shattered.connect(func(_point, impulse):
		breaks += 1
		last_impulse = impulse)
	_check(prop.kind == item and prop.continuous_cd, item + " spawn")
	_check(not prop.find_children("*", "MeshInstance3D", true, false).is_empty(), item + " visual")
	return prop


func _exercise(item: String) -> void:
	await _setup()
	var prop := _spawn(item, Vector3(.78, .59, 0))
	if item == "fish":
		var material := prop.physics_material_override
		_check(prop.get_node("Model").scene_file_path == "res://assets/props/fish.glb",
				"authored fish model")
		_check(material != null and is_equal_approx(material.friction, 16.25 / 21.79)
				and is_equal_approx(material.bounce, .32), "deck slide and fish bounce")
	await _wait(23)
	_check(is_instance_valid(prop) and breaks == 0, item + " low drop")
	if not is_instance_valid(prop):
		return
	fighter.press(&"grab", Vector2.ZERO if item != "fish" else Vector2(1, -.85))
	await _wait(26)
	_check(fighter.held_prop == prop and is_instance_valid(prop.grip), item + " grab")
	if fighter.held_prop != prop:
		return
	_check(prop.global_position.distance_to(fighter._tip()) < .16, item + " hand pivot")
	_check(not prop.pickup(fighter), item + " reject second attachment")
	if item in ["staff", "nunchaku"]:
		fighter.swing_prop(Vector2(0, 1))
		await _wait(18)
		_check(absf(prop.rotation.z - PI/2) < .28, item + " swing")
		fighter.swing_prop(Vector2.RIGHT)
		await _wait(18)
		_check(absf(prop.rotation.z) < .28, item + " swing return")
		if item == "nunchaku":
			var tip: RigidBody3D = prop.get_node("FreeHandle")
			var gap := tip.to_global(Vector3.RIGHT*.295).distance_to(prop.to_global(Vector3.RIGHT*.295))
			_check(gap < .35 and absf(tip.rotation.z) > .12, "linked free handle")
	impacts = 0
	fighter.press(&"punch", Vector2.RIGHT)
	await _wait(7)
	_check(fighter.held_prop == prop, item + " wind-up")
	await _wait(3)
	_check(fighter.held_prop == null and prop.linear_velocity.x > prop.throw_speed * .8, item + " release")
	await _wait(24)
	_check(impacts > 0, item + " projectile collision")
	_check(&"grab" in cues and &"whoosh" in cues, item + " sound hooks")
	if item in ["clay_pot", "gold_pot", "crate"]:
		_check(breaks == 1 and not is_instance_valid(prop), item + " single break")
		_check(arena.find_children("*", "RigidBody3D", true, false).size() == fighter.bodies.size()+6,
				item + " six physical pieces")
		await _wait(65)
		_check(arena.find_children("*", "RigidBody3D", true, false).size() == fighter.bodies.size()+6,
				item + " debris persists")
		await _wait(45)
		_check(arena.find_children("*", "RigidBody3D", true, false).size() == fighter.bodies.size(),
				item + " debris retirement")
	elif item == "shuriken":
		_check(not is_instance_valid(prop), "star retires on impact")
	else:
		_check(is_instance_valid(prop) and prop.available(), item + " remains loose")


func _duel() -> void:
	await _setup()
	var opponent: ActiveRagdollFighter = FIGHTER.instantiate()
	opponent.position.x = 2.38
	opponent.facing = -1
	arena.add_child(opponent)
	var pot := _spawn("clay_pot", Vector3(.8, .45, 0))
	pot.contents = load("res://scenes/props/noodles.tscn")
	_check(pot.pickup(fighter) and not pot.pickup(opponent), "single owner")
	await _wait(24)
	fighter.press(&"throw", Vector2(1, -.15))
	await _wait(30)
	_check(opponent.health < 100 and fighter.health == 100, "hit opponent, exclude thrower")
	_check(breaks == 1 and &"hit" in cues, "pot contact flash")
	var food := get_first_node_in_group(WeaponProp.GROUP) as WeaponProp
	_check(food != null and food.kind == &"noodles", "pot contents")
	if food:
		fighter.health = 90
		_check(food.pickup(fighter) and food.consume() and fighter.health == 100, "eat noodles")
		await _wait(2)
		_check(not is_instance_valid(food) and fighter.held_prop == null, "consumed item cleanup")


func _staff_contact() -> void:
	await _setup()
	var prop := _spawn("staff", Vector3(.8, .45, 0))
	prop.pickup(fighter)
	fighter.swing_prop(Vector2(0, 1))
	await _wait(24)
	var opponent: ActiveRagdollFighter = FIGHTER.instantiate()
	opponent.position.x = 1.68
	opponent.facing = -1
	arena.add_child(opponent)
	await _wait(15)
	fighter.swing_prop(Vector2.RIGHT)
	await _wait(22)
	_check(opponent.health == 90 and fighter.health == 100, "one strike across multiple limbs")
	_check(prop.holder == fighter, "staff retained on impact")


func _disarm() -> void:
	await _setup()
	var prop := _spawn("nunchaku", Vector3(.8, .45, 0))
	prop.pickup(fighter)
	fighter.press(&"grab")
	await _wait(3)
	_check(prop.available() and fighter.held_prop == null, "grab button drops")
	prop.pickup(fighter)
	fighter._receive(fighter, 5, Vector3.UP * 2)
	await _wait(3)
	_check(prop.available() and not is_instance_valid(prop.grip), "disarm")


func _fall() -> void:
	await _setup()
	var pot := _spawn("gold_pot", Vector3(-2, 3, 0))
	var threshold := pot.break_impulse
	_check(not pot.shatter(threshold * .5), "under threshold")
	await _wait(46)
	_check(breaks == 1 and last_impulse >= threshold, "unheld pot breaks on floor impulse")
	_check(not is_instance_valid(pot), "falling pot removed")


func _check_v21_assets() -> void:
	var expected := {
		"staff": ["Staff"],
		"clay_pot": ["Pot"],
		"clay_shards": ["Shard0", "Shard1", "Shard2", "Shard3", "Shard4", "Shard5"],
		"gold_shards": ["Shard0", "Shard1", "Shard2", "Shard3", "Shard4", "Shard5"],
		"noodles": ["Noodles"],
		"crate": ["Panel0B", "Panel1B", "Panel2B", "Panel0A", "Panel1A", "Panel2A"],
	}
	for asset in expected:
		var packed := load("res://assets/props/" + asset + ".glb") as PackedScene
		_check(packed != null, asset + " glb loads")
		if packed == null:
			continue
		var inst := packed.instantiate()
		var names: Array[String] = []
		for child in inst.get_children():
			names.append(child.name)
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				_check(mi.mesh != null and mi.mesh.get_surface_count() > 0, asset + "/" + child.name + " mesh")
				for s in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
					_check(mat != null and mat.albedo_texture != null, asset + "/" + child.name + " mat")
					if mat != null:
						if asset in ["staff", "clay_pot", "clay_shards", "noodles", "crate"]:
							_check(mat.metallic <= 0.01, asset + " non-metallic finish")
						elif asset == "gold_shards":
							_check(mat.metallic <= 0.35, "gold_shards glossy yellow-gold finish")
				if asset in ["clay_shards", "gold_shards", "crate"]:
					var hull := mi.mesh.create_convex_shape(true, true)
					_check(hull != null and hull.points.size() >= 4, asset + "/" + child.name + " hull")
		for req in expected[asset]:
			_check(req in names, asset + " node " + req)
		inst.free()
	var closeup := (load("res://scenes/props/closeup.tscn") as PackedScene).instantiate()
	root.add_child(closeup)
	_check(closeup.find_children("*", "MeshInstance3D", true, false).size() >= 16, "closeup showcase meshes")
	closeup.free()
