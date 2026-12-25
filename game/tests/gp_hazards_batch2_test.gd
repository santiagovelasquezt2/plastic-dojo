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
	[["Floor",205,318,277,318], ["Floor",282,316,359,311], ["Floor",362,310,401,310], ["Floor",401,310,469,310],
	["LeftCliff",116,249,211,249], ["LowerLeft",210,179,281,183], ["UpperLeft",208,74,292,80],
	["LowerRight",379,224,519,224], ["UpperRight",351,134,499,134],
	["LeftBar",295,106,309,109], ["RightBar",325,112,348,117]]
]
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


func _bounds() -> void:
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
		else:
			_check("wall/%d" % side, hit.get("collider") == stage.get_node("Walls")
				and hit.normal.x * side < -0.99, hit)
		var escaped := _spawn(stage.to_global(end + Vector3.RIGHT * side * 0.1))
		var ko := []
		escaped.impact.connect(func(dead): ko.append(dead))
		await _wait(4)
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
		var ground := _ray(point + Vector3.UP, point - Vector3.UP, 1)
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


func _village() -> void:
	var f := _spawn(Vector3(-0.75,0.16,0))
	f.health = 61
	f.chi = 0
	await _wait(24)
	var charm: WeaponProp = stage.get_node("ChiStatue")
	_check("pass", f.health == 61 and f.chi == 0 and charm.available())
	var times := []
	var start := Engine.get_physics_frames()
	f.combat_cue.connect(func(cue, _pos):
		if cue == &"chi_pulse":
			times.append(Engine.get_physics_frames() - start))
	f.press(&"grab", Vector2.RIGHT)
	await _wait(65)
	_check("collected", not is_instance_valid(charm) and not is_instance_valid(f.held_prop))
	_check("statue.full", f.health == 61 and f.chi == 5 and times.size() == 5, times)
	for i in 5:
		var expected: int = [0, 10, 18, 28, 37][i]
		_check("statue.lit/%d" % i, times.size() > i and (times[i] - times[0]) * 60 == expected * rate, times)
	f.free()
	if stage.has_node("LeftRoof"):
		await _deck("LeftRoof", stage.get_node("LeftRoof").global_position)
		await _deck("RightRoof", stage.get_node("RightRoof").global_position)


func _throw_at_charm() -> void:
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
	var target: Vector3 = stage.get_node("ChiStatue").global_position
	var delta := target - prop.global_position
	_check("throw", prop.throw_prop(Vector2(delta.x, delta.y + 0.22)))
	await _wait(65)
	_check("prop_break", not stage.has_node("ChiStatue") and stage.has_node("RightRoof"))
	_check("throw_credit", thrower.chi == 5 and bystander.chi == 1, [thrower.chi, bystander.chi])
	prop.free()
	thrower.free()
	bystander.free()


func _fall() -> void:
	stage.free()
	var arena := preload("res://scenes/matches/glade_match.tscn").instantiate()
	arena.select_stage(load("res://scenes/stages/ninja_hideout.tscn"))
	arena.damage_scoring = true
	root.add_child(arena)
	var victim: ActiveRagdollFighter = arena.fighters[0]
	var other: ActiveRagdollFighter = arena.fighters[1]
	await _wait(22)
	victim.receive_hit(other, 1, Vector3(-10, 1, 0), false)
	var live_below := false
	var fall_tick := 0
	for tick in range(rate * 2):
		await physics_frame
		if victim.health == 0:
			fall_tick = tick
			break
		if victim.pelvis.global_position.y < -1.86:
			live_below = true
	_check("outside_live", live_below)
	_check("fall_ko", fall_tick > 0 and victim.pelvis.global_position.y < -3.4, victim.pelvis.global_position)
	_check("fall_score", arena.mode.scores == PackedInt32Array([0, 3]), arena.mode.scores)
	_compare("fall_seconds", float(fall_tick) / rate, 0.05)
	# Hideout falls refill 3.003 s after the KO. Allow 20 frames to land.
	await _wait(170)
	_check("return_delay", arena.fighters[0] == victim and victim.health == 0)
	await _wait(32)
	_check("return", arena.fighters[0].health == 100 and arena.fighters[0].grounded)
	_check("survivor", arena.fighters[1] == other)
	_check("single_credit", arena.mode.scores == PackedInt32Array([0, 3]), arena.mode.scores)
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
				1:
					await _village()
					await _throw_at_charm()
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
					await _fall()
			if is_instance_valid(stage):
				stage.free()
			await physics_frame
		print("[GP_HAZARDS_BATCH2] ", rate, " Hz cases=", cases.size(), " failures=", failures)
		if cases.size() < 120:
			failures += 1
	if failures == 0:
		print("[GP_HAZARDS_BATCH2] PASS")
	quit(1 if failures else 0)
