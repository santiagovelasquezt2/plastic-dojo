extends SceneTree
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const PROPS := {"crate": "res://scenes/props/crate.tscn", "clay_pot": "res://scenes/props/clay_pot.tscn",
	"gold_pot": "res://scenes/props/gold_pot.tscn", "staff": "res://scenes/props/staff.tscn",
	"shuriken": "res://scenes/props/shuriken.tscn", "fish": "res://scenes/props/fish.tscn",
	"nunchaku": "res://scenes/props/nunchaku.tscn", "noodles": "res://scenes/props/noodles.tscn"}
var hz := 60
var stage: Node3D
var mode := "grid"
var fails := 0
var trials := 0
# local-space surfaces (stage units). lane -3.875..2.891 top 0; L found -6.375..-3.875 top 2.1066; R found 2.891..5.39 top 2.0142
func roof_y(x: float) -> float:
	if x >= -6.375 and x <= -3.4063:
		return 3.2578 + (x + 6.375) * (1.89 - 3.2578) / (-3.4063 + 6.375)
	if x >= 2.4219 and x <= 5.3906:
		return 1.8438 + (x - 2.4219) * (2.9234 - 1.8438) / (5.3906 - 2.4219)
	return -INF
func floor_y(x: float) -> float:
	if x < -6.375 or x > 5.39: return -9.0
	if x < -3.875: return 2.1066
	if x > 2.891: return 2.0142
	return 0.0
# legal support under a point. "solid" = lane/hill/foundation; "roof" = one-way deck above a foundation
var rise := 0.0
var counts := {}
const IN_L := -6.375
const IN_R := 5.3906
func solid_y(x: float) -> float:
	if rise > 0.0 and x > -0.96875 and x < 0.84375:
		return rise * (x + 0.96875) / 0.96875 if x < 0.0 else rise * (1.0 - x / 0.84375)
	return floor_y(x)
func support(x: float) -> float:
	if (x >= -6.375 and x < -3.875) or (x > 2.891 and x <= 5.39):
		return maxf(floor_y(x), roof_y(x))
	return solid_y(x)

func fresh() -> void:
	if stage: stage.free()
	stage = load("res://scenes/stages/city_park.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	stage.hill_rise = rise
	root.add_child(stage)

func _initialize() -> void:
	_run.call_deferred()

class Track:
	var solid := 0.0   # deepest limb centre below solid floor
	var roof := 0.0    # deepest limb centre below one-way roof but above foundation
	var solid_ticks := 0
	var roof_ticks := 0
	var run_s := 0
	var run_r := 0
	var solid_p := Vector3.ZERO
	var roof_p := Vector3.ZERO
	var beyond := 0.0  # furthest limb centre beyond an end wall inner face
	var beyond_p := Vector3.ZERO
	var max_y := 0.0
	var z := 0.0

func sample(tr: Track, limbs: Array) -> void:
	var s_bad := false
	var r_bad := false
	for limb in limbs:
		var l: Vector3 = stage.to_local(limb.global_position)
		tr.max_y = maxf(tr.max_y, l.y)
		tr.z = maxf(tr.z, absf(l.z))
		var out := maxf(IN_L - l.x, l.x - IN_R)
		if out > tr.beyond: tr.beyond = out; tr.beyond_p = l
		if out > 0.0: continue
		var ds := l.y - solid_y(l.x)
		# ignore the vertical foundation faces: only count points clear of the riser
		if absf(l.x + 3.875) < 0.08 or absf(l.x - 2.891) < 0.08: ds = l.y - minf(solid_y(l.x), 0.0)
		if ds < -0.12:
			s_bad = true
			if ds < tr.solid: tr.solid = ds; tr.solid_p = l
		elif (l.x < -3.955 or l.x > 2.971):
			var dr := l.y - roof_y(l.x)
			if dr < -0.30:
				r_bad = true
				if dr < tr.roof: tr.roof = dr; tr.roof_p = l
	tr.run_s = tr.run_s + 1 if s_bad else 0
	tr.run_r = tr.run_r + 1 if r_bad else 0
	tr.solid_ticks = maxi(tr.solid_ticks, tr.run_s)
	tr.roof_ticks = maxi(tr.roof_ticks, tr.run_r)

func judge(label: String, tr: Track, info: String, final: Vector3) -> void:
	var tags := []
	# SINK: transient penetration; STUCK: still below at the end
	if tr.run_s > 0: tags.append("STUCK_SOLID")
	elif tr.solid < -0.20: tags.append("SINK_SOLID")
	if tr.run_r > 0: tags.append("UNDER_ROOF")
	elif tr.roof < -0.30: tags.append("DIP_ROOF")
	if tr.beyond > 0.5: tags.append("THROUGH_WALL" if tr.beyond_p.y < 17.0 else "OVER_WALL")
	elif tr.beyond > 0.15: tags.append("IN_WALL")
	if tr.z > 0.5: tags.append("ZDRIFT")
	for t in tags: counts[t] = counts.get(t, 0) + 1
	if tags.is_empty(): return
	fails += 1
	counts["_printed_" + tags[0]] = counts.get("_printed_" + tags[0], 0) + 1
	if counts["_printed_" + tags[0]] > 12: return
	print("BAD %s %s hz=%d %s solid=%.3f@%s n=%d roof=%.3f@%s n=%d beyond=%.3f@%s z=%.2f maxy=%.1f final=%s" % [",".join(tags), label, hz, info, tr.solid, tr.solid_p, tr.solid_ticks, tr.roof, tr.roof_p, tr.roof_ticks, tr.beyond, tr.beyond_p, tr.z, tr.max_y, final])

func spawn_fighter(lx: float, ly: float) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(lx * H, ly * H, 0)
	root.add_child(f)
	return f

func trial(label: String, lx: float, ly: float, vel: Vector3, down: bool, spin := 0.0, secs := 1.5) -> void:
	trials += 1
	var f := spawn_fighter(lx, ly)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = vel + (Vector3.BACK * spin).cross(limb.global_position - com)
	var tr := Track.new()
	for t in roundi(secs * hz):
		await physics_frame
		sample(tr, f.bodies.values())
	judge(label, tr, "start=(%.2f,%.2f) v=%s down=%s spin=%.0f hp=%d" % [lx, ly, vel, down, spin, f.health], stage.to_local(f.pelvis.global_position))
	f.free()
	await physics_frame

# Real input: walk/sprint into an end, optionally jumping or slamming
func drive(lx: float, dirn: float, run: bool, every: float, move: StringName) -> void:
	trials += 1
	var f := spawn_fighter(lx, maxf(support(lx), 0.0) + 0.05)
	var tr := Track.new()
	for t in hz / 2:
		await physics_frame
	for t in 7 * hz:
		f.set_move(dirn, run)
		if every > 0.0 and t % roundi(every * hz) == 0:
			f.press(&"jump", Vector2(dirn, 0.4))
		if every > 0.0 and move != &"" and t % roundi(every * hz) == roundi(0.3 * hz):
			f.press(move, Vector2(dirn * 0.4, -1))
		await physics_frame
		sample(tr, f.bodies.values())
	judge("drive", tr, "start_x=%.2f dir=%.0f run=%s jump_every=%.2f move=%s hp=%d" % [lx, dirn, run, every, move, f.health], stage.to_local(f.pelvis.global_position))
	f.free()
	await physics_frame

func prop_trial(kind: String, lx: float, ly: float, vel: Vector3, secs := 2.0) -> void:
	trials += 1
	var p: WeaponProp = load(PROPS[kind]).instantiate()
	p.position = Vector3(lx * H, ly * H, 0)
	root.add_child(p)
	await physics_frame
	p.linear_velocity = vel
	var parts: Array = [p]
	if kind == "nunchaku": parts = [p, p.get_node("Chain"), p.get_node("FreeHandle")]
	for part in parts: part.linear_velocity = vel
	var tr := Track.new()
	var last := Vector3.ZERO
	for t in roundi(secs * hz):
		await physics_frame
		if not is_instance_valid(p): break
		sample(tr, parts)
		last = stage.to_local(p.global_position)
	judge("prop_" + kind, tr, "start=(%.3f,%.3f) v=%s" % [lx, ly, vel], last)
	if is_instance_valid(p): p.free()
	await physics_frame

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else "grid"
	if args.size() > 1:
		Engine.physics_ticks_per_second = int(args[1])
	if args.size() > 2:
		rise = float(args[2])
	hz = Engine.physics_ticks_per_second
	fresh()
	await physics_frame
	await physics_frame
	for m in mode.split(","):
		var t0 := trials
		var f0 := fails
		counts = {}
		await run_mode(m)
		var c := {}
		for k in counts:
			if not k.begins_with("_"): c[k] = counts[k]
		print("PROBE_DONE mode=%s hz=%d rise=%.2f trials=%d flagged=%d %s" % [m, hz, rise, trials - t0, fails - f0, c])
	quit()

func run_mode(m: String) -> void:
	if m == "grid":
		var x := -6.3
		while x <= 5.4:
			for h in [1.0, 3.0, 6.0]:
				var base := maxf(support(x), 0.0)
				await trial("drop", x, base + h + 0.1, Vector3.ZERO, false)
				await trial("dropKD", x, base + h + 0.1, Vector3.ZERO, true, 6.0)
			x += 0.25
	elif m == "slam":
		var x := -6.1
		while x <= 5.2:
			var base := maxf(support(x), 0.0)
			for v in [15.0, 30.0, 50.0]:
				await trial("slam", x, base + 1.5, Vector3.DOWN * v, true)
				await trial("slamdiag", x, base + 1.5, Vector3(v*0.7, -v*0.7, 0), true, 8.0)
				await trial("slamdiagL", x, base + 1.5, Vector3(-v*0.7, -v*0.7, 0), true, -8.0)
			x += 0.5
	elif m == "lat":
		for x in [-5.9, -4.5, -3.0, -1.0, 0.0, 1.0, 2.5, 3.5, 4.9]:
			for v in [15.0, 30.0, 50.0, 60.0]:
				for dirn in [-1.0, 1.0]:
					for up in [0.0, 8.0, 20.0]:
						var base := maxf(support(x), 0.0)
						await trial("lat", x, base + 0.4, Vector3(dirn*v, up, 0), true, 5.0*dirn, 2.0)
						if up == 8.0:
							await trial("latUp", x, base + 0.4, Vector3(dirn*v, up, 0), false, 0.0, 2.0)
	elif m == "up":
		for x in [-5.9, -3.0, 0.0, 2.5, 4.9]:
			for up in [25.0, 30.0, 45.0]:
				for side in [-20.0, -8.0, 0.0, 8.0, 20.0]:
					var base := maxf(support(x), 0.0)
					await trial("up", x, base + 0.4, Vector3(side, up, 0), true, 3.0, 4.5)
	elif m == "corner":
		for cx in [2.891, -3.875]:
			var sgn := 1.0 if cx > 0 else -1.0
			for ang in [20.0, 45.0, 75.0]:
				for v in [20.0, 35.0, 50.0, 60.0]:
					for off in [-0.6, -0.3, -0.1, 0.0]:
						for spin in [0.0, 8.0]:
							var d := Vector3(sgn * cos(deg_to_rad(ang)), -sin(deg_to_rad(ang)), 0) * v
							await trial("corner", cx + sgn * off, 0.6, d, true, spin * sgn)
	elif m == "drive":
		for x in [-5.6, -4.3, -2.0, 0.0, 2.0, 3.3, 4.6]:
			for dirn in [-1.0, 1.0]:
				for run in [false, true]:
					await drive(x, dirn, run, 0.0, &"")
					await drive(x, dirn, run, 0.7, &"")
					await drive(x, dirn, run, 1.1, &"slam")
	elif m == "prop":
		for kind in PROPS:
			# keep the spawn pose clear of the end walls (long props are horizontal)
			var margin := 0.95 if kind == "staff" else (0.3 if kind != "nunchaku" else 1.0)
			var x := IN_L + (0.95 if kind == "staff" else 0.3)
			while x <= IN_R - margin:
				var base := maxf(support(x), 0.0)
				for v in [Vector3.ZERO, Vector3(0, -10, 0), Vector3(0, -40, 0), Vector3(10, -10, 0), Vector3(-30, -30, 0), Vector3(30, -30, 0), Vector3(40, 0, 0), Vector3(-40, 0, 0), Vector3(16, 6, 0), Vector3(-16, 6, 0)]:
					await prop_trial(kind, x, base + 1.0, v)
				x += 0.5
