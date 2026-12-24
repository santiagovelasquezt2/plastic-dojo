extends SceneTree
## Static audit: scenery triangles against stage colliders, in stage-local units.
## "slice" = mesh cut by the plane z=const. "proj" = silhouette seen by the
## opening camera, mapped onto z=0. Read-only; prints a summary.

const STEP := 0.05
const MATCH := 1.7 # matches scale stages by Fighter.H
const TOL := 0.03 / MATCH # 3 cm at match scale, in stage-local units
const OFF_PLANE := 0.0013 # keep z slices off coplanar vertices
const STAGES := {
	"windmill": ["sky", "wheat", "petal", "canvas", "sailwood"],
	"whale_restaurant": ["sky", "water", "basket"],
}
var tris := [] # [name, a, b, c]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in STAGES:
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % id).instantiate()
		root.add_child(stage)
		await physics_frame
		await physics_frame
		await _audit(id, stage)
		stage.free()
	quit()


func _collect(stage: Node3D, skip: Array) -> void:
	tris.clear()
	var census := []
	for m: MeshInstance3D in stage.get_node("Scenery").find_children("*", "MeshInstance3D", true, false):
		var xf := stage.global_transform.affine_inverse() * m.global_transform
		var box := xf * m.get_aabb()
		census.append("%s x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]%s" % [m.name, box.position.x, box.end.x,
			box.position.y, box.end.y, box.position.z, box.end.z, " SKIP" if String(m.name) in skip else ""])
		if String(m.name) in skip:
			continue
		var f := m.mesh.get_faces()
		for i in range(0, f.size(), 3):
			tris.append([String(m.name), xf * f[i], xf * f[i+1], xf * f[i+2]])
	print("MESHES\n  " + "\n  ".join(PackedStringArray(census)))


# Triangles reduced to 2D: [name, p, q, r] in the XY plane.
func _project(cam: Vector3) -> Array:
	var out := []
	for t in tris:
		var v := [t[0]]
		for i in range(1, 4):
			var p: Vector3 = t[i]
			var k := cam.z / (cam.z - p.z)
			v.append(Vector2(cam.x + (p.x - cam.x) * k, cam.y + (p.y - cam.y) * k))
		out.append(v)
	return out


# Slice segments [name, p, q, flatness] where the mesh crosses z = z0.
func _slice(z0: float) -> Array:
	var out := []
	for t in tris:
		var pts := []
		for e in [[1, 2], [2, 3], [3, 1]]:
			var a: Vector3 = t[e[0]]
			var b: Vector3 = t[e[1]]
			if (a.z - z0) * (b.z - z0) < 0.0:
				var p := a.lerp(b, (z0 - a.z) / (b.z - a.z))
				pts.append(Vector2(p.x, p.y))
		if pts.size() == 2:
			var d: Vector2 = pts[1] - pts[0]
			if d.length() > 0.0001:
				out.append([t[0], pts[0], pts[1], absf(d.x) / d.length()])
	return out


# Heights where the slice crosses x, as [y, name, flatness].
func _cross(segs: Array, x: float) -> Array:
	var out := []
	for s in segs:
		var p: Vector2 = s[1]
		var q: Vector2 = s[2]
		if (p.x - x) * (q.x - x) <= 0.0 and absf(q.x - p.x) > 0.00001:
			out.append([lerpf(p.y, q.y, (x - p.x) / (q.x - p.x)), s[0], s[3]])
	return out


# Union of projected coverage at x, as [[ylo, yhi, name_of_top]].
func _cover(flat: Array, x: float) -> Array:
	var spans := []
	for t in flat:
		var ys := []
		for e in [[1, 2], [2, 3], [3, 1]]:
			var p: Vector2 = t[e[0]]
			var q: Vector2 = t[e[1]]
			if (p.x - x) * (q.x - x) <= 0.0 and absf(q.x - p.x) > 0.00001:
				ys.append(lerpf(p.y, q.y, (x - p.x) / (q.x - p.x)))
		if ys.size() >= 2:
			spans.append([ys.min(), ys.max(), t[0]])
	spans.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for s in spans:
		if out.is_empty() or s[0] > out[-1][1] + 0.012:
			out.append(s.duplicate())
		elif s[1] > out[-1][1]:
			out[-1][1] = s[1]
			out[-1][2] = s[2]
	return out


# Highest visible height in [y-0.3, y+0.3]; else the nearest below (to -1.2).
func _near(heights: Array, y: float) -> Array:
	var best := []
	var below := []
	for h in heights:
		if h[0] >= y - 0.3 and h[0] <= y + 0.3:
			if best.is_empty() or h[0] > best[0]:
				best = h
		elif h[0] < y and h[0] > y - 1.2:
			if below.is_empty() or h[0] > below[0]:
				below = h
	return best if not best.is_empty() else below


func _segments(stage: Node3D) -> Array:
	var out := [] # [body, a, b, half_depth]
	for body: StaticBody3D in stage.find_children("*", "StaticBody3D", true, false):
		if body.name == &"Walls":
			continue
		for c in body.get_children():
			if c is CollisionShape3D and c.shape is ConvexPolygonShape3D:
				var p: PackedVector3Array = c.shape.points
				var owner_name := String(body.name if body.name != &"SolidSlab" else body.get_parent().name)
				out.append([owner_name, Vector2(p[0].x, p[0].y), Vector2(p[1].x, p[1].y), -p[0].z])
	return out


func _stats(label: String, rows: Array) -> void:
	# rows: [x, collider_y, mesh_y or null, mesh name]
	var miss := []
	var bad := []
	var deltas := []
	for r in rows:
		if r[2] == null:
			miss.append(r[0])
		else:
			var d: float = r[1] - r[2]
			deltas.append(d)
			if absf(d) > TOL:
				bad.append(r)
	deltas.sort()
	var line := "  %s n=%d unsupported=%d over3cm=%d" % [label, rows.size(), miss.size(), bad.size()]
	if not deltas.is_empty():
		line += " delta(col-mesh) min=%.3f med=%.3f max=%.3f (med %+.1f cm match)" % [deltas[0], deltas[deltas.size() / 2], deltas[-1], deltas[deltas.size() / 2] * MATCH * 100]
	print(line)
	if not miss.is_empty():
		print("    unsupported x: ", _runs(miss))
	# Contiguous runs of one sign, with the worst sample.
	var run := []
	for r in bad + [null]:
		if r != null and (run.is_empty() or (r[0] - run[-1][0] < STEP * 1.5 and signf(r[1] - r[2]) == signf(run[-1][1] - run[-1][2]))):
			run.append(r)
			continue
		if run.size() >= 3:
			var worst: Array = run[0]
			for s in run:
				if absf(s[1] - s[2]) > absf(worst[1] - worst[2]):
					worst = s
			print("    x[%.2f,%.2f] worst@%.2f col=%.3f mesh=%.3f d=%+.3f %s" % [run[0][0], run[-1][0],
				worst[0], worst[1], worst[2], worst[1] - worst[2], worst[3]])
		run = [] if r == null else [r]


func _runs(xs: Array) -> String:
	var out := []
	var a: float = xs[0]
	var b: float = xs[0]
	for x in xs.slice(1) + [INF]:
		if x - b < STEP * 1.5:
			b = x
			continue
		out.append("[%.2f,%.2f]" % [a, b])
		a = x
		b = x
	return " ".join(PackedStringArray(out))


func _audit(id: String, stage: Node3D) -> void:
	print("\n==== ", id, " units=stage-local; x1.70 = match metres")
	_collect(stage, STAGES[id])
	if id == "windmill":
		_hand_check(stage)
	var cam: Vector3 = (stage.get_node("Camera3D") as Camera3D).position
	var flat := _project(cam)
	var segs := _segments(stage)
	var slices := {}
	var bodies := {}
	print("SEGMENTS")
	for s in segs:
		if not bodies.has(s[0]):
			bodies[s[0]] = []
		bodies[s[0]].append(s)
	for b in bodies:
		var line := "  %s hd=%.2f:" % [b, bodies[b][0][3]]
		for s in bodies[b]:
			line += " (%.3f,%.3f)-(%.3f,%.3f)" % [s[1].x, s[1].y, s[2].x, s[2].y]
		print(line)

	print("TOPS")
	for b in bodies:
		var list: Array = bodies[b]
		var x0: float = list[0][1].x
		var x1: float = list[-1][2].x
		var hd: float = list[0][3]
		var views := {"proj": null, "z0": 0.0, "zfront": hd - 0.01, "zback": -hd + 0.01}
		for view in views:
			var rows := []
			var z = views[view]
			if z != null and not slices.has(z):
				slices[z] = _slice(z + OFF_PLANE)
			var x := x0 + 0.005
			while x < x1:
				var y := 0.0
				for s in list:
					if x >= s[1].x and x <= s[2].x:
						y = lerpf(s[1].y, s[2].y, (x - s[1].x) / (s[2].x - s[1].x))
				var heights := []
				if z == null:
					for span in _cover(flat, x):
						heights.append([span[1], span[2]])
				else:
					heights = _cross(slices[z], x)
				var hit := _near(heights, y)
				rows.append([x, y, null, ""] if hit.is_empty() else [x, y, hit[0], hit[1]])
				x += STEP
			_stats("%s/%s" % [b, view], rows)
		# Visible continuation past each end at the collider height.
		for end in [[x0, -1.0, list[0][1].y], [x1, 1.0, list[-1][2].y]]:
			for view in ["proj", "z0"]:
				var reach := 0.0
				var names := {}
				for i in range(1, 81):
					var x: float = end[0] + end[1] * STEP * 0.5 * i
					var found := ""
					if view == "proj":
						for span in _cover(flat, x):
							if absf(span[1] - end[2]) < 0.1:
								found = span[2]
					else:
						for h in _cross(slices[0.0], x):
							if absf(h[0] - end[2]) < 0.1:
								found = h[1]
					if found == "":
						if STEP * 0.5 * i - reach > 0.1:
							break
					else:
						reach = STEP * 0.5 * i
						names[found] = true
				print("    end %s x=%.3f %s visible beyond=%.3f %s" % ["L" if end[1] < 0 else "R", end[0], view, reach, names.keys()])

	# Flat visible surfaces near the lane that carry no collider.
	print("UNCOVERED flat mesh tops in z0 slice (len>=0.3, y>-1.0)")
	if not slices.has(0.0):
		slices[0.0] = _slice(OFF_PLANE)
	var runs := [] # [x0,x1,y0,ylast,ymin,ymax,name]
	var x := -12.0
	while x <= 12.0:
		var hs := _cross(slices[0.0], x).filter(func(h): return h[2] > 0.82 and h[0] > -1.0)
		hs.sort_custom(func(a, b): return a[0] > b[0])
		var last := INF
		for h in hs:
			if last - h[0] < 0.2:
				continue
			last = h[0]
			var covered := false
			for s in segs:
				if x >= s[1].x - 0.05 and x <= s[2].x + 0.05:
					var y := lerpf(s[1].y, s[2].y, clampf((x - s[1].x) / (s[2].x - s[1].x), 0, 1))
					covered = covered or absf(y - h[0]) < 0.25
			if covered:
				continue
			var joined := false
			for r in runs:
				if r[6] == h[1] and x - r[1] < 0.11 and absf(r[3] - h[0]) < 0.08:
					r[1] = x
					r[3] = h[0]
					r[4] = minf(r[4], h[0])
					r[5] = maxf(r[5], h[0])
					joined = true
					break
			if not joined:
				runs.append([x, x, h[0], h[0], h[0], h[0], h[1]])
		x += STEP
	for r in runs:
		if r[1] - r[0] >= 0.299:
			print("  %s x[%.2f,%.2f] y[%.2f,%.2f]" % [r[6], r[0], r[1], r[4], r[5]])

	var walls := stage.get_node_or_null("Walls")
	if walls:
		print("WALLS")
		for c: CollisionShape3D in walls.get_children():
			var size: Vector3 = c.shape.size
			var inner := c.position.x - signf(c.position.x) * size.x * 0.5
			print("  %s inner x=%.3f y[%.2f,%.2f] z±%.2f" % [c.name, inner, c.position.y - size.y * 0.5, c.position.y + size.y * 0.5, size.z * 0.5])
			for y in [0.1, 0.5, 1.0, 2.0, 3.0, 3.8, 4.5, 5.5, 6.5]:
				for view in ["proj", "z0"]:
					# Inner-most visible edge of timber within 0.6 of the wall face.
					var found := []
					var i := -60
					while i <= 60:
						var px := inner + i * 0.01
						var hit := false
						for t in (flat if view == "proj" else []):
							if t[0] == "timber" and Geometry2D.point_is_inside_triangle(Vector2(px, y), t[1], t[2], t[3]):
								hit = true
								break
						if view == "z0":
							var n := 0
							for h in _cross(slices[0.0], px):
								if h[1] == "timber" and absf(h[0] - y) < 0.08:
									n += 1
							hit = n > 0
						if hit:
							found.append(px)
						i += 1
					print("    y=%.1f %s post x=%s" % [y, view, "none" if found.is_empty() else "[%.2f,%.2f]" % [found[0], found[-1]]])

	if id == "windmill":
		_sails(stage, cam)
	else:
		_water(stage)
	await _prop_drops(stage, bodies)


# build_stage_windmill.py: HUB = p(296,65,23), so projection must return pixel (296,65).
func _hand_check(stage: Node3D) -> void:
	var cam: Vector3 = stage.get_node("Camera3D").position
	var hub: Vector3 = stage.get_node("Scenery/sailwood").position
	var t := cam.z / (cam.z - hub.z)
	var got := Vector2(cam.x + (hub.x - cam.x) * t, cam.y + (hub.y - cam.y) * t)
	var want := Vector2((296.0 - 320.0) / 39.0, (280.0 - 65.0) / 39.0)
	print("HAND CHECK mesh hub=", hub, " projected=", got, " expected=", want, " err=", got.distance_to(want))


# Drop a crate onto each one-way deck with the collision mask loose props use.
func _prop_drops(stage: Node3D, bodies: Dictionary) -> void:
	for b: String in bodies:
		if not stage.get_node(b).is_in_group(&"one_way_platform"):
			continue
		var list: Array = bodies[b]
		var seg: Array = list[list.size() / 2]
		var at: Vector2 = seg[1].lerp(seg[2], 0.5)
		var crate := load("res://scenes/props/crate.tscn").instantiate() as RigidBody3D
		crate.position = stage.to_global(Vector3(at.x, at.y + 0.6, 0))
		root.add_child(crate)
		var mask := crate.collision_mask
		for i in 90:
			await physics_frame
		var end := stage.to_local(crate.global_position)
		print("PROP DROP %s x=%.2f deck y=%.3f mask=%d crate end y=%.3f %s" % [b, at.x, at.y, mask, end.y,
			"FELL THROUGH" if end.y < at.y - 0.1 else "held"])
		crate.free()


# Blade axis angles, deg mod 90, from the far timber/canvas of the mesh itself.
func _arm_phase(stage: Node3D) -> void:
	for label in ["sailwood", "canvas"]:
		var m: MeshInstance3D = stage.get_node("Scenery/" + label)
		var sum := Vector2.ZERO
		var n := 0
		for v in m.mesh.get_faces():
			var p := Vector2(v.x, v.y)
			if p.length() > 3.8:
				sum += Vector2.from_angle(4.0 * p.angle())
				n += 1
		print("ARM PHASE %s mesh=%.1f deg collider=%.1f deg (mod 90, n=%d)" % [label,
			fposmod(rad_to_deg(sum.angle()) / 4.0, 90.0), fposmod(rad_to_deg(stage.START), 90.0), n])


func _sails(stage: Node3D, cam: Vector3) -> void:
	var node := stage.get_node("Scenery").find_child("sailwood", true, false) as MeshInstance3D
	var cloth := stage.get_node("Scenery").find_child("canvas", true, false) as MeshInstance3D
	var hub: Vector3 = stage._hub
	_arm_phase(stage)
	print("SAILS hub collider=", hub, " mesh=", node.position, " radius=", stage.RADIUS)
	for i in 4:
		var angle: float = stage.START + i * PI / 2
		var turned := []
		for m: MeshInstance3D in [node, cloth]:
			var f := m.mesh.get_faces()
			for j in range(0, f.size(), 3):
				var v := [String(m.name)]
				for k in 3:
					var p: Vector3 = m.transform * f[j+k]
					var s := cam.z / (cam.z - p.z)
					var q := Vector2(cam.x + (p.x - cam.x) * s - hub.x, cam.y + (p.y - cam.y) * s - hub.y)
					v.append(q.rotated(-angle))
				turned.append(v)
		var line := "  blade %d:" % i
		var tip := 0.0
		for t in turned:
			for k in range(1, 4):
				if absf(t[k].y) < 0.8 and t[k].x > 0:
					tip = maxf(tip, t[k].x)
		line += " tip r=%.3f (collider %.3f)" % [tip, stage.RADIUS + 0.07]
		for r in [2.6, 3.0, 3.5, 4.0, 4.5, 4.9]:
			var wood := _cover(turned.filter(func(t): return t[0] == "sailwood"), r).filter(func(s): return s[0] < 0.9 and s[1] > -0.9)
			if not wood.is_empty():
				line += " | r=%.1f wood b[%.2f,%.2f]" % [r, wood[0][0], wood[-1][1]]
		print(line)


func _water(stage: Node3D) -> void:
	var shape: CollisionShape3D = stage.get_node("WaterHazard/WaterVolume")
	var size: Vector3 = shape.shape.size
	var p := shape.position
	print("WATER volume x[%.2f,%.2f] y[%.3f,%.3f] z[%.2f,%.2f]" % [p.x - size.x/2, p.x + size.x/2,
		p.y - size.y/2, p.y + size.y/2, p.z - size.z/2, p.z + size.z/2])
	var mesh := stage.get_node("Scenery").find_child("water", true, false) as MeshInstance3D
	var lo := INF
	var hi := -INF
	for v in mesh.mesh.get_faces():
		var q := mesh.transform * v
		lo = minf(lo, q.y)
		hi = maxf(hi, q.y)
	print("  visible water y[%.3f,%.3f] box %s" % [lo, hi, mesh.transform * mesh.get_aabb()])
	print("  kill_x local=%.3f (scaled match) %.3f (scale 1); kill_y local=%.3f" % [stage.kill_x / ActiveRagdollFighter.H, stage.kill_x, stage.kill_y / ActiveRagdollFighter.H])
