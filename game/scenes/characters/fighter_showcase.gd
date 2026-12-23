extends Node3D
## The selector sheets use a native 320 × 450 slot, independent of the game HUD.

@export var slots := 1


func _ready() -> void:
	var window := get_window()
	var aspect := window.content_scale_aspect
	var samples := window.msaa_3d
	tree_exiting.connect(func() -> void:
		window.content_scale_aspect = aspect
		window.msaa_3d = samples
	)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.msaa_3d = Viewport.MSAA_4X
	$Selector/Wall.material_override.set_shader_parameter("slots", slots)

	# The far foot hangs a little higher in each selector still.
	_pose($Standing, 0.0)
	if slots == 4:
		_pose($FighterP2, 0.0)
		_pose($FighterP3, 8.5)
		_pose($FighterP4, 5.0)


func _pose(fighter: Node3D, tilt: float) -> void:
	for side: String in ["L", "R"]:
		var far := side == "L"
		var thigh := fighter.get_node("Pelvis/Thigh" + side) as Node3D
		var foot := thigh.get_node("Shin" + side + "/Foot" + side) as Node3D
		thigh.rotation_degrees.x = tilt + (5.0 if far else 0.0)
		foot.global_rotation_degrees = Vector3(-3.0 if far else 0.0, 5.0 if far else -1.0, 5.5 if far else 0.0)
