extends SceneTree
# Glade bounds probe. One subject at a time (fighters push each other apart).
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const GS := preload("res://scripts/stages/glade_stage.gd")
const LEFT := -4.0 * H
const RIGHT := 3.67 * H
var hz := 120
var stage: Node3D
var n_trials := {}
var n_bad := {}
var shown := {}
var peak := {}

func _initialize() -> void:
	_run.call_deferred()

static func line_y(pts: Array, x: float) -> float:
	var lx := x / H
	for i in range(1, pts.size()):
		if lx >= pts[i-1].x and lx <= pts[i].x:
			return lerpf(pts[i-1].y, pts[i].y, inverse_lerp(pts[i-1].x, pts[i].x, lx)) * H
	return NAN

func floor_y(x: float) -> float:
	return line_y(GS.PATH, clampf(x, LEFT + 0.001, RIGHT - 0.001))

func report(mode: String, bad: String, text: String) -> void:
	n_trials[mode] = n_trials.get(mode, 0) + 1
	if bad != "":
		n_bad[mode] = n_bad.get(mode, 0) + 1
		var key := mode + bad
		shown[key] = shown.get(key, 0) + 1
		if shown[key] <= 4:
			print("[BAD] hz=%d %s %s %s" % [hz, mode, bad, text])

func note(key: String, value: float, text: String) -> void:
	if value > peak.get(key, [0.0, ""])[0]:
		peak[key] = [value, text]

func spawn(x: float, y: float, vel := Vector3.ZERO, spin := 0.0, down := false) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(x, y, 0)
	root.add_child(f)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	if vel != Vector3.ZERO or spin != 0.0:
		f.grounded = false
		var com := f.pelvis.global_position
		var w := Vector3.BACK * spin
		for limb: RigidBody3D in f.bodies.values():
			limb.angular_velocity = w
			limb.linear_velocity = vel + w.cross(limb.global_position - com)
	return f

# Runs one fighter and classifies what it did. drive(f, tick) feeds input.
func trial(mode: String, x: float, y: float, vel: Vector3, spin: float, down: bool, secs: float, drive := Callable()) -> Dictionary:
	var f := spawn(x, y, vel, spin, down)
	var r := {dip = 0.0, out = 0.0, top = -99.0, apex = -99.0, ko = "", cross = "", maxdx = 0.0, maxv = 0.0}
	var prev := f.pelvis.global_position
	for t in roundi(secs * hz):
		if drive.is_valid():
			drive.call(f, t)
		await physics_frame
		var p := f.pelvis.global_position
		for limb: RigidBody3D in f.bodies.values():
			var q := limb.global_position
			if q.x >= LEFT and q.x <= RIGHT:
				r.dip = maxf(r.dip, floor_y(q.x) - q.y)
			r.out = maxf(r.out, maxf(LEFT - q.x, q.x - RIGHT))
			r.top = maxf(r.top, q.y)
		r.apex = maxf(r.apex, p.y)
		r.maxdx = maxf(r.maxdx, absf(p.x - x))
		if t > hz / 2:
			r.maxv = maxf(r.maxv, f.pelvis.linear_velocity.length())
		for pts in [GS.LOWER, GS.UPPER]:
			var a := line_y(pts, prev.x)
			var b := line_y(pts, p.x)
			if not is_nan(a) and not is_nan(b) and prev.y > a + 0.02 and p.y < b - 0.02 and r.cross == "":
				r.cross = "t=%d p=%s v=%s deckY=%.2f" % [t, p, f.pelvis.linear_velocity, b]
		prev = p
		if f.health <= 0 and r.ko == "":
			r.ko = "t=%d p=%s" % [t, p]
			break
	var end_below := 0.0
	var end_out := 0.0
	for limb: RigidBody3D in f.bodies.values():
		var q := limb.global_position
		if q.x >= LEFT and q.x <= RIGHT:
			end_below = maxf(end_below, floor_y(q.x) - q.y)
		end_out = maxf(end_out, maxf(LEFT - q.x, q.x - RIGHT))
	r.end = f.pelvis.global_position
	r.end_below = end_below
	r.end_out = end_out
	var desc := "x=%.3f y=%.3f vel=%s spin=%.0f down=%s" % [x, y, vel, spin, down]
	note("fighter floor dip (centre below top, m)", r.dip, desc)
	note("fighter wall overlap (centre past face, m)", r.out, desc)
	note("fighter end below floor (m)", end_below, desc)
	note("fighter end past wall (m)", end_out, desc)
	var bad := ""
	var tail := " %s end=%s endBelow=%.3f endOut=%.3f dip=%.3f maxOut=%.3f topY=%.2f" % [desc, r.end, end_below, end_out, r.dip, r.out, r.top]
	if r.ko != "":
		bad = "KO"
		tail += " ko[%s]" % r.ko
	elif end_below > 0.12 or r.dip > 0.68:
		bad = "FLOOR"
	elif end_out > 0.10 or r.out > 0.85:
		bad = "WALL"
	report(mode, bad, tail)
	if r.cross != "":
		report(mode + ".deckcross", "DECK", desc + " cross[" + r.cross + "] end=" + str(r.end))
	else:
		report(mode + ".deckcross", "", "")
	f.free()
	await physics_frame
	return r

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await physics_frame
	stage = load("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	for i in 3: await physics_frame
	var args := OS.get_cmdline_user_args()
	print("[PROBE] hz=%d kill_x=%.1f kill_y=%.1f walls x=[%.3f,%.3f]" % [hz, stage.kill_x, stage.kill_y, LEFT, RIGHT])
	for m in ["visual", "static", "grid", "ends", "walk", "slam", "lateral", "deck", "rise", "props", "oob"]:
		if args.size() > 0 and not m in args: continue
		var t0 := Time.get_ticks_msec()
		await call("_" + m)
		var keys := n_trials.keys().filter(func(k): return k.begins_with(m))
		for k in keys:
			var kinds := {}
			for s: String in shown:
				if s.begins_with(k) and not s.substr(k.length()).begins_with("."):
					kinds[s.substr(k.length())] = shown[s]
			print("[SUM] hz=%d %s trials=%d pass=%d fail=%d %s" % [hz, k, n_trials[k], n_trials[k] - n_bad.get(k, 0), n_bad.get(k, 0), kinds])
		print("[TIME] %s %.0fs" % [m, (Time.get_ticks_msec() - t0) / 1000.0])
	for k in peak:
		print("[PEAK] hz=%d %s = %.3f at %s" % [hz, k, peak[k][0], peak[k][1]])
	quit(0)

func _static() -> void:
	var space := root.world_3d.direct_space_state
	var x := LEFT + 0.005
	var miss := 0
	var count := 0
	while x < RIGHT:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, floor_y(x) + 0.3, 0), Vector3(x, -3, 0), 1)
		var h := space.intersect_ray(q)
		count += 1
		if h.is_empty() or absf(h.position.y - floor_y(x)) > 0.03:
			miss += 1
			if miss < 5: print("[BAD] static floor ray x=%.3f %s" % [x, h.get("position", null)])
		x += 0.01
	print("[SUM] hz=%d static floor rays=%d miss=%d" % [hz, count, miss])
	for y in [-1.6, -1.0, 0.3, 1.0, 5.0, 20.0, 32.0, 33.0]:
		var out := []
		for dirx in [-1.0, 1.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(0, y, 0), Vector3(dirx * 20, y, 0), 1)
			var h := space.intersect_ray(q)
			out.append(snappedf(h.position.x, 0.001) if not h.is_empty() else null)
		print("[WALL] y=%.1f first world hit x L/R = %s" % [y, out])

func _grid() -> void:
	for hgt in [0.5, 2.0, 5.0, 10.0]:
		var x := LEFT + 0.55
		while x <= RIGHT - 0.55:
			await trial("grid", x, floor_y(x) + hgt, Vector3.ZERO, 0, false, 1.6 if hgt < 5 else 2.2)
			x += 0.3

func _ends() -> void:
	for off in [0.05, 0.2, 0.35, 0.5, 0.65, 0.9]:
		for x in [LEFT + off, RIGHT - off]:
			var r := await trial("ends", x, floor_y(x) + 0.02, Vector3.ZERO, 0, false, 4.0)
			print("[END] hz=%d x=%.3f(local %.3f) movedX=%.3f endx=%.3f settledMaxSpeed=%.2f maxOut=%.3f endOut=%.3f endBelow=%.3f" % [hz, x, x / H, r.maxdx, r.end.x, r.maxv, r.out, r.end_out, r.end_below])
	for lx in [3.55, -3.62, 1.0, -3.1]:
		var r := await trial("ends", lx * H, floor_y(lx * H) + 0.02, Vector3.ZERO, 0, false, 3.0)
		print("[SPAWN] hz=%d local x=%.2f movedX=%.3f maxOut=%.3f endBelow=%.3f settledMaxSpeed=%.2f" % [hz, lx, r.maxdx, r.out, r.end_below, r.maxv])

func _walk() -> void:
	for dirx in [-1.0, 1.0]:
		for running in [false, true]:
			for jumpy in [0, 1, 2]:
				for sx in [-3.0, 0.0, 3.0, (4.0 if dirx > 0 else -4.0)]:
					var drive := func(f: ActiveRagdollFighter, t: int) -> void:
						f.set_move(dirx, running)
						var period := roundi(hz * 0.9)
						if jumpy > 0 and t % period == hz / 4:
							f.press(&"jump", Vector2(dirx, 1))
						if jumpy == 2 and t % period == hz / 2:
							f.press(&"jump", Vector2(dirx, 1))
					await trial("walk", sx, floor_y(sx) + 0.02, Vector3.ZERO, 0, false, 5.0, drive)

func _slam() -> void:
	for v in [15.0, 30.0, 50.0]:
		for dirv in [Vector3.DOWN, Vector3(0.6, -0.8, 0), Vector3(-0.6, -0.8, 0)]:
			for down in [true, false]:
				for spin in [0.0, 26.0]:
					var x := LEFT + 0.55
					while x <= RIGHT - 0.55:
						await trial("slam", x, floor_y(x) + 1.5, dirv * v, spin, down, 1.0)
						x += 0.85

func _lateral() -> void:
	for v in [15.0, 30.0, 50.0, 60.0]:
		for deg in [0.0, 20.0, 45.0, 75.0]:
			for sgn in [-1.0, 1.0]:
				var vel: Vector3 = Vector3(sgn * cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * v
				for x in [LEFT + 0.6, -3.0, 0.0, 3.0, RIGHT - 0.6]:
					for spin in [0.0, -sgn * 20.0]:
						await trial("lateral", x, floor_y(x) + 0.6, vel, spin, true, 1.5)

func _deck() -> void:
	for pts in [GS.LOWER, GS.UPPER]:
		for v in [0.0, 15.0, 30.0, 50.0]:
			for dirv in [Vector3.DOWN, Vector3(0.6, -0.8, 0), Vector3(-0.6, -0.8, 0)]:
				if v == 0.0 and dirv != Vector3.DOWN: continue
				for down in [true, false]:
					for hgt in ([0.3, 1.3, 4.0] if v == 0.0 else [0.6, 1.3]):
						var x: float = pts[0].x * H + 0.1
						while x <= pts[2].x * H:
							await trial("deck", x, line_y(pts, x) + hgt, dirv * v, 0, down, 1.2)
							x += 0.35

func _rise() -> void:
	for v in [8.0, 12.0, 16.0, 25.0]:
		for down in [false, true]:
			var free := await trial("rise", 0.0, floor_y(0) + 0.02, Vector3.UP * v, 0, down, 2.0)
			for x in [-4.0, -3.0, -2.5, -1.4, 1.2, 2.5, 3.5]:
				var r := await trial("rise", x, floor_y(x) + 0.02, Vector3.UP * v, 0, down, 2.0)
				var on := line_y(GS.LOWER if x < 0 else GS.UPPER, x)
				var lost: float = (free.apex - free_base(0.0)) - (r.apex - free_base(x))
				print("[RISE] hz=%d v=%.0f down=%s x=%.2f deckY=%.2f apex=%.2f freeApex=%.2f lost=%.2f end=%s" % [hz, v, down, x, on, r.apex, free.apex, lost, r.end])
	for x in [-4.0, -3.0, -2.5, -1.4, 1.2, 2.5, 3.5]:
		var drive := func(f: ActiveRagdollFighter, t: int) -> void:
			if t == hz / 2 or t == hz * 8 / 10:
				f.press(&"jump", Vector2.UP)
		var r := await trial("rise", x, floor_y(x) + 0.02, Vector3.ZERO, 0, false, 3.0, drive)
		print("[JUMP] hz=%d x=%.2f apexPelvis=%.2f end=%s" % [hz, x, r.apex, r.end])

func free_base(x: float) -> float:
	return floor_y(x)

func _props() -> void:
	for kind in ["crate", "clay_pot", "gold_pot", "fish", "noodles", "nunchaku", "shuriken", "staff"]:
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % kind)
		var cases := []
		var x := LEFT + 0.9
		while x <= RIGHT - 0.9:
			cases.append([x, floor_y(x) + 2.0, Vector3.ZERO])
			cases.append([x, floor_y(x) + 8.0, Vector3.ZERO])
			cases.append([x, floor_y(x) + 1.5, Vector3.DOWN * 50])
			x += 1.3
		for v in [15.0, 30.0, 60.0]:
			for d in [Vector3(1, 0, 0), Vector3(1, -0.5, 0), Vector3(1, 1, 0), Vector3(0.2, -1, 0), Vector3(1, 3, 0)]:
				for sgn in [-1.0, 1.0]:
					for sx in [0.0, sgn * 4.5]:
						cases.append([sx, floor_y(sx) + 1.2, Vector3(d.x * sgn, d.y, 0).normalized() * v])
		for c in cases:
			var prop: WeaponProp = scene.instantiate()
			prop.position = Vector3(c[0], c[1], 0)
			root.add_child(prop)
			var parts: Array = prop._parts.duplicate()
			for part: RigidBody3D in parts:
				part.linear_velocity = c[2]
			var last: Array = []
			var out := 0.0
			var top := -99.0
			for t in roundi(2.5 * hz):
				await physics_frame
				if not is_instance_valid(prop): break
				last = []
				for part in parts:
					if not is_instance_valid(part): continue
					var q: Vector3 = part.global_position
					last.append(q)
					out = maxf(out, maxf(LEFT - q.x, q.x - RIGHT))
					top = maxf(top, q.y)
			var below := 0.0
			var endout := 0.0
			for q: Vector3 in last:
				if q.x >= LEFT and q.x <= RIGHT: below = maxf(below, floor_y(q.x) - q.y)
				endout = maxf(endout, maxf(LEFT - q.x, q.x - RIGHT))
			var bad := "FLOOR" if below > 0.12 else ("WALL" if endout > 0.10 or out > 0.85 else "")
			report("props", bad, "%s x=%.2f y=%.2f vel=%s below=%.3f endOut=%.3f maxOut=%.3f topY=%.2f end=%s" % [kind, c[0], c[1], c[2], below, endout, out, top, last])
			note("prop wall overlap " + kind, out, "x=%.2f y=%.2f vel=%s" % c)
			if is_instance_valid(prop): prop.free()
			await physics_frame

func _oob() -> void:
	# Teleport a settled fighter under the floor footprint: does FT-4 rescue fire?
	for ty in [-2.9, -3.2, -4.0, -5.0, -5.3, -6.0]:
		var f := spawn(0.0, 0.05)
		for i in roundi(0.5 * hz): await physics_frame
		var shift := Vector3(0, ty, 0) - f.pelvis.global_position
		for limb: RigidBody3D in f.bodies.values():
			limb.global_position += shift
		for i in 3: await physics_frame
		print("[OOB] hz=%d under-floor pelvis world y=%.1f -> hp=%d y=%.2f safe=%s" % [hz, ty, f.health, f.pelvis.global_position.y, f._last_safe_pos])
		f.free()
		await physics_frame

func _visual() -> void:
	var inv := stage.global_transform.affine_inverse()
	for mesh: MeshInstance3D in stage.get_node("Scenery").find_children("*", "MeshInstance3D", true, false):
		var xf := inv * mesh.global_transform
		var lo := Vector3.ONE * 1e9
		var hi := -lo
		var lane_lo := [1e9, ""]
		var lane_hi := [-1e9, ""]
		var tris := 0
		for s in mesh.mesh.get_surface_count():
			var arr := mesh.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			var count: int = idx.size() if idx != null and idx.size() > 0 else verts.size()
			for i in range(0, count, 3):
				var tri := []
				for k in 3:
					tri.append(xf * verts[idx[i+k] if idx != null and idx.size() > 0 else i+k])
				for v: Vector3 in tri:
					lo = lo.min(v); hi = hi.max(v)
				# cross section of the triangle with the fighting plane z=0, floor height band
				for k in 3:
					var a: Vector3 = tri[k]
					var b: Vector3 = tri[(k+1)%3]
					if a.z * b.z <= 0.0 and a.z != b.z:
						var c := a.lerp(b, a.z / (a.z - b.z))
						if c.y > -0.3 and c.y < 0.6:
							if c.x < lane_lo[0]: lane_lo = [c.x, c]
							if c.x > lane_hi[0]: lane_hi = [c.x, c]
		if mesh.name == &"dirt":
			_dirt(mesh, xf)
		print("[MESH] %s aabb x=[%.2f,%.2f] y=[%.2f,%.2f] z=[%.2f,%.2f] z0-section(y -0.3..0.6) xmin=%s xmax=%s" % [mesh.name, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z, lane_lo[1], lane_hi[1]])
	var cam: Camera3D = stage.get_node("Camera3D")
	print("[CAM] local pos=%s fov=%.0f" % [cam.position, cam.fov])

# Visible dirt top on the fighting plane versus the collision PATH (local units).
func _dirt(mesh: MeshInstance3D, xf: Transform3D) -> void:
	var f := mesh.mesh.get_faces()
	var worst := [0.0, 0.0]
	var row := []
	var x := -4.0
	while x <= 3.6701:
		var top := -99.0
		for i in range(0, f.size(), 3):
			var h = Geometry3D.ray_intersects_triangle(Vector3(x, 5, 0.0013), Vector3.DOWN, xf * f[i], xf * f[i+1], xf * f[i+2])
			if h != null: top = maxf(top, h.y)
		var d: float = top - line_y(GS.PATH, x * H) / H
		if absf(d) > absf(worst[0]): worst = [d, x]
		x += 0.1
	for ex in [-6.0, -4.5, -4.2, 4.0, 4.5, 6.0]:
		var top := -99.0
		for i in range(0, f.size(), 3):
			var h = Geometry3D.ray_intersects_triangle(Vector3(ex, 5, 0.0013), Vector3.DOWN, xf * f[i], xf * f[i+1], xf * f[i+2])
			if h != null: top = maxf(top, h.y)
		row.append([ex, snappedf(top, 0.001)])
	print("[DIRT] max (visible top - collider) inside floor = %.3f local at x=%.2f; visible top beyond ends %s" % [worst[0], worst[1], row])
