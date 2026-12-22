extends Node3D
## Lion Temple. Attach directly to Arena and call configure(stage_index).
## The hanging blossom sweeps the lower lane. Its shove does no damage.

const TITLE := "Lion Temple"
const SPAWNS := [Vector3(-4, 1.3, 0), Vector3(4, 1.3, 0), Vector3(-6, 3.8, 0), Vector3(6, 3.8, 0)]
const GOLD := "ffbb44"
const RED := "c52f29"
const INK := "352037"
const JADE := "194451"
const ARM := 3.48
var rig := ArenaRig.new()
var gong := Node3D.new()
var phase := 0.0
var struck := {}


func configure(_index: int = 0) -> void:
	rig.attach(self, SPAWNS, Color("ff9950"), 11.7, -2.25)
	rig.backdrop("ffb76b", "56375e")
	var sunset := rig.disc(self, Vector3(0, 8, -14), 3.2, 0.18, "f5985a")
	sunset.mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# The two suspension posts hook over a continuous lintel.
	rig.box(self, Vector3(0, 9.18, -1.3), Vector3(12.4, 0.31, 0.48), "922334")
	rig.box(self, Vector3(0, 9.32, -1.3), Vector3(12.8, 0.085, 0.55), GOLD)
	for side in [-1, 1]:
		for i in 3:
			var at := Vector3(side * (4 + i * 6), -3, -12 + i)
			rig.oval(self, at, Vector3(11, 13 + i * 2, 2), "583651")
			_roof(at + Vector3(0, 6 + i, 1), 6 - i)
		_roof(Vector3(side * 8.6, 8.25, -5.4), 8.6)
		for x in [6.7, 10.5]:
			rig.box(self, Vector3(x * side, 2.4, -5.7), Vector3(0.53, 11, 0.6), "802038")
		_lion(side)
	_stone_deck(rig.slab("MainDeck", 0, 0, 19.6))
	_tier(rig.slab("MidLeftPlatform", -5.55, 2.5, 5.7))
	_tier(rig.slab("MidRightPlatform", 5.55, 2.5, 5.7))
	_tier(rig.slab("HighCenterBridge", 0, 5.05, 4.6))
	for side in [-1, 1]:
		var at := Vector3(side * 4.65, 6.15, 0)
		rig.beam("SwingBeamLeft" if side < 0 else "SwingBeamRight", at, RED, GOLD)
		rig.box(self, at + Vector3(0, 1.52, -1.28), Vector3(0.12, 3.04, 0.18), GOLD)
		rig.box(self, at + Vector3(0, 0.36, -1.28), Vector3(0.56, 0.56, 0.2), RED).rotation.z = PI / 4
		rig.disc(self, at + Vector3.BACK * 1.22, 0.115, 0.06, RED)
	_build_gong()


func _reset() -> void:
	phase = 0
	struck.clear()
	gong.rotation.z = 0
	gong.reset_physics_interpolation()


func _exit_tree() -> void:
	rig.restore()


func _physics_process(dt: float) -> void:
	if not rig.active():
		return
	var old := gong.rotation.z
	phase = fmod(phase + dt * 1.95, TAU)
	gong.rotation.z = 0.83 * sin(phase)
	var speed := ARM * (sin(gong.rotation.z) - sin(old)) / dt
	# One shove per pass, only from the leading edge. Preserve KO attribution.
	if absf(speed) < 1.0:
		struck.clear()
	var center := gong.to_global(Vector3.DOWN * ARM)
	center.z = 0
	for f: RagdollFighter in rig.contestants():
		var offset := f.get_focus_position() - center
		if absf(speed) < 2 or offset.x * speed < 0 or offset.length() > 1.04:
			continue
		if struck.has(f.player_id) or f.is_grabbed() or f._invuln_timer > 0:
			continue
		struck[f.player_id] = true
		f.receive_hit(0, Vector3(clampf(speed * 1.6, -8, 8), 4.2, 0), null, false, "gong")


func _build_gong() -> void:
	gong.name = "BlossomGong"
	add_child(gong)
	gong.position = Vector3(0, 4.83, -1.55)
	rig.box(gong, Vector3.DOWN * (ARM / 2), Vector3(0.13, ARM, 0.14), INK)
	rig.disc(gong, Vector3.ZERO, 0.2, 0.29, GOLD)
	var hub := Vector3.DOWN * ARM
	rig.disc(gong, hub, 0.86, 0.28, GOLD)
	rig.disc(gong, hub + Vector3.BACK * 0.15, 0.77, 0.09, INK)
	for i in 8:
		var angle := i * PI / 4
		var at := hub + Vector3(0.46, 0, 0.21).rotated(Vector3.BACK, angle)
		rig.oval(gong, at, Vector3(0.47, 0.23, 0.14), RED).rotation.z = angle
	rig.oval(gong, hub + Vector3.BACK * 0.23, Vector3(0.62, 0.62, 0.42), GOLD)


func _stone_deck(body: StaticBody3D) -> void:
	var size := rig.size_of(body)
	rig.box(self, body.position, size, INK).name = body.name
	for i in 14:
		var x := (i - 6.5) * 1.4
		rig.box(self, Vector3(x, -0.25, 0), Vector3(1.38, 0.5, 4.04), "745668")
		rig.box(self, Vector3(x, -1.35, 0), Vector3(1.37, 1.54, 4.02), "342b46")
		rig.box(self, Vector3(x, -0.88, 2.02), Vector3(0.32, 0.32, 0.05), RED).rotation.z = PI / 4
		rig.disc(self, Vector3(x, -0.88, 2.07), 0.085, 0.05, GOLD)
	rig.box(self, Vector3(0, -0.12, 2.03), Vector3(size.x, 0.052, 0.06), GOLD)


func _tier(body: StaticBody3D) -> void:
	var size := rig.size_of(body)
	var p := body.position
	rig.box(self, p, size, RED).name = body.name
	rig.box(self, p + Vector3(0, 0.074, 0), Vector3(size.x, 0.10, 2.43), GOLD)
	rig.box(self, p + Vector3.DOWN * 0.21, Vector3(size.x - 0.45, 0.18, 2.3), JADE)
	for side in [-1, 1]:
		var end := p + Vector3(side * (size.x / 2 - 0.28), -0.19, 0)
		rig.box(self, end, Vector3(0.6, 0.16, 2.35), JADE).rotation.z = side * 0.45
		rig.disc(self, end + Vector3.BACK * 1.18, 0.1, 0.08, GOLD)


func _roof(at: Vector3, width: float) -> void:
	for side in [-1, 1]:
		var eave := at + Vector3(side * width * 0.24, 0, 0)
		rig.box(self, eave, Vector3(width * 0.51, 0.6, 2.5), JADE).rotation.z = -side * 0.21
		var tip := at + Vector3(side * width * 0.48, -0.21, 0)
		rig.box(self, tip, Vector3(1.32, 0.39, 2.6), JADE).rotation.z = side * 0.44
		for j in 6:
			var rib := eave + Vector3(side * width * (j - 2.5) * 0.078, 0.35, 0)
			rib.y -= absf(rib.x - at.x) * 0.21 - width * 0.051
			rig.disc(self, rib, 0.072, 2.56, "26505a")
		rig.oval(self, tip + Vector3(side * 0.59, 0.35, 1.1), Vector3.ONE * 0.35, GOLD)
	rig.box(self, at + Vector3(0, -0.68, 1.1), Vector3(width * 0.94, 0.067, 0.15), GOLD)
	rig.box(self, at + Vector3.DOWN * 0.55, Vector3(width * 0.92, 0.25, 2.26), "982639")


func _lion(side: int) -> void:
	var lion := Node3D.new()
	add_child(lion)
	lion.position = Vector3(8.45 * side, 2.5, -3.7)
	lion.rotation.y = -side * 0.54
	rig.box(lion, Vector3(0, -2.6, 0), Vector3(3.3, 4.95, 2.5), "5e445d")
	rig.box(lion, Vector3(0, -0.15, 0), Vector3(3.65, 0.3, 2.85), GOLD)
	rig.oval(lion, Vector3(0, 1.15, -0.15), Vector3(2.25, 2.8, 2.08), RED)
	for i in 13:
		var a := TAU * i / 13
		var curl := Vector3(1.32 * cos(a), 2.78 + 1.2 * sin(a), 0.1)
		rig.oval(lion, curl, Vector3.ONE * 1.04, "94192e")
		rig.disc(lion, curl + Vector3.BACK * 0.5, 0.22, 0.11, GOLD)
		rig.disc(lion, curl + Vector3.BACK * 0.58, 0.106, 0.09, RED)
	rig.oval(lion, Vector3(0, 2.77, 0.52), Vector3(2.8, 2.55, 1.98), RED)
	rig.oval(lion, Vector3(0, 2.02, 1.24), Vector3(1.49, 0.72, 0.61), INK)
	for s in [-1, 1]:
		rig.oval(lion, Vector3(s * 0.72, 0.39, 0.72), Vector3(1.02, 0.88, 1.25), RED)
		for toe in [-1, 0, 1]:
			rig.oval(lion, Vector3(s * 0.73 + toe * 0.26, 0.22, 1.24), Vector3(0.27, 0.33, 0.42), GOLD)
		rig.oval(lion, Vector3(s * 0.6, 3, 1.35), Vector3.ONE * 0.73, "ffe8ae")
		rig.oval(lion, Vector3(s * 0.53, 3, 1.62), Vector3.ONE * 0.4, INK)
		rig.oval(lion, Vector3(s * 0.6, 3.33, 1.53), Vector3(1.04, 0.27, 0.38), GOLD).rotation.z = s * 0.35
		rig.oval(lion, Vector3(s * 0.48, 2.1, 1.6), Vector3(0.21, 0.51, 0.21), "fff3d5")
		rig.oval(lion, Vector3(s * 0.38, 2.44, 1.54), Vector3(0.93, 0.58, 0.63), GOLD)
	rig.oval(lion, Vector3(0, 2.69, 1.86), Vector3(0.7, 0.43, 0.48), INK)
	rig.oval(lion, Vector3(0, 1.23, 1.02), Vector3.ONE * 0.66, GOLD)


## Shared with Tree Glade. Keeps the two builders independent of the stage
## selector. Save the original resources themselves so even removing only the
## scenery (without replacing Arena) restores the shared courtyard boxes.
class ArenaRig:
	var arena: Node3D
	var stage: Node3D
	var manager: MatchManager
	var spawns: Array
	var limits: Vector2
	var fallen := {}
	var saved := {}
	var paints := {}

	func attach(owner_stage: Node3D, starts: Array, wash: Color, edge: float, floor_y: float) -> void:
		stage = owner_stage
		arena = stage.get_parent()
		spawns = starts
		limits = Vector2(edge, floor_y)
		manager = arena.get_parent().get_node_or_null("MatchManager") as MatchManager
		if manager:
			manager.match_started.connect(_start)
		for section in ["ArenaModel", "FallbackVisuals"]:
			var visuals := arena.get_node_or_null(section)
			if visuals:
				_set_saved(visuals, "visible", false)
		_set_saved(arena.get_node("Collision/RightTempleWall"), "collision_layer", 0)
		for light in arena.get_node("Lighting").get_children():
			if light is OmniLight3D:
				_set_saved(light, "light_color", wash)
				_set_saved(light, "light_energy", 1.35)

	func _set_saved(node: Node, key: String, value: Variant) -> void:
		if not saved.has(node):
			saved[node] = {}
		saved[node][key] = node.get(key)
		node.set(key, value)

	func restore() -> void:
		if is_instance_valid(manager) and manager.match_started.is_connected(_start):
			manager.match_started.disconnect(_start)
		for node in saved:
			if is_instance_valid(node):
				for key in saved[node]:
					node.set(key, saved[node][key])
		saved.clear()

	func _start(mode: String) -> void:
		fallen.clear()
		stage._reset()
		if mode != "drill":
			for f: RagdollFighter in manager.fighters:
				f.respawn_at(spawns[f.player_id])

	func active() -> bool:
		return not is_instance_valid(manager) or manager.state == MatchManager.MatchState.PLAYING

	func contestants() -> Array[RagdollFighter]:
		var live: Array[RagdollFighter] = []
		var fighters := manager.fighters if is_instance_valid(manager) else stage.get_tree().get_nodes_in_group("fighters")
		for f: RagdollFighter in fighters:
			if not f.is_alive:
				fallen[f.player_id] = true
				continue
			if fallen.erase(f.player_id) and manager and manager.current_mode != "drill":
				f.respawn_at(spawns[f.player_id])
			var p := f.get_focus_position()
			if absf(p.x) > limits.x or p.y < limits.y:
				# Same six-second kill credit as RagdollFighter's global planes.
				var credit := f._last_attacker if f._last_hit_time <= 6 and is_instance_valid(f._last_attacker) else null
				f._trigger_ko(credit, "ring_out")
				fallen[f.player_id] = true
			else:
				live.append(f)
		return live

	func size_of(body: StaticBody3D) -> Vector3:
		return (body.get_node("CollisionShape3D").shape as BoxShape3D).size

	func slab(id: String, x: float, top: float, width: float) -> StaticBody3D:
		var body := arena.get_node("Collision/" + id) as StaticBody3D
		var collider := body.get_node("CollisionShape3D") as CollisionShape3D
		var shape := collider.shape.duplicate() as BoxShape3D
		shape.size.x = width
		_set_saved(collider, "shape", shape)
		_set_saved(body, "position", Vector3(x, top - shape.size.y / 2, 0))
		return body

	func beam(id: String, at: Vector3, wood: String, trim: String) -> void:
		_set_saved(arena.get_node("Collision/" + id), "position", at)
		disc(stage, at, 0.16, 2.2, wood).name = id
		disc(stage, at + Vector3.BACK * 1.11, 0.21, 0.15, trim)

	func piece(parent: Node3D, at: Vector3, mesh: PrimitiveMesh, color: String) -> MeshInstance3D:
		if not paints.has(color):
			var paint := StandardMaterial3D.new()
			paint.albedo_color = Color(color)
			paint.roughness = 0.37
			paint.clearcoat_enabled = true
			paint.clearcoat = 0.35
			paints[color] = paint
		mesh.material = paints[color]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = at
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
		return node

	func box(parent: Node3D, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
		var mesh := BoxMesh.new()
		mesh.size = size
		return piece(parent, at, mesh, color)

	func disc(parent: Node3D, at: Vector3, radius: float, depth: float, color: String) -> MeshInstance3D:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = depth
		mesh.radial_segments = 24
		mesh.rings = 1
		var node := piece(parent, at, mesh, color)
		node.rotation.x = PI / 2
		return node

	func oval(parent: Node3D, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 20
		mesh.rings = 10
		var node := piece(parent, at, mesh, color)
		node.scale = size
		return node

	func backdrop(horizon: String, sky: String) -> void:
		var ramp := GradientTexture2D.new()
		ramp.gradient = Gradient.new()
		ramp.gradient.colors = PackedColorArray([Color(sky), Color(horizon)])
		ramp.fill_from = Vector2(0, 0.16)
		ramp.fill_to = Vector2(0, 0.61)
		ramp.width = 2
		ramp.height = 128
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = ramp
		mat.disable_fog = true
		box(stage, Vector3(0, 3, -16), Vector3(80, 40, 0.1), sky).material_override = mat
