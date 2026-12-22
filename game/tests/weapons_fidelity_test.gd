extends SceneTree
## Weapons & Throwables fidelity test (60 Hz and 120 Hz).
## Run:
##   ./play.sh --headless --fixed-fps 60 --script res://tests/weapons_fidelity_test.gd
##   ./play.sh --headless --fixed-fps 120 --script res://tests/weapons_fidelity_test.gd

var failures: int = 0
var checks: int = 0
var arena_room: Node3D = null


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[WEAPONS] FAIL: ", label)


func _dt() -> float:
	return 1.0 / float(maxi(Engine.physics_ticks_per_second, 60))


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _wait_seconds(seconds: float) -> void:
	var ticks: int = maxi(1, int(ceil(seconds / _dt())))
	await _step_frames(ticks)


func _run() -> void:
	seed(2026)
	var stage: Node = preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
	root.add_child(stage)
	arena_room = Node3D.new()
	arena_room.name = "WeaponsTestRoom"
	root.add_child(arena_room)
	await _step_frames(2)

	await _test_distinct_profiles()
	await _test_nunchaku_whip_and_multihit()
	await _test_staff_heavy_swing_and_clatter_roll()
	await _test_shuriken_flight_ricochet_and_hit()
	await _test_container_shatter_shards_and_loot()
	await _test_pickup_idle_bob_pop_and_consume()

	if failures == 0:
		print("[PASS] weapons_fidelity_test (%d checks at %d Hz)" % [checks, Engine.physics_ticks_per_second])
	else:
		printerr("[FAIL] weapons_fidelity_test (%d/%d failed at %d Hz)" % [failures, checks, Engine.physics_ticks_per_second])
	quit(1 if failures > 0 else 0)


func _clear_room() -> void:
	for child in arena_room.get_children():
		arena_room.remove_child(child)
		child.queue_free()
	await _step_frames(2)


func _test_distinct_profiles() -> void:
	var staff := preload("res://scenes/weapons/staff.tscn").instantiate() as StaffWeapon
	var nunchaku := preload("res://scenes/weapons/nunchaku.tscn").instantiate() as NunchakuWeapon
	var shuriken := preload("res://scenes/weapons/shuriken.tscn").instantiate() as ShurikenWeapon
	staff.position = Vector3(-4.0, 2.5, 0.0)
	nunchaku.position = Vector3(0.0, 2.5, 0.0)
	shuriken.position = Vector3(4.0, 2.5, 0.0)
	arena_room.add_child(staff)
	arena_room.add_child(nunchaku)
	arena_room.add_child(shuriken)
	await _step_frames(3)

	# Reach ordering: Bo Staff > Nunchaku > Shuriken
	_check(staff.effective_reach > nunchaku.effective_reach, "Staff reach exceeds Nunchaku reach")
	_check(nunchaku.effective_reach > shuriken.effective_reach, "Nunchaku reach exceeds Shuriken reach")
	_check(staff.effective_reach >= 1.65, "Staff has long sweeping reach (>= 1.65 m)")

	# Knockback ordering: Bo Staff > Nunchaku > Shuriken
	_check(staff.knockback_force > nunchaku.knockback_force, "Staff knockback exceeds Nunchaku knockback")
	_check(nunchaku.knockback_force > shuriken.knockback_force, "Nunchaku knockback exceeds Shuriken knockback")

	# Multi-hit cooldown profile: Nunchaku significantly crisper than Staff
	_check(nunchaku.hit_cooldown_duration < staff.hit_cooldown_duration * 0.6, "Nunchaku hit cooldown supports rapid multi-hit")

	# Throw angular spin profiles: Shuriken > Nunchaku > Staff
	staff.on_thrown(null, Vector3(16.0, 2.0, 0.0))
	nunchaku.on_thrown(null, Vector3(16.0, 2.0, 0.0))
	var proj := ShurikenWeapon.new()
	proj.is_projectile = true
	arena_room.add_child(proj)
	proj.launch_as_projectile(null, Vector2.RIGHT, Vector3(4.0, 2.5, 0.0))

	var staff_spin: float = absf(staff.angular_velocity.z)
	var nunchaku_spin: float = absf(nunchaku.angular_velocity.z)
	var handle_b_spin: float = absf(nunchaku.handle_b.angular_velocity.z) if is_instance_valid(nunchaku.handle_b) else 0.0
	var shuriken_spin: float = absf(proj.angular_velocity.z)
	_check(nunchaku_spin > staff_spin * 2.0, "Thrown Nunchaku angular spin is >2x Staff spin")
	_check(handle_b_spin >= 30.0, "Thrown Nunchaku Handle B spins rapidly (>= 30 rad/s)")
	_check(shuriken_spin > nunchaku_spin and shuriken_spin >= 38.0, "Shuriken projectile spins fastest (>= 38 rad/s)")

	await _clear_room()


func _test_nunchaku_whip_and_multihit() -> void:
	var attacker := RagdollFighter.new()
	var victim := RagdollFighter.new()
	attacker.setup(0, Color.ORANGE, Vector3(-2.5, 1.3, 0.0))
	victim.setup(1, Color.CYAN, Vector3(2.5, 1.3, 0.0))
	arena_room.add_child(attacker)
	arena_room.add_child(victim)
	await _wait_seconds(1.5) # Let fighters settle and spawn invuln clear.

	var nunchaku := preload("res://scenes/weapons/nunchaku.tscn").instantiate() as NunchakuWeapon
	nunchaku.position = attacker.get_focus_position() + Vector3(0.5, 0.2, 0.0)
	arena_room.add_child(nunchaku)
	await _step_frames(3)

	nunchaku.on_picked_up(attacker, attacker._lower_arm_r)
	var peak_handle_b_speed: float = 0.0
	var max_z_drift: float = 0.0
	var sweep_ticks: int = maxi(12, int(round(0.32 / _dt())))
	for i in range(sweep_ticks):
		var angle: float = lerpf(-0.9, 2.3, float(i) / float(sweep_ticks))
		var stick := Vector2(cos(angle), sin(angle))
		nunchaku.apply_swing_input(stick, attacker._get_right_hand_tip(), 1.0, _dt())
		await physics_frame
		if is_instance_valid(nunchaku.handle_b):
			peak_handle_b_speed = maxf(peak_handle_b_speed, nunchaku.handle_b.linear_velocity.length() + absf(nunchaku.handle_b.angular_velocity.z) * 0.35)
			max_z_drift = maxf(max_z_drift, absf(nunchaku.handle_b.global_position.z))

	_check(peak_handle_b_speed >= 4.0, "Nunchaku whip swing accelerates Handle B briskly (peak=%.2f)" % peak_handle_b_speed)
	_check(max_z_drift < 0.03, "Nunchaku Handle B stays planar on Z=0 during whip")

	# Rapid multi-hit verification: Handle A hit, same-frame duplicate rejected, Handle B hit 0.06s later lands.
	var hp_start: float = victim.health
	nunchaku.linear_velocity = Vector3(8.5, 0.0, 0.0)
	nunchaku._on_body_entered(victim._torso)
	var hp_after_a: float = victim.health
	# Immediate same-frame Handle B contact should be guarded.
	nunchaku.handle_b.linear_velocity = Vector3(8.5, 0.0, 0.0)
	nunchaku._on_handle_b_body_entered(victim._torso)
	var hp_same_frame: float = victim.health
	_check(hp_after_a < hp_start, "Nunchaku Handle A registers crisp hit")
	_check(is_equal_approx(hp_same_frame, hp_after_a), "Nunchaku guards same-frame double contact")

	# Advance past MULTI_HIT_WINDOW_GUARD (0.045s) -> Handle B rapid follow-up lands!
	await _wait_seconds(0.065)
	nunchaku.handle_b.linear_velocity = Vector3(8.5, 0.0, 0.0)
	nunchaku._on_handle_b_body_entered(victim._torso)
	var hp_after_b: float = victim.health
	_check(hp_after_b < hp_after_a, "Nunchaku Handle B registers rapid multi-hit follow-up (%.1f -> %.1f -> %.1f)" % [hp_start, hp_after_a, hp_after_b])

	await _clear_room()


func _test_staff_heavy_swing_and_clatter_roll() -> void:
	var attacker := RagdollFighter.new()
	var victim := RagdollFighter.new()
	attacker.setup(0, Color.RED, Vector3(-2.0, 1.3, 0.0))
	victim.setup(1, Color.BLUE, Vector3(0.4, 1.3, 0.0))
	arena_room.add_child(attacker)
	arena_room.add_child(victim)
	await _wait_seconds(1.5)

	var staff := preload("res://scenes/weapons/staff.tscn").instantiate() as StaffWeapon
	staff.position = Vector3(-0.6, 1.4, 0.0)
	arena_room.add_child(staff)
	await _step_frames(2)

	staff.on_picked_up(attacker, attacker._lower_arm_r)
	staff.angular_velocity = Vector3(0.0, 0.0, -7.2)
	staff.linear_velocity = Vector3(6.5, 0.0, 0.0)
	var impact_speed: float = staff._compute_impact_speed()
	var heavy_kb: Vector3 = staff.compute_hit_knockback(victim.get_focus_position(), impact_speed, staff.global_position)
	_check(staff.is_heavy_swing(impact_speed), "Fast Bo Staff swing qualifies as heavy swing")
	_check(absf(heavy_kb.x) >= 18.0 and absf(heavy_kb.x) > absf(heavy_kb.y) * 2.0, "Heavy Bo Staff swing delivers big horizontal knockback (kb=%s)" % [heavy_kb])

	var hp_before: float = victim.health
	staff._on_body_entered(victim._torso)
	_check(victim.health < hp_before and victim.is_stunned(), "Heavy Bo Staff swing damages and knocks down target")

	# Clattering roll when dropped onto clear dojo floor (remove fighters first so it lands cleanly on deck).
	attacker.queue_free()
	victim.queue_free()
	await _step_frames(2)
	var drop_sfx: Array[String] = []
	staff.sfx_event.connect(func(ev: String, _p: Vector3) -> void: drop_sfx.append(ev))
	staff.global_position = Vector3(-2.5, 1.8, 0.0)
	staff.rotation = Vector3(0.0, 0.0, -1.25)
	staff.linear_velocity = Vector3.ZERO
	staff.angular_velocity = Vector3.ZERO
	staff.on_dropped(Vector3.ZERO)
	var start_x: float = staff.global_position.x
	await _wait_seconds(1.2)
	var roll_dist: float = absf(staff.global_position.x - start_x)
	_check(drop_sfx.has("plastic_clack"), "Dropped Bo Staff emits plastic_clack clatter SFX")
	_check(roll_dist > 0.15, "Dropped Bo Staff rolls horizontally on deck (dist=%.2f m)" % roll_dist)
	_check(absf(staff.global_basis.y.y) <= 0.15 and absf(staff.global_position.y) < 0.35, "Dropped Bo Staff settles horizontally on deck (yy=%.3f y=%.3f)" % [staff.global_basis.y.y, staff.global_position.y])

	await _clear_room()


func _test_shuriken_flight_ricochet_and_hit() -> void:
	# 1. Wall ricochet + spark feedback
	var wall := StaticBody3D.new()
	wall.collision_layer = WeaponBase.LAYER_WORLD
	wall.position = Vector3(3.2, 1.6, 0.0)
	var wall_col := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.4, 3.0, 2.0)
	wall_col.shape = wall_box
	wall.add_child(wall_col)
	arena_room.add_child(wall)

	var star := ShurikenWeapon.new()
	star.is_projectile = true
	arena_room.add_child(star)
	var ricochet_info := {"count": 0, "rebound_vx": 0.0}
	var wall_sfx: Array[String] = []
	star.ricocheted.connect(func(_pos: Vector3, _n: Vector3) -> void:
		ricochet_info["count"] = int(ricochet_info["count"]) + 1
		ricochet_info["rebound_vx"] = star.linear_velocity.x
	)
	star.sfx_event.connect(func(ev: String, _p: Vector3) -> void: wall_sfx.append(ev))
	star.launch_as_projectile(null, Vector2(1.0, 0.05), Vector3(0.0, 1.6, 0.0))

	var min_flight_spin: float = INF
	var saw_spark: bool = false
	var saw_rebound_x: bool = false
	var total_ticks: int = int(ceil(0.65 / _dt()))
	for _i in range(total_ticks):
		await physics_frame
		if is_instance_valid(star) and not star.is_queued_for_deletion():
			if int(ricochet_info["count"]) == 0:
				min_flight_spin = minf(min_flight_spin, absf(star.angular_velocity.z))
			elif star.linear_velocity.x < -1.0:
				saw_rebound_x = true
		if not get_nodes_in_group("shuriken_sparks").is_empty():
			saw_spark = true

	_check(min_flight_spin >= 11.5, "Shuriken maintains high spin in aerodynamic flight (min=%.1f)" % min_flight_spin)
	_check(int(ricochet_info["count"]) >= 1 and (saw_rebound_x or float(ricochet_info["rebound_vx"]) < -1.0), "Shuriken ricochets cleanly off wall (events=%d rebound_vx=%.2f saw=%s)" % [int(ricochet_info["count"]), float(ricochet_info["rebound_vx"]), saw_rebound_x])
	_check(saw_spark and wall_sfx.has("plastic_clack"), "Shuriken wall hit produces spark burst and plastic_clack SFX")

	await _wait_seconds(0.35)
	_check(get_nodes_in_group("shuriken_sparks").is_empty(), "Shuriken sparks auto-free cleanly")

	# 2. Reliable hit registration on a fighter across arena distance
	wall.queue_free()
	await _step_frames(2)
	var thrower := RagdollFighter.new()
	var target := RagdollFighter.new()
	thrower.setup(0, Color.GREEN, Vector3(-3.0, 1.3, 0.0))
	target.setup(1, Color.PURPLE, Vector3(0.5, 1.3, 0.0))
	arena_room.add_child(thrower)
	arena_room.add_child(target)
	await _wait_seconds(1.5)

	var star_hit := ShurikenWeapon.new()
	star_hit.is_projectile = true
	arena_room.add_child(star_hit)
	var aim_vec: Vector3 = target.get_focus_position() - (thrower.get_focus_position() + Vector3(0.5, 0.0, 0.0))
	star_hit.launch_as_projectile(thrower, Vector2(aim_vec.x, aim_vec.y).normalized(), thrower.get_focus_position() + Vector3(0.5, 0.0, 0.0))
	await _wait_seconds(0.45)
	_check(is_equal_approx(target.health, 90.0), "Shuriken reliably hits fighter for exact 10 damage (hp=%.1f)" % target.health)
	_check(not is_instance_valid(star_hit), "Shuriken frees itself after registering fighter hit")

	await _clear_room()


func _test_container_shatter_shards_and_loot() -> void:
	for kind in ["clay_pot", "weapon_crate"]:
		var scene_path: String = "res://scenes/weapons/%s.tscn" % kind
		var container := (load(scene_path) as PackedScene).instantiate() as ContainerProp
		container.position = Vector3(0.0, 1.2, 0.0)
		arena_room.add_child(container)
		await _step_frames(2)

		var sfx_list: Array[String] = []
		var debris_ref: Array[Node3D] = []
		container.sfx_event.connect(func(ev: String, _p: Vector3) -> void: sfx_list.append(ev))
		container.shattered.connect(func(d: Node3D) -> void: debris_ref.append(d))

		container.receive_weapon_hit(50.0, Vector3(3.0, 1.0, 0.0), null)
		await _step_frames(2)

		var expected_sfx: String = "crate_break" if kind == "weapon_crate" else "pot_shatter"
		_check(sfx_list.has(expected_sfx), "%s emits %s SFX on shatter" % [kind, expected_sfx])
		_check(not is_instance_valid(container), "%s frees itself on shatter" % kind)
		_check(debris_ref.size() == 1 and is_instance_valid(debris_ref[0]), "%s spawns ContainerDebris node" % kind)

		var debris: Node3D = debris_ref[0] if debris_ref.size() > 0 else null
		var shard_count: int = 0
		var initial_rots: Array[Vector3] = []
		var initial_vy: Array[float] = []
		if debris != null and is_instance_valid(debris):
			for child in debris.get_children():
				if child is MeshInstance3D:
					shard_count += 1
					initial_rots.append((child as MeshInstance3D).rotation)
			if "velocities" in debris:
				for v in debris.get("velocities"):
					initial_vy.append((v as Vector3).y)
		_check(shard_count >= 4 and shard_count <= 6, "%s spawns 4-6 shard meshes (got %d)" % [kind, shard_count])

		# Loot dropped cleanly without physics jitter
		var loot_nodes: Array[Node] = get_nodes_in_group("weapons")
		_check(loot_nodes.size() == 1, "%s drops exactly one loot item (got %d)" % [kind, loot_nodes.size()])
		if loot_nodes.size() == 1 and loot_nodes[0] is RigidBody3D:
			var loot_rb := loot_nodes[0] as RigidBody3D
			_check(absf(loot_rb.global_position.z) < 0.02 and loot_rb.linear_velocity.is_finite() and loot_rb.linear_velocity.length() < 15.0, "%s loot drops cleanly on Z=0 without jitter" % kind)

		# Step 0.25s and verify gravity + spin acted on shards
		await _wait_seconds(0.25)
		var spun_count: int = 0
		var gravity_acted: bool = false
		if debris != null and is_instance_valid(debris):
			var idx: int = 0
			for child in debris.get_children():
				if child is MeshInstance3D:
					if (child as MeshInstance3D).rotation.distance_to(initial_rots[idx]) > 0.2:
						spun_count += 1
					idx += 1
			if "velocities" in debris and initial_vy.size() > 0:
				var cur_vels: Array = debris.get("velocities")
				if (cur_vels[0] as Vector3).y < initial_vy[0] - 2.0:
					gravity_acted = true
		_check(spun_count == shard_count and gravity_acted, "%s shards animate with gravity and spin" % kind)

		# Wait past ~1.2s lifetime and verify auto-free
		await _wait_seconds(1.15)
		_check(not is_instance_valid(debris) and get_nodes_in_group("container_debris").is_empty(), "%s shards auto-free after ~1.2s" % kind)

		await _clear_room()


func _test_pickup_idle_bob_pop_and_consume() -> void:
	var noodle := preload("res://scenes/weapons/noodle_box.tscn").instantiate() as PickupItem
	var idol := preload("res://scenes/weapons/chi_idol.tscn").instantiate() as PickupItem
	noodle.position = Vector3(-2.0, 0.5, 0.0)
	idol.position = Vector3(2.0, 0.5, 0.0)
	arena_room.add_child(noodle)
	arena_room.add_child(idol)
	await _step_frames(2)

	# Measure playful bobbing + spinning toy idle animation over 0.65s
	var noodle_min_y: float = INF
	var noodle_max_y: float = -INF
	var idol_min_y: float = INF
	var idol_max_y: float = -INF
	var noodle_start_rot_y: float = noodle._visual_root.rotation.y
	var idol_start_rot_y: float = idol._visual_root.rotation.y
	var noodle_rot_accum: float = 0.0
	var idol_rot_accum: float = 0.0
	var prev_n_rot: float = noodle_start_rot_y
	var prev_i_rot: float = idol_start_rot_y

	var sample_ticks: int = int(ceil(0.65 / _dt()))
	for _i in range(sample_ticks):
		await physics_frame
		noodle_min_y = minf(noodle_min_y, noodle._visual_root.position.y)
		noodle_max_y = maxf(noodle_max_y, noodle._visual_root.position.y)
		idol_min_y = minf(idol_min_y, idol._visual_root.position.y)
		idol_max_y = maxf(idol_max_y, idol._visual_root.position.y)
		noodle_rot_accum += absf(angle_difference(prev_n_rot, noodle._visual_root.rotation.y))
		idol_rot_accum += absf(angle_difference(prev_i_rot, idol._visual_root.rotation.y))
		prev_n_rot = noodle._visual_root.rotation.y
		prev_i_rot = idol._visual_root.rotation.y

	_check((noodle_max_y - noodle_min_y) > 0.04 and noodle_rot_accum > 0.6, "Noodle Box bobs and spins playfully while idle")
	_check((idol_max_y - idol_min_y) > 0.05 and idol_rot_accum > 0.9, "Chi Idol bobs and spins playfully while idle")

	# Spawn fighter to test consume & heal/chi grant + pop-scale feedback
	var fighter := RagdollFighter.new()
	fighter.setup(0, Color.YELLOW, Vector3(0.0, 1.3, 0.0))
	arena_room.add_child(fighter)
	await _wait_seconds(0.3)

	# Full-HP fighter should NOT consume Noodle Box (allows carrying & throwing).
	_check(not noodle.try_consume_by(fighter), "Full-HP fighter does not consume Noodle Box")

	# Hurt fighter consumes Noodle Box for +35 HP with pop-scale feedback.
	fighter.health = 50.0
	var noodle_sfx: Array[String] = []
	noodle.sfx_event.connect(func(ev: String, _p: Vector3) -> void: noodle_sfx.append(ev))
	_check(noodle.try_consume_by(fighter), "Hurt fighter consumes Noodle Box")
	_check(is_equal_approx(fighter.health, 85.0), "Noodle Box reliably heals +35 HP (hp=%.1f)" % fighter.health)
	_check(noodle_sfx.has("noodle_eat"), "Noodle Box emits noodle_eat SFX")

	var pop_nodes: Array[Node] = get_nodes_in_group("pickup_pop_fx")
	_check(pop_nodes.size() == 1, "Consumed Noodle Box spawns pop-scale feedback")
	var peak_scale: float = 1.0
	var pop_ticks: int = int(ceil(0.30 / _dt()))
	for _i in range(pop_ticks):
		await physics_frame
		for p in get_nodes_in_group("pickup_pop_fx"):
			if is_instance_valid(p) and "peak_scale_reached" in p:
				peak_scale = maxf(peak_scale, float(p.get("peak_scale_reached")))
	_check(peak_scale >= 1.25, "Noodle Box pickup feedback pops scale above 1.25x (peak=%.2f)" % peak_scale)
	_check(get_nodes_in_group("pickup_pop_fx").is_empty(), "Noodle Box pop-scale feedback auto-frees cleanly")

	# Chi Idol reliably grants full 5.0 Chi with pop-scale feedback.
	fighter.set_chi(0.5)
	var idol_sfx: Array[String] = []
	idol.sfx_event.connect(func(ev: String, _p: Vector3) -> void: idol_sfx.append(ev))
	_check(idol.try_consume_by(fighter), "Fighter consumes Chi Idol")
	_check(is_equal_approx(fighter.chi, PickupItem.FULL_CHI_ORBS), "Chi Idol reliably grants full 5.0 Chi (chi=%.1f)" % fighter.chi)
	_check(idol_sfx.has("chi_charge"), "Chi Idol emits chi_charge SFX")

	var idol_peak: float = 1.0
	for _i in range(pop_ticks):
		await physics_frame
		for p in get_nodes_in_group("pickup_pop_fx"):
			if is_instance_valid(p) and "peak_scale_reached" in p:
				idol_peak = maxf(idol_peak, float(p.get("peak_scale_reached")))
	_check(idol_peak >= 1.25 and get_nodes_in_group("pickup_pop_fx").is_empty(), "Chi Idol pop-scale feedback peaks and auto-frees cleanly")

	# Dead fighter cannot consume a Noodle Box
	var noodle2 := preload("res://scenes/weapons/noodle_box.tscn").instantiate() as PickupItem
	noodle2.position = Vector3(-1.0, 0.5, 0.0)
	arena_room.add_child(noodle2)
	await _step_frames(2)
	fighter.health = 20.0
	fighter.is_alive = false
	_check(not noodle2.try_consume_by(fighter), "KO'd fighter cannot consume Noodle Box")

	await _clear_room()
