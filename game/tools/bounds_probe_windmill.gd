extends SceneTree
## Windmill dynamic bounds probe (audit only). User args:
##   --suite=control|oob|drop|deck|tumble|move|slam|sail|prop|debris|held|z|grab   [--verbose]
## Run at --fixed-fps 60 and 120. All randomness comes from SEED + case index.

const H := 1.70
const SEED := 1224
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := preload("res://scenes/stages/windmill.tscn")
const PROPS := ["clay_pot", "gold_pot", "crate", "fish", "noodles", "nunchaku", "shuriken", "staff"]
const LANES := [-1.4, -0.95, -0.5, -0.05, 0.4, 0.85, 1.3]
const WL := (-7.352564 + 0.25) * H # inner wall faces, world
const WR := (7.685897 - 0.25) * H
const WALL_HALF := 0.25 * H

var hz := 60
var stage: Node3D
var floor_pts: Array[Vector2] = []
var decks := {}
var suite := "control"
var verbose := false
var rng := RandomNumberGenerator.new()
var case_index := 0
var totals := {}
var examples := {}
var live: Array = [] # tracks currently being stepped
var keep: Array[Node] = [] # autoloads and probe taps; never freed


class Tap extends Node:
	var cb: Callable

	func _init(callback: Callable, priority: int) -> void:
		cb = callback
		process_physics_priority = priority

	func _physics_process(_dt: float) -> void:
		cb.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--suite="):
			suite = a.substr(8)
		if a == "--verbose":
			verbose = true
	seed(SEED)
	# Bracket the stage's contact pass (moved to priority 2) so that a rescue
	# teleport is seen on the tick it happens.
	for tap in [Tap.new(_before_stage, 1), Tap.new(_after_stage, 3)]:
		root.add_child(tap)
	keep.assign(root.get_children())
	print("[BPW] suite=%s hz=%d seed=%d" % [suite, hz, SEED])
	await _make_stage(true)
	print("[BPW] floor=%s walls=[%.3f,%.3f] decks=%s" % [floor_pts, WL, WR, decks])
	for s in suite.split(","):
		await call("_suite_" + s)
	_report()
	quit(0)


func _make_stage(sails: bool) -> void:
	if stage:
		stage.free()
		await physics_frame
	stage = STAGE.instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	stage.process_physics_priority = 2
	await _ticks(2)
	floor_pts.clear()
	for p in stage.TRACK:
		var w: Vector3 = stage.to_global(stage._point(p, 0.0))
		floor_pts.append(Vector2(w.x, w.y))
	for n in ["MillDeck", "RightDeck", "ShedRoof"]:
		var src: Array = stage.MILL if n == "MillDeck" else (stage.RIGHT if n == "RightDeck" else stage.ROOF)
		var pts: Array[Vector2] = []
		for p in src:
			var w: Vector3 = stage.to_global(stage._point(p, 0.0))
			pts.append(Vector2(w.x, w.y))
		decks[n] = pts
	if not sails:
		for sail in stage._sails:
			sail.collision_layer = 0
			for c in sail.get_children():
				if c is Area3D:
					c.monitoring = false


func _before_stage() -> void:
	for t in live:
		if t.f and is_instance_valid(t.f):
			t.pre = t.f.pelvis.global_position


func _after_stage() -> void:
	for t in live:
		var f: ActiveRagdollFighter = t.f
		if f:
			if not is_instance_valid(f):
				continue
			var p := f.pelvis.global_position
			if t.has("pre") and p.distance_to(t.pre) > 0.05:
				t.rescues += 1
				if t.rescue_at == "":
					t.rescue_at = "RESCUE from=%s to=%s" % [_v(t.pre), _v(p)]
				t.above.clear()
				continue
			if f._drop_time > 0 or is_instance_valid(f.grip):
				t.above.clear()
				continue
			# Pelvis must have been clear above the deck (standing height)
			# before a later position under it counts as passing through.
			_cross(t, "pelvis", p, 0.75, 0.25)
		else:
			if t.has("prop") and (not is_instance_valid(t.prop) or t.prop.holder):
				t.above.clear()
				continue
			for i in t.bodies.size():
				if is_instance_valid(t.bodies[i]):
					_cross(t, i, _centre(t.bodies[i]), 0.02, 0.08)


func _centre(body: CollisionObject3D) -> Vector3:
	for c in body.get_children():
		if c is CollisionShape3D:
			return c.global_position
	return body.global_position


func _cross(t: Dictionary, id: Variant, p: Vector3, over: float, under: float) -> void:
	for name in decks:
		var pts: Array = decks[name]
		var key := "%s/%s" % [name, id]
		if p.x < pts[0].x + 0.1 or p.x > pts[-1].x - 0.1:
			t.above.erase(key)
			continue
		var gap := p.y - _line_y(pts, p.x)
		if gap > over:
			t.above[key] = true
		elif gap < -under and t.above.has(key):
			t.above.erase(key)
			if t.deck_cross == "":
				t.deck_cross = "PASSED_%s at %s" % [name, _v(p)]


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _line_y(pts: Array, x: float) -> float:
	if x <= pts[0].x:
		return pts[0].y
	for i in range(1, pts.size()):
		if x <= pts[i].x:
			return lerpf(pts[i - 1].y, pts[i].y, (x - pts[i - 1].x) / (pts[i].x - pts[i - 1].x))
	return pts[-1].y


func _floor_y(x: float) -> float:
	return _line_y(floor_pts, x)


# [lowest_y, x at lowest, min_x, max_x] of a body's first collision shape.
func _extent(body: CollisionObject3D) -> Array:
	var col: CollisionShape3D
	for c in body.get_children():
		if c is CollisionShape3D:
			col = c
			break
	var t := col.global_transform
	var o := t.origin
	var s := col.shape
	var half := Vector3.ZERO
	if s is CapsuleShape3D:
		var a: Vector3 = t.basis.y.normalized() * (s.height * 0.5 - s.radius)
		half = a.abs() + Vector3.ONE * s.radius
	elif s is SphereShape3D:
		half = Vector3.ONE * s.radius
	elif s is BoxShape3D:
		var e: Vector3 = s.size * 0.5
		half = t.basis.x.abs() * e.x + t.basis.y.abs() * e.y + t.basis.z.abs() * e.z
	elif s is CylinderShape3D:
		var ax := t.basis.y.normalized()
		for i in 3:
			half[i] = absf(ax[i]) * s.height * 0.5 + s.radius * sqrt(maxf(0, 1 - ax[i] * ax[i]))
	else:
		push_error("unknown shape %s" % s)
	return [o.y - half.y, o.x, o.x - half.x, o.x + half.x]


func _new_track(label: String, bodies: Array, fighter: ActiveRagdollFighter, start: Vector3, vel: Vector3) -> Dictionary:
	case_index += 1
	return {"label": label, "bodies": bodies, "f": fighter, "start": start, "vel": vel, "case": case_index,
		"floor_t": 0.0, "wall_t": 0.0, "z": 0.0, "ko": Vector3.INF, "max_y": -INF, "deck_cross": "", "above": {}, "rescues": 0, "rescue_at": "",
		"under": false, "noop": false}


func _measure(t: Dictionary) -> Array:
	var floor_pen := -INF
	var wall := -INF
	var centre_low := INF
	var escaped := false
	var pos := Vector3.ZERO
	for b in t.bodies:
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var e := _extent(b)
		var p: Vector3 = b.global_position
		var fy := _floor_y(p.x)
		if p.x > WL - WALL_HALF and p.x < WR + WALL_HALF:
			floor_pen = maxf(floor_pen, _floor_y(clampf(e[1], WL, WR)) - e[0])
		# Over the wall tops (world y 34) is a separate escape.
		wall = maxf(wall, maxf(WL - e[2], e[3] - WR))
		t.z = maxf(t.z, absf(p.z - t.start.z))
		t.max_y = maxf(t.max_y, p.y)
		if p.y < fy - 0.1 or p.x < WL - WALL_HALF or p.x > WR + WALL_HALF:
			escaped = true
		if p.y - fy < centre_low:
			centre_low = p.y - fy
			pos = p
	return [floor_pen, wall, escaped, pos]


func _step(tracks: Array, ticks: int, refill := true) -> void:
	live = tracks
	for i in ticks:
		await physics_frame
		for t in tracks:
			var f: ActiveRagdollFighter = t.f
			if f:
				if f.health <= 0 and t.ko == Vector3.INF:
					t.ko = f.pelvis.global_position
				elif f.health > 0 and refill:
					f.health = 100
			var m := _measure(t)
			t.floor_t = maxf(t.floor_t, m[0])
			t.wall_t = maxf(t.wall_t, m[1])
			if m[2]:
				t.under = true
	live = []


func _finish(group: String, tracks: Array) -> void:
	for t in tracks:
		var m := _measure(t)
		var key := "%s" % group
		if not totals.has(key):
			totals[key] = {"trials": 0, "end_floor": 0, "end_wall": 0, "escaped": 0, "ko": 0,
				"trans_floor": 0, "trans_wall": 0, "z": 0,
				"rescued": 0, "deck_pass": 0, "ever_out": 0, "noop": 0, "worst_floor_end": -INF, "worst_floor_t": -INF,
				"worst_wall_t": -INF, "max_z": 0.0, "max_y": -INF}
		var s: Dictionary = totals[key]
		s.trials += 1
		var flags := []
		if m[0] > 0.1: s.end_floor += 1; flags.append("END_FLOOR")
		if m[1] > 0.1: s.end_wall += 1; flags.append("END_WALL")
		if m[2]: s.escaped += 1; flags.append("ESCAPED")
		if t.ko != Vector3.INF: s.ko += 1; flags.append("KO")
		if t.floor_t > 0.1: s.trans_floor += 1
		if t.wall_t > 0.1: s.trans_wall += 1
		if t.z > 0.05: s.z += 1; flags.append("Z")
		if t.rescues: s.rescued += 1; flags.append("RESCUED")
		if t.deck_cross: s.deck_pass += 1; flags.append("DECK_PASS")
		if t.under: s.ever_out += 1; flags.append("EVER_OUT")
		if t.noop: s.noop += 1
		s.worst_floor_end = maxf(s.worst_floor_end, m[0])
		s.worst_floor_t = maxf(s.worst_floor_t, t.floor_t)
		s.worst_wall_t = maxf(s.worst_wall_t, t.wall_t)
		s.max_z = maxf(s.max_z, t.z)
		s.max_y = maxf(s.max_y, t.max_y)
		var trans: bool = t.floor_t > 0.35 or t.wall_t > 0.35
		if flags or trans:
			var kind := ",".join(flags) if flags else "TRANSIENT"
			var ek := key + " " + kind
			if not examples.has(ek):
				examples[ek] = []
			examples[ek].append("case=%d %s start_w=%s start_local=%s v=%s end=%s floor_end=%.2f floor_max=%.2f wall_end=%.2f wall_max=%.2f ko=%s %s" % [
				t.case, t.label, _v(t.start), _v(t.start / H), _v(t.vel), _v(m[3]), m[0], t.floor_t, m[1], t.wall_t,
				_v(t.ko) if t.ko != Vector3.INF else "-", t.deck_cross + " " + t.rescue_at])


func _v(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]


func _report() -> void:
	for key in totals:
		print("[BPW] %d %s %s" % [hz, key, JSON.stringify(totals[key])])
	for key in examples:
		var list: Array = examples[key]
		print("[BPW] %d EXAMPLES %s count=%d" % [hz, key, list.size()])
		for i in mini(list.size(), 20 if verbose else 4):
			print("    ", list[i * maxi(1, list.size() / (20 if verbose else 4))])


# ---- fighters ----

func _fighter(at: Vector3, down: bool) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = at
	root.add_child(f)
	if down:
		f.knocked_down = true
		f._down_time = 1.0
		f.grounded = false
	return f


func _set_velocity(f: ActiveRagdollFighter, v: Vector3, spin: float) -> void:
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = v + (Vector3.BACK * spin).cross(limb.global_position - com)


# cfg: {label, at, down, vel, spin, mode}
func _fighter_batch(group: String, cfgs: Array, seconds: float) -> void:
	var tracks := []
	var dummy: ActiveRagdollFighter
	for c in cfgs:
		var f := _fighter(c.at, c.down)
		var t := _new_track(c.label, f.bodies.values(), f, c.at, c.get("vel", Vector3.ZERO))
		tracks.append(t)
	# Real reaction paths start from a settled fighter with a safe position.
	if cfgs.any(func(c): return c.get("mode", "raw") != "raw"):
		await _step(tracks, roundi(0.3 * hz))
	for i in cfgs.size():
		var c: Dictionary = cfgs[i]
		var f: ActiveRagdollFighter = tracks[i].f
		f.spawn_shield = 0.0
		var v: Vector3 = c.get("vel", Vector3.ZERO)
		match c.get("mode", "raw"):
			"raw":
				if v != Vector3.ZERO or c.get("spin", 0.0) != 0.0:
					_set_velocity(f, v, c.get("spin", 0.0))
			"hit": # real launch / sweep reaction path
				f.receive_hit(f, 0, v, false, false, c.tier)
			"throw": # real victim-side throw path (arms the wall slam)
				if not dummy:
					dummy = _fighter(Vector3(0, 40, -1.65), false)
					dummy.set_physics_process(false)
					for limb: RigidBody3D in dummy.bodies.values():
						limb.freeze = true
					dummy.health = 0
				dummy.facing = 1 if v.x >= 0 else -1
				dummy._ground_y = _floor_y(c.at.x)
				f._take_throw(dummy, v)
		if c.get("mode", "raw") != "raw" and not f.knocked_down:
			tracks[i].noop = true
	await _step(tracks, roundi(seconds * hz))
	_finish(group, tracks)
	for t in tracks:
		t.f.free()
	if dummy:
		dummy.free()
	await physics_frame


# Greedy packing: fighters in one z lane stay >= 1.9 m apart so that
# _separation() and each other's poses cannot interfere.
func _run_packed(group: String, cfgs: Array, seconds: float, per_lane_gap := 1.9) -> void:
	var pending := cfgs.duplicate()
	while pending:
		var batch := []
		var used := {}
		var rest := []
		for c in pending:
			var placed := false
			for lane in LANES:
				var xs: Array = used.get_or_add(lane, [])
				if xs.all(func(x): return absf(x - c.at.x) >= per_lane_gap):
					xs.append(c.at.x)
					c.at.z = lane
					batch.append(c)
					placed = true
					break
			if not placed:
				rest.append(c)
		pending = rest
		await _fighter_batch(group, batch, seconds)


func _xs(lo: float, hi: float, step: float) -> Array:
	var out := []
	var x := lo
	while x < hi:
		out.append(x)
		x += step
	out.append(hi)
	return out


func _floor_xs() -> Array:
	# Fighter centres stay 0.45 m off the faces so spawns are legal.
	var out := _xs(WL + 0.45, WR - 0.45, 0.25)
	for p in floor_pts.slice(1, -1):
		out.append_array([p.x - 0.01, p.x, p.x + 0.01])
	return out


func _suite_drop() -> void:
	await _make_stage(false)
	for down in [false, true]:
		var cfgs := []
		for h in [0.05, 2.5, 9.0]:
			for x in _floor_xs():
				cfgs.append({"label": "drop down=%s h=%.2f" % [down, h], "at": Vector3(x, _floor_y(x) + h, 0), "down": down})
		await _run_packed("drop down=%s" % down, cfgs, 2.6)


func _suite_deck() -> void:
	await _make_stage(false)
	for name in decks:
		var pts: Array = decks[name]
		for down in [false, true]:
			var cfgs := []
			for h in [0.05, 2.0, 8.0]:
				var xs := _xs(pts[0].x + 0.02, pts[-1].x - 0.02, 0.25)
				xs.append_array([pts[0].x - 0.05, pts[-1].x + 0.05])
				for p in pts.slice(1, -1):
					xs.append(p.x)
				for x in xs:
					if x > WR - 0.45:
						continue
					cfgs.append({"label": "%s drop down=%s h=%.2f" % [name, down, h], "at": Vector3(x, _line_y(pts, x) + h, 0), "down": down})
			await _deck_packed("deck %s down=%s" % [name, down], cfgs, pts)


func _deck_packed(group: String, cfgs: Array, pts: Array) -> void:
	var pending := cfgs.duplicate()
	while pending:
		var batch := []
		var used := {}
		var rest := []
		for c in pending:
			var placed := false
			for lane in LANES:
				var xs: Array = used.get_or_add(lane, [])
				if xs.all(func(x): return absf(x - c.at.x) >= 1.9):
					xs.append(c.at.x); c.at.z = lane; batch.append(c); placed = true
					break
			if not placed:
				rest.append(c)
		pending = rest
		var tracks := []
		for c in batch:
			var f := _fighter(c.at, c.down)
			tracks.append(_new_track(c.label, f.bodies.values(), f, c.at, Vector3.ZERO))
		await _step(tracks, roundi(2.6 * hz))
		_finish(group, tracks)
		for t in tracks:
			t.f.free()
		await physics_frame


# Knocked-down bodies with spin onto the whole floor, corners and deck edges.
func _suite_tumble() -> void:
	await _make_stage(false)
	rng.seed = SEED
	var floor_cfg := []
	for x in _xs(WL + 0.5, WR - 0.5, 0.25):
		floor_cfg.append({"label": "tumble floor", "at": Vector3(x, _floor_y(x) + rng.randf_range(0.2, 3.0), 0), "down": true,
			"vel": Vector3(rng.randf_range(-12.8, 12.8), rng.randf_range(-14.6, 14.6), 0), "spin": rng.randf_range(-20, 20)})
	for side in [-1, 1]:
		var face := WL if side < 0 else WR
		for d in [0.3, 0.4, 0.55, 0.75]:
			for h in [0.2, 1.0, 4.0, 10.0]:
				for v in [Vector3(side * 4, -4, 0), Vector3(side * 12.8, -12.8, 0), Vector3(side * 21.5, -5, 0), Vector3(0, -21.5, 0)]:
					var x: float = face - side * d
					floor_cfg.append({"label": "tumble corner side=%d" % side, "at": Vector3(x, _floor_y(x) + h, 0), "down": true,
						"vel": v, "spin": rng.randf_range(-20, 20)})
	await _run_packed("tumble floor/corner", floor_cfg, 3.0)
	for name in decks:
		var pts: Array = decks[name]
		var cfgs := []
		for end in [pts[0].x, pts[-1].x]:
			for dx in [-0.4, -0.15, 0.0, 0.15, 0.4]:
				for v in [Vector3(0, 0, 0), Vector3(0, -12.8, 0), Vector3(0, -21.5, 0), Vector3(6, -6, 0), Vector3(-6, -6, 0)]:
					var x: float = end + dx
					if x > WR - 0.45:
						continue
					cfgs.append({"label": "tumble edge %s" % name, "at": Vector3(x, _line_y(pts, x) + 1.5, 0), "down": true,
						"vel": v, "spin": rng.randf_range(-20, 20)})
		for x in _xs(pts[0].x + 0.3, minf(pts[-1].x - 0.3, WR - 0.6), 0.25):
			for v in [Vector3(0, -21.5, 0), Vector3(8, -14.6, 0)]:
				cfgs.append({"label": "slam deck %s" % name, "at": Vector3(x, _line_y(pts, x) + 1.5, 0), "down": true,
					"vel": v, "spin": rng.randf_range(-20, 20)})
		await _deck_packed("tumble/slam %s" % name, cfgs, pts)


# Real movement inputs: run into walls, jump and second jump at walls, dash, dive.
func _suite_move() -> void:
	await _make_stage(false)
	for side in [-1, 1]:
		var face := WL if side < 0 else WR
		for d in [0.5, 2.0, 5.0]:
			for script in ["sprint", "walk", "jump", "double", "firefly", "firefly_down", "firefly_up", "dive"]:
				var x: float = face - side * d
				var f := _fighter(Vector3(x, _floor_y(x) + 0.02, 0), false)
				f.facing = side
				var t := _new_track("move %s side=%d d=%.1f" % [script, side, d], f.bodies.values(), f, f.position, Vector3.ZERO)
				await _step([t], roundi(0.35 * hz))
				f.set_move(float(side) * (0.4 if script == "walk" else 1.0), script != "walk")
				match script:
					"jump", "double", "dive":
						f.press(&"jump", Vector2(side, 1))
					"firefly":
						f.press(&"firefly", Vector2(side, 0))
					"firefly_down":
						f.press(&"firefly", Vector2(side, -1))
					"firefly_up":
						f.press(&"firefly", Vector2(side, 1))
				await _step([t], roundi(0.45 * hz))
				if script == "double":
					f.press(&"jump", Vector2(side, 1))
				elif script == "dive":
					f.press(&"kick", Vector2(0, -1))
				await _step([t], roundi(2.5 * hz))
				_finish("move " + script, [t])
				f.free()
				await physics_frame


func _suite_slam() -> void:
	await _make_stage(false)
	rng.seed = SEED
	# 12.8 throw, 21.5 firefly dash (fastest fighter velocity), 43 = 2x.
	for speed in [12.8, 21.5, 43.0]:
		var floor_cfg := []
		var wall_cfg := []
		var over_cfg := []
		for down in [false, true]:
			for x in _xs(WL + 0.5, WR - 0.5, 0.75):
				floor_cfg.append({"label": "floor v=%.1f down=%s" % [speed, down], "at": Vector3(x, _floor_y(x) + rng.randf_range(0.1, 3.0), 0),
					"down": down, "vel": Vector3(rng.randf_range(-2, 2), -speed, 0), "spin": rng.randf_range(-15, 15)})
			for side in [-1, 1]:
				var face := WL if side < 0 else WR
				for d in [0.45, 0.8, 1.5, 3.0]:
					for ang in [0.0, -20.0, -45.0, 30.0]:
						var x: float = face - side * d
						var h := rng.randf_range(0.05, 2.5)
						var v := Vector3(side * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed
						wall_cfg.append({"label": "wall side=%d v=%.1f ang=%d down=%s" % [side, speed, ang, down], "at": Vector3(x, _floor_y(x) + h, 0),
							"down": down, "vel": v, "spin": rng.randf_range(-15, 15)})
			for x in [WL + 0.5, WL + 3, -4.0, 0.0, 4.0, WR - 3, WR - 0.5]:
				for ang in [45.0, 70.0, 90.0, 110.0, 135.0]:
					over_cfg.append({"label": "up v=%.1f ang=%d down=%s" % [speed, ang, down], "at": Vector3(x, _floor_y(x) + 0.3, 0),
						"down": down, "vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "spin": rng.randf_range(-15, 15)})
		await _run_packed("slam floor v=%.1f" % speed, floor_cfg, 2.0)
		await _run_packed("slam wall/corner v=%.1f" % speed, wall_cfg, 2.0)
		await _run_packed("slam up v=%.1f" % speed, over_cfg, 3.6)
	# Real reaction paths.
	var cfgs := []
	for speed in [12.8, 21.5, 43.0]:
		for side in [-1, 1]:
			var face := WL if side < 0 else WR
			for d in [0.45, 0.9, 2.0]:
				var x: float = face - side * d
				for ang in [-30.0, 0.0, 21.3, 60.0]:
					var v := Vector3(side * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed
					var at := Vector3(x, _floor_y(x) + 0.05, 0)
					cfgs.append({"label": "throw v=%.1f ang=%d" % [speed, ang], "at": at, "down": false, "vel": v, "mode": "throw"})
					cfgs.append({"label": "launch v=%.1f ang=%d" % [speed, ang], "at": at, "down": false, "vel": v, "mode": "hit",
						"tier": ActiveRagdollFighter.HitTier.LAUNCH})
					cfgs.append({"label": "sweep v=%.1f ang=%d" % [speed, ang], "at": at, "down": false, "vel": v, "mode": "hit",
						"tier": ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN})
	await _run_packed("real-hit/throw at walls", cfgs, 2.6)


func _suite_control() -> void:
	# The probe must see failure when the collision it relies on is removed.
	await _make_stage(false)
	var rf := _fighter(Vector3(0, 0.02, 0), false)
	var rt := _new_track("ctl rescue", rf.bodies.values(), rf, rf.position, Vector3.ZERO)
	await _step([rt], roundi(0.5 * hz))
	for limb: RigidBody3D in rf.bodies.values():
		limb.global_position.y -= 1.4
	await _step([rt], roundi(0.5 * hz))
	_finish("CONTROL rescue (expect rescued=1)", [rt])
	rf.free()
	var deck_layers := {}
	for body in stage.find_children("*", "StaticBody3D", true, false):
		if body.name in ["MillDeck", "SolidSlab"]:
			deck_layers[body] = body.collision_layer
			body.collision_layer = 0
	var mid: float = (decks.MillDeck[0].x + decks.MillDeck[1].x) * 0.5
	await _fighter_batch("CONTROL no-deck fighter (expect deck_pass=1)", [{"label": "ctl", "at": Vector3(mid, decks.MillDeck[0].y + 1.0, 0), "down": true}], 1.5)
	await _prop_batch("CONTROL no-deck prop (expect deck_pass=1)", [{"kind": "crate", "at": Vector3(mid, decks.MillDeck[0].y + 1.5, 0)}], 1.5, true)
	for body in deck_layers:
		body.collision_layer = deck_layers[body]
	await _fighter_batch("CONTROL deck-on fighter", [{"label": "ctl", "at": Vector3(mid, decks.MillDeck[0].y + 1.0, 0), "down": true}], 1.5)
	await _prop_batch("CONTROL deck-on prop", [{"kind": "crate", "at": Vector3(mid, decks.MillDeck[0].y + 1.5, 0)}], 1.5, true)
	await _fighter_batch("CONTROL real-throw (expect noop=0)", [{"label": "ctl", "at": Vector3(0, 0.05, 0), "down": false, "vel": Vector3(12, 4, 0), "mode": "throw"}], 1.0)
	var f_body: StaticBody3D = stage.get_node("Floor")
	f_body.collision_layer = 0
	await _fighter_batch("CONTROL no-floor", [{"label": "ctl", "at": Vector3(0, 1, 0), "down": true}], 1.5)
	await _prop_batch("CONTROL no-floor prop", [{"kind": "crate", "at": Vector3(2, 2, 0)}], 1.5, true)
	f_body.collision_layer = 1
	await _fighter_batch("CONTROL floor-on", [{"label": "ctl", "at": Vector3(0, 1, 0), "down": true}], 1.5)
	stage.get_node("Walls").collision_layer = 0
	await _fighter_batch("CONTROL no-walls", [{"label": "ctl", "at": Vector3(WR - 1, 1, 0), "down": true, "vel": Vector3(21.5, 3, 0)}], 1.0)
	await _prop_batch("CONTROL no-walls prop", [{"kind": "crate", "at": Vector3(WL + 1, 2, 0), "vel": Vector3(-25, 3, 0)}], 1.0, true)


# Refute/confirm: unscaled is_out_of_bounds() vs scaled handle_oob().
func _suite_oob() -> void:
	await _make_stage(false)
	print("[BPW] kill_x=%.1f kill_y=%.2f scale=%.2f" % [stage.kill_x, stage.kill_y, stage.scale.x])
	for y in [-2.0, -3.0, -3.3, -4.0, -5.0, -5.4, -5.5, -6.0, -9.0]:
		var f := _fighter(Vector3(0, 0.2, 0), false)
		await _ticks(roundi(0.4 * hz))
		var safe := f._last_safe_pos
		# Collision off, so the pelvis stays where it is put for the check tick.
		var shift := Vector3(0, y, 0) - f.pelvis.global_position
		for limb: RigidBody3D in f.bodies.values():
			limb.collision_mask = 0
			limb.global_position += shift
			limb.linear_velocity = Vector3.ZERO
		await physics_frame
		await physics_frame
		print("[BPW] %d OOB teleport pelvis_y=%.2f safe=%s -> health=%d pelvis=%s" % [hz, y, _v(safe), f.health, _v(f.pelvis.global_position)])
		f.free()
		await physics_frame
	# Natural fall through the floor (floor exception) from standing and from a height.
	for h in [0.05, 3.0, 12.0, 30.0]:
		var f := _fighter(Vector3(0, h, 0), false)
		await _ticks(roundi(0.1 * hz))
		if h < 1:
			await _ticks(roundi(0.4 * hz))
		for limb: RigidBody3D in f.bodies.values():
			limb.add_collision_exception_with(stage.get_node("Floor"))
		var low := INF
		var vy := 0.0
		for i in roundi(2.5 * hz):
			await physics_frame
			low = minf(low, f.pelvis.global_position.y)
			vy = minf(vy, f.pelvis.linear_velocity.y)
			if f.health <= 0 or (low < -1.0 and f.pelvis.global_position.y > 0):
				break
		print("[BPW] %d OOB natural-fall h=%.2f safe_finite=%s -> health=%d min_y=%.2f vy=%.1f end=%s" % [hz, h, f._last_safe_pos.is_finite(), f.health, low, vy, _v(f.pelvis.global_position)])
		f.free()
		await physics_frame
	# Outward limit: nearest x at which the KO fires, versus the wall.
	for x in [13.0, 13.9, 14.1]:
		print("[BPW] %d OOB is_out_of_bounds(x=%.1f,y=2)=%s wall_outer=%.2f/%.2f" % [hz, x, stage.is_out_of_bounds(Vector3(x, 2, 0)), WL - 2 * WALL_HALF, WR + 2 * WALL_HALF])


# ---- props ----

func _make_prop(kind: String, at: Vector3, unbreakable: bool) -> WeaponProp:
	var p: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	if unbreakable:
		p.break_impulse = 0.0
	p.position = at
	root.add_child(p)
	return p


func _prop_parts(p: WeaponProp) -> Array:
	var parts: Array = [p]
	if p.kind == &"nunchaku":
		parts.append_array([p.get_node("Chain"), p.get_node("FreeHandle")])
	return parts


# cfg: {kind, at, vel, rot, spin}
func _prop_batch(group: String, cfgs: Array, seconds: float, unbreakable: bool) -> void:
	var tracks := []
	for c in cfgs:
		var p := _make_prop(c.kind, c.at, unbreakable)
		p.rotation.z = c.get("rot", 0.0)
		if c.kind == "nunchaku":
			p._align_links()
		var parts := _prop_parts(p)
		for part: RigidBody3D in parts:
			# Static geometry only: isolate concurrent trials from one another.
			part.collision_mask = 1 | 2 | 256
			part.linear_velocity = c.get("vel", Vector3.ZERO)
			part.angular_velocity.z = c.get("spin", 0.0)
		var t := _new_track("%s %s" % [c.kind, c.get("label", "")], parts, null, c.at, c.get("vel", Vector3.ZERO))
		t["prop"] = p
		tracks.append(t)
	await _step(tracks, roundi(seconds * hz))
	var rests := {}
	for t in tracks:
		if not is_instance_valid(t.prop) or t.prop.is_queued_for_deletion():
			continue
		var p: WeaponProp = t.prop
		if p.linear_velocity.length() < 0.1:
			for part in t.bodies:
				var e := _extent(part)
				var gap: float = e[0] - _floor_y(clampf(e[1], WL, WR))
				if gap < 0.3:
					var r: Array = rests.get_or_add(t.label.get_slice(" ", 0), [INF, -INF, 0])
					r[0] = minf(r[0], gap); r[1] = maxf(r[1], gap); r[2] += 1
	if rests:
		for k in rests:
			print("[BPW] %d REST %s %s floor_gap_min=%.3f max=%.3f n=%d" % [hz, group, k, rests[k][0], rests[k][1], rests[k][2]])
	_finish(group, tracks)
	for t in tracks:
		if is_instance_valid(t.prop):
			t.prop.free()
	for n in root.get_children():
		if n != stage and n not in keep:
			n.free()
	await physics_frame


func _suite_prop() -> void:
	await _make_stage(false)
	rng.seed = SEED
	for kind in PROPS:
		var cfgs := []
		for x in _floor_xs():
			for h in [0.4, 4.0, 12.0]:
				# The staff is 2.72 m long; keep its spawn inside the walls.
				var m := 1.4 if kind == "staff" else 0.5
				var px := clampf(x, WL + m, WR - m)
				cfgs.append({"kind": kind, "label": "drop h=%.1f" % h, "at": Vector3(px, _floor_y(px) + h + (1.4 if kind == "staff" else 0.3), 0),
					"rot": rng.randf_range(-PI, PI)})
		await _prop_batch("prop drop " + kind, cfgs, 3.5, true)
		# Throw/knock speeds: each kind's release speed up to shuriken 32, then 1.5x.
		var slams := []
		for speed in [16.75, 31.4, 62.8]:
			var m := 1.5 if kind == "staff" else 0.7
			for side in [-1, 1]:
				var face := WL if side < 0 else WR
				for d in [m, m + 1.0, m + 3.0]:
					for ang in [0.0, -20.0, -45.0, -90.0, 30.0]:
						var x: float = face - side * d
						slams.append({"kind": kind, "label": "slam v=%.1f ang=%d side=%d" % [speed, ang, side],
							"at": Vector3(x, _floor_y(x) + m + rng.randf_range(0.1, 2.0), 0),
							"vel": Vector3(side * cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed,
							"rot": rng.randf_range(-PI, PI), "spin": rng.randf_range(-20, 20)})
			for x in _xs(WL + 1.5, WR - 1.5, 1.5):
				for ang in [-90.0, 90.0, 60.0, 120.0]:
					slams.append({"kind": kind, "label": "slam v=%.1f ang=%d" % [speed, ang], "at": Vector3(x, _floor_y(x) + 2.0, 0),
						"vel": Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed, "rot": rng.randf_range(-PI, PI), "spin": rng.randf_range(-20, 20)})
		await _prop_batch("prop slam " + kind, slams, 3.0, true)
		var decks_cfg := []
		for name in decks:
			var pts: Array = decks[name]
			for x in _xs(pts[0].x + 0.05, minf(pts[-1].x - 0.05, WR - 1.5), 0.25):
				for drop in [[1.0, 0.0], [6.0, 0.0], [2.0, -32.0]]:
					decks_cfg.append({"kind": kind, "label": "%s h=%.1f v=%.1f" % [name, drop[0], drop[1]],
						"at": Vector3(x, _line_y(pts, x) + drop[0] + (1.4 if kind == "staff" else 0.0), 0), "vel": Vector3(0, drop[1], 0),
						"rot": rng.randf_range(-0.6, 0.6)})
		await _prop_batch("prop deck " + kind, decks_cfg, 3.0, true)
		# Breakables with breaking live: the body and its debris/contents.
		if kind in ["clay_pot", "gold_pot", "crate"]:
			var br := []
			for x in _xs(WL + 0.7, WR - 0.7, 1.0):
				br.append({"kind": kind, "label": "break", "at": Vector3(x, _floor_y(x) + 6, 0), "vel": Vector3(8, -20, 0)})
			await _prop_batch("prop breaking " + kind, br, 2.0, false)


# Debris shards and crate/pot contents after breaking against walls and floor.
func _suite_debris() -> void:
	await _make_stage(false)
	rng.seed = SEED
	var contents := {"clay_pot": "noodles", "gold_pot": "shuriken", "crate": "nunchaku"}
	for kind in contents:
		var bad := {}
		var total := 0
		var seen: Array[Node] = []
		var spots := []
		for side in [-1, 1]:
			for d in [0.4, 0.8, 2.0, 5.0]:
				for v in [Vector3(side * 16, 2, 0), Vector3(side * 8, -20, 0), Vector3(side * 32, 0, 0)]:
					spots.append([Vector3((WR if side > 0 else WL) - side * d, 1.2, 0), v])
		for s in spots:
			var p := _make_prop(kind, s[0], false)
			p.contents = load("res://scenes/props/%s.tscn" % contents[kind])
			for part in _prop_parts(p):
				part.linear_velocity = s[1]
			await _ticks(roundi(1.6 * hz))
			var queue: Array = root.get_children().filter(func(n): return n not in keep)
			while queue:
				var n: Node = queue.pop_back()
				queue.append_array(n.get_children())
				if n is RigidBody3D and n != stage:
					total += 1
					var q: Vector3 = n.global_position
					var why := ""
					if q.x < WL - 0.1 or q.x > WR + 0.1: why = "wall"
					elif absf(q.z) > 1.7: why = "z_off_edge"
					elif q.y < _floor_y(q.x) - 0.1: why = "floor"
					if why:
						var key := why + (" content" if n is WeaponProp else " shard")
						if not bad.has(key):
							bad[key] = [0, "from=%s v=%s end=%s" % [_v(s[0]), _v(s[1]), _v(q)]]
						bad[key][0] += 1
			for n in root.get_children():
				if n != stage and n not in keep:
					n.free()
			await physics_frame
		print("[BPW] %d DEBRIS %s breaks=%d bodies=%d bad=%s" % [hz, kind, spots.size(), total, bad])


# Real pickup -> carry -> release next to walls (held props ignore WORLD for some kinds).
func _suite_held() -> void:
	await _make_stage(false)
	rng.seed = SEED
	for kind in PROPS:
		var tracks_n := 0
		var fails := 0
		var picked := 0
		for side in [-1, 1]:
			for d in [0.4, 0.55, 0.75, 1.0, 1.4]:
				for act in ["drop", "throw_fwd", "throw_down", "throw_diag", "throw_up", "knockdown", "swing"]:
					var face := WL if side < 0 else WR
					var f := _fighter(Vector3(face - side * d, _floor_y(face - side * d) + 0.02, 0), false)
					f.facing = side
					await _ticks(roundi(0.35 * hz))
					var p := _make_prop(kind, f.position + Vector3.UP, true)
					var ok := p.pickup(f)
					if ok:
						picked += 1
					# Lean into the wall while holding it.
					f.set_move(float(side), false)
					var t := _new_track("%s side=%d d=%.2f %s" % [kind, side, d, act], _prop_parts(p), null, f.pelvis.global_position, Vector3.ZERO)
					var held_wall := 0.0
					var held_floor := 0.0
					for i in roundi(0.5 * hz):
						await physics_frame
						var m := _measure(t)
						held_wall = maxf(held_wall, m[1])
						held_floor = maxf(held_floor, m[0])
					t.floor_t = 0.0
					t.wall_t = 0.0
					f.set_move(0.0, false)
					var aims := {"throw_fwd": Vector2(side, 0), "throw_down": Vector2(0, -1), "throw_diag": Vector2(side, -1), "throw_up": Vector2(side, 1)}
					if is_instance_valid(p) and ok:
						if act == "drop":
							p.drop()
						elif act == "knockdown":
							f.receive_hit(f, 0, Vector3(side * 8, 3, 0), false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
						elif act == "swing":
							f.swing_prop(Vector2(side, -1))
						else:
							p.throw_prop(aims[act])
					await _step([t], roundi(2.2 * hz))
					if is_instance_valid(p):
						if act == "swing":
							p.drop()
							await _step([t], roundi(1.5 * hz))
						t.label += " held_wall=%.2f held_floor=%.2f" % [held_wall, held_floor]
						_finish("held " + kind, [t])
						p.free()
					f.free()
					for n in root.get_children():
						if n != stage and n not in keep:
							n.free()
					await physics_frame
		print("[BPW] %d HELD %s pickups=%d" % [hz, kind, picked])


# Real grab input then directional throw next to each wall.
func _suite_grab() -> void:
	await _make_stage(false)
	var attempts := 0
	var grabbed := 0
	var thrown := 0
	for side in [-1, 1]:
		for d in [0.4, 0.7, 1.1, 1.8, 3.0]:
			for gap in [0.6, 0.9]:
				for aim in [Vector2(1, 0), Vector2(1, -1), Vector2(1, 1), Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0)]:
					attempts += 1
					var face := WL if side < 0 else WR
					var bx: float = face - side * d
					var a := _fighter(Vector3(bx - side * gap, _floor_y(bx) + 0.02, 0), false)
					var b := _fighter(Vector3(bx, _floor_y(bx) + 0.02, 0), false)
					a.facing = side
					b.facing = -side
					b.spawn_shield = 0.0
					a.spawn_shield = 0.0
					var dir := Vector2(aim.x * side, aim.y)
					var ta := _new_track("thrower d=%.1f aim=%s" % [d, dir], a.bodies.values(), a, a.position, Vector3.ZERO)
					var tb := _new_track("victim side=%d d=%.1f gap=%.1f aim=%s" % [side, d, gap, dir], b.bodies.values(), b, b.position, Vector3.ZERO)
					await _step([ta, tb], roundi(0.4 * hz))
					a.press(&"grab", Vector2(side, 0))
					var got := false
					for i in roundi(1.2 * hz):
						await _step([ta, tb], 1)
						if is_instance_valid(a.carrying) or is_instance_valid(a.grip):
							got = true
							break
					if got:
						grabbed += 1
						a.set_move(float(side), false)
						await _step([ta, tb], roundi(0.45 * hz))
						a.set_move(0.0, false)
						a.press(&"throw", dir)
						for i in roundi(1.0 * hz):
							await _step([ta, tb], 1)
							if not is_instance_valid(a.carrying) and not is_instance_valid(a.grip):
								thrown += 1
								break
					await _step([ta, tb], roundi(2.2 * hz))
					_finish("grab/throw", [ta, tb])
					a.free()
					b.free()
					await physics_frame
	print("[BPW] %d GRAB attempts=%d grabbed=%d released=%d" % [hz, attempts, grabbed, thrown])


func _suite_z() -> void:
	await _make_stage(false)
	var f := _fighter(Vector3(0, 0.1, 1.55), false)
	var parts: Array = f.bodies.values()
	var locked := parts.all(func(b): return b.axis_lock_linear_z and b.axis_lock_angular_x and b.axis_lock_angular_y)
	for limb: RigidBody3D in parts:
		limb.linear_velocity = Vector3(0, 0, 30)
		limb.apply_central_impulse(Vector3(0, 0, 40) * limb.mass)
	var t := _new_track("z-kick", parts, f, f.position, Vector3(0, 0, 30))
	await _step([t], hz)
	print("[BPW] %d Z fighter locked=%s max_dz=%.4f" % [hz, locked, t.z])
	f.free()
	for kind in PROPS:
		var p := _make_prop(kind, Vector3(0, 1, 1.55), true)
		var pp := _prop_parts(p)
		var lk := pp.all(func(b): return b.axis_lock_linear_z and b.axis_lock_angular_x and b.axis_lock_angular_y)
		for b: RigidBody3D in pp:
			b.linear_velocity = Vector3(2, 0, 30)
		var tp := _new_track("z " + kind, pp, null, p.position, Vector3(2, 0, 30))
		await _step([tp], 2 * hz)
		print("[BPW] %d Z %s locked=%s max_dz=%.4f end=%s" % [hz, kind, lk, tp.z, _v(p.global_position)])
		p.free()
		await physics_frame


# ---- sails ----

func _suite_sail() -> void:
	await _make_stage(true)
	var hub: Vector3 = stage.to_global(stage._hub)
	var reach: float = stage.RADIUS * H
	print("[BPW] hub=%s radius=%.2f speed=%.3f rad/s tip=%.2f m/s" % [_v(hub), reach, stage._speed(), stage._speed() * reach])
	for phase in [0, 1, 2]:
		var cfgs := []
		for down in [false, true]:
			for x in _xs(hub.x - reach - 0.5, minf(hub.x + reach + 0.5, WR - 0.45), 0.5):
				cfgs.append({"label": "floor phase=%d down=%s" % [phase, down], "at": Vector3(x, _floor_y(x) + 0.05, 0), "down": down})
			for name in decks:
				var pts: Array = decks[name]
				for x in _xs(pts[0].x + 0.1, minf(pts[-1].x - 0.1, WR - 0.45), 0.6):
					cfgs.append({"label": "%s phase=%d down=%s" % [name, phase, down], "at": Vector3(x, _line_y(pts, x) + 0.05, 0), "down": down})
			for x in _xs(hub.x - reach, hub.x + reach, 1.2):
				cfgs.append({"label": "rotor-drop phase=%d down=%s" % [phase, down], "at": Vector3(x, hub.y + 6.0, 0), "down": down})
		await _sail_groups("sail fighters", cfgs, phase, 7.6)
	await _sail_props(hub, reach)


# Fighters share z=0 (the rails are only +-0.6 m deep); spread batches in x.
func _sail_groups(group: String, cfgs: Array, phase: int, seconds: float) -> void:
	var pending := cfgs.duplicate()
	while pending:
		var batch := []
		var rest := []
		for c in pending:
			if batch.all(func(o): return absf(o.at.x - c.at.x) >= 1.9 or absf(o.at.y - c.at.y) >= 2.5):
				batch.append(c)
			else:
				rest.append(c)
		pending = rest
		stage._angle = phase * PI / 6.0
		await _fighter_batch(group, batch, seconds)


func _sail_props(hub: Vector3, reach: float) -> void:
	for phase in [0, 1, 2]:
		for kind in PROPS:
			var tracks := []
			var places := []
			for x in _xs(hub.x - reach, minf(hub.x + reach, WR - 1.5), 1.5):
				places.append(Vector3(x, _floor_y(x) + (1.5 if kind == "staff" else 0.5), 0))
			for name in decks:
				var pts: Array = decks[name]
				for x in _xs(pts[0].x + 0.2, minf(pts[-1].x - 0.2, WR - 1.5), 1.2):
					places.append(Vector3(x, _line_y(pts, x) + (1.5 if kind == "staff" else 0.5), 0))
			stage._angle = phase * PI / 6.0
			for at in places:
				var p := _make_prop(kind, at, true)
				p.collision_mask |= 256
				var t := _new_track("%s phase=%d" % [kind, phase], _prop_parts(p), null, at, Vector3.ZERO)
				t["prop"] = p
				tracks.append(t)
			await _step(tracks, roundi(7.6 * hz))
			_finish("sail prop " + kind, tracks)
			for t in tracks:
				if is_instance_valid(t.prop):
					t.prop.free()
			for n in root.get_children():
				if n != stage and n not in keep:
					n.free()
			await physics_frame
