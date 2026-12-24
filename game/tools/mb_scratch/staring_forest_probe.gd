extends SceneTree
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
var stage: Node3D
var n_bad := 0
var n_run := {}

func _count(k: String) -> void:
	n_run[k] = n_run.get(k, 0) + 1

# highest floor under the fighter's arm span, so nobody spawns inside a riser
func _span_top(x: float) -> float:
	var t := -INF
	for i in range(-9, 10):
		var v := _top(clampf(x + i * 0.1, -12.08, 12.08))
		if not is_nan(v):
			t = maxf(t, v)
	return t

func _initialize() -> void:
	_run.call_deferred()

func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame

func _top(x: float, mask := 1, from := 14.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, 0), Vector3(x, -6, 0), mask)
	q.hit_back_faces = false
	var h := root.world_3d.direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else NAN

func _new_stage() -> void:
	if stage:
		stage.free()
		await physics_frame
	stage = load("res://scenes/stages/staring_forest.tscn").instantiate()
	root.add_child(stage)
	await _ticks(3)

func _spawn(x: float, y: float, vel: Vector3, ang: float, knocked: bool) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(x, y, 0)
	root.add_child(f)
	f.knocked_down = knocked
	f._down_time = 1.0 if knocked else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * ang
		limb.linear_velocity = vel + (Vector3.BACK * ang).cross(limb.global_position - com)
	return f

# returns dict: worst floor dy, final pelvis, hp, max|x|, min y
func _watch(fs: Array, secs: float, mask := 1) -> Array:
	var res := []
	for f in fs:
		res.append({"worst": 99.0, "streak": 0, "maxs": 0, "maxx": 0.0, "miny": 99.0, "limbx": 0.0, "end_below": false})
	for _t in roundi(secs * hz):
		await physics_frame
		for i in fs.size():
			var f: ActiveRagdollFighter = fs[i]
			var r: Dictionary = res[i]
			var below := false
			for limb: RigidBody3D in f.bodies.values():
				var p := limb.global_position
				var t := _top(p.x, mask, 20.0)
				if not is_nan(t):
					var dy := p.y - t
					r.worst = minf(r.worst, dy)
					if dy < -0.12:
						below = true
				r.miny = minf(r.miny, p.y)
				r.limbx = maxf(r.limbx, absf(p.x))
			r.maxx = maxf(r.maxx, absf(f.pelvis.global_position.x))
			r.streak = r.streak + 1 if below else 0
			r.maxs = maxi(r.maxs, r.streak)
			r.end_below = below
	return res

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	await _new_stage()
	print("HZ ", hz, " stage scale ", stage.scale)
	await _grid()
	await _slams()
	await _ends()
	await _decks()
	await _props()
	print("[SF_PROBE] done hz=", hz, " bad=", n_bad, " run=", n_run)
	quit(0)

func _report(tag: String, f: ActiveRagdollFighter, r: Dictionary, x: float, y: float, v: Vector3, kn: bool) -> void:
	var p := f.pelvis.global_position
	var top := _top(p.x, 1, 20.0)
	_count(tag)
	var bad: bool = r.maxs > hz / 6 or r.end_below or f.health <= 0 or (not is_nan(top) and p.y < top - 0.25) or r.limbx > 12.339
	if not bad and r.maxs > 2:
		_count(tag + "_briefdip")
	if bad:
		n_bad += 1
		print("BAD ", tag, " hz=", hz, " x=", x, " y=", y, " v=", v, " kn=", kn, " streak=", r.maxs, " worst=%.3f" % r.worst, " end_below=", r.end_below, " limbx=%.2f" % r.limbx, " hp=", f.health, " pelvis=", p, " top=", top)

func _grid() -> void:
	# step 0.25 across the full extent, heights above local floor top 1..8
	var xs := []
	var x := -11.25
	while x <= 11.251:
		xs.append(x)
		x += 0.25
	for kn in [false, true]:
		for h in [1.0, 4.0, 8.0]:
			for b in 6:
				var fs := []
				var meta := []
				for i in range(b, xs.size(), 6):
					var top := _span_top(xs[i])
					var f := _spawn(xs[i], top + h + 1.0, Vector3.ZERO, 0.0, kn)
					fs.append(f)
					meta.append([xs[i], top + h + 1.0])
				var res := await _watch(fs, 1.0)
				for i in fs.size():
					_report("GRID", fs[i], res[i], meta[i][0], meta[i][1], Vector3.ZERO, kn)
					fs[i].free()
				await physics_frame

func _slams() -> void:
	for kn in [false, true]:
		for spd in [15.0, 30.0, 50.0]:
			for dirx in [0.0, 12.0, -12.0]:
				for b in 6:
					var fs := []
					var meta := []
					var x := -11.25 + b * 0.5
					while x <= 11.251:
						var top := _span_top(x)
						var v := Vector3(dirx, -spd, 0)
						var f := _spawn(x, top + 2.2, v, 6.0 * signf(dirx + 0.1), kn)
						fs.append(f)
						meta.append([x, top + 2.2, v])
						x += 3.0
					var res := await _watch(fs, 0.8)
					for i in fs.size():
						_report("SLAM", fs[i], res[i], meta[i][0], meta[i][1], meta[i][2], kn)
						fs[i].free()
					await physics_frame

func _ends() -> void:
	for side in [-1.0, 1.0]:
		for kn in [false, true]:
			for vx in [10.0, 20.0, 40.0, 60.0]:
				for vy in [-10.0, 0.0, 15.0, 30.0]:
					var x: float = side * 11.0
					var top := _top(x)
					var v := Vector3(side * vx, vy, 0)
					var f := _spawn(x, top + 1.3, v, 8.0 * side, kn)
					var res := await _watch([f], 1.2)
					_report("END", f, res[0], x, top + 1.3, v, kn)
					f.free()
					await physics_frame
	# over the wall tops (wall top y=22): high starts and steep launches from the floor
	for side in [-1.0, 1.0]:
		for kn in [false, true]:
			for spec in [[11.0, 19.0, 20.0, 0.0], [11.0, 21.0, 20.0, 0.0], [11.0, 23.0, 20.0, 0.0], [11.0, -1.0, 3.0, 30.0], [11.0, -1.0, 2.0, 35.0], [8.0, -1.0, 5.0, 40.0]]:
				var x: float = side * spec[0]
				var y: float = spec[1] if spec[1] > 0 else _top(x) + 0.1
				var v := Vector3(side * spec[2], spec[3], 0)
				var f := _spawn(x, y, v, 0.0, kn)
				var peak := 0.0
				var yx := NAN
				for _t in roundi(4.0 * hz):
					await physics_frame
					var p := f.pelvis.global_position
					peak = maxf(peak, p.y)
					if is_nan(yx) and absf(p.x) > 12.34:
						yx = p.y
				_count("OVERTOP")
				print("OVERTOP side=", side, " kn=", kn, " x=", x, " y=", y, " v=", v, " peak=%.2f" % peak, " y_at_wall_cross=", yx, " end=", f.pelvis.global_position, " hp=", f.health)
				f.free()
				await physics_frame
	# upward over wall: how high does the wall reach? (y=22)
	# floor edge corners: sprint into riser at x=-8.6 and 7.37
	for rx in [-8.61, -6.8, 7.37]:
		for sgn in [-1.0, 1.0]:
			for vx in [10.0, 30.0]:
				var top := _top(rx + sgn * 1.0)
				var f := _spawn(rx + sgn * 1.0, top + 1.3, Vector3(-sgn * vx, 0, 0), 0.0, true)
				var res := await _watch([f], 1.0)
				var p := f.pelvis.global_position
				var t2 := _top(p.x, 1, 20.0)
				_count("RISER")
				if p.y < t2 - 0.25 or f.health <= 0 or res[0].maxs > hz / 6 or res[0].end_below:
					n_bad += 1
					print("BAD RISER hz=", hz, " rx=", rx, " sgn=", sgn, " vx=", vx, " pelvis=", p, " top=", t2, " hp=", f.health, " streak=", res[0].maxs, " end_below=", res[0].end_below, " worst=", res[0].worst)
				f.free()
				await physics_frame

func _deck_cols(name: String) -> Array:
	var d: StaticBody3D = stage.get_node(name)
	var shape: ConcavePolygonShape3D = d.get_child(0).shape
	var faces := shape.get_faces()
	var minx := INF
	var maxx := -INF
	for v in faces:
		minx = minf(minx, v.x)
		maxx = maxf(maxx, v.x)
	return [minx, maxx, faces[0].y, faces[1].y]

func _decks() -> void:
	for name in ["Beam", "LeftBranch", "RightBranch"]:
		var c := _deck_cols(name)
		print("DECK ", name, " x=[", c[0], ",", c[1], "] y=", c[2], "/", c[3])
		var xs := [c[0] - 0.1, c[0] + 0.05, c[0] + 0.3, (c[0] + c[1]) / 2, c[1] - 0.3, c[1] - 0.05, c[1] + 0.1]
		for kn in [false, true]:
			for spd in [0.0, 15.0, 30.0, 50.0]:
				for dirx in [0.0, 10.0]:
					for x in xs:
						var dy: float = c[2] + (c[3] - c[2]) * clampf((x - c[0]) / (c[1] - c[0]), 0, 1)
						var f := _spawn(x, dy + 1.4, Vector3(dirx, -spd, 0), 5.0, kn)
						var worst := 99.0
						var crossings := 0
						var prev := {}
						var pel := 0
						for _t in roundi(0.7 * hz):
							await physics_frame
							for limb: RigidBody3D in f.bodies.values():
								var lx := limb.global_position.x
								var ly := limb.global_position.y
								if lx > c[0] and lx < c[1]:
									var q := PhysicsRayQueryParameters3D.create(Vector3(lx, dy + 4.0, 0), Vector3(lx, dy - 4.0, 0), 2)
									q.hit_back_faces = false
									var hit := root.world_3d.direct_space_state.intersect_ray(q)
									if not hit.is_empty():
										var d: float = ly - hit.position.y
										if limb == f.pelvis and prev.has(limb) and prev[limb] >= -0.02 and d < -0.12 and d > -1.5:
											pel += 1
										if prev.has(limb) and prev[limb] >= -0.02 and d < -0.12 and d > -1.5:
											crossings += 1
											worst = minf(worst, d)
										prev[limb] = d
										continue
								prev.erase(limb)
						_count("DECK")
						if crossings > 0:
							_count("DECK_limbcross")
						if pel > 0:
							n_bad += 1
						if crossings > 0 and (pel > 0 or (x > c[0] + 0.2 and x < c[1] - 0.2)):
							print("BAD DECK " if pel > 0 else "LIMB DECK ", name, " hz=", hz, " x=", x, " v=", Vector3(dirx, -spd, 0), " kn=", kn, " pelvis_cross=", pel, " crossings=", crossings, " worst=%.3f" % worst, " pelvis=", f.pelvis.global_position, " hp=", f.health)
						f.free()
						await physics_frame
	# upward pass-through from below on each deck
	for name in ["Beam", "LeftBranch", "RightBranch"]:
		var c := _deck_cols(name)
		var xm: float = (c[0] + c[1]) / 2
		var dy: float = (c[2] + c[3]) / 2
		var top := _top(xm)
		for kn in [false, true]:
			for vy in [10.0, 14.0, 20.0]:
				var f := _spawn(xm, maxf(top, 0.0) + 1.3, Vector3(0, vy, 0), 0.0, kn)
				var peak := -INF
				for _t in roundi(0.9 * hz):
					await physics_frame
					peak = maxf(peak, f.pelvis.global_position.y)
				print("UPPASS ", name, " kn=", kn, " vy=", vy, " peak=%.2f deck=%.2f end_y=%.2f" % [peak, dy, f.pelvis.global_position.y], " hp=", f.health)
				f.free()
				await physics_frame

func _props() -> void:
	var kinds := ["clay_pot", "gold_pot", "crate", "fish", "noodles", "nunchaku", "shuriken", "staff"]
	for k in kinds:
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % k)
		for spd in [0.0, 10.0, 20.0, 40.0]:
			for vx in [0.0, 15.0, -15.0, 40.0, -40.0]:
				# targets: floor columns, beam, branches
				var targets := [[-10.0, "floor"], [-7.5, "floor"], [-1.0, "floor"], [6.0, "floor"], [10.0, "floor"],
					[-0.7, "Beam"], [-4.7, "LeftBranch"], [3.5, "RightBranch"]]
				var props := []
				var meta := []
				for tg in targets:
					var x: float = tg[0]
					var surf: float
					if tg[1] == "floor":
						surf = _top(x)
					else:
						surf = _top(x, 2)
					var p: RigidBody3D = scene.instantiate()
					root.add_child(p)
					p.global_position = Vector3(x, surf + 2.0, 0)
					p.linear_velocity = Vector3(vx, -spd, 0)
					props.append(p)
					meta.append([x, surf, tg[1]])
				var hits := []
				for i in props.size():
					hits.append(0)
				var prevy := []
				for p in props:
					prevy.append(p.global_position.y)
				for _t in roundi(1.5 * hz):
					await physics_frame
					for i in props.size():
						var p = props[i]
						if not is_instance_valid(p):
							continue
						var gp: Vector3 = p.global_position
						var ft := _top(gp.x, 1, 20.0)
						var bad := false
						if not is_nan(ft) and gp.y < ft - 0.3:
							bad = true
						for dn in ["Beam", "LeftBranch", "RightBranch"]:
							var c := _deck_cols(dn)
							if gp.x > c[0] and gp.x < c[1]:
								var dt := _top(gp.x, 2, gp.y + 6.0)
								var dd: float = gp.y - dt
								if not is_nan(dt) and meta[i][2] == dn and prevy[i] - dt >= -0.02 and dd < -0.3 and dd > -1.5:
									bad = true
						if gp.y < -1.5 or absf(gp.x) > 12.3:
							bad = true
						if bad:
							hits[i] += 1
						prevy[i] = gp.y if not (meta[i][2] != "floor" and false) else gp.y
				for i in props.size():
					var p = props[i]
					_count("PROP")
					if is_instance_valid(p):
						if hits[i] > 0:
							n_bad += 1
							print("BAD PROP ", k, " hz=", hz, " start=", meta[i], " v=(", vx, ",", -spd, ") end=", p.global_position, " ticks_bad=", hits[i])
						p.free()
				await physics_frame
