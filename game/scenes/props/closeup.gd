extends Node3D
## QA only. Centre and projected pixels/metre on the 960 × 540 panel.
## Rotate in the view plane after aligning the visible face to the lens.


func _ready() -> void:
	_pose("staff", 252, 69, 167, 0, 0, 8)
	_pose("fish", 640, 72, 177, 13, 0, -35)
	_pose("shuriken", 866, 70, 346, 8, 0, 0)

	_pose("nunchaku", 106, 226, 284, 0, 0, -22)
	_pose("chain", 195, 299, 280, 0, 0, -75)
	_pose("nunchaku", 236, 417, 280, 0, 0, 111)
	_pose("clay_pot", 410, 239, 225, 4, -40, -22)
	_pose("gold_pot", 630, 239, 237, 43, -5, 4)
	_pose("crate", 850, 239, 158, 12, -44, 0)

	# Only the three large, separated wall sections visible in each crop.
	_pose("clay_shards", 404, 406, 175, -26, -52, -23, "Shard5")
	_pose("clay_shards", 339, 470, 136, 34, 70, -37, "Shard0")
	_pose("clay_shards", 439, 495, 164, 36, -30, 6, "Shard2")
	_pose("gold_shards", 573, 476, 129, 46, 62, -33, "Shard0")
	_pose("gold_shards", 628, 441, 126, -48, 160, 24, "Shard3")
	_pose("gold_shards", 691, 472, 123, 49, -93, -28, "Shard1")
	_pose("noodles", 870, 442, 272, 13, 12, 104)


func _pose(asset: String, x: float, y: float, pixels: float, pitch: float,
		yaw: float, roll: float, piece := "") -> void:
	var model := (load("res://assets/props/" + asset + ".glb") as PackedScene).instantiate() as Node3D
	add_child(model)
	if not piece.is_empty():
		var shard := model.get_node(piece) as Node3D
		for child in model.get_children():
			child.visible = child == shard
		shard.position = Vector3.ZERO
	var angles := Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll))
	model.basis = Basis.from_euler(angles, EULER_ORDER_ZXY).scaled(Vector3.ONE * pixels / 100)
	model.position = Vector3(x-480, 270-y, 0) / 100
