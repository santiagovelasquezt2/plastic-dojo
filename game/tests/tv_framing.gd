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
	var hud := GameHUD.new()
	root.add_child(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for resolution in [Vector2(1280, 720), Vector2(1920, 1080)]:
		hud.size = resolution
		for pile in [Vector2.ZERO, resolution * 0.5, resolution, Vector2(-40, 2000)]:
			var occupied: Array[Vector2] = []
			for id in 4:
				var center := hud._marker_center(pile, occupied)
				var safe := Rect2(resolution * 0.05, resolution * 0.9).grow(-26)
				if not safe.has_point(center) or center.y < resolution.y * 0.05 + 130:
					violations += 1
				for other in occupied:
					if center.distance_to(other) < 45:
						violations += 1
				occupied.append(center)
	violations += await _live_heads(camera, hud)
	print("[TV] ", samples, " samples, ", violations, " outside play area")
	quit(int(violations > 0))

func _live_heads(camera: EntityFrameCamera, hud: GameHUD) -> int:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	var cast: Array[RagdollFighter] = []
	for i in 4:
		var fighter := RagdollFighter.new()
		fighter.setup(i, Color.WHITE, Vector3(-7.5 + 5 * i, 1.3, 0))
		root.add_child(fighter)
		cast.append(fighter)
	camera.set_targets(cast)
	camera._rng.seed = 14
	var failures := 0
	var min_head := 1.0
	var max_head := 0.0
	var falling := false
	var heads := 0
	for tick in 660:
		await physics_frame
		if tick == 242 or tick == 390:
			camera.add_shake(0.85)
		if tick == 380:
			cast[0].respawn_at(Vector3(-12.5, 1.1, 0))
		if tick == 510:
			cast[0].respawn_at(Vector3(-4.5, 4.0, 0))
		for fighter in cast:
			var intent := InputIntent.new()
			intent.jump_pressed = tick == 240
			fighter.apply_intent(intent, 1.0 / 120)
		camera._process(1.0 / 120)
		var occupied: Array[Vector2] = []
		for fighter in cast:
			if not fighter.is_alive:
				continue
			var head := fighter.get_head_position()
			falling = falling or head.y < -1
			var projected := camera.unproject_position(head) / camera.get_viewport().get_visible_rect().size
			heads += 1
			min_head = minf(min_head, projected.y)
			max_head = maxf(max_head, projected.y)
			if projected.y < 0.19 or projected.y > 0.91 or projected.x < 0.05 or projected.x > 0.95:
				if failures < 3:
					print("[TV] tick=", tick, " player=", fighter.player_id, " projected=", projected)
				failures += 1
			var center := hud._marker_center(projected * hud.size + Vector2.UP * 8, occupied)
			for other in occupied:
				if center.distance_to(other) < 45:
					failures += 1
			occupied.append(center)
	print("[TV] live heads=", heads, " vertical range=", min_head, " .. ", max_head, " fell=", falling, " failures=", failures)
	return failures + int(not falling)
