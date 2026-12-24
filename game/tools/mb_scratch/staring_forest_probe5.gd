extends SceneTree
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
var hz := 60
func _initialize() -> void:
	_run.call_deferred()
func _top(x: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 20, 0), Vector3(x, -6, 0), 1)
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
	for cfg in [[4.0, -1.0, true], [-3.0, -1.0, true]]:
		for jump_every in [0, 40]:
			var f: ActiveRagdollFighter = FIGHTER.instantiate()
			f.position = Vector3(cfg[0], _top(cfg[0]) + 0.1, 0)
			root.add_child(f)
			for _i in roundi(0.5 * hz): await physics_frame
			var worst := 99.0
			var wl := []
			var maxx := 0.0
			var minx := 0.0
			var misses := 0
			for t in roundi(8.0 * hz):
				f.set_move(cfg[1], cfg[2])
				if jump_every > 0 and t % int(jump_every * hz / 60.0) == 0:
					f.press(&"jump")
				await physics_frame
				for limb: RigidBody3D in f.bodies.values():
					var p := limb.global_position
					var top := _top(p.x)
					if not is_nan(top):
						if p.y - top < worst:
							worst = p.y - top
							wl = [limb.name, p, top, t]
				maxx = maxf(maxx, f.pelvis.global_position.x)
				minx = minf(minx, f.pelvis.global_position.x)
			print("WALK cfg=", cfg, " jump_every=", jump_every, " hz=", hz, " worst_dy=%.3f" % worst, " end=", f.pelvis.global_position, " worstlimb=", wl, " hp=", f.health, " maxx=%.2f minx=%.2f" % [maxx, minx])
			f.free()
			await physics_frame
	print("[P5] done")
	quit(0)
