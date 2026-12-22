extends Node3D
## Visuals live here. Playable bodies live under the same arena's Collision rig.
const LionTemple := preload("res://scripts/match/stage_lion_temple.gd")
const TreeGlade := preload("res://scripts/match/stage_tree_glade.gd")
# Order is saved in player profiles. Slot 0 is a layout guess based on the
# open middle and pagoda in Village (research/03 §3). The courtyard has a
# flat deck and three raised platforms where the console arena has a grassy bowl.
const NAMES := ["Village", "Windmill", "Ninja Hideout", "Whale Restaurant",
		LionTemple.TITLE, TreeGlade.TITLE]
const CLIFF_EDGE := 8.75

# Platform spans are given by the two edges, from left to right. Preserve
# both takeoff lanes at ±5.8 m and the six Sky Circuit hoop heights.
const LAYOUTS := [
	# Long recovery shelf at the cliff, short bridge over the mill.
	[Vector2(-9.5, -3.9), Vector2(-2.9, 2.45), Vector2(3.7, 7.7), Vector2(-7.9, 4.8)],
	# Flip the long approach toward the wall. The bridge favours the right.
	[Vector2(-7.3, -3.6), Vector2(-1.9, 3.3), Vector2(3.75, 9.65), Vector2(-4.6, 8.25)],
	# Two short satellites and the longest upper runway.
	[Vector2(-7.25, -4.05), Vector2(-3.75, 3.75), Vector2(4.05, 7.25), Vector2(-6.85, 6.85)],
]
const SHELVES := ["MidLeftPlatform", "HighCenterBridge", "MidRightPlatform"]
const BEAMS := ["SwingBeamLeft", "SwingBeamRight"]

var _rig: Node3D
var _hazard: Area3D
var _balconies: Array[AnimatableBody3D] = []
var _balcony_origins: Array[float] = []
var _ropes: Array[Node3D] = []
var _next_hit := {}
var _time := 0.0
var _cliff := false
var _paint := {}
var _rotors: Array[Node3D] = []
var _speeds: Array[float] = []
var _rng := RandomNumberGenerator.new()


func configure(index: int) -> void:
	assert(index > 0 and index < NAMES.size())
	var arena := get_parent()
	if index in [4, 5]:
		# ArenaRig needs Arena as its direct parent. It handles match_started
		# (including rematches) and restores the rig on arena removal.
		set_physics_process(false)
		var stage: Node3D = LionTemple.new() if index == 4 else TreeGlade.new()
		stage.name = NAMES[index]
		arena.add_child(stage)
		stage.configure(index)
		return
	_rig = arena.get_node("Collision")
	_cliff = index == 2
	var layout: Array = LAYOUTS[index - 1]
	for i in SHELVES.size():
		var body := _rig.get_node(SHELVES[i]) as StaticBody3D
		var span: Vector2 = layout[i]
		body.position.x = (span.x + span.y) * 0.5
		var collider := body.get_node("CollisionShape3D") as CollisionShape3D
		# The courtyard shares a BoxShape across both sides and later rounds.
		var slab := collider.shape.duplicate() as BoxShape3D
		slab.size.x = span.y - span.x
		collider.shape = slab
	for i in BEAMS.size():
		var anchor := _rig.get_node(BEAMS[i]) as Area3D
		anchor.position.x = layout[3][i]
	_rng.seed = 9120 + index
	for section in ["ArenaModel", "FallbackVisuals"]:
		if arena.has_node(section):
			arena.get_node(section).hide()
	var wash: Color = [Color("ffbc67"), Color("ffd69b"), Color("73ddf3")][index - 1]
	for lamp in arena.get_node("Lighting").get_children():
		if lamp is OmniLight3D:
			lamp.light_color = wash
			lamp.light_energy = 1.45
	var sun := arena.get_node("Lighting/SunLight") as DirectionalLight3D
	sun.light_color = [Color("ffeedb"), Color("ffe5c2"), Color("e5e2ff")][index - 1]
	sun.light_energy = 1.4
	match index:
		1:
			_deck("422835", "a44b30", "ffcf67")
			_windmill()
		2:
			_open_cliff()
			_deck("322339", "924442", "ffe089")
			_hideout()
		3:
			_restaurant()
			_deck("173849", "894233", "f8c55d")
	reset_motion()


func reset_motion() -> void:
	_time = 0.0
	_next_hit.clear()
	if _hazard:
		_hazard.rotation.z = 0
	for rotor in _rotors:
		rotor.rotation.z = 0.0
	for i in _balconies.size():
		var balcony := _balconies[i]
		# Teleport between rounds without giving the new occupants a velocity spike.
		balcony.sync_to_physics = false
		balcony.position.x = _balcony_origins[i]
		balcony.reset_physics_interpolation()
		balcony.sync_to_physics = true


func _physics_process(dt: float) -> void:
	_time += dt
	for i in _rotors.size():
		_rotors[i].rotation.z = _speeds[i] * _time
	if not _balconies.is_empty():
		_hazard.rotation.z = 0.64 * sin(_time * 1.6)
		# Bias the swing outward so the narrower shelves keep supporting the landing lanes.
		var phase := _time * 1.25
		var sway := 1.12 * sin(phase) + 0.2 * (1.0 - cos(phase))
		for i in _balconies.size():
			var origin := _balcony_origins[i]
			_balconies[i].position.x = origin + signf(origin) * sway
		for rope in _ropes:
			rope.rotation.z = atan2(sway, 6.0) * signf(rope.get_parent().position.x)
	if _hazard == null or not _hazard.has_overlapping_bodies():
		return
	# Test one torso per puppet. A rigid motor hitting each joint separately
	# can pin the ragdoll against the bridge or launch it multiple times.
	for f: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
		if not f.is_alive or f._invuln_timer > 0 or _time < _next_hit.get(f.player_id, 0.0):
			continue
		if not _hazard.overlaps_body(f._torso):
			continue
		var direction := signf(_hazard.global_position.y - f.get_focus_position().y)
		if not _balconies.is_empty():
			direction = signf(cos(_time * 1.6))
		_next_hit[f.player_id] = _time + 1.2
		# Leave room for the extra torso speed from the knockdown tumble.
		var launch := Vector3(11 * direction, 7, 0)
		if not _balconies.is_empty():
			launch = Vector3(10 * direction, 5, 0)
		var hp := f.health
		f.receive_hit(6.0, launch, null, true, "stage")
		if f.is_alive and f.health < hp:
			# Carry the limbs along with the trunk to limit joint strain.
			for body in f.get_ragdoll_bodies():
				body.linear_velocity = launch * 0.75


func _sensor(at: Vector3) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 4
	area.position = at
	_rig.add_child(area)
	return area


func _contact(at: Vector3, shape: Shape3D, angle := 0.0) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	node.rotation.z = angle
	_hazard.add_child(node)


func _pivot(at: Vector3, speed: float) -> Node3D:
	var hub := Node3D.new()
	add_child(hub)
	hub.position = at
	_rotors.append(hub)
	_speeds.append(speed)
	return hub


func _piece(parent: Node3D, at: Vector3, mesh: PrimitiveMesh, tint: String) -> MeshInstance3D:
	if not _paint.has(tint):
		var lacquer := StandardMaterial3D.new()
		lacquer.albedo_color = Color(tint)
		lacquer.roughness = 0.42
		lacquer.clearcoat_enabled = true
		lacquer.clearcoat = 0.24
		_paint[tint] = lacquer
	mesh.material = _paint[tint]
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(parent, at, mesh, tint)


func _bead(parent: Node3D, at: Vector3, size: Vector3, tint: String) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 20
	mesh.rings = 10
	var bead := _piece(parent, at, mesh, tint)
	bead.scale = size
	return bead


func _disk(parent: Node3D, at: Vector3, radius: float, depth: float, tint: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = depth
	mesh.radial_segments = 32
	mesh.rings = 1
	var node := _piece(parent, at, mesh, tint)
	node.rotation.x = PI / 2
	return node


func _ring(parent: Node3D, at: Vector3, radius: float, tube: float, tint: String) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = 56
	mesh.ring_segments = 8
	var node := _piece(parent, at, mesh, tint)
	node.rotation.x = PI / 2
	return node


func _backdrop(low: String, high: String) -> void:
	# One printed gradient backing board, tall enough for aerial knockouts.
	var mat := StandardMaterial3D.new()
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(high), Color(low)])
	var ink := GradientTexture2D.new()
	ink.gradient = ramp
	ink.width = 2
	ink.height = 128
	ink.fill_from = Vector2(0, 0.16)
	ink.fill_to = Vector2(0, 0.71)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = ink
	mat.disable_fog = true
	var board := _box(self, Vector3(0, 3, -16), Vector3(80, 40, 0.1), low)
	board.material_override = mat


func _deck(base: String, face: String, edge: String) -> void:
	var center := 0.0 if _cliff else 0.75
	var span := CLIFF_EDGE * 2 if _cliff else 21.5
	_box(self, Vector3(center, -0.66, 0), Vector3(span, 1.08, 4), base)
	_box(self, Vector3(center, -0.06, 0), Vector3(span, 0.12, 4), face)
	_box(self, Vector3(center, -0.18, 2), Vector3(span, 0.055, 0.035), edge)
	if not _cliff:
		_box(self, Vector3(12, 6, 0), Vector3(1, 12, 5), base)
		for i in 9:
			_box(self, Vector3(11.48, 0.7 + i * 1.35, 0), Vector3(0.08, 0.1, 4.8), edge)
	for z in [-1.55, 1.55]:
		_box(self, Vector3(center, 0.003, z), Vector3(span, 0.006, 0.048), edge)
	_ring(self, Vector3(0, 0.008, 0), 1.28, 0.034, base).rotation.x = 0
	_ring(self, Vector3(0, 0.008, 0), 1.13, 0.02, edge).rotation.x = 0
	for i in 8:
		var angle := TAU * i / 8
		var ray := Vector3.RIGHT.rotated(Vector3.UP, angle)
		_box(self, ray * 0.65 + Vector3.UP * 0.008, Vector3(0.49, 0.01, 0.14), base).rotation.y = angle
	var panels := 13 if _cliff else 17
	for i in panels:
		var x := center + (i - floorf(panels * 0.5)) * 1.25
		_box(self, Vector3(x, -0.68, 2), Vector3(1.16, 0.72, 0.075), face)
		_disk(self, Vector3(x, -0.68, 2.05), 0.136, 0.06, base)
		_disk(self, Vector3(x, -0.68, 2.09), 0.078, 0.06, edge)
	for shelf in SHELVES:
		var body := _rig.get_node(shelf) as StaticBody3D
		var slab := body.get_node("CollisionShape3D").shape as BoxShape3D
		var mount: Node3D = body if body is AnimatableBody3D else self
		var at := Vector3.ZERO if mount == body else body.position
		var x := at.x
		var y := at.y
		var width := slab.size.x
		_box(mount, at, slab.size, base).name = shelf
		_box(mount, Vector3(x, y + 0.055, 0), Vector3(width + 0.01, 0.14, 2.43), face)
		_box(mount, Vector3(x, y + 0.035, 1.22), Vector3(width - 0.28, 0.046, 0.03), edge)
		for side in [-1, 1]:
			_box(mount, Vector3(x + side * (width * 0.5 - 0.095), y, 0), Vector3(0.18, 0.255, 2.46), edge)
	for beam in BEAMS:
		var pivot := _rig.get_node(beam) as Area3D
		var x := pivot.position.x
		_disk(self, pivot.position, 0.16, 2.2, face).name = beam
		_disk(self, Vector3(x, 5.4, 1.1), 0.19, 0.09, edge)
		_disk(self, Vector3(x, 5.4, 1.16), 0.1, 0.04, base)
		_box(self, Vector3(x, 7.6, -1.12), Vector3(0.11, 4.4, 0.16), face)


func _harbor() -> void:
	_backdrop("7ccec4", "124865")
	# Layered scallops of pressed sea glass, with a stripe of white water.
	for row in 3:
		for i in 13:
			var y := 0.98 - 0.72 * row + _rng.randf_range(-0.35, 0.35)
			var at := Vector3((i - 6) * 3.3 + row, y, -12 + 2 * row)
			_bead(self, at, Vector3(5.3, 2.7, 0.4), ["448d97", "236882", "134566"][row])
			_bead(self, at + Vector3(-0.7, 1.17, 0.14), Vector3(1.1, 0.12, 0.12), "7fcfc1")
	for side in [-1, 1]:
		var x: float = 11.3 * side
		for i in 3:
			var cloud := Vector3((4.8 + 0.87 * i) * side, 5.7 + i % 2 * 0.34 + side * 1.3, -13.5)
			_bead(self, cloud, Vector3(2.2, 0.64 + i % 2 * 0.36, 0.72), "579399")
		for i in 2:
			var wing := Vector3((2.1 + 0.97 * i) * side, 6.3 - i * 0.7 - side * 0.4, -11.8)
			for sign_dir in [-1, 1]:
				_bead(self, wing + Vector3.RIGHT * 0.24 * sign_dir, Vector3(0.6, 0.092, 0.1), "a5c9bc").rotation.z = sign_dir * 0.37
		for i in 5:
			_disk(self, Vector3(x, 0.4 + i * 1.05, -10), 0.8 - i * 0.09, 1.05, "9b4735" if i % 2 else "b79a72").rotation.x = 0
		_disk(self, Vector3(x, 5.35, -10), 0.85, 0.22, "223e53").rotation.x = 0
		_disk(self, Vector3(x, 5.95, -10), 0.51, 1.1, "ffd273").rotation.x = 0
		_bead(self, Vector3(x, 6.55, -10), Vector3(1.5, 0.66, 1.5), "935049")
	# Brass bearing seat and the submerged paddle supports.
	for side in [-1, 1]:
		_box(self, Vector3(-3.35 + side * 0.84, 0.31, -6.05), Vector3(0.36, 5.4, 0.48), "27465a").rotation.z = side * 0.32
	var mill := _pivot(Vector3(-3.35, 2.8, -5.6), -0.28)
	for i in 12:
		var angle := i * TAU / 12
		var spoke := Vector3.RIGHT.rotated(Vector3.BACK, angle)
		_box(mill, spoke * 1.53, Vector3(2.97, 0.15, 0.28), "743d31").rotation.z = angle
		_box(mill, spoke * 3.0, Vector3(0.74, 0.19, 0.82), "ac6740").rotation.z = angle - 0.35
		_disk(mill, spoke * 2.59 + Vector3.BACK * 0.31, 0.088, 0.11, "e0a54c")
	_ring(mill, Vector3.BACK * 0.13, 2.58, 0.18, "945239")
	_ring(mill, Vector3.BACK * 0.17, 2.12, 0.085, "cb8a42")
	_disk(mill, Vector3.ZERO, 0.74, 0.56, "293a46")
	_disk(mill, Vector3.BACK * 0.31, 0.49, 0.2, "d29049")
	_disk(mill, Vector3.BACK * 0.48, 0.24, 0.24, "704136")


func _hideout() -> void:
	_backdrop("f5bd88", "85517f")
	_disk(self, Vector3(-2.3, 8.35, -14), 2.45, 0.24, "f6c887")
	for row in 2:
		for i in 9:
			var at := Vector3((i - 4) * 4.4 - row, -1.8, -12.0 + 2.4 * row)
			var size := Vector3(8, _rng.randf_range(8, 14) - 3 * row, 1.45)
			_bead(self, at, size, ["95617b", "644269"][row])
	_pagoda(0, -6, 6.2)
	for side in [-1, 1]:
		for i in 5:
			var x: float = side * (CLIFF_EDGE - 0.12 - 0.22 * i)
			var paint := "ff3822" if i % 2 == 0 else "ffda44"
			_box(self, Vector3(x, 0.015, 0), Vector3(0.21, 0.03, 4), paint)
			_box(self, Vector3(x, -0.5, 2.12), Vector3(0.21, 1, 0.08), paint)
		for i in 3:
			var rock := Vector3(side * (6.8 - 2.7 * i), -5, -0.2)
			_box(self, rock, Vector3(2.9, 7.6, 3.8), ["443149", "52374d", "392941"][i]).rotation.z = -side * 0.12
		var star := _pivot(Vector3(side * 8.2, 1.1, -1.8), side * 0.7)
		for i in 4:
			var radial := Vector3.RIGHT.rotated(Vector3.BACK, i * PI / 2)
			_box(star, radial * 0.32, Vector3(0.52, 0.23, 0.09), "ed3925").rotation.z = i * PI / 2 + 0.45
		_ring(star, Vector3.ZERO, 0.21, 0.07, "ffce42")


func _open_cliff() -> void:
	# Both gaps fall through to the fighter's normal credited ring-out plane.
	_rig.get_node("RightTempleWall").free()
	var deck := _rig.get_node("MainDeck") as StaticBody3D
	deck.position.x = 0
	var slab := BoxShape3D.new()
	slab.size = Vector3(CLIFF_EDGE * 2, 1.2, 4)
	deck.get_node("CollisionShape3D").shape = slab
	# Allow the camera to frame the high bridge and the -7 m KO plane together.
	var camera := get_viewport().get_camera_3d() as EntityFrameCamera
	if camera:
		var previous := camera.max_z
		camera.max_z = maxf(previous, 36.0)
		tree_exiting.connect(camera.set.bind("max_z", previous), CONNECT_ONE_SHOT)


func _pagoda(x: float, z: float, height: float) -> void:
	for side in [-1, 1]:
		_box(self, Vector3(x + side * 2, height / 2, z), Vector3(0.45, height, 0.45), "792f27")
		for i in 3:
			var y := height + 0.34 * i
			var width := 3.3 - i * 0.7
			_box(self, Vector3(x + side * width / 2, y, z), Vector3(width + 0.08, 0.36, 2), "203845").rotation.z = side * 0.09
			_bead(self, Vector3(x + side * width, y + 0.17, z), Vector3.ONE * 0.36, "ffbc56")
		var lantern := Vector3(x + side * 2.7, height - 0.56, z)
		_bead(self, lantern, Vector3(0.72, 1.05, 0.72), "ec3925")
		for dy in [-0.46, 0.46]:
			_disk(self, lantern + Vector3.UP * dy, 0.21, 0.15, "ffc051").rotation.x = 0


func _windmill() -> void:
	_backdrop("ffd17c", "993d52")
	_disk(self, Vector3(-8, 6, -14), 3, 0.2, "ffdf96")
	for i in 13:
		var at := Vector3((i - 6) * 3, -1, -11 + i % 2)
		_bead(self, at, Vector3(6, _rng.randf_range(6, 13), 2), ["864455", "673949"][i % 2])
	_pagoda(0, -4, 7.8)
	for side in [-1, 1]:
		_box(self, Vector3(side * 1.22, 3, -3), Vector3(0.48, 8, 0.6), "61282c").rotation.z = side * 0.2
	_hazard = _sensor(Vector3(0, 5.25, 0))
	_rotors.append(_hazard)
	_speeds.append(1.12)
	for i in 4:
		var angle := i * PI / 2
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, angle)
		var blade := BoxShape3D.new()
		blade.size = Vector3(3.25, 0.76, 0.85)
		_contact(axis * 2.4, blade, angle)
		_box(_hazard, axis * 2 + Vector3.FORWARD * 0.58, Vector3(4, 0.21, 0.26), "733423").rotation.z = angle
		for j in 7:
			var pos := axis * (1.08 + j * 0.45) + Vector3.FORWARD * 0.42
			_box(_hazard, pos, Vector3(0.41, 0.77, 0.13), "ffbe57" if j < 6 else "ec4120").rotation.z = angle
			_disk(_hazard, pos + Vector3.BACK * 0.1, 0.064, 0.08, "75312b")
	_disk(_hazard, Vector3.FORWARD * 0.55, 0.55, 0.45, "b93124")
	_ring(_hazard, Vector3.FORWARD * 0.3, 0.43, 0.07, "ffcc51")


func _restaurant() -> void:
	_harbor()
	_pagoda(4.5, -6, 6.4)
	var sign_at := Vector3(4.5, 5, -4.8)
	_bead(self, sign_at, Vector3(3.2, 1.6, 0.45), "205282")
	_bead(self, sign_at + Vector3(0, -0.38, 0.11), Vector3(2.65, 0.77, 0.32), "ffeab9")
	_disk(self, sign_at + Vector3(-0.86, 0.09, 0.23), 0.13, 0.08, "151933")
	for side in [-1, 1]:
		_bead(self, sign_at + Vector3(1.6, side * 0.3, 0), Vector3(1.23, 0.5, 0.35), "205282").rotation.z = side * 0.65
	for label in ["MidLeftPlatform", "MidRightPlatform"]:
		var old := _rig.get_node(label) as StaticBody3D
		var deck := AnimatableBody3D.new()
		deck.position = old.position
		deck.collision_layer = old.collision_layer
		deck.collision_mask = old.collision_mask
		deck.add_child(old.get_child(0).duplicate())
		old.free()
		deck.name = label
		_rig.add_child(deck)
		_balconies.append(deck)
		_balcony_origins.append(deck.position.x)
		var slab := deck.get_node("CollisionShape3D").shape as BoxShape3D
		for side in [-1, 1]:
			var rope := Node3D.new()
			rope.name = "RopeLeft" if side < 0 else "RopeRight"
			deck.add_child(rope)
			_ropes.append(rope)
			rope.position = Vector3(side * (slab.size.x * 0.5 - 0.15), 0, -1.14)
			_box(rope, Vector3.UP * 3.1, Vector3(0.075, 6.2, 0.08), "f8c55d")
	_hazard = _sensor(Vector3(0, 6, 0))
	var gong := Vector3.DOWN * 3.95
	var sphere := SphereShape3D.new()
	sphere.radius = 0.82
	_contact(gong, sphere)
	_box(_hazard, Vector3(0, -1.975, -0.7), Vector3(0.1, 3.95, 0.1), "b34525")
	_disk(_hazard, gong + Vector3.FORWARD * 0.5, 0.8, 0.25, "893128")
	_ring(_hazard, gong + Vector3.FORWARD * 0.37, 0.73, 0.085, "ffbb48")
	_disk(_hazard, gong + Vector3.FORWARD * 0.34, 0.34, 0.18, "f79723")
