extends SceneTree
# Gradual fall-through: put a grounded fighter just under the floor and let it fall.
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	for s in ["glade","staring_forest","village","windmill","whale_restaurant","lion_temple","ninja_hideout","city_park"]:
		for vy in [0.0, -20.0]:
			var stage: Node3D = load("res://scenes/stages/%s.tscn" % s).instantiate()
			stage.scale = Vector3.ONE * 1.7
			root.add_child(stage)
			for i in 3: await physics_frame
			var f: ActiveRagdollFighter = FIGHTER.instantiate()
			f.position = stage.get_node("SpawnP1").global_position
			root.add_child(f)
			for i in 40: await physics_frame
			var safe := f._last_safe_pos
			var start := f.pelvis.global_position
			for b: RigidBody3D in f.bodies.values():
				b.global_position += Vector3.DOWN * 3.2
				b.linear_velocity = Vector3(0, vy, 0)
			var low := 99.0
			for i in 150:
				await physics_frame
				low = minf(low, f.pelvis.global_position.y)
			print("RES %s vy=%.0f start=%s safe=%s hp=%d low=%.2f end=%s" % [s, vy, start, safe, f.health, low, f.pelvis.global_position])
			f.free(); stage.free()
			await physics_frame
	quit()
