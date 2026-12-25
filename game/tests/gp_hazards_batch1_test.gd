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
	# The Whale shelves overhang open water, so its side limit is the sea's edge.
	var x: float = stage.SEA_LIMIT if &"SEA_LIMIT" in stage else stage.kill_x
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


# Hub-relative centres of the four drawn end bars, in the rotor's own frame:
# the outermost vertices of the visible sail timber, one group per blade.
# Reference plate research/spec/frames/glade/02-basin-survey.jpg (640 x 360).
# The lens follows from the two deck tips of that plate: 59.35 px for each
# fighter height on the lane, lens at (0.178, 2.105, 9.62) fighter heights.
const PLATE_LENS := Vector3(0.178, 2.105, 9.62)
const PLATE_PX := 59.35


func _plate(point: Vector3) -> Vector2:
	var depth := PLATE_LENS.z - point.z
	return Vector2(320.0 + PLATE_PX * PLATE_LENS.z * (point.x - PLATE_LENS.x) / depth,
		180.0 - PLATE_PX * PLATE_LENS.z * (point.y - PLATE_LENS.y) / depth)


# Picture box of the points between two rows of the plate:
# [left, top, right, bottom].
func _drum_box(points: Array, from_row: float, to_row: float) -> Array:
	var box := [INF, INF, -INF, -INF]
	for point: Vector3 in points:
		var px := _plate(point)
		if px.y < from_row or px.y > to_row:
			continue
		box = [minf(box[0], px.x), minf(box[1], px.y), maxf(box[2], px.x), maxf(box[3], px.y)]
	return box


# The two hanging dummies are drawn where the reference plate has them. Edges of
# the reference drums, read from the luminance of the plate (strongest gradient,
# 3-row mean). Left drum: top v 110, bottom v 171.5; middle u 144.7 at row 130
# and u 146.1 at row 166, so u 145.5 at half height. Right drum: bottom v
# 115.5; sides u 455.7 and u 488.0 in rows 102 to 110. The model has the left
# drum 16 px to the right and 14 px low; the stage moves that drum and its
# rope, and no other part. The pegs are not in the 8 rows at each end.
func _dummies() -> void:
	var low_tip := _plate(Vector3(stage.LOWER[0].x, stage.LOWER[0].y, 0))
	var high_tip := _plate(Vector3(stage.UPPER[2].x, stage.UPPER[2].y, 0))
	_check("dummy/lens", low_tip.distance_to(Vector2(164, 207)) < 3.0
		and high_tip.distance_to(Vector2(456, 158)) < 3.0, [low_tip, high_tip])
	var moved := {}
	var shifts := []
	var torn := 0
	for label in ["timber", "bark"]:
		var piece: MeshInstance3D = stage.get_node("Scenery/" + label)
		var material: ShaderMaterial = piece.material_override
		var centre: Vector3 = material.get_shader_parameter("hung_centre")
		var reach: Vector3 = material.get_shader_parameter("hung_reach")
		var shift: Vector3 = material.get_shader_parameter("hung_shift")
		shifts.append(shift)
		var arrays := piece.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var held := PackedByteArray()
		held.resize(points.size())
		var drawn := []
		for i in points.size():
			var arm := (points[i] - centre).abs()
			if arm.x < reach.x and arm.y < reach.y and arm.z < reach.z:
				held[i] = 1
				drawn.append(points[i] + shift)
		for i in range(0, index.size(), 3):
			var count := held[index[i]] + held[index[i + 1]] + held[index[i + 2]]
			if count != 0 and count != 3:
				torn += 1
		moved[label] = drawn
	# The model's own right dummy tells how many points one drum and one rope have.
	var timber: PackedVector3Array = stage.get_node("Scenery/timber").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bark: PackedVector3Array = stage.get_node("Scenery/bark").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var right_drum := []
	for point in timber:
		if absf(point.x - 2.785) < 1.0 and absf(point.y - 3.745) < 0.625 and absf(point.z + 0.06) < 1.0:
			right_drum.append(point)
	var right_rope := 0
	for point in bark:
		if absf(point.x - 2.75) < 0.2 and point.y > 4.1 and point.y < 9.1 and absf(point.z + 0.03) < 0.2:
			right_rope += 1
	_check("dummy/whole", torn == 0 and moved.timber.size() == right_drum.size() and right_drum.size() > 500
		and moved.bark.size() == right_rope and right_rope > 20,
		[torn, moved.timber.size(), right_drum.size(), moved.bark.size(), right_rope])
	_check("dummy/rope_with_drum", shifts[0] == shifts[1] and shifts[0] == stage.LEFT_DUMMY_SHIFT, shifts)
	var ends := _drum_box(moved.timber, -INF, INF)
	var top := _drum_box(moved.timber, -INF, ends[1] + 8.0)
	var bottom := _drum_box(moved.timber, ends[3] - 8.0, INF)
	var middle: float = (top[0] + top[2] + bottom[0] + bottom[2]) * 0.25
	_check("dummy/left_ends", absf(ends[1] - 110.0) < 2.5 and absf(ends[3] - 171.5) < 2.5, ends)
	_check("dummy/left_middle", absf(middle - 145.5) < 2.5, middle)
	# The same lens puts the right drum, which is not moved, on its reference
	# edges: 3.3 px to the right, with a lens that is good to about 2 px there.
	var right_ends := _drum_box(right_drum, -INF, INF)
	var right_bottom := _drum_box(right_drum, right_ends[3] - 12.0, INF)
	_check("dummy/right_bottom", absf(right_ends[3] - 115.5) < 3.0, right_ends)
	_check("dummy/right_sides", absf(right_bottom[0] - 455.7) < 4.0 and absf(right_bottom[2] - 488.0) < 4.0, right_bottom)
	print("[HAZARDS] ", hz, " Hz glade dummies: left ends ", ends, " middle ", middle, " right ends ", right_ends,
		" bottom ", right_bottom, " points ", moved.timber.size(), "+", moved.bark.size())


func _end_bars(wood: MeshInstance3D) -> Array:
	var points := PackedVector2Array()
	var reach := 0.0
	for surface in wood.mesh.get_surface_count():
		for vertex: Vector3 in wood.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			points.append(Vector2(vertex.x, vertex.y))
			reach = maxf(reach, points[-1].length())
	var sums := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var counts := [0, 0, 0, 0]
	var first := INF
	for point in points:
		if point.length() < 0.93 * reach:
			continue
		if first == INF:
			first = point.angle()
		var blade := posmod(roundi(angle_difference(first, point.angle()) / (PI / 2)), 4)
		sums[blade] += point
		counts[blade] += 1
	var bars := []
	for blade in 4:
		bars.append(sums[blade] / maxi(1, counts[blade]))
	return bars


# Degrees from the nearest drawn end bar to this sail's end-ledge collider,
# both seen from the hub in the picture plane. The mesh sits behind the lane
# and is scaled about the lens axis, which keeps directions.
func _sail_error(wood: MeshInstance3D, bars: Array, sail: AnimatableBody3D) -> float:
	var held := Vector2.ZERO
	for shape: CollisionShape3D in sail.find_children("*", "CollisionShape3D", false, false):
		if shape.shape.size.y > shape.shape.size.x:
			var offset := shape.global_position - sail.global_position
			held = Vector2(offset.x, offset.y)
	var error := INF
	for bar: Vector2 in bars:
		var drawn := wood.global_basis * Vector3(bar.x, bar.y, 0)
		error = minf(error, absf(rad_to_deg(angle_difference(Vector2(drawn.x, drawn.y).angle(), held.angle()))))
	return error if held != Vector2.ZERO else INF


# Run the mill until its next sail is `lead` degrees short of `heading`
# (degrees, 0 = level to the right, -90 = straight down). No test depends on
# the pose that the rotor happens to hold at load.
func _await_sail(heading: float, lead: float) -> AnimatableBody3D:
	var step: float = stage.degrees_per_second / hz
	for tick in 8 * hz:
		for j in 4:
			var sail: AnimatableBody3D = stage.get_node("Sail%d" % (j + 1))
			var axis := sail.global_basis.x
			var short := rad_to_deg(angle_difference(Vector2(axis.x, axis.y).angle(), deg_to_rad(heading)))
			if short <= lead and short > lead - step:
				return sail
		await physics_frame
	return null


func _motion() -> void:
	_load_stage("windmill")
	# M 6390–6720. Unwrap the actual canvas relative to M 6390.
	var observed := [3, 28, 53, 79, 106, 130, 156, 184, 214, 233, 261, 286]
	var wood: MeshInstance3D = stage.get_node("Scenery/sailwood")
	var cloth: Node3D = stage.get_node("Scenery/canvas")
	var bars := _end_bars(wood)
	# M1 (cOZJkHw1MEw f_00061, the spawn-position plate) has an end bar at
	# 206 degrees from the hub. The round starts on that picture.
	var opening := INF
	for bar: Vector2 in bars:
		var drawn := wood.global_basis * Vector3(bar.x, bar.y, 0)
		opening = minf(opening, absf(rad_to_deg(angle_difference(Vector2(drawn.x, drawn.y).angle(), deg_to_rad(206.0)))))
	_check("M1/end_bar", opening < 2.0, opening)
	var phase := 3.0
	var previous := wood.rotation.z
	for i in observed.size():
		if i:
			await _ticks(hz / 2)
		phase += rad_to_deg(angle_difference(previous, wood.rotation.z))
		previous = wood.rotation.z
		_check("M/%d" % (6390 + 30*i), absf(phase - observed[i]) < 6 and
			wood.transform.is_equal_approx(cloth.transform), phase)
		# Each contact follows a drawn sail: the end ledge lies on an end bar.
		# The old case compared node angles against a 154 degree constant and
		# so passed with every collider 37 degrees off the picture.
		for j in 4:
			var error := _sail_error(wood, bars, stage.get_node("Sail%d" % (j+1)))
			_check("sync/%d/%d" % [i,j], error < 1.0, error)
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
	# The next sail that comes level to the right, on its way up.
	var sail := await _await_sail(0.0, 0.45)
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
	if mill and active:
		# A sail 26 degrees short of straight down, about to sweep the hub foot.
		await _await_sail(-90.0, 26.0)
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
	for tick in roundi(hz * 0.85):
		await physics_frame
		peak = maxf(peak, side * body.linear_velocity.x)
		travel = maxf(travel, side * (body.global_position.x - x))
	var id := "impact/%s/%s" % ["fighter" if rig else "prop", active]
	_check(id, (peak > 3 and travel > 0.6) if active else (peak < 1 and travel < 0.3),
		[peak, travel])
	if rig:
		var damage := 8 if mill else 12
		_check(id + "/HP", actor.health == (100 - damage if active else 100), actor.health)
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


# 0q06WJR4-4k W 6840-6927 (228.2-231.1 s): the spokes of the water wheel pass
# clockwise behind the brace, 2.30 +/- 0.25 of them each second. Nothing in
# that take touches the wheel. The wheel is drawn in the timber and enamel
# batches and turns in their vertex stage, so read what turns from the mesh.
func _wheel() -> void:
	_load_stage("whale_restaurant")
	await _ticks(2)
	var hub := Vector3.ZERO
	var reach := 0.0
	var depth := Vector2.ZERO
	var spokes := 0
	var torn := 0
	var turning := 0
	for label in ["timber", "enamel"]:
		var piece: MeshInstance3D = stage.get_node("Scenery/" + label)
		var material: ShaderMaterial = piece.material_override
		hub = material.get_shader_parameter("wheel_hub")
		depth = material.get_shader_parameter("wheel_depth")
		var limit: float = material.get_shader_parameter("wheel_reach")
		reach = maxf(reach, limit)
		var arrays := piece.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var turns := PackedByteArray()
		turns.resize(points.size())
		for i in points.size():
			var arm := points[i] - hub
			if Vector2(arm.x, arm.y).length() < limit and arm.z > depth.x and arm.z < depth.y:
				turns[i] = 1
				turning += 1
		# A triangle with a corner on each side of the limit would stretch.
		var group := {}
		for t in range(0, index.size(), 3):
			var sum := turns[index[t]] + turns[index[t + 1]] + turns[index[t + 2]]
			if sum == 0:
				continue
			if sum < 3:
				torn += 1
			var root_id := -1
			for k in 3:
				var id := index[t + k]
				while group.has(id) and group[id] != id:
					id = group[id]
				if root_id < 0:
					root_id = id
				group[id] = root_id
				group[index[t + k]] = root_id
		# A spoke is one part that runs from the hub to the rim.
		var span := {}
		for id: int in group:
			var top: int = id
			while group[top] != top:
				top = group[top]
			var arm := points[id] - hub
			var r := Vector2(arm.x, arm.y).length()
			var ends: Vector2 = span.get(top, Vector2(INF, 0.0))
			span[top] = Vector2(minf(ends.x, r), maxf(ends.y, r))
		for top: int in span:
			if span[top].x < 0.3 and span[top].y > 1.3:
				spokes += 1
	_check("W/wheel/whole", torn == 0 and turning > 3000, [torn, turning])
	_check("W/wheel/spokes", spokes == stage.WHEEL_SPOKES, spokes)
	# The lens looks along -Z, so a negative turn about Z is clockwise in the picture.
	var lens: Camera3D = stage.get_node("Camera3D")
	var wood: ShaderMaterial = stage.get_node("Scenery/timber").material_override
	var iron: ShaderMaterial = stage.get_node("Scenery/enamel").material_override
	var last: float = stage.wheel_degrees
	var first_turn: float = wood.get_shader_parameter("wheel_turn")
	var seen := 0.0
	var together := true
	for i in hz:
		await process_frame
		seen += fposmod(stage.wheel_degrees - last, 360.0)
		last = stage.wheel_degrees
		var turn: float = wood.get_shader_parameter("wheel_turn")
		together = together and is_equal_approx(turn, -deg_to_rad(last)) \
				and is_equal_approx(iron.get_shader_parameter("wheel_turn"), turn)
	var passes := seen / 360.0 * spokes
	_check("W/wheel/passes_per_s", absf(passes - 2.30) < 0.05, passes)
	_check("W/wheel/clockwise", together and seen > 0.0 and first_turn <= 0.0
			and lens.global_basis.z.dot(stage.global_basis.z.normalized()) > 0.9, [seen, first_turn])
	# Sight only: no body or area where the wheel is drawn, and a fighter in
	# front of it on the dock keeps its health and its place.
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * reach, 2.0 * reach, depth.y - depth.x) * H
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, stage.to_global(hub + Vector3(0, 0, (depth.x + depth.y) / 2.0)))
	query.collision_mask = 0xFFFFFFFF
	query.collide_with_areas = true
	var hits := root.world_3d.direct_space_state.intersect_shape(query)
	var actor := _fighter(Vector3(hub.x * H, 0.1, 0))
	await _ticks(hz / 2)
	var place := actor.pelvis.global_position.x
	await _ticks(2 * hz)
	_check("W/wheel/sight_only", hits.is_empty() and actor.health == 100 and not actor.knocked_down
			and absf(actor.pelvis.global_position.x - place) < 0.05,
			[hits.size(), actor.health, actor.pelvis.global_position.x - place])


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
			_dummies()
		print("[HAZARDS] ", label, " ", cases.size())
	await _motion()
	await _ride()
	await _parity()
	await _wheel()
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
