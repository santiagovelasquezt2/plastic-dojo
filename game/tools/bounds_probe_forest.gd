extends SceneTree
## Staring Forest containment sweep (audit only). Every case runs in its own
## World3D, so hundreds of real fighters/props step in parallel without touching.
## Env: FOREST_SUITE=static,drop,knock,walk,act,stack,grab,prop  FOREST_HZ=60,120
##      FOREST_ONLY=<substring of case id> (replay)  FOREST_WORLDS=40  FOREST_TRACE=1
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := "res://scenes/stages/staring_forest.tscn"
const PPM := 45.0 / 1.7
const WALL_IN := 12.338889 - 0.25
const WALL_OUT := 12.338889 + 0.25
const WALL_TOP := 22.0
const TOL := 0.06
const GAMEPLAY_MAX := 17.6
const PROP_GAMEPLAY_MAX := 31.4
const PROPS := ["shuriken", "clay_pot", "crate", "noodles", "nunchaku"]

var track: PackedVector2Array
var decks := []  # [name, a:Vector2, b:Vector2]
var worlds := []  # [SubViewport, stage]
var hz := 120
var stats := {}  # category -> [run, failed]
var fails := []
var csv: FileAccess
var only := ""


func _initialize() -> void:
	_run.call_deferred()


func _px(x: float, y: float) -> Vector2:
	return Vector2((x - 320.0) / PPM, (330.0 - y) / PPM)


func floor_y(x: float) -> float:
	x = clampf(x, track[0].x, track[-1].x)
	var best := -INF
	for i in range(1, track.size()):
		var a := track[i - 1]
		var b := track[i]
		if a.x != b.x and x >= a.x and x <= b.x:
			best = maxf(best, lerpf(a.y, b.y, (x - a.x) / (b.x - a.x)))
	return best


func floor_max(x0: float, x1: float) -> float:
	var best := maxf(floor_y(x0), floor_y(x1))
	for p in track:
		if p.x >= x0 and p.x <= x1:
			best = maxf(best, p.y)
	return best


func deck_top(d: Array, x: float) -> float:
	return lerpf(d[1].y, d[2].y, (x - d[1].x) / (d[2].x - d[1].x))


## [depth inside solid, surface label]
func depth_at(p: Vector3) -> Array:
	var ax := absf(p.x)
	if ax > WALL_IN and p.y < WALL_TOP:
		return [ax - WALL_IN, "wall_L" if p.x < 0 else "wall_R"]
	if ax > WALL_IN or p.y >= floor_y(p.x):
		return [0.0, ""]
	var q := Vector2(p.x, p.y)
	var best := INF
	var riser := false
	for i in range(1, track.size()):
		var c := Geometry2D.get_closest_point_to_segment(q, track[i - 1], track[i])
		var d := c.distance_to(q)
		if d < best:
			best = d
			riser = track[i - 1].x == track[i].x
	return [best, ("riser@%.2f" % p.x) if riser else "floor"]


func _build_worlds(n: int) -> void:
	for i in n:
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(2, 2)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var stage: Node3D = load(STAGE).instantiate()
		vp.add_child(stage)
		for child in ["Scenery", "Focus", "Lens", "WorldEnvironment", "CanopyLight", "Bounce", "Camera3D"]:
			var node := stage.get_node_or_null(child)
			if node:
				node.free()
		worlds.append([vp, stage])


# ---------------------------------------------------------------- actors
func _axis_points(body: RigidBody3D) -> Array:
	var out := []
	for c in body.get_children():
		if not c is CollisionShape3D or c.shape == null:
			continue
		var t: Transform3D = c.global_transform
		if c.shape is CapsuleShape3D:
			var e: float = c.shape.height * 0.5 - c.shape.radius
			out.append_array([t.origin, t.origin + t.basis.y * e, t.origin - t.basis.y * e])
			if c.shape.height > 1.0:
				out.append_array([t.origin + t.basis.y * e * .5, t.origin - t.basis.y * e * .5])
		elif c.shape is BoxShape3D:
			var h: Vector3 = c.shape.size * 0.5 - Vector3.ONE * 0.04
			out.append(t.origin)
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					out.append(t * Vector3(h.x * sx, h.y * sy, 0))
		else:
			out.append(t.origin)
	return out


func _place(bodies: Array, pivot: Vector3, rot: float, x: float, height: float, above_decks: bool) -> void:
	# Rigidly rotate, then shift so the whole body is inside the walls and
	# `height` clear of the highest surface under it. No spawn overlaps.
	for b: RigidBody3D in bodies:
		var basis := Basis(Vector3.BACK, rot)
		b.global_transform = Transform3D(basis * b.global_basis, pivot + basis * (b.global_position - pivot))
	var lo := INF
	var hi := -INF
	var low := INF
	for b: RigidBody3D in bodies:
		for p: Vector3 in _axis_points(b):
			lo = minf(lo, p.x - pivot.x)
			hi = maxf(hi, p.x - pivot.x)
			low = minf(low, p.y - pivot.y)
	var nx := clampf(x, -WALL_IN - lo + 0.17, WALL_IN - hi - 0.17)
	var base := floor_max(nx + lo - 0.17, nx + hi + 0.17)
	if above_decks:
		for d in decks:
			if nx + hi > d[1].x and nx + lo < d[2].x:
				base = maxf(base, maxf(d[1].y, d[2].y))
	var shift := Vector3(nx, base + height - low + 0.16, pivot.z) - pivot
	for b: RigidBody3D in bodies:
		b.global_position += shift
		b.reset_physics_interpolation()


func _fighter(holder: Node, sole: Vector3, facing := 1) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = sole
	f.facing = facing
	holder.add_child(f)
	return f


func _down(f: ActiveRagdollFighter, t := 1.0) -> void:
	f.knocked_down = true
	f._down_time = t
	f.grounded = false


func _set_vel(bodies: Array, v: Vector3, spin: float) -> void:
	var com := Vector3.ZERO
	for b: RigidBody3D in bodies:
		com += b.global_position / bodies.size()
	for b: RigidBody3D in bodies:
		b.angular_velocity = Vector3.BACK * spin
		b.linear_velocity = v + (Vector3.BACK * spin).cross(b.global_position - com)


## Build the actors of one case. Returns actor records.
func _setup(c: Dictionary, holder: Node) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = c.seed
	var actors := []
	match c.type:
		"drop":
			var f := _fighter(holder, Vector3(c.x, 8, 0), 1 if c.seed % 2 == 0 else -1)
			var rot := 0.0
			var v := Vector3.ZERO
			var spin := 0.0
			var h: float = c.h
			if c.tumble:
				rot = rng.randf() * TAU
				v = Vector3(rng.randf_range(-3, 3), -rng.randf_range(0, 15), 0)
				spin = rng.randf_range(-15, 15)
				h = rng.randf_range(0.2, 4.0)
				_down(f)
			_place(f.bodies.values(), f.pelvis.global_position, rot, c.x, h, c.above)
			_set_vel(f.bodies.values(), v, spin)
			c.start = f.pelvis.global_position
			c.vel = v
			c.spin = spin
			c.rot = rot
			actors.append(_record(f, f.bodies.values()))
		"knock":
			var f := _fighter(holder, Vector3(c.start.x, c.start.y, 0), c.facing)
			actors.append(_record(f, f.bodies.values()))
			c.apply_at = 0 if c.mode == "raw" else roundi(0.25 * hz)
		"walk", "act":
			var f := _fighter(holder, Vector3(c.x, c.get("y", floor_max(c.x - .3, c.x + .3)) + 0.02, 0), c.facing)
			f.chi = 5
			c.start = f.pelvis.global_position
			actors.append(_record(f, f.bodies.values()))
		"stack":
			for i in c.n:
				var f := _fighter(holder, Vector3(c.x + rng.randf_range(-.15, .15), 8, 0), 1 if i % 2 == 0 else -1)
				_down(f, 3.0)
				_place(f.bodies.values(), f.pelvis.global_position, PI / 2 * (1 if i % 2 == 0 else -1) if c.flat else rng.randf() * TAU,
						f.pelvis.global_position.x, 0.15 if i == 0 else 2.0 + 1.6 * i, true)
				if i > 0:
					for b: RigidBody3D in f.bodies.values():
						b.gravity_scale = 0.0
				actors.append(_record(f, f.bodies.values()))
			c.start = actors[0].node.pelvis.global_position
			c.apply_at = roundi(0.9 * hz)
		"grab":
			var y := floor_max(c.x - .4, c.x + .4)
			if c.get("y", -99.0) > -99.0:
				y = c.y
			var a := _fighter(holder, Vector3(c.x, y + .02, 0), c.side)
			var vx: float = clampf(c.x + c.side * 0.75, -11.6, 11.6)
			var b := _fighter(holder, Vector3(vx, c.y if c.get("y", -99.0) > -99.0 else floor_max(vx - .25, vx + .25) + .02, 0), -c.side)
			c.start = a.pelvis.global_position
			actors.append(_record(a, a.bodies.values()))
			actors.append(_record(b, b.bodies.values()))
		"prop":
			var p: WeaponProp = load("res://scenes/props/%s.tscn" % c.kind).instantiate()
			p.position = Vector3(c.start.x, c.start.y, 0)
			p.rotation.z = c.rot
			if c.unbreakable:
				p.break_impulse = 0.0
			holder.add_child(p)
			var parts: Array = p._parts.duplicate()
			if c.get("place", false):
				_place(parts, p.global_position, 0.0, c.start.x, c.h, c.above)
				c.start = p.global_position
			_set_vel(parts, c.vel, c.spin)
			for part: RigidBody3D in parts:
				p._speeds[part] = part.linear_velocity
			actors.append(_record(p, parts))
	return actors


func _record(node: Node, bodies: Array) -> Dictionary:
	return {"node": node, "bodies": bodies, "streak": 0, "max_streak": 0, "max": 0.0, "surf": "",
		"final": 0.0, "fsurf": "", "rescue": false, "kox": false, "out": "", "deck": "", "prev": [],
		"under": {}, "z": 0.0, "ymax": -INF, "xmax": 0.0, "stall": 0, "stall_x": 0.0, "last_x": INF,
		"pop": 0.0, "last": Vector3.INF, "gone": false, "final_state": ""}


## Scripted inputs, tick t.
func _drive(c: Dictionary, actors: Array, t: int) -> void:
	var sec := float(t) / hz
	match c.type:
		"knock":
			if t != c.apply_at:
				return
			var f: ActiveRagdollFighter = actors[0].node
			if c.mode == "raw":
				_down(f)
				var rng := RandomNumberGenerator.new()
				rng.seed = c.seed
				if c.get("rot", false):
					_place(f.bodies.values(), f.pelvis.global_position, rng.randf() * TAU, c.start.x, 0.0, false)
					var dy: float = c.start.y + .9 - f.pelvis.global_position.y
					if dy > 0:
						for b: RigidBody3D in f.bodies.values():
							b.global_position.y += dy
				_set_vel(f.bodies.values(), c.vel, rng.randf_range(-12, 12))
			elif c.mode == "launch":
				f.receive_hit(f, 10, c.vel, false, false, ActiveRagdollFighter.HitTier.LAUNCH)
			elif c.mode == "sweep":
				f.receive_hit(f, 10, c.vel, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
			elif c.mode == "throw":
				f._take_throw(f, c.vel)
			c.pelvis_at_hit = f.pelvis.global_position
		"walk":
			var f: ActiveRagdollFighter = actors[0].node
			f.set_move(c.facing, c.run)
			if c.hop > 0 and t % roundi(c.hop * hz) == roundi(.2 * hz):
				f.press(&"jump", Vector2.ZERO)
		"act":
			var f: ActiveRagdollFighter = actors[0].node
			for step in c.script:
				if t == roundi(step[0] * hz):
					match step[1]:
						"move": f.set_move(step[2], true)
						"release": f.release_action()
						_: f.press(StringName(step[1]), step[2], step.size() > 3)
		"stack":
			if t == c.apply_at:
				for i in range(1, actors.size()):
					for b: RigidBody3D in actors[i].node.bodies.values():
						b.gravity_scale = 1.0
						b.linear_velocity = Vector3.DOWN * c.speed
		"grab":
			var a: ActiveRagdollFighter = actors[0].node
			if t == roundi(.4 * hz):
				a.press(&"grab", Vector2(c.side, 0))
			if t == roundi(.5 * hz):
				a.release_action()
			if c.carry != 0 and sec > 1.3 and sec < 3.6:
				a.set_move(c.carry, true)
			if c.carry != 0 and t == roundi(3.6 * hz):
				a.set_move(0)
			if t == roundi((3.8 if c.carry != 0 else 1.6) * hz):
				c.carried = is_instance_valid(a.carrying)
				a.press(&"throw", c.aim)


func _watch(c: Dictionary, a: Dictionary, t: int) -> void:
	if a.gone:
		return
	var node = a.node
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		a.gone = true  # shattered / consumed
		a.final_state = "removed"
		a.final = 0.0
		a.streak = 0
		return
	var is_f: bool = node is ActiveRagdollFighter
	var worst := 0.0
	var surf := ""
	for b: RigidBody3D in a.bodies:
		var at := b.global_position
		a.z = maxf(a.z, absf(at.z))
		a.ymax = maxf(a.ymax, at.y)
		a.xmax = maxf(a.xmax, absf(at.x))
		if at.y < -1.25:
			a.out = "below_floor"
		elif absf(at.x) > WALL_OUT:
			a.out = "beyond_wall_over" if a.ymax > WALL_TOP else "through_wall"
		for p: Vector3 in _axis_points(b):
			var d := depth_at(p)
			if d[0] > worst:
				worst = d[0]
				surf = "%s:%s" % [b.name, d[1]]
	var tol := 0.03 if c.get("kind", "") == "shuriken" else TOL
	a.streak = a.streak + 1 if worst > tol else 0
	a.max_streak = maxi(a.max_streak, a.streak)
	if worst > a.max:
		a.max = worst
		a.surf = surf
	a.final = worst
	a.fsurf = surf
	var main: RigidBody3D = node.pelvis if is_f else a.bodies[0]
	var at := main.global_position
	a.last = at
	if is_f:
		if at.y < -3.4:
			a.rescue = true
		if absf(at.x) > 13.0:
			a.kox = true
	# Deck crossing from above by a core body.
	var cores: Array = [node.pelvis, node.bodies.Torso, node.bodies.Head] if is_f else [main]
	for i in cores.size():
		var p: Vector3 = cores[i].global_position
		for d in decks:
			if p.x < d[1].x + .05 or p.x > d[2].x - .05:
				continue
			var top := deck_top(d, p.x)
			if a.prev.size() > i and a.prev[i].y >= top and p.y < top and not a.under.has(d[0]):
				var note := "%s@x=%.2f t=%.2f vy=%.1f" % [d[0], p.x, float(t) / hz, cores[i].linear_velocity.y]
				if is_f:
					note += " down=%s drop_t=%.2f jumping=%s grip=%s held=%s" % [node.knocked_down, node._drop_time,
							node._jumping, is_instance_valid(node.grip), is_instance_valid(node.held_by)]
					if node._drop_time > 0 or is_instance_valid(node.grip):
						continue
				a.under[d[0]] = [note, 0, i]
		if a.prev.size() > i:
			a.prev[i] = p
		else:
			a.prev.append(p)
	for key in a.under.keys():
		var u: Array = a.under[key]
		for d in decks:
			if d[0] != key:
				continue
			var p: Vector3 = cores[u[2]].global_position
			if p.y < deck_top(d, clampf(p.x, d[1].x, d[2].x)) - 0.35:
				u[1] += 1
				if u[1] > 2 and a.deck == "":
					a.deck = u[0]
			else:
				a.under.erase(key)
	if c.type == "walk":
		var dt := 1.0 / hz
		if a.last_x != INF and t > hz / 2:
			a.pop = maxf(a.pop, main.linear_velocity.y)
			if absf(at.x - a.last_x) < 0.3 * dt:
				a.stall += 1
				if a.stall == hz:
					a.stall_x = at.x
			else:
				a.stall = 0
		a.last_x = at.x


func _judge(c: Dictionary, actors: Array) -> void:
	var cat: String = c.cat
	if not stats.has(cat):
		stats[cat] = [0, 0]
	stats[cat][0] += 1
	var problems := []
	for i in actors.size():
		var a: Dictionary = actors[i]
		var tags := []
		if a.rescue:
			tags.append("RESCUE_ZONE(pelvis<-3.4)")
		if a.kox:
			tags.append("KO_X")
		if a.out != "":
			tags.append("OUT:" + a.out)
		if a.final > TOL and not a.gone:
			tags.append("END_EMBEDDED %.2f %s" % [a.final, a.fsurf])
		elif a.max_streak >= hz / 10:
			tags.append("EMBED_%.2fs %.2f %s" % [float(a.max_streak) / hz, a.max, a.surf])
		elif a.max > 0.25:
			tags.append("DEEP_TRANSIENT %.2f %s" % [a.max, a.surf])
		if a.deck != "":
			tags.append("DECK_THROUGH " + a.deck)
		# Limbs left hanging through a deck the body rests on.
		if not a.gone and is_instance_valid(a.node) and a.node is ActiveRagdollFighter:
			var p: Vector3 = a.node.pelvis.global_position
			for d in decks:
				if p.x < d[1].x or p.x > d[2].x or p.y < deck_top(d, p.x) or p.y > deck_top(d, p.x) + 1.0:
					continue
				for b: RigidBody3D in a.bodies:
					var q := b.global_position
					if q.x > d[1].x + .15 and q.x < d[2].x - .15 and q.y < deck_top(d, q.x) - .12 and b.linear_velocity.length() < 1.5 \
							and not (str(b.name).begins_with("Shin") and a.node.grounded and not a.node.knocked_down):
						tags.append("LIMB_UNDER_DECK %s %s %.2f" % [d[0], b.name, deck_top(d, q.x) - q.y])
						break
		if a.z > 0.01:
			tags.append("Z_DRIFT %.3f" % a.z)
		if not tags.is_empty():
			problems.append("a%d[%s] end=%s xmax=%.2f ymax=%.1f%s" % [i, "; ".join(tags), _v(a.last), a.xmax, a.ymax,
					" removed" if a.gone else ""])
	if problems.is_empty():
		return
	stats[cat][1] += 1
	var line := "%s hz=%d | %s | %s" % [c.id, hz, _describe(c), " ".join(problems)]
	fails.append([cat, line])
	csv.store_line(line)


func _v(p: Vector3) -> String:
	return "(%.2f,%.2f)" % [p.x, p.y]


func _describe(c: Dictionary) -> String:
	var s := "seed=%d" % c.seed
	for k in ["x", "h", "tumble", "above", "start", "vel", "spin", "rot", "mode", "facing", "run", "hop", "n", "speed", "flat", "side", "carry", "aim", "carried", "kind", "unbreakable", "script", "pelvis_at_hit"]:
		if c.has(k):
			var value = c[k]
			s += " %s=%s" % [k, _v(value) if value is Vector3 else str(value)]
	return s


# ---------------------------------------------------------------- cases
func _xs(step: float, extra: bool) -> Array:
	var out := []
	var x := -12.05
	while x <= 12.051:
		out.append(snappedf(x, 0.001))
		x += step
	if extra:
		var marks := []
		for p in track:
			marks.append(p.x)
		for d in decks:
			marks.append_array([d[1].x, d[2].x])
		for m in marks:
			for o in [-.3, -.15, -.08, -.03, -.01, 0.0, .01, .03, .08, .15, .3]:
				if absf(m + o) < 12.05:
					out.append(snappedf(m + o, 0.001))
	return out


func _add(list: Array, cat: String, type: String, dur: float, extra: Dictionary) -> void:
	var n := list.size()
	extra.merge({"cat": cat, "type": type, "dur": dur, "seed": 1000 + n, "id": "%s#%d" % [cat, n]})
	list.append(extra)


func _speed_tag(s: float, limit: float) -> String:
	return "game" if s <= limit else "margin"


func _cases(suite: String) -> Array:
	var out := []
	match suite:
		"drop":
			for x in _xs(0.05, true):
				for above in [false, true]:
					if above and not decks.any(func(d): return x > d[1].x - .4 and x < d[2].x + .4):
						continue
					var on := "deck" if above else "floor"
					_add(out, "drop_upright_" + on, "drop", 1.4, {"x": x, "h": 0.6, "tumble": false, "above": above})
					_add(out, "drop_tumble_" + on, "drop", 1.6, {"x": x, "h": 0.0, "tumble": true, "above": above})
		"knock":
			# [name, face x, direction toward face, standing floor side]
			var targets := [["wall_L", -WALL_IN, -1], ["wall_R", WALL_IN, 1], ["riser92", track[1].x, -1],
					["riser140", track[3].x, -1], ["riser515", track[12].x, 1]]
			for tg in targets:
				for speed in [6.0, 12.8, 17.5, 22.0, 26.4, 33.0]:
					for ang in [-60.0, -30.0, 0.0, 30.0, 60.0, 80.0]:
						for dist in [0.45, 1.2, 3.0]:
							for mode in ["launch", "sweep", "throw", "raw"]:
								var x: float = tg[1] - tg[2] * dist
								var lift: float = 0.0 if dist < 1 else 0.4
								var v := Vector3(tg[2] * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed
								_add(out, "knock_%s_%s" % [tg[0], _speed_tag(speed, GAMEPLAY_MAX)], "knock", 1.5,
										{"start": Vector3(x, floor_max(x - .35, x + .35) + lift + .02, 0), "vel": v, "mode": mode,
										"facing": -tg[2], "rot": dist > 2})
			# Into the floor, across all slabs and joints.
			var xs := _xs(0.6, false)
			for p in track:
				xs.append_array([p.x - .02, p.x + .02])
			for x in xs:
				if absf(x) > 11.6:
					continue
				for speed in [12.8, 17.5, 26.4, 33.0]:
					for ang in [-90.0, -60.0, -20.0, -120.0, -160.0]:
						for mode in ["launch", "raw"]:
							_add(out, "knock_floor_" + _speed_tag(speed, GAMEPLAY_MAX), "knock", 1.3,
									{"start": Vector3(x, floor_max(x - .5, x + .5) + (1.6 if ang < -45 else .5), 0),
									"vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "mode": mode,
									"facing": 1 if ang > -90 else -1, "rot": mode == "raw"})
			# Decks, from above and from below.
			for d in decks:
				for frac in [0.03, 0.15, 0.5, 0.85, 0.97]:
					var x := lerpf(d[1].x, d[2].x, frac)
					for speed in [8.0, 12.8, 17.5, 26.4, 33.0]:
						for ang in [-90.0, -60.0, -120.0, 90.0, 70.0, 110.0]:
							for mode in ["launch", "raw", "throw"]:
								var from_y: float = deck_top(d, x) + 1.0 if ang < 0 else floor_y(x) + .05
								if ang < 0 and mode == "throw" and speed > 26:
									continue
								_add(out, "knock_deck_%s_%s" % ["above" if ang < 0 else "below", _speed_tag(speed, GAMEPLAY_MAX)], "knock", 2.2,
										{"start": Vector3(x, from_y, 0), "vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed,
										"mode": mode, "facing": 1, "rot": mode == "raw" and ang < 0})
			# Up and over the walls, and floor/wall corners.
			for side in [-1, 1]:
				for speed in [17.5, 22.0, 26.4, 30.0, 33.0, 38.0]:
					for ang in [70.0, 80.0, 86.0, 90.0]:
						for dist in [0.5, 1.5, 3.0]:
							for mode in ["launch", "raw", "throw"]:
								var x: float = side * (WALL_IN - dist)
								_add(out, "knock_overtop_" + _speed_tag(speed, GAMEPLAY_MAX), "knock", 3.6,
										{"start": Vector3(x, floor_y(x) + .02, 0), "vel": Vector3(side * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed,
										"mode": mode, "facing": -side})
				for speed in [12.8, 17.5, 26.4, 33.0]:
					for ang in [-45.0, -70.0, -20.0]:
						for h in [0.6, 1.5, 3.0]:
							var x: float = side * (WALL_IN - 1.2)
							_add(out, "knock_corner_" + _speed_tag(speed, GAMEPLAY_MAX), "knock", 1.4,
									{"start": Vector3(x, floor_y(x) + h, 0), "vel": Vector3(side * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed,
									"mode": "raw", "facing": -side, "rot": true})
			# Out-of-plane impulses.
			for x in [-11.5, -6.8, 0.0, 7.3, 11.5]:
				for vz in [-30.0, -10.0, 10.0, 30.0]:
					_add(out, "knock_z", "knock", 1.0, {"start": Vector3(x, floor_max(x - .4, x + .4) + .5, 0),
							"vel": Vector3(2, 6, vz), "mode": "raw", "facing": 1})
		"walk":
			var marks := []
			for p in track:
				if marks.is_empty() or absf(marks[-1] - p.x) > .1:
					marks.append(p.x)
			for m in marks:
				for off in [-2.5, -1.3, -.5, .5, 1.3, 2.5]:
					var x := clampf(m + off, -11.6, 11.6)
					for run in [false, true]:
						for hop in [0.0, 0.55, 0.9]:
							_add(out, "walk_%s%s" % ["sprint" if run else "walk", "_jump" if hop > 0 else ""], "walk", 4.0,
									{"x": x, "facing": int(-signf(off)), "run": run, "hop": hop})
			for side in [-1, 1]:
				for run in [false, true]:
					_add(out, "walk_fullwidth", "walk", 9.0, {"x": side * 11.5, "facing": -side, "run": run, "hop": 0.0})
					_add(out, "walk_fullwidth", "walk", 9.0, {"x": side * 11.5, "facing": -side, "run": run, "hop": 0.7})
		"act":
			var spots := [-11.6, -11.0, -9.2, -8.3, -7.7, -7.1, -6.5, -4.7, -3.3, 0.0, 2.7, 3.6, 4.6, 6.2, 7.0, 7.7, 9.0, 11.0, 11.6]
			var aims := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(.7, .7), Vector2(-.7, .7),
					Vector2(.7, -.7), Vector2(-.7, -.7), Vector2(.25, -.97), Vector2(-.25, -.97)]
			for x in spots:
				for aim: Vector2 in aims:
					var face := 1 if aim.x >= 0 else -1
					_add(out, "act_firefly_ground", "act", 2.0, {"x": x, "facing": face, "script": [[.3, "firefly", aim]]})
					_add(out, "act_firefly_air", "act", 2.2, {"x": x, "facing": face, "script": [[.3, "jump", Vector2.ZERO], [.6, "firefly", aim]]})
					if aim.y >= 0:
						_add(out, "act_jump_double", "act", 3.0, {"x": x, "facing": face, "script": [[.2, "move", face], [.35, "jump", aim], [.75, "jump", aim], [1.1, "jump", aim]]})
				for delay in [.45, .65, .85]:
					_add(out, "act_dive", "act", 2.2, {"x": x, "facing": 1, "script": [[.3, "jump", Vector2.ZERO], [.3 + delay, "dive", Vector2(0, -1)]]})
					_add(out, "act_dive", "act", 2.2, {"x": x, "facing": -1, "script": [[.3, "jump", Vector2.ZERO], [.3 + delay, "dive", Vector2(-.7, -.7)]]})
				_add(out, "act_slam", "act", 2.5, {"x": x, "facing": 1, "script": [[.4, "slam", Vector2.ZERO]]})
			# Start on each deck: stand, dash, dive, slam, drop through, walk off.
			for d in decks:
				for frac in [0.05, 0.25, 0.5, 0.75, 0.95]:
					var x := lerpf(d[1].x, d[2].x, frac)
					var y := deck_top(d, x)
					for scr in [[], [[.4, "slam", Vector2.ZERO]], [[.3, "jump", Vector2.ZERO], [.9, "dive", Vector2(0, -1)]],
							[[.3, "jump", Vector2.ZERO], [.6, "firefly", Vector2(.25, -.97)]], [[.3, "firefly", Vector2(.7, -.7)]],
							[[.5, "jump", Vector2(0, -1)]], [[.3, "jump", Vector2.ZERO], [.7, "jump", Vector2.ZERO]],
							[[.2, "move", 1]], [[.2, "move", -1]]]:
						_add(out, "act_on_deck", "act", 2.5, {"x": x, "y": y, "facing": 1, "script": scr})
		"stack":
			var xs := [-10.0, -8.6, -6.8, -6.0, -3.78, -2.1, -.6, 0.0, 3.36, 5.06, 6.2, 7.37, 9.0, -11.6, 11.6]
			for d in decks:
				for frac in [0.04, 0.2, 0.5, 0.8, 0.96]:
					xs.append(lerpf(d[1].x, d[2].x, frac))
			for x in xs:
				for n in [2, 3, 4]:
					for speed in [8.0, 17.5, 26.4]:
						for flat in [true, false]:
							var deck := decks.any(func(d): return x > d[1].x and x < d[2].x)
							_add(out, "stack_%s_%s" % ["deck" if deck else "floor", _speed_tag(speed, GAMEPLAY_MAX)], "stack", 2.4,
									{"x": x, "n": n, "speed": speed, "flat": flat})
		"grab":
			var aims := [Vector2(1, 0), Vector2(1, .7), Vector2(.3, 1), Vector2(0, 1), Vector2(1, -.7), Vector2(.2, -1), Vector2.ZERO]
			for x in [-11.3, -10.0, -9.3, -8.0, -7.4, -6.2, -3.8, 0.0, 3.4, 6.6, 8.0, 10.0, 11.3]:
				for side in [-1, 1]:
					for aim: Vector2 in aims:
						for carry in [0, -1, 1]:
							if carry != 0 and aim.y < 0:
								continue
							_add(out, "grab_carry" if carry != 0 else "grab_throw", "grab", 5.6 if carry != 0 else 3.6,
									{"x": x, "side": side, "carry": carry, "aim": Vector2(aim.x * side, aim.y)})
			for d in decks:
				for frac in [0.2, 0.5, 0.8]:
					var x := lerpf(d[1].x, d[2].x, frac)
					for side in [-1, 1]:
						for aim: Vector2 in aims:
							_add(out, "grab_deck", "grab", 3.6, {"x": x, "y": deck_top(d, x), "side": side, "carry": 0,
									"aim": Vector2(aim.x * side, aim.y)})
		"prop":
			for kind in PROPS:
				var breakables := [false, true] if kind in ["clay_pot", "crate"] else [false]
				for unbreakable in breakables:
					var k: String = kind
					var u: bool = unbreakable
					var base := {"kind": k, "unbreakable": u}
					var tag := k + ("_nobreak" if u else "")
					if u or not k in ["clay_pot", "crate"]:
						for x in _xs(0.1, true):
							for above in [false, true]:
								if above and not decks.any(func(d): return x > d[1].x - .4 and x < d[2].x + .4):
									continue
								var rng := RandomNumberGenerator.new()
								rng.seed = out.size()
								var c := base.duplicate()
								c.merge({"start": Vector3(x, 8, 0), "place": true, "above": above, "h": rng.randf_range(.02, 3.0),
										"rot": rng.randf() * TAU, "vel": Vector3(rng.randf_range(-2, 2), -rng.randf_range(0, 14), 0),
										"spin": rng.randf_range(-12, 12)})
								_add(out, "prop_drop_" + tag, "prop", 1.6, c)
					for speed in [12.0, 16.75, 23.5, 31.4, 47.1]:
						var tg_cat := "%s_%s" % [tag, _speed_tag(speed, PROP_GAMEPLAY_MAX)]
						for tg in [["wall_L", -WALL_IN, -1], ["wall_R", WALL_IN, 1], ["riser92", track[1].x, -1],
								["riser140", track[3].x, -1], ["riser515", track[12].x, 1]]:
							for ang in [-60.0, -30.0, 0.0, 30.0, 60.0, 82.0]:
								for dist in [1.6, 2.4]:
									var x: float = tg[1] - tg[2] * dist
									var c := base.duplicate()
									c.merge({"start": Vector3(x, floor_max(x - 1.4, x + 1.4) + 1.5, 0), "rot": ang * .0174 if k != "staff" else 0.0,
											"vel": Vector3(tg[2] * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "spin": -tg[2] * 8.0})
									_add(out, "prop_wallriser_" + tg_cat, "prop", 1.8, c)
						var xs := _xs(1.0, false)
						for p in track:
							xs.append_array([p.x - .02, p.x + .02])
						for x in xs:
							if absf(x) > 11.4:
								continue
							for ang in [-90.0, -55.0, -15.0, -165.0]:
								var c := base.duplicate()
								c.merge({"start": Vector3(x, floor_max(x - 1.0, x + 1.0) + 1.2, 0), "rot": x * 1.7 + ang,
										"vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "spin": 14.0})
								_add(out, "prop_floor_" + tg_cat, "prop", 1.4, c)
						for d in decks:
							for frac in [0.02, 0.2, 0.5, 0.8, 0.98]:
								var x := lerpf(d[1].x, d[2].x, frac)
								for ang in [-90.0, -60.0, -120.0, -20.0]:
									var c := base.duplicate()
									c.merge({"start": Vector3(x - cos(deg_to_rad(ang)) * 1.2, deck_top(d, x) - sin(deg_to_rad(ang)) * 1.2 + .3, 0),
											"rot": ang * .0174, "vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "spin": 9.0})
									_add(out, "prop_deck_" + tg_cat, "prop", 1.8, c)
	return out


# ---------------------------------------------------------------- static scan
func _static_scan() -> void:
	var space: PhysicsDirectSpaceState3D = worlds[0][0].find_world_3d().direct_space_state
	var ray := func(a: Vector3, b: Vector3, mask: int) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(a, b, mask)
		q.hit_back_faces = false
		return space.intersect_ray(q)
	var n := 0
	var bad := []
	var x := -12.085
	while x <= 12.085:
		for z in [-.99, -.62, 0.0, .62, .99]:
			n += 1
			var hit: Dictionary = ray.call(Vector3(x, 30, z), Vector3(x, -5, z), 1)
			if hit.is_empty() or absf(hit.position.y - floor_y(x)) > 0.012:
				bad.append("down x=%.3f z=%.2f got=%s want=%.3f" % [x, z, "none" if hit.is_empty() else "%.3f" % hit.position.y, floor_y(x)])
		x += 0.002
	print("[STATIC] floor rays=%d mismatches=%d (every 2 mm, z=0,+-.62,+-.99)" % [n, bad.size()])
	for b in bad.slice(0, 20):
		print("[STATIC]   ", b)
	# Horizontal rays skimming just above the floor: any hit before the
	# expected riser/wall is a lip.
	var lips := []
	var count := 0
	for i in range(0, 2400):
		var sx := -12.0 + i * 0.01
		for lift in [0.003, 0.02, 0.1]:
			for dir in [-1, 1]:
				var y := floor_y(sx) + lift
				var end := sx
				while absf(end) < 12.08 and floor_y(end + dir * .005) < y and absf(end - sx) < .6:
					end += dir * .005
				if absf(end - sx) < .02:
					continue
				count += 1
				var hit: Dictionary = ray.call(Vector3(sx, y, 0), Vector3(end - dir * .012, y, 0), 1)
				if not hit.is_empty():
					lips.append("x=%.3f y=%.3f dir=%d hit=%s" % [sx, y, dir, _v(hit.position)])
	print("[STATIC] skim rays=%d unexpected_hits=%d" % [count, lips.size()])
	for b in lips.slice(0, 20):
		print("[STATIC]   ", b)
	# Point-in-solid scan: any hole inside the floor or wall volume.
	var holes := []
	var pts := 0
	var pq := PhysicsPointQueryParameters3D.new()
	pq.collision_mask = 1
	x = -12.08
	while x <= 12.085:
		var y := -1.2
		while y < floor_y(x) - .01:
			pts += 1
			pq.position = Vector3(x, y, 0)
			if space.intersect_point(pq, 1).is_empty():
				holes.append("(%.3f,%.3f)" % [x, y])
			y += 0.08
		x += 0.01
	print("[STATIC] interior points=%d holes=%d %s" % [pts, holes.size(), str(holes.slice(0, 10))])
	for d in decks:
		print("[STATIC] deck %s a=%s b=%s len=%.3f" % [d[0], d[1], d[2], d[1].distance_to(d[2])])
	print("[STATIC] track_m=", track)


# ---------------------------------------------------------------- runner
func _run_cases(list: Array) -> void:
	var queue := list.duplicate()
	var live := []
	var free_worlds := range(worlds.size())
	var trace := OS.has_environment("FOREST_TRACE")
	while not queue.is_empty() or not live.is_empty():
		while not queue.is_empty() and not free_worlds.is_empty():
			var c: Dictionary = queue.pop_front().duplicate()
			var w: int = free_worlds.pop_back()
			var holder := Node3D.new()
			worlds[w][0].add_child(holder)
			var actors := _setup(c, holder)
			live.append({"c": c, "w": w, "holder": holder, "actors": actors, "t": -1})
		await physics_frame
		for i in range(live.size() - 1, -1, -1):
			var run: Dictionary = live[i]
			run.t += 1
			var c: Dictionary = run.c
			for a in run.actors:
				_watch(c, a, run.t)
			if trace and run.t % (hz / 10) == 0:
				for a in run.actors:
					if not a.gone:
						print("[TRACE] %s t=%.2f main=%s depth=%.2f %s z=%.2f" % [c.id, float(run.t) / hz, _v(a.last), a.final, a.fsurf, a.z])
			if run.t >= roundi(c.dur * hz):
				_judge(c, run.actors)
				run.holder.free()
				free_worlds.append(run.w)
				live.remove_at(i)
				continue
			if run.actors.all(func(a): return is_instance_valid(a.node)):
				_drive(c, run.actors, run.t)


func _run() -> void:
	track = PackedVector2Array()
	for p in load("res://scripts/stages/staring_forest_stage.gd").TRACK:
		track.append(_px(p.x, p.y))
	decks = [["Beam", _px(234, 201), _px(372, 201)], ["LeftBranch", _px(168, 259), _px(222, 256)],
			["RightBranch", _px(391, 257), _px(436, 259)]]
	only = OS.get_environment("FOREST_ONLY")
	var suites := (OS.get_environment("FOREST_SUITE") if OS.has_environment("FOREST_SUITE") else "static,drop,knock,walk,act,stack,grab,prop").split(",")
	var rates := (OS.get_environment("FOREST_HZ") if OS.has_environment("FOREST_HZ") else "60,120").split(",")
	csv = FileAccess.open("/tmp/forest_probe_%s_%s.txt" % ["-".join(suites), "-".join(rates)], FileAccess.WRITE)
	_build_worlds(int(OS.get_environment("FOREST_WORLDS")) if OS.has_environment("FOREST_WORLDS") else 40)
	await physics_frame
	await physics_frame
	print("[PROBE] stage_scale=%s fighters_group_ok" % worlds[0][1].scale)
	if "static" in suites:
		_static_scan()
	for rate in rates:
		hz = int(rate)
		Engine.physics_ticks_per_second = hz
		Engine.max_physics_steps_per_frame = 8
		await physics_frame
		await physics_frame
		var p0 := Engine.get_physics_frames()
		var f0 := Engine.get_process_frames()
		for i in 60:
			await process_frame
		print("[PROBE] requested_hz=%d engine_hz=%d node_dt=%.6f physics_steps_per_60_frames=%d" % [hz,
				Engine.physics_ticks_per_second, worlds[0][1].get_physics_process_delta_time(),
				(Engine.get_physics_frames() - p0) * 60 / (Engine.get_process_frames() - f0)])
		for suite in suites:
			if suite == "static":
				continue
			var list := _cases(suite)
			if only != "":
				var keys := only.split(",")
				list = list.filter(func(c): return Array(keys).has(c.id))
			stats = {}
			fails = []
			var start := Time.get_ticks_msec()
			await _run_cases(list)
			var total := 0
			var bad := 0
			var names := stats.keys()
			names.sort()
			for cat in names:
				total += stats[cat][0]
				bad += stats[cat][1]
				print("[CAT] hz=%d %s run=%d passed=%d failed=%d" % [hz, cat, stats[cat][0], stats[cat][0] - stats[cat][1], stats[cat][1]])
				var shown := 0
				for f in fails:
					if f[0] == cat and shown < (100 if only != "" else 2):
						print("[EX] ", f[1])
						shown += 1
			print("[SUITE] hz=%d %s run=%d failed=%d secs=%.0f" % [hz, suite, total, bad, (Time.get_ticks_msec() - start) / 1000.0])
			csv.flush()
	print("[PROBE] DONE")
	quit()
