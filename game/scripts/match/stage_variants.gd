extends Node3D
## A removable toy theatre around the courtyard's original collision rig.
## All moving parts are behind the play plane and belong to this arena.

const NAMES := ["Tidal Workshop", "Sunpetal Grove", "Orbit Foundry"]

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

var _paint := {}
var _rotors: Array[Node3D] = []
var _speeds: Array[float] = []
var _rng := RandomNumberGenerator.new()


func configure(index: int) -> void:
	assert(index in [1, 2, 3])
	var arena := get_parent()
	var layout: Array = LAYOUTS[index - 1]
	for i in SHELVES.size():
		var body := arena.get_node("Collision/" + SHELVES[i]) as StaticBody3D
		var span: Vector2 = layout[i]
		body.position.x = (span.x + span.y) * 0.5
		var collider := body.get_node("CollisionShape3D") as CollisionShape3D
		# The courtyard shares a BoxShape across both sides and later rounds.
		var slab := collider.shape.duplicate() as BoxShape3D
		slab.size.x = span.y - span.x
		collider.shape = slab
	for i in BEAMS.size():
		var anchor := arena.get_node("Collision/" + BEAMS[i]) as Area3D
		anchor.position.x = layout[3][i]
	_rng.seed = 9120 + index
	for section in ["ArenaModel", "FallbackVisuals"]:
		if arena.has_node(section):
			arena.get_node(section).hide()
	var wash: Color = [Color("73ddf3"), Color("ffd69b"), Color("bc9afa")][index - 1]
	for lamp in arena.get_node("Lighting").get_children():
		if lamp is OmniLight3D:
			lamp.light_color = wash
			lamp.light_energy = 1.45
	var sun := arena.get_node("Lighting/SunLight") as DirectionalLight3D
	sun.light_color = [Color("ffeedb"), Color("ffe5c2"), Color("e5e2ff")][index - 1]
	sun.light_energy = 1.4
	match index:
		1:
			_deck("173849", "387184", "f8a947")
			_tide()
		2:
			_deck("52263d", "aa5e49", "ffe089")
			_grove()
		3:
			_deck("1b193b", "4a4681", "76ebed")
			_orbit()


func _physics_process(dt: float) -> void:
	for i in _rotors.size():
		_rotors[i].rotate_object_local(Vector3.BACK, _speeds[i] * dt)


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
	# Keep the left lip, side wall and every landing line flush to the rig.
	_box(self, Vector3(0.75, -0.66, 0), Vector3(21.5, 1.08, 4), base)
	_box(self, Vector3(0.75, -0.06, 0), Vector3(21.5, 0.12, 4), face)
	_box(self, Vector3(0.75, -0.18, 2), Vector3(21.5, 0.055, 0.035), edge)
	_box(self, Vector3(12, 6, 0), Vector3(1, 12, 5), base)
	# A narrow pair of inlays outlines the safe floor. The central crest
	# sits flush under the fighters rather than in front of their feet.
	for z in [-1.55, 1.55]:
		_box(self, Vector3(0.75, 0.003, z), Vector3(21.42, 0.006, 0.048), edge)
	_ring(self, Vector3(0, 0.008, 0), 1.28, 0.034, base).rotation.x = 0
	_ring(self, Vector3(0, 0.008, 0), 1.13, 0.02, edge).rotation.x = 0
	for i in 8:
		var angle := TAU * i / 8
		var ray := Vector3.RIGHT.rotated(Vector3.UP, angle)
		_box(self, ray * 0.65 + Vector3.UP * 0.008, Vector3(0.49, 0.01, 0.14), base).rotation.y = angle
	for i in 17:
		var x := 0.75 + (i - 8) * 1.25
		_box(self, Vector3(x, -0.68, 2), Vector3(1.16, 0.72, 0.075), face)
		_disk(self, Vector3(x, -0.68, 2.05), 0.136, 0.06, base)
		_disk(self, Vector3(x, -0.68, 2.09), 0.078, 0.06, edge)
	for i in 9:
		_box(self, Vector3(11.48, 0.7 + i * 1.35, 0), Vector3(0.08, 0.1, 4.8), edge)
	for shelf in SHELVES:
		var body := get_parent().get_node("Collision/" + shelf) as StaticBody3D
		var slab := body.get_node("CollisionShape3D").shape as BoxShape3D
		var x := body.position.x
		var y := body.position.y
		var width := slab.size.x
		_box(self, body.position, slab.size, base).name = shelf
		_box(self, Vector3(x, y + 0.055, 0), Vector3(width + 0.01, 0.14, 2.43), face)
		_box(self, Vector3(x, y + 0.035, 1.22), Vector3(width - 0.28, 0.046, 0.03), edge)
		for side in [-1, 1]:
			_box(self, Vector3(x + side * (width * 0.5 - 0.095), y, 0), Vector3(0.18, 0.255, 2.46), edge)
	for beam in BEAMS:
		var pivot := get_parent().get_node("Collision/" + beam) as Area3D
		var x := pivot.position.x
		_disk(self, pivot.position, 0.16, 2.2, face).name = beam
		_disk(self, Vector3(x, 5.4, 1.1), 0.19, 0.09, edge)
		_disk(self, Vector3(x, 5.4, 1.16), 0.1, 0.04, base)
		_box(self, Vector3(x, 7.6, -1.12), Vector3(0.11, 4.4, 0.16), face)


func _tide() -> void:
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


func _grove() -> void:
	_backdrop("f5bd88", "85517f")
	_disk(self, Vector3(-2.3, 8.35, -14), 2.45, 0.24, "f6c887")
	for row in 2:
		for i in 9:
			var at := Vector3((i - 4) * 4.4 - row, -1.8, -12.0 + 2.4 * row)
			var size := Vector3(8, _rng.randf_range(8, 14) - 3 * row, 1.45)
			_bead(self, at, size, ["95617b", "644269"][row])
	# A second row of leaves hides the feet of the pinwheel stems.
	for i in 23:
		var x := (i - 11) * 1.1
		var at := Vector3(x, -1.2, -4.75)
		var height := _rng.randf_range(2.8, 4.4)
		_bead(self, at, Vector3(2, height, 0.82), ["193d49", "274859", "325951"][i % 3]).rotation.z = sin(i * 0.9) * 0.65
	for i in 7:
		var x := (i - 3) * 4.5 + 0.8
		var y := [4.2, 6.2, 2.8, 1.5, 4.75, 3.1, 5.3][i] as float
		var at := Vector3(x, y, -6.4 - i % 2)
		_box(self, Vector3(x, y * 0.5 - 1.8, at.z), Vector3(0.15, y + 3.6, 0.15), "21544e")
		for side in [-1, 1]:
			var leaf := Vector3(x + side * 0.72, y * 0.28 + side * 0.34, at.z)
			_bead(self, leaf, Vector3(1.95, 0.6, 0.32), "438061").rotation.z = side * 0.58
		var bloom := _pivot(at, 0.33 + 0.11 * (i % 3))
		var radius := 1.95 if i == 4 or i == 1 else 1.1
		for j in 8:
			var angle := TAU * j / 8.0
			var axis := Vector3.RIGHT.rotated(Vector3.BACK, angle)
			var petal := _bead(bloom, axis * radius * 0.58, Vector3(1.02, 0.49, 0.18) * radius, ["ce654e", "e49750", "c85372"][i % 3])
			petal.rotation = Vector3(0.5, 0, angle + 0.34)
		_disk(bloom, Vector3.BACK * 0.14, radius * 0.29, 0.38, "8e3d41")
		_bead(bloom, Vector3.BACK * 0.36, Vector3(0.4, 0.4, 0.16) * radius, "ffca5a")


func _orbit() -> void:
	_backdrop("57366f", "10132f")
	for i in 65:
		var at := Vector3(_rng.randf_range(-17, 17), _rng.randf_range(-2, 15), -13)
		var radius := _rng.randf_range(0.035, 0.095)
		_disk(self, at, radius, 0.08, "9ab5ff")
		if i % 6 == 0:
			_box(self, at, Vector3(0.4, 0.035, 0.04), "aec7ff")
			_box(self, at, Vector3(0.035, 0.55, 0.04), "aec7ff")
	# Hung on a tilted spindle, each moon describes a different ellipse.
	var at := Vector3(3.85, 3.85, -8.3)
	var planet := _bead(self, at, Vector3.ONE * 4.4, "bb635a")
	planet.rotation.z = 0.36
	for i in 3:
		var band := _ring(planet, Vector3(0, (i - 1) * 0.085, 0), 0.498, 0.013, ["eaa869", "914769", "f1ae76"][i])
		band.rotation.x = 0
	for i in 2:
		var orbit := _pivot(at, 0.42 if i == 0 else -0.24)
		orbit.rotation = Vector3(1.02, 0.0, 0.36) if i == 0 else Vector3(0.44, 0.0, -0.3)
		orbit.rotation_order = EULER_ORDER_ZXY
		var radius := 3.6 + i * 1.12
		_ring(orbit, Vector3.ZERO, radius, 0.05, "bd9171" if i == 0 else "7868ad")
		_bead(orbit, Vector3.RIGHT * radius, Vector3.ONE * (0.9 - i * 0.34), "69a7cb" if i == 0 else "dbbd84")
	for i in 9:
		var x := (i - 4) * 3.75
		var h := _rng.randf_range(0, 5)
		_box(self, Vector3(x, h - 3.5, -12), Vector3(3.4, 7, 0.7), "111733")
		_box(self, Vector3(x, h + 0.64, -12), Vector3(0.07, 1.28, 0.07), "41446a")
		_bead(self, Vector3(x, h + 1.28, -12), Vector3.ONE * 0.19, "ed975f")
	for i in 16:
		var x := (i - 8) * 1.9
		var h := _rng.randf_range(-0.5, 2.6)
		_box(self, Vector3(x, h - 2.5, -10), Vector3(1.68, 5, 1.1), "161435")
		_disk(self, Vector3(x, h, -10), 0.63, 0.57, "555080").rotation.x = 0
		_box(self, Vector3(x, h - 0.52, -9.43), Vector3(0.82, 0.105, 0.08), "669ab2")
