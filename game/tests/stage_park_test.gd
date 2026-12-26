extends SceneTree

const PARK := preload("res://scenes/stages/city_park.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("[STAGE_PARK] FAIL ", label)
		failed = true


func _point(u: float, v: float) -> Vector3:
	return Vector3((u - 320.0) / 64.0, (325.0 - v) / 64.0, 0)


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _contact(u: float, v: float, node: String, layer: int) -> void:
	var pos := _point(u, v)
	var hit := _ray(pos + Vector3.UP * 0.1, pos - Vector3.UP * 0.1, layer)
	_check(hit.get("collider") == stage.get_node(node) and hit.position.distance_to(pos) < 0.002,
		"%s contact at (%s, %s)" % [node, u, v])


func _geometry() -> void:
	for x in [73, 102, 320, 475, 504]:
		_contact(x, 325, "Floor", 1)
	# Reference fighters stand on the paving under both eaves, so nothing may
	# catch a body between the eave and the lane, on any solid or deck layer.
	for offset in [-14, 0, 14]:
		for centre in [87, 490]:
			var hit := _ray(_point(centre + offset, 230), _point(centre + offset, 335), 3)
			_check(hit.get("collider") == stage.get_node("Floor") and absf(hit.position.y) < 0.002,
				"Open recess at %s" % (centre + offset))
	# Reference has no bench under the eaves (vI8rW2C8cbY 35 s; research
	# city_park_1.jpg). The old seat line is open air above the paving.
	for offset in [-14, 0, 14]:
		for u in [87 + offset, 490 + offset]:
			var seat := _point(u, 303)
			_check(_ray(seat + Vector3.UP * 0.1, seat - Vector3.UP * 0.1, 0xFFFFFFFF).is_empty()
				and _ray(seat - Vector3.UP * 0.1, seat + Vector3.UP * 0.1, 0xFFFFFFFF).is_empty(),
				"No seat contact at %s" % u)
	for x in [-87, 0, 90, 101.75]:
		_contact(x, 157 + x*47.0/102, "LeftRoof", 2)
	for x in [475.25, 487, 548, 640, 664]:
		_contact(x, 207 - (x-475)*60.0/165, "RightRoof", 2)
	for x in [102.25, 300, 474.75]:
		var hit := _ray(_point(x, 40), _point(x, 335), 3)
		_check(hit.get("collider") == stage.get_node("Floor"), "Open lane at %s" % x)
	for uv in [Vector2(72, 300), Vector2(505, 300), Vector2(-88, 70), Vector2(665, 70)]:
		var end := _point(uv.x, uv.y)
		var hit := _ray(_point(320, uv.y), end + Vector3.RIGHT * signf(end.x), 1)
		_check(hit.get("collider") == stage.get_node("Walls") and absf(hit.position.x - end.x) < 0.002,
			"Limit at %s" % uv)


func _view() -> void:
	var camera: Camera3D = stage.get_node("Camera3D")
	var scale := Vector2(640, 360) / root.get_visible_rect().size
	_check(root.get_camera_3d() == camera, "Current camera")
	for uv in [Vector2(102, 204), Vector2(475, 207), Vector2(0, 157), Vector2(640, 147), Vector2(102, 325)]:
		var actual := camera.unproject_position(_point(uv.x, uv.y)) * scale
		_check(actual.distance_to(uv) < 0.1, "P1 projection %s vs %s" % [actual, uv])
	var starts := [Vector2(258, 325), Vector2(374, 325), Vector2(0, 157), Vector2(548, 180.45)]
	for i in 4:
		var spawn: Marker3D = stage.get_node("SpawnP%d" % (i+1))
		var uv := camera.unproject_position(spawn.global_position) * scale
		_check(is_zero_approx(spawn.position.z) and uv.distance_to(starts[i]) < 0.1, spawn.name)
		_contact(uv.x, uv.y, ["Floor", "Floor", "LeftRoof", "RightRoof"][i], 1 if i < 2 else 2)
	var moon: DirectionalLight3D = stage.get_node("Moonlight")
	_check(moon.shadow_enabled and moon.light_color.b > moon.light_color.r, "Moonlight")
	for batch in ["stone", "wood", "paper", "night", "paving", "halo", "solid"]:
		var piece := stage.get_node_or_null("Scenery/" + batch) as MeshInstance3D
		_check(piece != null and piece.material_override is ShaderMaterial, "Material " + batch)
		if piece != null and batch not in ["solid", "halo"]:
			var texture: Texture2D = piece.material_override.get_shader_parameter("grain")
			_check(texture != null and texture.get_width() <= 512 and texture.get_height() <= 512,
				"Map " + batch)


func _finishes() -> void:
	var path := "res://assets/stages/city_park/city_park.glb"
	var model := FileAccess.open(path, FileAccess.READ)
	_check(model != null and model.get_length() <= 6_000_000, "GLB size budget")
	for batch in ["bronze", "slate", "valleys", "ink", "bark", "paving"]:
		var part := stage.get_node_or_null("Scenery/" + batch) as MeshInstance3D
		_check(part != null and part.mesh != null and part.visible, "Scenery " + batch)
		if part == null:
			continue
		var finish := part.material_override as ShaderMaterial
		_check(finish != null and finish.shader != null, "Finish " + batch)
		if finish == null:
			continue
		if batch in ["bronze", "slate", "valleys"]:
			_check(finish.get_shader_parameter("valleys") == (batch == "valleys"), "Tiles " + batch)
			_check(finish.get_shader_parameter("bronze") == (batch == "bronze"), "Glaze " + batch)
		if batch in ["bark", "paving"]:
			var texture := finish.get_shader_parameter("grain") as Texture2D
			_check(texture != null and texture.resource_path.ends_with("/" + batch + ".png"),
					"Texture binding " + batch)
		if batch == "paving":
			_check(finish.get_shader_parameter("ground") == true, "Moonlit paving")
			# Keep relief below the fighters' feet within two P1 pixels
			# of the level collision plane, including inside the joints.
			var bounds := part.mesh.get_aabb()
			_check(bounds.position.y < 0 and bounds.end.y > 0, "Relief crosses lane height")
			_check(maxf(-bounds.position.y, bounds.end.y) <= 2.0 / 64.0, "Paving contact height")
			_check(bounds.position.x <= _point(73, 325).x and bounds.end.x >= _point(504, 325).x
					and bounds.position.z < 0 and bounds.end.z > 0, "Paving spans lane")
	# No unseen perches: the two tiled roofs are the only one-way decks.
	var decks := []
	for node in stage.get_children():
		if node.is_in_group("one_way_platform"):
			decks.append(String(node.name))
	decks.sort()
	_check(decks == ["LeftRoof", "RightRoof"], "One-way decks %s" % [decks])
	for seat in ["LeftBench", "RightBench"]:
		_check(not stage.has_node(seat), "No " + seat)


func _traverse(name: String, pos: Vector3, slope: float, rate: int) -> void:
	var deck: StaticBody3D = stage.get_node(name)
	_check(deck.is_in_group("one_way_platform"), "Roof group " + name)
	var body := CharacterBody3D.new()
	body.collision_mask = 3
	body.collision_layer = 4
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.06
	shape.shape = ball
	body.add_child(shape)
	body.position = pos - Vector3.UP * 0.28
	root.add_child(body)
	await physics_frame
	var step := Vector3.UP * (3.0 / rate)
	for i in range(rate / 4):
		body.move_and_collide(step)
		await physics_frame
	_check(body.position.y > pos.y + 0.44, "Rise through " + name)
	var landed := false
	for i in range(rate / 4):
		var contact := body.move_and_collide(-step)
		if contact:
			landed = contact.get_collider() == deck
			var normal := Vector3(-slope, 1, 0).normalized()
			_check(contact.get_normal().dot(normal) > 0.999, "Normal " + name)
			_check(absf(normal.dot(body.position-pos) - ball.radius) < 0.005, "Rest height " + name)
			break
		await physics_frame
	_check(landed, "Landing on " + name)
	stage.set_drop_through(body, deck, true)
	await physics_frame
	body.move_and_collide(Vector3.DOWN * 0.42)
	_check(body.position.y < pos.y - 0.3, "Drop through " + name)
	stage.set_drop_through(body, deck, false)
	_check(body.get_collision_exceptions().is_empty(), "Restore " + name)
	body.queue_free()
	await physics_frame


func _walk(deck: String, start: Vector3, direction: float, rate: int) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 3
	body.floor_constant_speed = true
	body.floor_snap_length = 0.08
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.09
	shape.shape = ball
	body.add_child(shape)
	body.position = start + Vector3.UP * 0.102
	root.add_child(body)
	await physics_frame
	var foot := body.position
	for sign_x in [direction, -direction]:
		for tick in range(rate / 2):
			body.velocity = Vector3(sign_x * 3.0, -1.0, 0)
			body.move_and_slide()
			if not body.is_on_floor():
				_check(false, "Lost contact on %s at %d Hz" % [deck, rate])
				break
			await physics_frame
		if sign_x == direction:
			_check(body.position.y > foot.y + 0.4 and absf(body.position.x-foot.x) > 1.1,
				"Climb " + deck)
	_check(body.position.distance_to(foot) < 0.08, "Descend " + deck)
	body.queue_free()
	await physics_frame


func _run() -> void:
	stage = PARK.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	_view()
	_geometry()
	_finishes()
	# --fixed-fps controls display cadence. Exercise both physics rates independently.
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await process_frame
		await physics_frame
		_check(absf(stage.get_physics_process_delta_time() - 1.0/rate) < 0.00001, "Tick %d" % rate)
		await _traverse("LeftRoof", _point(90, 198.47), -47.0/102, rate)
		await _traverse("RightRoof", _point(487, 202.64), 60.0/165, rate)
		await _walk("LeftRoof", _point(68, 188.3333), -1.0, rate)
		await _walk("RightRoof", _point(508, 195), 1.0, rate)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_PARK] PASS")
	quit(1 if failed else 0)
