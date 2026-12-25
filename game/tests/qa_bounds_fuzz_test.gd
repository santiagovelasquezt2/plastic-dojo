extends SceneTree
## QA bounds fuzz (internal consistency only). For every stage, drop and throw
## fighters and rigid props at a deterministic grid of positions/velocities and
## assert: no limb/prop centre crosses solid geometry (swept ray prev->cur on the
## world layer, plus downward crossings of one-way decks), no NaN/inf positions,
## open columns lead to a kill height, and no standable surface sits inside a
## kill region. Run at 60 and 120 Hz:
##   ./play.sh --headless --fixed-fps 60 --script res://tests/qa_bounds_fuzz_test.gd
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const ALL_STAGES := ["glade", "staring_forest", "village", "windmill",
	"whale_restaurant", "lion_temple", "ninja_hideout", "city_park"]
const PROPS := ["crate", "clay_pot", "fish", "staff"]
const MODE_KILL_Y := -2.0 * H  # mode_base.gd ring-out height (world)
const SITE_STEP := 0.55 * H
# [downward speed, spin, knocked_down, sideways speed]
const CONFIGS := [[12.0, 0.0, false, 0.0], [22.0, 14.0, true, 0.0],
	[30.0, -26.0, true, 6.0], [26.0, 0.0, true, -12.0]]

var hz := 60
var stage: Node3D
var label := ""
var assertions := 0
var failures := 0
var _prev := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[QA_BOUNDS] FAIL %d Hz %s: %s" % [hz, label, msg])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(q)


func _load(name: String) -> void:
	label = name
	stage = load("res://scenes/stages/%s.tscn" % name).instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(3)


func _unload() -> void:
	stage.free()
	await physics_frame


## Highest standable surface per column: [x, y, collider, mask_hit]
func _sites() -> Array:
	var out := []
	var reach: float = stage.kill_x * H
	var x := -reach + 0.2
	var top := 14.0
	while x < reach:
		var hit := _ray(Vector3(x, top, 0), Vector3(x, -12.0, 0), 3)
		if not hit.is_empty() and hit.normal.y > 0.7 and hit.position.y > -1.0 \
				and _clear_of_walls(x, hit.position.y):
			out.append([x, hit.position.y, hit.collider])
		x += SITE_STEP
	return out


func _open_columns() -> Array:
	var out := []
	var reach: float = stage.kill_x * H
	var x := -reach + 0.2
	while x < reach:
		# A ray that starts inside a wall reports nothing. That column is solid.
		var inside := PhysicsPointQueryParameters3D.new()
		inside.position = Vector3(x, 14.0, 0)
		inside.collision_mask = 1
		if _ray(Vector3(x, 14.0, 0), Vector3(x, -12.0, 0), 3).is_empty() \
				and root.world_3d.direct_space_state.intersect_point(inside, 1).is_empty():
			out.append(x)
		x += SITE_STEP
	return out


func _static_audit() -> void:
	var reach: float = stage.kill_x * H
	_check(is_finite(stage.kill_x) and is_finite(stage.kill_y) and stage.kill_y < 0.0, "kill extents sane")
	var standable := 0
	# Standable surfaces must not lie in a kill region (instant KO while standing).
	var x := -reach - 4.0
	while x < reach + 4.0:
		var hit := _ray(Vector3(x, 14.0, 0), Vector3(x, -12.0, 0), 1)
		if not hit.is_empty() and hit.normal.y > 0.7:
			standable += 1
			var inside := absf(x) <= reach
			_check(inside, "standable floor beyond kill_x at x=%.2f (kill_x=%.2f m)" % [x, reach])
			_check(hit.position.y > MODE_KILL_Y + 0.4 and hit.position.y > stage.kill_y * H + 0.4,
				"floor y=%.2f at x=%.2f below kill height" % [hit.position.y, x])
		x += 0.1
	_check(standable > 20, "floor scan found geometry (%d)" % standable)
	# Anything past +-kill_x must be killable: either a wall seals the lane or the
	# stage kills on |x| > kill_x. Both are guaranteed if open columns exist at the
	# edge (checked dynamically) or a wall ray hits.
	for side in [-1.0, 1.0]:
		var wall := _ray(Vector3(0, 1.0, 0), Vector3(side * (reach + 6.0), 1.0, 0), 1)
		if not wall.is_empty():
			_check(absf(wall.position.x) <= reach + 0.01 + 0.0, "wall sits inside kill_x (x=%.2f)" % wall.position.x)


## Penetration depth of point p into any layer-1 solid (0 when outside), from
## back-face exits of six short rays.
func _depth(p: Vector3) -> float:
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = p
	pq.collision_mask = 1
	if root.world_3d.direct_space_state.intersect_point(pq, 1).is_empty():
		return 0.0
	var best := INF
	for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
		var q := PhysicsRayQueryParameters3D.create(p, p + d * 0.6, 1)
		q.hit_back_faces = true
		q.hit_from_inside = false
		var hit := root.world_3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, p.distance_to(hit.position))
	return 0.0 if best == INF else maxf(best, 0.001)


## Tunnelling rule (same spirit as tools/fall_matrix_probe.gd): a swept centre
## crossing a solid by more than PEN metres opens an episode; the episode fails
## only if the centre is still on the wrong side after PERSIST seconds (a limb
## that is pushed back out by contact is contact softness, not a fall-through).
## Returns a failure string or "".
const PEN := 0.06
const PERSIST := 0.05


func _sweep(body: Node3D, tag: String, deck_mask: bool) -> String:
	var p := body.global_position
	if not p.is_finite():
		return "%s NaN/inf position" % tag
	var key := body.get_instance_id()
	var st: Dictionary = _prev.get(key, {"p": p, "ep": 0, "mask": 0})
	var a: Vector3 = st.p
	if a.distance_to(p) > 1e-4:
		var hit := _ray(a, p, 1)
		if not hit.is_empty() and hit.position.y > -1.0 and p.distance_to(hit.position) > PEN:
			if st.ep == 0:
				st.first = "%s crossed world solid prev=%s cur=%s hit=%s collider=%s" % [tag, a, p, hit.position, hit.collider.name]
			st.ep += 1
			st.mask = 1
		elif deck_mask and a.y > p.y:
			hit = _ray(a, p, 2)
			if not hit.is_empty() and not _near_deck_end(hit) and p.distance_to(hit.position) > PEN:
				if st.ep == 0:
					st.first = "%s crossed deck down prev=%s cur=%s hit=%s collider=%s" % [tag, a, p, hit.position, hit.collider.name]
				st.ep += 1
				st.mask = 2
	var bad := ""
	if st.ep > 0:
		# Still wrong side? World: centre inside the solid by > PEN. Deck: a deck
		# top lies within 0.5 m above the centre in the same column.
		var wrong := false
		if st.mask == 1:
			wrong = _depth(p) > PEN
		else:
			var h := _ray(p + Vector3.UP * 0.5, p, 2)
			wrong = not h.is_empty() and p.y < h.position.y - PEN
		if wrong:
			st.ep += 1
			if st.ep > 1 + ceili(PERSIST * hz):
				bad = st.first
				st.ep = 0
		else:
			st.ep = 0
	_prev[key] = st
	_prev[key].p = p
	if bad == "" and _depth(p) > 0.25 and p.y > -1.0:
		bad = "%s centre %.2f m deep inside world solid at %s" % [tag, _depth(p), p]
	return bad


## A centre skimming within 12 cm of a deck's free end is leaving the deck, not
## tunnelling through its face.
func _near_deck_end(hit: Dictionary) -> bool:
	var deck: Node = hit.collider
	if deck.get_child_count() == 0 or not deck.get_child(0) is CollisionShape3D:
		return false
	var shape := (deck.get_child(0) as CollisionShape3D).shape
	if not shape is ConcavePolygonShape3D:
		return false
	var lo := INF
	var hi := -INF
	for v in shape.get_faces():
		var gx: float = (deck.get_child(0) as CollisionShape3D).to_global(v).x
		lo = minf(lo, gx)
		hi = maxf(hi, gx)
	return hit.position.x < lo + 0.12 or hit.position.x > hi - 0.12


## True when the spawn volume around (x, y) is not touching vertical solids.
func _clear_of_walls(x: float, y: float) -> bool:
	for dy in [0.3, 0.9, 1.5, 2.0]:
		for dx in [-0.8, 0.8]:
			if not _ray(Vector3(x, y + dy, 0), Vector3(x + dx, y + dy, 0), 1).is_empty():
				return false
	return true


func _drop_fighter(x: float, y: float, cfg: Array, tag: String, ticks: int, expect_kill: bool) -> Dictionary:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(x, y, 0)
	root.add_child(f)
	f.knocked_down = cfg[2]
	f._down_time = 1.0 if cfg[2] else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * cfg[1]
		limb.linear_velocity = Vector3(cfg[3], -cfg[0], 0) + (Vector3.BACK * cfg[1]).cross(limb.global_position - com)
	_prev.clear()
	var report := {"bad": "", "min_y": INF, "dead": false, "reached": false}
	for _t in ticks:
		await physics_frame
		if not is_instance_valid(f):
			break
		for limb: RigidBody3D in f.bodies.values():
			var msg := _sweep(limb, "%s %s" % [tag, limb.name], true)
			if msg != "" and report.bad == "":
				report.bad = msg
		var py: float = f.pelvis.global_position.y
		report.min_y = minf(report.min_y, py)
		if f.health <= 0:
			report.dead = true
		if py < MODE_KILL_Y or report.dead:
			report.reached = true
			if expect_kill:
				break
	report.final_y = f.pelvis.global_position.y
	report.health = f.health
	f.free()
	await physics_frame
	return report


func _fuzz_fighters() -> void:
	var sites := _sites()
	_check(sites.size() >= 6, "enough drop sites (%d)" % sites.size())
	var i := 0
	for s in sites:
		var cfg: Array = CONFIGS[i % CONFIGS.size()]
		var cfg2: Array = CONFIGS[(i + 2) % CONFIGS.size()]
		for c in [cfg, cfg2] if i % 3 == 0 else [cfg]:
			var tag := "fighter site x=%.2f surf=%.2f cfg=%s" % [s[0], s[1], c]
			var r := await _drop_fighter(s[0], s[1] + 1.3, c, tag, roundi(0.7 * hz), false)
			_check(r.bad == "", r.bad)
		i += 1


## Narrow decks (benches, bars, branches): the pelvis lands beside the deck while
## limbs tumble across its top. Every limb must still be held by the deck.
func _fuzz_deck_sides() -> void:
	for deck in stage.get_children():
		if not is_instance_valid(deck):
			continue  # broken by an earlier drop
		if not deck is StaticBody3D or not deck.is_in_group(&"one_way_platform"):
			continue
		if deck.get_child_count() == 0 or not deck.get_child(0) is CollisionShape3D \
				or not (deck.get_child(0) as CollisionShape3D).shape is ConcavePolygonShape3D:
			continue
		var top := deck.get_child(0) as CollisionShape3D
		var lo := INF
		var hi := -INF
		for v in (top.shape as ConcavePolygonShape3D).get_faces():
			var gx := top.to_global(v).x
			lo = minf(lo, gx)
			hi = maxf(hi, gx)
		var mid := _ray(Vector3((lo + hi) * 0.5, 40.0, 0), Vector3((lo + hi) * 0.5, -12.0, 0), 2)
		if mid.is_empty():
			continue
		for side in [-1.0, 1.0]:
			for off in [0.45, 1.0]:
				var x: float = (lo if side < 0 else hi) + side * off
				var floor_hit := _ray(Vector3(x, mid.position.y + 6.0, 0), Vector3(x, -12.0, 0), 3)
				if floor_hit.is_empty() or not _clear_of_walls(x, floor_hit.position.y):
					continue
				for c in [[14.0, -26.0, true, -side * 6.0], [22.0, 26.0, true, -side * 9.0]]:
					var tag := "deck-side %s x=%.2f (deck %.2f..%.2f) cfg=%s" % [deck.name, x, lo, hi, c]
					var r := await _drop_fighter(x, mid.position.y + 1.3, c, tag, roundi(0.7 * hz), false)
					_check(r.bad == "", r.bad)


func _fuzz_horizontal() -> void:
	# High-speed knockback along the lane into walls, ledges and slopes.
	var reach: float = stage.kill_x * H
	var n := 0
	for side in [-1.0, 1.0]:
		for speed in [14.0, 28.0]:
			for hgt in [0.35, 1.4, 2.6]:
				var f: ActiveRagdollFighter = FIGHTER.instantiate()
				var x0: float = -side * reach * 0.12
				var surf := _ray(Vector3(x0, 14.0, 0), Vector3(x0, -12.0, 0), 3)
				var base: float = surf.position.y if not surf.is_empty() else 0.0
				f.position = Vector3(x0, base + hgt + 0.6, 0)
				root.add_child(f)
				f.knocked_down = true
				f._down_time = 1.0
				f.grounded = false
				for limb: RigidBody3D in f.bodies.values():
					limb.linear_velocity = Vector3(side * speed, 2.0 + n % 3, 0)
				_prev.clear()
				var tag := "horizontal side=%d v=%.0f h=%.1f" % [side, speed, hgt]
				for _t in roundi(1.0 * hz):
					await physics_frame
					if not is_instance_valid(f):
						break
					for limb: RigidBody3D in f.bodies.values():
						var msg := _sweep(limb, "%s %s" % [tag, limb.name], false)
						if msg != "":
							_check(false, msg)
							break
				_check(f.pelvis.global_position.is_finite(), tag + " pelvis finite")
				f.free()
				await physics_frame
				n += 1


func _fuzz_props() -> void:
	var sites := _sites()
	var reach: float = stage.kill_x * H
	var i := 0
	for s in sites:
		if i % 2 == 1:
			i += 1
			continue
		var kind: String = PROPS[(i / 2) % PROPS.size()]
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % kind)
		for c in [CONFIGS[i % 4], CONFIGS[(i + 1) % 4]]:
			var prop: WeaponProp = scene.instantiate()
			prop.break_impulse = 0.0
			prop.position = Vector3(s[0], s[1] + 1.5, 0)
			root.add_child(prop)
			prop.linear_velocity = Vector3(c[3], -c[0] * 1.5, 0)
			prop.angular_velocity = Vector3.BACK * c[1]
			_prev.clear()
			var tag := "prop %s site x=%.2f surf=%.2f v=%s" % [kind, s[0], s[1], c]
			for _t in roundi(0.6 * hz):
				await physics_frame
				if not is_instance_valid(prop):
					break
				var msg := _sweep(prop, tag, true)
				if msg != "":
					_check(false, msg)
					break
			if is_instance_valid(prop):
				prop.free()
			await physics_frame
		i += 1
	# Sideways throws at 40 m/s toward each stage limit.
	for side in [-1.0, 1.0]:
		var scene: PackedScene = load("res://scenes/props/crate.tscn")
		var prop: WeaponProp = scene.instantiate()
		prop.break_impulse = 0.0
		var x0: float = -side * reach * 0.3
		var surf := _ray(Vector3(x0, 14.0, 0), Vector3(x0, -12.0, 0), 3)
		prop.position = Vector3(x0, (surf.position.y if not surf.is_empty() else 0.0) + 0.8, 0)
		root.add_child(prop)
		prop.linear_velocity = Vector3(side * 40.0, 3.0, 0)
		_prev.clear()
		var tag := "prop crate horizontal side=%d" % side
		for _t in roundi(1.0 * hz):
			await physics_frame
			var msg := _sweep(prop, tag, false)
			if msg != "":
				_check(false, msg)
				break
		prop.free()
		await physics_frame


func _kill_coverage() -> void:
	var open := _open_columns()
	# Centre of every contiguous open run at least 1.6 m wide (fighter width).
	var picks := []
	var start := 0
	for k in range(1, open.size() + 1):
		if k == open.size() or open[k] - open[k - 1] > SITE_STEP * 1.5:
			if open[k - 1] - open[start] >= 1.6:
				picks.append((open[start] + open[k - 1]) * 0.5)
			start = k
	if picks.size() > 4:
		picks = [picks[0], picks[picks.size() / 2], picks[-1]]
	for x in picks:
		var tag := "open column x=%.2f" % x
		var r := await _drop_fighter(x, 3.0, [4.0, 6.0, true, 0.0], tag, roundi(4.0 * hz), true)
		_check(r.bad == "", r.bad)
		_check(r.reached, "%s fighter never reached kill height (min_y=%.2f health=%d)" % [tag, r.min_y, r.health])
		var prop: WeaponProp = load("res://scenes/props/crate.tscn").instantiate()
		prop.position = Vector3(x, 3.0, 0)
		root.add_child(prop)
		var y_min := INF
		for _t in roundi(3.0 * hz):
			await physics_frame
			if not is_instance_valid(prop):
				break
			if not prop.global_position.is_finite():
				_check(false, tag + " prop NaN")
				break
			y_min = minf(y_min, prop.global_position.y)
		var water := stage.get_node_or_null("WaterHazard") as Area3D
		var floating := is_instance_valid(prop) and water != null and water.overlaps_body(prop)
		_check(y_min < MODE_KILL_Y or floating, "%s crate stopped above kill height (min_y=%.2f)" % [tag, y_min])
		if is_instance_valid(prop):
			prop.free()
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	var only := OS.get_cmdline_user_args()
	for name in ALL_STAGES:
		if only.size() > 0 and name not in only:
			continue
		var t0 := Time.get_ticks_msec()
		var before := failures
		await _load(name)
		_static_audit()
		await _fuzz_fighters()
		await _fuzz_deck_sides()
		await _fuzz_horizontal()
		await _fuzz_props()
		await _kill_coverage()
		print("[QA_BOUNDS] %s %d Hz done failures=%d (%.1f s)" % [name, hz, failures - before, (Time.get_ticks_msec() - t0) / 1000.0])
		await _unload()
	print("[QA_BOUNDS] %s %d Hz assertions=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(0 if failures == 0 else 1)
