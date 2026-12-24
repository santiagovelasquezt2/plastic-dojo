extends SceneTree
## Ninja Hideout bounds sweep with the real ActiveRagdollFighter. Measurement only.
## ./play.sh --headless --fixed-fps 60 --script res://tools/bounds_probe_ninja.gd -- [--only=sub] [--scales=1.7,1.0] [--trace] [--seeds=N]
## Coordinates printed as "local" are stage units; velocities are world m/s.

const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGE := preload("res://scenes/stages/ninja_hideout.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SCRIPT := preload("res://scripts/stages/ninja_hideout_stage.gd")

var hz := 60
var scale := 1.7
var only := ""
var trace := false
var seeds := 1
var scales := [1.7, 1.0]
var floor_pts: Array[Vector2] = []
var decks := {}
var index := 0
var ran := 0
var flagged := 0


func _initialize() -> void:
	_run.call_deferred()


static func _local(px: Vector2) -> Vector2:
	return Vector2((px.x - 320) / 34.0, (314 - px.y) / 34.0)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.substr(7)
		if arg.begins_with("--seeds="): seeds = int(arg.substr(8))
		if arg == "--trace": trace = true
		if arg.begins_with("--scales="):
			scales = []
			for s in arg.substr(9).split(","):
				scales.append(float(s))
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await physics_frame
	await physics_frame
	print("[BLN] hz=%d physics_tps=%d frame_dt=%.5f physics_dt=%.5f" % [hz,
		Engine.physics_ticks_per_second, root.get_process_delta_time(), 1.0 / Engine.physics_ticks_per_second])
	for p in SCRIPT.FLOOR:
		floor_pts.append(_local(p))
	for key in SCRIPT.SHELVES:
		decks[String(key)] = [_local(SCRIPT.SHELVES[key][0]), _local(SCRIPT.SHELVES[key][1])]
	decks["LeftBar"] = [_local(Vector2(295, 106)), _local(Vector2(309, 109))]
	decks["RightBar"] = [_local(Vector2(325, 112)), _local(Vector2(348, 117))]
	for s in scales:
		scale = s
		index = 0
		for c in _cases():
			index += 1
			for k in seeds:
				c.seed = 1000 * index + k
				c.id = "%s#%d" % [c.name, k]
				# --only= takes comma-separated substrings of the case id.
				var id := "x%.1f/%s" % [scale, c.id]
				if only != "" and not Array(only.split(",")).any(func(o: String) -> bool: return id.contains(o)):
					continue
				if c.group == "match":
					await _match_case(c)
				else:
					await _case(c)
	print("[BLN] DONE hz=%d cases=%d flagged=%d" % [hz, ran, flagged])
	quit(0)


func _floor_y(x: float) -> float:
	for i in range(1, floor_pts.size()):
		if x <= floor_pts[i].x:
			var a := floor_pts[i - 1]
			var b := floor_pts[i]
			return lerpf(a.y, b.y, clampf((x - a.x) / (b.x - a.x), 0, 1))
	return floor_pts[-1].y


func _deck_y(name: String, x: float) -> float:
	var a: Vector2 = decks[name][0]
	var b: Vector2 = decks[name][1]
	return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))


# at = local position of the fighter's sole origin; vel = world m/s.
func _c(group: String, name: String, at: Vector2, vel := Vector2.ZERO, extra := {}) -> Dictionary:
	var d := {"group": group, "name": group + "/" + name, "at": at, "vel": vel,
		"mode": "launch", "settle": 0.0, "spin": 0.0, "time": 8.0, "expect": ""}
	d.merge(extra, true)
	return d


func _cases() -> Array:
	var out := []
	var spots := {"floorL": Vector2(-2.6, 0), "floorM": Vector2(-0.3, 0), "floorR": Vector2(1.9, 0)}
	for k in spots:
		spots[k].y = _floor_y(spots[k].x)
	for d in ["LeftCliff", "LowerLeft", "UpperLeft", "LowerRight", "UpperRight"]:
		var x: float = (decks[d][0].x + decks[d][1].x) * 0.5
		spots[d] = Vector2(x, _deck_y(d, x))
	for spot in spots:
		for deg in range(0, 360, 45):
			for v in [10, 20, 30, 45]:
				out.append(_c("launch", "%s/a%d/v%d" % [spot, deg, v], spots[spot] + Vector2(0, 0.02),
					Vector2.from_angle(deg_to_rad(deg)) * v, {"settle": 0.35}))

	# Downward slams from 1.2 local units above, raw limb velocity plus spin.
	var targets := {}
	for d in decks:
		var a: Vector2 = decks[d][0]
		var b: Vector2 = decks[d][1]
		var mid := (a.x + b.x) * 0.5
		targets[d + "_mid"] = Vector2(mid, _deck_y(d, mid))
		targets[d + "_endL"] = Vector2(a.x + 0.05, _deck_y(d, a.x + 0.05))
		targets[d + "_endR"] = Vector2(b.x - 0.05, _deck_y(d, b.x - 0.05))
	for px in [278, 282, 359, 362]:
		var x: float = (px - 320) / 34.0
		targets["seam%d" % px] = Vector2(x, _floor_y(x))
	for px in [204, 207, 399, 402]:
		var x: float = (px - 320) / 34.0
		targets["floorend%d" % px] = Vector2(x, _floor_y(x))
	for t in targets:
		for v in [[15, 0.0, false], [30, 14.0, true], [45, -26.0, true]]:
			out.append(_c("slam", "%s/v%d" % [t, v[0]], targets[t] + Vector2(0, 1.2), Vector2(0, -v[0]),
				{"mode": "raw" if v[2] else "rawup", "spin": v[1]}))

	# Ragdoll tumbles off the outer edges: must fall and KO exactly once.
	var edges := {"floorL": [-3.30, -1], "floorR": [2.30, 1], "LeftCliff_out": [decks.LeftCliff[0].x + 0.12, -1],
		"LowerRight_out": [decks.LowerRight[1].x - 0.12, 1]}
	for e in edges:
		var x: float = edges[e][0]
		var side: int = edges[e][1]
		var y := _floor_y(x) if e.begins_with("floor") else _deck_y(e.split("_")[0], x)
		var edge_x := x + side * 0.11 if e.begins_with("floor") else x + side * 0.12
		for v in [1.0, 2.0, 3.0, 4.5, 6.0]:
			out.append(_c("tumble", "%s/v%.1f" % [e, v], Vector2(x, y + 0.02), Vector2(side * v, 1.0),
				{"settle": 0.35, "edge": edge_x, "side": side}))
	# Walk, sprint, jump and dive off every support end.
	for spot in spots:
		for side in [-1, 1]:
			for m in ["walk", "sprint", "jump", "dive"]:
				out.append(_c("move", "%s/%s%s" % [spot, m, "L" if side < 0 else "R"], spots[spot] + Vector2(0, 0.02),
					Vector2.ZERO, {"mode": m, "settle": 0.35, "side": side, "time": 6.0,
						"edge": floor_pts[0 if side < 0 else -1].x if spot.begins_with("floor") else decks[spot][0 if side < 0 else 1].x}))
	# Ordinary-play apex: single and double jump from every support, and a
	# best-case side-wall climb (jump, wall jump on contact, then double jump).
	for spot in spots:
		for m in ["hop", "hop2"]:
			out.append(_c("apex", "%s/%s" % [spot, m], spots[spot] + Vector2(0, 0.02), Vector2.ZERO,
				{"mode": m, "settle": 0.35, "side": 1, "time": 6.0}))
	for side in [-1, 1]:
		for x in [6.6, 6.75]:
			for y in [1.0, 5.0, 9.0]:
				out.append(_c("apex", "climb%s/x%.2f/y%d" % ["L" if side < 0 else "R", x, y], Vector2(side * x, y),
					Vector2.ZERO, {"mode": "climb", "side": side, "time": 8.0}))
	# Clean central drops between the bars.
	for x in [-0.30, -0.20, -0.09, 0.0, 0.10]:
		for y in [4.5, 8.0]:
			for v in [0, 30]:
				out.append(_c("drop", "x%.2f/y%.1f/v%d" % [x, y, v], Vector2(x, y), Vector2(0, -v),
					{"mode": "raw" if v else "drop"}))
	# Side lanes and exterior drops: every one of these must score.
	for x in [-6.6, -4.5, -3.8, -3.55, 2.55, 3.0, 6.4, 6.8]:
		out.append(_c("lane", "drop_x%.2f" % x, Vector2(x, -0.4), Vector2.ZERO, {"mode": "drop", "expect": "ko"}))
	# Catching on the slab's vertical ends, and crossing under the floor.
	for side in [-1, 1]:
		var end := floor_pts[0].x if side < 0 else floor_pts[-1].x
		for off in [0.02, 0.08, 0.16, 0.30]:
			for inward in [0.0, 2.0, 6.0]:
				out.append(_c("slabend", "%s/off%.2f/in%d" % ["L" if side < 0 else "R", off, inward],
					Vector2(end + side * off, 0.3), Vector2(-side * inward, -1), {"mode": "raw", "expect": "ko"}))
		for off in [0.6, 1.2]:
			for v in [[8, -3], [12, -4], [20, -6], [30, -8], [20, 0], [45, -10]]:
				out.append(_c("under", "%s/off%.1f/v%d_%d" % ["L" if side < 0 else "R", off, v[0], v[1]],
					Vector2(end + side * off, -1.0), Vector2(-side * v[0], v[1]), {"mode": "raw", "expect": "ko"}))
	# Side walls from close range, and launches that might clear the open top.
	for side in [-1, 1]:
		for y in [1.0, 6.0, 12.0]:
			for v in [10, 20, 30, 45, 60]:
				out.append(_c("wall", "%s/y%d/v%d" % ["L" if side < 0 else "R", y, v], Vector2(side * 6.0, y),
					Vector2(side * v, 2), {"mode": "raw"}))
		for deg in [50, 65, 75, 85]:
			for v in [20, 30, 45, 60]:
				out.append(_c("over", "%s/a%d/v%d" % ["L" if side < 0 else "R", deg, v], Vector2(side * 3.5, 6.0),
					Vector2(side * cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * v, {"mode": "raw", "time": 14.0}))
		for x in [6.95, 7.1, 7.2, 7.3, 7.5]:
			out.append(_c("walltop", "%s/x%.2f" % ["L" if side < 0 else "R", x], Vector2(side * x, 14.6),
				Vector2.ZERO, {"mode": "drop", "expect": "ko"}))
		for h in ["walljump"]:
			out.append(_c("move", "%s%s" % [h, "L" if side < 0 else "R"], Vector2(side * 6.6, 1.0), Vector2.ZERO,
				{"mode": "walljump", "side": side, "time": 10.0}))
	# Ceiling: straight up from floor and top decks.
	for v in [30, 45, 60, 80]:
		for spot in ["floorM", "UpperLeft", "UpperRight"]:
			out.append(_c("up", "%s/v%d" % [spot, v], spots[spot] + Vector2(0, 0.02), Vector2(0, v),
				{"settle": 0.35, "time": 14.0}))
	# Real match scene: scoring order between mode_base and StageContacts.
	for s in [-1, 1]:
		var n := "L" if s < 0 else "R"
		out.append(_c("match", "lane%s" % n, Vector2(s * 4.5 if s < 0 else 3.0, -0.4)))
		var end := floor_pts[0].x if s < 0 else floor_pts[-1].x
		out.append(_c("match", "under%s" % n, Vector2(end + s * 0.6, -1.0), Vector2(-s * 12, -4)))
		out.append(_c("match", "walltop%s" % n, Vector2(s * 7.2, 14.6)))
		out.append(_c("match", "edge%s" % n, Vector2((-3.30 if s < 0 else 2.30), 0.0), Vector2(s * 4.5, 1.0)))
	out.append(_c("match", "inside_floor_below_kill", Vector2(0, -3.0)))
	return out


func _place(f: ActiveRagdollFighter, vel: Vector2, spin: float) -> void:
	var com := f.pelvis.global_position
	var w := Vector3.BACK * spin
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = w
		limb.linear_velocity = Vector3(vel.x, vel.y, 0) + w.cross(limb.global_position - com)


func _support(p: Vector2) -> String:
	# p is the local pelvis position.
	if absf(p.x) > 6.9 and p.y > 13.5:
		return "WALLTOP"
	if p.x > floor_pts[0].x - 0.3 and p.x < floor_pts[-1].x + 0.3 and p.y - _floor_y(p.x) < 1.2 and p.y > _floor_y(p.x) - 0.1:
		return "floor"
	for d in decks:
		var a: Vector2 = decks[d][0]
		var b: Vector2 = decks[d][1]
		if p.x > a.x - 0.3 and p.x < b.x + 0.3:
			var gap := p.y - _deck_y(d, p.x)
			if gap > -0.1 and gap < 1.2:
				return d
	return "none"


func _case(c: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = c.seed
	var stage: Node3D = STAGE.instantiate()
	stage.scale = Vector3.ONE * scale
	root.add_child(stage)
	await physics_frame
	var at: Vector2 = c.at
	at.x += rng.randf_range(-0.005, 0.005)
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(at.x, at.y, 0) * scale
	root.add_child(f)
	var vel: Vector2 = c.vel * (1.0 + rng.randf_range(-0.005, 0.005))
	var side: int = c.get("side", 1)
	for _i in roundi(c.settle * hz):
		await physics_frame
	var dt := 1.0 / hz
	match c.mode:
		"launch":
			if c.settle > 0:
				f.receive_hit(f, 1, Vector3(vel.x, vel.y, 0), false, false,
					ActiveRagdollFighter.HitTier.LAUNCH, Vector3(-signf(vel.x + 0.001), 0, 0))
		"raw", "rawup":
			f.knocked_down = c.mode == "raw"
			f._down_time = 1.0 if c.mode == "raw" else 0.0
			f.grounded = false
			_place(f, vel, c.spin)

	var min_y := INF
	var max_x := 0.0
	var max_y := -INF
	var apex := -INF
	var ko := 0
	var rescue := 0
	var t_ko := -1.0
	var t_edge := -1.0
	var floor_streak := {}
	var floor_worst_streak := 0
	var floor_depth := 0.0
	var floor_at := Vector2.ZERO
	var through := ""
	var wall_depth := 0.0
	var passed_wall := ""
	var crossings := []
	var still := 0
	var hp := f.health
	var prev := f.pelvis.global_position
	var prev_v := f.pelvis.linear_velocity.length()
	var prev_limb := {}
	for n in f.bodies:
		prev_limb[n] = Vector2(f.bodies[n].global_position.x, f.bodies[n].global_position.y) / scale
	var ticks := roundi(c.time * hz)
	var after_ko := 0
	for t in ticks:
		var time := t * dt
		if f.health > 0:
			match c.mode:
				"walk", "sprint":
					f.set_move(side, c.mode == "sprint")
				"jump", "dive":
					f.set_move(side, true)
					if t == roundi(0.15 * hz):
						f.press(&"jump", Vector2(side, 0))
					if c.mode == "dive" and t == roundi(0.45 * hz):
						f.press(&"dive", Vector2(0, -1))
				"walljump":
					f.set_move(side, true)
					if t % roundi(0.22 * hz) == 0:
						var move := &"jump" if f.grounded else (&"wall_jump" if (t / roundi(0.22 * hz)) % 3 != 2 else &"double_jump")
						f.press(move, Vector2(side, 0.7))
				"hop", "hop2":
					if t == roundi(0.15 * hz):
						f.press(&"jump", Vector2(0, 1))
					if c.mode == "hop2" and t > roundi(0.4 * hz) and not f._extra_jump and not f.grounded \
							and f.pelvis.linear_velocity.y <= 0.5:
						f.press(&"double_jump", Vector2(0, 1))
				"climb":
					f.set_move(side, true)
					var wall_hit: Dictionary = f._wall_contact_ray()
					if not wall_hit.is_empty() and f._wall_jump_side == 0:
						f.press(&"wall_jump", Vector2(side, 0.7))
						print("  [climb] wall_jump pressed t=%.2f y=%.2f" % [time, f.pelvis.global_position.y / scale])
					elif f._wall_jump_side != 0 and not f._extra_jump and f.pelvis.linear_velocity.y <= 0.5:
						f.press(&"double_jump", Vector2(side, 0.7))
		await physics_frame
		var p := f.pelvis.global_position
		var pl := Vector2(p.x, p.y) / scale
		if not p.is_finite():
			through += " NONFINITE"
			break
		apex = maxf(apex, pl.y)
		var jump := p.distance_to(prev)
		if jump > maxf(1.0, prev_v * dt * 4.0):
			rescue += 1
		for n in f.bodies:
			var w: Vector3 = f.bodies[n].global_position
			var l := Vector2(w.x, w.y) / scale
			min_y = minf(min_y, l.y)
			max_y = maxf(max_y, l.y)
			max_x = maxf(max_x, absf(l.x))
			if l.y > -2.0 and l.y < 14.0 and absf(l.x) > 7.0:
				wall_depth = maxf(wall_depth, (absf(l.x) - 7.0) * scale)
				if absf(l.x) > 7.4 and passed_wall == "":
					passed_wall = "%s@(%.2f,%.2f)t%.2f" % [n, l.x, l.y, time]
			var inset := 0.04 / scale
			var inside := l.x > floor_pts[0].x + inset and l.x < floor_pts[-1].x - inset and l.y > -1.25 + inset
			var depth := (_floor_y(l.x) - l.y) * scale if inside else 0.0
			if depth > 0.06:
				floor_streak[n] = floor_streak.get(n, 0) + 1
				floor_worst_streak = maxi(floor_worst_streak, floor_streak[n])
				if depth > floor_depth:
					floor_depth = depth
					floor_at = l
			else:
				floor_streak[n] = 0
			# Top-to-underside passage through the slab.
			var q: Vector2 = prev_limb[n]
			if l.y < -1.25 and q.y >= -1.25 and l.x > floor_pts[0].x and l.x < floor_pts[-1].x and jump < 1.0 \
					and c.group != "under" and c.group != "slabend" and c.group != "match" and not through.contains(n):
				through += " THROUGH_FLOOR:%s@(%.2f,%.2f)" % [n, l.x, l.y]
			prev_limb[n] = l
		# Pelvis passing down through a one-way deck.
		var q := Vector2(prev.x, prev.y) / scale
		for d in decks:
			var a: Vector2 = decks[d][0]
			var b: Vector2 = decks[d][1]
			if pl.x > a.x + 0.02 and pl.x < b.x - 0.02 and q.x > a.x and q.x < b.x and jump < maxf(1.0, prev_v * dt * 4.0):
				var g0 := (q.y - _deck_y(d, q.x)) * scale
				var g1 := (pl.y - _deck_y(d, pl.x)) * scale
				if g0 >= 0.0 and g1 < 0.0 and p.y < prev.y:
					crossings.append("%s@t%.2f x=%.2f vy=%.1f drop=%.2f kd=%s" % [d, time, pl.x,
						f.pelvis.linear_velocity.y, f._drop_time, f.knocked_down])
		if t_edge < 0 and c.has("edge") and (pl.x - c.edge) * side > 0:
			t_edge = time
		if hp > 0 and f.health == 0:
			ko += 1
			t_ko = time
		hp = f.health
		prev = p
		prev_v = f.pelvis.linear_velocity.length()
		if trace and t % maxi(1, hz / 20) == 0:
			print("  t=%.2f p=(%.2f,%.2f) v=(%.1f,%.1f) hp=%d kd=%s gr=%s deck=%s drop=%.2f act=%s" % [time, pl.x, pl.y,
				f.pelvis.linear_velocity.x, f.pelvis.linear_velocity.y, f.health, f.knocked_down, f.grounded, f._on_deck, f._drop_time, f.action])
		if ko > 0:
			after_ko += 1
			if after_ko > hz:
				break
		elif not c.mode in ["walk", "sprint", "jump", "dive", "walljump", "hop", "hop2", "climb"]:
			still = still + 1 if prev_v < 0.3 and not f.knocked_down and time > 0.5 else 0
			if still > hz:
				break
	var pl := Vector2(f.pelvis.global_position.x, f.pelvis.global_position.y) / scale
	var support := _support(pl)
	var flags := []
	if through != "": flags.append(through.strip_edges())
	if floor_worst_streak > roundi(0.1 * hz): flags.append("IN_FLOOR streak=%.3fs depth=%.3f@(%.2f,%.2f)" % [floor_worst_streak * dt, floor_depth, floor_at.x, floor_at.y])
	if wall_depth > 0.15: flags.append("IN_WALL depth=%.3f" % wall_depth)
	if passed_wall != "": flags.append("PASSED_WALL " + passed_wall)
	if ko > 1: flags.append("DOUBLE_KO")
	if rescue > 0: flags.append("RESCUED")
	if c.expect == "ko" and ko == 0: flags.append("NO_KO")
	if ko == 0 and support == "none": flags.append("UNRESOLVED")
	if ko == 0 and support == "WALLTOP": flags.append("ON_WALLTOP")
	if c.group == "tumble" and ko == 0: flags.append("TUMBLE_STAYED")
	ran += 1
	if not flags.is_empty(): flagged += 1
	print("CASE x%.1f/%s hz=%d seed=%d start=(%.3f,%.3f) vel=(%.2f,%.2f) spin=%.0f mode=%s | apex=%.2f ko=%d t_ko=%.2f edge_to_ko=%.2f rescue=%d min_y=%.2f max_y=%.2f max_x=%.2f floor_streak=%d floor_depth=%.3f wall_depth=%.3f end=(%.2f,%.2f) support=%s kd=%s cross=%d %s%s" % [
		scale, c.id, hz, c.seed, at.x, at.y, vel.x, vel.y, c.spin, c.mode, apex, ko, t_ko,
		(t_ko - t_edge) if ko > 0 and t_edge >= 0 else -1.0, rescue, min_y, max_y, max_x, floor_worst_streak, floor_depth, wall_depth,
		pl.x, pl.y, support, f.knocked_down, crossings.size(), "FLAGS " + str(flags) if not flags.is_empty() else "OK",
		" CROSS " + str(crossings.slice(0, 3)) if not crossings.is_empty() else ""])
	f.free()
	stage.free()
	await physics_frame


func _match_case(c: Dictionary) -> void:
	# Match scenes are always at Fighter.H; skip the scale-1 pass.
	if not is_equal_approx(scale, 1.7):
		return
	var arena := MATCH.instantiate()
	arena.roster_locked = true
	arena.select_stage(STAGE)
	arena.player_count = 2
	arena.seconds = 120
	arena.score_limit = 99
	arena.keyboard_p1 = true
	root.add_child(arena)
	for _i in roundi(0.5 * hz):
		await physics_frame
	var f: ActiveRagdollFighter = arena.fighters[0]
	var other: ActiveRagdollFighter = arena.fighters[1]
	var rings := [0]
	f.audio_cue.connect(func(n: StringName, _p: Vector3) -> void:
		if n == &"ring_out": rings[0] += 1)
	var at: Vector2 = c.at
	if c.name.begins_with("match/edge"):
		at.y = _floor_y(at.x) + 0.02
	var shift: Vector3 = Vector3(at.x, at.y, 0) * arena.stage.scale.x + Vector3.UP * 0.86 - f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.global_position += shift
		limb.linear_velocity = Vector3(c.vel.x, c.vel.y, 0)
		limb.angular_velocity = Vector3.ZERO
		limb.reset_physics_interpolation()
	f._prev_pelvis_y = f.pelvis.global_position.y
	if c.vel != Vector2.ZERO:
		f.knocked_down = true
		f._down_time = 1.0
		f.grounded = false
	var ko := 0
	var rescue := 0
	var t_ko := -1.0
	var min_y := INF
	var prev := f.pelvis.global_position
	var before: Array = [arena.mode.score_for(0), arena.mode.score_for(1)]
	for t in 8 * hz:
		await physics_frame
		if not is_instance_valid(f):
			break
		var p := f.pelvis.global_position
		min_y = minf(min_y, p.y / 1.7)
		if p.distance_to(prev) > maxf(1.0, f.pelvis.linear_velocity.length() / hz * 4.0) and p.y > prev.y:
			rescue += 1
		prev = p
		if ko == 0 and (f.health == 0 or arena.mode.score_for(0) != before[0] or arena.mode.score_for(1) != before[1]):
			ko = 1
			t_ko = float(t) / hz
	var after: Array = [arena.mode.score_for(0), arena.mode.score_for(1)]
	ran += 1
	var total := absi(after[0] - before[0]) + absi(after[1] - before[1])
	var flags := "OK"
	if ko == 0:
		flags = "FLAGS [NO_KO]"
		flagged += 1
	print("CASE x%.1f/%s hz=%d seed=%d start=(%.3f,%.3f) vel=(%.2f,%.2f) | ko=%d t_ko=%.2f rescue=%d min_y=%.2f scores %s->%s (delta_abs=%d) ring_out_cue=%d %s" % [
		scale, c.id, hz, c.seed, at.x, at.y, c.vel.x, c.vel.y, ko, t_ko, rescue, min_y, before, after, total, rings[0], flags])
	arena.free()
	await physics_frame
