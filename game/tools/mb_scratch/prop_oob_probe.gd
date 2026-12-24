extends SceneTree
# Where do hard-thrown props end up on the four stages this branch owns?
const KINDS := ["clay_pot","crate","fish","gold_pot","noodles","nunchaku","shuriken","staff"]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var s: String = OS.get_cmdline_user_args()[0]
	var stage: Node3D = load("res://scenes/stages/%s.tscn" % s).instantiate()
	stage.scale = Vector3.ONE * 1.7
	root.add_child(stage)
	for i in 3: await physics_frame
	var n := 0; var lost := 0
	for k in KINDS:
		var scene: PackedScene = load("res://scenes/props/%s.tscn" % k)
		for v in [Vector3(30,5,0), Vector3(-30,5,0), Vector3(60,0,0), Vector3(-60,0,0), Vector3(0,-50,0), Vector3(25,-40,0), Vector3(-25,-40,0)]:
			for m in ["SpawnP1","SpawnP2"]:
				var p: WeaponProp = scene.instantiate()
				var at: Vector3 = stage.get_node(m).global_position + Vector3.UP * 1.2
				p.position = at
				root.add_child(p)
				await physics_frame
				p.linear_velocity = v
				var where := at
				for i in roundi(0.8 * hz):
					await physics_frame
					if not is_instance_valid(p): break
					where = p.global_position
				n += 1
				var l := stage.to_local(where)
				if where.y < -1.0 or absf(l.x) > stage.kill_x:
					lost += 1
					print("LOST %s %s hz=%d from=%s v=%s at=%s" % [s, k, hz, at, v, where])
				if is_instance_valid(p): p.free()
	print("PROPS %s hz=%d runs=%d lost=%d" % [s, hz, n, lost])
	quit()
