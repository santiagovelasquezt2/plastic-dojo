extends Node3D
## Tree Glade. Attach directly to Arena and call configure(stage_index).
## Three moss pads share the tree's roots, but rebound independently.

const ArenaRig := preload("res://scripts/match/stage_lion_temple.gd").ArenaRig
const TITLE := "Tree Glade"
const SPAWNS := [Vector3(-6, 1.3, 0), Vector3(6, 1.3, 0), Vector3(-3.7, 3.45, 0), Vector3(3.7, 4.0, 0)]
const BARK := "492536"
const CEDAR := "a25435"
const MOSS := "7eac32"
const LIME := "def673"
const PINE := "165448"
const BLOOM := "ff8c72"
var rig := ArenaRig.new()
var leaves: Array[MeshInstance3D] = []
var compression := [0.0, 0.0, 0.0]


func configure(_index: int = 0) -> void:
	# Sample the landing after the fighter runs its one-way raycast.
	process_physics_priority = 1
	rig.attach(self, SPAWNS, Color("bcffb8"), 12.1, -2.7)
	_valley()
	_tree()
	_floor(rig.slab("MainDeck", 0, 0, 20.4))
	_leaf(rig.slab("MidLeftPlatform", -4.95, 2.15, 6.15))
	_leaf(rig.slab("HighCenterBridge", -0.65, 4.55, 3.65))
	_leaf(rig.slab("MidRightPlatform", 5.45, 2.7, 5.25))
	_grip("SwingBeamLeft", Vector3(-5.25, 5.1, 0))
	_grip("SwingBeamRight", Vector3(6.1, 5.95, 0))


func _reset() -> void:
	for i in leaves.size():
		compression[i] = 0.0
		leaves[i].scale.y = 1.0


func _exit_tree() -> void:
	rig.restore()


func _physics_process(dt: float) -> void:
	if not rig.active():
		return
	for i in leaves.size():
		compression[i] = maxf(0, compression[i] - dt * 3.0)
		leaves[i].scale.y = 1 - 0.52 * compression[i] * cos(6 * (1 - compression[i]))
	for f: RagdollFighter in rig.contestants():
		if not f.is_grounded() or not f._on_platform or f.is_stunned() or f.is_grabbed():
			continue
		var impact := -f.get_linear_velocity().y
		if impact < 4.5:
			continue
		# The rebound falls below the trigger speed so the second landing
		# sticks. Keep the collision plane still for other players on the leaf.
		for i in leaves.size():
			if absf(leaves[i].position.y + 0.125 - f._ground_y) < 0.01:
				compression[i] = 1.0
				for body in f.get_ragdoll_bodies():
					body.linear_velocity.y = minf(impact * 0.6, 3.65)
				break


func _valley() -> void:
	rig.backdrop("ffe7a1", "379aaf")
	for i in 11:
		var x := (i - 5) * 4.1
		var height := 8 + 6 * absf(sin(i * 1.3))
		rig.oval(self, Vector3(x, -2, -13), Vector3(7, height, 2), "36707b")
		rig.oval(self, Vector3(x - 1, -2, -10), Vector3(6, height * 0.64, 2), "244556")
	rig.box(self, Vector3(0, -4.5, -8), Vector3(54, 8, 0.4), "3c9b9a")
	for i in 23:
		var at := Vector3((i - 11) * 1.6, -1.45 + sin(1.7 * i) * 0.8, -7.6)
		rig.oval(self, at, Vector3(1.95, 0.065, 0.18), "a2ebcd")
	for i in 5:
		var p := Vector3(-11 + i * 1.04, 5 + 0.8 * sin(i), -11)
		for side in [-1, 1]:
			rig.oval(self, p + Vector3.RIGHT * side * 0.19, Vector3(0.44, 0.09, 0.12), "ffefcf").rotation.z = side * 0.43


func _limb(a: Vector3, b: Vector3, start: float, end: float, tint: String) -> void:
	var wood := CylinderMesh.new()
	wood.bottom_radius = start
	wood.top_radius = end
	wood.radial_segments = 14
	wood.rings = 1
	wood.height = a.distance_to(b) + end * 0.42
	var node := rig.piece(self, (a + b) / 2, wood, tint)
	node.quaternion = Quaternion(Vector3.UP, a.direction_to(b))


func _tree() -> void:
	var root := Vector3(1.5, -1.3, -4.1)
	var crook := Vector3(-0.7, 3.3, -4)
	var fork := Vector3(1, 6.8, -4.2)
	_limb(root, crook, 2.15, 1.05, BARK)
	_limb(crook, fork, 1.21, 0.71, BARK)
	_limb(fork, Vector3(-1.5, 9.1, -5), 0.85, 0.45, BARK)
	for i in 5:
		var toe := Vector3(3 * i - 5, -0.65, -2.95)
		_limb(toe, crook, 0.81, 0.26, "5b3439" if i % 2 else BARK)
	for side in [-1, 1]:
		var elbow := Vector3(side * 4.7, 5.65 + 0.53 * side, -3.6)
		_limb(crook, elbow, 0.83, 0.49, BARK)
		rig.oval(self, elbow, Vector3.ONE * 1.19, BARK)
		_limb(elbow, Vector3(8.8 * side, 8.3, -4.0), 0.55, 0.21, BARK)
		_limb(fork, Vector3(side * 5.6, 8.6, -4.1), 0.63, 0.28, BARK)
		for i in 4:
			var p := Vector3(side * (7.6 + i * 0.75), 8.1, -3.8)
			var end := p + Vector3.DOWN * (2.7 + 1.05 * cos(i * 1.8))
			_limb(p, end, 0.052, 0.024, CEDAR)
			rig.oval(self, end + Vector3.DOWN * 0.15, Vector3(0.28, 0.34, 0.28), BLOOM)
			for s in [-1, 1]:
				rig.oval(self, end + Vector3(s * 0.22, 0, 0), Vector3(0.62, 0.27, 0.18), MOSS).rotation.z = s * 0.52
	for i in 7:
		var p := Vector3((i - 3) * 3.75, 8.95 - 0.63 * absf(i - 3) + 0.27 * sin(i * 2), -4.5)
		rig.oval(self, p, Vector3(6.3, 2.3, 3.1), PINE)
		for j in 4:
			var tuft := p + Vector3((j - 1.5) * 1.34, 0.56 + 0.34 * sin(i + j), 0.46)
			rig.oval(self, tuft, Vector3(3, 2.15, 2.64), ["24765a", "478e48", "75a83e"][(i + j) % 3])
			rig.oval(self, tuft + Vector3(0.4, -0.57, 1.19), Vector3.ONE * 0.35, BLOOM)


func _grip(id: String, at: Vector3) -> void:
	_limb(at + Vector3(0, 0.45, -3.75), at + Vector3.FORWARD, 0.41, 0.16, CEDAR)
	rig.beam(id, at, CEDAR, LIME)
	rig.disc(self, at + Vector3.BACK * 1.2, 0.12, 0.06, BARK)
	rig.disc(self, at + Vector3.BACK * 1.25, 0.052, 0.05, LIME)
	for side in [-1, 1]:
		var p := at + Vector3(0.31 * side, 0.29, -0.94)
		rig.oval(self, p, Vector3(0.86, 0.37, 0.21), MOSS).rotation.z = side * 0.65


func _floor(body: StaticBody3D) -> void:
	var size := rig.size_of(body)
	rig.box(self, body.position, size, BARK).name = body.name
	rig.box(self, Vector3(0, -0.13, 0), Vector3(size.x, 0.26, 4.01), "507934")
	for i in 25:
		var x := (i - 12) * 0.81
		rig.oval(self, Vector3(x, -0.87, 1.09), Vector3(1.32, 1.73, 2.0), "724344")
		rig.oval(self, Vector3(x, -0.29, 1.91), Vector3(0.97, 0.54, 0.47), "507934")
		if i % 3 == 0:
			rig.oval(self, Vector3(x, -0.49, 2.11), Vector3.ONE * 0.24, BLOOM)


func _leaf(body: StaticBody3D) -> void:
	var p := body.position
	var size := rig.size_of(body)
	var leaf := rig.box(self, p, size, MOSS)
	leaf.name = body.name
	leaves.append(leaf)
	rig.oval(leaf, Vector3.DOWN * 0.13, Vector3(size.x, 0.48, 2.41), PINE)
	rig.box(leaf, Vector3(0, 0.07, 1.21), Vector3(size.x, 0.073, 0.046), LIME)
	for i in 9:
		var x := (i - 4) * size.x / 9
		var tuft := rig.oval(leaf, Vector3(x, -0.085, 1.09), Vector3(size.x / 8, 0.23, 0.36), MOSS)
		tuft.rotation.z = signf(x) * 0.23
