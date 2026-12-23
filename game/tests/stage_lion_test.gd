extends SceneTree

const STAGE := preload("res://scenes/stages/lion_temple.tscn")
const H := 46.25
var stage: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("[STAGE_LION] FAIL ", reason)


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


func _project(p: Vector3) -> Vector2:
	return root.get_camera_3d().unproject_position(p) / root.get_visible_rect().size * Vector2(640, 360)


func _carvings() -> void:
	var source := FileAccess.open("res://assets/stages/lion_temple/lion_temple.glb", FileAccess.READ)
	_check(source != null and source.get_length() <= 6_000_000, "Stage GLB within 6 MB")
	_check(source != null and source.get_length() <= 5_800_000, "Lion Temple export within 5.8 MB")
	# The two inner silhouettes frame the pagoda differently. Check the
	# actual stone at the height of the brows, independent of sky bloom.
	var lions := stage.get_node("Scenery/lions") as MeshInstance3D
	var stone: PackedVector3Array = lions.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var west := -INF
	var east := INF
	var mane := -INF
	var lip := INF
	var chin := INF
	for point in stone:
		var uv := _project(lions.to_global(point))
		if uv.y >= 35 and uv.y <= 55:
			if uv.x < 320:
				west = maxf(west, uv.x)
			else:
				east = minf(east, uv.x)
		# The right-hand silhouette steps back between the upper lip
		# and the chin. The outer locks leave sky over the rear pier.
		if uv.x > 320:
			if uv.y >= 0 and uv.y <= 15:
				mane = maxf(mane, uv.x)
			if uv.y >= 72 and uv.y <= 82:
				lip = minf(lip, uv.x)
			if uv.y >= 96 and uv.y <= 105:
				chin = minf(chin, uv.x)
	_check(absf(west - 303) < 9 and absf(east - 356) < 9, "L1 brow silhouettes")
	_check(absf(mane - 486) < 9, "L1 sky over the east pier")
	_check(absf(lip - 364) < 6 and absf(chin - 382) < 7 and chin - lip > 10,
		"L1 east lip and receding chin")
	for name in ["guards", "guards_east"]:
		var figure := stage.get_node("Scenery/" + name) as MeshInstance3D
		var vertices: PackedVector3Array = figure.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var crest := Vector2(0, INF)
		var toes := false
		var shoulder_min := INF
		var shoulder_max := -INF
		for point in vertices:
			var world := figure.to_global(point)
			var uv := _project(world)
			if uv.y < crest.y:
				crest = uv
			if uv.y >= 99 and uv.y < 114:
				shoulder_min = minf(shoulder_min, uv.x)
				shoulder_max = maxf(shoulder_max, uv.x)
			# The forward part of the boot must project beyond the wall
			# beneath the skirt and behind the fighting lane.
			if uv.y > 282 and uv.y < 295 and world.z > -2.7 and world.z < -1.0:
				toes = true
		var center := 85.0 if name == "guards" else 560.0
		_check(absf(crest.x - center) < 10 and absf(crest.y - 34) < 7, name + " helmet in L1")
		_check(absf(shoulder_max - shoulder_min - 123) < 10, name + " shoulder span in L1")
		_check(toes, name + " boots in L1")


func _masonry() -> void:
	var wall := stage.get_node("Scenery/stone") as MeshInstance3D
	var vertices: PackedVector3Array = wall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var cap := Vector3(0, 0, -INF)
	var post := Vector3(0, 0, -INF)
	var jamb := -INF
	var gate := INF
	var hill := Camera3D.new()
	hill.fov = 34.1
	stage.add_child(hill)
	hill.look_at_from_position(Vector3(-0.80, 2.98, 11.06), Vector3(-1, 2.415, 0))
	for point in vertices:
		var world := wall.to_global(point)
		# Compare the nearest corner of the east cap to the stone
		# supporting it. Both courses turn around the same upright.
		var uv := _project(world)
		if uv.x > 354 and uv.x < 413 and world.z < -1.8:
			if uv.y > 118 and uv.y < 132 and world.z > cap.z:
				cap = world
			if uv.y > 152 and uv.y < 165 and world.z > post.z:
				post = world
		# The strip of sky in the hill view depends on parallax between
		# the foreground column and the more distant gate.
		var close := hill.unproject_position(world) / root.get_visible_rect().size * Vector2(640, 360)
		if close.x < 110 and close.y > 0 and close.y < 39:
			if world.z > 2:
				jamb = maxf(jamb, close.x)
			elif world.z < -2:
				gate = minf(gate, close.x)
	hill.queue_free()
	_check(cap.is_finite() and post.is_finite() and absf(cap.x - post.x) < 0.10
		and absf(cap.z - post.z) < 0.12, "East cap rests on the pier")
	_check(absf(jamb - 62) < 5 and absf(gate - 77) < 5 and gate - jamb > 10,
		"L4 daylight between jamb and gateway")


func _survey() -> void:
	var eye := stage.get_node("Camera3D") as Camera3D
	_check(eye == root.get_camera_3d() and eye.fov == 35 and eye.rotation.is_zero_approx(), "Lens")
	_check(_project(Vector3.ZERO).distance_to(Vector2(313,329)) < 0.1, "Lane projection")
	var sun := stage.get_node("Sun") as DirectionalLight3D
	_check(sun.shadow_enabled and sun.light_color.r > sun.light_color.b, "Amber key light")
	for name in ["sky","stone","guards","lions","pagoda","pendulum","deck","floor","flowers","petals"]:
		var piece := stage.get_node("Scenery/" + name) as MeshInstance3D
		var mat := piece.material_override as ShaderMaterial
		_check(piece.mesh.get_surface_count() > 0 and mat.get_shader_parameter("grain") is Texture2D,
			"Mesh and material for " + name)
	for i in range(-280, 281, 5):
		var point := Vector3(i/H, 0, 0)
		var ground := _ray(point + Vector3.UP*6, point + Vector3.DOWN, 1)
		_check(ground.get("collider") == stage.get_node("Floor") and
			ground.position.distance_to(point) < 0.002, "Unbroken floor at %d" % i)
	for side in [-1,1]:
		var wall := _ray(Vector3.UP, Vector3(side*7,1,0), 1)
		_check(wall.get("collider") == stage.get_node("Walls") and
			absf(wall.position.x - side*283/H) < 0.002, "Side wall")
	for i in range(1,5):
		var spawn: Vector3 = stage.get_node("SpawnP%d" % i).position
		var floor_hit := _ray(spawn + Vector3.UP, spawn + Vector3.DOWN, 3)
		_check(spawn.z == 0 and floor_hit.get("collider") == stage.get_node("Floor") and
			spawn.distance_to(floor_hit.position) < 0.002, "Spawn %d" % i)
		for j in range(1,i):
			_check(spawn.distance_to(stage.get_node("SpawnP%d" % j).position) > 1, "Spawn spacing")


func _deck(name: String, left: int, right: int, row: int) -> void:
	var deck := stage.get_node(name) as StaticBody3D
	_check(deck.is_in_group("one_way_platform"), name + " group")
	for x in [left-1, left+1, (left+right)*0.5, right-1, right+1]:
		var pos := Vector3((x-313)/H,(329-row)/H,0)
		var hit := _ray(pos + Vector3.UP*0.25,pos - Vector3.UP*0.25,2)
		if x < left or x > right:
			_check(hit.is_empty(), name + " outer edge")
			continue
		_check(hit.get("collider") == deck and hit.normal.y > 0.999 and
			_project(hit.position).distance_to(Vector2(x,row)) < 0.1, name + " surveyed contact")
		_check(_ray(pos - Vector3.UP*0.25,pos + Vector3.UP*0.25,2).is_empty(), name + " back face")


func _exercise(rate: int) -> void:
	Engine.physics_ticks_per_second = rate
	var probes: Array[CharacterBody3D] = []
	var decks := [stage.get_node("LeftShelf"),stage.get_node("Bridge"),stage.get_node("RightShelf")]
	for i in 3:
		var probe := CharacterBody3D.new()
		probe.collision_layer = 4
		probe.collision_mask = 3
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = 0.09
		probe.add_child(shape)
		probe.position = Vector3((i-1)*163/H, (155 if i == 1 else 84)/H - 0.38, 0)
		root.add_child(probe)
		probes.append(probe)
	await physics_frame
	var step := Vector3.UP * (3.2/rate)
	for tick in range(rate/4):
		for body in probes:
			_check(body.move_and_collide(step) == null, "Ascent through shelf")
		await physics_frame
	for tick in range(rate/4):
		for body in probes:
			body.move_and_collide(-step)
		await physics_frame
	for i in 3:
		var hit := probes[i].move_and_collide(-step)
		_check(hit != null and hit.get_collider() == decks[i], "Landing on " + decks[i].name)
		stage.set_drop_through(probes[i], decks[i], true)
	await physics_frame
	for i in 3:
		_check(probes[i].move_and_collide(Vector3.DOWN*0.55) == null, "Drop through deck")
		stage.set_drop_through(probes[i], decks[i], false)
		probes[i].queue_free()

	var area := stage.get_node("Pendulum") as Area3D
	var weight := area.get_node("Weight") as CollisionShape3D
	var model := stage.get_node("Scenery/pendulum") as MeshInstance3D
	var target := CharacterBody3D.new()
	target.collision_layer = 4
	target.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = SphereShape3D.new()
	collider.shape.radius = 0.1
	target.add_child(collider)
	target.position = Vector3(-12/H, 18/H, 0)
	root.add_child(target)
	var contacted := false
	var low := INF
	var high := -INF
	var bottom := -INF
	for tick in range(3*rate):
		await physics_frame
		contacted = contacted or area.overlaps_body(target)
		var p := weight.global_position
		_check(model.transform.is_equal_approx(area.transform) and
			absf(p.distance_to(area.global_position) - 123/H) < 0.001, "Pendulum alignment")
		var center := _project(p)
		low = minf(low,center.x)
		high = maxf(high,center.x)
		bottom = maxf(bottom,center.y)
	target.queue_free()
	_check(contacted, "Weight reached the fighting plane at %d Hz" % rate)
	_check(absf(high-378) < 1 and absf(low-224) < 1 and absf(bottom-311) < 1,
		"Pendulum sweep at %d Hz" % rate)


func _run() -> void:
	stage = STAGE.instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	_survey()
	_carvings()
	_masonry()
	_deck("LeftShelf", 86, 214, 245)
	_deck("Bridge", 225, 401, 174)
	_deck("RightShelf", 412, 540, 245)
	await _exercise(60)
	await _exercise(120)
	stage.queue_free()
	await process_frame
	if not failed:
		print("[STAGE_LION] PASS")
	quit(1 if failed else 0)
