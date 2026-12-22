extends SceneTree
## Project the head and feet at every rendered step, including launch and respawn.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := EntityFrameCamera.new()
	root.add_child(camera)
	camera.set_process(false)
	var actors: Array[Node3D] = []
	for i in 4:
		var actor := Node3D.new()
		root.add_child(actor)
		actors.append(actor)
	camera.set_targets(actors)
	var violations := 0
	var samples := 0
	for hz in [60, 120]:
		for tick in range(hz * 4):
			var t: float = float(tick) / hz
			var spread := 2.0 + 8.0 * sin(t * PI / 2.0) ** 2
			actors[0].position = Vector3(-spread, 1.15, 0)
			actors[1].position = Vector3(spread, 1.15, 0)
			actors[2].position = Vector3(1, 1.15 + 6.6 * maxf(0, sin(t * PI)), 0)
			actors[3].position = Vector3(-5.8, 3.9, 0)
			if tick == hz * 2:
				camera.add_shake(0.8)
			camera._process(1.0 / hz)
			var viewport := camera.get_viewport().get_visible_rect().size
			for actor in actors:
				var head := camera.unproject_position(actor.position + Vector3.UP * 0.8) / viewport
				var feet := camera.unproject_position(actor.position + Vector3.DOWN * 1.15) / viewport
				samples += 1
				if head.y < 0.21 or feet.y > 0.89 or head.x < 0.06 or head.x > 0.94:
					if violations < 3:
						printerr("Outside play area at ", t, " head ", head, " feet ", feet)
					violations += 1
	print("[TV] ", samples, " samples, ", violations, " outside play area")
	quit(int(violations > 0))
