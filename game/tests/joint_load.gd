extends SceneTree
## A reproducible load test independent of bot decisions and contact order.
var puppet := RagdollFighter.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	var start := Vector3(-2.54, 3.54, 0)
	puppet.setup(3, Color.RED, start)
	root.add_child(puppet)
	await physics_frame
	var peak := 0.0
	var longest := 0
	var worst := ""
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
		for struck in [puppet._lower_arm_r, puppet._lower_arm_l, puppet._lower_leg_l, puppet._head]:
			puppet.respawn_at(start)
			await physics_frame
			for body in puppet.get_ragdoll_bodies():
				body.linear_velocity = Vector3(6.6, 12.9, 0)
			# Inject a local velocity change comparable to a projectile impact.
			struck.apply_central_impulse(direction * struck.mass * 18.0)
			var streak := 0
			for step in 90:
				await physics_frame
				var separation := 0.0
				for spec in puppet._joint_specs:
					var p: Vector3 = puppet._bodies[spec.a].to_global(spec.anchor - puppet._rest_offsets[spec.a])
					var q: Vector3 = puppet._bodies[spec.b].to_global(spec.anchor - puppet._rest_offsets[spec.b])
					if not p.is_finite() or not q.is_finite():
						quit(1)
						return
					separation = maxf(separation, p.distance_to(q))
					if separation > peak:
						peak = separation
						worst = "%s struck %s joint %s tick %d" % [direction, struck.name, spec.name, step]
				streak = streak + 1 if separation > 0.1 else 0
				longest = maxi(longest, streak)
	print("[LOAD] positions=", ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/position_steps"), " worst=", worst, " peak=", peak, " consecutive=", longest)
	quit(int(peak >= 0.025 or longest > 0))
