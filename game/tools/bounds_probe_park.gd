extends SceneTree
## Bounds / collision sweep for City Park at match scale (1.7). Audit tool.
## ./play.sh --headless --fixed-fps 60 --script res://tools/bounds_probe_park.gd -- \
##     --cats=drop,knock,move,wedge,combat,prop,held --hz=60,120 --log=/tmp/park.log
## Positions in output are STAGE-LOCAL (world / 1.7); velocities are world m/s.
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := "res://scenes/stages/city_park.tscn"
const T := 0.02  # stage units a body centre may sink before it counts
const WALL_L := -6.375
const WALL_R := 5.390625
const FACE_L := -3.875
const FACE_R := 2.890625
const TOP_L := 2.1066
const TOP_R := 2.0142
const PROPS := ["clay_pot", "gold_pot", "staff", "noodles", "shuriken", "fish", "ball"]
var decks := []  # [name, x0, y0, x1, y1]

var arena: Node3D
var stage: Node3D
var watch: Watch
var hz := 120
var log_file: FileAccess
var stats := {}  # cat -> [run, failed]
var signatures := {}  # key -> [count, example]
var max_com := 0.0
var max_part := 0.0
var max_com_src := ""
var logged := 0


class Solo extends ActiveRagdollFighter:
	# Batched static-geometry cases must not shove each other.
	func _separation() -> float:
		return 0.0


class Subject:
	var cat := ""
	var label := ""
	var seed_v := 0
	var start := Vector3.ZERO
	var vel := Vector3.ZERO
	var fighter: ActiveRagdollFighter
	var prop: Node3D
	var flags := {}  # flag -> [ticks_total, streak, max_streak, max_depth, first_pos]
	var prev := Vector3.INF
	var peak := -INF
	var low := INF
	var dead := false
	var expect_out := false  # prop that was freed/shattered


class Watch extends Node:
	var owner_tree
	var subjects: Array = []
	var ticks := 0
	var dt_seen := 0.0

	func _init() -> void:
		process_physics_priority = 29

	func _physics_process(dt: float) -> void:
		dt_seen = dt
		ticks += 1
		for s in subjects:
			owner_tree._observe(s, dt)


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.get_slice("=", 1)
	return fallback


# ---------- geometry oracle (stage-local) ----------

func _deck_y(d: Array, x: float) -> float:
	return lerpf(d[2], d[4], (x - d[1]) / (d[3] - d[1]))


func _solid_top(x: float) -> float:
	return TOP_L if x < FACE_L else (TOP_R if x > FACE_R else 0.0)


func _top(x: float) -> float:
	var y := _solid_top(x)
	for d in decks:
		if x >= d[1] and x <= d[3]:
			y = maxf(y, _deck_y(d, x))
	return y


func _violation(p: Vector3) -> Array:
	if absf(p.z) > 1.0:
		return ["Z_PLANE", absf(p.z) - 1.0]
	if p.x < -6.875 or p.x > 5.8906:
		return ["ESCAPE_X" if p.y <= 17.0 else "OVER_WALL", maxf(-6.875 - p.x, p.x - 5.8906)]
	if p.y <= 17.0 and (p.x < WALL_L - T or p.x > WALL_R + T):
		return ["IN_WALL", maxf(WALL_L - p.x, p.x - WALL_R)]
	if p.y < -T:
		return ["BELOW_FLOOR", -p.y]
	if p.x < FACE_L - T and p.y < TOP_L - T:
		return ["IN_FOUND_L", minf(TOP_L - p.y, FACE_L - p.x)]
	if p.x > FACE_R + T and p.y < TOP_R - T:
		return ["IN_FOUND_R", minf(TOP_R - p.y, p.x - FACE_R)]
	return []


func _flag(s: Subject, key: String, depth: float, at: Vector3, seen: Dictionary) -> void:
	seen[key] = true
	var f: Array = s.flags.get(key, [0, 0, 0, 0.0, at])
	f[0] += 1
	f[1] += 1
	f[2] = maxi(f[2], f[1])
	f[3] = maxf(f[3], depth)
	s.flags[key] = f


func _observe(s: Subject, dt: float) -> void:
	if s.dead:
		return
	var seen := {}
	if s.fighter:
		var f := s.fighter
		if not is_instance_valid(f):
			s.dead = true
			return
		var p := f.pelvis.global_position / H
		for part: RigidBody3D in f.bodies.values():
			var at := part.global_position / H
			var v := _violation(at)
			if v:
				_flag(s, v[0], v[1], at, seen)
			max_part = maxf(max_part, part.linear_velocity.length())
		if not f.pelvis.freeze:
			var sp := f._velocity().length()
			if sp > max_com:
				max_com = sp
				max_com_src = "%s %s" % [s.cat, s.label]
		if s.prev.is_finite():
			if (p - s.prev).length() * H > f.pelvis.linear_velocity.length() * dt + 0.8:
				_flag(s, "TELEPORT_RESCUE", 0, s.prev, seen)
			if f._drop_time <= 0 and p.y < s.prev.y and not is_instance_valid(f.held_by):
				for d in decks:
					if p.x > d[1] + 0.02 and p.x < d[3] - 0.02 and s.prev.x > d[1] and s.prev.x < d[3] \
							and s.prev.y >= _deck_y(d, s.prev.x) + T and p.y < _deck_y(d, p.x) - T:
						_flag(s, "DECK_CROSS_" + d[0], _deck_y(d, p.x) - p.y, p, seen)
		if absf(p.x) > 7.0:
			_flag(s, "KILL_X", absf(p.x) - 7.0, p, seen)
		if p.y < -2.0:
			_flag(s, "KILL_Y", -2.0 - p.y, p, seen)
		s.prev = p
		s.peak = maxf(s.peak, p.y)
		s.low = minf(s.low, p.y)
	else:
		if not is_instance_valid(s.prop) or s.prop.is_queued_for_deletion():
			s.dead = true
			return
		var bodies := [s.prop]
		if s.prop.has_node("Chain"):
			bodies.append_array([s.prop.get_node("Chain"), s.prop.get_node("FreeHandle")])
		for b: Node3D in bodies:
			# Use the collider centre: held staff/fish offset it from the origin.
			var at: Vector3 = (b.get_node("Collision") as Node3D).global_position / H if b.has_node("Collision") else b.global_position / H
			var v := _violation(at)
			if v:
				_flag(s, v[0], v[1], at, seen)
			var p := at
			if b == s.prop:
				if s.prev.is_finite() and p.y < s.prev.y and not is_instance_valid(s.prop.get("holder")):
					for d in decks:
						if p.x > d[1] + 0.02 and p.x < d[3] - 0.02 and s.prev.x > d[1] and s.prev.x < d[3] \
								and s.prev.y >= _deck_y(d, s.prev.x) + 0.05 and p.y < _deck_y(d, p.x) - 0.05:
							_flag(s, "DECK_CROSS_" + d[0], _deck_y(d, p.x) - p.y, p, seen)
				s.prev = p
				s.peak = maxf(s.peak, p.y)
				s.low = minf(s.low, p.y)
	for key in s.flags:
		if not seen.has(key):
			s.flags[key][1] = 0


# ---------- bookkeeping ----------

func _v(v: Vector3) -> String:
	return "(%.3f,%.3f)" % [v.x, v.y]


func _finish(s: Subject, extra: Array = []) -> void:
	if not stats.has(s.cat):
		stats[s.cat] = [0, 0]
	stats[s.cat][0] += 1
	var bad := []
	var final_pos := s.prev
	for key: String in s.flags:
		var f: Array = s.flags[key]
		var secs: float = f[2] / float(hz)
		var cls := "BRIEF"
		if f[1] > 0 and not s.dead:
			cls = "FINAL"
		elif secs > 0.1:
			cls = "SUSTAINED"
		# Brief shallow solver penetration is not a defect by itself.
		var serious: bool = cls != "BRIEF" or secs > 0.034 or f[3] > 0.12 \
				or key.begins_with("DECK") or key.begins_with("KILL") or key in ["TELEPORT_RESCUE", "ESCAPE_X", "OVER_WALL", "Z_PLANE"]
		if serious:
			bad.append("%s:%s d=%.3f t=%.3fs at%s" % [key, cls, f[3], secs, _v(f[4])])
			var k := "%s|%s|%s|hz%d" % [s.cat, key, cls, hz]
			if not signatures.has(k):
				signatures[k] = [0, 0.0, ""]
			signatures[k][0] += 1
			if f[3] >= signatures[k][1]:
				signatures[k][1] = f[3]
				signatures[k][2] = "%s seed=%d start%s v%s end%s d=%.3f t=%.3f first%s" % [s.label, s.seed_v, _v(s.start), _v(s.vel), _v(final_pos), f[3], secs, _v(f[4])]
	for e: String in extra:
		bad.append(e)
		var k := "%s|%s|hz%d" % [s.cat, e.get_slice(" ", 0), hz]
		if not signatures.has(k):
			signatures[k] = [0, 0.0, "%s seed=%d start%s v%s end%s %s" % [s.label, s.seed_v, _v(s.start), _v(s.vel), _v(final_pos), e]]
		signatures[k][0] += 1
	if bad:
		stats[s.cat][1] += 1
		if logged < 6000:
			logged += 1
			log_file.store_line("hz%d %s %s seed=%d start%s v%s end%s | %s" % [hz, s.cat, s.label, s.seed_v, _v(s.start), _v(s.vel), _v(final_pos), " ; ".join(bad)])


func _ticks(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame
		if hz == 120:
			await physics_frame


func _setup() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	stage = load(STAGE).instantiate()
	stage.scale = Vector3.ONE * H
	arena.add_child(stage)
	watch = Watch.new()
	watch.owner_tree = self
	arena.add_child(watch)
	await _ticks(0.1)


func _clear() -> void:
	watch.subjects.clear()
	for c in arena.get_children():
		if c != stage and c != watch:
			c.free()
	await physics_frame
	await physics_frame


func _fighter(x: float, y: float, solo := true, z := 0.0) -> ActiveRagdollFighter:
	var f := FIGHTER.instantiate()
	if solo:
		f.set_script(Solo)
	f.position = Vector3(x * H, y * H, z)
	arena.add_child(f)
	return f


func _subject(cat: String, label: String, f: ActiveRagdollFighter, start: Vector3, vel := Vector3.ZERO, seed_v := 0) -> Subject:
	var s := Subject.new()
	s.cat = cat
	s.label = label
	s.fighter = f
	s.start = start
	s.vel = vel
	s.seed_v = seed_v
	watch.subjects.append(s)
	return s


func _set_velocity(f: ActiveRagdollFighter, v: Vector3, spin: float) -> void:
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		var r := limb.global_position - com
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = v + (Vector3.BACK * spin).cross(r)


func _down(f: ActiveRagdollFighter) -> void:
	f.knocked_down = true
	f._down_time = 1.0
	f.grounded = false


func _flush(batch: Array, seconds: float) -> void:
	await _ticks(seconds)
	for s: Subject in batch:
		_finish(s)
	await _clear()


func _xs(step: float, fine: float) -> Array:
	var out := []
	var x := WALL_L + 0.25
	while x <= WALL_R - 0.25:
		out.append(snappedf(x, 0.001))
		x += step
	for edge in [FACE_L, FACE_R, -3.406, 2.422, WALL_L + 0.25, WALL_R - 0.25]:
		for i in range(-20, 21):
			var e: float = edge + i * fine
			if e >= WALL_L + 0.24 and e <= WALL_R - 0.24:
				out.append(snappedf(e, 0.001))
	return out


# ---------- 1. dense drops ----------

func _cat_drop() -> void:
	var rng := RandomNumberGenerator.new()
	var batch := []
	var i := 0
	# name, height above top (stage), downward speed, max |spin|, down, from under deck
	var variants := [["upright", 0.15, 0.0, 0.0, false, false], ["tumble", 0.4, 0.0, 14.0, true, false],
		["slam15", 0.3, 15.0, 26.0, true, false], ["slam30", 0.5, 30.0, 26.0, true, false],
		["under_up", 0.02, 0.0, 0.0, false, true], ["under_tumble", 0.1, 10.0, 20.0, true, true]]
	for var_i in variants.size():
		var vr: Array = variants[var_i]
		for x: float in _xs(0.05, 0.005 if var_i < 2 else 0.01):
			i += 1
			var seed_v := 1000 + i
			rng.seed = seed_v
			var base := 0.0
			for dx in [-0.22, -0.11, 0.0, 0.11, 0.22]:
				base = maxf(base, _solid_top(x + dx) if vr[5] else _top(x + dx))
			var y: float = base + vr[1]
			var f := _fighter(x, y)
			f.facing = 1 if rng.randf() < 0.5 else -1
			var vel := Vector3(rng.randf_range(-1.5, 1.5) if vr[4] else 0.0, -vr[2], 0)
			if vr[4]:
				_down(f)
				_set_velocity(f, vel, rng.randf_range(-vr[3], vr[3]))
			batch.append(_subject("drop_" + vr[0], vr[0], f, Vector3(x, y, 0), vel, seed_v))
			if batch.size() >= 120:
				await _flush(batch, 2.5)
				batch = []
	if batch:
		await _flush(batch, 2.5)


# ---------- 2. knockbacks ----------

func _knock_sites() -> Array:
	# name, x, y, list of angles in degrees (0 = +x, 90 = up)
	var out := []
	var left := [180, 195, 210, 165, 145, 120]
	var right := [0, -15, -30, 15, 35, 60]
	for d in [0.35, 1.0]:
		out.append(["laneL_face", FACE_L + d, 0.02, left])
		out.append(["laneR_face", FACE_R - d, 0.02, right])
		out.append(["airL_face", FACE_L + d, 0.9, left])
		out.append(["airR_face", FACE_R - d, 0.9, right])
		out.append(["foundL_wall", WALL_L + d, TOP_L + 0.02, left])
		out.append(["foundR_wall", WALL_R - d, TOP_R + 0.02, right])
		out.append(["roofL_wall", WALL_L + d, _top(WALL_L + d) + 0.05, left])
		out.append(["roofR_wall", WALL_R - d, _top(WALL_R - d) + 0.05, right])
		out.append(["skyL_wall", WALL_L + d, 8.0, left])
		out.append(["skyR_wall", WALL_R - d, 8.0, right])
	var down := [270, 250, 290, 225, 315]
	for x in [FACE_L, -3.406, -2.0, 0.0, 1.5, 2.422, FACE_R]:
		out.append(["floor_down", x, 1.2, down])
	for x in [-6.0, -5.0, -4.2, -3.875, -3.5, 2.55, 2.891, 3.4, 4.2, 5.0]:
		out.append(["roof_down", x, _top(x) + 0.8, down])
		out.append(["under_up", x, _solid_top(x) + 0.02, [90, 70, 110]])
	for x in [WALL_L + 0.3, WALL_L + 1.2, WALL_R - 1.2, WALL_R - 0.3]:
		out.append(["overwall", x, _top(x) + 0.05, [90, 93, 87, 100, 80] ])
	return out


func _cat_knock() -> void:
	var modes := ["hit", "sweep", "rawtumble", "rawupright", "throw"]
	# 8..17.5 reachable in play; 21.5 directed dash; 27 and 32.3 are margin.
	var speeds := [8.0, 13.2, 17.5, 21.5, 27.0, 32.3]
	var rng := RandomNumberGenerator.new()
	var batch := []
	var source: ActiveRagdollFighter
	var i := 0
	for mode: String in modes:
		for speed: float in speeds:
			for site: Array in _knock_sites():
				for ang: int in site[3]:
					i += 1
					var seed_v := 200000 + i
					rng.seed = seed_v
					var f := _fighter(site[1], site[2])
					f.facing = 1 if rng.randf() < 0.5 else -1
					var v := Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed
					var band := "game" if speed <= 17.5 else ("directed" if speed <= 21.5 else "margin")
					var s := _subject("knock_%s_%s" % [band, mode], "%s a%d %dms" % [site[0], ang, roundi(speed)], f, Vector3(site[1], site[2], 0), v, seed_v)
					match mode:
						"hit":
							f.receive_hit(f, 1, v, false, false, ActiveRagdollFighter.HitTier.LAUNCH)
						"sweep":
							f.receive_hit(f, 1, v, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
						"rawtumble":
							_down(f)
							_set_velocity(f, v, rng.randf_range(-26, 26))
						"rawupright":
							_set_velocity(f, v, 0.0)
						"throw":
							if not is_instance_valid(source):
								source = _fighter(-1.0, 0.0, true, 0.0)
							source.facing = 1 if v.x >= 0 else -1
							source._ground_y = _solid_top(site[1]) * H
							f._take_throw(source, v)
					batch.append(s)
					if batch.size() >= 110:
						await _flush(batch, 3.5 if site[0] != "overwall" else 5.0)
						batch = []
		if batch:
			await _flush(batch, 5.0)
			batch = []


# ---------- 3. normal movement ----------

# script: list of [seconds, axis, run, move, aim]
func _drive(f: ActiveRagdollFighter, script: Array) -> void:
	for step: Array in script:
		f.set_move(step[1], step[2])
		if step[3] != &"":
			f.press(step[3], step[4])
		await _ticks(step[0])


func _moves(dir: float) -> Dictionary:
	var up := Vector2(dir * 0.3, 1).normalized()
	return {
		"walk": [[5.0, dir, false, &"", Vector2.ZERO]],
		"sprint": [[4.0, dir, true, &"", Vector2.ZERO]],
		"jump": [[0.6, dir, true, &"", Vector2.ZERO], [0.35, dir, true, &"jump", up], [0.3, dir, true, &"jump", up], [2.0, dir, false, &"", Vector2.ZERO]],
		"walljump": [[0.8, dir, true, &"", Vector2.ZERO], [0.25, dir, true, &"jump", up], [0.3, dir, false, &"wall_jump", up], [0.3, dir, false, &"wall_jump", up], [2.0, 0.0, false, &"", Vector2.ZERO]],
		"dive": [[0.4, dir, true, &"", Vector2.ZERO], [0.35, dir, true, &"jump", up], [1.5, dir, true, &"punch", Vector2(dir * 0.3, -1)], [1.0, 0.0, false, &"", Vector2.ZERO]],
		"slam": [[0.5, dir, false, &"", Vector2.ZERO], [2.5, 0.0, false, &"slam", Vector2(dir, 0)]],
		"firefly": [[0.3, dir, false, &"", Vector2.ZERO], [2.0, dir, false, &"firefly", Vector2(dir, 0)]],
		"airfirefly": [[0.3, dir, true, &"", Vector2.ZERO], [0.3, dir, true, &"jump", up], [2.0, dir, false, &"firefly", Vector2(dir, -0.4)]],
		"dropthrough": [[0.6, 0.0, false, &"", Vector2.ZERO], [1.0, 0.0, false, &"jump", Vector2(0, -1)], [1.0, dir, false, &"jump", Vector2(0, -1)]],
		"drop_then_jump": [[0.6, 0.0, false, &"", Vector2.ZERO], [0.2, 0.0, false, &"jump", Vector2(0, -1)], [0.4, dir, false, &"jump", Vector2(0, 1)], [1.5, dir, false, &"", Vector2.ZERO]],
	}


func _cat_move() -> void:
	var starts := []
	var x := WALL_L + 0.4
	while x <= WALL_R - 0.4:
		starts.append(Vector2(x, _top(x) + 0.03))
		x += 0.2
	for sx in [-3.5, -3.0, 2.0, 2.6]:
		starts.append(Vector2(sx, 0.03))
	for sx in [-6.0, -5.2, -4.4, 3.4, 4.2, 5.0]:
		starts.append(Vector2(sx, _solid_top(sx) + 0.03))
	for name: String in _moves(1.0).keys():
		for dir in [-1.0, 1.0]:
			var batch := []
			var fighters := []
			for p: Vector2 in starts:
				var f := _fighter(p.x, p.y)
				f.chi = 5
				f.facing = int(dir)
				fighters.append(f)
				batch.append(_subject("move_" + name, "%s dir%d" % [name, dir], f, Vector3(p.x, p.y, 0), Vector3.ZERO, 0))
			await _ticks(0.5)
			for step: Array in _moves(dir)[name]:
				for f: ActiveRagdollFighter in fighters:
					f.set_move(step[1], step[2])
					if step[3] != &"":
						f.press(step[3], step[4])
				await _ticks(step[0])
			await _flush(batch, 0.5)


# ---------- 4. wedge under roofs ----------

func _cat_wedge() -> void:
	var xs := []
	for i in range(0, 24):
		xs.append(WALL_L + 0.2 + i * 0.09)
	for i in range(0, 24):
		xs.append(WALL_R - 0.2 - i * 0.09)
	var entries := ["placed_down", "placed_up", "launched_in", "dropthrough", "slam_roof"]
	var escapes := ["walk_out", "jump_up", "jump_out", "walk_wall_then_out"]
	for entry: String in entries:
		for escape: String in escapes:
			var batch := []
			var list := []
			var i := 0
			for x: float in xs:
				i += 1
				var left := x < 0
				var out := 1.0 if left else -1.0
				var top := _solid_top(x)
				var y := top + 0.02
				if entry in ["dropthrough", "slam_roof"]:
					y = _top(x) + (0.03 if entry == "dropthrough" else 0.3)
				var f: ActiveRagdollFighter
				var vel := Vector3.ZERO
				if entry == "launched_in":
					vel = Vector3(-out * 13.0, 3.0, 0)
					f = _fighter(x + out * 0.7, y + 0.05)
					f.receive_hit(f, 1, vel, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
				else:
					f = _fighter(x, y)
				if entry == "placed_down":
					_down(f)
				if entry == "slam_roof":
					_down(f)
					vel = Vector3(0, -25, 0)
					_set_velocity(f, vel, 9.0 * out)
				list.append([f, out])
				batch.append(_subject("wedge_" + entry, "%s %s" % [entry, escape], f, Vector3(x, y, 0), vel, 300000 + i))
			await _ticks(0.6)
			if entry == "dropthrough":
				for e in list:
					e[0].press(&"jump", Vector2(0, -1))
			await _ticks(3.0)
			for round_i in 6:
				for e in list:
					var f: ActiveRagdollFighter = e[0]
					var out: float = e[1]
					var dir := out
					if escape == "walk_wall_then_out" and round_i < 2:
						dir = -out
					var axis := 0.0 if escape == "jump_up" else dir
					f.set_move(axis, escape == "walk_wall_then_out")
					if escape in ["jump_up", "jump_out"]:
						f.press(&"jump", Vector2(axis * 0.3, 1).normalized())
				await _ticks(0.35)
				if escape == "jump_up":
					for e in list:
						e[0].press(&"jump", Vector2(0, 1))
				await _ticks(0.65)
			await _ticks(1.0)
			for k in batch.size():
				var s: Subject = batch[k]
				var f: ActiveRagdollFighter = list[k][0]
				var p := f.pelvis.global_position / H
				var free := false
				if escape == "jump_up":
					# Free if it gets above the roof at any time.
					free = s.peak > _top(clampf(p.x, WALL_L, WALL_R)) + 0.3
				else:
					free = p.x > FACE_L if s.start.x < 0 else p.x < FACE_R
					free = free or p.y > _top(p.x) + 0.2
				var extra := []
				if not free and f.health > 0:
					extra.append("STUCK_WEDGE peak=%.2f down=%s grounded=%s" % [s.peak, f.knocked_down, f.grounded])
				_finish(s, extra)
			await _clear()


# ---------- 5. real attacks between two real fighters ----------

func _cat_combat() -> void:
	var rng := RandomNumberGenerator.new()
	# name, x of victim, y, direction the attack pushes
	var sites := []
	for gap in [0.2, 0.3, 0.55]:
		sites.append(["faceL", FACE_L + gap, 0.02, -1])
		sites.append(["faceR", FACE_R - gap, 0.02, 1])
		sites.append(["wallL", WALL_L + gap, TOP_L + 0.02, -1])
		sites.append(["wallR", WALL_R - gap, TOP_R + 0.02, 1])
		sites.append(["roofwallL", WALL_L + gap, _top(WALL_L + gap) + 0.05, -1])
		sites.append(["roofwallR", WALL_R - gap, _top(WALL_R - gap) + 0.05, 1])
	for x in [-5.0, -3.875, -3.45, 2.46, 2.891, 4.2]:
		sites.append(["edge", x, _top(x) + 0.03, 1 if x > 0 else -1])
	var attacks := ["punch", "kick", "heavy_punch", "heavy_kick", "up_kick", "combo", "slam", "slam3", "firefly",
		"throw", "throw_up", "throw_down", "carry_walk", "carry_swing", "dive"]
	var i := 0
	for attack: String in attacks:
		for site: Array in sites:
			i += 1
			var seed_v := 400000 + i
			rng.seed = seed_v
			var dir: int = site[3]
			var ax: float = site[1] - dir * (0.42 + rng.randf_range(-0.04, 0.04))
			var ay := _top(ax) + 0.03 if site[0] != "faceL" and site[0] != "faceR" else 0.02
			if site[0] in ["wallL", "wallR"]:
				ay = _solid_top(ax) + 0.02
			var v := _fighter(site[1], site[2], false)
			var a := _fighter(ax, ay, false)
			a.facing = dir
			v.facing = -dir
			a.chi = 5
			var sv := _subject("combat_" + attack, "%s %s victim" % [attack, site[0]], v, Vector3(site[1], site[2], 0), Vector3.ZERO, seed_v)
			var sa := _subject("combat_" + attack, "%s %s attacker" % [attack, site[0]], a, Vector3(ax, ay, 0), Vector3.ZERO, seed_v)
			await _ticks(0.45)
			var aim := Vector2(dir, 0)
			match attack:
				"punch", "kick":
					a.press(StringName(attack), aim)
				"heavy_punch", "heavy_kick":
					a.press(StringName(attack), aim)
				"up_kick":
					a.press(&"heavy_kick", Vector2(dir, 0.4))
				"combo":
					for n in 4:
						a.press(&"punch", aim)
						await _ticks(0.28)
				"slam":
					a.press(&"slam", aim)
				"slam3":
					a.press(&"slam", aim, true)
					a._charges = 3
					await _ticks(0.3)
					a._charges = 3
				"firefly":
					a.press(&"firefly", aim)
				"dive":
					a.set_move(dir * 0.6, true)
					a.press(&"jump", Vector2(dir * 0.3, 1))
					await _ticks(0.4)
					a.press(&"punch", Vector2(dir * 0.5, -1))
				_:
					a.press(&"grab", Vector2.ZERO)
					await _ticks(0.7)
					if a.carrying:
						match attack:
							"throw":
								a.press(&"punch", aim)
							"throw_up":
								a.press(&"punch", Vector2(dir * 0.2, 1))
							"throw_down":
								a.press(&"punch", Vector2(dir, -1))
							"carry_walk":
								a.set_move(dir, false)
								await _ticks(1.5)
								a.press(&"punch", aim)
							"carry_swing":
								a.set_move(dir, false)
								await _ticks(0.8)
								a.press(&"kick", aim)
								await _ticks(0.8)
								a.press(&"punch", Vector2(dir, -0.6))
					else:
						sv.label += " (grab missed)"
			await _ticks(3.5)
			_finish(sv)
			_finish(sa)
			await _clear()


# ---------- 6. loose props ----------

func _make_prop(kind: String, x: float, y: float, unbreakable: bool) -> Node3D:
	var path := "res://scenes/modes/dodgeball.tscn" if kind == "ball" else "res://scenes/props/%s.tscn" % kind
	var p: Node3D = load(path).instantiate()
	if p is WeaponProp and unbreakable:
		p.break_impulse = 0.0
	p.position = Vector3(x * H, y * H, 0)
	arena.add_child(p)
	# Static geometry only: batched props must not collide with each other.
	var parts := [p]
	if p.has_node("Chain"):
		parts.append_array([p.get_node("Chain"), p.get_node("FreeHandle")])
	for b: RigidBody3D in parts:
		b.collision_mask &= 3
		b.collision_layer = 0
	return p


func _prop_subject(cat: String, label: String, p: Node3D, start: Vector3, vel: Vector3, seed_v: int) -> Subject:
	var s := Subject.new()
	s.cat = cat
	s.label = label
	s.prop = p
	s.start = start
	s.vel = vel
	s.seed_v = seed_v
	watch.subjects.append(s)
	return s


func _half(kind: String) -> float:
	return {"staff": 0.82, "fish": 0.28, "ball": 0.2}.get(kind, 0.16)


func _cat_prop() -> void:
	var rng := RandomNumberGenerator.new()
	for kind: String in PROPS:
		var i := 0
		var batch := []
		var half := _half(kind)
		# drops: [name, speed, spin, angle span]
		for vr in [["rest", 0.0, 0.0, 0.0], ["spin", 4.0, 14.0, PI], ["fast", 30.0, 30.0, PI]]:
			for x: float in _xs(0.05, 0.01):
				i += 1
				var seed_v := 500000 + i
				rng.seed = seed_v
				var px := clampf(x, WALL_L + half + 0.02, WALL_R - half - 0.02)
				var base := 0.0
				for k in range(-4, 5):
					base = maxf(base, _top(px + k * half / 4.0))
				var y := base + (half if vr[3] > 0 else 0.3 / H) + 0.05
				var p := _make_prop(kind, px, y, vr[0] == "rest")
				p.rotation.z = rng.randf_range(-vr[3], vr[3])
				var vel := Vector3(rng.randf_range(-2, 2) if vr[1] > 0 else 0.0, -vr[1], 0)
				(p as RigidBody3D).linear_velocity = vel
				(p as RigidBody3D).angular_velocity = Vector3.BACK * rng.randf_range(-vr[2], vr[2])
				batch.append(_prop_subject("prop_drop_" + kind, vr[0], p, Vector3(px, y, 0), vel, seed_v))
				if batch.size() >= 100:
					await _flush(batch, 3.0)
					batch = []
		if batch:
			await _flush(batch, 3.0)
			batch = []
		for breakable in [false, true]:
			if breakable and kind not in ["clay_pot", "gold_pot"]:
				continue
			for speed: float in [8.0, 16.75, 31.4, 47.0]:
				for site: Array in _knock_sites():
					for ang: int in site[3]:
						i += 1
						var seed_v := 600000 + i
						rng.seed = seed_v
						var px := clampf(site[1], WALL_L + half + 0.02, WALL_R - half - 0.02)
						var y: float = maxf(site[2], _solid_top(px)) + half / H + 0.05
						if site[0] == "under_up":
							y = _solid_top(px) + half / H + 0.03
						for k in [-1.0, -0.5, 0.5, 1.0]:
							if _solid_top(px + k * half / H) + half / H > y:
								y = _solid_top(px + k * half / H) + half / H + 0.02
						var p := _make_prop(kind, px, y, not breakable)
						p.rotation.z = deg_to_rad(ang) if kind in ["staff", "fish"] else 0.0
						var v := Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0) * speed
						var body := p as RigidBody3D
						body.linear_velocity = v
						body.angular_velocity = Vector3.BACK * rng.randf_range(-20, 20)
						var band := "game" if speed <= 16.75 or (kind == "shuriken" and speed <= 31.4) else "margin"
						var cat := "prop_%s_%s%s" % [band, kind, "_break" if breakable else ""]
						batch.append(_prop_subject(cat, "%s a%d %dms" % [site[0], ang, roundi(speed)], p, Vector3(px, y, 0), v, seed_v))
						if batch.size() >= 100:
							await _flush_props(batch, 4.0 if site[0] != "overwall" else 6.0, breakable)
							batch = []
			if batch:
				await _flush_props(batch, 6.0, breakable)
				batch = []


func _flush_props(batch: Array, seconds: float, breakable: bool) -> void:
	var spawned := []
	if breakable:
		var hook := func(n: Node) -> void:
			if n is WeaponProp and arena.is_ancestor_of(n):
				spawned.append(n)
		node_added.connect(hook)
		# Contents (noodles/shuriken) appear where the pot broke.
		for i in roundi(seconds * 60.0):
			await physics_frame
			if hz == 120:
				await physics_frame
			while spawned:
				var n: WeaponProp = spawned.pop_back()
				if is_instance_valid(n):
					n.collision_mask &= 3
					n.collision_layer = 0
					var at := n.global_position / H
					var s := _prop_subject("prop_contents_" + n.kind, "contents", n, at, Vector3.ZERO, 0)
					batch.append(s)
		node_added.disconnect(hook)
		for s: Subject in batch:
			_finish(s)
		await _clear()
	else:
		await _flush(batch, seconds)


# ---------- 7. props held by real fighters ----------

func _cat_held() -> void:
	var sites := []
	for gap in [0.22, 0.4, 0.7]:
		sites.append(["faceL", FACE_L + gap, 0.02, -1])
		sites.append(["faceR", FACE_R - gap, 0.02, 1])
		sites.append(["wallL", WALL_L + gap, TOP_L + 0.02, -1])
		sites.append(["wallR", WALL_R - gap, TOP_R + 0.02, 1])
		sites.append(["roofwallL", WALL_L + gap, _top(WALL_L + gap) + 0.05, -1])
		sites.append(["roofwallR", WALL_R - gap, _top(WALL_R - gap) + 0.05, 1])
	for x in [-5.0, -3.875, -3.406, -1.0, 2.422, 2.891, 4.2]:
		sites.append(["edge", x, _top(x) + 0.03, 1 if x > 0 else -1])
	var actions := ["drop", "walk_drop", "throw_in", "throw_down", "throw_up", "knockdown", "swing_throw", "jump_throw"]
	var i := 0
	for kind: String in ["clay_pot", "gold_pot", "staff", "noodles", "shuriken", "fish"]:
		for action: String in actions:
			# one z lane per batch is enough: solo fighters ignore each other
			for site: Array in sites:
				i += 1
				var dir: int = site[3]
				var f := _fighter(site[1], site[2])
				f.facing = dir
				await _ticks(0.3)
				var p: Node3D = load("res://scenes/props/%s.tscn" % kind).instantiate()
				p.position = f.hand_position()
				arena.add_child(p)
				if not p.pickup(f):
					await _clear()
					continue
				var sp := _prop_subject("held_" + kind, "%s %s prop" % [action, site[0]], p, Vector3(site[1], site[2], 0), Vector3.ZERO, 700000 + i)
				var sf := _subject("held_" + kind + "_holder", "%s %s holder" % [action, site[0]], f, Vector3(site[1], site[2], 0), Vector3.ZERO, 700000 + i)
				await _ticks(0.5)
				match action:
					"drop":
						p.drop()
					"walk_drop":
						f.set_move(dir, true)
						await _ticks(1.0)
						p.drop()
					"throw_in":
						f.press(&"throw" if kind == "noodles" else &"punch", Vector2(dir, 0))
					"throw_down":
						f.press(&"punch", Vector2(dir * 0.2, -1))
					"throw_up":
						f.press(&"punch", Vector2(dir * 0.1, 1))
					"knockdown":
						f.receive_hit(f, 1, Vector3(dir * 9.0, 5.0, 0), false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
					"swing_throw":
						f.swing_prop(Vector2(dir, -1), true)
						await _ticks(0.45)
						p.drop()
					"jump_throw":
						f.set_move(dir, true)
						f.press(&"jump", Vector2(0, 1))
						await _ticks(0.3)
						f.press(&"punch", Vector2(dir, -0.5))
				await _ticks(3.0)
				_finish(sp)
				_finish(sf)
				await _clear()


func _run() -> void:
	var cats := _arg("cats", "drop,knock,move,wedge,combat,prop,held").split(",")
	log_file = FileAccess.open(_arg("log", "/tmp/park_probe.log"), FileAccess.WRITE)
	decks = [["LeftRoof", -6.375, 3.2586, -3.40625, 1.8906], ["RightRoof", 2.4219, 1.8438, 5.3906, 2.9233],
		["LeftBench", -3.875, 0.34375, -3.4063, 0.34375], ["RightBench", 2.4219, 0.34375, 2.8906, 0.34375]]
	for rate in _arg("hz", "60,120").split(","):
		hz = int(rate)
		Engine.physics_ticks_per_second = hz
		Engine.max_physics_steps_per_frame = 8
		seed(12345)
		await _setup()
		await _ticks(0.2)
		# Re-derive the geometry from the live physics space.
		for x in [-6.6, -6.0, -4.5, -3.6, -1.0, 2.6, 4.0, 5.6]:
			var out := []
			for mask in [1, 2]:
				var q := PhysicsRayQueryParameters3D.create(Vector3(x * H, 20 * H, 0), Vector3(x * H, -3 * H, 0), mask)
				var hit := root.world_3d.direct_space_state.intersect_ray(q)
				out.append("none" if hit.is_empty() else "%.4f %s" % [hit.position.y / H, hit.collider.name])
			print("[GEO] x=%.2f world=%s deck=%s" % [x, out[0], out[1]])
		for cat in cats:
			var t0 := Time.get_ticks_msec()
			await call("_cat_" + cat)
			print("[PARK] hz=%d cat=%s done in %.0fs" % [hz, cat, (Time.get_ticks_msec() - t0) / 1000.0])
		print("[PARK] tick confirm: Engine=%d dt=%.5f scale=%.2f gravity=%.1f" % [Engine.physics_ticks_per_second, watch.dt_seen, stage.scale.x, float(ProjectSettings.get_setting("physics/3d/default_gravity"))])
		arena.free()
		await physics_frame
		for k: String in stats:
			print("[STAT] hz=%d %s run=%d failed=%d" % [hz, k, stats[k][0], stats[k][1]])
		stats.clear()
	var keys := signatures.keys()
	keys.sort()
	for k: String in keys:
		print("[SIG] %s n=%d :: %s" % [k, signatures[k][0], signatures[k][2]])
	print("[PARK] max fighter COM speed=%.2f (%s) max part=%.2f" % [max_com, max_com_src, max_part])
	log_file.close()
	quit()
