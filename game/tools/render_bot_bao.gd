extends SceneTree
## Windmill review at 15 fixed draws/s and 120 Hz physics. Supply an existing
## output directory after --. Position and resources are controlled. Both
## fighters use live bot inputs from the end of the settling interval.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const BAO := preload("res://scenes/characters/master_bao.tscn")
const POT := preload("res://scenes/props/gold_pot.tscn")
const WIND := preload("res://scenes/stages/windmill.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 120
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[-1]):
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	for seed_value in [2, 7]:
		if not await _capture(seed_value, args[-1]):
			push_error("Could not capture Windmill seed %d" % seed_value)
			quit(1)
			return
	quit()


func _capture(seed_value: int, output: String) -> bool:
	var arena := MATCH.instantiate()
	arena.outfits = arena.outfits.duplicate()
	arena.outfits[1] = BAO
	arena.bot_seed = seed_value
	arena.bot_difficulty.assign([3, 4])
	arena.roster_locked = true
	arena.select_stage(WIND)
	root.add_child(arena)
	await physics_frame
	var space := root.world_3d.direct_space_state
	for i in 2:
		var at := Vector3(1.8 + 5.2 * i, 2.0, 0)
		var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 5, ActiveRagdollFighter.WORLD)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			arena.free()
			return false
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = hit.position
	arena._spawn_pair()
	for tick in 24:
		await physics_frame
	arena.bot_seats.assign([0, 1])
	var fighter: ActiveRagdollFighter = arena.fighters[1]
	if seed_value == 2:
		var item := POT.instantiate()
		item.position = fighter.position + Vector3(-.5, .3, 0)
		arena.add_child(item)
	else:
		fighter.chi = 3
	var start := Engine.get_physics_frames()
	for draw in (21 if seed_value == 2 else 13):
		await RenderingServer.frame_post_draw
		var elapsed := Engine.get_physics_frames() - start
		var name := "tang_%d_%03d.png" % [seed_value, elapsed]
		print("[BOT] ", name, " ", fighter.action, " ", fighter.frame)
		if root.get_texture().get_image().save_png(output.path_join(name)) != OK:
			arena.free()
			return false
	arena.free()
	return true
