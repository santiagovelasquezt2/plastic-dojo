extends SceneTree
## One gameplay frame per drill challenge, for reference-vs-ours comparison.
## --fixed-fps 60 --resolution 1280x720 -- <output directory>

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const ROWS := [5]
var solo


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _shift(fighter: Node, to: Vector3) -> void:
	var by: Vector3 = to - fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += by
		part.linear_velocity = Vector3.ZERO


func _run() -> void:
	var output: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	Engine.physics_ticks_per_second = 60
	if "--cards" in OS.get_cmdline_user_args():
		await _cards(output)
		quit()
		return
	for row: int in ROWS:
		solo = SOLO.instantiate()
		solo.save_path = ""
		root.add_child(solo)
		await process_frame
		solo.start_challenge(row)
		var arena = solo.arena
		var player = arena.player
		match row:
			3:
				await _ticks(60)
			5:
				_shift(player, arena.mode.zone.global_position + Vector3.UP * .9)
				await _ticks(150)
			6:
				await _ticks(90)
			7:
				await _ticks(80)
			8:
				await _ticks(40)
				await _shot(output, "row8_stand")
				for hit in 5:
					solo.drill.frog.receive_hit(player, 2, Vector3(0, 9.5, 0), false)
					await _ticks(14 if hit < 4 else 8)
		await _shot(output, "row%d" % row)
		solo.free()
		await process_frame
	quit()


## Objective card of every row, then the pages after a run and a fist earned.
func _cards(output: String) -> void:
	for row in [2, 3, 6, 8]:
		solo = SOLO.instantiate()
		solo.save_path = ""
		root.add_child(solo)
		await process_frame
		solo.brief_challenge(row)
		await _ticks(50)
		await _shot(output, "card%d" % row)
		if row == 3:
			solo.start_challenge(row)
			await _ticks(90)
			solo._award(solo.CUTS[row][0])
			solo.arena.hud.call_score()
			await _ticks(10)
			await _shot(output, "notice")
			solo._end()
			for page in 3:
				solo.arena.hud.page = page
				solo.arena.hud.queue_redraw()
				await process_frame
				await _shot(output, "page%d" % page)
		solo.free()
		await process_frame


func _shot(output: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label + ".png"))
	print("[DRILL_SHOT] ", label)
