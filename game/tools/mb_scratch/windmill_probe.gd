extends SceneTree
# Scratch probe (windmill). Usage: -- mode
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const WINDMILL := preload("res://scenes/stages/windmill.tscn")
var hz := 60
var stage: Node3D
var mode := "grid"
var rows := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _surf(x: float, mask: int) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40, 0), Vector3(x, -10, 0), mask)
	q.hit_back_faces = false
	var h := root.world_3d.direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else -INF


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		mode = args[0]
	hz = int(args[1]) if args.size() > 1 else 60
	Engine.physics_ticks_per_second = hz
	await process_frame
	await physics_frame
	stage = WINDMILL.instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(3)
	print("[WP] hz=", hz, " mode=", mode)
	match mode:
		"grid": await _grid()
		"slam": await _slam()
		"lat": await _lateral()
		"prop": await _props()
		"sail": await _sail()
		"misc": await _misc()
	print("[WP] done rows=%d bad=%d" % [rows, bad])
	quit(0)


# Spawn fighter with pelvis ~ at position; knocked state & velocity.
func _spawn(p: Vector3, v: Vector3, down: bool, spin := 0.0) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = p
	root.add_child(f)
	f.knocked_down = down
	f._down_time = 1.0 if down else 0.0
	f.grounded = false
	var com := f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = v + (Vector3.BACK * spin).cross(limb.global_position - com)
	return f


# Run fighter for secs; track worst limb depth under the layer-1 floor and any z escape.
func _watch(f: ActiveRagdollFighter, secs: float, tag: String, floor_only := true) -> Dictionary:
	var worst := 99.0
	var worst_at := Vector3.ZERO
	var min_y := INF
	var max_z := 0.0
	var ko_tick := -1
	var max_x := 0.0
	var n := roundi(secs * hz)
	var prev_rel := 99.0
	var crossings: Array = []
	for t in n:
		await physics_frame
		if not is_instance_valid(f):
			break
		var pp := f.pelvis.global_position
		if absf(pp.x) < 7.0 * H:
			var sy := _surf(pp.x, 3)
			if sy > -INF:
				var rel := pp.y - sy
				if prev_rel > 0.0 and rel < -0.45 and f.pelvis.linear_velocity.y < 1.0:
					crossings.append("t=%.2f x=%.2f y=%.2f surf=%.2f v=%s" % [float(t) / hz, pp.x, pp.y, sy, f.pelvis.linear_velocity])
				prev_rel = rel
			else:
				prev_rel = 99.0
		if f.health <= 0 and ko_tick < 0:
			ko_tick = t
		for limb: RigidBody3D in f.bodies.values():
			var p := limb.global_position
			min_y = minf(min_y, p.y)
			max_z = maxf(max_z, absf(p.z))
			max_x = maxf(max_x, absf(p.x))
			if absf(p.x) < 7.0 * H:
				var fy := _surf(p.x, 1)
				var d := p.y - fy
				if fy > -INF and d < worst:
					worst = d
					worst_at = p
	var pel := f.pelvis.global_position
	var res := {"worst": worst, "at": worst_at, "min_y": min_y, "max_z": max_z, "ko": ko_tick, "hp": f.health,
		"pel": pel, "max_x": max_x, "cross": crossings}
	return res


func _report(tag: String, r: Dictionary, flag_thresh := -0.12) -> void:
	rows += 1
	var flag := ""
	var fy: float = r.pel.y
	# escape = limb below floor surface or pelvis below kill while still alive in footprint
	if r.worst < flag_thresh:
		flag = " <<TUNNEL"
		bad += 1
	elif r.hp > 0 and r.pel.y < -1.0:
		flag = " <<BELOW_ALIVE"
		bad += 1
	elif r.max_z > 0.9:
		flag = " <<ZDRIFT"
		bad += 1
	if r.cross.size() > 0:
		flag += " <<CROSS " + str(r.cross[0])
	print("[WP] %s worst=%.3f pel=%s hp=%d ko=%d maxz=%.2f%s" % [tag, r.worst, r.pel, r.hp, r.ko, r.max_z, flag])


func _grid() -> void:
	# dense drop grid: x -7.0..7.4 local step 0.25, heights 1,3,6,8 above surface
	var x := -7.05
	while x <= 7.45:
		var wx := x * H
		var top := _surf(wx, 3)
		for h in [1.0, 4.0, 8.0]:
			for down in [false, true]:
				var f := _spawn(Vector3(wx, top + h, 0), Vector3.ZERO, down)
				var r := await _watch(f, 1.0, "")
				_report("grid x=%.2f h=%.0f down=%s top=%.2f" % [x, h, down, top], r)
				f.free()
				await physics_frame
		x += 0.25


func _slam() -> void:
	var xs := [-6.9, -5.0, -2.45, -1.4, -0.45, 0.5, 2.0, 3.0, 3.9, 5.0, 6.0, 7.3]
	for x in xs:
		var wx: float = x * H
		for spd in [15.0, 30.0, 50.0]:
			for ang in [0.0, 45.0, -45.0, 20.0]:
				var top := _surf(wx, 3)
				var d: Vector3 = Vector3(sin(deg_to_rad(ang)), -cos(deg_to_rad(ang)), 0) * spd
				for down in [false, true]:
					var f := _spawn(Vector3(wx, top + 1.5, 0), d, down, 0.0 if ang == 0 else 20.0)
					var r := await _watch(f, 0.9, "")
					_report("slam x=%.2f v=%d ang=%d down=%s top=%.2f" % [x, spd, ang, down, top], r)
					f.free()
					await physics_frame


func _lateral() -> void:
	for side in [-1.0, 1.0]:
		var ex: float = (-7.05 if side < 0 else 7.40) * H
		for spd in [15.0, 30.0, 50.0, 80.0]:
			for hgt in [0.6, 1.5, 3.0, 8.0]:
				for down in [false, true]:
					var f := _spawn(Vector3(ex - side * 1.0 * H, hgt, 0), Vector3(side * spd, 3.0, 0), down, 10.0)
					var r := await _watch(f, 1.5, "")
					rows += 1
					print("[WP] lat side=%d v=%d y=%.1f down=%s maxx=%.2f hp=%d ko=%d pel=%s" % [side, spd, hgt, down, r.max_x, r.hp, r.ko, r.pel])
					f.free()
					await physics_frame


func _props() -> void:
	var kinds := ["clay_pot", "gold_pot", "shuriken", "nunchaku"]
	for k in kinds:
		var sc: PackedScene = load("res://scenes/props/%s.tscn" % k)
		if sc == null:
			print("[WP] missing prop ", k)
			continue
		for x in [-6.9, -4.0, -1.5, 1.0, 4.0, 4.9, 7.2]:
			for spd in [10.0, 25.0, 40.0]:
				for ang in [0.0, 45.0, -45.0, 80.0]:
					var wx: float = x * H
					var top := _surf(wx, 3)
					var p: WeaponProp = sc.instantiate()
					root.add_child(p)
					var d: Vector3 = Vector3(sin(deg_to_rad(ang)), -cos(deg_to_rad(ang)), 0) * spd
					var parts: Array = []
					for c in p.get_children():
						if c is RigidBody3D:
							parts.append(c)
					if p is RigidBody3D:
						parts.append(p)
					for part in parts:
						part.global_position = Vector3(wx, top + 2.0, 0)
						part.linear_velocity = d
					var worst := 99.0
					var miny := INF
					var lasty := 99.0
					var n := roundi(1.0 * hz)
					for t in n:
						await physics_frame
						for part in parts:
							if not is_instance_valid(part):
								continue
							var q: Vector3 = part.global_position
							if part == parts[0]:
								lasty = q.y
							miny = minf(miny, q.y)
							if absf(q.x) < 7.0 * H:
								var fy := _surf(q.x, 1)
								worst = minf(worst, q.y - fy)
					rows += 1
					var fl := ""
					if worst < -0.1:
						fl = " <<TUNNEL"
						bad += 1
					var endy: float = lasty
					var thru: String = ""
					if top > 1.0 and endy < top - 0.3:
						thru = " <<DECK_PASS"
						bad += 1
					print("[WP] prop %s x=%.1f v=%d ang=%d top=%.2f endy=%.2f worst=%.3f miny=%.2f valid=%s%s%s" % [k, x, spd, ang, top, endy, worst, miny, is_instance_valid(parts[0]), fl, thru])
					if is_instance_valid(p):
						p.free()
					await physics_frame


func _sail() -> void:
	# fighter standing on floor/decks under sweeping sails for 14 s sim (>1 rev ~ 7s)
	var xs: Array = []
	var xx := -7.0
	while xx <= 7.4:
		xs.append(xx)
		xx += 0.5
	for x in xs:
		for down in [false, true]:
			var wx: float = x * H
			var top := _surf(wx, 3)
			var f := _spawn(Vector3(wx, top + 0.3, 0), Vector3.ZERO, down)
			var r := await _watch(f, 16.0, "")
			_report("sail x=%.2f down=%s" % [x, down], r)
			f.free()
			await physics_frame


func _misc() -> void:
	pass
