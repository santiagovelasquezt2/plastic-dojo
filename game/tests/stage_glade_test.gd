extends SceneTree

const STAGE := preload("res://scenes/stages/glade.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		printerr("[STAGE_GLADE] FAIL ", reason)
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


func _run() -> void:
	stage = STAGE.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Backend")
	var camera: Camera3D = stage.get_node("Camera3D")
	_check(camera == root.get_camera_3d() and camera.fov == 35.0 and
		camera.keep_aspect == Camera3D.KEEP_HEIGHT and camera.rotation.is_zero_approx() and
		camera.position.is_equal_approx(Vector3(-0.96, 0.73, 5.24)), "Spawn lens")
	var floor_line := camera.unproject_position(Vector3.ZERO).y / root.get_visible_rect().size.y
	_check(absf(floor_line - 260.0/360.0) < 0.004, "Floor line")
	var env: Environment = stage.get_node("WorldEnvironment").environment
	var sun: DirectionalLight3D = stage.get_node("Sun")
	_check(env.fog_enabled and env.tonemap_mode == Environment.TONE_MAPPER_LINEAR and
		sun.shadow_enabled and sun.light_color.r > sun.light_color.b and
		(-sun.basis.z).distance_to(Vector3(-0.171, -0.174, 0.97)) < 0.002, "Lighting")
	var scenery := stage.get_node("Scenery")
	_check(scenery.get_child_count() == 10, "Scenery batches")
	for piece: MeshInstance3D in scenery.get_children():
		var mat := piece.material_override as ShaderMaterial
		_check(mat != null and (piece.name == &"solid" or
			mat.get_shader_parameter("grain") is Texture2D), "Map " + piece.name)
	var floor_body := stage.get_node("Floor") as StaticBody3D
	var lower := stage.get_node("LowerDeck") as StaticBody3D
	var upper := stage.get_node("UpperDeck") as StaticBody3D
	for point in [Vector2(-3.995, 0.35), Vector2(-2.5, 0.1), Vector2.ZERO,
				Vector2(1.5, 0.17), Vector2(3.665, 0.22)]:
		_surface(point, floor_body, 1)
	for stop in [-4.0, 3.67]:
		var hit := _ray(Vector3.UP, Vector3(stop * 1.1, 1, 0), 1)
		_check(hit.get("collider") == stage.get_node("Walls") and
			absf(hit.position.x - stop) < 0.001, "Wall at %s" % stop)
	for point in [Vector2(-2.445, 1.65), Vector2(-1.465, 1.52), Vector2(-0.485, 1.48)]:
		_surface(point, lower, 2)
	for point in [Vector2(0.455, 2.28), Vector2(1.46, 2.4), Vector2(2.465, 2.52)]:
		_surface(point, upper, 2)
	_check(_ray(Vector3.UP * 3.0, Vector3.ZERO, 2).is_empty(), "Gap between boards")
	var spawn_x := [1.0, -3.1, -1.6, 2.1]
	for i in 4:
		var spawn := stage.get_node("SpawnP%d" % (i+1)) as Marker3D
		_check(is_equal_approx(spawn.position.x, spawn_x[i]) and spawn.position.z == 0.0,
			"Spawn " + spawn.name)
		_surface(Vector2(spawn.position.x, spawn.position.y), upper if i == 3 else floor_body, 3)
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		await _traverse(lower, -1.465, 1.52, rate)
		await _traverse(upper, 1.46, 2.4, rate)
	stage.queue_free()
	await process_frame
	stage = STAGE.instantiate()
	stage.four_player_opening = true
	root.add_child(stage)
	await physics_frame
	await physics_frame
	for i in 4:
		var marker := stage.get_node("SpawnP%d" % (i+1)) as Marker3D
		var x: float = [3.55, -3.62, -1.6, 2.1][i]
		_check(is_equal_approx(marker.position.x, x), "Four-player marker " + marker.name)
		_surface(Vector2(x, marker.position.y), stage.get_node("UpperDeck" if i == 3 else "Floor"), 3)
	if not failed:
		print("[STAGE_GLADE] PASS")
	quit(1 if failed else 0)
