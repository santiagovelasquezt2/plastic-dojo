extends Node3D
## QA only. Centre and projected pixels/metre on the 960 × 540 panel.
## Rotate in the view plane after aligning the visible face to the lens.


func _ready() -> void:
	_pose("staff", 252, 69, 167, 0, 0, 8)
	_pose("fish", 642, 72, 170, 12, 0, -35)
	_pose("shuriken", 866, 70, 359, 21, 1, 2)

	_pose("nunchaku", 104, 225, 284, 0, 0, -22)
	_pose("chain", 195, 304, 325, 0, 0, -74)
	_pose("nunchaku", 238, 425, 280, 0, 0, 111)
	_pose("clay_pot", 406, 240, 226, 9, -26, -23)
	_pose("gold_pot", 629, 248, 231, 42, -4, 5)
	_pose("crate", 842, 243, 154, 12, -44, 4)

	# Only the three large, separated wall sections visible in each crop.
	_pose("clay_shards", 409, 401, 210, -12, -95, 55, "Shard5")
	_pose("clay_shards", 338, 475, 172, 35, 69, -49, "Shard0")
	_pose("clay_shards", 438, 494, 167, 24, -37, 186, "Shard2")
	_pose("gold_shards", 571, 480, 130, 60, 69, -24, "Shard0")
	_pose("gold_shards", 632, 447, 132, 17, 206, -6, "Shard3")
	_pose("gold_shards", 693, 471, 128, 56, -120, -42, "Shard1")
	_pose("noodles", 874, 443, 250, 19, 4, 75)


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
