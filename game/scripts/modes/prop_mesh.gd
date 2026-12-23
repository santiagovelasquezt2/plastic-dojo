extends RefCounted
## Small moulded parts and soft additive highlights. No viewport glow required.

static func part(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, size: Vector3,
		color: Color, luminous := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.24
	if luminous:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.scale = size
	parent.add_child(node)
	return node


static func glow(parent: Node3D, at: Vector3, size: Vector2, color: Color) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var node := part(parent, quad, at, Vector3.ONE, color, true)
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0, 0.4, 1])
	texture.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.45), Color(1,1,1,0)])
	var mat := node.material_override as StandardMaterial3D
	mat.albedo_texture = texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return node
