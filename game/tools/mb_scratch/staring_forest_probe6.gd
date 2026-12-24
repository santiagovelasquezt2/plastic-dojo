extends SceneTree
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
func _initialize() -> void:
	_run.call_deferred()
func _top(x: float, mask := 1) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 20, 0), Vector3(x, -6, 0), mask)
	q.hit_back_faces = false
	var h := root.world_3d.direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else NAN
func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await physics_frame
	var stage: Node3D = load("res://scenes/stages/staring_forest.tscn").instantiate()
	root.add_child(stage)
	for _i in 3: await physics_frame
	var bad := 0
	for k in ["clay_pot", "gold_pot", "crate", "fish", "noodles", "nunchaku", "shuriken", "staff"]:
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % k)
		for v in [Vector2(60, 0), Vector2(100, 0), Vector2(150, -20), Vector2(0, -60), Vector2(0, -100), Vector2(40, -80), Vector2(-100, 10), Vector2(-150, 0)]:
			var starts := [Vector3(10, 5, 0), Vector3(-10, 6.5, 0), Vector3(0.5, 7, 0), Vector3(-4.7, 5, 0), Vector3(3.5, 5, 0), Vector3(-1.0, 2, 0)]
			var props := []
			for s in starts:
				var p: RigidBody3D = scene.instantiate()
				root.add_child(p)
				p.global_position = s
				p.linear_velocity = Vector3(v.x, v.y, 0)
				props.append(p)
			var maxabs := []
			var miny := []
			for p in props: 
				maxabs.append(0.0)
				miny.append(99.0)
			for t in roundi(1.5 * hz):
				await physics_frame
				for i in props.size():
					if is_instance_valid(props[i]):
						maxabs[i] = maxf(maxabs[i], absf(props[i].global_position.x))
						miny[i] = minf(miny[i], props[i].global_position.y)
			for i in props.size():
				var p = props[i]
				if is_instance_valid(p):
					var gp: Vector3 = p.global_position
					var ft := _top(gp.x)
					if maxabs[i] > 12.4 or miny[i] < -1.0 or (not is_nan(ft) and gp.y < ft - 0.3):
						bad += 1
						print("PROPBAD ", k, " hz=", hz, " start=", starts[i], " v=", v, " end=", gp, " max|x|=%.2f miny=%.2f floor=%.2f" % [maxabs[i], miny[i], ft])
					p.free()
			await physics_frame
	for kn in [false, true]:
		for v in [Vector2(60, 0), Vector2(100, 0), Vector2(150, -20), Vector2(0, -80), Vector2(0, -120), Vector2(-100, 0)]:
			for sx in [-11.0, 0.0, 6.5, 11.0]:
				var f: ActiveRagdollFighter = FIGHTER.instantiate()
				f.position = Vector3(sx, _top(sx) + 1.5, 0)
				root.add_child(f)
				f.knocked_down = kn
				f._down_time = 1.0 if kn else 0.0
				f.grounded = false
				for limb: RigidBody3D in f.bodies.values():
					limb.linear_velocity = Vector3(v.x, v.y, 0)
				var maxx := 0.0
				var miny := 99.0
				for t in roundi(1.0 * hz):
					await physics_frame
					maxx = maxf(maxx, absf(f.pelvis.global_position.x))
					miny = minf(miny, f.pelvis.global_position.y)
				var p := f.pelvis.global_position
				var ft := _top(p.x)
				if maxx > 12.5 or f.health <= 0 or (not is_nan(ft) and p.y < ft - 0.2):
					bad += 1
					print("FIGHTERBAD hz=", hz, " kn=", kn, " v=", v, " sx=", sx, " end=", p, " hp=", f.health, " max|x|=%.2f miny=%.2f floor=%.2f" % [maxx, miny, ft])
				f.free()
				await physics_frame
	print("[P6] done bad=", bad)
	quit(0)
