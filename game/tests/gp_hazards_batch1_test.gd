extends SceneTree
## Run with --fixed-fps 60 and 120. Both clocks use the same SI bounds and
## source timestamps. Rigid props and fighters use their production scripts.
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const NOODLES := preload("res://scenes/props/noodles.tscn")
const DM := preload("res://scripts/modes/deathmatch_mode.gd")
const STAGES := {
	"glade": [-5.5, -2.5, 1.5, 4.6],
	"windmill": [-10.0, -7.5, 6.0, 9.0],
	"whale_restaurant": [-8.0, -3.0, 2.0, 7.0],
	"lion_temple": [-8.0, -5.5, 5.5, 8.0],
}
var hz: int
var arena: Node3D
var stage: Node3D
var cases := {}
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, ok: bool, measured: Variant) -> void:
	var key := "%s/%s/%d" % [stage.name, id, hz]
	if cases.has(key) or not ok:
		failures += 1
		printerr("[HAZARDS] FAIL ", key, " measured ", measured)
	cases[key] = measured


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _load_stage(label: String) -> void:
	if arena:
		arena.free()
	arena = Node3D.new()
	root.add_child(arena)
	stage = load("res://scenes/stages/" + label + ".tscn").instantiate()
	stage.scale = Vector3.ONE * H
	arena.add_child(stage)


func _fighter(point: Vector3) -> ActiveRagdollFighter:
	var actor: ActiveRagdollFighter = FIGHTER.instantiate()
	actor.position = point
	arena.add_child(actor)
	return actor


func _prop(point: Vector3, kg := 4.0) -> WeaponProp:
	var prop: WeaponProp = NOODLES.instantiate()
	prop.position = point
	prop.mass = kg
	arena.add_child(prop)
	return prop


func _ray(start: Vector3, end: Vector3, mask: int) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(start, end, mask)
	ray.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(ray)


func _bounds() -> void:
	var x: float = stage.kill_x
	var y: float = stage.kill_y
	for side in [-1, 1]:
		for dx in [-0.01, 0.01]:
			var p := Vector3(side * (x + dx), 1, 0)
			_check("side/%s" % p, stage.is_out_of_bounds(p) == (dx > 0), p)
	for dy in [-0.01, 0.01]:
		var p := Vector3(0, y + dy, 0)
		_check("below/%s" % p, stage.is_out_of_bounds(p) == (dy < 0), p)
	for p in [Vector3(-x - 1, 1, 0), Vector3(x + 1, 1, 0), Vector3(0, y - 2, 0)]:
		var actor := _fighter(p)
		await _ticks(2)
		_check("ko/%s" % p, actor.health == 0, actor.health)
		actor.free()


func _floor_cases(xs: Array) -> void:
	# Four separate drop sites, each tested with three speeds and both
	# real body types. Check the actual lowest sample as well as rebound.
	for speed in [10.0, 18.0, 25.0]:
		for rig in [false, true]:
			var probes := []
			for x in xs:
				var top := Vector3(x, 0.9, 0)
				var hit := _ray(top, top + Vector3.DOWN * 2, 1)
				if hit.get("collider") != stage.get_node("Floor"):
					_check("missing floor/%s" % x, false, hit)
					continue
				var origin: Vector3 = hit.position + Vector3.UP * 0.38
				var body: RigidBody3D
				var target: Node3D
				if rig:
					var actor := _fighter(origin)
					actor.knocked_down = true
					actor._down_time = 1.0
					for limb in actor.bodies.values():
						limb.linear_velocity = Vector3.DOWN * speed
					body = actor.pelvis
					target = actor
				else:
					body = _prop(origin)
					body.linear_velocity = Vector3.DOWN * speed
					target = body
				probes.append([target, body, hit.position.y, INF, x])
			for tick in roundi(0.2 * hz):
				await physics_frame
				for probe in probes:
					var point: Vector3 = probe[1].global_position
					probe[3] = minf(probe[3], point.y - probe[2])
			for probe in probes:
				var body: RigidBody3D = probe[1]
				var gap: float = probe[3]
				var vy := body.linear_velocity.y
				var id := "drop/%s/x%s/v%s" % ["rig" if rig else "4kg", probe[4], speed]
				_check(id, gap > -0.035 and gap < (1.0 if rig else 0.18)
					and vy > -6 and body.global_position.is_finite(), [gap, vy])
				probe[0].free()


func _decks() -> void:
	# Probe each individual profile segment, including either side of joints.
	for deck in stage.get_children():
		if not deck.is_in_group(&"one_way_platform"):
			continue
		var shape: ConcavePolygonShape3D = deck.get_child(0).shape
		var faces := shape.get_faces()
		for i in range(0, faces.size(), 6):
			for fraction in [0.1, 0.5, 0.9]:
				var point: Vector3 = deck.to_global(faces[i].lerp(faces[i+1], fraction))
				point.z = 0
				var offset := Vector3.UP * 0.1
				var above := _ray(point + offset, point - offset, 2)
				var below := _ray(point - offset, point + offset, 2)
				_check("deck/%s/%d/%.1f" % [deck.name, i, fraction],
					above.get("collider") == deck and below.is_empty(), [above, below])


func _glade() -> void:
	for side in [-1, 1]:
		var x := (-4.0 if side < 0 else 3.67) * H
		var prop := _prop(Vector3(x - side, 1.2, 0))
		prop.linear_velocity = Vector3.RIGHT * side * 25
		await _ticks(roundi(0.12 * hz))
		_check("trunk/%d" % side, side * (prop.position.x - x) < 0 and
			side * prop.linear_velocity.x < 1, prop.position)
		prop.free()
	for row in [["LowerDeck", -1.465, 1.52], ["UpperDeck", 1.46, 2.4]]:
		var deck := stage.get_node(row[0])
		var top := Vector3(row[1], row[2], 0) * H
		for speed in [5, 15, 25]:
			var prop := _prop(top + Vector3.UP * 0.5)
			prop.linear_velocity = Vector3.DOWN * speed
			await _ticks(roundi(0.18 * hz))
			# A rebound on the sloped boards moves sideways. Test separation
			# from the tread under the current centre, not the release point.
			var hit := _ray(prop.position + Vector3.UP * 0.1, prop.position + Vector3.DOWN * 0.6, 2)
			_check("catch/%s/%d" % [row[0], speed], hit.get("collider") == deck and
				prop.position.y > hit.position.y + 0.09, prop.position)
			stage.set_drop_through(prop, deck, true)
			await _ticks(roundi(0.3 * hz))
			_check("drop-through/%s/%d" % [row[0], speed],
				prop.position.y < top.y - 0.35, prop.position)
			prop.free()
		for speed in [12.0, 25.0]:
			var falling := _fighter(top + Vector3.UP * 0.5)
			falling.knocked_down = true
			falling._down_time = 1.0
			for limb in falling.bodies.values():
				limb.linear_velocity = Vector3.DOWN * speed
			await _ticks(roundi(0.35 * hz))
			var hip := falling.pelvis.global_position
			_check("ragdoll/%s/%s" % [row[0], speed],
				hip.y > top.y - 0.1 and hip.y < top.y + 1.3, hip)
			await _ticks(roundi(1.3 * hz))
			_check("recover/%s/%s" % [row[0], speed], not falling.knocked_down and falling._on_deck,
				falling.pelvis.global_position)
			falling.free()
		var actor := _fighter(top + Vector3.UP * 0.04)
		await _ticks(hz / 2)
		_check("stand/" + row[0], actor.grounded and actor._on_deck, actor.pelvis.global_position)
		actor.press(&"jump", Vector2(0, -1))
		await _ticks(roundi(0.45 * hz))
		_check("down/" + row[0], actor.pelvis.global_position.y < top.y, actor.pelvis.global_position)
		actor.free()


func _motion() -> void:
	_load_stage("windmill")
	# M 6390–6720. Unwrap the actual canvas relative to M 6390.
	var observed := [3, 28, 53, 79, 106, 130, 156, 184, 214, 233, 261, 286]
	var wood: Node3D = stage.get_node("Scenery/sailwood")
	var cloth: Node3D = stage.get_node("Scenery/canvas")
	var phase := 3.0
	var previous := wood.rotation.z
	for i in observed.size():
		if i:
			await _ticks(hz / 2)
		phase += rad_to_deg(angle_difference(previous, wood.rotation.z))
		previous = wood.rotation.z
		_check("M/%d" % (6390 + 30*i), absf(phase - observed[i]) < 6 and
			wood.transform.is_equal_approx(cloth.transform), phase)
		for j in 4:
			var sail: AnimatableBody3D = stage.get_node("Sail%d" % (j+1))
			var error := angle_difference(wood.rotation.z + deg_to_rad(154 + 90*j), sail.rotation.z)
			_check("sync/%d/%d" % [i,j], absf(rad_to_deg(error)) < 1.0, rad_to_deg(error))
	_load_stage("lion_temple")
	var pendulum: Area3D = stage.get_node("Pendulum")
	for side in [-1, 1]:
		var p := Vector3(side * 1.45 * H, 4.7, 0)
		var underside := _ray(p, p + Vector3.UP, 256)
		_check("arch/%d" % side, underside.get("collider") == stage.get_node("Arch"), underside)
	var last := 0
	for sample in [[0,53],[42,1],[88,-53],[126,2],[170,54],[212,11]]:
		var tick: int = sample[0] * hz / 60
		await _ticks(tick - last)
		last = tick
		var angle := rad_to_deg(pendulum.rotation.z)
		_check("F169/%d" % tick, absf(angle - sample[1]) <= 10 and
			pendulum.transform.is_equal_approx(stage.get_node("Scenery/pendulum").transform), angle)
	# Repeated rightward zero crossings are sharper than extrema.
	var crossings := []
	var previous_angle := pendulum.rotation.z
	for i in 6 * hz:
		await physics_frame
		var a := pendulum.rotation.z
		if previous_angle <= 0 and a > 0:
			crossings.append(i)
		previous_angle = a
	_check("period", crossings.size() >= 2 and
		absf((crossings[1] - crossings[0]) / float(hz) - 2.836) <= 1.1/hz, crossings)


func _ride() -> void:
	_load_stage("windmill")
	await _ticks(hz / 2)
	var sail: AnimatableBody3D = stage.get_node("Sail3")
	var start := sail.to_global(Vector3(3.65, 0.075, 0))
	var rider := _fighter(start)
	var tangent := Vector3.BACK.cross(start - sail.global_position) * deg_to_rad(51.77)
	for limb in rider.bodies.values():
		limb.linear_velocity = tangent
	await _ticks(roundi(0.32 * hz))
	var gap := sail.to_local(rider.pelvis.global_position).y * H
	var lift := rider.pelvis.global_position.y - start.y - 0.8
	_check("ride", gap > 0.5 and gap < 1.15 and lift > 1.2 and rider.health == 100,
		[gap, lift, rider.health])


func _impact(label: String, rig: bool, active: bool) -> Vector2:
	_load_stage(label)
	var mill := label == "windmill"
	if not active:
		if mill:
			stage.degrees_per_second = 0
		else:
			stage.swing_enabled = false
	var side := 1 if mill else -1
	var x := -1.05 if mill else -0.44
	var actor: ActiveRagdollFighter
	var body: RigidBody3D
	if rig:
		actor = _fighter(Vector3(x, 0, 0))
		body = actor.pelvis
	else:
		# The measured sail tip clears floor pickups. Isolate a thrown
		# prop in its path with gravity off in both control and active runs.
		body = _prop(Vector3(x, 1.5 if mill else 0.7, 0))
		body.gravity_scale = 0
	var peak := 0.0
	var travel := 0.0
	var min_limb_y := INF
	for tick in roundi(hz * 0.85):
		await physics_frame
		peak = maxf(peak, side * body.linear_velocity.x)
		travel = maxf(travel, side * (body.global_position.x - x))
		if rig and not mill:
			for part: RigidBody3D in actor.bodies.values():
				min_limb_y = minf(min_limb_y, part.global_position.y)
	var id := "impact/%s/%s" % ["fighter" if rig else "prop", active]
	_check(id, (peak > 3 and travel > 0.6) if active else (peak < 1 and travel < 0.3),
		[peak, travel])
	if rig:
		var damage := 8 if mill else 12
		_check(id + "/HP", actor.health == (100 - damage if active else 100), actor.health)
		if not mill and active:
			# Pendulum sweeps across the solid floor must never project a limb below y=0.
			_check(id + "/floor", min_limb_y >= -0.05, min_limb_y)
	return Vector2(peak, travel)


func _parity() -> void:
	var requested := hz
	var samples := {}
	for rate in [requested, 120 if requested == 60 else 60]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		for label in ["windmill", "lion_temple"]:
			for rig in [true, false]:
				if rate == requested:
					await _impact(label, rig, false)
				var result := await _impact(label, rig, true)
				var key := "%s/%s" % [label, rig]
				if rate == requested:
					samples[key] = result
				else:
					# Peak horizontal speed (m/s) and follow-through (m).
					var error: Vector2 = (result - samples[key]).abs()
					_check("parity/" + key, error.x < 0.6 and error.y < 0.3, error)
	hz = requested
	Engine.physics_ticks_per_second = hz
	await process_frame
	await physics_frame


func _knock_off(side: int) -> void:
	_load_stage("whale_restaurant")
	var lip := (-209.0 if side < 0 else 186.0) * H / 38
	var victim := _fighter(Vector3(lip - side * 0.45, 0, 0))
	var other := _fighter(Vector3.ZERO)
	var mode := DM.new()
	arena.add_child(mode)
	mode.setup(stage, [victim, other], 60, 0)
	await _ticks(hz / 4)
	victim.receive_hit(other, 10, Vector3(5.0 * side, 0.2, 0), false)
	var splashed := false
	for tick in hz:
		await physics_frame
		mode.tick(1.0 / hz, false)
		splashed = splashed or stage.has_node("Splash")
	_check("knockoff/%d" % side, victim.health == 0 and splashed and mode.scores[1] == 1,
		[victim.health, splashed, mode.scores])


func _water(side: int) -> void:
	_load_stage("whale_restaurant")
	var x := -10.3 if side < 0 else 9.4
	var victim := _fighter(Vector3(x, 0.1, 0))
	var other := _fighter(Vector3.ZERO)
	var mode := DM.new()
	arena.add_child(mode)
	mode.setup(stage, [victim, other], 60, 0)
	var entries := []
	var impacts := []
	victim.impact.connect(func(ko): impacts.append(ko))
	stage.water_entered.connect(func(body): entries.append(body.global_position.y))
	var ko := false
	var first := -1
	for i in roundi(0.65 * hz):
		await physics_frame
		if mode.tick(1.0 / hz, false):
			ko = true
		if first < 0 and not entries.is_empty():
			first = i
	var id := "water/%d/" % side
	_check(id + "surface", first >= 0 and absf(entries[0] + 1.38) < 0.38, entries)
	_check(id + "ko", ko and victim.health == 0 and impacts == [true], impacts)
	_check(id + "credit", mode.scores[1] == 1 and other.health == 100, mode.scores)
	_check(id + "splash", stage.has_node("Splash"), first)
	_load_stage("whale_restaurant")
	var prop := _prop(Vector3(x, 0.2, 0))
	await _ticks(2 * hz)
	_check(id + "float", absf(prop.position.y + 1.59) < 0.1 and
		absf(prop.linear_velocity.y) < 0.2, [prop.position, prop.linear_velocity])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	seed(804)
	await physics_frame
	for label in STAGES:
		_load_stage(label)
		await _ticks(2)
		_decks()
		await _bounds()
		await _floor_cases(STAGES[label])
		if label == "glade":
			await _glade()
		print("[HAZARDS] ", label, " ", cases.size())
	await _motion()
	await _ride()
	await _parity()
	for side in [-1, 1]:
		await _water(side)
		await _knock_off(side)
	arena.free()
	if cases.size() < 120 or failures:
		printerr("[HAZARDS] FAIL %d of %d at %d Hz" % [failures, cases.size(), hz])
		quit(1)
		return
	print("[HAZARDS] PASS %d at %d Hz" % [cases.size(), hz])
	quit()
