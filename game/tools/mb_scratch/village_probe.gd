extends SceneTree
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const TRACE := [Vector2(-7.2, 1.0), Vector2(-6.775, 0.925), Vector2(-5.7, 0.625), Vector2(-4.825, 0.225), Vector2(-4.15, 0), Vector2(0.95, 0.1), Vector2(5.45, 0.275), Vector2(7.2, 0.55)]
var hz := 60
var stage: Node3D
var mode := "grid"
var fails := 0
var minworst := 99.0
var maxx := 0.0
var runs := 0
var sides := 0
var pelv := 0
var stuck := 0
var dips := 0
var kos := 0
var crossed := 0

func _initialize() -> void:
	_run.call_deferred()

func floor_y(lx: float) -> float:
	for i in range(1, TRACE.size()):
		if lx <= TRACE[i].x:
			var t: float = (lx - TRACE[i-1].x) / (TRACE[i].x - TRACE[i-1].x)
			return lerpf(TRACE[i-1].y, TRACE[i].y, clampf(t, 0, 1))
	return TRACE[-1].y

func fresh() -> void:
	if stage: stage.free()
	stage = load("res://scenes/stages/village.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)

func trial(label: String, lx: float, hgt: float, vel: Vector3, down: bool, spin := 0.0, secs := 1.2, roofs := false) -> void:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	var base := floor_y(lx) * H
	f.position = Vector3(lx * H, base + hgt * H + 0.1, 0)
	root.add_child(f)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = vel + (Vector3.BACK * spin).cross(limb.global_position - com)
	var worst := 99.0
	var worst_p := Vector3.ZERO
	var sidex := 0.0
	var pdip := 99.0
	var dipn := 0
	for t in roundi(secs * hz):
		await physics_frame
		var q: Vector3 = stage.to_local(f.pelvis.global_position)
		pdip = minf(pdip, q.y - floor_y(q.x))
		var dipped := false
		for limb: RigidBody3D in f.bodies.values():
			var l: Vector3 = stage.to_local(limb.global_position)
			if absf(l.x) > absf(sidex): sidex = l.x
			if l.y - floor_y(l.x) < -0.08: dipped = true
			if absf(l.x) < 7.15 and t > hz/6:
				var dy := l.y - maxf(floor_y(l.x), -9.0) if not roofs else l.y - floor_y(l.x)
				if roofs and l.y > floor_y(l.x) + 0.3:
					continue
				if dy < worst:
					worst = dy; worst_p = l
		if dipped: dipn += 1
	var pl: Vector3 = stage.to_local(f.pelvis.global_position)
	var enddy := 99.0
	for limb: RigidBody3D in f.bodies.values():
		var l: Vector3 = stage.to_local(limb.global_position)
		enddy = minf(enddy, l.y - floor_y(l.x))
	runs += 1
	if absf(sidex) > 7.22: sides += 1
	if pdip < -0.02: pelv += 1
	if enddy < -0.08: stuck += 1
	if worst < -0.08: dips += 1
	if f.health <= 0: kos += 1
	minworst = minf(minworst, worst)
	maxx = maxf(maxx, absf(pl.x))
	var bad := worst < -0.08 or f.health <= 0 or absf(sidex) > 7.22 or pdip < -0.02 or enddy < -0.08
	if bad:
		fails += 1
		print("ESC %s hz=%d x=%.2f h=%.1f v=%s down=%s spin=%.0f worst_dy=%.3f at=%s hp=%d pelvis_local=%s pelvis_mindy=%.3f end_mindy=%.3f dipframes=%d sidex=%.3f" % [label, hz, lx, hgt, vel, down, spin, worst, worst_p, f.health, pl, pdip, enddy, dipn, sidex])
	f.free()
	await physics_frame

func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else "grid"
	fresh()
	await physics_frame
	await physics_frame
	var n := 0
	if mode == "grid":
		var x := -7.1
		while x <= 7.11:
			for h in [1.0, 3.0, 6.0]:
				await trial("drop", x, h, Vector3.ZERO, false)
				await trial("dropKD", x, h, Vector3.ZERO, true, 6.0)
			x += 0.25
	elif mode == "slam":
		var x := -7.1
		while x <= 7.11:
			for v in [15.0, 30.0, 50.0]:
				await trial("slam", x, 1.5, Vector3.DOWN * v, true)
				await trial("slamdiag", x, 1.5, Vector3(v*0.7, -v*0.7, 0), true, 8.0)
				await trial("slamdiagL", x, 1.5, Vector3(-v*0.7, -v*0.7, 0), true, -8.0)
			x += 0.5
	elif mode == "lat":
		for x in [-7.0, -6.5, -6.0, 6.0, 6.5, 7.0]:
			for v in [10.0, 20.0, 40.0, 60.0]:
				for dirn in [-1.0, 1.0]:
					for up in [0.0, 8.0]:
						await trial("lat", x, 0.3, Vector3(dirn*v, up, 0), true, 5.0*dirn, 2.0)
	elif mode == "roofs":
		stage.get_node("ChiStatue").shatter(10.0)
		print("ROOFS ", stage.get_children().filter(func(c): return c.name.contains("Roof")).map(func(c): return c.name))
		await physics_frame
		await physics_frame
		for roof in [[-3.7, 1.62, 3.6], [0.35, 3.04, 3.4]]:
			var x: float = roof[0] - roof[2]/2 - 0.3
			while x <= roof[0] + roof[2]/2 + 0.31:
				for v in [0.0, 15.0, 30.0, 50.0]:
					await trial_roof("rdrop", x, roof[1], 1.2, Vector3.DOWN * v, false)
					await trial_roof("rslam", x, roof[1], 1.2, Vector3.DOWN * v, true, 6.0)
					await trial_roof("rdiag", x, roof[1], 1.2, Vector3(v*.7, -v*.7, 0), true, -6.0)
				x += 0.25
	elif mode == "open":
		for roof in [[-3.7, 1.62], [0.35, 3.04]]:
			for dx in [-1.5, 0.0, 1.5]:
				for dy in [-0.9, -0.5, -0.2, 0.0, 0.3, 0.6]:
					for v in [Vector3.ZERO, Vector3(0, 8, 0), Vector3(0, -8, 0)]:
						await trial_open(roof[0] + dx, roof[1], dy, v)
	elif mode == "props":
		for scn in ["clay_pot", "crate", "fish", "gold_pot", "noodles", "nunchaku", "shuriken", "staff"]:
			var x := -7.0
			while x <= 7.01:
				for v in [Vector3.ZERO, Vector3(0, -25, 0), Vector3(20, -10, 0), Vector3(-20, -10, 0)]:
					await prop_trial(scn, x, 1.0, v)
				x += 0.5
			for x2 in [-6.5, 6.5, -4.0, 4.0]:
				for v in [10.0, 25.0, 40.0]:
					for d in [-1.0, 1.0]:
						await prop_trial(scn, x2, 0.8, Vector3(d*v, 3, 0))
	elif mode == "hi":
		for x in [-7.0, -6.0, 6.0, 7.0]:
			for up in [15.0, 25.0, 35.0]:
				for dirn in [-1.0, 1.0]:
					await trial("hi", x, 0.3, Vector3(dirn*15.0, up, 0), true, 5.0, 6.0)
	print("CLASS limbdip=%d pelvis_below=%d end_below=%d limb_past_7.22=%d ko=%d deck_crossed=%d" % [dips, pelv, stuck, sides, kos, crossed])
	print("PROBE_DONE mode=%s hz=%d runs=%d fails=%d minworst=%.3f max|px|=%.2f" % [mode, hz, runs, fails, minworst, maxx])
	quit()

func trial_roof(label: String, lx: float, ry: float, hgt: float, vel: Vector3, down: bool, spin := 0.0) -> void:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(lx * H, ry * H + hgt * H, 0)
	root.add_child(f)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = vel + (Vector3.BACK * spin).cross(limb.global_position - com)
	var low := 99.0
	var lowp := Vector3.ZERO
	var prev := {}
	var cross := ""
	var side := 0.0
	var rx := -3.7 if ry < 2.0 else 0.35
	var hw := 1.8 if ry < 2.0 else 1.7
	for t in roundi(1.2 * hz):
		await physics_frame
		for limb: RigidBody3D in f.bodies.values():
			var l: Vector3 = stage.to_local(limb.global_position)
			if absf(l.x) > absf(side): side = l.x
			if prev.has(limb):
				var o: Vector3 = prev[limb]
				if o.y >= ry - 0.02 and l.y < ry - 0.02 and absf(l.x - rx) < hw - 0.15 and absf(o.x - rx) < hw - 0.15 and cross == "":
					cross = "%s t=%.3f from=%s to=%s" % [limb.name, float(t) / hz, o, l]
			prev[limb] = l
			if l.y < floor_y(l.x) - 0.08:
				if l.y < low: low = l.y; lowp = l
	runs += 1
	var pl: Vector3 = stage.to_local(f.pelvis.global_position)
	if absf(side) > 7.22: sides += 1
	if cross != "":
		crossed += 1
		print("CROSS %s hz=%d x=%.2f roof_y=%.2f v=%s %s pelvis_end=%s" % [label, hz, lx, ry, vel, cross, pl])
	if low < 90 or f.health <= 0 or absf(side) > 7.22:
		fails += 1
		print("ESC %s hz=%d x=%.2f roof_y=%.2f v=%s down=%s spin=%.0f lowest=%s hp=%d pelvis=%s" % [label, hz, lx, ry, vel, down, spin, lowp, f.health, pl])
	f.free()
	await physics_frame

# open roofs while fighters occupy the deck volume
func trial_open(lx: float, ry: float, dy: float, vel: Vector3) -> void:
	fresh()
	await physics_frame
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(lx * H, (ry + dy) * H, 0)
	root.add_child(f)
	await physics_frame
	for limb: RigidBody3D in f.bodies.values():
		limb.linear_velocity = vel
	for i in 20:
		await physics_frame
	stage.get_node("ChiStatue").shatter(10.0)
	var maxy := -99.0
	var miny := 99.0
	for i in roundi(2.0 * hz):
		await physics_frame
		var l: Vector3 = stage.to_local(f.pelvis.global_position)
		maxy = maxf(maxy, l.y); miny = minf(miny, l.y)
	var pl: Vector3 = stage.to_local(f.pelvis.global_position)
	runs += 1
	if pl.y < floor_y(pl.x) - 0.02 or absf(pl.x) > 7.22 or f.health <= 0: fails += 1
	print("OPEN hz=%d x=%.2f roof_y=%.2f pelvis_dy0=%.2f vel=%s end=%s hp=%d maxy=%.2f miny=%.2f" % [hz, lx, ry, dy, vel, pl, f.health, maxy, miny])
	f.free()

var pstat := {}
func prop_trial(scn: String, lx: float, hgt: float, vel: Vector3) -> void:
	var pr: WeaponProp = load("res://scenes/props/%s.tscn" % scn).instantiate()
	pr.position = Vector3(lx * H, floor_y(lx) * H + hgt * H, 0)
	root.add_child(pr)
	await physics_frame
	for part in pr._parts if "_parts" in pr else [pr]:
		part.linear_velocity = vel
	var minly := 99.0
	var fell_at := Vector3.ZERO
	var alive := true
	for t in roundi(2.5 * hz):
		await physics_frame
		if not is_instance_valid(pr):
			alive = false
			break
		var l: Vector3 = stage.to_local(pr.global_position)
		if l.y < floor_y(clampf(l.x, -7.2, 7.2)) - 0.1 and absf(l.x) < 7.2 and t > 3:
			if l.y < minly: minly = l.y; fell_at = l
	runs += 1
	var end := Vector3.ZERO
	if alive:
		end = stage.to_local(pr.global_position)
	var bad := minly < 90 or (alive and (end.y < -2.0 or absf(end.x) > 7.22))
	if bad:
		fails += 1
		print("PESC %s hz=%d x=%.2f h=%.1f v=%s thru_floor_at=%s alive=%s end=%s" % [scn, hz, lx, hgt, vel, fell_at, alive, end])
	if alive:
		pr.free()
	await physics_frame
