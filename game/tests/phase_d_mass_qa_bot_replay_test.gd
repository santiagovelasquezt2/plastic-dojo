extends SceneTree
## Seeded deathmatches. Input times are in 60 Hz frames. Sample every Jolt
## step, including half frames, and compare only runs at the same rate.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const Deathmatch = preload("res://scripts/modes/deathmatch_mode.gd")
const Mill = preload("res://scripts/stages/windmill_stage.gd")
const ITEMS := ["clay_pot", "crate", "staff", "fish"]
const THROWS := {"lateral": Vector2.RIGHT, "up": Vector2(0, 1), "down": Vector2(1, -1)}
# Opening, spawn separation (m), round time (s). The combo starts
# at the recorded A1 belt spacing, not the belt-to-fist distance.
const ROUNDS := [
	["combo", 1.0106, 4], ["parry", .83, 3], ["block", .83, 3],
	["heavy_punch", .8, 4], ["heavy_kick", .76, 4], ["jump", 5., 4],
	["firefly", 3., 4], ["slam", 2., 4], ["lightning_ball", 4., 4],
	["lateral", .86, 5], ["down", .86, 5], ["up", .86, 7],
	["clay_pot", 3.5, 4], ["crate", 3.5, 4], ["staff", 3.5, 4], ["fish", 3.5, 4],
	["windmill", 5., 4], ["lion_temple", 5., 4], ["whale_restaurant", .86, 5],
]
# Parent-relative hard stops in production rig order, degrees.
const STOPS := [0, 40, 48, 175, 148, 128, 140, 175, 148, 128, 140]

var hz: int
var step: int
var assertions := 0
var failures := 0
var plays := 0
var compared := 0
var grappling: Dictionary
var objects: Dictionary
var combat: Dictionary
var viewport: SubViewport
var stage: Node3D
var mode: Deathmatch
var a: Fighter
var b: Fighter
var prop: WeaponProp
var loose: WeaponProp
var scenario: String
var on_stage: bool
var tick: int
var wall: float
var events := {}
var coverage := {}
var rising := [&"", &""]
var air_righted := {}
var phase := [[], []]
var stalled := [0, 0]
var previous_hp: int
var previous_v: Vector3
var previous_x: float
var slide_origin: float
var carry_origin: float
var reaction_origin: Vector3
var reaction_tick: int
var counter: StringName
var delay: int


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	assertions += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[PHASE_D_MASS_QA] FAIL ", hz, " Hz ", scenario, " tick=", tick,
					" ", label, " ", detail)


func _study(folder: String) -> Dictionary:
	var path := ProjectSettings.globalize_path("res://").path_join(
			"../research/physics/%s/measurements.json" % folder)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	grappling = _study("fighter_grab_throw").get("measurements", {})
	objects = _study("object_grab_throw")
	combat = _study("hitboxes_hurtboxes")
	if hz not in [60, 120] or grappling.is_empty() or objects.is_empty() or combat.is_empty() \
			or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[PHASE_D_MASS_QA] requires Jolt, --fixed-fps 60 or 120 and all three studies")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	await physics_frame
	for i in ROUNDS.size():
		var trace: Array[PackedByteArray] = []
		for repeat in 2:
			await _match(ROUNDS[i], 34721 + i, repeat, trace)
	for event in [Motion.SUPINE, Motion.PRONE, "run", "jump", "kick", "punch"]:
		_check(coverage.has(event), "suite coverage", event)
	_check(plays == ROUNDS.size() * 2 and compared > 60 * hz, "complete replay matrix")
	print("[PHASE_D_MASS_QA] scenarios=", ROUNDS.size(), " replay_ticks=", compared)
	print("[PHASE_D_MASS_QA] %s %d Hz playthroughs=%d assertions=%d failures=%d" %
			["PASS" if failures == 0 else "FAIL", hz, plays, assertions, failures])
	quit(0 if failures == 0 else 1)


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	stage.add_child(body)


func _actor(x: float, side: int) -> Fighter:
	var f := Fighter.new()
	f.position.x = x
	f.facing = side
	viewport.add_child(f)
	f.combat_cue.connect(func(id, _pos): events[id] = tick)
	return f


func _setup(gap: float, seconds: int, bot_seed: int) -> void:
	seed(bot_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = bot_seed
	counter = [&"punch", &"kick"][rng.randi_range(0, 1)]
	delay = rng.randi_range(0, 8)
	events.clear()
	stalled = [0, 0]
	phase = [[], []]
	rising = [&"", &""]
	air_righted = {}
	previous_hp = 100
	prop = null
	loose = null
	slide_origin = INF
	reaction_tick = -1
	# Recreate the physics space as well as the nodes to reset Jolt's
	# contact cache and ordering after breakable props and grip pins.
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var x := 0.0
	wall = 3.9 if scenario == "lateral" else 14.0
	on_stage = scenario in ["windmill", "lion_temple", "whale_restaurant"]
	if on_stage:
		stage = load("res://scenes/stages/%s.tscn" % scenario).instantiate()
		stage.scale = Vector3.ONE * Fighter.H
		if scenario == "windmill":
			# Timed against the sail contacts before they moved onto the drawn sails
			# (cOZJkHw1MEw M1, about 107 s). 38.7 degrees keeps that contact timing.
			stage.opening_degrees = 38.7
		viewport.add_child(stage)
		# Single-limb sail entry at both rates avoids relying on the
		# order of simultaneous body_entered signals for the first blow.
		x = {"windmill": -.14, "lion_temple": -.44, "whale_restaurant": 5.5}[scenario]
	else:
		stage = Node3D.new()
		viewport.add_child(stage)
		_box(Vector3.DOWN * .5, Vector3(32, 1, 6))
		for side in [-1, 1]:
			_box(Vector3(side * (wall + .25), 5, 0), Vector3(.5, 12, 6))
	a = _actor(x, 1)
	b = _actor(x + gap, -1)
	if scenario == "slam":
		# This opener measures full wave launch velocity and floor get-up.
		a.chi = 2
	if scenario in ITEMS:
		prop = load("res://scenes/props/%s.tscn" % scenario).instantiate()
		prop.position = Vector3(.65, .38, 0)
		prop.picked_up.connect(func(owner):
			_check(owner == a and prop.grip != null, "pickup owner and pin")
			events.pickup = tick)
		prop.released.connect(_prop_release)
		viewport.add_child(prop)
	if scenario == "clay_pot":
		# The rebound track follows a second, loose pot.
		loose = preload("res://scenes/props/clay_pot.tscn").instantiate()
		# Match origin/main 7.5 mm floor clearance (0.275 - 0.2675) for 0.78 clay pot height (0.4175 m).
		loose.position = Vector3(-4, .216, 0)
		loose.linear_velocity.y = objects.events.rebound.metrics.incoming_vy_mps.median
		viewport.add_child(loose)
	mode = Deathmatch.new()
	viewport.add_child(mode)
	mode.damage_scoring = scenario != "whale_restaurant"
	mode.setup(stage, [a, b], seconds, 1 if not mode.damage_scoring else 0)
	mode.round_ended.connect(func(winner): events.result = winner)


func _match(spec: Array, bot_seed: int, repeat: int, trace: Array[PackedByteArray]) -> void:
	scenario = spec[0]
	tick = 0
	_setup(spec[1], spec[2], bot_seed)
	while true:
		var sample := _sample()
		if repeat == 0:
			trace.append(sample)
		else:
			var identical := tick < trace.size() and sample == trace[tick]
			_check(identical, "byte replay, seed", bot_seed)
			if not identical and tick < trace.size() and not events.has("diff"):
				events.diff = tick
				var expected: Array = bytes_to_var(trace[tick])
				var actual: Array = bytes_to_var(sample)
				for i in mini(expected.size(), actual.size()):
					if expected[i] != actual[i]:
						printerr("First difference at field ", i, " expected ", expected[i], " got ", actual[i])
						break
			compared += 1
		if mode.winner >= 0 or tick >= spec[2] * hz:
			break
		if tick % step == 0:
			_inputs(tick / step)
		await physics_frame
		tick += 1
		mode.tick(1.0 / hz, false)
		_measure()
	if repeat:
		_check(trace.size() == tick + 1, "replay length", trace.size())
	_check(mode.winner >= 0 and events.get("result") == mode.winner, "round completion")
	_check(a.health + b.health < 200, "damage dealt")
	_verify_opening()
	if mode.damage_scoring:
		_check(tick == spec[2] * hz and mode.remaining == 0, "full timed round")
		_check(mode.scores[0] == (100 - b.health) / 10 and mode.scores[1] == (100 - a.health) / 10,
				"damage scores", mode.scores)
	plays += 1
	viewport.free()


# Both bots have a scripted opener followed by a reactive approach and
# counterattack. No direct writes to fighter state after spawning.
func _inputs(frame: int) -> void:
	match scenario:
		"windmill", "lion_temple":
			if frame == 10:
				a.press(&"guard", Vector2.RIGHT)
				b.press(&"guard", Vector2.LEFT)
			if frame == 54:
				a.release_action()
				b.release_action()
		"jump":
			if frame == 24:
				a.set_move(1, true)
				b.set_move(-1)
			if frame == 37:
				a.press(&"jump")
			if frame == 43:
				a.set_move(0)
				b.set_move(0)
			if frame == 65:
				b.press(&"kick")
		"block", "parry":
			if frame == (31 if scenario == "parry" else 15):
				b.press(&"guard", Vector2.LEFT)
			if frame == 30:
				a.press(&"punch" if scenario == "parry" else &"kick")
			if frame == 46:
				b.release_action()
		"combo":
			if frame in [30, 41, 60]:
				a.press(&"punch")
		"lateral", "up", "down", "whale_restaurant":
			if frame == 30:
				a.press(&"grab")
			if frame == 55:
				b.press(&"kick") # one struggle, short of escape
			if scenario == "up":
				if frame == 100:
					a.set_move(1, true)
				if frame == 112:
					carry_origin = a.pelvis.global_position.x
				if frame == 172:
					_bound("carry_vx", a.pelvis.global_position.x - carry_origin)
					a.set_move(0)
			if frame == (202 if scenario == "up" else 90):
				a.press(&"throw", THROWS.get(scenario, Vector2.RIGHT))
		"clay_pot", "crate", "staff", "fish":
			if frame == 30:
				a.press(&"grab")
			if frame == 62:
				a.press(&"throw", Vector2(1, .12))
		_:
			if frame == 30:
				a.press(scenario, Vector2.RIGHT)
	if scenario in ["staff", "fish"]:
		# Answer from range. Running both bots over a grounded staff can
		# diverge on contact spin, outside this projectile exchange.
		if frame == 145 + delay:
			b.press(&"lightning_ball", Vector2(-1, .15))
		if frame == 158 + delay:
			a.press(&"guard", Vector2.RIGHT)
		if frame == 197 + delay:
			a.release_action()
		return
	if scenario == "whale_restaurant":
		return
	var start: int = {"up": 395, "down": 240, "lateral": 240, "jump": 115,
			"parry": 65, "block": 65, "combo": 145}.get(scenario, 160)
	if frame >= start + delay:
		_pursue(b, a, counter)
		_pursue(a, b, &"punch" if counter == &"kick" else &"kick", frame < start + 36)


func _pursue(f: Fighter, target: Fighter, attack: StringName, wait := false) -> void:
	var dx := target.pelvis.global_position.x - f.pelvis.global_position.x
	if f.in_hitstun() or f.action or wait:
		f.set_move(0)
	elif absf(dx) > .92:
		f.set_move(signf(dx), absf(dx) > 2)
	else:
		f.set_move(0)
		if f.grounded and not target.knocked_down:
			f.press(attack, Vector2(signf(dx), 0))


func _body(body: RigidBody3D, state: Array) -> void:
	var p := body.global_position
	var v := body.linear_velocity
	var w := body.angular_velocity
	_check(body.global_transform.is_finite() and v.is_finite() and w.is_finite(), "finite", body.name)
	var floor_y := 0.0
	if scenario == "windmill":
		var px := p.x * Mill.PIXELS_PER_METRE / Fighter.H + 320.0
		for i in range(1, Mill.TRACK.size()):
			var left: Vector2 = Mill.TRACK[i - 1]
			var right: Vector2 = Mill.TRACK[i]
			if px <= right.x:
				var y := remap(px, left.x, right.x, left.y, right.y)
				floor_y = (280 - y) * Fighter.H / Mill.PIXELS_PER_METRE
				break
	# The restaurant's right lip is open to the water.
	if scenario != "whale_restaurant" or p.x < 186 * Fighter.H / 38:
		# Core bodies must stay above the surface. Joint projection can
		# compress distal links into a slab. Check their full extents
		# against its underside as well as the center against its midplane.
		if body is Fighter.Link and body.name not in [&"Pelvis", &"Torso", &"Head"]:
			var shape: CapsuleShape3D = body.get_child(0).shape
			var extent := shape.radius + absf(body.global_basis.y.y) * (shape.height * .5 - shape.radius)
			var depth := .4 * Fighter.H if on_stage else 1.0
			_check(p.y - extent >= floor_y - depth, "through slab", p)
			floor_y -= depth * .5
		_check(p.y >= floor_y - .035, "floor", [body.name, p])
	if not on_stage:
		_check(absf(p.x) <= wall + .035, "wall", [body.name, p])
	state.append([body.global_transform, v, w])


func _sample() -> PackedByteArray:
	var state := [mode.remaining, mode.scores, mode.winner]
	for index in 2:
		var f := mode.fighters[index]
		state.append([f.health, f.chi, f.facing, f.grounded, f.action, f.frame, f._combo_step,
				f.knocked_down, f._hit_state, f._hit_clock, f._down_time, f._rise_time,
				f._getup_clip, f._getup_clock, f._sliding, f._wall_slammed, f._throw_flight,
				is_instance_valid(f.carrying), is_instance_valid(f.held_prop), f._projectiles.size()])
		_check(f.health >= 0 and f.health <= 100 and f.chi >= 0 and f.chi <= 5, "meters")
		var current := [f.action, f._hit_state, f._getup_clip, f.held_by != null, f.grounded]
		stalled[index] = stalled[index] + 1 if current == phase[index] else 0
		phase[index] = current
		if f.in_hitstun() or f.knocked_down or not f.grounded or f.action or f.held_by:
			_check(stalled[index] < 3 * hz, "stuck", [index, current])
		_check(is_finite(f.frame) and is_finite(f._hit_clock) and is_finite(f._getup_clock)
				and is_finite(f._down_time) and is_finite(f._rise_time), "finite clocks", index)
		if rising[index] and not f.in_hitstun() and not f.knocked_down:
			coverage[rising[index]] = true
			events.recovered = tick
		# A throw righted in the air lands on its feet with no get-up clip.
		if f._air_recover >= 0:
			air_righted[index] = true
		elif air_righted.get(index, false) and not f.in_hitstun() and not f.knocked_down:
			air_righted[index] = false
			coverage.air_righted = true
			events.recovered = tick
		rising[index] = f._getup_clip
		if f._jumping and f.pelvis.global_position.y > 3.0:
			coverage.jump = true
			events.jump = tick
		if f._gait == Motion.RUN:
			coverage.run = true
		if f._phase_started and f.action:
			coverage[f.action] = true
		for i in f._parts.size():
			var part := f._parts[i]
			_body(part, state)
			if i == 0:
				continue
			var parent := f._parts[f._parents[i]]
			var angle := rad_to_deg(angle_difference(parent.rotation.z, part.rotation.z))
			_check(absf(angle) <= STOPS[i], "joint stop", [part.name, angle])
			if i == 6 or i == 10:
				_check(angle * f.facing <= 8, "knee", [part.name, angle, f.facing])
		for ball in f._projectiles:
			_check(ball.position.is_finite() and ball.velocity.is_finite(), "ball finite")
			state.append([ball.position, ball.velocity])
	state.append(is_instance_valid(prop))
	if is_instance_valid(prop):
		_body(prop, state)
		state.append([prop._thrown, prop.is_queued_for_deletion()])
	if is_instance_valid(loose):
		_body(loose, state)
	return var_to_bytes(state)


func _bound(metric: String, value: float) -> void:
	var m: Dictionary = grappling[metric]
	events[metric] = value
	_check(absf(value - m.value) <= m.tolerance_abs, metric, value)


func _prop_release(v: Vector3) -> void:
	events.release = tick
	var entry: Dictionary = objects.classes[scenario]
	# No controlled release was visible for the crate. Use the study's
	# authored speed there. Single observations are rounded to .01 m/s.
	var expected: float = entry.code_speed_mps if scenario == "crate" else entry.observed_launch_speed_mps.median
	_check(absf(v.length() - expected) <= .0051 and v.x > 0, "prop speed", v)
	_check(prop.linear_velocity == v, "prop launch applied")


func _center_x(f: Fighter) -> float:
	var x := 0.0
	for body in f._parts:
		x += body.global_position.x * body.mass
	return x / f._mass


func _measure() -> void:
	if scenario == "clay_pot" and tick == 1 and is_instance_valid(loose):
		var metrics: Dictionary = objects.events.rebound.metrics
		var ratio: float = loose.linear_velocity.y / -metrics.incoming_vy_mps.median
		_check(absf(ratio - metrics.vertical_ratio.median) < .045, "clay rebound", ratio)
		events.rebound = tick
	if tick == 105 * step:
		events.opening_hp = b.health
	if b.health < previous_hp and tick < 110 * step:
		var response: String = {"heavy_punch": "heavy", "heavy_kick": "heavy",
				"firefly": "dash", "slam": "wave"}.get(scenario, "")
		if scenario == "combo":
			if b.health == 76:
				response = "finish"
			elif b.health == 94:
				reaction_tick = tick - 1
		if response != "":
			var xy: Array = combat.code_responses[response].xy_mps
			var impulse := b._velocity() + Vector3.UP * 20.0 / hz
			_check(impulse.distance_to(Vector3(xy[0], xy[1], 0)) < .02, response + " launch", impulse)
			events.launch = response
	if scenario == "combo":
		_combo_motion()
	previous_hp = b.health
	if scenario in THROWS or scenario == "whale_restaurant":
		_measure_throw()
	if scenario in ["windmill", "lion_temple"] and tick < hz:
		if a.health == (92 if scenario == "windmill" else 88) and a.knocked_down:
			events.hazard = tick
	if scenario == "lightning_ball" and not a._projectiles.is_empty() and not events.has("ball"):
		events.ball = tick
		var speed: float = combat.free_flight.ball.magnitude_mps
		_check(absf(a._projectiles[0].velocity.length() - speed) < .01, "ball launch speed")


func _measure_throw() -> void:
	var v := b._velocity()
	var x := _center_x(b)
	if b.held_by:
		_check(a.carrying == b and b.held_by == a, "two-way grip")
		events.carried = tick
	if b._throw_flight and not events.has("release"):
		events.release = tick
		var label := "lateral" if scenario == "whale_restaurant" else scenario
		var launch := v + Vector3.UP * b.pelvis.gravity_scale * 20.0 / hz
		_bound(label + "_speed", launch.length())
		_bound(label + "_vx", launch.x)
		_bound(label + "_vy", launch.y)
		_check(b.knocked_down and b.health == 86, "throw damage")
	if b._wall_slammed and not events.has("bounce"):
		events.bounce = tick
		_bound("H_wall_in_vx", previous_v.x)
		_bound("H_wall_out_vx", v.x)
		_bound("H_e_wall", -v.x / previous_v.x if previous_v.x > 0 else INF)
	if b._sliding and is_inf(slide_origin):
		slide_origin = previous_x
	if events.has("release") and not b.knocked_down and not events.has("rise"):
		events.rise = tick
		if scenario == "down":
			_bound("D_flat_slide_dx", x - slide_origin)
	previous_v = v
	previous_x = x


# A1–A3 are from one continuous clip. Register the first contact once
# and keep the source onsets, preserving the timing between strikes.
func _combo_motion() -> void:
	if reaction_tick < 0:
		reaction_origin = b.pelvis.global_position
		return
	var onsets: Array = combat.combo_timing.A.observed_onsets
	for i in onsets.size():
		var reaction := "A%d" % (i + 1)
		var mark: Dictionary = combat.reaction_traces[reaction]
		var elapsed := tick - reaction_tick - int(onsets[i] - onsets[0]) * step
		if elapsed == 0:
			reaction_origin = b.pelvis.global_position
		if elapsed == int(mark.elapsed_ticks) * step:
			var belt := (b.pelvis.global_position - reaction_origin) * hz / elapsed
			for axis in 2:
				var mean: float = mark.mean_xy_mps[axis]
				var error: float = mark.component_pick_sensitivity_mps + absf(mean) * combat.tolerances.scale_relative
				_check(absf(belt[axis] - mean) <= error, reaction + " knockback", belt)
			events[reaction] = belt


func _verify_opening() -> void:
	match scenario:
		"windmill", "lion_temple":
			_check(events.has("hazard") and events.has("recovered"), "moving hazard and recovery")
		"jump":
			_check(events.has("jump") and events.has("dust"), "running jump and landing")
		"whale_restaurant":
			_check(events.has("release") and stage.has_node("Splash") and mode.winner == 1, "water KO")
		"parry", "block":
			_check(events.has(scenario) and events.opening_hp == 100, "defense")
		"combo":
			_check(events.has_all(["A1", "A2", "A3"]) and events.get("launch") == "finish", "combo")
		"lateral", "up", "down":
			_check(events.has_all(["carried", "release", "rise", "recovered"]), "throw recovery")
			if scenario == "lateral":
				_check(events.has_all(["bounce", "wall_slam"]), "wall slam")
		"clay_pot", "crate", "staff", "fish":
			_check(events.has_all(["pickup", "release", "hit"]) and events.opening_hp == 90, "prop throw and hit")
			if scenario == "clay_pot":
				_check(events.has("rebound") and is_instance_valid(loose), "loose pot survived")
			if scenario in ["staff", "fish"]:
				_check(events.has_all(["block", "lightning_explosion"]), "counter blocked")
		"lightning_ball":
			_check(events.has("ball") and events.opening_hp == 84, "projectile hit")
		"slam", "firefly":
			_check(events.has("launch") and events.has("recovered"), "chi hit and recovery")
		"heavy_punch", "heavy_kick":
			_check(events.get("launch") == "heavy" and events.opening_hp == (86 if scenario == "heavy_kick" else 88),
					"heavy strike")
