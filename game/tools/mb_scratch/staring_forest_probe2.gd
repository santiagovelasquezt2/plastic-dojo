extends SceneTree
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
var stage: Node3D
func _initialize() -> void:
	_run.call_deferred()
func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame
func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(q)
func _expected(x: float) -> float:
	var P = stage.TRACK
	var best := -INF
	for i in range(1, P.size()):
		var a: Vector2 = stage._point(P[i-1], 0).slice(0)[0] if false else Vector2(stage._point(P[i-1], 0).x, stage._point(P[i-1], 0).y)
		var b := Vector2(stage._point(P[i], 0).x, stage._point(P[i], 0).y)
		if a.x == b.x: continue
		if x >= a.x - 1e-6 and x <= b.x + 1e-6:
			best = maxf(best, a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x))
	return best
func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]: hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	stage = load("res://scenes/stages/staring_forest.tscn").instantiate()
	root.add_child(stage)
	await _ticks(3)
	# 1. seam / top coverage scan
	var gaps := 0
	var worst := 0.0
	var x := -12.08
	while x < 12.08:
		for z in [-0.9, 0.0, 0.9]:
			var h := _ray(Vector3(x, 20, z), Vector3(x, -5, z), 1)
			var e := _expected(x)
			if h.is_empty():
				gaps += 1
				print("GAP no floor x=", x, " z=", z)
			else:
				var d: float = h.position.y - e
				if absf(d) > 0.02 and not (absf(h.position.y - e) < 0.5 and false):
					worst = maxf(worst, absf(d))
					if gaps < 30:
						print("TOPDIFF x=%.3f z=%.1f hit=%.3f expect=%.3f" % [x, z, h.position.y, e])
						gaps += 1
		x += 0.01
	print("seam scan done worst_diff=", worst)
	# 2. horizontal wall rays
	for y in [-1.9, -1.0, 0.5, 4.0, 10.0, 21.5]:
		for side in [-1.0, 1.0]:
			var h := _ray(Vector3(side * 20, y, 0), Vector3(0, y, 0), 1)
			print("WALLRAY y=", y, " side=", side, " hit_x=", h.get("position", Vector3.INF).x if not h.is_empty() else "NONE")
	# also ray at y just above wall
	for side in [-1.0, 1.0]:
		print("WALLTOP y=22.5 side=", side, " ", _ray(Vector3(side * 20, 22.5, 0), Vector3(0, 22.5, 0), 1).is_empty())
	# 3. risers from the lower side horizontal rays
	for rx in [-8.61, -6.8, 7.37]:
		for y in [0.1, 1.0, 2.0, 3.0, 4.0]:
			for s in [-1.0, 1.0]:
				var h := _ray(Vector3(rx + s * 0.6, y, 0), Vector3(rx - s * 0.6, y, 0), 1)
				if not h.is_empty():
					print("RISERRAY rx=", rx, " y=", y, " from=", s, " hit_x=%.3f nrm=%s" % [h.position.x, h.normal])
	# 4. fighter OOB handling: teleport pelvis below floor in footprint, and outside footprint
	for tx in [-10.0, 0.0, 6.0, 12.0, 12.5, 13.5, -13.5]:
		var f: ActiveRagdollFighter = FIGHTER.instantiate()
		f.position = Vector3(tx, 4.0 if absf(tx) < 12 else 3.0, 0)
		root.add_child(f)
		await _ticks(roundi(0.6 * hz))
		var drop := Vector3(tx, -6.0, 0) - f.pelvis.global_position
		for part: RigidBody3D in f.bodies.values():
			part.global_position += drop
		await _ticks(4)
		print("OOBTEST tx=", tx, " hp=", f.health, " pelvis=", f.pelvis.global_position)
		f.free()
		await physics_frame
	# 5. fighter that has NOT stood on floor (no _last_safe_pos) falls below floor
	var g: ActiveRagdollFighter = FIGHTER.instantiate()
	g.position = Vector3(0, 8.0, 0)
	root.add_child(g)
	var drop2 := Vector3(0, -6.0, 0) - g.pelvis.global_position
	for part: RigidBody3D in g.bodies.values():
		part.global_position += drop2
	await _ticks(4)
	print("OOB no-safe-pos hp=", g.health, " pelvis=", g.pelvis.global_position, " safe=", g._last_safe_pos)
	g.free()
	await physics_frame
	# 6. prop traces
	for cfg in [["nunchaku", Vector2(-10.0, 4.571 + 2), Vector2(-40, 0)], ["staff", Vector2(3.5, 2.72 + 2), Vector2(40, -20)]]:
		var p: RigidBody3D = load("res://scenes/props/%s.tscn" % cfg[0]).instantiate()
		root.add_child(p)
		p.global_position = Vector3(cfg[1].x, cfg[1].y, 0)
		p.linear_velocity = Vector3(cfg[2].x, cfg[2].y, 0)
		for t in roundi(1.0 * hz):
			await physics_frame
			var gp := p.global_position
			if t % 6 == 0 or absf(gp.x) > 12.0:
				print("TRACE ", cfg[0], " t=", t, " pos=(%.2f,%.2f) v=(%.1f,%.1f)" % [gp.x, gp.y, p.linear_velocity.x, p.linear_velocity.y])
		p.free()
		await physics_frame
	print("[SF_PROBE2] done")
	quit(0)
