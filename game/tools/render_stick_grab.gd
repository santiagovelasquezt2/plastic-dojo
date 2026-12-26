extends SceneTree
## Right-stick hold in the glade: one tile per stick direction, 60 Hz Jolt.
## Usage: --script res://tools/render_stick_grab.gd -- --out=/abs/dir
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOTS := [
	["neutral", Vector2.ZERO], ["up", Vector2(0, 1)], ["ahead", Vector2(1, 0)],
	["behind", Vector2(-1, 0)], ["down", Vector2(0, -1)], ["up_ahead", Vector2(.707, .707)],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_temp_dir().path_join("sag/held")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Engine.physics_ticks_per_second = 60
	var arena := MATCH.instantiate()
	root.add_child(arena)
	await physics_frame
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for i in 2:
		var at := Vector3(-3.5 + i * .86, 1.2, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.4, ActiveRagdollFighter.WORLD))
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = hit.position
	arena._spawn_pair()
	# The tool drives the fighters. The match glue would feed the idle pads.
	arena.set_physics_process(false)
	var a: ActiveRagdollFighter = arena.fighters[0]
	var b: ActiveRagdollFighter = arena.fighters[1]
	a.facing = 1
	b.facing = -1
	var view := Camera3D.new()
	view.fov = 30
	root.add_child(view)
	for i in 40:
		await physics_frame
	a.press(&"grab", Vector2.RIGHT)
	for i in 75:
		await physics_frame
	if a.carrying != b:
		printerr("[SAG] FAIL no hold")
		quit(1)
		return
	for shot: Array in SHOTS:
		for i in 48:
			a.set_sticks(Vector2.ZERO, shot[1])
			await physics_frame
		view.global_position = a.pelvis.global_position + Vector3(0, .35, 7.5)
		view.make_current()
		a.set_sticks(Vector2.ZERO, shot[1])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, shot[0]], .92)
		print("[SAG] ", shot[0], " held=", a.carrying == b, " hp=", b.health)
	quit()
