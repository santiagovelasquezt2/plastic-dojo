extends SceneTree
## Camera lead probe: in each solo challenge, walk P1 to both stage ends and
## report whether the head/pelvis/feet leave the frame and whether the lens moves.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _report(solo, tag: String) -> void:
	var cam: Camera3D = solo.arena.camera
	var vp := cam.get_viewport().get_visible_rect().size
	for f in solo.arena.fighters:
		var parts := {"head": f.bodies.Head.global_position, "pelvis": f.pelvis.global_position}
		var line := "%s %s cam=%s script=%s" % [tag, f.name, cam.global_position, cam.get_script() != null]
		for k in parts:
			var p: Vector3 = parts[k]
			var s := cam.unproject_position(p)
			var on := Rect2(Vector2.ZERO, vp).has_point(s) and not cam.is_position_behind(p)
			line += " %s=%s(%.2f,%.2f)%s" % [k, p, s.x / vp.x, s.y / vp.y, "" if on else " OFFSCREEN"]
		print(line)


func _run() -> void:
	await process_frame
	for row in [1, 2, 4]:
		var solo := SOLO.instantiate()
		solo.start_mode = row
		root.add_child(solo)
		await _ticks(30)
		await _report(solo, "row%d start" % row)
		for dir in [-1, 1]:
			for i in 600:
				solo.arena.player.set_move(dir)
				await physics_frame
				if i % 150 == 149:
					_report(solo, "row%d dir%d t%d" % [row, dir, i])
		solo.arena.player.set_move(0)
		solo.queue_free()
		await _ticks(2)
	quit()
