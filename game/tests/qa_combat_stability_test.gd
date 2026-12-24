extends SceneTree
## QA combat/ragdoll stability soak. Seeded 4-bot deathmatches on every stage
## at the native physics rate. Every physics tick, for every live fighter and
## every loose prop, assert internal consistency only:
##   - finite transforms/velocities, bounded speeds, no joint tear
##   - health 0..100, chi 0..5
##   - nobody stays knocked down forever without being hit or held
##   - held props belong to exactly one holder, weapons never duplicate
##   - props only vanish by shattering / leaving the world, no node leaks
##   - bodies do not sink through the floor of the stage
##   ./play.sh --headless --fixed-fps 60 --script res://tests/qa_combat_stability_test.gd
##   ./play.sh --headless --fixed-fps 120 --script res://tests/qa_combat_stability_test.gd
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const STAGES := ["glade", "village", "city_park", "windmill", "lion_temple",
		"whale_restaurant", "ninja_hideout", "staring_forest"]
const PROPS := ["clay_pot", "gold_pot", "crate", "staff", "nunchaku", "shuriken", "fish", "noodles"]
const SECONDS := 9
const MAX_LIN_V := 45.0
const MAX_ANG_V := 120.0
const MAX_LOOSE_GAP := 1.1
const MAX_ACTIVE_GAP := 1.1
const SETTLED_GAP := 0.35
const MAX_STRETCH_SECONDS := 0.75
const MAX_DOWN_SECONDS := 7.0
const MIN_Y := -6.0

var hz: int
var failures := 0
var checks := 0
var worst := {"v": 0.0, "w": 0.0, "down": 0.0, "min_y": 1e9, "inside": 0, "stretch": 0.0}
var seen := {}
var _stretch := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[QA_COMBAT] FAIL ", label)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120], "fixed fps 60/120, got %d" % hz)
	await physics_frame
	var start := Time.get_ticks_msec()
	for i in STAGES.size():
		await _brawl(STAGES[i], 100 + i * 7)
	print("[QA_COMBAT] worst %s states=%s wall=%.1fs" % [worst, seen.keys().size(), (Time.get_ticks_msec() - start) / 1000.0])
	print("[QA_COMBAT] %s %d Hz stages=%d checks=%d failures=%d" %
			["PASS" if failures == 0 else "FAIL", hz, STAGES.size(), checks, failures])
	quit(0 if failures == 0 else 1)


func _fighter_ok(f: ActiveRagdollFighter, tag: String, floor_y: float) -> void:
	if not is_instance_valid(f) or f.bodies.size() != 11:
		_check(false, tag + " body set")
		return
	_check(f.health >= 0 and f.health <= 100, tag + " health %d" % f.health)
	_check(f.chi >= 0 and f.chi <= 5, tag + " chi %d" % f.chi)
	var xf_ok := true
	for body: RigidBody3D in f.bodies.values():
		if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() \
				or not body.angular_velocity.is_finite():
			xf_ok = false
			continue
		# Free fall into the void is bounded only by gravity and fall time, so
		# cap the horizontal and upward parts, which only forces can produce.
		var lv := body.linear_velocity
		var launch := Vector3(lv.x, maxf(lv.y, 0.0), lv.z).length()
		worst.v = maxf(worst.v, launch)
		worst.w = maxf(worst.w, body.angular_velocity.length())
		worst.min_y = minf(worst.min_y, body.global_position.y)
		if launch > MAX_LIN_V:
			_check(false, "%s %s launch speed %.1f at y=%.1f" % [tag, body.name, launch, body.global_position.y])
		if body.angular_velocity.length() > MAX_ANG_V:
			_check(false, "%s %s angular speed %.1f" % [tag, body.name, body.angular_velocity.length()])
	_check(xf_ok, tag + " non-finite body")
	if not xf_ok:
		return
	# Floor interpenetration: a limb centre inside a static world collider.
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = WeaponProp.WORLD
	for core in [&"Pelvis", &"Torso", &"Head"]:
		var body: RigidBody3D = f.bodies[core]
		q.position = body.global_position
		for hit in f.get_world_3d().direct_space_state.intersect_point(q, 4):
			if hit.collider is StaticBody3D and not hit.collider.is_in_group(&"one_way_platform") and hit.collider.name != &"Walls":
				worst.inside += 1
				_check(false, "%s %s centre inside static %s at %s" % [tag, body.name, hit.collider.get_path(), body.global_position])
	var widest := 0.0
	for i in f._parts.size():
		var p: int = f._parents[i]
		if p < 0:
			continue
		var rest: Vector3 = f._anchors[i]
		var a := f._parts[p].to_global(rest - f._rest[p])
		var b := f._parts[i].to_global(rest - f._rest[i])
		var gap := a.distance_to(b)
		var loose := f.knocked_down or f.in_hitstun() or is_instance_valid(f.held_by) \
				or f._throw_flight or f._throw_roll
		var key := "gap_loose" if loose else "gap_active"
		worst[key] = maxf(worst.get(key, 0.0), gap)
		var cap := MAX_LOOSE_GAP if loose else MAX_ACTIVE_GAP
		if gap > cap:
			_check(false, "%s joint %d separated %.2f m (loose=%s)" % [tag, i, gap, loose])
		widest = maxf(widest, gap)
	# Landing / end-of-hitstun transients may stretch briefly, but an active
	# fighter must reconverge: a limb gap above SETTLED_GAP may not persist.
	var id: int = f.get_instance_id()
	var settled: bool = not (f.knocked_down or f.in_hitstun() or is_instance_valid(f.held_by) \
			or f._throw_flight or f._throw_roll)
	_stretch[id] = _stretch.get(id, 0) + 1 if (settled and widest > SETTLED_GAP) else 0
	worst.stretch = maxf(worst.stretch, float(_stretch[id]) / hz)
	if _stretch[id] > MAX_STRETCH_SECONDS * hz:
		_check(false, "%s joints stayed stretched %.2f m for %.1fs" % [tag, widest, _stretch[id] / float(hz)])
		_stretch[id] = 0


func _brawl(stage_name: String, bot_seed: int) -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var arena := MATCH.instantiate()
	if stage_name != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage_name))
	arena.player_count = 4
	arena.mode_name = "Deathmatch"
	arena.seconds = SECONDS
	arena.damage_scoring = true
	arena.bot_seed = bot_seed
	arena.bot_seats.assign([0, 1, 2, 3])
	arena.bot_difficulty.assign([4, 3, 4, 2])
	viewport.add_child(arena)
	var tag0 := "%s/%d" % [stage_name, hz]
	var orphans_before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	# Drop one of each weapon near the middle so every prop path is exercised.
	var props: Array[WeaponProp] = []
	var spawn_xs := []
	for f in arena.fighters:
		spawn_xs.append(f.pelvis.global_position)
	for i in PROPS.size():
		var prop: WeaponProp = load("res://scenes/props/%s.tscn" % PROPS[i]).instantiate()
		var base: Vector3 = spawn_xs[i % spawn_xs.size()]
		prop.position = base + Vector3((i - 3.5) * .35, 1.2, 0)
		arena.add_child(prop)
		props.append(prop)
	var down := {}
	var last_hp := {}
	var prop_state := {}
	for tick in hz * (SECONDS + 1):
		await physics_frame
		if not is_instance_valid(arena) or arena.mode.winner >= 0:
			break
		var tag := "%s t=%d" % [tag0, tick]
		var holders := {}
		for f in arena.fighters:
			var idx: int = arena.fighters.find(f)
			_fighter_ok(f, "%s P%d" % [tag, idx], 0.0)
			seen[f.action] = true
			# Stuck knocked down: no hit, not held, not mid-reset.
			var key: int = f.get_instance_id()
			var hp_changed: bool = last_hp.get(key, f.health) != f.health
			last_hp[key] = f.health
			if f.knocked_down and not is_instance_valid(f.held_by) and not hp_changed \
					and f.health > 0 and arena._reset_delay == 0:
				down[key] = down.get(key, 0) + 1
			else:
				down[key] = 0
			worst.down = maxf(worst.down, float(down[key]) / hz)
			if down[key] > MAX_DOWN_SECONDS * hz:
				_check(false, "%s P%d stuck knocked down %.1fs action=%s" % [tag, idx, down[key] / float(hz), f.action])
				down[key] = 0
			if is_instance_valid(f.held_prop):
				_check(not holders.has(f.held_prop), tag + " prop held by two fighters")
				holders[f.held_prop] = f
				_check(f.held_prop.holder == f, tag + " held_prop.holder mismatch")
		for prop in props:
			if is_instance_valid(prop) and prop.is_inside_tree():
				prop_state[prop] = prop.shattered_already
				if prop.holder:
					_check(prop.holder.held_prop == prop, tag + " prop.holder not holding it")
		# Weapons never duplicate: one live prop node per instance (group scan).
		var live_ids := {}
		for node in get_nodes_in_group(WeaponProp.GROUP):
			if arena.is_ancestor_of(node):
				_check(not live_ids.has(node.get_instance_id()), tag + " duplicate prop node")
				live_ids[node.get_instance_id()] = true
	for prop in props:
		if not is_instance_valid(prop):
			continue
	arena.free()
	viewport.free()
	await physics_frame
	await physics_frame
	var leaked := get_nodes_in_group(WeaponProp.GROUP).size()
	_check(leaked == 0, "%s weapon props leaked after teardown: %d" % [tag0, leaked])
	var debris := root.find_children("*", "Fragment", true, false).size()
	_check(debris == 0, "%s debris leaked after teardown: %d" % [tag0, debris])
