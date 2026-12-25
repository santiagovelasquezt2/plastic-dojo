extends SceneTree
## Live stage/Jolt integration. No synthetic collision probes or frame replay.
## Both cadences run in each invocation so parity never depends on stale files.
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const CRATE := preload("res://scenes/props/crate.tscn")
const H := 1.70
const STAGES := ["staring_forest", "village", "city_park", "ninja_hideout"]
# Independent projection coordinates in F2, V1, P1 and N1.
const DATUM := [Vector2(320,330), Vector2(320,292), Vector2(320,325), Vector2(320,314)]
const PITCH := [45.0, 40.0, 64.0, 34.0]
const SEGMENTS := [
	[["Floor", 1,209,91,209], ["Floor",93,273,139,273], ["Floor",160,301,220,317],
	["Floor",220,317,264,328], ["Floor",304,330,409,330], ["Floor",516,241,639,241],
	["Beam",234,201,372,201]],
	[["Floor",49,255,92,267], ["Floor",92,267,127,283], ["Floor",127,283,154,292],
	["Floor",154,292,358,288], ["Floor",358,288,490,282.88],
	["Floor",490,282.88,528,259.2], ["Floor",528,259.2,552,246], ["Floor",552,246,608,240]],
	[["Floor",73,325,504,325],
	 ["LeftRoof",0,157,102,204], ["RightRoof",475,207,640,147]],
	[["Floor",205,318,277,318], ["Bridge",282,316,359,311], ["Floor",362,310,401,310], ["Floor",401,310,469,310],
	["LeftCliff",116,249,211,249], ["LowerLeft",210,179,281,183], ["UpperLeft",208,74,292,80],
	["LowerRight",379,224,519,224], ["UpperRight",351,134,499,134],
	["LeftBar",295,106,309,109], ["RightBar",325,112,348,117]]
]
# Old spans of surfaces that no reference capture has. They must stay open air.
# Forest: no stub between the floor and the beam (cOZJkHw1MEw 363 s and 403 s,
# o4eBB6kru-w 3 s). Village: one open lane, no platform (6sVX6rUR6i0 36 s and
# 58 s). City Park: no bench under the eaves (vI8rW2C8cbY 35 s).
const REMOVED := [
	[["LeftBranch",168,259,222,256], ["RightBranch",391,257,436,259]],
	[["LeftRoof",100,227.2,244,227.2], ["RightRoof",266,170.4,402,170.4]],
	[["LeftBench",72,303,102,303], ["RightBench",475,303,505,303]],
	[]
]
# The Hideout's end cliffs, drawn as solid rock in N1: inner face, outer face and
# top. They are the only solids at the sides of the lane.
const CLIFFS := {-1: [204, 116, 249], 1: [470, 519, 224]}
var stage: Node3D
var index: int
var rate: int
var cases := {}
var failures := 0
var samples := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, value = null) -> void:
	var key := "%s/%s" % [STAGES[index], label]
	if cases.has(key) or not ok:
		printerr("[GP_HAZARDS_BATCH2] FAIL ", rate, " ", key, " actual=", value)
		failures += 1
	cases[key] = ok


func _compare(label: String, value: float, tolerance: float) -> void:
	var key: String = STAGES[index] + "/" + label
	if rate == 60:
		samples[key] = value
	else:
		var baseline: float = samples.get(key, INF)
		_check("parity/" + label, absf(value - baseline) <= tolerance, [baseline, value])


func _wait(frames: int) -> void:
	for tick in range(frames * rate / 60):
		await physics_frame


func _spawn(point: Vector3, velocity := Vector3.ZERO) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = point
	root.add_child(f)
	for part: RigidBody3D in f.bodies.values():
		part.linear_velocity = velocity
	return f


func _crate(point: Vector3, velocity: Vector3) -> WeaponProp:
	var prop: WeaponProp = CRATE.instantiate()
	prop.mass = 4.0
	prop.break_impulse = 0 # Isolate support from fracture.
	prop.position = point
	prop.linear_velocity = velocity
	root.add_child(prop)
	return prop


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _point(u: float, v: float) -> Vector3:
	return Vector3(u - DATUM[index].x, DATUM[index].y - v, 0) * H / PITCH[index]


func _profiles() -> void:
	for segment in SEGMENTS[index]:
		var a := _point(segment[1], segment[2])
		var b := _point(segment[3], segment[4])
		var deck: bool = segment[0] != "Floor"
		var normal := Vector3(-(b.y-a.y), b.x-a.x, 0).normalized()
		for fraction in [0.1, 0.5, 0.9]:
			var p := a.lerp(b, fraction)
			var label := "profile/%s/%d/%s" % [segment[0], segment[1], fraction]
			var hit := _ray(p + Vector3.UP * 0.25, p - Vector3.UP * 0.25, 2 if deck else 1)
			_check(label, hit.get("collider") == stage.get_node(segment[0])
				and hit.position.distance_to(p) < 0.004 and hit.normal.dot(normal) > 0.999, hit)
		if deck:
			var center := a.lerp(b, 0.5)
			_check("underside/" + segment[0], _ray(center - Vector3.UP * 0.2, center + Vector3.UP * 0.2, 3).is_empty())
	for segment in REMOVED[index]:
		_check("absent/" + segment[0], not stage.has_node(segment[0]))
		var a := _point(segment[1], segment[2])
		var b := _point(segment[3], segment[4])
		for fraction in [0.1, 0.5, 0.9]:
			var p := a.lerp(b, fraction)
			for way in [Vector3.UP, Vector3.DOWN]:
				_check("absent/%s/%s/%d" % [segment[0], fraction, way.y],
					_ray(p + way * 0.25, p - way * 0.25, 0xFFFFFFFF).is_empty())


func _bounds() -> void:
	# Ninja Hideout has open sky past both outer cliffs: N3 (5bfIZyc1oE0
	# B 4500, about 75 s) on the left, 4E_mzoBrWxg 303 s on the right. Only
	# the fall scores there (B 4601-4607). The other three arenas have ends.
	for side in [-1, 1]:
		# The Hideout is open: no wall in the air, and no KO before the fall.
		var open := &"OPEN_LIMIT" in stage
		var end := Vector3(side * (stage.OPEN_LIMIT if open else stage.kill_x), 5.5, 0)
		var hit := _ray(stage.to_global(Vector3.UP * 5.5), stage.to_global(end), 1)
		if open:
			_check("open_air/%d" % side, hit.is_empty(), hit)
			var flyer := _spawn(stage.to_global(Vector3(side * (stage.kill_x + 0.6), 5.5, 0)))
			await _wait(4)
			_check("flight/%d" % side, flyer.health == 100, flyer.pelvis.global_position)
			flyer.free()
			_check("open_side/%d" % side, not stage.has_node("Walls") and hit.is_empty(), hit)
			# Below its top the cliff ends the lane, at the face of the drawn rock.
			# From its outer face on there is only sky, at every height and all the
			# way down: N3 (5bfIZyc1oE0 B 4500-4601) left, 4E_mzoBrWxg 303 s right.
			var solid := 0xFFFFFFFF & ~(2 | ActiveRagdollFighter.ONE_WAY_SOLID)
			var inner := _point(CLIFFS[side][0], CLIFFS[side][2])
			var outer := _point(CLIFFS[side][1], CLIFFS[side][2])
			for height in [-1.5, 0.5, 2.5, 8.5, 11.5]:
				var from := stage.to_global(Vector3.UP * height)
				var far := stage.to_global(Vector3(side * (stage.kill_x + 4.0), height, 0))
				if from.y < inner.y:
					if height > 0:
						var face := _ray(from, far, solid)
						_check("rock_face/%d/%s" % [side, height], face.get("collider") == stage.get_node("Floor")
							and absf(face.position.x - inner.x) < 0.004 and face.normal.x * side < -0.999, face)
					from.x = outer.x + side * 0.01
				var sky := _ray(from, far, solid)
				_check("open_side/%d/%s" % [side, height], sky.is_empty(), sky)
			for x in [absf(outer.x) + 0.05, stage.kill_x * H, (stage.kill_x + 4.0) * H]:
				var under := _ray(Vector3(x * side, 12 * H, 0), Vector3(x * side, -6 * H, 0), 0xFFFFFFFF)
				_check("open_fall/%d/%.2f" % [side, x], under.is_empty(), under)
		else:
			_check("wall/%d" % side, hit.get("collider") == stage.get_node("Walls")
				and hit.normal.x * side < -0.99, hit)
		var escaped := _spawn(stage.to_global(Vector3(side * (stage.kill_x + 0.1), 5.5, 0)))
		var ko := []
		escaped.impact.connect(func(dead): ko.append(dead))
		await _wait(4)
		if open:
			_check("outside_live/%d" % side, escaped.health == 100 and ko.is_empty(), ko)
			var ticks := 0
			var live_above := 0
			var live_below := 0
			while escaped.health > 0 and ticks < rate * 4:
				if stage.to_local(escaped.pelvis.global_position).y < stage.kill_y:
					live_below += 1
				else:
					live_above += 1
				await physics_frame
				ticks += 1
			# The KO comes once, on the first tick below the fall plane and
			# not before it, after more than a second in the open air.
			_check("outside_fall/%d" % side, escaped.health == 0 and ko == [true]
				and live_below == 1 and live_above > rate, [ko, live_above, live_below])
			_compare("outside_fall/%d" % side, float(ticks) / rate, 0.05)
		else:
			_check("outside/%d" % side, escaped.health == 0 and ko == [true], ko)
		escaped.free()
	for x in [-1, 0, 1]:
		var edge := stage.to_global(Vector3(x, stage.kill_y, 0))
		var f := _spawn(edge + Vector3.DOWN * 0.5)
		await _wait(2)
		_check("above_plane/%d" % x, f.health == 100)
		await _wait(18)
		_check("below_plane/%d" % x, f.health == 0 and f.pelvis.global_position.y < edge.y)
		f.free()


func _landings() -> void:
	for slot in range(1, 5):
		var p: Vector3 = stage.get_node("SpawnP%d" % slot).global_position
		var f := _spawn(p + Vector3.UP * 0.27)
		await _wait(35)
		var offset := f.pelvis.global_position.y - p.y
		_check("spawn/%d" % slot, f.grounded and f.health == 100 and absf(offset - 0.80) < 0.18, offset)
		_compare("spawn/%d" % slot, offset, 0.051)
		f.free()
	for x in [-1.8, -0.8, 0.7, 1.7]:
		var point := Vector3(x, 0, 0)
		var ground := _ray(point + Vector3.UP, point - Vector3.UP, 1 | 2) # the Hideout bridge is a deck
		var top: Vector3 = ground.position
		var prop := _crate(top + Vector3.UP * 1.1, Vector3.DOWN * 25)
		await _wait(24)
		var height := prop.global_position.y - top.y
		_check("crate_25mps/%s" % x, height > 0.25 and height < 0.65, height)
		prop.free()
		var f := _spawn(top + Vector3.UP * 0.65, Vector3.DOWN * 25)
		var minimum := INF
		for tick in range(rate * 3 / 2):
			await physics_frame
			minimum = minf(minimum, f.pelvis.global_position.y - top.y)
		height = f.pelvis.global_position.y - top.y
		_check("slam_25mps/%s" % x, f.health == 100 and minimum > -0.05 and height > 0.66 and height < 1.0, [minimum, height])
		f.free()


func _deck(label: String, p: Vector3) -> void:
	for speed in [0, 12, 25]:
		var f := _spawn(p + Vector3.UP * 0.56, Vector3.DOWN * speed)
		await _wait(78)
		var y := f.pelvis.global_position.y - p.y
		_check("deck/%s/%d" % [label, speed], f.grounded and y > 0.66 and y < 1.0, y)
		_compare("deck/%s/%d" % [label, speed], y, 0.051)
		if speed == 0:
			f.press(&"jump", Vector2(0, -1))
			await _wait(24)
			if label == "LeftCliff":
				# Solid rock: asking to drop must not send anyone into the void.
				var hip := f.pelvis.global_position.y - p.y
				_check("rock/" + label, f.health == 100 and hip > 0.5 and hip < 1.0, hip)
			else:
				_check("drop/" + label, f.pelvis.global_position.y < p.y, f.pelvis.global_position)
		f.free()


# A body released at the old point of an invented deck finds open air and
# stands on the reference floor below.
func _open(label: String, p: Vector3) -> void:
	for speed in [0, 12, 25]:
		var f := _spawn(p + Vector3.UP * 0.56, Vector3.DOWN * speed)
		await _wait(78)
		var belt := f.pelvis.global_position
		var ground := _ray(belt, belt + Vector3.DOWN * 3, 1)
		var y: float = belt.y - ground.get("position", Vector3.INF).y
		_check("open/%s/%d" % [label, speed], f.grounded and f.health == 100
			and y > 0.66 and y < 1.0 and belt.y - 0.66 < p.y, [y, belt])
		_compare("open/%s/%d" % [label, speed], y, 0.051)
		f.free()


# Without the stubs the beam needs no second jump: one running jump from the
# bank lands on it.
func _beam_route() -> void:
	var f := _spawn(_point(116, 273) + Vector3.UP * 0.1)
	await _wait(30)
	f.set_move(1, true)
	var jumps := 0
	var landed := -1
	for tick in range(rate * 4):
		await physics_frame
		var belt := f.pelvis.global_position
		if jumps == 0 and belt.x > _point(140, 0).x - 0.25:
			f.press(&"jump")
			jumps += 1
		if jumps == 1 and f.grounded and belt.x > _point(234, 0).x and belt.x < _point(372, 0).x \
				and belt.y > _point(0, 201).y + 0.66:
			landed = tick
			break
	f.set_move(0)
	await _wait(40)
	var rest := f.pelvis.global_position - _point(303, 201)
	_check("beam_route", landed > 0 and f.grounded and f.health == 100 and rest.y > 0.66 and rest.y < 1.0
		and absf(rest.x) < 1.6 * H, [landed, rest])
	_compare("beam_route", float(landed) / rate, 0.1)
	f.free()


func _knockdown(point: Vector3) -> void:
	var attacker := _spawn(point + Vector3.LEFT)
	var victim := _spawn(point)
	await _wait(20)
	victim.receive_hit(attacker, 10, Vector3.RIGHT * 1.3, false)
	await _wait(22)
	var height := victim.pelvis.global_position.y - point.y
	_check("knockdown/support", victim.knocked_down and height > 0, height)
	await _wait(85)
	_check("knockdown/recovery", victim.grounded and not victim.knocked_down
		and victim.pelvis.global_position.y > point.y + 0.65, victim.pelvis.global_position)
	victim.free()
	attacker.free()


func _swing(label: String, point: Vector3) -> void:
	var f := _spawn(point + Vector3.DOWN * 2.6, Vector3.UP * 7.0)
	f.press(&"grab", Vector2(0, 1), true)
	await _wait(21)
	var pin := f.grip
	_check("grip/" + label, is_instance_valid(pin) and pin.get_node(pin.node_b) == stage.get_node(label), f.pelvis.global_position)
	var x := f.pelvis.global_position.x
	f.set_move(1)
	await _wait(22)
	_check("swing/" + label, is_instance_valid(f.grip) and f.pelvis.global_position.x > x + 0.1
		and f.pelvis.global_position.y < point.y, f.pelvis.global_position)
	f.press(&"jump")
	await _wait(3)
	_check("release/" + label, not is_instance_valid(f.grip) and f.pelvis.linear_velocity.y > 0)
	f.free()


# Reference Village is one open lane: no Chi charm hangs over the centre and no
# platform appears (6sVX6rUR6i0 36 s and 58 s; research village_1.jpg). The
# small Chi statue is a Tutorial Glade item (rACwTMDssIE T 7540).
func _village() -> void:
	var f := _spawn(Vector3(-0.75,0.16,0))
	f.health = 61
	f.chi = 0
	await _wait(24)
	_check("pass", f.health == 61 and f.chi == 0)
	_check("no_charm", not stage.has_node("ChiStatue") and _statues() == 0, _statues())
	var pulses := []
	f.combat_cue.connect(func(cue, _pos):
		if cue == &"chi_pulse":
			pulses.append(Engine.get_physics_frames()))
	f.press(&"grab", Vector2.RIGHT)
	await _wait(65)
	_check("no_pickup", f.health == 61 and f.chi == 0 and pulses.is_empty()
		and not is_instance_valid(f.held_prop), [f.health, f.chi, pulses])
	f.free()
	_check("no_roofs", not stage.has_node("LeftRoof") and not stage.has_node("RightRoof"))
	for segment in REMOVED[1]:
		await _open(segment[0], _point(segment[1], segment[2]).lerp(_point(segment[3], segment[4]), 0.5))


func _statues() -> int:
	var count := 0
	for prop: WeaponProp in root.get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if prop.kind == &"chi_statue":
			count += 1
	return count


# A crate thrown through the old charm point meets nothing: it breaks no
# statue, opens no platform and gives no Chi.
func _throw_over_centre() -> void:
	stage.free()
	stage = load("res://scenes/stages/village.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	var thrower := _spawn(Vector3(-2.0, 0.12, 0))
	thrower.chi = 0
	var bystander := _spawn(Vector3(3, 0.35, 0))
	await _wait(25)
	var prop := _crate(Vector3(-1.5, 0.7, 0), Vector3.ZERO)
	_check("crate_pickup", prop.pickup(thrower))
	var target: Vector3 = stage.to_global(Vector3(0, 0.74, 0))
	var delta := target - prop.global_position
	_check("throw", prop.throw_prop(Vector2(delta.x, delta.y + 0.22)))
	var nearest := INF
	var speed := 0.0
	for tick in range(65 * rate / 60):
		await physics_frame
		var gap := prop.global_position.distance_to(target)
		if gap < nearest:
			nearest = gap
			speed = prop.linear_velocity.length()
	_check("throw_passes", nearest < 0.3 and speed > 4.0, [nearest, speed])
	_compare("throw_passes", nearest, 0.06)
	_check("nothing_opens", is_instance_valid(prop) and _statues() == 0
		and not stage.has_node("LeftRoof") and not stage.has_node("RightRoof"))
	_check("no_throw_credit", thrower.chi == 0 and bystander.chi == 1, [thrower.chi, bystander.chi])
	prop.free()
	thrower.free()
	bystander.free()


# Deathmatch fall outside either end. Left: B 4440 hit, B 4500 outside the
# cliff, B 4554 still yellow 1.66 m below the low landing, B 4601 red,
# B 4607 score 3:0 (5bfIZyc1oE0, 74-77 s). Right: the mirror of it, from the
# reference P3 point on the right shelf (4E_mzoBrWxg 303 s shows that side open).
func _fall(side: int) -> void:
	if is_instance_valid(stage):
		stage.free()
	var arena := preload("res://scenes/matches/glade_match.tscn").instantiate()
	arena.select_stage(load("res://scenes/stages/ninja_hideout.tscn"))
	arena.damage_scoring = true
	if side > 0:
		arena.stage.get_node("SpawnP1").position = arena.stage.get_node("SpawnP3").position
	root.add_child(arena)
	var label := "" if side < 0 else "right/"
	var victim: ActiveRagdollFighter = arena.fighters[0]
	var other: ActiveRagdollFighter = arena.fighters[1]
	await _wait(22)
	victim.receive_hit(other, 1, Vector3(side * 10, 1, 0), false)
	var live_below := false
	var live_outside := 0.0
	var fall_tick := 0
	for tick in range(rate * 2):
		await physics_frame
		if victim.health == 0:
			fall_tick = tick
			break
		if victim.pelvis.global_position.y < -1.86:
			live_below = true
		live_outside = maxf(live_outside, arena.stage.to_local(victim.pelvis.global_position).x * side)
	# 7.0 was the face of the removed wall. The outer cliff ends at 6.0.
	_check(label + "outside_open", live_outside > 7.0, live_outside)
	_check(label + "outside_live", live_below)
	_check(label + "fall_ko", fall_tick > 0 and victim.pelvis.global_position.y < -3.4, victim.pelvis.global_position)
	_check(label + "fall_score", arena.mode.scores == PackedInt32Array([0, 3]), arena.mode.scores)
	_compare(label + "fall_seconds", float(fall_tick) / rate, 0.05)
	print("[GP_HAZARDS_BATCH2] ", rate, " Hz ninja fall side=", side, " hit_to_ko_s=", float(fall_tick) / rate,
		" outside=", live_outside)
	# Hideout falls refill 3.003 s after the KO. Allow 20 frames to land.
	await _wait(170)
	_check(label + "return_delay", arena.fighters[0] == victim and victim.health == 0)
	await _wait(32)
	_check(label + "return", arena.fighters[0].health == 100 and arena.fighters[0].grounded)
	_check(label + "survivor", arena.fighters[1] == other)
	_check(label + "single_credit", arena.mode.scores == PackedInt32Array([0, 3]), arena.mode.scores)
	arena.free()
	stage = null


func _park() -> void:
	for side in [-1, 1]:
		# Under the eave a fighter lands on the paving, as at K 517 and K 600.
		var recess := _point(92 if side < 0 else 485, 325)
		var stander := _spawn(recess + Vector3.UP * 0.24)
		await _wait(35)
		_check("recess/%d" % side, stander.grounded and not stander._on_deck
			and absf(stander.pelvis.global_position.y - recess.y - 0.795) < 0.10, stander.pelvis.global_position)
		stander.free()
		# No bench under the eaves (vI8rW2C8cbY 35 s; research city_park_1.jpg):
		# a body released at the old seat stands on the paving.
		var seat := _point(87 if side < 0 else 490, 303)
		var sitter := _spawn(seat + Vector3.UP * 0.24)
		await _wait(35)
		var paving := _point(87 if side < 0 else 490, 325)
		_check("no_seat/%d" % side, sitter.grounded and sitter.health == 100
			and absf(sitter.pelvis.global_position.y - paving.y - 0.795) < 0.10, sitter.pelvis.global_position)
		sitter.free()
		var origin := _point(28, 157 + 28 * 47.0 / 102) if side < 0 else _point(595, 207 - 120 * 60.0 / 165)
		var prop := _crate(origin + Vector3.UP * 0.48, Vector3.ZERO)
		prop.lock_rotation = true
		await _wait(30)
		var motion: float = (origin.x - prop.global_position.x) * side
		_check("slope/%d" % side, motion > 0.04 and motion < 1.2 and prop.global_position.y > 3.0, motion)
		_compare("slope/%d" % side, motion, 0.051)
		prop.free()
	stage.free()
	stage = load("res://scenes/stages/city_park.tscn").instantiate()
	stage.hill_rise = 0.30
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await physics_frame
	for side in [-1, 1]:
		var f := _spawn(Vector3(side * 1.9, 0, 0))
		f.set_move(-side)
		await _wait(38)
		_check("hill_climb/%d" % side, f.pelvis.global_position.y > 1.08, f.pelvis.global_position)
		await _wait(42)
		_check("hill_descent/%d" % side, f.pelvis.global_position.y < 0.94 and f.pelvis.global_position.x * side < -1.4, f.pelvis.global_position)
		f.free()


func _run() -> void:
	seed(804)
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = hz
		cases.clear()
		await process_frame
		for i in STAGES.size():
			index = i
			stage = load("res://scenes/stages/%s.tscn" % STAGES[i]).instantiate()
			stage.scale = Vector3.ONE * H
			root.add_child(stage)
			await _wait(2)
			_check("rate", absf(stage.get_physics_process_delta_time() * hz - 1) < 0.00001)
			_profiles()
			await _bounds()
			await _landings()
			match i:
				0:
					await _deck("Beam", _point(303,201))
					await _knockdown(_point(303,201))
					await _open("LeftBranch", _point(195,257.5))
					await _open("RightBranch", _point(413.5,258))
					await _beam_route()
				1:
					await _village()
					await _throw_over_centre()
				2:
					await _park()
				3:
					for segment in SEGMENTS[3]:
						if segment[0] == "Floor":
							continue
						var mid := _point(segment[1],segment[2]).lerp(_point(segment[3],segment[4]), 0.5)
						if segment[0].ends_with("Bar"):
							await _swing(segment[0], mid)
						else:
							await _deck(segment[0], mid)
					await _fall(-1)
					await _fall(1)
			if is_instance_valid(stage):
				stage.free()
			await physics_frame
		print("[GP_HAZARDS_BATCH2] ", rate, " Hz cases=", cases.size(), " failures=", failures)
		if cases.size() < 120:
			failures += 1
	if failures == 0:
		print("[GP_HAZARDS_BATCH2] PASS")
	quit(1 if failures else 0)
