extends SceneTree
## Headless Jolt lab. The three JSON fences in gameplay_physics_1to1.md are
## the only source of measurement data. P checks never enter the capture score.

const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Match = preload("res://scenes/matches/glade_match.tscn")
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const H := 1.70
var hz := 120
var step := 2
var lab: Node3D
var probes: Dictionary
var tracks: Array
var events := {}
var results := {}
var failures := 0
var matched := 0
var measured := 0
var agreed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Godot consumes --fixed-fps before exposing script arguments.
	# Read its frame period once and explicitly set the physics rate.
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	var path := ProjectSettings.globalize_path("res://").path_join("../research/spec/gameplay_physics_1to1.md")
	var blocks := FileAccess.get_file_as_string(path).split("```json")
	if blocks.size() != 4 or hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[PHYSICS_1TO1] FAIL requires spec JSON, Jolt and 60 or 120 Hz")
		quit(1)
		return
	tracks = JSON.parse_string(blocks[1].get_slice("```", 0))
	for row in JSON.parse_string(blocks[2].get_slice("```", 0)):
		events[row[0]] = row
	probes = JSON.parse_string(blocks[3].get_slice("```", 0))
	seed(int(probes.seed))
	print("Jolt ", Engine.get_version_info().string, " ", OS.get_processor_name(),
		" separate_thread=", ProjectSettings.get_setting("physics/3d/run_on_separate_thread"), " seed=", probes.seed)
	await physics_frame
	await _impulses()
	await _rotors()
	if results.size() != 1200:
		printerr("Incomplete fixture matrix ", results.size())
		failures += 1
	await _materials()
	await _attachments()
	await _replays()
	await _stages()
	await _modes()
	await _props()
	await _combat()
	await _recovery()
	await _landmarks()
	await _locomotion()
	await _contact_edges()
	_finish()


func _finish() -> void:
	if lab:
		lab.free()
	for key in events:
		var e: Array = events[key]
		print("NEEDS_FIXTURE %s %s %d-%d" % [key, e[1], e[2], e[3]])
	print("U ", ", ".join(probes.unknown), ", terminal_velocity")
	if events.keys() != ["statue.full","fish.roll"] or measured != 1496 or results.size() != 3086:
		printerr("Incomplete coverage. Check the event and case manifests.")
		failures += 1
	var path := "res://.godot/physics_1to1_%d.json" % hz
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({
			"engine": Engine.get_version_info().string, "rate": hz, "seed": probes.seed,
			"missing": events, "unknown": probes.unknown,
			"columns": ["evidence","passed","actual","expected","sample_tick"],
			"cases": results
		}))
		file.close()
	else:
		printerr("Unable to write ", path)
		failures += 1
	print("capture=%d/%d controlled=%d report=%s" % [agreed, measured, results.size()-measured, ProjectSettings.globalize_path(path)])
	var status := "PASS" if failures == 0 else "FAIL"
	print("[PHYSICS_1TO1] %s cases=%d matched=%d/%d rate=%dhz" % [status, results.size(), matched, results.size(), hz])
	quit(0 if failures == 0 else 1)


func _record(id: String, ok: bool, actual, expected, evidence := "P", tick := -1) -> void:
	id += "/%d" % hz
	if results.has(id):
		printerr("Duplicate ", id)
		failures += 1
		return
	results[id] = [evidence, ok, actual, expected, tick]
	matched += int(ok)
	if evidence != "P":
		measured += 1
		agreed += int(ok)
	if not ok:
		failures += 1
		if failures <= 20:
			printerr(id, " actual=", actual, " expected=", expected, " tick=", tick)


func _reset() -> void:
	if lab:
		lab.free()
	lab = Node3D.new()
	root.add_child(lab)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _body(mass_kg: float, inertia: Vector3, origin := Vector3.ZERO) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass_kg
	body.inertia = inertia
	body.position = origin
	body.can_sleep = false
	body.gravity_scale = 0
	body.collision_layer = 0
	body.collision_mask = 0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.1
	body.add_child(shape)
	lab.add_child(body)
	return body


func _copies(row: Array) -> Array:
	return [row[0]] if row[1] == 1 else [row[0]+"L", row[0]+"R"]


# §7C. One free body per command. The comparison covers all six velocity
# components, including forbidden coupling into the other five axes.
func _impulses() -> void:
	_reset()
	var jobs := []
	for row in probes.bodies:
		var kg := float(row[2])
		var length := float(row[3]) * H / 335
		var width := float(row[4]) * H / 335
		var ix := kg * (length*length + width*width) / 20
		var moment := Vector3(ix, kg*width*width/10, ix)
		for part in _copies(row):
			for axis in 3:
				for side in probes.sign:
					for family in ["linear", "angular"]:
						for speed in (probes.linear_dv if family == "linear" else probes.angular_dw):
							var body := _body(kg, moment)
							var command: Vector3 = AXES[axis] * side * speed
							var id := "%s/P/0/1/%s_%s_%+.1f" % [family, part, probes.axes[axis], side*speed]
							var linear := Vector3.ZERO
							var angular := Vector3.ZERO
							if family == "linear":
								linear = command
								body.apply_central_impulse(command * kg)
							else:
								angular = command
								body.apply_torque_impulse(command * moment)
							jobs.append([id, body, linear, angular])
		# Retire each body type before allocating the next impulse batch.
		await physics_frame
		_check_impulses(jobs)
		jobs.clear()
		_reset()


func _check_impulses(jobs: Array) -> void:
	for job in jobs:
		var body: RigidBody3D = job[1]
		var ok := body.linear_velocity.distance_to(job[2]) <= float(probes.tolerance.linear_mps) and body.angular_velocity.distance_to(job[3]) <= float(probes.tolerance.angular_radps)
		_record(job[0], ok and body.transform.is_finite(), [body.linear_velocity, body.angular_velocity], [job[2], job[3]])


class Rotor:
	var id: String
	var body: RigidBody3D
	var axis: Vector3
	var origin: Vector3
	var limit := 0.0
	var extra := 0.0
	var wn := 24.0
	var zeta: float
	var angle := 0.0
	var peak := 0.0
	var settled := 0
	var gap := 0.0
	var error := 0.0
	var bad := -1


# A hinge at the COM isolates a single signed stop, locking the other
# five degrees of freedom. Unwrap by integrating the signed basis change.
func _rotors() -> void:
	_reset()
	var jobs: Array[Rotor] = []
	for row in probes.joints:
		for part in _copies(row):
			for axis in 3:
				for side in probes.sign:
					for over in probes.stop_overdrive_deg:
						var r := Rotor.new()
						r.id = "stop/P/0/60/%s_%s_%+d_%d" % [part, probes.axes[axis], side, over]
						r.axis = AXES[axis]
						r.origin = Vector3(jobs.size() % 20, floori(jobs.size()/20.0), 0)
						r.body = _body(1, Vector3.ONE, r.origin)
						r.zeta = row[6]
						var lo := deg_to_rad(row[2] if axis == 0 else -row[6-axis])
						var hi := deg_to_rad(row[3] if axis == 0 else row[6-axis])
						r.limit = lo if side < 0 else hi
						r.extra = deg_to_rad(side * over)
						var pin := HingeJoint3D.new()
						pin.position = r.origin
						pin.basis = Basis(AXES[(axis+1)%3], AXES[(axis+2)%3], r.axis)
						pin.node_a = NodePath("../" + r.body.name)
						pin.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
						# Node A turns relative to the world, so negate and swap.
						pin.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -hi)
						pin.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, -lo)
						lab.add_child(pin)
						jobs.append(r)
	for axis in 3:
		for wn in probes.drive_wn:
			for initial in probes.drive_initial_deg:
				for zeta in probes.drive_zeta:
					var r := Rotor.new()
					r.id = "balance/P/0/60/%s_%d_%+d_%.2f" % [probes.axes[axis], wn, initial, zeta]
					r.axis = AXES[axis]
					r.body = _body(2, Vector3.ONE * 0.25)
					r.wn = wn
					r.zeta = zeta
					r.angle = deg_to_rad(initial)
					r.body.basis = Basis(r.axis, r.angle)
					jobs.append(r)
	for tick in range(1, hz+1):
		for r in jobs:
			var target := (r.limit + r.extra) * minf(1, 2.0*tick/hz)
			var speed := r.body.angular_velocity.dot(r.axis)
			var accel := r.wn*r.wn*(target-r.angle) - 2*r.zeta*r.wn*speed
			r.body.apply_torque(r.axis * r.body.inertia.x * clampf(accel, -300, 300))
		await physics_frame
		for r in jobs:
			var prev := r.angle
			var ref := Vector3.UP if r.axis == Vector3.RIGHT else Vector3.RIGHT
			var angle := ref.signed_angle_to(r.body.basis * ref, r.axis)
			r.angle += angle_difference(prev, angle)
			var err := absf(rad_to_deg(r.angle - r.limit))
			r.gap = maxf(r.gap, r.body.position.distance_to(r.origin))
			r.peak = maxf(r.peak, absf(rad_to_deg(r.angle)))
			var tol := float(probes.tolerance.stop_deg if r.limit else probes.tolerance.settled_deg)
			if err > tol:
				r.settled = tick + 1
			var bad := not r.body.transform.is_finite() or not r.body.angular_velocity.is_finite() or r.gap > float(probes.tolerance.joint_gap_m)
			if r.limit and (r.angle * signf(r.limit) < -0.01 or tick > hz*0.9):
				bad = bad or err > tol
				r.error = maxf(r.error, err)
			elif not r.limit and tick == 1:
				bad = bad or absf(r.body.angular_velocity.dot(r.axis) + prev*r.wn*r.wn/hz) > 0.001
			if bad and r.bad < 0:
				r.bad = tick
	for r in jobs:
		_record(r.id, r.bad == -1 and r.settled <= hz, [rad_to_deg(r.angle), r.error, r.gap, r.peak, r.settled], rad_to_deg(r.limit), "P", r.bad)


func _floor(degrees := 0.0, depth := 4.0) -> void:
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(60, 1, depth)
	collider.position.y = -0.5
	ground.rotation.z = deg_to_rad(degrees)
	ground.add_child(collider)
	lab.add_child(ground)


func _actor(x := 0.0, side := 1, y := 0.0, z := 0.0) -> Fighter:
	var actor := Fighter.new()
	actor.position = Vector3(x, y, z)
	actor.facing = side
	lab.add_child(actor)
	return actor


func _event(key: String, value: float) -> void:
	var e: Array = events[key]
	var actual := value * 60 / hz if e[7] == "F60" else value
	var ok := is_finite(actual) and actual >= float(e[5]) and (e[6] == null or actual <= float(e[6]))
	_record("event/%s/%d/%d/%s" % [e[1], e[2], e[3], key], ok, actual, e.slice(5), "O/B")
	events.erase(key)


func _windows(tr: Dictionary, samples: Array[Vector3]) -> void:
	var scale := H / float(tr.H)
	var count := 0
	var before := failures
	var worst := Vector2.ZERO
	var span := ["", ""]
	for i in tr.xy.size():
		if tr.xy[i] == null:
			continue
		for j in range(i+4, tr.xy.size(), 2):
			if tr.xy[j] == null:
				continue
			var p: Array = tr.xy[i]
			var q: Array = tr.xy[j]
			var delta := Vector2(q[0]-p[0], p[1]-q[1]) * scale
			var tol := Vector2.ONE * 2 * float(tr.edge) * scale + delta.abs() * (0.25 if tr.id == "fly" else 0.15)
			var d := samples[j] - samples[i]
			var actual := Vector2(d.x, d.y)
			var err := (actual - delta).abs()
			var id := "track/%s/%d/%d/%s" % [tr.src, tr.n+i, tr.n+j, tr.id]
			for axis in 2:
				if err[axis] > worst[axis]:
					worst[axis] = err[axis]
					span[axis] = "%d-%d" % [tr.n+i, tr.n+j]
			var sample_tick := roundi((tr.ms[j]-tr.ms[0])*hz/1000.0) if tr.has("ms") else j*step
			_record(id, actual.is_finite() and err.x <= tol.x and err.y <= tol.y, actual, [delta, tol], "B", sample_tick)
			count += 1
	print(tr.id, " windows=", count, " misses=", failures-before, " max_m=", worst, " at ", span)


func _mode(title: String, a: Fighter, b: Fighter):
	var mode = preload("res://scripts/matches/glade_match.gd").MODES[title].new()
	lab.add_child(mode)
	var players: Array[Fighter] = [a, b]
	mode.setup(lab, players, 180, 0)
	return mode


# Input log v1. No stick samples exist. Inputs below are fixed hypotheses,
# independent of the displacement oracle. Mark hat 0.16 m above head centre,
# use the effect emitter for Firefly and the prop centres for loose bodies.
func _replays() -> void:
	var requested := hz
	var samples := await _captures(true)
	for rate in [requested, 180-requested]:
		hz = rate
		step = hz / 60
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var repeat := await _captures(false)
		hz = requested
		for tr in tracks:
			var same: bool = rate == requested
			var tol := float(probes.tolerance.repeat_m) if same else 0.12*H
			var worst := 0.0
			var bad := -1
			for i in tr.xy.size():
				var delta: float = samples[tr.id][i].distance_to(repeat[tr.id][i])
				if (not is_finite(delta) or delta > tol) and bad < 0:
					bad = i
				worst = maxf(worst,delta)
			var id := "repeat/%s/%d/%d/%s_%d" % [tr.src,tr.n,tr.n+tr.xy.size()-1,tr.id,rate]
			_record(id,bad<0,worst,tol,"P",bad)
	step = requested / 60
	Engine.physics_ticks_per_second = requested
	await physics_frame


func _captures(score: bool) -> Dictionary:
	var traces := {}
	for tr in tracks:
		_reset()
		_floor()
		var a := _actor(0, -1 if tr.id in ["ball","dodge"] else 1)
		var obj: RigidBody3D
		var release := Vector3.ZERO
		match tr.id:
			# Preserve the 2.20 m/s approach speed across walk cadence changes.
			"jump": a.set_move(-2.20 / Fighter.WALK)
			"approach": a.set_move(-0.8, true)
			"run": a.set_move(0.78, true)
		await _ticks(24*step if tr.id == "run" else 30*step)
		match tr.id:
			"jump": a.press(&"jump")
			"run":
				_crouch(a)
				a.set_move(1, true)
			"ball":
				a.press(&"lightning_ball", Vector2(-4.3,15.1), true)
				await _ticks(91*step)
				if score:
					_event("lightning.ready", a.frame*step)
				a.release_action()
				await _ticks(6*step+1)
			"fly":
				a.press(&"firefly", Vector2(2,10))
				await _ticks(4*step)
			"fish", "dodge":
				var fish: bool = tr.id == "fish"
				var mode = _mode("Capture the Fish" if fish else "Dodgeball", a, _actor(12))
				obj = mode.prop
				mode.handle_input(0, &"grab", Vector2.ZERO)
				a.press(&"throw", Vector2(13.6,6.2) if fish else Vector2(-22.2,6.8))
				await _ticks(8*step+1)
				release = mode.previous
		var samples: Array[Vector3] = []
		var elapsed := 1 if obj else 0
		var land := -1
		var apex := 0
		for i in tr.xy.size():
			var target := roundi((tr.ms[i]-tr.ms[0])*hz/1000.0) if tr.has("ms") else roundi(i*1001*hz/60000.0)
			while elapsed < target:
				if tr.id == "run":
					# Start braking before the observed belt reversal.
					if elapsed == roundi(15.5*step):
						a.set_move(-1,true)
					if elapsed == 26*step:
						a.press(&"grab", Vector2(-1,-0.65))
				if tr.id == "jump" and elapsed == 12*step:
					a.set_move(-1,true)
				if tr.id == "approach":
					if elapsed == 9*step:
						a.set_move(0)
					if elapsed == 19*step:
						a.set_move(-0.55)
				await physics_frame
				elapsed += 1
				if tr.id == "jump" and a.grounded and land < 0:
					land = elapsed
			var point: Vector3 = a.bodies.Head.to_global(Vector3.UP * 0.16)
			if obj:
				point = obj.global_position if i else release
			elif tr.id == "ball":
				point = a._projectiles[0].position if a._projectiles else Vector3.INF
			elif tr.id == "fly":
				point = a._tip()
			samples.append(point)
			if point.y > samples[apex].y:
				apex = i
		traces[tr.id] = samples
		if not score:
			continue
		if tr.id == "jump":
			_event("jump.lift", step if samples[1].y > samples[0].y else -1)
			_event("jump.apex", apex*step)
			_event("jump.land", land-step)
			_event("jump.rise", samples[apex].y-samples[0].y)
		if tr.id == "run":
			_event("run.speed", (samples[20].x-samples[0].x)*3)
		_windows(tr, samples)
	return traces


# T 5350 starts mid-stride, knees flexed. Register the compressed pose once
# at t=0, rotating both leg segments about their bind anchors.
func _crouch(a: Fighter) -> void:
	for i in a._parts.size():
		var body := a._parts[i]
		body.position = a._rest[i] - Vector3.UP * 0.26
		body.rotation = Vector3.ZERO
		body.linear_velocity = Vector3(5.2, 2.5, 0)
		body.angular_velocity = Vector3.ZERO
		if body.name.begins_with("Thigh") or body.name.begins_with("Shin"):
			var parent := a._parents[i]
			body.rotation.z = deg_to_rad(45 if body.name.begins_with("Thigh") else -45)
			body.position = a._parts[parent].to_global(a._anchors[i] - a._rest[parent])
			body.position += body.basis * (a._rest[i]-a._anchors[i])


func _ray(point: Vector3, above: float, below: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP*above, point - Vector3.UP*below, 3)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _stages() -> void:
	# Study datum and support node. L4 registers the bridge centre to L1.
	var plates := {
		"glade": ["glade",310,307,"LowerDeck"],
		"whale": ["whale_restaurant",320,287,"Floor"],
		"lion": ["lion_temple",376.5,129+54*155/46.25,"Bridge"],
		"forest": ["staring_forest",320,330,"Beam"],
		"village": ["village",320,291,"Floor"],
		"park": ["city_park",320,325,"Floor"],
		"mill": ["windmill",320,280,"MillDeck"],
		"hideout": ["ninja_hideout",320,314,"UpperLeft"],
	}
	for row in probes.stage_lines:
		_reset()
		var plate: Array = plates[row[0]]
		var stage = load("res://scenes/stages/%s.tscn" % plate[0]).instantiate()
		if row[0] != "forest":
			stage.scale = Vector3.ONE * H
		lab.add_child(stage)
		await physics_frame
		for t in probes.line_fraction:
			var u := lerpf(row[3], row[5], t)
			var v := lerpf(row[4], row[6], t)
			if row[0] == "glade" and t == 0.5:
				v = 216
			var p := Vector3(u-plate[1], plate[2]-v, 0) * H / float(row[2])
			for clearance in probes.spawn_clearance_m:
				var surface := _ray(p, H*0.2, H*0.2)
				var hit := _ray(surface.get("position", p), clearance, H*0.2)
				var y := float(hit.position.y) if hit else INF
				var id := "support/%s/0/1/%s_%.1f_%.2f" % [row[1],row[0],t,clearance]
				_record(id, hit.get("collider") == stage.get_node(plate[3]) and absf(y-p.y) <= 0.2*H, y, [p.y, 0.2*H])
		match row[0]:
			"mill":
				var sail: Node3D = stage.get_node("Scenery/sailwood")
				var start := sail.rotation.z
				await _ticks(2*hz)
				_event("mill", rad_to_deg(angle_difference(start,sail.rotation.z)))
			"lion":
				var pendulum: Area3D = stage.get_node("Pendulum")
				for i in 2*hz:
					if pendulum.rotation.z < -0.66:
						break
					await physics_frame
				var start := pendulum.rotation.z
				await _ticks(roundi(1.368*hz))
				_event("lion", rad_to_deg(pendulum.rotation.z-start))
			"whale":
				var wet := []
				stage.water_entered.connect(func(body): wet.append(body))
				for x in [-10.0, 9.0]:
					var body := _body(1, Vector3.ONE, Vector3(x,1,0))
					body.collision_layer = 4
					body.collision_mask = 1
					body.gravity_scale = 1
				await _ticks(hz)
				_record("water/W1/0/60/dock_exits", wet.size() == 2 and wet[0] != wet[1], wet.size(), 2)
			"park":
				for side in [-1,1]:
					var roof := _ray(Vector3(side*7,3.7,0), 1.5, 1.5)
					_record("roof/P1/0/1/%d" % side, roof and roof.collider.is_in_group("one_way_platform"), roof.get("position"), "roof")
			"glade":
				var a := _actor(-2.5,1,2.60)
				await _ticks(30*step)
				var on_deck := a.grounded and a._on_deck
				a.press(&"jump",Vector2(0,-1))
				await _ticks(hz)
				_record("drop/T/1798/1858/lower", on_deck and a.grounded and not a._on_deck and a.pelvis.position.y < 1.1, a.pelvis.position, "deck to ground")


func _modes() -> void:
	_reset()
	_floor()
	lab.name = "CityPark"
	# The courtyard hill ends 6.6 m left of the origin (1uev 29 s). Wait outside it.
	var a := _actor(-7.6)
	var b := _actor()
	var hill = _mode("King of the Hill",a,b)
	await _ticks(30*step)
	hill.scores = PackedInt32Array([23,32])
	# K 1110–1170 (29.97 fps = 2.002 s): P2 Free Poses (2x) on City Park hill -> +10 pts.
	b.free_pose = true
	for i in 2*hz:
		hill.tick(1.0/hz,false)
		await physics_frame
	b.free_pose = false
	_event("hill.solo",hill.scores[1]-32)
	# Unposed K 1356–1417 cadence: 2.5 pts/s -> +5 pts over 2 s.
	hill.scores[1] = 52
	for i in 2*hz:
		hill.tick(1.0/hz,false)
		await physics_frame
	_record("hill/K/1356/1417/unposed", hill.scores[1] == 57, hill.scores[1], 57)
	a.set_move(1,true)
	await _ticks(52*step)
	a.set_move(0)
	hill.scores[1] = 51
	for i in 150*step:
		hill.tick(1.0/hz,false)
		await physics_frame
	_event("hill.pause",hill.scores[1]-51)
	_record("hill/K/1110/1345/other", hill.scores[0] == 23 and hill.holder == -1, hill.scores, [23,51])
	for side in [0, 1]:
		_reset()
		_floor()
		a = _actor()
		b = _actor(6)
		lab.name = "LionTemple" if side else "Windmill"
		var fish = _mode("Capture the Fish",a,b)
		# The reference Windmill fish starts in the left field (f7fM3VLyGVg 83 s).
		# This bench has the fish next to the actor.
		fish.origin = Vector3(0, 1.1, 0)
		fish.reset_prop()
		fish.scores[0] = 10
		var got: bool = fish.handle_input(0,&"grab",Vector2.ZERO)
		fish.tick(1.0/hz,false)
		_record("carry/F/645/646/%d" % side, got and fish.prop.freeze and fish.prop.position.distance_to(a.hand_position()) < 0.01, fish.carrier, 0)
		a.press(&"throw", Vector2.RIGHT)
		await _ticks(9*step)
		# Isolate mouth crossing from flight (tested continuously in F 646).
		fish.previous = fish.basket.to_global(Vector3.UP*0.15)
		fish.prop.position = fish.basket.to_global(Vector3.DOWN*0.1)
		fish.tick(1.0/hz,false)
		if side:
			_event("fish.goal",fish.scores[0]-10)
		fish.tick(1.0/hz,false)
		_record("basket/F/658/664/%d" % side, fish.scores[0] == 20 and fish.thrower == -1 and fish.prop.position == fish.origin, fish.scores, [20,0])
	for kind in ["double","fall","repeat"]:
		_reset()
		a = _actor()
		b = _actor(3)
		var dm = _mode("Deathmatch",a,b)
		if kind == "fall":
			a.pelvis.position.y = -4
		else:
			a.health = 0
		if kind == "double":
			b.health = 0
			dm.limit = 1
		dm.tick(1.0/hz,false)
		dm.tick(1.0/hz,false)
		var expected := PackedInt32Array([int(kind=="double"),int(kind!="fall")])
		_record("dm/P/0/2/"+kind, dm.scores == expected and (kind!="double" or dm.winner==0), dm.scores, expected)
	for dodge in [false,true]:
		_reset()
		var arena := Match.instantiate()
		if dodge:
			arena.mode_name = "Dodgeball"
			arena.get_node("Glade/SpawnP1").position = Vector3(.2,.02,0)
			arena.get_node("Glade/SpawnP2").position = Vector3(2.35,.18,0)
			# A refill takes the open mark. Keep it on this flat lane for the
			# rebound below instead of the upper deck.
			for mark in ["P3","P4"]:
				arena.get_node("Glade/Spawn"+mark).position = Vector3(2.35,.18,0)
		else:
			arena.select_stage(load("res://scenes/stages/windmill.tscn"))
		lab.add_child(arena)
		await _ticks(15*step)
		a = arena.fighters[0]
		b = arena.fighters[1]
		if dodge:
			arena.mode.prop.position = a.pelvis.global_position
			arena.mode.handle_input(0,&"grab",Vector2.ZERO)
			a.press(&"throw",Vector2(a.facing,0))
		else:
			b.receive_hit(a,100,Vector3.UP)
		for i in hz:
			await physics_frame
			if b.health == 0:
				break
		_event("dodge.ko" if dodge else "dm.score",arena.hud.scores[0])
		var delay := 0
		while arena.hud.health[1] < 1 and delay < 4*hz:
			await physics_frame
			delay += 1
		_event("dodge.return" if dodge else "dm.return",delay)
		if dodge:
			await _ticks(20*step)
			# Play goes on through a KO, so the first throw can still be live.
			# Nobody can pick up a live ball.
			for i in 2*hz:
				if not arena.mode.is_armed():
					break
				await physics_frame
			b = arena.fighters[1]
			var wall := StaticBody3D.new()
			var box := CollisionShape3D.new()
			box.shape = BoxShape3D.new()
			box.shape.size = Vector3(0.2,6,2)
			wall.position = b.pelvis.global_position + Vector3.RIGHT*1.95
			wall.add_child(box)
			lab.add_child(wall)
			# A KO no longer resets the ball. Settle it so P2 can take it.
			arena.mode.reset_prop()
			# The event is P1's change across P2's rebound: reference stays 5 and 0. P1's own
			# first ball may have come back and cost him his 5 points before this.
			var before: int = arena.hud.scores[0]
			arena.mode.prop.position = b.pelvis.global_position
			var took: bool = arena.mode.handle_input(1,&"grab",Vector2.ZERO)
			b.press(&"throw",Vector2.RIGHT)
			var returned := false
			for i in hz:
				await physics_frame
				if arena.mode.prop.linear_velocity.x < -3:
					returned = true
				if b.health == 0:
					break
			_record("dodge/B/17640/17671/return",took and returned and b.health==0,b.health,0)
			_event("dodge.rebound",arena.hud.scores[0]-before if b.health==0 else INF)
			delay = 0
			while arena.hud.health[1] < 1 and delay < 2*hz:
				await physics_frame
				delay += 1
			_event("dodge.second",delay)


func _props() -> void:
	for kind in ["staff","nunchaku","shuriken","clay_pot","gold_pot","crate","fish","noodles"]:
		_reset()
		_floor()
		var a := _actor()
		await _ticks(20*step)
		var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
		lab.add_child(item)
		var got := item.pickup(a)
		await _ticks(12*step)
		var gap := item.position.distance_to(a._tip())
		_record("grip/T/3739/3745/"+kind, got and gap < 0.16 and not item.pickup(a), gap, "<0.16m exclusive")
		if kind == "noodles":
			a.health = 65
			item.consume()
			_event("food",a.health-65)
			_record("food/T/7780/7840/chi",a.chi==1 and not a.held_prop,a.chi,1)
			continue
		if kind == "staff":
			item.swing(Vector2.RIGHT.rotated(deg_to_rad(46)))
			await _ticks(24*step)
			var angle := item.rotation.z
			item.swing(Vector2.RIGHT)
			await _ticks(12*step)
			_event("staff",rad_to_deg(absf(item.rotation.z-angle)))
		if kind == "nunchaku":
			item.swing(Vector2(0,1))
			await _ticks(20*step)
			_record("swing/Pict/2128/2136/link",item.get_node("FreeHandle").global_transform.is_finite() and absf(item.rotation.z)>1,item.rotation.z,"raised")
			# The physical handle can still be close to the hand on the
			# interruption tick. Measure visible separation independently.
			a.receive_hit(_actor(3),5,Vector3.LEFT)
			var lost := -1
			for tick in range(1,10*step+1):
				await physics_frame
				if not item.grip and item.position.distance_to(a._tip())>0.06:
					lost = tick
					break
			_event("nunchaku",lost)
			_record("disarm/Pict/2142/2144/interrupt",not item.holder and not item.grip,item.available(),true)
			continue
		var start := item.position
		var v := item.throw_speed
		item.throw_prop(Vector2(1,0.25))
		await _ticks(4*step)
		var vx := (item.position.x-start.x)*15
		_record("arc/T/3792/3796/"+kind, item.available() and absf(vx-v) < 0.12*v and item.linear_velocity.y < 0.25*v, [vx,item.linear_velocity],v)
		if kind=="shuriken":
			_record("speed/M/19023/19024/star",absf(vx-32)<12.8,vx,[19.2,44.8],"B")
		if item.fragments:
			var threshold := item.break_impulse
			var below := item.shatter(threshold-0.01)
			var at := item.shatter(threshold)
			var twice := item.shatter(threshold*2)
			_record("fracture/T/3801/3803/"+kind,not below and at and not twice,[below,at,twice],[false,true,false])
			if kind == "clay_pot":
				var debris := lab.get_child(-1)
				var age := 0
				while is_instance_valid(debris) and age < 2*hz:
					await physics_frame
					age += 1
				_event("pot.persistence",age if not is_instance_valid(debris) else -1)


func _finite(a: Fighter) -> bool:
	for body in a.bodies.values():
		if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite() or absf(body.position.z) > 0.001:
			return false
	return true


# Hit points and input locks are current gameplay contracts (P). Only
# measured landmarks enter _event. Airborne variants use the same commands.
func _combat() -> void:
	var moves := {
		"punch":[5,8,11,6], "heavy_punch":[6,6,16,12], "kick":[7,4,11,8],
		"heavy_kick":[4,5,11,14], "grab":[12,6,5,0], "slam":[60,12,12,15],
		"firefly":[4,22,12,16], "lightning_ball":[24,1,20,16],
		"air_punch":[5,8,11,6], "flying_kick":[7,4,11,8],
	}
	# All combatants lock their Z axis. Run disjoint lanes concurrently,
	# keeping the radial ground wave in the main arena at Z = 0.
	for side in [-1,1]:
		_reset()
		_floor(0, 44)
		var complete := []
		var lane := 0
		for label in moves:
			if label != "slam":
				lane += 2
			_duel(label, moves[label], side, 0 if label=="slam" else lane, complete)
		for tick in 145*step:
			await physics_frame
			if complete.size() == moves.size():
				break
		if complete.size() != moves.size():
			printerr("Incomplete duels ", complete)
			failures += 1
	_reset()
	_floor()
	var hero := _actor()
	var foe := _actor(5)
	await _ticks(24*step)
	hero.health = 30
	hero.chi = 5
	hero.press(&"meditate",Vector2.ZERO,true)
	var pulses := []
	var hp := hero.health
	for tick in 190*step:
		await physics_frame
		if hero.health != hp:
			pulses.append(tick)
			hp = hero.health
	_record("chi/T/8246/8463/heal",pulses.size()==3 and hp==90,[pulses,hp],"3 x 20")
	_event("meditate.step1",pulses[1]-pulses[0] if pulses.size()==3 else -1)
	_event("meditate.step2",pulses[2]-pulses[1] if pulses.size()==3 else -1)
	_event("meditate.orbs",hero.chi)
	hero.release_action()
	await _ticks(30*step)
	hero.press(&"lightning_ball",Vector2(1,.14),true)
	await _ticks(25*step)
	_record("chi/G/32010/32058/hold",hero.chi==0 and hero._projectiles.is_empty(),hero.chi,0)
	hero.release_action()
	await _ticks(40*step)
	_record("chi/P/0/40/charged",foe.health==80,foe.health,80)
	for move in [&"slam",&"lightning_ball",&"meditate",&"firefly"]:
		hero.press(move)
		await _ticks(3*step)
		_record("chi/P/0/3/"+move,hero.action==&"" and hero.chi==0,hero.action,"empty")
	for duration in [14,48]:
		_reset()
		_floor()
		hero = _actor()
		foe = _actor(1)
		await _ticks(20*step)
		hero.press(&"guard")
		await _ticks(3*step)
		var protected := 0
		for tick in (duration+8)*step:
			if tick == (duration-2)*step:
				hero.release_action()
			# Probe the cone continuously without exhausting the guard meter.
			var took := hero.receive_hit(foe,0,Vector3.ZERO)
			if took:
				hero.receive_hit(foe,1,Vector3.ZERO)
				break
			protected += 1
			await physics_frame
		_record("guard/P/0/%d/damage" % duration,hero.health==99,hero.health,99)
		_event("guard.short" if duration==14 else "guard.long",protected)


func _duel(label: String, spec: Array, side: int, lane: int, complete: Array) -> void:
	var move: StringName = {"air_punch":"punch","flying_kick":"kick"}.get(label,label)
	var air := move != StringName(label)
	var a := _actor(0,side,0,lane)
	var range_m: float = {"firefly":3.7,"lightning_ball":3.7,"slam":1.41,"heavy_kick":1.26}.get(label,0.86)
	var b := _actor(side*range_m,-side,0,lane)
	var id := "combat/P/0/90/%s_%d_" % [label,side]
	await _ticks(24*step)
	if air:
		a.press(&"jump")
		b.press(&"jump")
		await _ticks(17*step)
	# Chi moves start with full orbs. The slam row is the charged one.
	var spends: bool = label == "slam" or spec[3] >= 16
	a.chi = 5 if spends else 1
	a.press(move)
	var active := -1
	var hit := -1
	var end := -1
	var raised := -1
	var chest := Vector3.ZERO
	var chord := Vector3.ZERO
	var reach := 0.0
	var active_ticks := 0
	var withdrawal := -1
	var hand_x := 0.0
	var window: Vector3i = Fighter.WINDOWS[move]
	var finite := true
	for tick in range(1,90*step+1):
		await physics_frame
		finite = finite and _finite(a) and _finite(b)
		if label == "punch" and withdrawal < 0 and a._motion.phase == &"recovery":
			withdrawal = tick - 1
			hand_x = a.hand_position().x
		if active < 0 and a._phase_started:
			active = tick-1
		if a._phase_started and a.frame <= window.x+window.y:
			active_ticks += 1
			reach = maxf(reach,(a._tip().x-a.pelvis.position.x)*side)
		if hit < 0 and (b.health < 100 or b.held_by):
			hit = tick
			chest = b.bodies.Torso.position
		if hit >= 0 and tick == hit+10*step:
			chord = (b.bodies.Torso.position-chest)*6
		if b.held_by and b.pelvis.position.y > 1.42 and raised < 0:
			raised = tick
		if a.action == &"":
			end = tick
			break
	var expected_end: int = (spec[0]+spec[1]+spec[2])*step
	if move == &"firefly" and hit >= 0:
		expected_end = hit - 1 + spec[2]*step
	_record(id+"phase", active==spec[0]*step and end==expected_end,[active,end],[spec[0]*step,expected_end])
	if move != &"firefly":
		_record(id+"active", active_ticks == spec[1]*step, active_ticks, spec[1]*step)
	# The swept collider extends beyond the tip. This is a gameplay
	# envelope check, not a rendered knuckle measurement.
	var lengths := {"punch":1.17,"air_punch":1.0,"flying_kick":0.9,"heavy_kick":1.06,"grab":0.9}
	if label in lengths:
		var outer := reach + (0.22 if move==&"grab" else 0.145)
		_record(id+"reach", absf(outer-lengths[label]) <= 0.2*lengths[label], outer, [lengths[label],0.2])
	_record(id+"contact", hit>=0 and hit>=active and b.health==100-spec[3] and finite,[hit,b.health,reach],100-spec[3])
	if not spends and move != &"grab":
		_record(id+"gain",a.chi==1 and is_equal_approx(a.taunt_charge,0.30) and side*chord.x>0,[a.chi,a.taunt_charge,chord],"0.30 orb, forward")
	if side==1:
		match label:
			"punch":
				_event("punch.out",active)
				# T6607 starts recovery. Require the fist to withdraw before reset.
				var retract := end - withdrawal if withdrawal >= 0 and a.hand_position().x < hand_x else -1
				_event("punch.retract",retract)
			"heavy_punch": _event("rising.flash",hit)
			"heavy_kick":
				_event("kick.low",hit)
				_event("kick.launch",chord.length())
				_event("kick.angle",rad_to_deg(atan2(chord.y,chord.x)))
			"grab": _event("grip.raise",raised)
			"slam": _event("slam.second",active)
	if label == "grab":
		a.press(&"throw")
		var released := -1
		var pivot := -1
		var back := 0.0
		for tick in range(1,28*step+1):
			await physics_frame
			# The draw ends when the captive's chest reverses direction.
			var offset := side * (b.bodies.Torso.position.x - a.pelvis.position.x)
			if b.held_by and offset < back:
				back = offset
				pivot = tick
			if not b.held_by and released < 0:
				released = tick-1
				chest = b.bodies.Torso.position
			if released >= 0 and tick == released+1+6*step:
				chord = (b.bodies.Torso.position-chest)*10
				break
		_record(id+"throw",released>=0 and b.health==86 and side*chord.x>0,[released,b.health,chord],"free, 14 HP, forward")
		if side==1:
			_event("throw.release",released - pivot if pivot >= 0 else -1)
			_event("throw.speed",chord.length())
			_event("throw.angle",rad_to_deg(atan2(chord.y,chord.x)))
	a.free()
	b.free()
	complete.append(label)


func _recovery() -> void:
	for slope in [-12,0,12]:
		for speed in [2.0,4.0]:
			_reset()
			_floor(slope)
			var a := _actor()
			var b := _actor(-6)
			await _ticks(30*step)
			var up := a.grounded and a.bodies.Torso.basis.y.y > 0.9
			a.receive_hit(b,10,Vector3(speed,3,0),true,false,Fighter.HitTier.SWEEP_KNOCKDOWN)
			var first := -1
			var flat := -1
			var finite := true
			for tick in range(1,105*step+1):
				await physics_frame
				finite = finite and _finite(a)
				if flat < 0 and a.bodies.Head.position.y <= a.pelvis.position.y+0.24:
					flat = tick
				if not a.knocked_down and a.grounded and a.bodies.Torso.basis.y.y > 0.86 and a.bodies.Head.position.y > a.pelvis.position.y+0.5:
					first = tick
					break
			_record("recover/P/0/105/%d_%.1f" % [slope,speed], up and finite and flat>0 and first>=26*step and first<=90*step,[up,flat,first],"upright by F90")
	_reset()
	_floor()
	var victim := _actor()
	var attacker := _actor(3)
	await _ticks(24*step)
	for i in 2:
		victim.receive_hit(attacker,6,Vector3.LEFT)
		victim.press(&"punch")
		await _ticks(18*step)
	_record("stun/P/0/36/refresh",victim.health==88 and victim.in_hitstun() and not victim.knocked_down and victim.action==&"",[victim.health,victim.in_hitstun()],"second hit renews lock")


# §7D. Free rotation would convert lateral motion to spin and make slip
# dependent on shape. Measure the first reflected speed before a second hit.
func _materials() -> void:
	_reset()
	var jobs := []
	for g in probes.gravity_down:
		for mu in probes.contact_mu:
			for e in probes.contact_e:
				var material := PhysicsMaterial.new()
				material.friction = mu
				# Godot adds the two surfaces’ bounce coefficients.
				material.bounce = e * 0.5
				var pad := StaticBody3D.new()
				pad.physics_material_override = material
				pad.position = Vector3(jobs.size()*4,-0.25,0)
				var box := CollisionShape3D.new()
				box.shape = BoxShape3D.new()
				box.shape.size = Vector3(3.9,0.5,1)
				pad.add_child(box)
				lab.add_child(pad)
				var body := _body(1,Vector3.ONE,pad.position+Vector3.UP*1.35)
				body.collision_mask = 1
				body.gravity_scale = g/20
				body.linear_velocity = Vector3.RIGHT*2
				body.lock_rotation = true
				body.physics_material_override = material
				jobs.append({"body":body,"g":g,"mu":mu,"e":e,"vy":0.0,"y":1.1,"done":false,"bad":-1})
	for tick in range(1,hz+1):
		await physics_frame
		for job in jobs:
			if job.done:
				continue
			var b: RigidBody3D = job.body
			var v := b.linear_velocity
			var y := b.position.y
			var energy := 0.5*v.length_squared() + float(job.g)*(y-0.1)
			var contact: bool = v.y > job.vy
			if not b.transform.is_finite() or not v.is_finite() or energy > 1.05*(job.g+2) or (not contact and y>job.y):
				job.bad = tick
			if contact:
				job.done = true
				var rebound: float = maxf(0, v.y) / maxf(0.01,-job.vy)
				var id := "material/P/0/60/g%d_mu%.1f_e%.2f" % [job.g,job.mu,job.e]
				var ok: bool = job.bad<0 and absf(rebound-job.e)<0.12 and absf(v.x)<=2.01
				ok = ok and (absf(v.x-2)<0.01 if job.mu==0 else v.x < 1.8)
				_record(id,ok,[rebound,v.x,energy,tick],[job.e,job.mu,job.g+2],"P",job.bad)
			job.vy = v.y
			job.y = y
	for job in jobs:
		if not job.done:
			_record("material/P/0/60/missing_%s_%s_%s"%[job.g,job.mu,job.e],false,job.y,"impact")


# Mechanical release uses the actual primary collision shape, isolated
# from game scripts, free handles, consumable logic and arena contacts.
func _attachments() -> void:
	_reset()
	var jobs := []
	for kind in probes.items:
		var path := "props/"+str(kind)
		if kind == "pot":
			path = "props/clay_pot"
		if kind == "dodgeball":
			path = "modes/dodgeball"
		var item := load("res://scenes/"+path+".tscn").instantiate() as RigidBody3D
		var shape := item.find_children("*","CollisionShape3D",false,false)[0] as CollisionShape3D
		var bounds := shape.transform * shape.shape.get_debug_mesh().get_aabb()
		var longest := bounds.size.max_axis_index()
		for kg in probes.item_probe_kg:
			for fraction in probes.grip_fraction:
				for side in probes.sign:
					var body := _body(kg,Vector3.ONE,Vector3(0,jobs.size()*3,0))
					body.get_child(0).shape = shape.shape
					body.get_child(0).transform = shape.transform
					var local: Vector3 = bounds.get_center()+AXES[longest]*bounds.size[longest]*(fraction-0.5)
					var pin := PinJoint3D.new()
					pin.position = body.to_global(local)
					pin.node_a = NodePath("../"+body.name)
					lab.add_child(pin)
					body.apply_central_impulse(Vector3.UP*side*kg*0.25)
					var id := "release/P/0/3/%s_%.2f_%.2f_%d" % [kind,kg,fraction,side]
					jobs.append([id,body,pin,local,side,kg])
		item.free()
	await physics_frame
	for job in jobs:
		var b: RigidBody3D = job[1]
		var pin: PinJoint3D = job[2]
		job.append(pin.position.distance_to(b.to_global(job[3])))
		job.append(b.linear_velocity)
		pin.free()
	await physics_frame
	for job in jobs:
		var b: RigidBody3D = job[1]
		job.append(b.linear_velocity.distance_to(job[7]))
		b.apply_central_impulse(Vector3.RIGHT*job[4])
	await physics_frame
	for job in jobs:
		var b: RigidBody3D = job[1]
		var dv: Vector3 = b.linear_velocity-job[7]
		var expected: Vector3 = Vector3.RIGHT*job[4]/job[5]
		var ok: bool = job[6]<=probes.tolerance.joint_gap_m and job[8]<=probes.tolerance.linear_mps and dv.distance_to(expected)<=float(probes.tolerance.linear_mps)
		_record(job[0],ok,[job[6],job[8],dv],expected)


func _landmarks() -> void:
	# Actual training discs in the action plane. A target is placed once,
	# including the disc radius beyond the visible contact point.
	for label in ["star","lightning.travel","firefly.hit"]:
		_reset()
		_floor()
		var a := _actor()
		await _ticks(30*step)
		var target := preload("res://scripts/challenges/solo_targets.gd").new()
		lab.add_child(target)
		var star: WeaponProp
		var start := Vector3.ZERO
		var reach := 0.2
		match label:
			"star":
				star = load("res://scenes/props/shuriken.tscn").instantiate()
				lab.add_child(star)
				star.pickup(a)
				star.throw_prop(Vector2(1,0.75))
				start = star.position
				target.place(start+Vector3(1.85,1.38,0))
			"lightning.travel":
				a.press(&"lightning_ball",Vector2(-4.3,15.1))
				await _ticks(24*step+1)
				start = a._projectiles[0].position
				target.place(start+Vector3(-1.47,4.21,0))
			"firefly.hit":
				a.press(&"firefly",Vector2(2,10))
				await _ticks(4*step)
				start = a._tip()
				reach = 0.32
				target.place(start+Vector3(0.91,4.15,0))
		var split := -1
		for tick in range(1,28*step+1):
			await physics_frame
			var point := a._tip()
			if star:
				point = star.position
			elif label=="lightning.travel":
				if not a._projectiles:
					break
				point = a._projectiles[0].position
			if target.strike(start,point,reach):
				split = tick
				break
			start = point
		_event(label,split)
	_reset()
	_floor()
	var actor := _actor()
	var victim := _actor(2)
	await _ticks(30*step)
	actor.chi = 2
	actor.press(&"slam")
	var down := -1
	var first := -1
	var prev: float = actor.bodies.LowerArmL.position.y
	for tick in range(1,73*step):
		await physics_frame
		var hand: float = actor.bodies.LowerArmL.position.y
		if down < 0 and tick>=48*step and hand < prev-0.001:
			down = tick
		if victim.knocked_down and first<0:
			first = tick
		prev = hand
	_event("slam.first",first)
	_event("slam.drop",60*step-down if down>=0 else -1)
	_record("slam/G/536/537/debits",actor.chi==0 and victim.health==85,[actor.chi,victim.health],[0,85])

	_reset()
	_floor()
	actor = _actor()
	# research/motion/idle_stance/study.md, 6090. The folded guard
	# puts the held pot closer to the belt. Register the release range
	# from the palm instead of assuming the v1 shoulder extension.
	victim = _actor(2.92,-1)
	await _ticks(30*step)
	var pot: WeaponProp = load("res://scenes/props/clay_pot.tscn").instantiate()
	lab.add_child(pot)
	pot.pickup(actor)
	pot.throw_prop(Vector2(1,0.08))
	var flash := -1
	for tick in range(1,16*step):
		await physics_frame
		if victim.health < 100:
			flash = tick
			break
	_event("pot.flight",flash)
	var flat := -1
	var planted := -1
	for tick in range(1,51*step+1):
		await physics_frame
		var axis: Vector3 = victim.bodies.Head.position-victim.pelvis.position
		var lean := absf(rad_to_deg(atan2(axis.x,axis.y)))
		if flat<0 and victim.grounded and lean>53 and lean<98:
			flat = tick
		if flat>=0 and planted<0 and victim.grounded and lean<16 and not victim.knocked_down:
			planted = tick
	_record("rise/T/3801/3852/planted",victim.grounded and victim.pelvis.position.y<0.92,victim.pelvis.position.y,"grounded")
	_event("rise.flat",flat)
	_event("rise.up",planted-flat)

	# Close on a still fist late in the active interval, then test a
	# separate whiff. The defender is never moved after the initial pose.
	_reset()
	_floor()
	actor = _actor()
	# research/motion/punch_light/study.md, 6592–6596. Register the
	# closing defender farther out for the belt advance during the jab.
	# Keep the original draw-to-flash window and the same walk input.
	victim = _actor(2.55,-1)
	await _ticks(30*step)
	victim.set_move(-1)
	actor.press(&"punch")
	var contact := -1
	for tick in range(1,22*step):
		await physics_frame
		if victim.in_hitstun() and not victim.knocked_down and contact < 0:
			contact = tick
	_event("punch.flash",contact)
	await _ticks(3*step) # finish the jab before the independent whiff
	actor.press(&"kick", Vector2.LEFT)
	var extended := 0
	for tick in 20*step:
		await physics_frame
		if actor.action==&"kick" and actor._tip().x < actor.pelvis.position.x-0.72:
			extended += 1
	_event("kick.miss",extended)


func _locomotion() -> void:
	_reset()
	_floor()
	var a := _actor()
	await _ticks(30*step)
	var total := 0.0
	var live := {"Pelvis":3.0,"Torso":4.0,"Head":2.2,"UpperArm":0.85,"LowerArm":1.0,"Thigh":1.65,"Shin":1.3}
	for part in a.bodies:
		var mass := a.bodies[part].mass
		var key := str(part).trim_suffix("L").trim_suffix("R")
		total += mass
		_record("mass/P/0/1/"+part, is_equal_approx(mass,live[key]), mass, live[key])
	_record("mass/P/0/1/total",is_equal_approx(total,18.8) and is_equal_approx(total,a._mass),total,18.8)
	for joint in a.find_children("*","Generic6DOFJoint3D",false,false):
		var cap := rad_to_deg(joint.get("angular_limit_z/upper_angle"))
		var lo := rad_to_deg(joint.get("angular_limit_z/lower_angle"))
		_record("joint/P/0/1/"+joint.name, cap>0 and cap<=175.01 and absf(cap+lo)<0.01 and joint.get("angular_limit_z/enabled"), [lo,cap], "symmetric planar stop")
	for running in [false,true]:
		for axis in [-1.5,-0.5,0.5,1.5]:
			_reset()
			_floor()
			a = _actor()
			await _ticks(20*step)
			var origin := a.pelvis.position.x
			a.set_move(axis,running)
			await _ticks(hz)
			var distance := a.pelvis.position.x-origin
			var target := clampf(axis,-1,1)*(6.35 if running else 3.80)
			_record("move/P/0/60/%s_%.1f" % [running,axis],absf(distance-target)<0.35 and _finite(a),distance,target)
	_reset()
	_floor()
	a = _actor()
	await _ticks(24*step)
	a.press(&"jump")
	await _ticks(18*step)
	var ascent := a._velocity().y
	a.press(&"jump")
	await _ticks(5*step)
	_record("jump/P/18/23/no_air_charge",a._velocity().y<ascent and a._jumping,a._velocity().y,ascent)
	var falling := _body(1,Vector3.ONE,Vector3(0,25,0))
	falling.gravity_scale = 1
	await _ticks(hz)
	_record("gravity/P/0/60/free",absf(falling.linear_velocity.y+20)<0.005,falling.linear_velocity.y,-20)


func _contact_edges() -> void:
	_reset()
	_floor()
	var a := _actor()
	var b := _actor(0.86,-1)
	await _ticks(24*step)
	a.press(&"grab")
	await _ticks(25*step)
	a.press(&"throw")
	await _ticks(20*step)
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(0.2,8,2)
	# T 5616 to 5622, chest travel to first contact, plus shell and half wall.
	wall.position = b.bodies.Torso.global_position+Vector3.RIGHT*1.31
	wall.add_child(box)
	lab.add_child(wall)
	for limb in b.bodies.values():
		limb.max_contacts_reported = 4
		limb.contact_monitor = true
	var contact := -1
	for tick in range(1,12*step+1):
		await physics_frame
		for limb in b.bodies.values():
			if wall in limb.get_colliding_bodies() or b._wall_slammed:
				contact = tick
				break
		if contact >= 0:
			break
	_event("throw.wall",contact)

	_reset()
	_floor()
	a = _actor()
	await _ticks(20*step)
	a.set_move(1,true)
	a.press(&"jump")
	await _ticks(14*step)
	a.press(&"kick")
	var target := preload("res://scripts/challenges/solo_targets.gd").new()
	lab.add_child(target)
	target.place(Vector3(3.12,4.0,0))
	var out := -1
	var split := -1
	for tick in range(1,15*step+1):
		var start := a._tip()
		await physics_frame
		if not a._phase_started:
			continue
		if out < 0 and a._tip().x-a.pelvis.position.x > 0.72:
			out = tick
		if target.strike(start,a._tip(),0.18):
			split = tick
			break
	_event("air.break",split-out if out>=0 and split>=0 else -1)
