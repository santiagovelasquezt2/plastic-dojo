extends SceneTree

const FOREST := preload("res://scenes/stages/staring_forest.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("[STAGE_FOREST] FAIL ", reason)


func _point(u: float, v: float) -> Vector3:
	return Vector3(u - 320.0, 330.0 - v, 0) * (1.7 / 45.0)


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _support(u: float, v: float, body: String = "Floor") -> void:
	var p := _point(u, v)
	var hit := _ray(p + Vector3.UP * 0.12, p + Vector3.DOWN * 0.12, 3)
	_check(hit.get("collider") == stage.get_node(body) and hit.position.distance_to(p) < 0.002
		and hit.normal.y > 0.95, "%s support at (%s, %s)" % [body, u, v])


func _composition() -> void:
	var camera: Camera3D = stage.get_node("Camera3D")
	var scale := Vector2(640, 360) / root.get_visible_rect().size
	_check(root.get_camera_3d() == camera and is_equal_approx(camera.fov, 35.0), "Opening camera")
	var key: DirectionalLight3D = stage.get_node("CanopyLight")
	_check(key.shadow_enabled and key.light_color.g > key.light_color.b, "Canopy lighting")
	var marks := [Vector2(236, 321), Vector2(454, 325), Vector2(294, 329.5), Vector2(373, 330)]
	for i in 4:
		var marker: Marker3D = stage.get_node("SpawnP%d" % (i + 1))
		var uv := camera.unproject_position(marker.global_position) * scale
		_check(is_zero_approx(marker.position.z) and uv.distance_to(marks[i]) < 0.1, marker.name)
		_support(uv.x, uv.y)
	for name in ["inclined", "upright", "moss", "haze", "grain", "foliage"]:
		var piece: MeshInstance3D = stage.get_node("Scenery/" + name)
		var mat := piece.material_override as ShaderMaterial
		var tex := mat.get_shader_parameter("paint") as Texture2D
		_check(tex != null and mini(tex.get_width(), tex.get_height()) > 0
			and maxi(tex.get_width(), tex.get_height()) <= 512, "Texture for " + name)
	# The GLB has vertices at both top corners on the plane of the collider.
	var timber: MeshInstance3D = stage.get_node("Scenery/grain")
	var points: PackedVector3Array = timber.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for u in [234, 372]:
		var expected := _point(u, 201)
		var closest := INF
		for vertex in points:
			closest = minf(closest, timber.to_global(vertex).distance_to(expected))
		var projected := camera.unproject_position(expected) * scale
		_check(closest < 0.003 and projected.distance_to(Vector2(u, 201)) < 0.1,
			"Visible beam edge at %d, mesh error %f" % [u, closest])


func _v11_finishes() -> void:
	var model := FileAccess.open("res://assets/stages/staring_forest/staring_forest.glb", FileAccess.READ)
	_check(model != null and model.get_length() > 0 and model.get_length() <= 6_000_000,
		"Forest GLB size budget")
	# Lacy alpha-masked 512x512 leaf atlas must have genuine sky/mist perforations.
	var foliage: MeshInstance3D = stage.get_node("Scenery/foliage")
	var fmat := foliage.material_override as ShaderMaterial
	var ftex := fmat.get_shader_parameter("paint") as Texture2D
	_check(ftex != null and ftex.get_width() == 512 and ftex.get_height() == 512,
		"Lacy 512x512 foliage atlas")
	if ftex != null:
		var img := ftex.get_image()
		var transparent := 0
		var total := 0
		for py in range(0, img.get_height(), 4):
			for px in range(0, img.get_width(), 4):
				total += 1
				if img.get_pixel(px, py).a < 0.42:
					transparent += 1
		var open_ratio := float(transparent) / float(maxi(1, total))
		_check(open_ratio >= 0.25 and open_ratio <= 0.78,
			"Foliage lacy perforation ratio %0.2f" % open_ratio)
	# Verify Focus depth-mist shader and Lens diffusion shader are wired.
	var focus: MeshInstance3D = stage.get_node_or_null("Focus")
	var diff: ColorRect = stage.get_node_or_null("Lens/Diffusion")
	_check(focus != null and focus.mesh != null and diff != null and diff.material is ShaderMaterial,
		"Forest Focus and Lens shaders")
	for name in ["inclined", "upright", "moss", "haze", "grain", "foliage"]:
		var piece: MeshInstance3D = stage.get_node("Scenery/" + name)
		var arrays := piece.mesh.surface_get_arrays(0)
		_check(arrays[Mesh.ARRAY_VERTEX].size() > 0 and arrays[Mesh.ARRAY_COLOR].size() > 0,
			"Mesh vertices and colors for " + name)


func _layout() -> void:
	for uv in [Vector2(1, 209), Vector2(91.8, 209), Vector2(92.2, 273), Vector2(139.8, 273),
			Vector2(140.2, 297.04), Vector2(190, 309), Vector2(242, 322.5), Vector2(284, 329),
			Vector2(345, 330), Vector2(431.5, 327.5), Vector2(469, 321), Vector2(499.5, 314.5),
			Vector2(515.2, 241), Vector2(639, 241)]:
		_support(uv.x, uv.y)
	for uv in [Vector2(92, 235), Vector2(140, 285), Vector2(515, 274),
			Vector2(0, 120), Vector2(640, 120)]:
		var face := _point(uv.x, uv.y)
		var step := Vector3.LEFT if uv.x > 320 else Vector3.RIGHT
		var hit := _ray(face + step * 0.2, face - step * 0.2, 1)
		_check(not hit.is_empty() and hit.position.distance_to(face) < 0.002
			and hit.normal.dot(step) > 0.99, "Riser or boundary at %s" % uv)
	_support(234.25, 201, "Beam")
	_support(303, 201, "Beam")
	_support(371.75, 201, "Beam")
	for u in [233.75, 372.25, 160, 440]:
		_check(_ray(_point(u, 0), _point(u, 270), 3).is_empty(), "Open above basin at %s" % u)
	_check(_ray(_point(303, 0), _point(303, 195), 3).is_empty(), "Overhead member is scenery")
	_check(stage.get_node("Beam").is_in_group("one_way_platform"), "Beam group")


func _traverse(rate: int) -> void:
	var beam: StaticBody3D = stage.get_node("Beam")
	var body := CharacterBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 3
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.09
	collision.shape = sphere
	body.add_child(collision)
	var surface := _point(324, 201)
	body.position = surface + Vector3.DOWN * 0.35
	root.add_child(body)
	await physics_frame
	var step := Vector3.UP * 3.0 / rate
	for tick in range(rate / 4):
		body.move_and_collide(step)
		await physics_frame
	_check(body.position.y > surface.y + 0.39, "Ascending through beam")
	for tick in range(rate / 4):
		var hit := body.move_and_collide(-step)
		if hit:
			_check(hit.get_collider() == beam, "Landing on beam")
			break
		await physics_frame
	_check(absf(body.position.y - surface.y - sphere.radius) < 0.01, "Beam resting height")
	stage.set_drop_through(body, beam, true)
	await physics_frame
	body.move_and_collide(Vector3.DOWN * 0.45)
	_check(body.position.y < surface.y - 0.3, "Drop through")
	stage.set_drop_through(body, beam, false)
	_check(not body.get_collision_exceptions().has(beam), "Restore beam")
	await physics_frame
	var landed := body.move_and_collide(Vector3.DOWN * 6.0)
	_check(landed != null and landed.get_collider() == stage.get_node("Floor")
		and absf(body.position.y - sphere.radius) < 0.01, "Floor below beam")
	body.queue_free()
	await physics_frame


func _run() -> void:
	stage = FOREST.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	_composition()
	_v11_finishes()
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await process_frame
		await physics_frame
		_check(absf(stage.get_physics_process_delta_time() - 1.0 / rate) < 0.00001,
			"Physics rate %s" % rate)
		_layout()
		await _traverse(rate)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_FOREST] PASS")
	quit(1 if failed else 0)
