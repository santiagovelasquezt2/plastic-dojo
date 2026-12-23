extends SceneTree

const WINDMILL := preload("res://scenes/stages/windmill.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("[STAGE_WINDMILL] FAIL ", reason)


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(a, b, mask)
	ray.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(ray)


func _position(u: float, v: float) -> Vector3:
	return Vector3((u - 320.0) / 39.0, (280.0 - v) / 39.0, 0.0)


func _support(u: float, v: float, path: String) -> void:
	var pos := _position(u, v)
	var hit := _ray(pos + Vector3.UP * 0.1, pos - Vector3.UP * 0.1, 3)
	_check(hit.get("collider") == stage.get_node(path) and hit.position.distance_to(pos) < 0.002,
		"Expected %s under (%s, %s)" % [path, u, v])


func _opening() -> void:
	var camera: Camera3D = stage.get_node("Camera3D")
	_check(root.get_camera_3d() == camera and is_equal_approx(camera.fov, 35.0), "Camera")
	var pixel := Vector2(640, 360) / root.get_visible_rect().size
	var rotor: MeshInstance3D = stage.get_node("Scenery/sailwood")
	var cloth: MeshInstance3D = stage.get_node("Scenery/canvas")
	_check(rotor.position.is_equal_approx(cloth.position), "Common rotor pivot")
	var hub := camera.unproject_position(rotor.global_position) * pixel
	_check(hub.distance_to(Vector2(296, 65)) < 0.1, "Hub at %s" % hub)
	var radius := 0.0
	for vertex: Vector3 in cloth.mesh.get_faces():
		var edge := camera.unproject_position(cloth.to_global(vertex)) * pixel
		radius = maxf(radius, hub.distance_to(edge))
	_check(absf(radius - 194.0) < 2.0, "Sail radius %s" % radius)
	var sun: DirectionalLight3D = stage.get_node("Sun")
	var env: Environment = stage.get_node("WorldEnvironment").environment
	_check(sun.shadow_enabled and sun.light_color.r > sun.light_color.b and env.fog_enabled,
		"Warm key and haze")
	for piece: MeshInstance3D in stage.get_node("Scenery").get_children():
		var mat := piece.material_override as ShaderMaterial
		_check(mat != null and (piece.name == &"solid" or mat.get_shader_parameter("grain") is Texture2D),
			"Material for " + piece.name)
	var xy := [Vector2(104, 277), Vector2(538, 251.87), Vector2(520, 145), Vector2(296, 144.27)]
	for i in 4:
		var mark: Marker3D = stage.get_node("SpawnP%d" % (i + 1))
		var uv := camera.unproject_position(mark.global_position) * pixel
		_check(is_zero_approx(mark.position.z) and uv.distance_to(xy[i]) < 0.1, mark.name)
		_support(uv.x, uv.y, ["Floor", "ShedRoof", "RightDeck", "MillDeck"][i])


func _layout() -> void:
	for uv in [Vector2(43.4, 279.98), Vector2(236, 282), Vector2(355, 287),
			Vector2(501, 288), Vector2(609.6, 287)]:
		_support(uv.x, uv.y, "Floor")
	for u in [43, 610]:
		var end := _position(u, 200)
		var hit := _ray(Vector3.UP * 2.0, end * 1.1, 1)
		_check(hit.get("collider") == stage.get_node("Walls") and absf(hit.position.x - end.x) < 0.002,
			"Boundary at %d" % u)
	_support(227.25, 143, "MillDeck")
	_support(335.75, 145, "MillDeck")
	_support(468.25, 145, "RightDeck")
	_support(556.75, 145, "RightDeck")
	_support(419.25, 247.95, "ShedRoof")
	_support(471, 238, "ShedRoof")
	_support(543.75, 253.91, "ShedRoof")
	for u in [226, 337, 403, 467, 558]:
		_check(_ray(_position(u, 90), _position(u, 180), 2).is_empty(), "Free space at %d" % u)


func _traverse(deck: StaticBody3D, pos: Vector3, rate: int) -> void:
	var body := CharacterBody3D.new()
	body.collision_mask = 3
	body.collision_layer = 4
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.075
	collision.shape = sphere
	body.add_child(collision)
	body.position = pos - Vector3.UP * 0.3
	root.add_child(body)
	await physics_frame
	var step := Vector3.UP * (3.0 / rate)
	for tick in range(rate / 4):
		body.move_and_collide(step)
		await physics_frame
	_check(body.position.y > pos.y + 0.42, "Rise through " + deck.name)
	for tick in range(rate / 4):
		var hit := body.move_and_collide(-step)
		if hit:
			_check(hit.get_collider() == deck, "Landing on " + deck.name)
			break
		await physics_frame
	_check(absf(body.position.y - pos.y - sphere.radius) < 0.012, "Resting height on " + deck.name)
	stage.set_drop_through(body, deck, true)
	await physics_frame
	body.move_and_collide(Vector3.DOWN * 0.4)
	_check(body.position.y < pos.y - 0.28, "Drop through " + deck.name)
	stage.set_drop_through(body, deck, false)
	_check(not body.get_collision_exceptions().has(deck), "Re-enable " + deck.name)
	body.queue_free()
	await physics_frame


func _run() -> void:
	stage = WINDMILL.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	_opening()
	_layout()
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		# Tick duration is latched at the beginning of each rendered frame.
		await process_frame
		await physics_frame
		var rotor: Node3D = stage.get_node("Scenery/sailwood")
		var initial := rotor.rotation.z
		for tick in rate:
			await physics_frame
		var delta := angle_difference(initial, rotor.rotation.z)
		_check(absf(rad_to_deg(delta) - 50.0) < 0.02, "Rotation at %d Hz was %f degrees" % [rate, rad_to_deg(delta)])
		_check(rotor.transform.is_equal_approx(stage.get_node("Scenery/canvas").transform),
			"Sails track frame")
		await _traverse(stage.get_node("MillDeck"), _position(281.5, 144), rate)
		await _traverse(stage.get_node("RightDeck"), _position(512, 145), rate)
		await _traverse(stage.get_node("ShedRoof"), _position(538, 251.87), rate)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_WINDMILL] PASS")
	quit(1 if failed else 0)
