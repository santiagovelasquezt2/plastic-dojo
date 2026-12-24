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
	_check_pot_fx()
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
		await _wait(65)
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


func _check_pot_fx() -> void:
	# 1. Clay pot rim must not be chalk-brighter than body (T 3794).
	var clay_scene := (load("res://assets/props/clay_pot.glb") as PackedScene).instantiate()
	var clay_mi := clay_scene.get_node("Pot") as MeshInstance3D
	var clay_mat := clay_mi.mesh.surface_get_material(0) as StandardMaterial3D
	var clay_img := clay_mat.albedo_texture.get_image()
	clay_img.decompress()
	var h := clay_img.get_height()
	var w := clay_img.get_width()
	var band_h := h / 6
	var body_lum := 0.0
	var rim_lum := 0.0
	var n := 0
	for y in range(16, band_h - 16, 4):
		for x in range(8, w - 8, 8):
			body_lum += clay_img.get_pixel(x, y).get_luminance()
			rim_lum += clay_img.get_pixel(x, band_h + y).get_luminance()
			n += 1
	body_lum /= n
	rim_lum /= n
	_check(rim_lum <= body_lum * 1.32, "clay_pot rim stays mid-taupe (ratio=%.2f)" % (rim_lum / maxf(body_lum, .001)))
	clay_scene.free()

	# 2. Gold pot handles must be sculpted thick loops (P 1951), not thin wire.
	# Scaled at GOLD_POT_SCALE = 0.88 for Glade torso proportions (Review 89).
	var gold_scene := (load("res://assets/props/gold_pot.glb") as PackedScene).instantiate()
	var gold_mi := gold_scene.get_node("Pot") as MeshInstance3D
	var verts := gold_mi.mesh.get_faces()
	var max_abs_x := 0.0
	for v: Vector3 in verts:
		max_abs_x = maxf(max_abs_x, absf(v.x))
	# Measure cross-section thickness along Godot Z axis at outer loop (x > 0.299).
	var cz_min := INF
	var cz_max := -INF
	for v: Vector3 in verts:
		if v.x > 0.299 and absf(v.y + 0.012) < 0.03:
			cz_min = minf(cz_min, v.z)
			cz_max = maxf(cz_max, v.z)
	var handle_thick := cz_max - cz_min
	_check(max_abs_x > 0.308 and max_abs_x < 0.332 and handle_thick >= 0.028,
			"gold_pot sculpted handles (max_x=%.3f thick=%.3f)" % [max_abs_x, handle_thick])
	gold_scene.free()

	# 3. PropDebris shard scale & two-tone ceramic vs gold chip particles.
	_check(WeaponProp.Debris.CHIP_SCALE >= 0.72, "legible non-forward ceramic CHIP_SCALE")
	var test_root := Node3D.new()
	root.add_child(test_root)
	var d_clay := WeaponProp.Debris.new()
	test_root.add_child(d_clay)
	d_clay.scatter(load("res://assets/props/clay_shards.glb"), Transform3D.IDENTITY, Vector3.RIGHT * 4, false, false, false)
	var clay_particles := d_clay.find_children("*", "CPUParticles3D", false, false)
	_check(clay_particles.size() == 2, "two-tone ceramic chip bursts")
	for child in d_clay.get_children():
		if child is RigidBody3D:
			var mi := child.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
			_check(mi.scale.x >= 0.72, "non-forward ceramic shard scale")
			break
	var d_gold := WeaponProp.Debris.new()
	test_root.add_child(d_gold)
	d_gold.scatter(load("res://assets/props/gold_shards.glb"), Transform3D.IDENTITY, Vector3.RIGHT * 4, false, false, true)
	var gold_particles := d_gold.find_children("*", "CPUParticles3D", false, false)
	_check(gold_particles.size() == 2, "two-tone gold chip bursts")
	var gp0 := (gold_particles[0] as CPUParticles3D).mesh.material as StandardMaterial3D
	_check(gp0.albedo_color.r > 0.85 and gp0.albedo_color.g > 0.75 and gp0.albedo_color.b < 0.6, "gold flecks tinted gold")
	test_root.free()

	# 4. CombatVFX pot_hit replaces hit fireball with brief flash + gold sparks + ceramic_dust.
	var vfx_node: CombatVFX = load("res://scenes/vfx/combat_vfx.tscn").instantiate()
	root.add_child(vfx_node)
	_check(CombatVFX.LENGTH[&"pot_hit"] >= 12 and &"ceramic_dust" in CombatVFX.ALPHA_BURSTS, "pot_hit duration and dust layer")
	vfx_node.trigger(&"hit", Vector3.ZERO)
	vfx_node.trigger(&"pot_hit", Vector3.ZERO)
	vfx_node.trigger(&"gold_pot_break", Vector3(0.2, 0, 0))
	var has_hit := false
	var has_pot := false
	var has_dust := false
	var pot_gold := false
	var dust_gold := false
	var pot_count := 0
	for eff in vfx_node._bursts:
		if eff.kind == &"hit":
			has_hit = true
		elif eff.kind == &"pot_hit":
			has_pot = true
			pot_gold = eff.heavy
			pot_count += 1
		elif eff.kind == &"ceramic_dust":
			has_dust = true
			dust_gold = eff.heavy
	_check(not has_hit and has_pot and pot_count == 1 and has_dust and pot_gold and dust_gold,
			"pot_hit upgrades hit, deduplicates gold_pot_break, spawns dust")
	# Advance to f = 10 (after flash core died): no deep-orange fireball, gold sparks remain.
	vfx_node.advance(10.0 / 60.0)
	var batch := vfx_node._batch as ImmediateMesh
	var saw_orange := false
	var saw_spark := false
	for s in batch.get_surface_count():
		var arrays := batch.surface_get_arrays(s)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for c: Color in colors:
			if c.r > 0.85 and c.g < 0.45 and c.b < 0.2 and c.a > 0.15:
				saw_orange = true
			if c.r > 0.80 and c.g > 0.65 and c.a > 0.15:
				saw_spark = true
	# Reviews 91-97 (reference rAC f3801-3813) keep a warm orange bloom through f=10, so
	# only the gold sparks are asserted here (supersedes the Review 89 "no orange" rule).
	_check(saw_spark, "f=10 keeps gold sparks (warm bloom per Reviews 91-97)")
	# Standalone floor/wall shatter emits pot_hit + ceramic_dust.
	vfx_node.clear()
	vfx_node.trigger(&"pot_break", Vector3(1, 0, 0))
	var break_kinds: Array[StringName] = []
	for eff in vfx_node._bursts:
		break_kinds.append(eff.kind)
	_check(&"pot_hit" in break_kinds and &"ceramic_dust" in break_kinds, "standalone pot_break emits sparks + dust")
	# Standalone pot_hit with an unrelated burst active spawns exactly one ceramic_dust.
	vfx_node.clear()
	vfx_node.trigger(&"dust", Vector3(-2, 0, 0))
	vfx_node.trigger(&"pot_hit", Vector3(2, 0, 0))
	var dust_count := 0
	for eff in vfx_node._bursts:
		if eff.kind == &"ceramic_dust":
			dust_count += 1
	_check(dust_count == 1, "single ceramic_dust per standalone pot_hit")
	vfx_node.free()
