extends SceneTree

const STAGE := preload("res://scenes/stages/whale_restaurant.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		printerr("[STAGE_WHALE] FAIL ", reason)
		failed = true


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _surface(point: Vector2, expected: StaticBody3D, mask: int) -> void:
	var pos := Vector3(point.x, point.y, 0)
	var hit := _ray(pos + Vector3.UP * 0.15, pos + Vector3.DOWN * 0.15, mask)
	_check(hit.get("collider") == expected and hit.position.distance_to(pos) < 0.002,
		"Missing surface at %s" % point)


func _traverse(deck: StaticBody3D, x: float, y: float, rate: int) -> void:
	var body := CharacterBody3D.new()
	body.collision_mask = 3
	body.collision_layer = 4
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.09
	body.add_child(shape)
	body.position = Vector3(x, y - 0.38, 0)
	root.add_child(body)
	await physics_frame
	for tick in range(rate / 4):
		body.move_and_collide(Vector3.UP * (3.2 / rate))
		await physics_frame
	_check(body.position.y > y + 0.36, "Ascent through " + deck.name)
	for tick in range(rate / 4):
		var hit := body.move_and_collide(Vector3.DOWN * (3.2 / rate))
		if hit:
			_check(hit.get_collider() == deck, "Wrong support")
			break
		await physics_frame
	_check(absf(body.position.y - y - 0.09) < 0.012, "Landing on " + deck.name)
	stage.set_drop_through(body, deck, true)
	await physics_frame
	body.move_and_collide(Vector3.DOWN * 0.42)
	_check(body.position.y < y - 0.25, "Drop through " + deck.name)
	stage.set_drop_through(body, deck, false)
	body.queue_free()
	await physics_frame


func _survey() -> void:
	var model := FileAccess.open("res://assets/stages/whale_restaurant/whale_restaurant.glb", FileAccess.READ)
	_check(model != null and model.get_length() <= 5_800_000, "Whale Restaurant GLB exceeds 5,800,000 bytes")
	var camera := stage.get_node("Camera3D") as Camera3D
	_check(camera == root.get_camera_3d() and camera.fov == 35.0 and
		camera.keep_aspect == Camera3D.KEEP_HEIGHT and camera.rotation.is_zero_approx(), "Lens")
	var sun := stage.get_node("Sun") as DirectionalLight3D
	_check(sun.shadow_enabled and sun.light_color.r > sun.light_color.b and
		-sun.basis.z.z > 0.8, "Amber backlight")
	for batch in ["timber", "rock", "sky", "water", "enamel", "basket", "lacquer"]:
		var mesh := stage.get_node("Scenery/" + batch) as MeshInstance3D
		var mat := mesh.material_override as ShaderMaterial
		_check(mesh.mesh.get_surface_count() > 0 and mat != null and
			mat.get_shader_parameter("grain") is Texture2D, "Geometry and map for " + batch)
	stage.show_basket = false
	_check(not stage.get_node("Scenery/basket").visible, "Hide mode goal")
	stage.show_basket = true
	_check(stage.get_node("Scenery/basket").visible, "Show mode goal")

	# Left and right lips and the standing line in the 640 by 360 W1 frame.
	var spans := {
		"Floor": Vector3(111, 506, 287),
		"LeftShelf": Vector3(10, 87, 151),
		"Balcony": Vector3(259, 383, 187),
		"RightLower": Vector3(463, 532, 215),
		"RightUpper": Vector3(466, 536, 112),
	}
	for label: String in spans:
		var span: Vector3 = spans[label]
		var body := stage.get_node(label) as StaticBody3D
		var mask := 1 if label == "Floor" else 2
		_check(body.collision_layer == mask, label + " layer")
		for pixel in [span.x, span.y]:
			var p := Vector3((pixel - 320) / 38, (287 - span.z) / 38, 0)
			var measured := camera.unproject_position(p) / root.get_visible_rect().size
			_check((measured * Vector2(640, 360)).distance_to(Vector2(pixel, span.z)) < 0.05,
				label + " projection")
			var inset := Vector3.RIGHT * (0.005 if pixel == span.x else -0.005)
			_surface(Vector2(p.x + inset.x, p.y), body, mask)
			var outside := p - inset
			_check(_ray(outside + Vector3.UP * 0.2, outside + Vector3.DOWN * 0.2, mask).is_empty(),
				label + " extent")
		for u in range(int(span.x) + 1, int(span.y), 5):
			_surface(Vector2((u - 320) / 38.0, (287 - span.z) / 38), body, mask)
	var spawns: Array[Vector3] = []
	for i in range(1, 5):
		var pos: Vector3 = stage.get_node("SpawnP%d" % i).position
		_surface(Vector2(pos.x, pos.y), stage.get_node("Floor"), 1)
		_check(pos.z == 0 and pos.y == 0, "Spawn on dock")
		for other in spawns:
			_check(pos.distance_to(other) >= 1, "Spawn separation")
		spawns.append(pos)


func _fall(rate: int) -> void:
	var entered: Array[Node3D] = []
	var record := func(body: Node3D) -> void: entered.append(body)
	stage.water_entered.connect(record)
	var bodies: Array[RigidBody3D] = []
	for x in [-6.0, 0.0, 5.25]:
		var body := RigidBody3D.new()
		body.collision_layer = 4
		body.collision_mask = 3
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = 0.1
		body.add_child(shape)
		body.position = Vector3(x, 0.5, 0)
		root.add_child(body)
		bodies.append(body)
	for tick in range(roundi(rate * 0.6)):
		await physics_frame
	_check(entered.size() == 2 and entered.has(bodies[0]) and entered.has(bodies[2]),
		"Water entries at both ends, %d Hz" % rate)
	_check(absf(bodies[1].position.y - 0.1) < 0.022 and absf(bodies[1].linear_velocity.y) < 0.01,
		"Dock landing, %d Hz" % rate)
	stage.water_entered.disconnect(record)
	for body in bodies:
		body.queue_free()
	await physics_frame


func _run() -> void:
	stage = STAGE.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Backend")
	_survey()
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		await _traverse(stage.get_node("LeftShelf"), -7.1, 136.0 / 38, rate)
		await _traverse(stage.get_node("Balcony"), 0, 100.0 / 38, rate)
		await _traverse(stage.get_node("RightLower"), 4.7, 72.0 / 38, rate)
		await _traverse(stage.get_node("RightUpper"), 4.7, 175.0 / 38, rate)
		await _fall(rate)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_WHALE] PASS")
	quit(1 if failed else 0)
