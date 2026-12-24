extends SceneTree
## Whale Restaurant dynamic bounds probe (audit only).
## ./play.sh --headless --fixed-fps 60|120 --script res://tools/bounds_probe_whale.gd -- group=NAME
## NAME: control, drops, slams, water, knock, walk, props. Optional lanes=N, only=ID, seed=N.
## Coordinates printed as L(x,y) are stage-local (world = local * 1.7).

const STAGE := preload("res://scenes/stages/whale_restaurant.tscn")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const H := 1.70
const SURF := {
	"Floor": [Vector2(111, 287), Vector2(506, 287)],
	"LeftShelf": [Vector2(10, 151), Vector2(87, 151)],
	"Balcony": [Vector2(259, 187), Vector2(383, 187)],
	"RightLower": [Vector2(463, 215), Vector2(532, 215)],
	"RightUpper": [Vector2(466, 112), Vector2(536, 112)],
	"RockCap": [Vector2(55, 255), Vector2(105, 255)],
	"WhaleRoof": [Vector2(212, 84), Vector2(260, 89), Vector2(308, 75), Vector2(355, 45), Vector2(403, 6)],
	"WhaleBack": [Vector2(149, -9), Vector2(259, -11), Vector2(324, 6), Vector2(364, 11), Vector2(401, -8)],
}

var hz := 60
var group := "drops"
var seed_base := 1224
var lane_count := 40
var only := -1
var lines := {}  # name -> world polyline
var lanes: Array = []
var rng := RandomNumberGenerator.new()
var tap := RescueTap.new()


class RescueTap extends Logger:
	var hits := {}  # fighter name -> [count, first message]

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[FALL_RESCUE]"):
			var who := message.get_slice("fighter=", 1).get_slice(" ", 0)
			if not hits.has(who):
				hits[who] = [0, message.strip_edges()]
			hits[who][0] += 1


func _initialize() -> void:
	OS.add_logger(tap)
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() != 2:
			continue
		match kv[0]:
			"group": group = kv[1]
			"lanes": lane_count = int(kv[1])
			"seed": seed_base = int(kv[1])
			"only": only = int(kv[1])
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = 60
	Engine.physics_ticks_per_second = hz
	for n in SURF:
		var pts: Array[Vector2] = []
		for p in SURF[n]:
			pts.append(Vector2(p.x - 320, 287 - p.y) / 38.0 * H)
		lines[n] = pts
	await physics_frame
	if group == "props":
		lane_count = mini(lane_count, 32)
	for i in lane_count:
		lanes.append(_make_lane())
	await physics_frame
	await physics_frame
	var start := Time.get_ticks_msec()
	print("[PROBE] group=%s hz=%d seed=%d lanes=%d" % [group, hz, seed_base, lane_count])
	match group:
		"control": await _control()
		"drops": await _drops()
		"slams": await _slams()
		"water": await _water()
		"knock": await _knock()
		"walk": await _walk()
		"props": await _props()
	print("[PROBE] done group=%s hz=%d wall=%.1fs" % [group, hz, (Time.get_ticks_msec() - start) / 1000.0])
	quit(0)


func _make_lane() -> Dictionary:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(2, 2)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var stage: Node3D = STAGE.instantiate()
	stage.scale = Vector3.ONE * H
	vp.add_child(stage)
	var lane := {"vp": vp, "stage": stage, "splashes": 0, "entries": {}}
	stage.child_entered_tree.connect(func(n: Node) -> void:
		if n is CPUParticles3D:
			lane.splashes += 1)
	return lane


# ---- geometry helpers ----

func _top(name: String, x: float) -> float:
	var p: Array = lines[name]
	if x < p[0].x or x > p[-1].x:
		return NAN
	for i in range(1, p.size()):
		if x <= p[i].x:
			return lerpf(p[i - 1].y, p[i].y, (x - p[i - 1].x) / (p[i].x - p[i - 1].x))
	return NAN


func _L(v: Vector3) -> String:
	return "L(%.3f,%.3f)" % [v.x / H, v.y / H]


func _xs(name: String, step := 0.25) -> Array:
	var p: Array = lines[name]
	var out := []
	var x: float = p[0].x + 0.02
	while x < p[-1].x - 0.02:
		out.append(x)
		x += step
	out.append(p[-1].x - 0.02)
	# seams and ends, both sides
	for v in p:
		for d in [-0.015, 0.0, 0.015]:
			out.append(v.x + d)
	return out


# ---- trial runner ----
# trial: {id, sole: Vector3 (world), state: stand|down|ko, vel: Vector3, act: String, secs: float}

func _batch(trials: Array) -> Array:
	var results := []
	var i := 0
	while i < trials.size():
		var chunk := trials.slice(i, i + lanes.size())
		results.append_array(await _chunk(chunk))
		i += lanes.size()
	return results


func _chunk(chunk: Array) -> Array:
	var live := []
	var secs := 0.0
	for k in chunk.size():
		var t: Dictionary = chunk[k]
		var lane: Dictionary = lanes[k]
		lane.splashes = 0
		var f: ActiveRagdollFighter = FIGHTER.instantiate()
		f.position = t.sole
		f.name = "T%d" % t.id
		tap.hits.erase(String(f.name))
		if t.has("face"):
			f.facing = t.face
		lane.vp.add_child(f)
		if t.state != "stand":
			f.receive_hit(f, 100 if t.state == "ko" else 1, Vector3.ZERO, false, false,
				ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
		var r := {"t": t, "f": f, "lane": lane, "cross": {}, "maxz": 0.0, "pen": 0.0,
			"cause": "", "dmg": 0, "hits": 0, "cause_y": 0.0, "prev": {}, "wet_ticks": 0,
			"first_wet": "", "nan": false, "wet_hip": -99.0, "cause_pos": "", "overlap": "", "embed": ""}
		if t.has("surf"):
			for s in lines:
				var y := _top(s, t.sole.x)
				if s != t.surf and not is_nan(y) and y > t.sole.y - 0.05 and y < t.sole.y + 1.75:
					r.overlap = s
		var rec := func(_src: ActiveRagdollFighter, amount: int) -> void:
			if r.t.state == "ko" and r.hits == 0 and r.tick_n < 0:
				return
			r.hits += 1
			r.dmg += amount
			if f.health <= 0 and r.cause == "":
				r.cause = "water" if r.lane.stage._wet.has(f.get_instance_id()) else "oob"
				r.cause_y = f.pelvis.global_position.y
				r.cause_pos = "%s v=(%.1f,%.1f)" % [_L(f.pelvis.global_position), f.pelvis.linear_velocity.x, f.pelvis.linear_velocity.y]
		r["tick_n"] = -1
		f.damaged_by.connect(rec)
		r["rec"] = rec
		live.append(r)
		secs = maxf(secs, t.secs)
	var warm: int = 60 if chunk[0].act == "sink" else 2
	for tick in warm:
		await physics_frame
	for r in live:
		var t: Dictionary = r.t
		if t.vel != Vector3.ZERO:
			match t.act:
				"hit":
					r.f.receive_hit(r.f, 10, t.vel, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
				"launch":
					r.f.receive_hit(r.f, 10, t.vel, false, false, ActiveRagdollFighter.HitTier.LAUNCH)
				"throw":
					r.f._take_throw(r.f, t.vel)
				_:
					for part: RigidBody3D in r.f.bodies.values():
						part.linear_velocity = t.vel
		if t.act == "sink":  # control: force a tunnelled pose
			for part: RigidBody3D in r.f.bodies.values():
				part.global_position += Vector3.DOWN * 1.3
				part.linear_velocity = Vector3.DOWN * 2.0
		if t.act == "dive":
			r.f.press(&"dive")
		for n in ["Pelvis", "Torso", "Head"]:
			r.prev[n] = r.f.bodies[n].global_position
	var total := roundi(secs * hz)
	for tick in total:
		for r in live:
			var t: Dictionary = r.t
			if t.has("move"):
				r.f.set_move(t.move, t.get("run", false))
			if t.has("jump_at") and tick == roundi(t.jump_at * hz):
				r.f.press(&"jump")
		await physics_frame
		for r in live:
			r.tick_n = tick
			_observe(r, tick)
	var out := []
	for r in live:
		out.append(_finish(r))
		r.f.damaged_by.disconnect(r.rec)
		r.rec = null
		r.f.queue_free()
		r.f = null
		for c in r.lane.stage.get_children():
			if c is CPUParticles3D:
				c.queue_free()
	await physics_frame
	await physics_frame
	await physics_frame
	return out


func _observe(r: Dictionary, tick: int) -> void:
	var f: ActiveRagdollFighter = r.f
	for n in ["Pelvis", "Torso", "Head"]:
		var b: RigidBody3D = f.bodies[n]
		var p := b.global_position
		if not p.is_finite():
			r.nan = true
			return
		var q: Vector3 = r.prev[n]
		for s in lines:
			var y := _top(s, p.x)
			if is_nan(y) or is_nan(_top(s, p.x - 0.05)) or is_nan(_top(s, p.x + 0.05)):
				continue
			var py := _top(s, q.x)
			if not is_nan(py) and q.y >= py and p.y < y - 0.05:
				var key: String = s + ":" + n
				if not r.cross.has(key):
					r.cross[key] = "%s t=%.2f at %s vy=%.1f" % [key, float(tick) / hz, _L(p), b.linear_velocity.y]
		r.prev[n] = p
	for b: RigidBody3D in f.bodies.values():
		var p := b.global_position
		r.maxz = maxf(r.maxz, absf(p.z))
		var shape := (b.get_child(0) as CollisionShape3D).shape as CapsuleShape3D
		var low := p.y - absf(b.global_basis.y.y) * (shape.height * 0.5 - shape.radius) - shape.radius
		var top := _top("Floor", p.x)
		if not is_nan(top) and p.y > -0.68:
			r.pen = maxf(r.pen, top - low)
	if r.lane.stage._wet.has(f.get_instance_id()):
		r.wet_ticks += 1
		if r.first_wet == "":
			r.wet_hip = f.pelvis.global_position.y
			r.first_wet = "t=%.2f pelvis %s" % [float(tick) / hz, _L(f.pelvis.global_position)]


func _finish(r: Dictionary) -> Dictionary:
	var f: ActiveRagdollFighter = r.f
	var p := f.pelvis.global_position
	var v := f.pelvis.linear_velocity
	var on := ""
	for s in lines:
		var lo: float = lines[s][0].x
		var hi: float = lines[s][-1].x
		if p.x > lo - 0.9 and p.x < hi + 0.9:
			var y := _top(s, clampf(p.x, lo, hi))
			if p.y - y > -0.15 and p.y - y < 1.45:
				on = s
	var under := false
	var lowest_on_floor := 99.0
	for b: RigidBody3D in f.bodies.values():
		var bp := b.global_position
		if not is_nan(_top("Floor", bp.x)) and absf(bp.x) < 8.0:
			lowest_on_floor = minf(lowest_on_floor, bp.y)
		if not is_nan(_top("Floor", bp.x)) and bp.y < -0.25 and bp.y > -3.0:
			under = true
	r.merge({"end": p, "vel": v, "on": on, "health": f.health, "under": under,
		"splashes": r.lane.splashes, "down": f.knocked_down,
		"rescue": tap.hits.get(String(f.name), [0, ""])}, true)
	for n in ["Pelvis", "Torso", "Head"]:
		var b: RigidBody3D = f.bodies[n]
		var bp := b.global_position
		for s in lines:
			var y := _top(s, bp.x)
			if is_nan(y) or is_nan(_top(s, bp.x - 0.05)) or is_nan(_top(s, bp.x + 0.05)):
				continue
			if bp.y < y - 0.05 and bp.y > y - (0.68 if s == "Floor" else 0.6) and b.linear_velocity.length() < 0.5:
				r.embed = "%s:%s at %s" % [s, n, _L(bp)]
	return r


func _desc(r: Dictionary) -> String:
	var t: Dictionary = r.t
	return "#%d sole=%s %s vel=(%.1f,%.1f) %s end=%s v=%.1f on=%s hp=%d cause=%s splash=%d" % [
		t.id, _L(t.sole), t.state, t.vel.x, t.vel.y, t.act, _L(r.end), r.vel.length(),
		r.on if r.on != "" else "-", r.health, r.cause if r.cause != "" else "-", r.splashes] \
		+ (" ko_at=" + r.cause_pos if r.cause != "" else "") + (" SPAWN_OVERLAP=" + r.overlap if r.overlap != "" else "")


# Generic verdicts shared by all fighter groups.
func _report(label: String, results: Array, verbose_limit := 6) -> void:
	var bins := {}
	var causes := {}
	var maxz := 0.0
	var maxpen := 0.0
	var penworst := ""
	var splashes := {}
	for r in results:
		maxz = maxf(maxz, r.maxz)
		if r.pen > maxpen:
			maxpen = r.pen
			penworst = _desc(r)
		causes[r.cause] = causes.get(r.cause, 0) + 1
		if r.splashes > 0:
			splashes[r.splashes] = splashes.get(r.splashes, 0) + 1
		var tags := []
		for key in r.cross:
			var s: String = key.get_slice(":", 0)
			var part: String = key.get_slice(":", 1)
			tags.append(["CROSS " + s + " " + r.t.state, r.cross[key] + " | " + _desc(r)])
		var ov := " (spawn_overlap)" if r.overlap != "" else ""
		for i in tags.size():
			tags[i][0] += ov
		if r.rescue[0] > 0:
			tags.append(["RESCUE " + r.t.state + ov, "x%d %s | %s" % [r.rescue[0], r.rescue[1], _desc(r)]])
		if r.embed != "":
			tags.append(["EMBEDDED_AT_END " + r.embed.get_slice(":", 0) + ov, r.embed + " | " + _desc(r)])
		if r.cause == "oob":
			tags.append(["KO_BY_KILL_PLANE_NOT_WATER", _desc(r)])
		if r.health > 0 and r.down and r.t.secs >= 5.0:
			tags.append(["ALIVE_STILL_DOWN_AT_END", _desc(r)])
		if r.under:
			tags.append(["UNDER_FLOOR_END", _desc(r)])
		if r.health > 0 and (r.on == "" or r.end.y < -0.5 or (r.end.y < -0.2 and r.wet_ticks > 0)):
			tags.append(["ALIVE_OFF_SURFACE", _desc(r)])
		if r.health > 0 and r.wet_ticks > 0:
			tags.append(["ALIVE_WET", _desc(r)])
		if r.hits > 1 and r.cause == "water" and r.dmg > 110:
			tags.append(["MULTI_DAMAGE", _desc(r)])
		if r.cause == "water" and r.splashes > 1:
			tags.append(["MULTI_SPLASH", "%s | first wet %s" % [_desc(r), r.first_wet]])
		if r.nan:
			tags.append(["NAN", _desc(r)])
		var seen := {}
		for tag in tags:
			if seen.has(tag[0]):
				continue
			seen[tag[0]] = true
			if not bins.has(tag[0]):
				bins[tag[0]] = []
			bins[tag[0]].append(tag[1])
	print("[%s] trials=%d causes=%s splash_hist=%s max|z|=%.4f max_floor_pen=%.3fm" % [
		label, results.size(), causes, splashes, maxz, maxpen])
	if penworst != "":
		print("  worst_pen: ", penworst)
	for tag in bins:
		var list: Array = bins[tag]
		print("  %s count=%d/%d" % [tag, list.size(), results.size()])
		var step := maxi(1, list.size() / verbose_limit)
		for i in range(0, list.size(), step).slice(0, verbose_limit):
			print("     ", list[i])


func _trial(id: int, sole: Vector3, state: String, vel := Vector3.ZERO, act := "set", secs := 2.0, surf := "") -> Dictionary:
	return {"id": id, "sole": sole, "state": state, "vel": vel, "act": act, "secs": secs} if surf == "" else {"id": id, "sole": sole, "state": state, "vel": vel, "act": act, "secs": secs, "surf": surf}


func _filtered(trials: Array) -> Array:
	if only >= 0:
		return trials.filter(func(t: Dictionary) -> bool: return t.id == only)
	return trials


# ---- groups ----

func _control() -> void:
	var trials := [
		_trial(0, Vector3(0, 0.5, 0), "stand"), _trial(1, Vector3(0, 0.5, 0), "down"),
		_trial(2, Vector3(0, 4.5 + 0.5, 0), "stand"), _trial(3, Vector3(0, 4.5 + 0.5, 0), "down"),
		_trial(4, Vector3(0, 0.5, 0), "down", Vector3(0, -30, 0)),
	]
	_report("CONTROL intact", await _batch(trials))
	_report("CONTROL sunk 1.3 m under dock (MUST show CROSS or RESCUE)",
		await _batch([_trial(10, Vector3(0, 0.05, 0), "stand", Vector3(0, -1, 0), "sink")]))
	_report("CONTROL off dock (MUST die by water, splash=1)",
		await _batch([_trial(11, Vector3(10.5, 0.5, 0), "stand", Vector3.ZERO, "set", 3.0)]))
	for lane in lanes:
		for name in ["Floor", "Balcony"]:
			var body: StaticBody3D = lane.stage.get_node(name)
			body.collision_layer = 0
			var slab := body.get_node_or_null("SolidSlab") as StaticBody3D
			if slab:
				slab.collision_layer = 0
	_report("CONTROL floor+balcony disabled (MUST show CROSS)", await _batch(trials))
	var prop: WeaponProp = load("res://scenes/props/crate.tscn").instantiate()
	prop.position = Vector3(0, 1.5, 0)
	lanes[0].vp.add_child(prop)
	for i in hz:
		await physics_frame
	print("[CONTROL prop, floor disabled] crate end=%s (MUST be below dock)" % _L(prop.global_position))
	prop.queue_free()


func _drops() -> void:
	rng.seed = seed_base
	var id := 0
	for name in lines:
		var trials := []
		for x in _xs(name):
			var y := _top(name, clampf(x, lines[name][0].x, lines[name][-1].x))
			for h in [0.05, 1.5, 4.0]:
				for state in ["stand", "down", "ko"]:
					trials.append(_trial(id, Vector3(x, y + h, 0), state, Vector3.ZERO, "set",
						2.0 if h < 4.0 else 2.2, name))
					id += 1
		_report("DROP " + name, await _batch(_filtered(trials)), 5)


func _slams() -> void:
	rng.seed = seed_base
	var id := 0
	for name in lines:
		var p: Array = lines[name]
		var xs := [p[0].x + 0.1, p[0].x + 0.5, (p[0].x + p[-1].x) * 0.5, p[-1].x - 0.5, p[-1].x - 0.1]
		for i in range(1, p.size() - 1):
			xs.append(p[i].x)
		var trials := []
		for x in xs:
			for speed in [17.0, 28.0, 42.0, 60.0]:
				for state in ["stand", "down", "ko"]:
					for vx in [0.0, 8.0, -8.0]:
						var h: float = [2.0, 2.7, 3.5][rng.randi() % 3] + rng.randf() * 0.2
						var y := _top(name, clampf(x, p[0].x, p[-1].x))
						var jitter := rng.randf_range(-0.03, 0.03)
						var lead: float = vx * h / speed
						trials.append(_trial(id, Vector3(x + jitter - lead, y + h, 0), state,
							Vector3(vx, -speed, 0), "set", 1.6, name))
						id += 1
			# real paths: downward throw and airborne dive
			for ang in [-90.0, -60.0, -35.0]:
				var d := Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0)
				trials.append(_trial(id, Vector3(x - d.x * 1.5, _top(name, x) + 2.2, 0), "stand", d * 12.79, "throw", 2.0))
				id += 1
			trials.append(_trial(id, Vector3(x, _top(name, x) + 3.5, 0), "stand", Vector3.ZERO, "dive", 2.0))
			id += 1
		_report("SLAM " + name, await _batch(_filtered(trials)), 5)


func _water() -> void:
	rng.seed = seed_base
	var id := 0
	var trials := []
	var x := -9.4
	while x <= 9.401:
		if x < -5.5 or x > 4.89:
			for case in [[0.3, 0.0], [3.0, 0.0], [2.0, -42.0], [2.0, -60.0]]:
				for state in ["stand", "down"]:
					trials.append(_trial(id, Vector3(x * H + rng.randf_range(-0.05, 0.05), case[0], 0), state,
						Vector3(0, case[1], 0), "set", 4.0))
					id += 1
		x += 0.2
	var res := await _batch(_filtered(trials))
	var miss := res.filter(func(r: Dictionary) -> bool: return r.splashes == 0 and r.cause != "oob" and r.on == "")
	var oob_first := res.filter(func(r: Dictionary) -> bool: return r.cause == "oob")
	var dry := res.filter(func(r: Dictionary) -> bool: return r.wet_ticks == 0)
	_report("WATER offdock", res, 6)
	print("  missed_water=%d oob_before_water=%d never_wet=%d" % [miss.size(), oob_first.size(), dry.size()])
	for r in (miss + oob_first + dry).slice(0, 8):
		print("     ", _desc(r))
	# dock edges: standing and lying right on the lips
	var edge := []
	for lip in [[-5.5, -1], [4.89, 1]]:
		for inset in [-0.1, -0.03, 0.0, 0.03, 0.08, 0.15, 0.25, 0.4, 0.6]:
			for state in ["stand", "down", "ko"]:
				for face in [1, -1]:
					var t := _trial(id, Vector3((lip[0] - lip[1] * inset) * H, 0.02, 0), state, Vector3.ZERO, "set", 5.0)
					t.face = face
					t.inset = inset
					edge.append(t)
					id += 1
	res = await _batch(_filtered(edge))
	_report("WATER dock-edge", res, 6)
	var high := res.filter(func(r: Dictionary) -> bool: return r.wet_ticks > 0 and r.wet_hip > -0.3)
	print("  WET_WITH_HIP_ABOVE_DECK count=%d/%d" % [high.size(), res.size()])
	for r in high.slice(0, 8):
		print("     inset=%.2f hip_y=%.2f first_wet %s | %s" % [r.t.inset, r.wet_hip, r.first_wet, _desc(r)])
	var table := {}
	for r in res:
		var k := "inset=%.2f %s" % [r.t.inset, r.t.state]
		if not table.has(k):
			table[k] = [0, 0, ""]
		table[k][1] += 1
		if r.splashes > 0:
			table[k][0] += 1
			if r.t.inset >= 0.0 and table[k][2] == "":
				table[k][2] = "first wet %s | %s" % [r.first_wet, _desc(r)]
	for k in table:
		if table[k][0] > 0 or k.begins_with("inset=0.00"):
			print("  %s wet=%d/%d %s" % [k, table[k][0], table[k][1], table[k][2]])
	# launched off both ends: every one must end in water, not on a kill plane
	var fly := []
	for lip in [[-5.5, -1], [4.89, 1]]:
		for back in [0.1, 0.5, 1.5, 3.0]:
			for vx in [8.0, 12.0, 17.0, 24.0, 34.0, 48.0, 60.0]:
				for vy in [-20.0, -5.0, 0.0, 5.0, 12.0, 17.0, 34.0]:
					for act in ["launch", "set"]:
						var t := _trial(id, Vector3(lip[0] * H - lip[1] * back, 0.05 if vy > -5.0 else 1.5, 0),
							"down" if act == "set" else "stand", Vector3(lip[1] * vx, vy, 0), act, 6.0)
						t.speed = Vector2(vx, vy).length()
						fly.append(t)
						id += 1
	res = await _batch(_filtered(fly))
	_report("WATER launched off ends <=18m/s", res.filter(func(r: Dictionary) -> bool: return r.t.speed <= 18.0), 4)
	_report("WATER launched off ends >18m/s", res.filter(func(r: Dictionary) -> bool: return r.t.speed > 18.0), 4)
	# under the solid dock: must die, never survive
	var below := []
	x = -5.4
	while x <= 4.81:
		for y in [-2.0, -2.6, -3.0]:
			below.append(_trial(id, Vector3(x * H, y, 0), "stand", Vector3.ZERO, "set", 2.0))
			id += 1
		x += 0.5
	_report("WATER under-dock spawn", await _batch(_filtered(below)), 4)
	# upward into the dock underside from the water
	var up := []
	x = -5.3
	while x <= 4.7:
		for vy in [20.0, 42.0]:
			up.append(_trial(id, Vector3(x * H, -3.0, 0), "stand", Vector3(0, vy, 0), "set", 2.0))
			id += 1
		x += 1.0
	_report("WATER under-dock upward", await _batch(_filtered(up)), 4)


func _knock() -> void:
	rng.seed = seed_base
	var id := 0
	var trials := []
	var origins := [["Floor", -5.2], ["Floor", -2.5], ["Floor", 0.0], ["Floor", 2.5], ["Floor", 4.6],
		["LeftShelf", -7.1], ["Balcony", 0.0], ["RightLower", 4.7], ["RightUpper", 4.7],
		["WhaleRoof", 0.0], ["WhaleBack", -1.0], ["RockCap", -6.3]]
	for o in origins:
		var x: float = o[1] * H
		var y := _top(o[0], x)
		for ang in [0.0, 22.5, 45.0, 67.5, 85.0, 90.0, 95.0, 112.5, 135.0, 157.5, 180.0, 225.0, 270.0, 315.0]:
			for speed in [10.0, 21.5, 30.0, 45.0]:
				var a: float = deg_to_rad(ang + rng.randf_range(-3, 3))
				var v: Vector3 = Vector3(cos(a), sin(a), 0) * float(speed)
				var act: String = ["launch", "hit", "set"][id % 3]
				var state := "down" if act == "set" else "stand"
				trials.append(_trial(id, Vector3(x, y + 0.05, 0), state, v, act, 7.0))
				id += 1
	for chunk in range(0, trials.size(), 168):
		var part := _filtered(trials.slice(chunk, chunk + 168))
		if part.is_empty():
			continue
		var res := await _batch(part)
		_report("KNOCK %d-%d" % [chunk, chunk + 167], res, 4)
		for r in res:
			if r.health > 0 and r.vel.length() > 2.0:
				print("     STILL_MOVING_ALIVE ", _desc(r))
				break


func _walk() -> void:
	var id := 0
	var trials := []
	for name in lines:
		var p: Array = lines[name]
		var width: float = p[-1].x - p[0].x
		for dir in [1.0, -1.0]:
			for run in [false, true]:
				for jump in [-1.0, 0.3, 0.8]:
					var x: float = p[0].x + 0.3 if dir > 0 else p[-1].x - 0.3
					var t := _trial(id, Vector3(x, _top(name, x) + 0.05, 0), "stand", Vector3.ZERO, "set",
						width / (6.8 if run else 3.8) + 3.0)
					t.move = dir
					t.run = run
					t.face = int(dir)
					if jump > 0:
						t.jump_at = jump
					trials.append(t)
					id += 1
		if name != "WhaleBack":
			continue
	trials.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.secs < b.secs)
	_report("WALK/SPRINT/JUMP all surfaces", await _batch(_filtered(trials)), 8)


func _props() -> void:
	rng.seed = seed_base
	var kinds := ["crate", "clay_pot", "gold_pot", "staff", "nunchaku", "fish", "noodles", "shuriken"]
	var scenes := {}
	for k in kinds:
		scenes[k] = load("res://scenes/props/%s.tscn" % k)
	var id := 0
	var trials := []
	for name in lines:
		var p: Array = lines[name]
		var xs := [p[0].x + 0.35, (p[0].x + p[-1].x) * 0.5, p[-1].x - 0.35]
		for i in range(1, p.size() - 1):
			xs.append(p[i].x)
		for k in kinds:
			for x in xs:
				for speed in [0.0, 17.0, 32.0, 47.0, 60.0]:
					trials.append({"id": id, "kind": k, "surf": name,
						"pos": Vector3(x + rng.randf_range(-.03, .03), _top(name, x) + rng.randf_range(1.6, 2.2), 0),
						"vel": Vector3(rng.randf_range(-2, 2), -speed, 0), "rot": rng.randf_range(-PI, PI),
						"spin": rng.randf_range(-8, 8), "secs": 1.6})
					id += 1
	# off the dock and off the stage
	for k in kinds:
		for x in [-9.0, -6.0, 5.4, 8.0, 0.0]:
			for v in [Vector3(0, -2, 0), Vector3(-30, 10, 0), Vector3(30, 10, 0), Vector3(0, 30, 0), Vector3(0, -60, 0)]:
				trials.append({"id": id, "kind": k, "surf": "throw", "pos": Vector3(x * H, 1.5, 0),
					"vel": v, "rot": 0.0, "spin": 5.0, "secs": 5.0})
				id += 1
	trials = _filtered(trials)
	trials.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.secs < b.secs if a.secs != b.secs else a.id < b.id)
	var bins := {}
	var stats := {}
	var i := 0
	var maxz := 0.0
	while i < trials.size():
		var chunk := trials.slice(i, i + lanes.size())
		i += lanes.size()
		var live := []
		var secs := 0.0
		for n in chunk.size():
			var t: Dictionary = chunk[n]
			lanes[n].splashes = 0
			var prop: WeaponProp = scenes[t.kind].instantiate()
			prop.position = t.pos
			prop.rotation.z = t.rot
			lanes[n].vp.add_child(prop)
			var parts: Array = [prop]
			if t.kind == "nunchaku":
				parts.append_array([prop.get_node("Chain"), prop.get_node("FreeHandle")])
			for part: RigidBody3D in parts:
				part.linear_velocity = t.vel
				part.angular_velocity.z = t.spin
				prop._speeds[part] = t.vel
			var r := {"t": t, "prop": prop, "lane": lanes[n], "last": t.pos, "prev": t.pos, "cross": "",
				"wet": false, "broke": false, "z": 0.0, "splash": 0}
			prop.shattered.connect(func(_a, _b) -> void: r.broke = true)
			live.append(r)
			secs = maxf(secs, t.secs)
		for tick in roundi(secs * hz):
			await physics_frame
			for r in live:
				if not is_instance_valid(r.prop):
					continue
				var p: Vector3 = r.prop.global_position
				r.last = p
				r.z = maxf(r.z, absf(p.z))
				for s in lines:
					var y := _top(s, p.x)
					var py := _top(s, r.prev.x)
					if is_nan(y) or is_nan(py) or is_nan(_top(s, p.x - .08)) or is_nan(_top(s, p.x + .08)):
						continue
					if r.prev.y >= py and p.y < y - 0.08 and r.cross == "":
						r.cross = "%s t=%.2f at %s vy=%.1f" % [s, float(tick) / hz, _L(p), r.prop.linear_velocity.y]
				if r.lane.stage._wet.has(r.prop.get_instance_id()):
					r.wet = true
				r.prev = p
		for r in live:
			var t: Dictionary = r.t
			maxz = maxf(maxz, r.z)
			var valid := is_instance_valid(r.prop)
			var d := "#%d %s %s start=%s vel=(%.1f,%.1f) end=%s valid=%s broke=%s wet=%s splash=%d" % [
				t.id, t.kind, t.surf, _L(t.pos), t.vel.x, t.vel.y, _L(r.last), valid, r.broke, r.wet, r.lane.splashes]
			var tags := []
			if r.cross != "":
				var key := "CROSS %s %s%s" % [r.cross.get_slice(" ", 0), t.kind, "" if absf(t.vel.y) > 17 else " (<=17m/s)"]
				tags.append([key, r.cross + " | " + d])
			if t.surf == "throw":
				var st: String = "wet" if r.wet else ("broke" if r.broke else ("gone" if not valid else ("below_water" if r.last.y < -3 else "resting/other")))
				stats[st] = stats.get(st, 0) + 1
				if valid and r.wet:
					tags.append(["PROP_WET_STILL_ALIVE %s" % ("floating" if r.last.y > -2.5 else "sunk_or_falling"), d])
				elif valid and r.last.y < -3:
					tags.append(["PROP_FALLING_FOREVER", d])
				if r.lane.splashes > 1:
					tags.append(["PROP_MULTI_SPLASH", d])
			if valid and r.prop.linear_velocity.length() < 0.5:
				for s in lines:
					var y := _top(s, r.last.x)
					if not (is_nan(y) or is_nan(_top(s, r.last.x - .08)) or is_nan(_top(s, r.last.x + .08))) \
							and r.last.y < y - 0.08 and r.last.y > y - 0.6:
						tags.append(["PROP_EMBEDDED %s %s" % [s, t.kind], d])
			if t.surf != "throw" and valid and r.last.y < -0.5:
				tags.append(["ENDED_BELOW_DOCK", d])
			for tag in tags:
				if not bins.has(tag[0]):
					bins[tag[0]] = []
				bins[tag[0]].append(tag[1])
			if valid:
				r.prop.queue_free()
			for c in r.lane.vp.get_children():
				if c != r.lane.stage and c != r.prop:
					c.queue_free()
			for c in r.lane.stage.get_children():
				if c is CPUParticles3D:
					c.queue_free()
		await physics_frame
		await physics_frame
		await physics_frame
	print("[PROPS] trials=%d max|z|=%.5f offstage=%s" % [trials.size(), maxz, stats])
	var keys := bins.keys()
	keys.sort()
	for tag in keys:
		var list: Array = bins[tag]
		print("  %s count=%d" % [tag, list.size()])
		for j in mini(2, list.size()):
			print("     ", list[j * (list.size() - 1)])
