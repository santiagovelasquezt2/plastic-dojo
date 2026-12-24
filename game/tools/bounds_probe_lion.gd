extends SceneTree
## Measurement-only bounds probe for Lion Temple with the real ragdoll fighter.
## Args after `--`: --group=NAME[,NAME] --scale=1.7 --only=SUBSTRING --trace
## One CASE line per run. Every case builds a fresh stage and is seeded by its id.

const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := preload("res://scenes/stages/lion_temple.tscn")
const U := 46.25
const WALL := 283.0 / U       # inner face, stage local
const SIDE_Y := 84.0 / U
const BRIDGE_Y := 155.0 / U
const DECKS := [ # x0, x1, top y (stage local)
	[-227.0 / U, -99.0 / U, SIDE_Y], [99.0 / U, 227.0 / U, SIDE_Y], [-88.0 / U, 88.0 / U, BRIDGE_Y]]
const PEN := 0.06             # metres of overlap counted as penetration

var hz := 60
var s := 1.7
var only := ""
var trace := false
var groups: PackedStringArray = []
var total := 0
var tally := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--group="):
			groups = a.trim_prefix("--group=").split(",")
		elif a.begins_with("--scale="):
			s = a.trim_prefix("--scale=").to_float()
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a == "--trace":
			trace = true
	await physics_frame
	print("[BLN] hz=%d ticks=%d scale=%.2f gravity=%.1f engine=%s" % [hz, Engine.physics_ticks_per_second, s,
		float(ProjectSettings.get_setting("physics/3d/default_gravity")), ProjectSettings.get_setting("physics/3d/physics_engine")])
	await _survey()
	for g in groups:
		tally = {"n": 0, "wallpen": 0, "floorpen": 0, "archpen": 0, "pel_wall": 0, "pel_floor": 0, "pel_arch": 0,
			"thru": 0, "escape": 0, "ko": 0, "rescue": 0, "deckdrop": 0, "over": 0, "bobpen": 0, "tear": 0}
		await call("_g_" + g)
		print("[SUMMARY] group=%s hz=%d scale=%.2f %s" % [g, hz, s, JSON.stringify(tally)])
	print("[BLN] DONE cases=%d" % total)
	quit(0)


func _stage(bob: bool, phase := 0.0) -> Node3D:
	var stage: Node3D = STAGE.instantiate()
	stage.scale = Vector3.ONE * s
	root.add_child(stage)
	stage._elapsed = phase
	if not bob:
		stage.swing_enabled = false
		stage.get_node("Bob").collision_layer = 0
		stage.get_node("Pendulum").monitoring = false
	return stage


func _survey() -> void:
	var stage := _stage(false)
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	for probe in [["wallL", Vector3(0, 1.0, 0), Vector3(-40, 1.0, 0), 1], ["wallR", Vector3(0, 1.0, 0), Vector3(40, 1.0, 0), 1],
			["floor", Vector3(0, 1.0, 0), Vector3(0, -5, 0), 1], ["arch_under", Vector3(1.45 * s, 3.0 * s, 0), Vector3(1.45 * s, 4.0 * s, 0), 256],
			["ceiling", Vector3(0, 8 * s, 0), Vector3(0, 200, 0), 1 | 256]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe[1], probe[2], probe[3]))
		print("[SURVEY] %s %s" % [probe[0], str(hit.position) if not hit.is_empty() else "none"])
	print("[SURVEY] wall_top_world=%.2f wall_outer=%.3f kill_x=%.2f kill_y=%.2f" %
		[19.0 * s, (6.368919 + 0.25) * s, stage.kill_x, stage.kill_y])
	stage.free()
	await physics_frame


func _make(at: Vector3, facing: int) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.facing = facing
	f.position = at
	root.add_child(f)
	return f


func _set_all(f: ActiveRagdollFighter, v: Vector3) -> void:
	for p: RigidBody3D in f.bodies.values():
		p.linear_velocity = v


# Signed distance in the XY plane to an axis box; negative inside.
func _sd(p: Vector2, lo: Vector2, hi: Vector2) -> float:
	var c := (lo + hi) * 0.5
	var d := (p - c).abs() - (hi - lo) * 0.5
	return Vector2(maxf(d.x, 0), maxf(d.y, 0)).length() + minf(maxf(d.x, d.y), 0)


## cfg keys: at(Vector3 world feet), v(Vector3), mode, t(seconds), bob, phase, settle,
## air(bool), spin, face, drive(Callable per tick), n(fighters), gap
func _case(id: String, cfg: Dictionary) -> void:
	if only != "" and not id.contains(only):
		return
	var seed_value := id.hash()
	seed(seed_value)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mode: String = cfg.get("mode", "raw")
	var at: Vector3 = cfg.at
	at.x += rng.randf_range(-0.03, 0.03)
	var v: Vector3 = cfg.get("v", Vector3.ZERO)
	v = v.rotated(Vector3.BACK, deg_to_rad(rng.randf_range(-1.5, 1.5)))
	var stage := _stage(cfg.get("bob", false), cfg.get("phase", 0.0))
	await physics_frame
	var face: int = cfg.get("face", 1 if v.x >= 0 else -1)
	var f := _make(at, face)
	var settle: float = cfg.get("settle", 0.45)
	if cfg.get("air", false):
		settle = 0.0
	if mode == "lying":
		f.knocked_down = true
		f._down_time = 30.0
	for _i in roundi(settle * hz):
		await physics_frame
	var pre := f.pelvis.global_position
	var pre_ground := f.grounded
	var dummy: ActiveRagdollFighter
	match mode:
		"raw", "lying":
			f.knocked_down = true
			f._down_time = 30.0 if mode == "lying" else 1.5
			f.grounded = false
			_set_all(f, v)
		"ko":
			f.receive_hit(f, 100, v, false)
		"hit":
			f.receive_hit(f, 12, v, false)
		"launch":
			f.receive_hit(f, 12, v, false, false, ActiveRagdollFighter.HitTier.LAUNCH)
		"throw":
			dummy = _make(Vector3(pre.x - face * 60.0, pre.y, 0), face)
			dummy.remove_from_group(ActiveRagdollFighter.GROUP)
			dummy.process_mode = Node.PROCESS_MODE_DISABLED
			dummy._ground_y = 0.0
			f._take_throw(dummy, v)
	if cfg.has("spin"):
		var com := f.pelvis.global_position
		for p: RigidBody3D in f.bodies.values():
			var w := Vector3.BACK * float(cfg.spin)
			p.angular_velocity = w
			p.linear_velocity = v + w.cross(p.global_position - com)

	var W := WALL * s
	var floor_bot := -0.4 * s
	var boxes := { # name: [lo, hi]
		"wall": [[Vector2(-(W + 0.5 * s), -s), Vector2(-W, 19 * s)], [Vector2(W, -s), Vector2(W + 0.5 * s, 19 * s)]],
		"floor": [[Vector2(-W, floor_bot), Vector2(W, 0)]],
		"arch": [[Vector2(-1.85 * s, (BRIDGE_Y - 0.45) * s), Vector2(-1.05 * s, BRIDGE_Y * s)],
			[Vector2(1.05 * s, (BRIDGE_Y - 0.45) * s), Vector2(1.85 * s, BRIDGE_Y * s)]]}
	var worst := {"wall": 0.0, "floor": 0.0, "arch": 0.0, "bob": 0.0}
	var worst_at := {"wall": "-", "floor": "-", "arch": "-", "bob": "-"}
	var streak := {"wall": 0, "floor": 0, "arch": 0, "bob": 0}
	var longest := streak.duplicate()
	var min_y := INF
	var max_x := 0.0
	var max_y := -INF
	var pel_in := {}
	var thru := []
	var escape := ""
	var ko := ""
	var rescue := 0
	var deckdrop := []
	var max_sep := 0.0
	var prev := f.pelvis.global_position
	var bob: Node3D = stage.get_node("Bob")
	var shape: Node3D = bob.get_child(0)
	var ticks := roundi(float(cfg.get("t", 1.8)) * hz)
	for t in ticks:
		if cfg.has("drive"):
			cfg.drive.call(f, t)
		await physics_frame
		var now := f.pelvis.global_position
		if not now.is_finite():
			escape = "NaN@%d" % t
			break
		if now.distance_to(prev) > maxf(1.5, 90.0 / hz) and f.health > 0:
			rescue += 1
		var hit_tick := {}
		for p: RigidBody3D in f.bodies.values():
			var col := p.get_child(0) as CollisionShape3D
			var cap := col.shape as CapsuleShape3D
			var half := cap.height * 0.5 - cap.radius
			var c := p.global_position
			var axis := p.global_basis.y.normalized()
			min_y = minf(min_y, c.y)
			max_y = maxf(max_y, c.y)
			max_x = maxf(max_x, absf(c.x))
			max_sep = maxf(max_sep, c.distance_to(now))
			for k in boxes:
				var depth := -INF
				for box in boxes[k]:
					for i in 7:
						var q := c + axis * lerpf(-half, half, i / 6.0)
						depth = maxf(depth, cap.radius - _sd(Vector2(q.x, q.y), box[0], box[1]))
				if depth > PEN:
					hit_tick[k] = true
				if depth > worst[k]:
					worst[k] = depth
					worst_at[k] = "%s@%d(%.2f,%.2f)" % [p.name, t, c.x, c.y]
			if cfg.get("bob", false):
				var bc := shape.global_position
				var seg := Geometry3D.get_closest_point_to_segment(bc, c - axis * half, c + axis * half)
				var depth := cap.radius + 0.36 * s - Vector2(seg.x - bc.x, seg.y - bc.y).length()
				if depth > PEN:
					hit_tick["bob"] = true
				if depth > worst.bob:
					worst.bob = depth
					worst_at.bob = "%s@%d(%.2f,%.2f)" % [p.name, t, c.x, c.y]
			if (absf(c.x) > W + 0.5 * s or (c.y < floor_bot and absf(c.x) <= W)) and not thru.has(str(p.name)):
				thru.append(str(p.name))
		for k in streak:
			streak[k] = streak[k] + 1 if hit_tick.has(k) else 0
			longest[k] = maxi(longest[k], streak[k])
		# Pelvis centre inside or beyond a solid.
		if absf(now.x) > W and now.y < 19 * s:
			pel_in["wall"] = pel_in.get("wall", 0) + 1
		if now.y < 0.0 and absf(now.x) <= W:
			pel_in["floor"] = pel_in.get("floor", 0) + 1
		for box in boxes.arch:
			if _sd(Vector2(now.x, now.y), box[0], box[1]) < 0:
				pel_in["arch"] = pel_in.get("arch", 0) + 1
		if escape == "" and (absf(now.x) > W + 0.5 * s or now.y < floor_bot):
			escape = "t=%d pel=(%.2f,%.2f) v=(%.1f,%.1f)" % [t, now.x, now.y, f.pelvis.linear_velocity.x, f.pelvis.linear_velocity.y]
		for d in DECKS:
			var top: float = d[2] * s
			if prev.y >= top and now.y < top - 0.1 and now.x > d[0] * s and now.x < d[1] * s and prev.x > d[0] * s and prev.x < d[1] * s:
				deckdrop.append("t=%d x=%.2f top=%.2f vy=%.1f drop_t=%.2f down=%s" %
					[t, now.x, top, (now.y - prev.y) * hz, f._drop_time, f.knocked_down])
		if f.health == 0 and ko == "" and mode != "ko":
			ko = "t=%d pel=(%.2f,%.2f)" % [t, now.x, now.y]
		if trace and (t % (hz / 20) == 0):
			print("[TRACE] t=%d pel=(%.3f,%.3f) v=(%.1f,%.1f) miny=%.3f kd=%s gr=%s hp=%d drop=%.2f" % [t, now.x, now.y,
				f.pelvis.linear_velocity.x, f.pelvis.linear_velocity.y, min_y, f.knocked_down, f.grounded, f.health, f._drop_time])
		prev = now
	var end := f.pelvis.global_position
	var over := max_y > 19 * s
	total += 1
	tally.n += 1
	for k in ["wall", "floor", "arch"]:
		if worst[k] > PEN:
			tally[k + "pen"] += 1
		if pel_in.has(k):
			tally["pel_" + k] += 1
	if worst.bob > PEN: tally.bobpen += 1
	if not thru.is_empty(): tally.thru += 1
	if escape != "": tally.escape += 1
	if ko != "": tally.ko += 1
	if rescue > 0: tally.rescue += 1
	if not deckdrop.is_empty(): tally.deckdrop += 1
	if over: tally.over += 1
	if max_sep > 2.5: tally.tear += 1
	print("[CASE] id=%s seed=%d at=(%.3f,%.3f) v=(%.2f,%.2f) mode=%s pre=(%.2f,%.2f,g=%d) end=(%.2f,%.2f) miny=%.3f maxx=%.3f maxy=%.2f sep=%.2f hp=%d pen_wall=%.3f/%d[%s] pen_floor=%.3f/%d[%s] pen_arch=%.3f/%d[%s] pen_bob=%.3f/%d[%s] pelin=%s thru=%s escape=[%s] ko=[%s] rescue=%d deckdrop=%s" %
		[id, seed_value, at.x, at.y, v.x, v.y, mode, pre.x, pre.y, int(pre_ground), end.x, end.y, min_y, max_x, max_y, max_sep, f.health,
		worst.wall, longest.wall, worst_at.wall, worst.floor, longest.floor, worst_at.floor, worst.arch, longest.arch, worst_at.arch,
		worst.bob, longest.bob, worst_at.bob, JSON.stringify(pel_in), "+".join(thru), escape, ko, rescue, str(deckdrop.slice(0, 2))])
	f.free()
	if dummy:
		dummy.free()
	stage.free()
	await physics_frame


# ---- groups ----

func _starts() -> Dictionary:
	var W := WALL * s
	return {
		"floorMid": Vector3(0, 0.02, 0), "floorArch": Vector3(1.45 * s, 0.02, 0),
		"shelfL": Vector3(-3.5 * s, SIDE_Y * s + 0.02, 0), "shelfR": Vector3(3.5 * s, SIDE_Y * s + 0.02, 0),
		"bridge": Vector3(0, BRIDGE_Y * s + 0.02, 0), "bridgeEnd": Vector3(1.45 * s, BRIDGE_Y * s + 0.02, 0),
		"wallL": Vector3(-W + 0.45, 0.02, 0), "wallR": Vector3(W - 0.45, 0.02, 0)}


func _launches(mode: String) -> void:
	var starts := _starts()
	for name in starts:
		for speed: float in [10, 20, 30, 45]:
			for deg in range(0, 360, 45):
				var v := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * speed
				await _case("%s_%s_%d_%d" % [mode, name, speed, deg], {"at": starts[name], "v": v, "mode": mode})


func _g_raw() -> void: await _launches("raw")
func _g_hit() -> void: await _launches("hit")
func _g_ko() -> void: await _launches("ko")
func _g_launch() -> void: await _launches("launch")
func _g_throw() -> void: await _launches("throw")


func _g_slam() -> void:
	var W := WALL * s
	var spots := {"floorMid": [0.0, 0.0], "cornerL": [-W + 0.3, 0.0], "cornerR": [W - 0.3, 0.0],
		"shelfMid": [-3.52 * s, SIDE_Y * s], "shelfInner": [-2.19 * s, SIDE_Y * s], "shelfOuter": [4.86 * s, SIDE_Y * s],
		"shelfLip": [4.93 * s, SIDE_Y * s], "bridgeMid": [0.0, BRIDGE_Y * s], "bridgeEdge": [1.87 * s, BRIDGE_Y * s],
		"archTop": [-1.45 * s, BRIDGE_Y * s]}
	for name in spots:
		for speed: float in [10, 20, 30, 45]:
			for deg in [-90, -60, -120]:
				for mode in ["raw", "ko"]:
					var at := Vector3(spots[name][0], spots[name][1] + 1.2, 0)
					var v := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * speed
					await _case("slam%s_%s_%d_%d" % [mode, name, speed, -deg], {"at": at, "v": v, "mode": mode, "air": true})
			for spin in [-26.0, 26.0]:
				await _case("spin_%s_%d_%d" % [name, speed, int(spin)], {"at": Vector3(spots[name][0], spots[name][1] + 1.2, 0),
					"v": Vector3(0, -speed, 0), "mode": "raw", "air": true, "spin": spin})


func _g_corner() -> void:
	var W := WALL * s
	for side: int in [-1, 1]:
		for off in [0.2, 0.45, 0.8]:
			for speed: float in [10, 20, 30, 45]:
				for deg in [0, -15, -30, -45, -60, -75, 15, 30]:
					for mode in ["ko", "hit"]:
						var v := Vector3(side * cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * speed
						await _case("corner%s_%d_%d_%d_%d" % [mode, side, int(off * 100), speed, deg],
							{"at": Vector3(side * (W - off), 0.02 if deg >= 0 else 0.8, 0), "v": v, "mode": mode,
							"air": deg < 0, "face": side})


func _g_over() -> void:
	var W := WALL * s
	for side: int in [-1, 1]:
		for vy in [30, 40, 45, 55]:
			for vx in [0, 3, 8, 15]:
				for mode in ["raw", "ko"]:
					for y in [0.02, BRIDGE_Y * s]:
						await _case("over%s_%d_%d_%d_%d" % [mode, side, vy, vx, int(y)],
							{"at": Vector3(side * (W - 0.6 - (vx * 0.4)), y + 0.2, 0), "v": Vector3(side * vx, vy, 0),
							"mode": mode, "t": 6.0, "air": true, "face": side})


# Voluntary movement: walk, sprint, jump, air moves into walls, floor seams and ledges.
func _g_moves() -> void:
	var W := WALL * s
	for side: int in [-1, 1]:
		for off in [0.5, 2.0, 4.0]:
			for running in [false, true]:
				for jump_at in [-1.0, 0.0, 0.25, 0.5]:
					for extra in ["none", "jump2", "kick", "punch", "dive"]:
						if extra != "none" and jump_at < 0:
							continue
						var drive := func(f: ActiveRagdollFighter, t: int) -> void:
							f.set_move(float(side), running)
							if jump_at >= 0 and t == roundi(jump_at * hz):
								f.press(&"jump", Vector2(side, 0))
							if extra != "none" and t == roundi((jump_at + 0.3) * hz):
								if extra == "jump2": f.press(&"jump", Vector2(side, 0))
								elif extra == "dive": f.press(&"kick", Vector2(side, 1))
								else: f.press(StringName(extra), Vector2(side, 0))
						await _case("move_%d_%d_%d_%d_%s" % [side, int(off * 10), int(running), int(jump_at * 100), extra],
							{"at": Vector3(side * (W - off), 0.02, 0), "mode": "none", "drive": drive, "t": 2.2, "face": side})
	# Walk/sprint off every deck lip and drop through every deck.
	var starts := _starts()
	for name in ["shelfL", "shelfR", "bridge", "bridgeEnd"]:
		for side: int in [-1, 1]:
			for running in [false, true]:
				for kind in ["walk", "jump", "drop"]:
					var drive := func(f: ActiveRagdollFighter, t: int) -> void:
						if kind == "drop":
							if t == 2: f.press(&"jump", Vector2(0, -1))
							return
						f.set_move(float(side), running)
						if kind == "jump" and t == roundi(0.15 * hz):
							f.press(&"jump", Vector2(side, 0))
					await _case("deck_%s_%d_%d_%s" % [name, side, int(running), kind],
						{"at": starts[name], "mode": "none", "drive": drive, "t": 2.2, "face": side})
	# Jump straight up under each deck and the arch returns.
	for x: float in [0.0, 1.05, 1.45, 1.85, 2.14, 3.5, 4.91]:
		for side: int in [-1, 1]:
			var drive := func(f: ActiveRagdollFighter, t: int) -> void:
				if t == 1 or t == roundi(0.3 * hz): f.press(&"jump", Vector2(0, 1))
			await _case("under_%d_%d" % [side, int(x * 100)], {"at": Vector3(side * x * s, 0.02, 0), "mode": "none", "drive": drive})


func _g_bob() -> void:
	var rest_x := -12.0 / U * s
	var stage_period := 2.836 * sqrt((123.0 / U) * 1.7 / (123.0 / U * s))
	# Fighters parked (standing, lying, KO) along the swing, over one full period of phases.
	for x: float in [-2.2, -1.7, -1.0, -0.44, 0.0, 0.5, 1.2, 1.8]:
		for mode in ["none", "lying", "ko"]:
			for k in 4:
				await _case("bob%s_%d_p%d" % [mode, int(x * 100), k], {"at": Vector3(x * s, 0.02, 0), "bob": true,
					"phase": stage_period * k / 4.0, "mode": mode, "t": 6.0, "v": Vector3.ZERO, "settle": 0.1})
	# Launched into the moving weight, arch returns and floor.
	for x: float in [-1.45, rest_x / s, 1.45]:
		for speed: float in [10, 20, 30, 45]:
			for deg in [0, 45, 90, 135, 180, 270]:
				for k in 3:
					var v := Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * speed
					await _case("bobshot_%d_%d_%d_p%d" % [int(x * 100), speed, deg, k], {"at": Vector3(x * s, 0.02 if deg != 270 else 1.5, 0),
						"v": v, "mode": "ko", "bob": true, "phase": stage_period * k / 3.0, "air": deg == 270})
	# Lying under an arch return and struck from above (squeeze against floor / arch).
	for side: int in [-1, 1]:
		for speed: float in [20, 45]:
			await _case("archunder_%d_%d" % [side, speed], {"at": Vector3(side * 1.45 * s, 3.0, 0), "v": Vector3(0, speed, 0), "mode": "ko", "air": true})


func _g_pile() -> void:
	var W := WALL * s
	for side: int in [-1, 1]:
		for speed: float in [10, 20, 30, 45]:
			for deg in [0, -45, -90]:
				var v := Vector3(side * cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0) * speed
				var others: Array[ActiveRagdollFighter] = []
				var drive := func(f: ActiveRagdollFighter, t: int) -> void:
					if t != 0: return
					var o := _make(Vector3(f.pelvis.global_position.x - side * 0.9, f.pelvis.global_position.y + (0.6 if deg < 0 else -0.6), 0), side)
					o.knocked_down = true
					o._down_time = 2.0
					_set_all(o, v)
					others.append(o)
				await _case("pile_%d_%d_%d" % [side, speed, -deg], {"at": Vector3(side * (W - 0.4), 0.02, 0), "mode": "lying", "drive": drive, "v": Vector3.ZERO, "face": side})
				for o in others:
					o.free()


# Teleport the whole body to fixed points and report how the stage rules it.
func _g_rules() -> void:
	var W := WALL * s
	var points := {}
	for y in [-1.0, -2.4, -2.6, -3.0, -4.0, -4.5, -6.0]:
		points["below_%d" % int(y * -10)] = Vector3(0, y, 0)
	for x in [W + 0.3, W + 0.5 * s + 0.3, 11.4, 11.6, 14.0, 19.0, 20.0]:
		points["beside_%d" % int(x * 100)] = Vector3(x, 2.0, 0)
	for name in points:
		var drive := func(f: ActiveRagdollFighter, t: int) -> void:
			if t != 0: return
			var shift: Vector3 = points[name] - f.pelvis.global_position
			for p: RigidBody3D in f.bodies.values():
				p.global_position += shift
				p.linear_velocity = Vector3.ZERO
		await _case("rule_%s" % name, {"at": Vector3(0, 0.02, 0), "mode": "none", "drive": drive, "t": 3.0, "v": Vector3.ZERO})
