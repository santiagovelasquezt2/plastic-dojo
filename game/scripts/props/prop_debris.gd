extends Node3D
## T 3801–3834. The curved sections keep their own pivots and tumble behind
## the contact. A single owner retires the whole burst after it settles.
var age := 0.0
# Fragment scenes share immutable meshes. Identical names on different props
# need not describe the same hull.
const CHIP_SCALE := .76
const HALF_INDICES := [0, 4, 5]
const HALF_SCALE := 1.24
static var _hulls: Dictionary[Mesh, ConvexPolygonShape3D] = {}


# Support friction damps rolling without changing the airborne arc.
class Fragment extends RigidBody3D:
	func _init() -> void:
		max_contacts_reported = 3
		physics_material_override = PhysicsMaterial.new()
		physics_material_override.friction = 1

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		for i in state.get_contact_count():
			if state.get_contact_local_normal(i).y > .7:
				var retention := exp(-45. * state.step * gravity_scale)
				state.linear_velocity *= retention
				state.angular_velocity *= retention
				break


func scatter(scene: PackedScene, pose: Transform3D, velocity: Vector3, crate: bool, forward := false) -> void:
	var source := scene.instantiate()
	var gold := not crate and scene.resource_path.contains("gold")
	var index := 0
	for piece: MeshInstance3D in source.get_children():
		var body := Fragment.new() if forward else RigidBody3D.new()
		body.mass = .075
		body.angular_damp = 2.5 if crate or forward else 1.8
		body.linear_damp = .35 if crate or forward else .18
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
			if not forward and index in HALF_INDICES:
				# Reference clay/gold pot breaks throw larger curved halves alongside smaller shards.
				piece.scale *= HALF_SCALE
				collider.scale *= HALF_SCALE
		body.add_child(piece)
		add_child(body)
		body.global_transform = pose * local
		var radial := pose.basis * local.origin.normalized()
		var kick := Vector3(radial.x * 3.6, .6 + index % 3, radial.z * .75)
		if not crate:
			# Reference rAC f3801-3813 (clay) rebounds curved halves outward at chest
			# height; S f79952-79967 (gold) lifts halves higher above the target.
			kick.x = radial.x * (2.6 if gold else 2.2)
			kick.y = (0.9 + (index % 3) * 1.15) if gold else (-0.15 + (index % 3) * 0.85)
			kick.z = radial.z * 0.65
			body.gravity_scale = 1.65
		body.linear_velocity = kick - velocity.limit_length(12) * .14
		if forward:
			# A direct throw sheds the shell along the incoming line.
			# Use a separate scaled hull to keep the cached shape immutable.
			var scale_up := 1.08
			piece.scale *= scale_up
			collider.scale *= scale_up
			body.linear_velocity = Vector3(velocity.x * (.19 + .036 * index), -1.7 + radial.y, radial.z * 1.35)
			body.gravity_scale = 3.2
			body.angular_damp = 7
		body.angular_velocity = Vector3(index-2, 4-index, (1 if index%2 else -1)*(10 if index in HALF_INDICES else 14))
		index += 1
	source.free()
	if not crate:
		_flecks(pose.origin, gold)


func _flecks(point: Vector3, gold := false) -> void:
	for pass_i in 2:
		var chips := CPUParticles3D.new()
		var chip := BoxMesh.new()
		chip.size = Vector3(.026, .016, .008) if pass_i == 0 else Vector3(.018, .012, .006)
		var ceramic := StandardMaterial3D.new()
		if gold:
			ceramic.albedo_color = Color("f6df74") if pass_i == 0 else Color("c99c28")
		else:
			ceramic.albedo_color = Color("ded2be") if pass_i == 0 else Color("8c7a67")
		chip.material = ceramic
		chips.use_fixed_seed = true
		chips.seed = 3801 + pass_i * 17
		chips.mesh = chip
		chips.amount = 14 if pass_i == 0 else 10
		chips.one_shot = true
		chips.explosiveness = 1
		chips.lifetime = .45
		chips.direction = Vector3.UP
		chips.spread = 120
		chips.initial_velocity_min = 1.4
		chips.initial_velocity_max = 4.8
		chips.gravity = Vector3.DOWN * 18
		chips.angular_velocity_max = 560
		add_child(chips)
		chips.global_position = point
		chips.restart()


func _physics_process(dt: float) -> void:
	age += dt
	if age >= 1.3 - 1e-6:
		queue_free()
