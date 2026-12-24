extends SceneTree
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
var stage: Node3D
var mode := "grid"
var fails := 0
var fid := 0

func _initialize() -> void:
	_run.call_deferred()

func fresh() -> void:
	if stage: stage.free()
	stage = load("res://scenes/stages/ninja_hideout.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)

func top_at(wx: float, from_y := 60.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(wx, from_y, 0), Vector3(wx, -20, 0), 3)
	var h := root.world_3d.direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else -INF

func trial(label: String, lx: float, hgt: float, vel: Vector3, down: bool, spin := 0.0, secs := 2.0) -> void:
	var wx := lx * H
	var t0 := top_at(wx)
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	var base := t0 if t0 > -INF else 0.0
	f.position = Vector3(wx, base + hgt * H + 0.1, 0)
	root.add_child(f)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = vel + (Vector3.BACK * spin).cross(limb.global_position - com)
	var worst := 99.0
	var wp := Vector3.ZERO
	var maxz := 0.0
	var prev := {}
	var first_t := -1
	for t in roundi(secs * hz):
		await physics_frame
		for limb: RigidBody3D in f.bodies.values():
			var p := limb.global_position
			maxz = maxf(maxz, absf(p.z))
			if prev.has(limb) and t > hz / 6:
				var q: Vector3 = prev[limb]
				var sy := top_at(q.x, q.y + 0.3)
				if sy > -INF and q.y >= sy - 0.02 and p.y < sy - 0.12 and absf(p.x - q.x) < 0.3 and p.y - sy < worst:
					worst = p.y - sy; wp = p
					if first_t < 0: first_t = t
			prev[limb] = p
	var pl: Vector3 = stage.to_local(f.pelvis.global_position)
	var open := t0 == -INF
	if hgt > 5.0 and not open: pass
	var fell_ok := pl.y < -2.0 or f.health <= 0
	var bad := false
	if open: bad = not fell_ok and secs >= 2.0 and pl.y > -1.0 and false
	var esc := worst < 90.0
	var nof := open and not fell_ok and secs >= 2.0
	if esc or nof:
		fails += 1
		print("ESC %s hz=%d lx=%.2f h=%.1f v=%s down=%s spin=%.0f worst_dy=%.3f at=%s hp=%d pelvis_local=%s maxz=%.2f open=%s t=%d" % [label, hz, lx, hgt, vel, down, spin, worst, wp, f.health, pl, maxz, open, first_t])
	f.free()
	await physics_frame

func ptrial(sc: String, lx: float, vel: Vector3, secs := 3.0, persist := false) -> void:
	var wx := lx * H
	var t0 := top_at(wx)
	var pr: RigidBody3D = load("res://scenes/props/%s.tscn" % sc).instantiate()
	var base := t0 if t0 > -INF else 0.0
	pr.position = Vector3(wx, base + 3.0, 0)
	if persist: pr.position = Vector3(wx, top_at(wx) + 0.4, 0)
	root.add_child(pr)
	pr.linear_velocity = vel
	var prev := pr.global_position
	var esc := false
	var info := ""
	for t in roundi(secs * hz):
		await physics_frame
		if not is_instance_valid(pr): info = "freed@%d" % t; break
		var p := pr.global_position
		var sy := top_at(prev.x, prev.y + 0.3)
		if sy > -INF and prev.y >= sy - 0.02 and p.y < sy - 0.12 and absf(p.x - prev.x) < 0.6 and not esc:
			esc = true
			info = "CROSS prev=%s now=%s surf=%.2f t=%d" % [prev, p, sy, t]
		prev = p
	if is_instance_valid(pr):
		var l := stage.to_local(pr.global_position)
		var flag := "OK"
		if esc: flag = "ESC"
		if persist: flag = "PERSIST"
		if flag != "OK" or (pr.global_position.y < -6.0 and not persist):
			print("%s prop=%s hz=%d lx=%.2f v=%s end_local=%s %s" % [flag, sc, hz, lx, vel, l, info])
		pr.free()
	else:
		print("FREED prop=%s hz=%d lx=%.2f v=%s %s" % [sc, hz, lx, vel, info])
	await physics_frame

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else "grid"
	hz = int(args[1]) if args.size() > 1 else 60
	Engine.physics_ticks_per_second = hz
	fresh()
	await physics_frame
	await physics_frame
	if mode == "grid":
		var x := -7.4
		while x <= 7.41:
			for h in [0.5, 4.0]:
				await trial("drop", x, h, Vector3.ZERO, false)
				await trial("dropKD", x, h, Vector3.ZERO, true, 6.0)
			x += 0.25
	elif mode == "slam":
		var x := -6.5
		while x <= 6.5:
			for v in [15.0, 30.0, 50.0]:
				await trial("slam", x, 1.5, Vector3.DOWN * v, true)
				await trial("slamdiag", x, 1.5, Vector3(v*0.7, -v*0.7, 0), true, 8.0)
				await trial("slamdiagL", x, 1.5, Vector3(-v*0.7, -v*0.7, 0), true, -8.0)
			x += 0.5
	elif mode == "lat":
		# launch off cliff edges: floor ends -3.4/2.4; shelves
		for x in [-6.0,-5.0,-3.5,-3.3,-1,0,1,2.3,2.5,5.8,5.0,3.5]:
			for v in [10.0, 20.0, 40.0, 60.0]:
				for dirn in [-1.0, 1.0]:
					for up in [0.0, 8.0]:
						await trial("lat", x, 0.3, Vector3(dirn*v, up, 0), true, 5.0*dirn, 3.0)
	elif mode == "wall":
		for x in [6.3, 6.6, 6.85, -6.5, -6.9]:
			for dn in [false, true]:
				await trial("wall", x, 4.0, Vector3.ZERO, dn, 0.0, 8.0)
		for x in [5.5, -5.5]:
			for v in [6.0, 12.0, 25.0]:
				await trial("wallthrow", x, 1.0, Vector3(signf(x)*v, 0, 0), false, 0.0, 6.0)
	elif mode == "prop":
		for sc in ["crate","clay_pot","gold_pot","shuriken","staff","nunchaku","fish","noodles"]:
			for sp in [Vector3.ZERO, Vector3(0,-10,0), Vector3(0,-20,0), Vector3(0,-40,0), Vector3(14,-28,0), Vector3(-14,-28,0)]:
				for lx in [-5.6,-4.0,-2.0,-0.8,0.0,2.0,4.4,5.4, -0.5*0+0.3]:
					await ptrial(sc, lx, sp)
		# bars (local y) at centre of bars
		for sc in ["crate","shuriken","nunchaku"]:
			for sp in [Vector3(0,-20,0), Vector3(0,-40,0), Vector3(0,-60,0)]:
				for lx in [-0.75,-0.4, 0.6, 1.0, 0.0]:
					await ptrial(sc, lx, sp)
		# off-edge persistence
		for sc in ["crate","shuriken","staff","fish"]:
			await ptrial(sc, 5.7, Vector3(12,0,0), 12.0, true)
			await ptrial(sc, -5.9, Vector3(-12,0,0), 12.0, true)
	elif mode == "wall2":
		for x in [6.85, -6.9]:
			var f: ActiveRagdollFighter = FIGHTER.instantiate()
			f.position = Vector3(x*H, 4.0*H, 0)
			root.add_child(f)
			for t in 8*hz:
				await physics_frame
				if t % (hz/2) == 0:
					var pl: Vector3 = stage.to_local(f.pelvis.global_position)
					print("W2 x0=%.2f t=%.1f pelvis=%s vy=%.2f hp=%d grounded=%s" % [x, t/float(hz), pl, f.pelvis.linear_velocity.y, f.health, f.grounded])
			f.free()
	print("PROBE_DONE mode=%s hz=%d fails=%d" % [mode, hz, fails])
	quit()
