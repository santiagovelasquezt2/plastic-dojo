extends Node3D
## T 3801–3834 (rAC s1/s3, 4FBm shatter). Full-scale curved shells rebound and
## burst radially under normal 20 m/s^2 gravity, bounce and skitter on floor
## contact, then shrink smoothly at end of lifetime.
var age := 0.0
var _visuals: Array[MeshInstance3D] = []
var _base_scales: Array[Vector3] = []
# Fragment scenes share immutable meshes. Identical names on different props
# need not describe the same hull.
# Curved pot halves read larger than the small ceramic chips.
const CHIP_SCALE := .76
const HALF_INDICES := [0, 4, 5]
const HALF_SCALE := 1.24
const LIFETIME := 2.0
const FADE_DURATION := .25
const CERAMIC_BOUNCE := .50
const CERAMIC_FRICTION := .67
const WOOD_BOUNCE := .40
const WOOD_FRICTION := .50
const FAN_X := [-1.85, -.95, 1.55, -2.20, .55, 2.35]
static var _hulls: Dictionary[Mesh, ConvexPolygonShape3D] = {}
static var _dust_tex: GradientTexture2D


# Preserve lively floor bounces, then bleed horizontal skitter and rocking once
# vertical rebound subsides so shards settle cleanly at both 60 and 120 Hz.
class Fragment extends RigidBody3D:
	var settle_drag := 6.0

	func _init(bounce := CERAMIC_BOUNCE, friction := CERAMIC_FRICTION, drag := 6.0) -> void:
		max_contacts_reported = 3
		settle_drag = drag
		physics_material_override = PhysicsMaterial.new()
		physics_material_override.bounce = bounce
		physics_material_override.friction = friction

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		for i in state.get_contact_count():
			if state.get_contact_local_normal(i).y > .7 and absf(state.linear_velocity.y) < .35:
				var retention := exp(-settle_drag * state.step)
				state.linear_velocity.x *= retention
				state.linear_velocity.z *= retention
				state.angular_velocity *= retention
				break


func scatter(scene: PackedScene, pose: Transform3D, velocity: Vector3, crate: bool, forward := false, gold_hint := false) -> void:
	var source := scene.instantiate()
	var incoming := velocity.limit_length(16.0)
	var dir_x := signf(incoming.x) if absf(incoming.x) > .5 else 1.0
	var gold := not crate and (gold_hint or scene.resource_path.contains("gold"))
	var index := 0
	for piece: MeshInstance3D in source.get_children():
		var body := Fragment.new(WOOD_BOUNCE, WOOD_FRICTION, 7.0) if crate \
				else Fragment.new(CERAMIC_BOUNCE, CERAMIC_FRICTION, 5.0)
		body.mass = .12 if crate else .085
		body.gravity_scale = 1.0
		body.angular_damp = .25 if crate else .20
		body.linear_damp = .05
		body.collision_layer = 0
		body.collision_mask = 3
		body.continuous_cd = true
		var collider := CollisionShape3D.new()
		if not _hulls.has(piece.mesh):
			# Made by shard_import.gd. This moment is no time to compute it.
			var hull: ConvexPolygonShape3D = piece.get_meta(&"hull").duplicate() if piece.has_meta(&"hull") \
					else piece.mesh.create_convex_shape(true, true)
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
			if index in HALF_INDICES:
				piece.scale *= HALF_SCALE
				collider.scale *= HALF_SCALE
		_visuals.append(piece)
		_base_scales.append(piece.scale)
		body.add_child(piece)
		add_child(body)
		body.global_transform = pose * local
		var radial := (pose.basis * local.origin).normalized()
		var fan_x: float = FAN_X[index % FAN_X.size()] * dir_x
		if crate:
			var kick := Vector3(radial.x * 3.6 + fan_x * .85, 1.8 + radial.y * 2.0 + float(index % 3) * .65,
					radial.z * 1.1)
			body.linear_velocity = kick - incoming * .14
			body.angular_velocity = Vector3((index - 2) * 2.8, (3 - index) * 2.6,
					(1 if index % 2 else -1) * (8.5 + float(index % 3) * 1.8))
		else:
			# Full-cone ceramic burst with backward rebound off the struck body
			# (slightly less rebound when carrying forward into a close strike).
			var rebound := -.08 if forward else -.16
			var kick := Vector3(radial.x * 3.2 + fan_x, 1.45 + radial.y * 2.1 + float(index % 3) * .55,
					radial.z * 1.15)
			body.linear_velocity = kick + incoming * rebound
			body.angular_velocity = Vector3((index - 2) * 3.4, (3 - index) * 3.1,
					(1 if index % 2 else -1) * (11.0 + float(index % 3) * 2.4))
		index += 1
	source.free()
	_flecks(pose.origin, incoming, crate, gold)


static func _dust_texture() -> GradientTexture2D:
	if _dust_tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		grad.add_point(.45, Color(1, 1, 1, .48))
		_dust_tex = GradientTexture2D.new()
		_dust_tex.gradient = grad
		_dust_tex.width = 32
		_dust_tex.height = 32
		_dust_tex.fill = GradientTexture2D.FILL_RADIAL
		_dust_tex.fill_from = Vector2(.5, .5)
		_dust_tex.fill_to = Vector2(1.0, .5)
	return _dust_tex


func _flecks(point: Vector3, incoming: Vector3, crate: bool, gold: bool) -> void:
	var dir_x := signf(incoming.x) if absf(incoming.x) > .5 else 0.0
	var chips := CPUParticles3D.new()
	var chip := BoxMesh.new()
	chip.size = Vector3(.11, .028, .016) if crate else Vector3(.064, .044, .016)
	var mat := StandardMaterial3D.new()
	if crate:
		mat.albedo_color = Color("c48f56")
		mat.roughness = .82
	elif gold:
		mat.albedo_color = Color("f7d66b")
		mat.metallic = .65
		mat.roughness = .28
		mat.emission_enabled = true
		mat.emission = Color("f5cf60")
		mat.emission_energy_multiplier = .18
	else:
		mat.albedo_color = Color("f2e4d0")
		mat.roughness = .58
		mat.emission_enabled = true
		mat.emission = Color("efe0cc")
		mat.emission_energy_multiplier = .16
	chip.material = mat
	var chip_scale := Curve.new()
	chip_scale.add_point(Vector2(0, 1))
	chip_scale.add_point(Vector2(.72, 1))
	chip_scale.add_point(Vector2(1, 0))
	chips.use_fixed_seed = true
	chips.seed = 3801
	chips.mesh = chip
	chips.amount = 24 if crate else 33
	chips.one_shot = true
	chips.explosiveness = .96
	chips.lifetime = .85 if crate else 1.05
	chips.direction = Vector3(-dir_x * .35, .75, 0).normalized()
	chips.spread = 125.0
	chips.initial_velocity_min = 2.4
	chips.initial_velocity_max = 7.2
	chips.gravity = Vector3.DOWN * 12.0
	chips.damping_min = 1.1
	chips.damping_max = 2.2
	chips.angular_velocity_min = -640.0
	chips.angular_velocity_max = 640.0
	chips.scale_amount_min = .55
	chips.scale_amount_max = 1.25
	chips.scale_amount_curve = chip_scale
	add_child(chips)
	chips.global_position = point
	chips.restart()

	var dust := CPUParticles3D.new()
	var puff := QuadMesh.new()
	puff.size = Vector2(.30, .30)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	puff_mat.vertex_color_use_as_albedo = true
	puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	puff_mat.albedo_texture = _dust_texture()
	puff.material = puff_mat
	var tint := Color(.80, .68, .50) if crate else (Color(.98, .88, .55) if gold else Color(.93, .87, .76))
	var ramp := Gradient.new()
	ramp.set_color(0, Color(tint.r, tint.g, tint.b, .22))
	ramp.set_color(1, Color(tint.r, tint.g, tint.b, 0))
	ramp.add_point(.45, Color(tint.r, tint.g, tint.b, .10))
	var puff_scale := Curve.new()
	puff_scale.add_point(Vector2(0, .65))
	puff_scale.add_point(Vector2(1, 1.45))
	dust.use_fixed_seed = true
	dust.seed = 3802
	dust.mesh = puff
	dust.amount = 12 if crate else 16
	dust.one_shot = true
	dust.explosiveness = .92
	dust.lifetime = .52
	dust.direction = Vector3(-dir_x * .25, .45, 0).normalized()
	dust.spread = 150.0
	dust.initial_velocity_min = .7
	dust.initial_velocity_max = 2.6
	dust.gravity = Vector3.UP * .35
	dust.damping_min = 3.2
	dust.damping_max = 4.6
	dust.scale_amount_min = .65
	dust.scale_amount_max = 1.35
	dust.scale_amount_curve = puff_scale
	dust.color_ramp = ramp
	add_child(dust)
	dust.global_position = point
	dust.restart()


func _physics_process(dt: float) -> void:
	age += dt
	var remaining := LIFETIME - age
	if remaining <= 1e-6:
		queue_free()
		return
	if remaining < FADE_DURATION:
		var t := clampf(remaining / FADE_DURATION, 0.0, 1.0)
		var factor := t * t
		for i in _visuals.size():
			if is_instance_valid(_visuals[i]):
				_visuals[i].scale = _base_scales[i] * factor
