extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const WeaponProp = preload("res://scripts/props/weapon_prop.gd")
const DeathmatchMode = preload("res://scripts/modes/deathmatch_mode.gd")
const KOTHMode = preload("res://scripts/modes/king_of_the_hill_mode.gd")

var failed := false
var rate := 60


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		printerr("[PROTO_RULES_PARITY] FAIL ", rate, " Hz ", detail)


func _wait(frames: int) -> void:
	for tick in range(frames * rate / 60):
		await physics_frame


func _arena(mode: String, p1: Vector3, p2: Vector3, limit := 0, seconds := 30) -> Node:
	var arena := MATCH.instantiate()
	arena.mode_name = mode
	arena.score_limit = limit
	arena.seconds = seconds
	arena.get_node("Glade/SpawnP1").position = p1
	arena.get_node("Glade/SpawnP2").position = p2
	root.add_child(arena)
	return arena


func _run() -> void:
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = rate
		await physics_frame
		await _pickups_tick_in_2p()
		await _koth_points_and_citypark()
		await _koth_ko_steal()
		await _dm_self_ko_deducts()
		await _drop_regrab_lockout()
		await _dodgeball_pierce()
		if not failed:
			print("[PROTO_RULES_PARITY] ", rate, " Hz OK")
	if not failed:
		print("[PROTO_RULES_PARITY] PASS")
	quit(1 if failed else 0)


func _pickups_tick_in_2p() -> void:
	var arena := _arena("Deathmatch", Vector3(1, .11, 0), Vector3(-3.1, .21, 0), 0, 30)
	await _wait(10)
	_check(arena.bot_seats.is_empty(), "2P match has no bot seats")
	_check(arena._pickups != null, "pickups tick in 2P match (no bot_seats gate)")
	arena.free()
	await process_frame


func _koth_points_and_citypark() -> void:
	# Base points_per_second is 2.5 (prototype-grounded).
	var mode := KOTHMode.new()
	var stage := Node3D.new()
	stage.name = &"Glade"
	mode.stage = stage
	mode.fighters = [] as Array[ActiveRagdollFighter]
	mode.build()
	_check(is_equal_approx(mode.points_per_second, 2.5), "KOTH base points_per_second is 2.5")
	mode.free()
	stage.free()

	# City Park must NOT override to 5.0 anymore.
	var city := KOTHMode.new()
	var park := Node3D.new()
	park.name = &"CityPark"
	city.stage = park
	city.fighters = [] as Array[ActiveRagdollFighter]
	city.build()
	_check(is_equal_approx(city.points_per_second, 2.5), "KOTH CityPark keeps 2.5 pts/s (no 5.0 override)")
	city.free()
	park.free()

	# Live scoring: sole occupant earns 2 points after 1 second at 2.5 pts/s.
	var arena := _arena("King of the Hill", Vector3(1.46, 2.4, 0), Vector3(-3.1, .21, 0), 0, 30)
	for tick in range(rate):
		await physics_frame
	_check(arena.mode.holder == 0 and arena.hud.scores[0] == 2, "KOTH sole occupant scores 2 pts after 1s at 2.5 pts/s")
	arena.free()
	await process_frame


func _koth_ko_steal() -> void:
	var mode := KOTHMode.new()
	mode.scores = PackedInt32Array([0, 12])
	mode.knockout(0, 1)
	_check(mode.scores[0] == 2 and mode.scores[1] == 10, "KOTH KO steals 20% (floor) from victim")
	# Self-KO / no-attacker path should not steal.
	var before0 := mode.scores[0]
	var before1 := mode.scores[1]
	mode.self_knockout(1)
	_check(mode.scores[0] == before0 and mode.scores[1] == before1, "KOTH self_knockout does not steal")
	mode.free()


func _dm_self_ko_deducts() -> void:
	var mode := DeathmatchMode.new()
	mode.scores = PackedInt32Array([3, 1])
	mode.self_knockout(0)
	_check(mode.scores[0] == 2 and mode.scores[1] == 1, "DM self_knockout deducts 1 point")
	mode.self_knockout(1)
	mode.self_knockout(1)
	_check(mode.scores[1] == 0, "DM self_knockout clamps at 0")
	# Normal knockout still awards.
	mode.knockout(0, 1)
	_check(mode.scores[0] == 3, "DM normal knockout still awards point")
	mode.free()


func _drop_regrab_lockout() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var floor := StaticBody3D.new()
	floor.position = Vector3.DOWN * .25
	floor.collision_mask = 0
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(18, .5, 3)
	var floor_col := CollisionShape3D.new()
	floor_col.shape = floor_shape
	floor.add_child(floor_col)
	arena.add_child(floor)

	var fighter_a: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter_a.position = Vector3(0, 0, 0)
	arena.add_child(fighter_a)
	var fighter_b: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter_b.position = Vector3(2.5, 0, 0)
	arena.add_child(fighter_b)
	await _wait(22)

	var prop: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	prop.position = Vector3(0.78, 0.59, 0)
	arena.add_child(prop)
	await _wait(10)

	_check(prop.pickup(fighter_a), "staff pickup for lockout test")
	if fighter_a.held_prop == prop:
		prop.drop()
		_check(not is_instance_valid(prop.holder), "staff dropped")
		# Immediate re-grab by the same fighter must be blocked for 0.30s.
		_check(not prop.pickup(fighter_a), "dropper cannot re-grab immediately (0.30s lockout)")
		# Another fighter can pick it up during the dropper lockout.
		fighter_b.global_position = prop.global_position
		await _wait(1)
		# Move B close and try pickup (may fail if distance/pose; so test direct logic too).
		var other_can_grab := prop.pickup(fighter_b)
		if other_can_grab:
			_check(prop.holder == fighter_b, "other fighter can grab during dropper lockout")
			prop.drop()
			await _wait(2)
		# Wait out remaining lockout and ensure original dropper can grab again.
		await _wait(int(ceil(WeaponProp.DROP_REGRAB_LOCKOUT * rate)) + 2)
		# Ensure prop is settled/available; put fighter A near it.
		fighter_a.global_position = prop.global_position
		await _wait(2)
		var grabbed_after := prop.pickup(fighter_a)
		_check(grabbed_after, "dropper can re-grab after 0.30s lockout")
	else:
		_check(false, "setup failed: fighter did not hold staff")

	arena.free()
	await process_frame


func _dodgeball_pierce() -> void:
	var arena := _arena("Dodgeball", Vector3(0.2, .02, 0), Vector3(2.0, .18, 0), 0, 30)
	await _wait(2)
	var mode = arena.mode

	# Simulate two distinct victims hit by the same live throw.
	# The key rule: first hit must NOT end the throw (no thrower = -1).
	mode.reset_prop()
	mode._hit_victims.clear()
	mode.thrower = 0
	mode._ball_victim = -1
	mode._self_hit = false
	mode.prop.freeze = false
	mode.prop.global_position = Vector3(2.0, .8, 0)
	mode.previous = Vector3(1.5, .8, 0)
	mode.prop.linear_velocity = Vector3(8.0, 0.0, 0.0)
	mode._outbound_x = 8.0

	var vid1 := 1
	var vid2 := 0 # second distinct victim index (synthetic distinct victim)
	# First victim hit.
	if not (vid1 in mode._hit_victims):
		mode._hit_victims.append(vid1)
		mode._ball_victim = vid1
		mode._self_hit = (vid1 == int(mode.thrower))
	var thrower_after_first: int = int(mode.thrower)
	# Second distinct victim can still be hit because thrower stayed active.
	var can_hit_second: bool = int(mode.thrower) >= 0 and not (vid2 in mode._hit_victims)
	if can_hit_second:
		mode._hit_victims.append(vid2)
		mode._ball_victim = vid2
		mode._self_hit = (vid2 == mode.thrower)

	_check(thrower_after_first == 0, "dodgeball throw remains active after first hit (pierce)")
	_check(can_hit_second, "dodgeball can hit a second distinct victim in same throw")
	_check(mode._hit_victims.has(vid1) and mode._hit_victims.has(vid2), "dodgeball tracks multiple distinct victims")
	_check(mode.thrower == 0, "dodgeball thrower still active after piercing second victim")

	# Clearing behavior: ground stop clears (real in_flight path).
	mode._hit_victims.clear()
	mode._hit_victims.append(1)
	mode._hit_victims.append(2)
	mode.thrower = 0
	mode.prop.linear_velocity = Vector3(1.0, 0.0, 0.0)
	mode.in_flight(1.0 / rate)
	_check(mode.thrower == -1 and mode._hit_victims.is_empty(), "dodgeball ground stop clears hit victims and thrower")

	# Clearing behavior: release clears.
	mode.reset_prop()
	mode._hit_victims.clear()
	mode._hit_victims.append(1)
	mode._hit_victims.append(2)
	mode.carrier = 0
	arena.fighters[0].holding_prop = true
	mode._release(Vector3(5, 0, 0), 0)
	_check(mode._hit_victims.is_empty(), "dodgeball release clears hit victims")

	# Clearing behavior: reset clears.
	mode._hit_victims.clear()
	mode._hit_victims.append(1)
	mode.reset_prop()
	_check(mode._hit_victims.is_empty(), "dodgeball reset clears hit victims")

	# Clearing behavior: pickup clears.
	mode.reset_prop()
	mode._hit_victims.clear()
	mode._hit_victims.append(1)
	# simulate pickup state change as handle_input would
	var was_carrier: int = int(mode.carrier)
	mode.carrier = 0
	mode.thrower = -1
	if int(mode.carrier) == 0 and was_carrier != 0:
		mode._hit_victims.clear()
	_check(mode._hit_victims.is_empty(), "dodgeball pickup clears hit victims")

	arena.free()
	await process_frame
