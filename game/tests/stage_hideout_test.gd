extends SceneTree

const PROBE_RADIUS := 0.085
const HIDEOUT := preload("res://scenes/stages/ninja_hideout.tscn")
# Screen coordinates measured on N1, independent of the scene's profiles.
const LEDGES := {
	"LeftCliff": [Vector2(116, 249), Vector2(211, 249)],
	"LowerLeft": [Vector2(210, 179), Vector2(281, 183)],
	"UpperLeft": [Vector2(208, 74), Vector2(292, 80)],
	"LowerRight": [Vector2(379, 224), Vector2(519, 224)],
	"UpperRight": [Vector2(351, 134), Vector2(499, 134)],
}

var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("[STAGE_HIDEOUT] FAIL ", reason)


func _position(pixel: Vector2) -> Vector3:
	return Vector3(pixel.x - 320, 314 - pixel.y, 0) / 34


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _support(pixel: Vector2, path: String) -> void:
	var expected := _position(pixel)
	var mask := 1 if path == "Floor" else 2
	var hit := _ray(expected + Vector3.UP * 0.1, expected + Vector3.DOWN * 0.1, mask)
	_check(hit.get("collider") == stage.get_node(path) and hit.position.distance_to(expected) < 0.002,
		"Expected %s at %s" % [path, pixel])


func _layout() -> void:
	# The planks let a fighter through (5bfIZyc1oE0 122.6-124.2 s).
	for pixel in [Vector2(282.5, 315.968), Vector2(320.5, 313.5), Vector2(358.5, 311.032)]:
		_support(pixel, "Bridge")
	for pixel in [Vector2(204.5, 318), Vector2(262, 318), Vector2(280, 317),
			Vector2(360.5, 310.5), Vector2(401.5, 310),
			# Fighters stand along the railing in 5bfIZyc1oE0 f_00098 and f_00103.
			Vector2(403, 310), Vector2(436, 310), Vector2(469, 310)]:
		_support(pixel, "Floor")
	# The drawn rock stops a fighter at both ends of the crossing.
	for end in [[250, 204], [440, 470]]:
		var hit := _ray(_position(Vector2(end[0], 290)), _position(Vector2(end[1] * 2 - end[0], 290)), 1)
		_check(hit.get("collider") == stage.get_node("Floor")
			and absf(hit.position.x - _position(Vector2(end[1], 0)).x) < 0.002, "Rock face at %d" % end[1])
	for path in LEDGES:
		var a: Vector2 = LEDGES[path][0]
		var b: Vector2 = LEDGES[path][1]
		for t in [0.005, 0.5, 0.995]:
			_support(a.lerp(b, t), path)
		for point in [a + Vector2.LEFT, b + Vector2.RIGHT]:
			var pos := _position(point)
			_check(_ray(pos + Vector3.UP * 0.1, pos + Vector3.DOWN * 0.1, 2).is_empty(),
				"Unexpected extension of " + path)
	for x in [115, 316, 520]:
		var y := 290 if x == 316 else 425
		_check(_ray(_position(Vector2(x, -95)), _position(Vector2(x, y)), 3).is_empty(),
			"Blocked fall at %d" % x)
	_check(_ray(_position(Vector2(321, 325)), _position(Vector2(321, 480)), 3).is_empty(),
		"Blocked void below crossing")


func _opening() -> void:
	var camera: Camera3D = stage.get_node("Camera3D")
	var scale := Vector2(640, 360) / root.get_visible_rect().size
	_check(camera == root.get_camera_3d() and is_equal_approx(camera.fov, 35.0), "Opening camera")
	var moon: DirectionalLight3D = stage.get_node("Moonlight")
	_check(moon.shadow_enabled and moon.light_color.r > moon.light_color.b, "Lunar key")
	for path in ["stone", "wood", "plain", "sky"]:
		var mesh: MeshInstance3D = stage.get_node("Scenery/" + path)
		var material := mesh.material_override as ShaderMaterial
		_check(material != null and (path == "plain" or material.get_shader_parameter("grain") is Texture2D),
			"Material for " + path)
	var spawn := [Vector2(199, 249), Vector2(254, 181.479), Vector2(450, 224), Vector2(390, 134)]
	for i in 4:
		var marker: Marker3D = stage.get_node("SpawnP%d" % (i + 1))
		var pixel := camera.unproject_position(marker.global_position) * scale
		_check(is_zero_approx(marker.position.z) and pixel.distance_to(spawn[i]) < 0.1,
			"%s projected at %s" % [marker.name, pixel])
		_support(pixel, ["LeftCliff", "LowerLeft", "LowerRight", "UpperRight"][i])


func _probe() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 3
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = PROBE_RADIUS
	shape.shape = ball
	body.add_child(shape)
	return body


func _cross_bridge(rate: int, direction: int) -> void:
	var body := _probe()
	body.position = Vector3(-1.94 * direction, 0.21, 0)
	root.add_child(body)
	await physics_frame
	for tick in rate:
		body.velocity = Vector3(direction * 4.0, -0.5, 0)
		body.move_and_slide()
		await physics_frame
	_check(body.position.x * direction > 1.88 and body.is_on_floor(),
		"Bridge snag at %s toward %d at %d Hz" % [body.position, direction, rate])
	body.queue_free()
	await physics_frame


func _traverse(path: String, rate: int) -> void:
	var deck: StaticBody3D = stage.get_node(path)
	var a: Vector2 = LEDGES[path][0]
	var position := _position(a.lerp(LEDGES[path][1], 0.5))
	var body := _probe()
	# The left cliff is a rock, not a board: there is no way up or down through it.
	var rock := path == "LeftCliff"
	body.position = position + (Vector3.UP * 0.48 if rock else Vector3.DOWN * 0.32)
	root.add_child(body)
	await physics_frame
	var step := Vector3.UP * (4.0 / rate)
	for tick in range(0 if rock else rate / 5):
		body.move_and_collide(step)
		await physics_frame
	_check(body.position.y > position.y + 0.45, "Rise through " + path)
	var landed := false
	for tick in range(rate / 5):
		var hit := body.move_and_collide(-step)
		if hit:
			landed = hit.get_collider() == deck
			break
		await physics_frame
	_check(landed and absf(body.position.y - position.y - PROBE_RADIUS) < 0.01, "Land on " + path)
	stage.set_drop_through(body, deck, true)
	await physics_frame
	body.move_and_collide(Vector3.DOWN * 0.48)
	if rock:
		_check(body.position.y > position.y + PROBE_RADIUS - 0.03, "Solid rock " + path)
	else:
		_check(body.position.y < position.y - 0.37, "Drop through " + path)
	stage.set_drop_through(body, deck, false)
	_check(not body.get_collision_exceptions().has(deck), "Restore " + path)
	body.queue_free()
	await physics_frame


func _run() -> void:
	stage = HIDEOUT.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	_opening()
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await process_frame
		await physics_frame
		_layout()
		await _cross_bridge(rate, 1)
		await _cross_bridge(rate, -1)
		for path in LEDGES:
			await _traverse(path, rate)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_HIDEOUT] PASS")
	quit(1 if failed else 0)
