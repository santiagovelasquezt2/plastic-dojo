extends SceneTree
## Loose-body bounds probe for Lion Temple and Ninja Hideout. Measurement only.
## Hz follows --fixed-fps. Deterministic: fixed grids, no RNG.
## Sections (args after -- : drop,throw,shatter,embed,release,match; default all).
## Lines: FAIL = body ended somewhere it should not; SUM = counts per bucket.

const STAGES := {"lion": "res://scenes/stages/lion_temple.tscn", "ninja": "res://scenes/stages/ninja_hideout.tscn"}
const ITEMS := preload("res://scripts/ai/bot_pickups.gd").ITEMS
const BALL := "res://scenes/modes/dodgeball.tscn"
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const KINDS := [&"clay_pot", &"gold_pot", &"crate", &"staff", &"nunchaku", &"fish",
	&"noodles", &"shuriken", &"ball", &"mfish"]
const BREAKABLE := [&"clay_pot", &"gold_pot", &"crate"]
const WALL := {"lion": [6.368919, 0.25, 19.0], "ninja": [7.2, 0.2, 14.0]} # centre x, half width, top

var hz := 60
var stage_id := ""
var sc := 1.7
var arena: Node3D
var stage: Node3D
var segs: Array = []   # [name, a, b, one_way]
var sums := {}
var fail_seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var want := OS.get_cmdline_user_args()
	if want.is_empty():
		want = PackedStringArray(["drop", "throw", "shatter", "embed", "release", "match"])
	print("HZ %d sections %s" % [hz, want])
	for scale in [1.7, 1.0]:
		for id in STAGES:
			for section in ["drop", "throw", "shatter", "embed", "release"]:
				if section not in want or (scale == 1.0 and section not in ["drop", "throw"]):
					continue
				await _build(id, scale)
				var t := Time.get_ticks_msec()
				await call("_" + section)
				_flush(section)
				print("TIME %s %s %.1fs" % [id, section, (Time.get_ticks_msec() - t) / 1000.0])
				arena.free()
				await physics_frame
	if "match" in want:
		for id in STAGES:
			await _match(id)
	print("DONE")
	quit()


func _build(id: String, scale: float) -> void:
	stage_id = id
	sc = scale
	arena = Node3D.new()
	root.add_child(arena)
	stage = load(STAGES[id]).instantiate()
	stage.scale = Vector3.ONE * scale
	arena.add_child(stage)
	_surfaces()
	for i in 3:
		await physics_frame


func _surfaces() -> void:
	segs.clear()
	var c: Dictionary = stage.get_script().get_script_constant_map()
	if stage_id == "lion":
		var h: float = c.H
		_seg("Floor", Vector2(-c.LIMIT, 0), Vector2(c.LIMIT, 0), false)
		_seg("LeftShelf", Vector2(-227 / h, c.SIDE_Y), Vector2(-99 / h, c.SIDE_Y), true)
		_seg("RightShelf", Vector2(99 / h, c.SIDE_Y), Vector2(227 / h, c.SIDE_Y), true)
		_seg("Bridge", Vector2(-88 / h, c.BRIDGE_Y), Vector2(88 / h, c.BRIDGE_Y), true)
	else:
		var floor_path: Array = c.FLOOR
		for i in range(1, floor_path.size()):
			_seg("Floor%d" % i, _px(floor_path[i - 1]), _px(floor_path[i]), false)
		for key in c.SHELVES:
			_seg(String(key), _px(c.SHELVES[key][0]), _px(c.SHELVES[key][1]), true)
		_seg("LeftBar", _px(Vector2(295, 106)), _px(Vector2(309, 109)), true)
		_seg("RightBar", _px(Vector2(325, 112)), _px(Vector2(348, 117)), true)


func _px(p: Vector2) -> Vector2:
	return Vector2((p.x - 320) / 34.0, (314 - p.y) / 34.0)


func _seg(label: String, a: Vector2, b: Vector2, one_way: bool) -> void:
	segs.append([label, a * sc, b * sc, one_way])


func _face() -> float:
	return (WALL[stage_id][0] - WALL[stage_id][1]) * sc


func _wall_top() -> float:
	return WALL[stage_id][2] * sc


# Highest listed surface at x no higher than y. Returns [y, name] or [].
func _under(x: float, y: float) -> Array:
	var best: Array = []
	for s in segs:
		var a: Vector2 = s[1]
		var b: Vector2 = s[2]
		if x < a.x - .001 or x > b.x + .001:
			continue
		var sy := lerpf(a.y, b.y, clampf((x - a.x) / maxf(b.x - a.x, .0001), 0, 1))
		if sy <= y and (best.is_empty() or sy > best[0]):
			best = [sy, s[0]]
	return best


func _make(kind: StringName, pos: Vector3, angle := 0.0, solid := false, isolate := true) -> Dictionary:
	var node: RigidBody3D
	if kind == &"ball":
		node = load(BALL).instantiate()
	else:
		node = ITEMS[&"fish" if kind == &"mfish" else kind].instantiate()
		if kind == &"mfish":
			node.mode_managed = true
		if solid:
			node.break_impulse = 0.0
	node.position = pos
	node.rotation.z = angle
	arena.add_child(node)
	var parts: Array = [node]
	if kind == &"nunchaku":
		parts = [node, node.get_node("Chain"), node.get_node("FreeHandle")]
	if isolate: # no prop-prop contact so trials can share one world
		for p: RigidBody3D in parts:
			p.collision_mask &= ~(4 | 16 | 32 | 64)
	return {kind = kind, node = node, parts = parts, solid = solid}


func _launch(t: Dictionary, v: Vector3) -> void:
	var node: RigidBody3D = t.node
	var side := signf(v.x) if v.x != 0 else 1.0
	for p: RigidBody3D in t.parts:
		p.linear_velocity = v
		if node is WeaponProp and not node.mode_managed:
			node._speeds[p] = v
	if node is WeaponProp:
		node.angular_velocity.z = side * WeaponProp.SPIN.get(node.kind, -5.0)
		if not node.mode_managed:
			node._thrown = true
			if node.kind == &"shuriken":
				node.collision_layer = 64
				node._life = 2.0


# Track every trial for `seconds`, detect surface and wall crossings, classify.
func _track(trials: Array, seconds: float, section: String) -> void:
	for t in trials:
		t.prev = []
		for p: RigidBody3D in t.parts:
			t.prev.append(p.global_position)
		t.flags = {}
		t.last = t.node.global_position
		t.done = false
	var face := _face()
	var top := _wall_top()
	for tick in roundi(seconds * hz):
		await physics_frame
		for t in trials:
			if t.done:
				continue
			if not is_instance_valid(t.node) or t.node.is_queued_for_deletion():
				t.done = true
				t.freed = tick
				continue
			for i in t.parts.size():
				var p: Vector3 = t.parts[i].global_position
				var q: Vector3 = t.prev[i]
				var part := "" if i == 0 else ["", "Chain.", "FreeHandle."][i]
				for s in segs:
					var a: Vector2 = s[1]
					var b: Vector2 = s[2]
					var m := (b.y - a.y) / (b.x - a.x)
					var d0 := q.y - (a.y + m * (q.x - a.x))
					var d1 := p.y - (a.y + m * (p.x - a.x))
					if (d0 >= 0) == (d1 >= 0):
						continue
					var x := lerpf(q.x, p.x, d0 / (d0 - d1))
					if x < a.x + .03 or x > b.x - .03:
						continue
					if d0 >= 0:
						var k := part + "through_" + ("deck_" if s[3] else "floor_") + s[0]
						if not t.flags.has(k):
							t.flags[k] = [tick, p, t.parts[i].linear_velocity]
					else:
						t.flags["up_pass_" + s[0]] = [tick, p, Vector3.ZERO]
				if absf(p.x) > face and absf(q.x) <= face:
					var k := part + ("over_wall" if p.y > top else ("through_wall" if p.y > -1.0 * sc else "under_wall"))
					if not t.flags.has(k):
						t.flags[k] = [tick, p, t.parts[i].linear_velocity]
				t.prev[i] = p
			t.last = t.node.global_position
			if t.last.y < -40.0:
				t.done = true
	for t in trials:
		_classify(t, section)
		if is_instance_valid(t.node):
			t.node.free()
	# shatter debris and spawned contents
	for child in arena.get_children():
		if child != stage and not child is ActiveRagdollFighter:
			child.free()


func _end_state(t: Dictionary) -> String:
	if t.has("freed"):
		return "shattered" if t.kind in BREAKABLE else "despawned"
	var p: Vector3 = t.last
	if p.y < -3.4 * (sc / 1.7):
		return "fell_below(outside)" if absf(p.x) > _face() else "fell_below(inside)"
	if absf(p.x) > _face() + .05:
		return "outside_above"
	var speed: float = t.node.linear_velocity.length() if is_instance_valid(t.node) else 0.0
	if speed > .25:
		return "moving"
	if p.y >= _wall_top() - .5:
		return "rest_high"
	var u := _under(p.x, p.y + .02)
	if u.is_empty():
		# inside the floor footprint but below its surface, or hanging off an edge
		var any := _under(p.x, 100.0)
		return "rest_below_surface" if not any.is_empty() else "rest_no_surface"
	if p.y - u[0] > 1.45:
		return "rest_elevated_off_" + u[1]
	return "rest_on_" + u[1]


func _classify(t: Dictionary, section: String) -> void:
	var state := _end_state(t)
	var bad: Array = []
	for k: String in t.flags:
		if k.contains("through_") or k.contains("under_wall") or k.contains("over_wall"):
			bad.append(k)
	if state.begins_with("fell_below(inside)") and stage_id == "lion":
		bad.append(state)
	if state in ["rest_below_surface", "rest_no_surface", "outside_above", "rest_high"] \
			or state.begins_with("rest_elevated"):
		bad.append(state)
	var key := "%s %s sc=%.1f %s%s" % [section, stage_id, sc, t.kind, "(solid)" if t.solid else ""]
	if not sums.has(key):
		sums[key] = {n = 0, bad = 0, states = {}, flags = {}}
	var s: Dictionary = sums[key]
	s.n += 1
	var short := state if not state.begins_with("rest_on_") else "rest_on"
	s.states[short] = s.states.get(short, 0) + 1
	if not bad.is_empty():
		s.bad += 1
	for k in bad:
		s.flags[k] = s.flags.get(k, 0) + 1
		var fk := key + " " + k
		fail_seen[fk] = fail_seen.get(fk, 0) + 1
		if fail_seen[fk] <= 3:
			var at: Array = t.flags.get(k, [-1, t.last, Vector3.ZERO])
			print("FAIL %s %s | %s | at=%s vel=%s tick=%d | end=%s %s" % [key, k, t.get("in", ""),
					_v(at[1]), _v(at[2]), at[0], state, _v(t.last)])


func _v(p: Vector3) -> String:
	return "(%.3f,%.3f,%.3f)" % [p.x, p.y, p.z]


func _flush(section: String) -> void:
	var keys := sums.keys()
	keys.sort()
	for k: String in keys:
		if k.begins_with(section + " " + stage_id + " sc=%.1f" % sc):
			var s: Dictionary = sums[k]
			print("SUM %s n=%d bad=%d states=%s flags=%s" % [k, s.n, s.bad, s.states, s.flags])


func _xs(a: float, b: float) -> Array:
	var out := [a + .04, a + .2, b - .2, b - .04]
	var x := a + .55
	while x < b - .4:
		out.append(x)
		x += .9
	return out


# Every floor/deck segment (ends and seams) from three heights, two angles.
func _drop() -> void:
	var sites: Array = []
	for s in segs:
		for x in _xs(s[1].x, s[2].x):
			var y := lerpf(s[1].y, s[2].y, clampf((x - s[1].x) / (s[2].x - s[1].x), 0, 1))
			sites.append([s[0], x, y])
		if String(s[0]).begins_with("Floor"):
			for x in [s[1].x - .01, s[1].x + .01, s[2].x + .01]:
				sites.append([s[0], x, s[1].y])
	for side in [-1, 1]:
		for off in [.05, .3, .8]:
			sites.append(["by_wall", side * (_face() - off), 0.0])
	for kind: StringName in KINDS:
		var trials: Array = []
		for site in sites:
			for h in [1.0, 6.0, 14.0]:
				for ang in [0.3, 1.5708]:
					var pos := Vector3(site[1], site[2] + h, 0)
					var t := _make(kind, pos, ang, kind in BREAKABLE)
					t["in"] = "drop over %s from=%s angle=%.2f" % [site[0], _v(pos), ang]
					trials.append(t)
		await _track(trials, 7.0, "drop")
		if kind in BREAKABLE:
			trials = []
			for site in sites:
				var pos := Vector3(site[1], site[2] + 6.0, 0)
				var t := _make(kind, pos, 0.3)
				t["in"] = "drop from=%s" % _v(pos)
				trials.append(t)
			await _track(trials, 5.0, "drop")


func _origins() -> Array:
	var f := _face()
	var out := [Vector2(0, 1.0 * sc), Vector2(-f + 1.6, 0.6 * sc), Vector2(f - 1.6, 0.6 * sc),
		Vector2(-f + 1.6, 6.0 * sc), Vector2(f - 1.6, 6.0 * sc)]
	for s in segs:
		if s[3]:
			var mid: Vector2 = (s[1] + s[2]) * .5
			out.append(mid + Vector2(.13, -1.0))
			out.append(mid + Vector2(-.31, .9))
	return out


func _throw() -> void:
	var dirs: Array = []
	for deg in [0, 20, 45, 70, 85, 90, 95, 110, 135, 160, 180, 200, 225, 250, 265, 270, 275, 290, 315, 340]:
		dirs.append(Vector2.from_angle(deg_to_rad(deg)))
	for kind: StringName in KINDS:
		for solid in ([true, false] if kind in BREAKABLE else [false]):
			var trials: Array = []
			for o: Vector2 in _origins():
				for speed in [10.0, 20.0, 40.0, 60.0]:
					for d: Vector2 in dirs:
						var t := _make(kind, Vector3(o.x, o.y, 0), 0.4, solid)
						_launch(t, Vector3(d.x, d.y, 0) * speed)
						t["in"] = "throw from=%s v=%s |v|=%d" % [_v(Vector3(o.x, o.y, 0)),
								_v(Vector3(d.x, d.y, 0) * speed), speed]
						trials.append(t)
					if trials.size() >= 320:
						await _track(trials, 9.0, "throw")
						trials = []
			await _track(trials, 9.0, "throw")
	# from just under the wall top, outward and up
	var over: Array = []
	for kind: StringName in KINDS:
		for side in [-1, 1]:
			for speed in [10.0, 20.0, 40.0, 60.0]:
				var pos := Vector3(side * (_face() - 1.6), _wall_top() - .5, 0)
				var t := _make(kind, pos, 0.4, kind in BREAKABLE)
				var v := Vector3(side, .5, 0).normalized() * speed
				_launch(t, v)
				t["in"] = "over-wall from=%s v=%s" % [_v(pos), _v(v)]
				over.append(t)
	await _track(over, 9.0, "throw")


# Contents spawn at the container's transform (weapon_prop.gd shatter()).
func _shatter() -> void:
	var f := _face()
	var cases := [["crate", &"nunchaku"], ["gold_pot", &"shuriken"], ["clay_pot", &"noodles"]]
	for case in cases:
		var trials: Array = []
		var containers: Array = []
		var half: float = {"crate": .35, "gold_pot": .235, "clay_pot": .209}[case[0]]
		var sites: Array = []
		for s in segs:
			var mid: Vector2 = (s[1] + s[2]) * .5
			sites.append([s[0], Vector2(mid.x, mid.y + half + .005)])
		sites.append(["left_wall", Vector2(-f + half + .005, 3.0)])
		sites.append(["right_wall", Vector2(f - half - .005, 3.0)])
		sites.append(["right_corner", Vector2(f - half - .005, half + .005)])
		var n := 0
		for site in sites:
			for ang in [0.0, PI / 2, PI, -PI / 2, -PI / 4, -3 * PI / 4]:
				var box: WeaponProp = ITEMS[StringName(case[0])].instantiate()
				box.contents = ITEMS[case[1]]
				box.position = Vector3(site[1].x, site[1].y, 0)
				box.rotation.z = ang
				var holder := Node3D.new()
				arena.add_child(holder)
				holder.add_child(box)
				box.shatter(100.0)
				var item: WeaponProp = holder.get_child(holder.get_child_count() - 1)
				var parts: Array = [item]
				if case[1] == &"nunchaku":
					parts = [item, item.get_node("Chain"), item.get_node("FreeHandle")]
				for p: RigidBody3D in parts:
					p.collision_mask &= ~(4 | 16 | 32 | 64)
				var trial := {kind = case[1], node = item, parts = parts, solid = false}
				trial["in"] = "%s shattered at %s angle=%.2f on %s" % [case[0], _v(box.position), ang, site[0]]
				trials.append(trial)
				containers.append(holder)
				n += 1
		# initial embedding counts as a crossing from the container centre
		for t in trials:
			t.start = t.node.global_position
		await _track(trials, 6.0, "shatter")
		for h in containers:
			if is_instance_valid(h):
				h.free()
		print("NOTE shatter %s %s cases=%d" % [stage_id, case[0], n])


# Synthetic: body released with its centre already below a surface or past a wall face.
func _embed() -> void:
	var trials: Array = []
	for kind: StringName in KINDS:
		for depth in [.05, .15, .3, .5]:
			for s in segs:
				var mid: Vector2 = (s[1] + s[2]) * .5
				var pos := Vector3(mid.x + .11, mid.y - depth, 0)
				var t := _make(kind, pos, 0.0, kind in BREAKABLE)
				t["in"] = "embed %s depth=%.2f at=%s" % [s[0], depth, _v(pos)]
				trials.append(t)
			for side in [-1, 1]:
				var pos := Vector3(side * (_face() + depth), 4.0, 0)
				var t := _make(kind, pos, 1.5708, kind in BREAKABLE)
				t["in"] = "embed wall depth=%.2f at=%s" % [depth, _v(pos)]
				trials.append(t)
	await _track(trials, 5.0, "embed")


func _fighter(x: float, y: float, facing: int) -> ActiveRagdollFighter:
	var actor: ActiveRagdollFighter = FIGHTER.instantiate()
	actor.position = Vector3(x, y + .02, 0)
	actor.facing = facing
	arena.add_child(actor)
	return actor


# A real fighter picks up, holds an aim for .6 s, then drops or throws.
func _release() -> void:
	var f := _face()
	var spots: Array = []
	for side in [-1, 1]:
		var u := _under(side * (f - .45), 1.0)
		if not u.is_empty():
			spots.append(["wall%d" % side, side * (f - .45), u[0], side])
	for s in segs:
		if not String(s[0]).contains("Bar") and s[2].x - s[1].x > 1.0:
			var mid: Vector2 = (s[1] + s[2]) * .5
			spots.append([s[0], mid.x, mid.y, 1])
			if s[3]:
				spots.append([s[0] + "_end", s[2].x - .3, s[2].y, 1])
	var aims := [Vector2.DOWN, Vector2(1, -1), Vector2(-1, -1), Vector2.RIGHT, Vector2.LEFT,
		Vector2(1, 1), Vector2(-1, 1), Vector2.UP]
	for kind: StringName in KINDS:
		var count := 0
		for spot in spots:
			for aim: Vector2 in aims:
				for mode_throw in [true, false]:
					var actor := _fighter(spot[1], spot[2], spot[3])
					for i in roundi(.5 * hz):
						await physics_frame
					var t := _make(kind, Vector3(spot[1], spot[2] + 1.2, 0), 0.0, kind in BREAKABLE, false)
					var node: RigidBody3D = t.node
					var managed: bool = kind in [&"ball", &"mfish"]
					if managed:
						node.freeze = true
					elif not node.pickup(actor):
						print("NOTE pickup refused %s %s" % [kind, spot[0]])
						node.free()
						actor.free()
						continue
					var a := aim.normalized()
					for i in roundi(.6 * hz):
						actor.set_aim(Vector2.ZERO if managed else a)
						if managed:
							node.global_position = actor.hand_position()
						else:
							actor.swing_prop(a, false)
						await physics_frame
					var from := node.global_position
					var v := Vector3.ZERO
					if managed:
						node.freeze = false
						if mode_throw:
							v = Vector3(a.x, a.y, 0) * 23.5 + Vector3.UP * 1.25 if kind == &"ball" \
									else Vector3(a.x, a.y, 0) * 14.6
						node.linear_velocity = v
					elif mode_throw:
						node.throw_prop(a)
						v = node.linear_velocity
					else:
						node.drop()
					actor.free()
					t["in"] = "release %s spot=%s(%.2f,%.2f) aim=%s %s from=%s v=%s" % [kind, spot[0], spot[1], spot[2],
							aim, "throw" if mode_throw else "drop", _v(from), _v(v)]
					# the hand itself may already be past a surface at release
					var past := ""
					if absf(from.x) > f:
						past = "released_past_wall"
					else:
						var floor_here := _under(from.x, 100.0 if String(spot[0]).begins_with("Floor") else spot[2] + .05)
						if not floor_here.is_empty() and from.y < floor_here[0] - .02:
							past = "released_below_" + floor_here[1]
					if past:
						var k := "%s %s %s" % [stage_id, kind, past]
						sums["rel:" + k] = sums.get("rel:" + k, 0) + 1
						if sums["rel:" + k] <= 3:
							print("REL %s | %s" % [k, t["in"]])
					await _track([t], 5.0, "release")
					count += 1
		print("NOTE release %s %s trials=%d" % [stage_id, kind, count])
	for k: String in sums:
		if k.begins_with("rel:" + stage_id):
			print("RELSUM %s n=%d" % [k, sums[k]])


func _new_match(id: String, mode_name: String) -> Node3D:
	var m: Node3D = load("res://scenes/matches/glade_match.tscn").instantiate()
	m.select_stage(load(STAGES[id]))
	m.mode_name = mode_name
	m.seconds = 900
	root.add_child(m)
	for i in roundi(.5 * hz):
		await physics_frame
	return m


func _wait(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame


func _group_props(m: Node) -> Array:
	var out: Array = []
	for p in get_nodes_in_group(WeaponProp.GROUP):
		if m.is_ancestor_of(p) and not p.is_queued_for_deletion():
			out.append(p)
	return out


# Real match at scale 1.7: what resets or frees lost objects.
func _match(id: String) -> void:
	stage_id = id
	sc = 1.7
	_surfaces_for(id)
	var f := _face()
	for mode_name in ["Dodgeball", "Capture the Fish"]:
		var m := await _new_match(id, mode_name)
		var prop: RigidBody3D = m.mode.prop
		print("MATCH %s %s origin=%s settled=%s mask=%d" % [id, mode_name, _v(m.mode.origin), _v(prop.global_position), prop.collision_mask])
		var spots := [["below_floor", Vector3(0, -2.0, 0)], ["past_wall_low", Vector3(f + 1.5, 2.0, 0)],
			["past_wall_high", Vector3(f + 1.5, 30.0, 0)], ["far_x", Vector3(16.0, 5.0, 0)],
			["on_wall_top", Vector3(WALL[id][0] * sc, _wall_top() + .5, 0)],
			["just_under_floor", Vector3(1.0, -.5, 0)]]
		for spot in spots:
			m.mode.reset_prop()
			await _wait(.3)
			prop.global_position = spot[1]
			prop.linear_velocity = Vector3.ZERO
			prop.angular_velocity = Vector3.ZERO
			await _wait(8.0)
			var p := prop.global_position
			print("MATCH %s %s %s placed=%s after8s=%s reset=%s" % [id, mode_name, spot[0], _v(spot[1]), _v(p),
					Vector2(p.x - m.mode.origin.x, p.y).distance_to(Vector2(0, p.y)) < 1.0 and p.y > -1.0 and p.y < 6.0])
		m.free()
		await _wait(.2)
	var m := await _new_match(id, "Deathmatch")
	await _wait(3.0)
	for p in _group_props(m):
		p.free()
	# one fallen pot: how long until the pickup director removes it
	var pot: WeaponProp = ITEMS[&"staff"].instantiate()
	pot.position = m.to_local(Vector3(f + 1.5, 2.0, 0))
	m.add_child(pot)
	var waited := 0.0
	var low := 0.0
	while is_instance_valid(pot) and waited < 40.0:
		low = pot.global_position.y
		await _wait(.25)
		waited += .25
		for fighter in m.fighters:
			fighter.health = 100
	print("MATCH %s fallen staff past wall: freed=%s after %.2fs last_y=%.1f" % [id, not is_instance_valid(pot), waited, low])
	# two props parked out of reach: does the director ever spawn again
	for p in _group_props(m):
		p.free()
	var parked: Array = []
	for side in [-1, 1]:
		var p: WeaponProp = ITEMS[&"staff"].instantiate()
		p.position = m.to_local(Vector3(side * WALL[id][0] * sc, _wall_top() + .3, 0))
		p.rotation.z = 0
		m.add_child(p)
		parked.append(p)
	var most := 0
	for i in 160:
		await _wait(.25)
		most = maxi(most, _group_props(m).size())
		for fighter in m.fighters:
			fighter.health = 100
	print("MATCH %s two staffs on wall tops 40s: alive=%s pos=%s %s max_group=%d" % [id,
			[is_instance_valid(parked[0]), is_instance_valid(parked[1])],
			_v(parked[0].global_position) if is_instance_valid(parked[0]) else "-",
			_v(parked[1].global_position) if is_instance_valid(parked[1]) else "-", most])
	m.free()
	await _wait(.2)


func _surfaces_for(id: String) -> void:
	stage_id = id
	stage = load(STAGES[id]).instantiate()
	_surfaces()
	stage.free()
