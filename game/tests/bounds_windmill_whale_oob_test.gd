extends SceneTree
## Out-of-bounds rules for Windmill and Whale Restaurant at match scale.
## Run with --fixed-fps 60 and 120.
## 1. Windmill: a fall through the floor inside its footprint is rescued before
##    ModeBase's ring-out height. 2. Windmill kill_x. 3. Whale water damages once
##    with no dock rescue. 4. Whale dock is dry. 5. Whale sea limit / kill_y,
##    and a fighter knocked off a shelf lives until the water.
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const DM := preload("res://scripts/modes/deathmatch_mode.gd")
# World x of the whale dock ends: (pixel 111 and 506 - 320) / 38 * H.
const DOCK_LEFT := -209.0 * H / 38.0
const DOCK_RIGHT := 186.0 * H / 38.0

var hz := 60
var arena: Node3D
var stage: Node3D
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, id: String, measured: String) -> void:
	assertions += 1
	if ok:
		print("[BOUNDS_OOB] ok %d Hz %s %s" % [hz, id, measured])
	else:
		failures += 1
		printerr("[BOUNDS_OOB] FAIL %d Hz %s %s" % [hz, id, measured])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _load_stage(label: String) -> void:
	if arena:
		arena.free()
		await physics_frame
	arena = Node3D.new()
	root.add_child(arena)
	stage = load("res://scenes/stages/%s.tscn" % label).instantiate()
	stage.scale = Vector3.ONE * H
	arena.add_child(stage)
	if label == "windmill":
		# Parked sails keep their damage out of the health measurements.
		stage.degrees_per_second = 0.0
	await _ticks(2)


func _fighter(at: Vector3) -> ActiveRagdollFighter:
	var actor: ActiveRagdollFighter = FIGHTER.instantiate()
	actor.position = at
	arena.add_child(actor)
	return actor


func _move_pelvis(actor: ActiveRagdollFighter, to: Vector3, velocity := Vector3.ZERO) -> void:
	var shift := to - actor.pelvis.global_position
	for limb: RigidBody3D in actor.bodies.values():
		limb.global_position += shift
		limb.linear_velocity = velocity
		limb.angular_velocity = Vector3.ZERO
		limb.reset_physics_interpolation()


func _floor_y(x: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 2, 0), Vector3(x, -2, 0),
		ActiveRagdollFighter.WORLD)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return INF if hit.is_empty() else hit.position.y


## A fighter who has settled on the floor at x and recorded a safe position.
func _stander(x: float, id: String) -> ActiveRagdollFighter:
	var y := _floor_y(x)
	_check(y != INF, id + "/setup-floor", "x=%.2f floor_y=%.3f" % [x, y])
	var actor := _fighter(Vector3(x, (0.0 if y == INF else y) + 0.1, 0))
	await _ticks(roundi(0.6 * hz))
	_check(actor.health == 100 and actor.grounded and actor._last_safe_pos.is_finite(),
		id + "/setup-stand", "hp=%d pelvis=%s safe=%s" %
		[actor.health, actor.pelvis.global_position, actor._last_safe_pos])
	return actor


func _windmill_rescue() -> void:
	for x: float in [-10.0, 0.0, 10.0]:
		for speed: float in [0.0, 10.0, 30.0]:
			await _load_stage("windmill")
			var id := "case1/x%d/v%d" % [roundi(x), roundi(speed)]
			var victim: ActiveRagdollFighter = await _stander(x, id)
			var bystander := _fighter(Vector3(x + 3.0 if x < 5.0 else x - 3.0, 0.3, 0))
			await _ticks(2)
			var mode := DM.new()
			arena.add_child(mode)
			mode.setup(stage, [victim, bystander] as Array[ActiveRagdollFighter], 60, 0)
			var safe := victim._last_safe_pos
			# Pelvis 2 m down puts the whole rig under the floor slab.
			_move_pelvis(victim, Vector3(x, -2.0, 0), Vector3.DOWN * speed)
			var lowest := victim.pelvis.global_position.y
			var rescued_at := Vector3.INF
			var rescued_tick := -1
			var mode_ko := false
			for tick in hz:
				await physics_frame
				var p := victim.pelvis.global_position
				lowest = minf(lowest, p.y)
				if rescued_tick < 0 and p.y > -1.0 and victim.health > 0:
					rescued_tick = tick
					rescued_at = p
				# Matches tick their mode before the stage's priority-1 step.
				if mode.tick(1.0 / hz, false):
					mode_ko = true
			var end := victim.pelvis.global_position
			var ok: bool = (victim.health == 100 and not mode_ko and lowest >= -2.0 * H
				and rescued_tick >= 0 and rescued_at.distance_to(safe) < 0.6
				and end.y > 0.0 and absf(end.x - safe.x) < 1.0)
			_check(ok, id, "hp=%d mode_ko=%s lowest_y=%.3f (limit %.2f) rescue_tick=%d rescued_at=%s safe=%s end=%s" %
				[victim.health, mode_ko, lowest, -2.0 * H, rescued_tick, rescued_at, safe, end])


func _ringout(id: String, at: Vector3, dead: bool, limit := INF) -> void:
	var actor := _fighter(at)
	await _ticks(2)
	if not dead:
		await _ticks(4)
	var p := actor.pelvis.global_position
	var ok: bool = actor.health == 0 if dead else (actor.health == 100
		and absf(p.x) <= limit and p.y >= stage.kill_y)
	_check(ok, id, "spawn=%s pelvis=%s hp=%d expect_ko=%s" % [at, p, actor.health, dead])
	actor.free()


func _windmill_kill_x() -> void:
	await _load_stage("windmill")
	for side: float in [-1.0, 1.0]:
		await _ringout("case2/beyond/%d" % int(side), Vector3(side * (stage.kill_x + 0.1), 1, 0), true)
		await _ringout("case2/inside/%d" % int(side), Vector3(side * (stage.kill_x - 0.1), 1, 0), false, stage.kill_x)


func _whale_water() -> void:
	# 40 leaves the fighter alive, so a second application would show.
	for amount: int in [40, 100]:
		for side: int in [-1, 1]:
			await _load_stage("whale_restaurant")
			stage.water_damage = amount
			var id := "case3/dmg%d/side%d" % [amount, side]
			var lip := DOCK_LEFT if side < 0 else DOCK_RIGHT
			var victim: ActiveRagdollFighter = await _stander(lip - side * 0.8, id)
			var safe := victim._last_safe_pos
			var hits: Array[int] = []
			victim.damaged_by.connect(func(_source: Variant, dealt: int) -> void: hits.append(dealt))
			_move_pelvis(victim, Vector3(lip + side * 1.0, 0.9, 0))
			var lowest := INF
			var inward := INF
			var first := -1
			for tick in 3 * hz:
				await physics_frame
				var p := victim.pelvis.global_position
				lowest = minf(lowest, p.y)
				inward = minf(inward, side * (p.x - lip))
				if first < 0 and not hits.is_empty():
					first = tick
			var end := victim.pelvis.global_position
			var expected: Array[int] = [amount]
			_check(hits == expected and victim.health == 100 - amount, id + "/damage-once",
				"hp=%d hits=%s first_tick=%d lowest_y=%.3f" % [victim.health, hits, first, lowest])
			_check(inward > 0.0 and end.y < 0.0 and stage.has_node("Floor"), id + "/no-rescue",
				"end=%s closest_past_lip=%.3f safe=%s" % [end, inward, safe])


func _dry(id: String, victim: ActiveRagdollFighter) -> void:
	var wet: Array[String] = []
	var record := func(body: Node3D) -> void:
		if body.get_parent() == victim:
			wet.append(String(body.name))
	stage.water_entered.connect(record)
	var lowest := INF
	for tick in roundi(2.5 * hz):
		await physics_frame
		lowest = minf(lowest, victim.pelvis.global_position.y)
	stage.water_entered.disconnect(record)
	var p := victim.pelvis.global_position
	_check(victim.health == 100 and wet.is_empty() and lowest > -0.5
		and p.x > DOCK_LEFT and p.x < DOCK_RIGHT, id,
		"hp=%d wet=%s lowest_y=%.3f pelvis=%s" % [victim.health, wet, lowest, p])


func _whale_dock() -> void:
	for side: int in [-1, 1]:
		var lip := DOCK_LEFT if side < 0 else DOCK_RIGHT
		await _load_stage("whale_restaurant")
		var id := "case4/stand/side%d" % side
		var standing: ActiveRagdollFighter = await _stander(lip - side * 0.5, id)
		await _dry(id, standing)
		# Lay the rig flat, once with the head and once with the feet outward.
		for head: int in [-1, 1]:
			await _load_stage("whale_restaurant")
			id = "case4/down/side%d/head_%s" % [side, "out" if head > 0 else "in"]
			var actor: ActiveRagdollFighter = await _stander(lip - side * 1.2, id)
			var pivot := actor.pelvis.global_position
			var turn := Basis(Vector3.BACK, -side * head * PI / 2)
			for limb: RigidBody3D in actor.bodies.values():
				var pose := limb.global_transform
				pose.origin = turn * (pose.origin - pivot) + Vector3(pivot.x, 0.3, 0)
				pose.basis = turn * pose.basis
				limb.global_transform = pose
				limb.linear_velocity = Vector3.ZERO
				limb.angular_velocity = Vector3.ZERO
				limb.reset_physics_interpolation()
			actor.knocked_down = true
			actor._down_time = 1.0
			actor.grounded = false
			actor._prev_pelvis_y = INF
			await _dry(id, actor)


func _whale_kill_bounds() -> void:
	await _load_stage("whale_restaurant")
	for side: float in [-1.0, 1.0]:
		await _ringout("case5/beyond_x/%d" % int(side), Vector3(side * (stage.SEA_LIMIT + 0.1), 1, 0), true)
		await _ringout("case5/inside_x/%d" % int(side), Vector3(side * (stage.SEA_LIMIT - 0.1), 1, 0), false, stage.SEA_LIMIT)
		# Knocked off a shelf at full speed: alive until the splash.
		var flyer := _fighter(Vector3(side * 13.0, 6.5, 0))
		await _ticks(2)
		for part: RigidBody3D in flyer.bodies.values():
			part.linear_velocity = Vector3(side * 20.0, 4.0, 0)
		var last := flyer.pelvis.global_position
		for _t in 3 * hz:
			if flyer.health == 0:
				break
			last = flyer.pelvis.global_position
			await physics_frame
		_check(flyer.health == 0 and last.y < 0.5, "case5/splash/%d" % int(side), "last=%s hp=%d" % [last, flyer.health])
		flyer.free()
		# A recorded safe position must not turn an off-dock fall into a rescue.
		var id := "case5/below_y/%d" % int(side)
		var victim: ActiveRagdollFighter = await _stander(side * 3.0, id)
		_move_pelvis(victim, Vector3(side * 12.0, stage.kill_y - 0.1, 0))
		await _ticks(2)
		var p := victim.pelvis.global_position
		_check(victim.health == 0 and absf(p.x - side * 12.0) < 0.5, id,
			"hp=%d pelvis=%s" % [victim.health, p])
		victim.free()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[BOUNDS_OOB] FAIL run with --fixed-fps 60 or 120, got %d" % hz)
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	seed(1224)
	await physics_frame
	_check(is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz), "rate",
		"physics_dt=%.6f" % root.get_physics_process_delta_time())
	await _windmill_rescue()
	await _windmill_kill_x()
	await _whale_water()
	await _whale_dock()
	await _whale_kill_bounds()
	arena.free()
	print("[BOUNDS_OOB] %s %d Hz assertions=%d failures=%d" %
		["PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(0 if failures == 0 else 1)
