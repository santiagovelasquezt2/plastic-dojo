extends SceneTree
## FT-1/FT-2 drop matrix. Slam ragdolls onto every one-way deck segment
## (seams included) and floor slab of each stage at 10-30 m/s with spin.
## A limb counts as through when its centre stays under the surface it
## was dropped on for more than 2 ticks. Pass stage names after --.
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const ALL := ["glade", "windmill", "whale_restaurant", "lion_temple",
	"staring_forest", "ninja_hideout", "village", "city_park"]
const SPEEDS := [10.0, 15.0, 20.0, 25.0, 30.0]
const SPINS := [0.0, 14.0, -26.0]
var arena: Node3D
var stage: Node3D
var total := 0
var through := 0
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(q)


func _sites() -> Array:
	# [label, x, surface_y, mask, x_min, x_max]
	var out := []
	for deck in stage.get_children():
		if not deck is StaticBody3D or not deck.is_in_group(&"one_way_platform"):
			continue
		for child in deck.get_children():
			if not child is CollisionShape3D or not child.shape is ConcavePolygonShape3D:
				continue
			var faces: PackedVector3Array = child.shape.get_faces()
			var lo := INF
			var hi := -INF
			for i in range(0, faces.size(), 6):
				lo = minf(lo, child.to_global(faces[i]).x)
				hi = maxf(hi, child.to_global(faces[i + 1]).x)
			for i in range(0, faces.size(), 6):
				var a: Vector3 = child.to_global(faces[i])
				var b: Vector3 = child.to_global(faces[i + 1])
				for f in [0.0, 0.02, 0.5, 0.98]:
					var x := lerpf(a.x, b.x, f)
					if x - lo < 0.2 or hi - x < 0.2:
						continue
					var hit := _ray(Vector3(x, a.y + 3, 0), Vector3(x, a.y - 3, 0), 2)
					if hit.get("collider") == deck:
						out.append(["%s/%d/%.2f" % [deck.name, i / 6, f], x, hit.position.y, 2, lo + 0.15, hi - 0.15])
			break
	var floor := stage.get_node_or_null("Floor") as StaticBody3D
	if floor:
		var x0: float = -stage.kill_x * H * 0.8
		var x: float = x0
		while x < -x0:
			var hit := _ray(Vector3(x, 8, 0), Vector3(x, -6, 0), 1)
			if hit.get("collider") == floor and hit.normal.y > 0.7:
				out.append(["Floor/%.2f" % x, x, hit.position.y, 1, x - 0.6, x + 0.6])
			x += 1.13
	return out


func _drop(site: Array, speed: float, spin: float, downed: bool) -> Array:
	var actor: ActiveRagdollFighter = FIGHTER.instantiate()
	actor.position = Vector3(site[1], site[2] + 1.15, 0)
	arena.add_child(actor)
	actor.knocked_down = downed
	actor._down_time = 1.0 if downed else 0.0
	actor.grounded = false
	var com := actor.pelvis.global_position
	for limb: RigidBody3D in actor.bodies.values():
		var r := limb.global_position - com
		limb.angular_velocity = Vector3.BACK * spin
		limb.linear_velocity = Vector3.DOWN * speed + (Vector3.BACK * spin).cross(r)
	return [actor, site, 0, 0, 0.0]


func _run_stage(label: String) -> void:
	if arena:
		arena.free()
		await physics_frame
	arena = Node3D.new()
	root.add_child(arena)
	stage = load("res://scenes/stages/" + label + ".tscn").instantiate()
	stage.scale = Vector3.ONE * H
	arena.add_child(stage)
	await physics_frame
	await physics_frame
	var sites := _sites()
	var hz := Engine.physics_ticks_per_second
	var fails := []
	var cached_y := {}
	for downed in [true, false]:
		for speed in SPEEDS:
			for spin in SPINS:
				var probes := []
				for site in sites:
					probes.append(_drop(site, speed, spin, downed))
				for tick in roundi(0.6 * hz):
					await physics_frame
					for p in probes:
						var actor: ActiveRagdollFighter = p[0]
						var site: Array = p[1]
						var below := false
						var mask: int = site[3]
						for limb: RigidBody3D in actor.bodies.values():
							var at := limb.global_position
							if at.x > site[4] and at.x < site[5]:
								var bx := roundi(at.x * 50.0)
								var ck := "%d:%d:%d" % [mask, bx, roundi(site[2] * 4.0)]
								var sy: float
								if cached_y.has(ck):
									sy = cached_y[ck]
								else:
									var rh := _ray(Vector3(at.x, site[2] + 0.8, 0), Vector3(at.x, site[2] - 2.0, 0), mask)
									sy = rh.position.y if (not rh.is_empty() and rh.normal.y > 0.5) else -999.0
									cached_y[ck] = sy
								if sy > -900.0 and at.y < sy - 0.04:
									below = true
									p[4] = minf(p[4], at.y - sy)
						p[2] = p[2] + 1 if below else 0
						p[3] = maxi(p[3], p[2])
				for p in probes:
					total += 1
					var site: Array = p[1]
					var key := "%s/%s" % [label, site[0]]
					if p[3] > 2:
						through += 1
						fails.append("%s v%d w%d %s ticks=%d depth=%.2f" % [key, speed, spin, "down" if downed else "air", p[3], p[4]])
					p[0].free()
	report[label] = [sites.size(), fails]
	var deck_fails := 0
	var floor_fails := 0
	var max_depth := 0.0
	for f: String in fails:
		if "/Floor/" in f:
			floor_fails += 1
		else:
			deck_fails += 1
		var idx: int = f.rfind("depth=")
		if idx >= 0:
			max_depth = minf(max_depth, float(f.substr(idx + 6)))
	print("[FALL] %s sites=%d fails=%d (deck=%d floor=%d worst=%.2f)" % [label, sites.size(), fails.size(), deck_fails, floor_fails, max_depth])
	for f in fails.slice(0, 5000 if OS.has_environment("FALL_ALL") else 12):
		print("[FALL]   ", f)


func _run() -> void:
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = PackedStringArray(ALL)
	for label in names:
		await _run_stage(label)
	print("[FALL] TOTAL drops=%d through=%d (%.1f%%) hz=%d" % [total, through, 100.0 * through / maxi(total, 1), Engine.physics_ticks_per_second])
	quit()
