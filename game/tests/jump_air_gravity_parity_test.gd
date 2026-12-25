extends SceneTree
## Measures jump, air and gravity numbers at the live physics rate and prints
## them as `[JAG] key=value`. Each scenario runs twice and must be identical.
## The standing jump is held to the reference take, wall slide and fall to derived
## values. Cross in the air must add no height, in the open or at a wall. The running jump is held to our own captured values (no reference take),
## so it guards rate and mirror parity only.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var hz: int
var step: int
var checks := 0
var failures := 0
var cues := {}
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[JAG] [FAIL] ", hz, " Hz ", label, " ", value)


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	block.collision_layer = Fighter.WORLD
	block.collision_mask = 0
	root.add_child(block)
	return block


func _fighter(side: int, at := Vector3.ZERO) -> Fighter:
	var f := Fighter.new()
	f.position = at
	f.facing = side
	root.add_child(f)
	return f


func _cue(kind: StringName, point: Vector3) -> void:
	if not cues.has(kind):
		cues[kind] = []
	cues[kind].append(point)


func _r(v: float) -> float:
	return snappedf(v, 0.001)


func _sec(ticks: int) -> float:
	return _r(float(ticks) / hz)


## Jump arc from a standing or running start. `second` is the tick (after the
## first press) at which Cross is pressed again in the air, or -1.
func _arc(side: int, running: bool, second := -1) -> Dictionary:
	var f := _fighter(side)
	await _wait(30)
	if running:
		f.set_move(side, true)
		await _wait(24)
	var y0 := f.pelvis.global_position.y
	var x0 := f.pelvis.global_position.x
	f.press(&"jump")
	var out := {"y0": _r(y0)}
	var lift := -1
	var apex := y0
	var apex_t := 0
	var land := -1
	var able := -1
	var max_x := x0
	var air_px := 0.0
	var extra := 0.0
	for t in 1 + 200 * step:
		await physics_frame
		var p := f.pelvis.global_position
		if second >= 0 and t == second * step:
			f.press(&"jump")
		if lift < 0 and f._jumping:
			lift = t
		if p.y > apex:
			apex = p.y
			apex_t = t
		if lift >= 0 and land < 0 and apex - y0 > .5 and t > apex_t + 2 and f.grounded:
			land = t
			air_px = p.x - x0
		if land >= 0 and able < 0 and f._jump_clock < 0 and f.action == &"":
			able = t
			break
		max_x = maxf(max_x, p.x)
	out["liftoff_ticks"] = lift
	out["liftoff_s"] = _sec(lift)
	out["apex_t_ticks"] = apex_t
	out["apex_from_liftoff_s"] = _sec(apex_t - lift)
	out["apex_height"] = _r(apex - y0)
	out["apex_to_land_s"] = _sec(land - apex_t)
	out["airtime_s"] = _sec(land - lift)
	out["total_s_incl_antic"] = _sec(land)
	out["travel_x"] = _r((air_px) * side)
	out["land_ticks"] = land
	out["recover_ticks_after_touch"] = able - land
	out["recover_s"] = _sec(able - land)
	f.free()
	return out


func _com(f: Fighter) -> float:
	var total := 0.0
	for body in f._parts:
		total += body.global_position.y * body.mass
	return total / f._mass


## A fall beside a wall, with or without Cross pressed on the way down.
func _wall_slide(side: int, pressed: bool) -> Dictionary:
	var wall := _block(Vector3(side * .47, 4, 0), Vector3(.1, 8, 1))
	var f := _fighter(side, Vector3.UP * 3.7)
	cues.clear()
	f.combat_cue.connect(_cue)
	f._launch(Vector3.DOWN * 4)
	await _wait(2)
	var start := _com(f)
	var apex := start
	var away := 0.0
	var fastest := 0.0
	for i in 40 * step:
		if pressed and i % (8 * step) == 0:
			f.press(&"jump")
		await physics_frame
		apex = maxf(apex, _com(f))
		away = maxf(away, -side * f._velocity().x)
		if i >= 6 * step and not f.grounded:
			fastest = minf(fastest, f._velocity().y)
	var out := {
		"rise": _r(apex - start), "away_speed": _r(away), "slide_speed": _r(-fastest),
		"end_y": _r(f.pelvis.global_position.y), "dust": cues.has(&"wall_dust"),
	}
	f.free()
	wall.free()
	return out


func _fall(height: float) -> Dictionary:
	var f := _fighter(1, Vector3.UP * height)
	f.set_physics_process(true)
	var prev := 0.0
	var peak := 0.0
	var peak_t := 0
	var samples := {}
	var landed := -1
	for t in 1 + 400 * step:
		await physics_frame
		var vy := f._velocity().y
		if t == 12 * step or t == 24 * step or t == 36 * step:
			samples[t / step] = vy
		if -vy > peak:
			peak = -vy
			peak_t = t
		if f.grounded and landed < 0:
			landed = t
			break
		prev = vy
	var a: float = (samples[24] - samples[12]) / (12.0 / 60.0) if samples.has(24) else 0.0
	var out := {
		"peak_down_speed": _r(peak), "peak_tick_s": _sec(peak_t), "fall_s": _sec(landed),
		"v12": _r(samples.get(12, 0.0)), "v24": _r(samples.get(24, 0.0)),
		"eff_gravity_12_24": _r(a), "world_gravity": _r(f._world_gravity),
		"cap_hit": peak > 0 and absf(prev + peak) < .01 and peak_t < landed - 10 * step,
	}
	f.free()
	return out


func _emit(name: String, d: Dictionary) -> void:
	for k in d:
		print("[JAG] %s.%s=%s" % [name, k, str(d[k])])


func _twice(name: String, args: Array) -> void:
	var first: Dictionary = await callv(name, args)
	var second: Dictionary = await callv(name, args)
	for k in first:
		# Repeat fighters get new body ids, which reorders the solver by < 5 mm.
		_check(absf(float(first[k]) - float(second[k])) <= (.005 if first[k] is float else 0.0),
				name + "." + k + " repeats", [first[k], second[k]])
		var v = first[k]
		if v is float:
			_check(is_finite(v), name + "." + k + " finite", v)
		elif v is int:
			_check(v >= 0, name + "." + k + " non-negative", v)
	var label := "%s%s" % [name.trim_prefix("_"), "_".join(args.map(str))]
	_emit(label, first)
	report[label] = first


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[JAG] [FAIL] requires Jolt at 60 or 120 Hz")
		quit(1)
		return
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	print("[JAG] hz=%d" % hz)
	var floor_body := _block(Vector3.DOWN * .5, Vector3(400, 1, 2))
	await _twice("_arc", [1, false])
	await _twice("_arc", [1, true])
	await _twice("_arc", [-1, true])
	await _twice("_arc", [1, false, 14])
	for side in [-1, 1]:
		await _twice("_wall_slide", [side, false])
		await _twice("_wall_slide", [side, true])
	floor_body.free()
	floor_body = _block(Vector3.DOWN * 80.5, Vector3(400, 1, 2))
	await _twice("_fall", [75.0])
	var s: Dictionary = report["arc1_false"]
	var r: Dictionary = report["arc1_true"]
	var d: Dictionary = report["arc1_false_14"]
	_check(s.apex_height > 1.0 and s.apex_height < 8.0, "standing apex sane", s.apex_height)
	_check(s.airtime_s > .2 and s.airtime_s < 3.0, "standing airtime sane", s.airtime_s)
	_check(r.travel_x > 1.0, "running travel", r.travel_x)
	_check(absf(d.apex_height - s.apex_height) <= .005 and absf(d.airtime_s - s.airtime_s) <= .001,
			"Cross in the air adds no height", [d.apex_height, s.apex_height])
	# Reference qDTqTf1FLE8 2685-2767: release 2692, crest 2720.5, contact 2754,
	# next launch 13 ticks later. Rise 3.42 m, pixel scale good to about 5%.
	for arc in [s]:
		_check(absf(arc.airtime_s - 62.0 / 60) <= .034, "reference airtime", arc.airtime_s)
		_check(absf(arc.apex_height - 3.42) <= .17, "reference rise", arc.apex_height)
		_check(absf(arc.apex_to_land_s - 33.5 / 60) <= .05, "reference descent", arc.apex_to_land_s)
		_check(absf(arc.recover_s - 13.0 / 60) <= .034, "reference landing recovery", arc.recover_s)
	for side in [-1, 1]:
		var quiet: Dictionary = report["wall_slide%d_false" % side]
		var held: Dictionary = report["wall_slide%d_true" % side]
		_check(held.rise <= .005 and held.away_speed <= .5 and not held.dust, "no wall kick", held)
		_check(absf(held.end_y - quiet.end_y) <= .01 and absf(held.slide_speed - quiet.slide_speed) <= .05,
				"Cross changes nothing on a wall", [held, quiet])
		_check(held.slide_speed <= Fighter.WALL_SLIDE_SPEED + .05, "slide speed is capped", held.slide_speed)
	var left: Dictionary = report["arc-1_true"]
	for run in [r, left]:
		_check(absf(run.apex_height - 3.56) <= .02 and absf(run.airtime_s - 1.017) <= .017
				and absf(run.travel_x - 6.95) <= .1, "running jump is mirrored and rate free", run)
	var fall: Dictionary = report["fall75.0"]
	_check(absf(fall.eff_gravity_12_24 + 20) <= .2 and absf(fall.peak_down_speed - fall.fall_s * 20) <= .7
			and not fall.cap_hit, "free fall is 20 m/s^2 with no cap", fall)
	floor_body.free()
	print("[JAG] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))
