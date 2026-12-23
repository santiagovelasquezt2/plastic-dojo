extends Node3D
## Local origin is the centre of the open rim. Positive Y faces the shooter.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
var use_stage_mesh := false
var radius := 1.1
var _glow: MeshInstance3D
var _label := Label3D.new()


func _ready() -> void:
	if not use_stage_mesh:
		# Stacked wicker coils leave a hollow interior even at grazing angles.
		for i in 14:
			var ring := TorusMesh.new()
			ring.outer_radius = radius * sqrt(1.0 - .065 * i)
			ring.inner_radius = ring.outer_radius - (.16 if i == 0 else .105)
			ring.rings = 40
			ring.ring_segments = 8
			Parts.part(self, ring, Vector3.DOWN * i * .072, Vector3(1,1,.84),
					Color("e8c07f") if i % 2 == 0 else Color("bd8f55"))
		Parts.part(self, SphereMesh.new(), Vector3.DOWN * .95, Vector3(.88,.18,.73), Color("98683b"))
	_glow = Parts.glow(self, Vector3.BACK, Vector2(3.3,2.6), Color("ffd66b"))
	_glow.hide()
	_label.text = "Score!"
	_label.font_size = 80
	_label.pixel_size = .009
	_label.modulate = Color("ffe88d")
	_label.outline_size = 13
	_label.position = Vector3.BACK + Vector3.UP.rotated(Vector3.BACK, -rotation.z) * .8
	_label.rotation.z = -rotation.z
	add_child(_label)
	_label.hide()


# A side goal receives the same swept ball in its local +Y half-space.
# The label stays upright and clear of the mouth on the close platform shot.
func mount_side_goal(at: Vector3, stone_texture: Texture2D = null) -> void:
	position = at
	rotation.z = PI / 2
	var pillar := Node3D.new()
	get_parent().add_child(pillar)
	pillar.position = at + Vector3(1.15, -3.15, -.48)
	var stone_map: Texture2D = stone_texture if stone_texture else preload("res://assets/stages/glade/textures/stone.png")
	for i in 7:
		var block := CylinderMesh.new()
		block.radial_segments = 8
		var rim := i in [0, 5, 6]
		var width := 1.53 if rim else 1.37
		var stone := Parts.part(pillar, block, Vector3.UP * .61 * i, Vector3(width, .3, width),
				Color("c5b8a3") if rim else Color("a79c89"))
		stone.material_override.roughness = .95
		stone.material_override.albedo_texture = stone_map
		stone.rotation.y = .12 * (i % 2)
	_glow.scale = Vector3(.54, .58, 1)
	_glow.material_override.albedo_color = Color("ffd859", .54)
	_label.rotation.z = -rotation.z
	_label.position = Vector3(.95, .62, 1)
	_label.font_size = 54
	_label.outline_size = 11
	_label.outline_modulate = Color("261100")
	_label.modulate = Color("fff078")
	_label.pixel_size = .007
	_label.no_depth_test = true
	_label.render_priority = 5


func flash() -> void:
	_glow.show()
	_label.show()
	var tween := create_tween()
	tween.tween_interval(.75)
	tween.tween_callback(_glow.hide)
	tween.tween_callback(_label.hide)
