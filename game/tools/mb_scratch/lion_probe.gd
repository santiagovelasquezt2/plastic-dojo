extends SceneTree
## Scratch bounds probe for lion_temple. Args after --: static floor decks up lateral props oob
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const LIMIT := 283.0 / 46.25 * H
const SIDE := 84.0 / 46.25 * H
const BRIDGE := 155.0 / 46.25 * H
var arena: Node3D
var stage: Node3D
var hz := 60
var total := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(q)


func _new_stage() -> void:
	if arena:
		arena.free()
		await physics_frame
	arena = Node3D.new()
	root.add_child(arena)
	stage = load("res://scenes/stages/lion_temple.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	arena.add_child(stage)
	await physics_frame
	await physics_frame


func _spawn(p: Vector3, v: Vector3, spin: float, downed: bool) -> ActiveRagdollFighter:
	var a: ActiveRagdollFighter = FIGHTER.instantiate()
	a.position = p
	arena.add_child(a)
	a.knocked_down = downed
	a._down_time = 1.0 if downed else 0.0
	a.grounded = false
	var com := a.pelvis.global_position
	for limb: RigidBody3D in a.bodies.values():
		limb.collision_mask &= ~4 # isolate from other fighters
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = v + (Vector3.BACK * spin).cross(limb.global_position - com)
	return a


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	var what := OS.get_cmdline_user_args()
	print("[PROBE] hz=", hz, " args=", what)
	await _new_stage()
	if "static" in what: _static()
	if "floor" in what: await _floor()
	if "decks" in what: await _decks()
	if "up" in what: await _up()
	if "lateral" in what: await _lateral()
	if "props" in what: await _props()
	if "oob" in what: await _oob()
	print("[PROBE] DONE total=%d bad=%d" % [total, bad])
	quit(0)


func _static() -> void:
	for n in ["Floor", "Walls", "LeftShelf", "RightShelf", "Bridge", "Arch"]:
		var b := stage.get_node_or_null(n)
		if b == null:
			continue
		var cnt := 0
		for s in b.get_children():
			if s is CollisionShape3D:
				cnt += 1
				var sh: Shape3D = s.shape
				var lo := Vector3(INF, INF, INF)
				var hi := -lo
				var pts: PackedVector3Array
				if sh is ConvexPolygonShape3D: pts = sh.points
				elif sh is ConcavePolygonShape3D: pts = sh.get_faces()
				elif sh is BoxShape3D:
					var e: Vector3 = sh.size / 2
					pts = PackedVector3Array([-e, e])
				for q in pts:
					var w: Vector3 = s.to_global(q)
					lo = lo.min(w); hi = hi.max(w)
				print("[STATIC] %s/%s %s layer=%d mask=%d lo=%s hi=%s" % [n, s.name, sh.get_class(), b.collision_layer, b.collision_mask, lo, hi])
			elif s is StaticBody3D:
				for c in s.get_children():
					cnt += 1
		print("[STATIC] %s children=%d layer=%d" % [n, cnt, b.collision_layer])
	print("[STATIC] kill_x=%s kill_y=%s oob(11.0,0)=%s oob(11.6,0)=%s oob(0,-2.4)=%s oob(0,-2.6)=%s oob(0,-3.5)=%s" % [stage.kill_x, stage.kill_y,
		stage.is_out_of_bounds(Vector3(11, 0, 0)), stage.is_out_of_bounds(Vector3(11.6, 0, 0)),
		stage.is_out_of_bounds(Vector3(0, -2.4, 0)), stage.is_out_of_bounds(Vector3(0, -2.6, 0)), stage.is_out_of_bounds(Vector3(0, -3.5, 0))])
	# surface sweep (rays) at 0.05 m: gaps in floor / decks
	var gaps := []
	var x := -11.0
	while x <= 11.0:
		var h := _ray(Vector3(x, 1.0, 0), Vector3(x, -3.0, 0), 1)
		var inside := absf(x) <= LIMIT - 0.01
		if inside and h.is_empty(): gaps.append(x)
		if not inside and not h.is_empty() and h.normal.y > 0.5 and x < 11.2: gaps.append("lip %.2f" % x)
		x += 0.05
	print("[STATIC] floor ray gaps (x): ", gaps)
	for z in [-1.6, -1.0, 0.0, 1.0, 1.6, 1.75, 2.0]:
		var h := _ray(Vector3(0, 1.0, z), Vector3(0, -3.0, z), 1)
		print("[STATIC] floor at z=%.2f hit=%s" % [z, not h.is_empty()])
	for z in [-1.6, 0.0, 1.6, 1.8, 3.0]:
		var h := _ray(Vector3(-LIMIT - 1.0, 2.0, z), Vector3(-LIMIT + 1.0, 2.0, z), 1)
		print("[STATIC] west wall z=%.2f hit=%s at=%s" % [z, not h.is_empty(), h.get("position", "-")])


# drop families ------------------------------------------------------------
func _run_batch(label: String, sites: Array, cfgs: Array, secs: float, surf_mask: int) -> void:
	# site: [x, surface_y]; cfg: [h, vy, spin, downed, vx]
	var cache := {}
	for cfg in cfgs:
		var probes := []
		for s in sites:
			var a := _spawn(Vector3(s[0], s[1] + 1.15 + cfg[0], 0), Vector3(cfg[4], -cfg[1], 0), cfg[2], cfg[3])
			probes.append([a, s, 0, 0, 0.0, 0.0])
		for _t in roundi(secs * hz):
			await physics_frame
			for p in probes:
				var a: ActiveRagdollFighter = p[0]
				var below := false
				for limb: RigidBody3D in a.bodies.values():
					var at := limb.global_position
					var key := roundi(at.x * 40.0) + 100000 * surf_mask
					var sy: float
					if cache.has(key):
						sy = cache[key]
					else:
						var rh := _ray(Vector3(at.x, p[1][1] + 1.0, 0), Vector3(at.x, p[1][1] - 2.0, 0), surf_mask)
						sy = rh.position.y if not rh.is_empty() and rh.normal.y > 0.5 else -999.0
						cache[key] = sy
					if sy > -900.0 and at.y < sy - 0.05 and absf(at.x - p[1][0]) < 3.0:
						below = true
						p[4] = minf(p[4], at.y - sy)
				p[2] = p[2] + 1 if below else 0
				p[3] = maxi(p[3], p[2])
		for p in probes:
			total += 1
			var a: ActiveRagdollFighter = p[0]
			var pel := a.pelvis.global_position
			var ko := a.health <= 0
			if p[3] > 2 or pel.y < p[1][1] - 0.5 or ko:
				bad += 1
				print("[ESC] %s hz=%d x=%.2f surf=%.2f cfg(h=%.1f vy=%.0f spin=%.0f down=%s vx=%.0f) streak=%d depth=%.2f final=%s hp=%d" %
					[label, hz, p[1][0], p[1][1], cfg[0], cfg[1], cfg[2], cfg[3], cfg[4], p[3], p[4], pel, a.health])
			p[0].free()
		await physics_frame


func _floor() -> void:
	var sites := []
	var x := -LIMIT + 0.1
	while x < LIMIT - 0.05:
		sites.append([x, 0.0])
		x += 0.25
	var cfgs := []
	for d in [true, false]:
		for spin in [0.0, -26.0]:
			for hv in [[0.0, 0.0], [6.0, 0.0], [0.5, 15.0], [1.0, 30.0], [2.0, 50.0], [3.0, 50.0]]:
				cfgs.append([hv[0], hv[1], spin, d, 0.0])
	for hv in [[1.0, 30.0, 8.0], [1.0, 30.0, -8.0], [0.5, 50.0, 20.0], [0.5, 50.0, -20.0]]:
		cfgs.append([hv[0], hv[1], 14.0, true, hv[2]])
	await _run_batch("floor", sites, cfgs, 0.7, 1)
	print("[PROBE] floor done sites=%d cfgs=%d" % [sites.size(), cfgs.size()])


func _decks() -> void:
	var cfgs := []
	for d in [true, false]:
		for spin in [0.0, -26.0]:
			for hv in [[0.0, 0.0], [5.0, 0.0], [0.5, 15.0], [1.0, 30.0], [2.0, 50.0]]:
				cfgs.append([hv[0], hv[1], spin, d, 0.0])
	for nm in [["LeftShelf", -227.0, -99.0, SIDE], ["RightShelf", 99.0, 227.0, SIDE], ["Bridge", -88.0, 88.0, BRIDGE]]:
		var sites := []
		var x: float = nm[1] / 46.25 * H + 0.1
		while x < nm[2] / 46.25 * H - 0.05:
			sites.append([x, nm[3]])
			x += 0.25
		await _run_batch(nm[0], sites, cfgs, 0.7, 2)
		print("[PROBE] deck %s done sites=%d" % [nm[0], sites.size()])


func _up() -> void:
	# launch upward from below each deck: must end up on/above deck or fall back to floor, never wedged/lost
	for cfg in [["LeftShelf", -6.0, SIDE], ["RightShelf", 6.0, SIDE], ["Bridge", 0.0, BRIDGE], ["Bridge", 2.2, BRIDGE], ["Bridge", -2.9, BRIDGE]]:
		for d in [true, false]:
			for v in [5.0, 9.0, 14.0, 20.0, 35.0]:
				for vx in [0.0, 6.0]:
					var a := _spawn(Vector3(cfg[1], 1.2, 0), Vector3(vx, v, 0), 0.0, d)
					var peak := -INF
					var stuck := 0
					for _t in roundi(2.5 * hz):
						await physics_frame
						peak = maxf(peak, a.pelvis.global_position.y)
					var pel := a.pelvis.global_position
					total += 1
					var ok := a.health > 0 and pel.y > 0.3 and absf(pel.x) < LIMIT + 0.1
					if not ok:
						bad += 1
					print("[UP] %s %s hz=%d x=%.1f v=%.0f vx=%.0f down=%s peak=%.2f final=%s hp=%d" % [cfg[0], "OK" if ok else "BAD", hz, cfg[1], v, vx, d, peak, pel, a.health])
					a.free()
					await physics_frame


func _lateral() -> void:
	var rows := []
	for start in [[-9.0, 0.0], [-10.0, 0.0], [9.0, 0.0], [-7.0, SIDE], [7.0, SIDE], [-2.5, BRIDGE], [2.5, BRIDGE], [-6.0, 0.0]]:
		for d in [true, false]:
			for speed in [20.0, 30.0, 40.0, 50.0, 60.0]:
				for ang in [0.0, 25.0, -20.0, 45.0]:
					for dirn in [-1.0, 1.0]:
						rows.append([start[0], start[1], d, speed, ang, dirn])
	# batch 40 at a time
	var i := 0
	while i < rows.size():
		var batch := rows.slice(i, i + 40)
		i += 40
		var acts := []
		for r in batch:
			var v: Vector3 = Vector3(cos(deg_to_rad(r[4])) * r[5], sin(deg_to_rad(r[4])), 0) * r[3]
			acts.append([_spawn(Vector3(r[0], r[1] + 1.15, 0), v, 0.0, r[2]), 0.0, 0.0, false])
		for _t in roundi(2.5 * hz):
			await physics_frame
			for e in acts:
				var a: ActiveRagdollFighter = e[0]
				if not is_instance_valid(a): continue
				for limb: RigidBody3D in a.bodies.values():
					e[1] = maxf(e[1], absf(limb.global_position.x))
					if limb.global_position.y < -0.3 and absf(limb.global_position.x) < LIMIT: e[3] = true
				e[2] = maxf(e[2], absf(a.pelvis.global_position.x))
		for k in acts.size():
			var r: Array = batch[k]
			var a: ActiveRagdollFighter = acts[k][0]
			var pel := a.pelvis.global_position
			total += 1
			var esc: bool = acts[k][1] > LIMIT + 0.85 or acts[k][3] or a.health <= 0 or absf(pel.x) > LIMIT + 0.05
			if esc:
				bad += 1
				print("[LAT] hz=%d start=(%.1f,%.2f) down=%s v=%.0f ang=%.0f dir=%.0f maxLimbX=%.2f maxPelX=%.2f subfloor=%s final=%s hp=%d" %
					[hz, r[0], r[1], r[2], r[3], r[4], r[5], acts[k][1], acts[k][2], acts[k][3], pel, a.health])
			a.free()
		await physics_frame


func _props() -> void:
	var names := ["crate", "clay_pot", "staff", "shuriken", "fish", "gold_pot", "nunchaku", "noodles"]
	for nm in names:
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % nm)
		var cases := []
		for x in [-10.0, -8.3, -6.0, -3.6, -3.2, -1.0, 0.0, 3.2, 3.6, 6.0, 8.3, 10.0]:
			for sy in [0.0, SIDE, BRIDGE]:
				for v in [[0, -10], [0, -25], [0, -40], [0, 0]]:
					cases.append([x, sy, Vector3(v[0], v[1], 0)])
		for sx in [-9.0, 9.0, -4.0]:
			for sp in [10.0, 25.0, 40.0]:
				for dirn in [-1.0, 1.0]:
					for ang in [0.0, 30.0]:
						cases.append([sx, 0.5, Vector3(cos(deg_to_rad(ang)) * dirn, sin(deg_to_rad(ang)), 0) * sp])
		var props := []
		for c in cases:
			var p: RigidBody3D = scene.instantiate()
			arena.add_child(p)
			p.global_position = Vector3(c[0], c[1] + 1.0, 0)
			p.linear_velocity = c[2]
			props.append([p, c, 0.0, INF, 0.0])
		for _t in roundi(2.5 * hz):
			await physics_frame
			for e in props:
				if not is_instance_valid(e[0]) or e[0].is_queued_for_deletion(): continue
				var p: RigidBody3D = e[0]
				e[2] = maxf(e[2], absf(p.global_position.x))
				e[3] = minf(e[3], p.global_position.y)
		var esc := 0
		for e in props:
			total += 1
			if not is_instance_valid(e[0]) or e[0].is_queued_for_deletion():
				continue
			var p: RigidBody3D = e[0]
			var pos := p.global_position
			var surf: float = e[1][1]
			var floor_esc: bool = e[3] < -0.3 and absf(e[1][0]) < LIMIT - 0.3
			if floor_esc or e[2] > LIMIT + 0.5 or pos.y < -0.3:
				bad += 1; esc += 1
				print("[PROP] %s hz=%d start=(%.1f,%.2f) v=%s maxX=%.2f minY=%.2f final=%s" % [nm, hz, e[1][0], e[1][1], e[1][2], e[2], e[3], pos])
		print("[PROP] %s cases=%d escapes=%d" % [nm, cases.size(), esc])
		for e in props:
			if is_instance_valid(e[0]): e[0].free()
		await physics_frame


func _oob() -> void:
	# drop fighters below floor / outside walls and check what stage does
	for pos in [Vector3(0, -2.0, 0), Vector3(0, -2.7, 0), Vector3(0, -3.6, 0), Vector3(0, -4.5, 0), Vector3(11.0, 0.5, 0), Vector3(11.6, 0.5, 0), Vector3(14.0, 1.0, 0), Vector3(19.0, 1, 0)]:
		var a := _spawn(pos, Vector3.ZERO, 0.0, true)
		a.grounded = false
		var first_ko := -1
		var min_y := 0.0
		for t in 60:
			await physics_frame
			min_y = minf(min_y, a.pelvis.global_position.y)
			if a.health <= 0 and first_ko < 0: first_ko = t
		print("[OOB] spawn=%s hp=%d ko_tick=%d final=%s minY=%.2f" % [pos, a.health, first_ko, a.pelvis.global_position, min_y])
		a.free()
		await physics_frame
