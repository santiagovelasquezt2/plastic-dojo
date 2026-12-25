extends SceneTree

const STAGE := preload("res://scenes/stages/village.tscn")
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[STAGE_VILLAGE] FAIL ", message)
		failed = true


func _ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _surface(p: Vector3) -> void:
	var hit := _ray(p + Vector3.UP * 0.3, p + Vector3.DOWN * 0.3)
	_check(hit.get("collider") == stage.get_node("Floor") and
		hit.position.distance_to(p) < 0.002, "Floor at %s" % p)


func _scenery() -> void:
	var source := FileAccess.open("res://assets/stages/village/village.glb", FileAccess.READ)
	_check(source != null and source.get_length() <= 6_000_000, "Village GLB size")
	if source != null:
		_check(source.get_length() <= 5_800_000, "Village v12 decimal byte budget")
	var lens := stage.get_node("Camera3D/Lens").material_override as ShaderMaterial
	var diffusion := stage.get_node("Atmosphere/Diffusion").material as ShaderMaterial
	_check(lens != null and lens.shader != null and lens.render_priority < 0, "Depth pass")
	_check(diffusion != null and diffusion.shader != null and
		stage.get_node("Atmosphere").layer < 0, "Light diffusion below HUD")
	if lens != null:
		# Matches transform the stage and the camera together.
		var original := stage.transform
		stage.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.0), Vector3(3, 0, 1))
		stage.force_update_transform()
		var to_stage: Transform3D = lens.get_shader_parameter("world_to_stage")
		_check((to_stage * stage.global_transform).is_equal_approx(Transform3D.IDENTITY),
			"Focus follows scaled match")
		stage.transform = original
		stage.force_update_transform()


func _raised_hand() -> void:
	# Check the actual imported casting. The palm stands forward of the
	# shoulder and the fingertips project above the collar in the V1 view.
	var casting := stage.get_node("Scenery/bronze") as MeshInstance3D
	var camera := stage.get_node("Camera3D") as Camera3D
	var fingers := Rect2()
	var found := false
	for index in casting.mesh.get_surface_count():
		var vertices: PackedVector3Array = casting.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			var p := casting.to_global(v)
			if p.z < -1.05 or p.y < 3.6:
				continue
			var pixel := camera.unproject_position(p) / root.get_visible_rect().size * Vector2(640, 360)
			fingers = fingers.expand(pixel) if found else Rect2(pixel, Vector2.ZERO)
			found = true
	_check(found and fingers.size.x > 10 and fingers.position.y < 136 and
		absf(fingers.get_center().x - 241) < 4, "Raised fingers above the left shoulder")


func _pagoda_footings() -> void:
	# V2 looks over the nearer bank. In this view the hill moves farther
	# down the frame than the towers, which can expose sky below them.
	var camera := stage.get_node("Camera3D") as Camera3D
	var travel := Vector3(-0.46, 4.86, 14.5) - camera.global_position
	var panel := Vector2(640, 360) / root.get_visible_rect().size
	for center in [394.0, 446.0]:
		var crest := INF
		var timber := -INF
		var foot := Rect2()
		var found := false
		for batch in ["stone", "bark", "grass"]:
			var mesh := stage.get_node("Scenery/" + batch) as MeshInstance3D
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for v in vertices:
				var p := mesh.to_global(v)
				if p.z > -12.0:
					continue
				var pixel := camera.unproject_position(p - travel) * panel
				if absf(pixel.x - center) > 6.0:
					continue
				if batch == "grass" and p.z > -16.0:
					crest = minf(crest, pixel.y)
				elif batch == "bark" and p.z < -17.0:
					timber = maxf(timber, pixel.y)
				elif batch == "stone" and p.z < -17.0:
					foot = foot.expand(pixel) if found else Rect2(pixel, Vector2.ZERO)
					found = true
		_check(found and foot.position.y <= timber and foot.end.y > crest,
			"Pagoda meets ridge in V2 at x=%s" % center)


func _survey() -> void:
	var camera := stage.get_node("Camera3D") as Camera3D
	_check(camera == root.get_camera_3d() and camera.fov == 35.0 and
		camera.keep_aspect == Camera3D.KEEP_HEIGHT and camera.rotation.is_zero_approx(), "Lens")
	# Convert from the V1 active image to viewport space without recording bars.
	for pixel in [Vector2(49, 255), Vector2(154, 292), Vector2(358, 288),
			# Rock mound: the right fighter stands about 1 H above the left (bYCJoRnUvY8, 95-98 s).
			Vector2(490, 282.88), Vector2(528, 259.2), Vector2(552, 246)]:
		var pos := Vector3((pixel.x - 320) / 40, (292 - pixel.y) / 40, 0)
		_surface(pos)
		var projected := camera.unproject_position(pos) / root.get_visible_rect().size
		var measured := projected * Vector2(576, 324) + Vector2(32, 22)
		_check(measured.distance_to(pixel) < 0.1, "Projection at %s" % pixel)
	for edge in [-7.2, 7.2]:
		var hit := _ray(Vector3.UP * 2, Vector3(edge * 1.1, 2, 0))
		_check(hit.get("collider") == stage.get_node("Walls") and
			absf(hit.position.x - edge) < 0.002, "Edge %s" % edge)
	for i in range(-28, 29):
		var p := Vector3(i * 0.25, 0, 0)
		var hit := _ray(p + Vector3.UP * 6, p + Vector3.DOWN, 3)
		_check(hit.get("collider") == stage.get_node("Floor") and
			hit.normal.y > (0.8 if p.x >= 4.25 and p.x < 5.8 else 0.9),
			"Unbroken grass lane at %s" % p.x)
		_check(_ray(p + Vector3.DOWN, p + Vector3.UP * 2).is_empty(), "Floor back face")


func _drop(rate: int) -> void:
	Engine.physics_ticks_per_second = rate
	var bodies: Array[RigidBody3D] = []
	for i in range(1, 5):
		var marker := stage.get_node("SpawnP%d" % i) as Marker3D
		_surface(marker.position)
		_check(marker.position.z == 0.0, "Spawn plane")
		for other in bodies:
			_check(absf(other.position.x - marker.position.x) > 1.0, "Spawn separation")
		var body := RigidBody3D.new()
		body.contact_monitor = true
		body.max_contacts_reported = 4
		body.collision_layer = 4
		body.collision_mask = 3
		body.axis_lock_linear_x = true
		body.axis_lock_linear_z = true
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = 0.1
		body.add_child(shape)
		body.position = marker.position + Vector3.UP
		root.add_child(body)
		bodies.append(body)
	for tick in range(rate):
		await physics_frame
	for i in bodies.size():
		var marker := stage.get_node("SpawnP%d" % (i + 1)) as Marker3D
		# Jolt may retain 2 cm of contact penetration after impact. Measure square
		# to the ground, because the right spawn stands on the mound's slope.
		var ground := _ray(bodies[i].position, bodies[i].position + Vector3.DOWN, 3)
		var height: float = (bodies[i].position - ground.get("position", Vector3.INF)).dot(ground.get("normal", Vector3.UP))
		_check(bodies[i].get_colliding_bodies().has(stage.get_node("Floor")) and
			bodies[i].linear_velocity.length() < 0.01 and height >= 0.079 and height < 0.102,
			"Landing at %s, %d Hz" % [marker.name, rate])
		bodies[i].queue_free()
	await physics_frame


func _run() -> void:
	stage = STAGE.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Backend")
	var sun := stage.get_node("Sun") as DirectionalLight3D
	_check(sun.shadow_enabled and sun.light_color.r > sun.light_color.b, "Daylight key")
	_scenery()
	for batch in ["stone", "grass", "bronze", "bark", "sky"]:
		var mesh := stage.get_node("Scenery/" + batch) as MeshInstance3D
		var material := mesh.material_override as ShaderMaterial
		_check(mesh.mesh.get_surface_count() > 0 and material != null and
			material.get_shader_parameter("grain") is Texture2D, "Geometry and map for " + batch)
	_survey()
	_raised_hand()
	_pagoda_footings()
	await _drop(60)
	await _drop(120)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_VILLAGE] PASS")
	quit(1 if failed else 0)
