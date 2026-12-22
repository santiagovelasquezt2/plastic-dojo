extends SceneTree
## Project the head and feet at every rendered step, including launch and respawn.

var issues := {}
var panel_rects: Array[Rect2] = []
var timer: Rect2
var banner: Rect2
var safe_area: Rect2
var tested_tags := 0
var held_ticks := 0
var clustered_ticks := 0
const STATUS := "P3 disconnected. CPU playing until reconnect."

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := EntityFrameCamera.new()
	root.add_child(camera)
	camera._rng.seed = 19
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
		# A fighter is still live until the torso crosses the -7 m KO plane.
		actors[0].position = Vector3(-12, -6.9, 0)
		actors[1].position = Vector3(6, 5.9, 0)
		camera._process(1.0 / hz)
		var size := camera.get_viewport().get_visible_rect().size
		var low := camera.unproject_position(actors[0].position + Vector3.DOWN * 1.15) / size
		var high := camera.unproject_position(actors[1].position + Vector3.UP * 0.8) / size
		samples += 2
		if low.y > 0.89 or high.y < 0.21:
			printerr("Ring-out framing ", hz, " Hz head ", high, " feet ", low)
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
	# canvas_items scales the 1920x1080 HUD as a unit on a 720p TV.
	hud.size = root.content_scale_size
	hud.set_camera(camera)
	hud.set_process(false)
	_measure_layout(hud)
	_cluster_at_backings(hud)
	violations += await _live_heads(camera, hud)
	for reason in issues:
		violations += issues[reason]
	print("[TV] canvas=", hud.size, " tags=", tested_tags, " held ticks=", held_ticks,
		" clustered ticks=", clustered_ticks, " issues=", issues)
	print("[TV] ", samples, " samples, ", violations, " framing violations")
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
		_check_hud(camera, hud, cast, tick)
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
	print("[TV] live heads=", heads, " vertical range=", min_head, " .. ", max_head, " fell=", falling, " failures=", failures)
	await _holds(camera, hud, cast)
	return failures + int(not falling) + int(held_ticks < 100 or clustered_ticks == 0)


func _holds(camera: EntityFrameCamera, hud: GameHUD, cast: Array[RagdollFighter]) -> void:
	# Two real pairs grab on stacked levels. The lower carrier jumps into
	# the upper pair and the other pair drops through the bridge.
	for i in 4:
		cast[i].respawn_at(Vector3(-0.42 if i % 2 == 0 else 0.42, 1.3 if i < 2 else 6.3, 0))
	for tick in 590:
		await physics_frame
		if tick == 190:
			hud.show_status(STATUS)
		if tick == 420:
			hud.show_status("")
		for i in 4:
			var input := InputIntent.new()
			input.grab_pressed = i % 2 == 0 and tick == 200
			input.jump_pressed = (i == 0 and tick == 292) or (i == 2 and tick == 310)
			if i == 2 and tick == 310:
				input.move = Vector2(0, -1)
			input.punch_pressed = i % 2 == 0 and tick == 445
			cast[i].apply_intent(input, 1.0 / 120)
		if cast[0].is_holding_fighter() and cast[2].is_holding_fighter():
			held_ticks += 1
		camera._process(1.0 / 120)
		_check_hud(camera, hud, cast, 660 + tick)


func _fail(reason: String, tick: int, sample: Variant) -> void:
	if not issues.has(reason):
		printerr("[TV] ", reason, " first tick=", tick, " sample=", sample)
	issues[reason] = issues.get(reason, 0) + 1


func _measure_layout(hud: GameHUD) -> void:
	# Mirror GameHUD's drawn backings including 2 px shadow offset 4 px down.
	var size := hud.size
	safe_area = Rect2(size * 0.05, size * 0.9)
	var panel_width := 356.0
	var stride := panel_width + 26.0
	var left := (size.x - panel_width - 3 * stride) * 0.5
	for i in 4:
		var rect := Rect2(left + stride * i, roundf(size.y * 0.05) + 6, panel_width, 98)
		panel_rects.append(rect.grow_individual(2, 0, 2, 6))
		var label_width := hud._font.get_string_size("P%d (CPU)" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var score_width := hud._font.get_string_size("99999", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		if 16 + label_width > panel_width - 40 - score_width - 14:
			_fail("crown obscures player label", 0, i)
		for side in ["RED", "BLUE"]:
			var tag := "%s  P%d (CPU)" % [side, i + 1]
			var team_width := hud._font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			var points := hud._font.get_string_size("999", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			if 16 + team_width > panel_width - 40 - points - 14:
				_fail("team leader overlaps crown", 0, tag)
	var time_width := hud._font.get_string_size("02:58", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	timer = Rect2(roundf((size.x - time_width) * 0.5) - 22, size.y * 0.95 - 70, time_width + 44, 60).grow_individual(2, 0, 2, 6)
	var status_width := hud._font.get_string_size(STATUS, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 48
	banner = Rect2((size.x - status_width) * 0.5, size.y * 0.05 + 116, status_width, 46).grow(1)
	for resolution in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var scale: Vector2 = resolution / size
		var crop := Rect2(resolution * 0.05, resolution * 0.9)
		for backing in panel_rects + [timer, banner]:
			if not crop.encloses(Rect2(backing.position * scale, backing.size * scale)):
				_fail("backing outside crop", 0, backing)


func _check_hud(camera: EntityFrameCamera, hud: GameHUD, cast: Array[RagdollFighter], tick: int) -> void:
	var scale := hud.size / camera.get_viewport().get_visible_rect().size
	var faces: Array[Vector2] = []
	var radii: Array[float] = []
	var tips: Array[Vector2] = []
	for fighter in cast:
		if not fighter.is_alive:
			continue
		var head := fighter._head.global_position
		var shape := (fighter._head.get_child(0) as CollisionShape3D).shape as SphereShape3D
		var face := camera.unproject_position(head) * scale
		var radius := face.distance_to(camera.unproject_position(head + Vector3.RIGHT * shape.radius) * scale)
		faces.append(face)
		radii.append(radius)
		tips.append((camera.unproject_position(fighter.get_head_position()) * scale).round() + Vector2.UP * 8)
	_check_markers(hud, tick, faces, radii, tips)


func _cluster_at_backings(hud: GameHUD) -> void:
	# Force identical projections just clear of each backing. The status
	# and timer cases exercise the top/bottom marker clamps, respectively.
	for position in [banner.get_center().x, timer.get_center().x + timer.size.x * 0.5 + 32]:
		var near_timer: bool = position != banner.get_center().x
		hud.show_status("" if near_timer else STATUS)
		var face := Vector2(position, timer.get_center().y if near_timer else banner.end.y + 32)
		var tip := face + Vector2.UP * 52
		_check_markers(hud, -1, [face, face, face, face], [24.0, 24.0, 24.0, 24.0], [tip, tip, tip, tip])
	hud.show_status("")


func _check_markers(hud: GameHUD, tick: int, faces: Array[Vector2], radii: Array[float], tips: Array[Vector2]) -> void:
	var occupied: Array[Vector2] = []
	var clustered := false
	var backings := panel_rects.duplicate()
	backings.append(timer)
	if not hud._status_text.is_empty():
		backings.append(banner)
	for i in tips.size():
		var center := hud._marker_center(tips[i], occupied, faces, radii)
		var direction := (tips[i] - center).normalized()
		var base := center + direction * 10
		var side := direction.orthogonal() * 12
		var triangle := PackedVector2Array([base + side, base - side, center + direction * 26])
		var bounds := Rect2(center - Vector2(20, 20), Vector2(40, 40))
		for vertex in triangle:
			bounds = bounds.expand(vertex)
		tested_tags += 1
		if not safe_area.encloses(bounds):
			_fail("marker outside crop", tick, bounds)
		for rect in backings:
			if rect.intersects(bounds):
				_fail("marker overlaps HUD", tick, [bounds, rect])
			if faces[i].clamp(rect.position, rect.end).distance_to(faces[i]) < radii[i]:
				_fail("face overlaps HUD", tick, [faces[i], rect])
		for other in occupied:
			if center.distance_to(other) < 45:
				_fail("number circles overlap", tick, [center, other])
		for j in faces.size():
			if j != i and tips[i].distance_to(tips[j]) < 45:
				clustered = true
			if center.distance_to(faces[j]) < 20 + radii[j]:
				_fail("number covers face", tick, [i, j, center, faces[j], radii[j]])
			for k in 3:
				var nearest := Geometry2D.get_closest_point_to_segment(faces[j], triangle[k], triangle[(k + 1) % 3])
				if nearest.distance_to(faces[j]) < radii[j]:
					_fail("pointer covers face", tick, [i, j, center, faces[j], radii[j]])
					break
		occupied.append(center)
	if clustered and tick >= 0:
		clustered_ticks += 1
