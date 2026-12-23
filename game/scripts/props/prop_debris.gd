extends Node3D
## T 3801–3834. The curved sections keep their own pivots and tumble behind
## the contact. A single owner retires the whole burst after it settles.
var age := 0.0
# Fragment scenes share immutable meshes. Identical names on different props
# need not describe the same hull.
const CHIP_SCALE := .54
static var _hulls: Dictionary[Mesh, ConvexPolygonShape3D] = {}


func scatter(scene: PackedScene, pose: Transform3D, velocity: Vector3, crate: bool) -> void:
	var source := scene.instantiate()
	var index := 0
	for piece: MeshInstance3D in source.get_children():
		var body := RigidBody3D.new()
		body.mass = .075
		body.angular_damp = 2.5
		body.linear_damp = .35
		body.collision_layer = 0
		body.collision_mask = 3
		body.continuous_cd = true
		var collider := CollisionShape3D.new()
		if not _hulls.has(piece.mesh):
			var hull := piece.mesh.create_convex_shape(true, true)
			if not crate:
				var points := hull.points
				for i in points.size():
					points[i] *= CHIP_SCALE
				hull.points = points
			_hulls[piece.mesh] = hull
		collider.shape = _hulls[piece.mesh]
		body.add_child(collider)
		var local := piece.transform
		piece.owner = null
		source.remove_child(piece)
		piece.transform = Transform3D.IDENTITY
		if not crate:
			piece.scale = Vector3.ONE * CHIP_SCALE
		body.add_child(piece)
		add_child(body)
		body.global_transform = pose * local
		var radial := pose.basis * local.origin.normalized()
		var kick := Vector3(radial.x * 3.6, .6 + index % 3, radial.z * .75)
		if not crate:
			# A thin clay shell sheds its energy at the rim. Keep the
			# fragments close to the contact while the fine chips scatter.
			kick *= .42
			kick.y -= 2.4
			body.gravity_scale = 2.2
			body.angular_damp = 5
		body.linear_velocity = kick - velocity.limit_length(12) * .14
		body.angular_velocity = Vector3(index-2, 4-index, (1 if index%2 else -1)*9)
		index += 1
	source.free()
	if not crate:
		_flecks(pose.origin)


func _flecks(point: Vector3) -> void:
	var chips := CPUParticles3D.new()
	var chip := BoxMesh.new()
	chip.size = Vector3(.028, .021, .012)
	var ceramic := StandardMaterial3D.new()
	ceramic.albedo_color = Color("e4cdb8")
	chip.material = ceramic
	chips.use_fixed_seed = true
	chips.seed = 3801
	chips.mesh = chip
	chips.amount = 17
	chips.one_shot = true
	chips.explosiveness = 1
	chips.lifetime = .4
	chips.direction = Vector3.UP
	chips.spread = 115
	chips.initial_velocity_min = 1.5
	chips.initial_velocity_max = 5
	chips.gravity = Vector3.DOWN * 20
	chips.angular_velocity_max = 540
	add_child(chips)
	chips.global_position = point
	chips.restart()


func _physics_process(dt: float) -> void:
	age += dt
	if age >= 1.3 - 1e-6:
		queue_free()
