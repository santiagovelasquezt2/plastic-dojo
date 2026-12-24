extends SceneTree
const MATCH := preload("res://scenes/matches/glade_match.tscn")
var hz := 60
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	for stage in ["staring_forest", "glade"]:
		for tx in [-10.0, -4.7, 6.0]:
			var vp := SubViewport.new()
			vp.own_world_3d = true
			root.add_child(vp)
			var arena := MATCH.instantiate()
			if stage != "glade":
				arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
			arena.mode_name = "Deathmatch"
			arena.seconds = 30
			arena.damage_scoring = true
			vp.add_child(arena)
			for _i in roundi(1.0 * hz):
				await physics_frame
			var f: ActiveRagdollFighter = arena.fighters[0]
			var ys: float = 0.0
			var drop := Vector3(tx, -4.2 if stage == "glade" else -6.0, 0) - f.pelvis.global_position
			if stage == "glade":
				drop = Vector3(0.0, -4.2, 0) - f.pelvis.global_position
			for part: RigidBody3D in f.bodies.values():
				part.global_position += drop
			for _i in 8:
				await physics_frame
			print("MATCH_RESCUE stage=", stage, " tx=", tx, " hp=", f.health, " y=%.2f" % f.pelvis.global_position.y, " winner=", arena.mode.winner, " stage_scale=", arena.stage.scale)
			vp.free()
			await physics_frame
	print("[P4] done")
	quit(0)
