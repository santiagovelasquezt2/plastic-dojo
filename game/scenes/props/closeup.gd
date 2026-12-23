extends Node3D
## QA only. Centre and projected pixels/metre on the 960 × 540 panel.
## Rotate in the view plane after aligning the visible face to the lens.


func _ready() -> void:
	_pose("staff", 252, 69, 167, 0, 0, 8)
	_pose("fish", 643, 72, 173, 10, 0, -35)
	_pose("shuriken", 866, 70, 359, 21, 1, 2)

	_pose("nunchaku", 104, 225, 284, 0, 0, -22)
	_pose("chain", 194, 306, 314, 0, 0, -75)
	_pose("nunchaku", 238, 428, 280, 0, 0, 111)
	_pose("clay_pot", 406, 243, 220, 7, -32, -24)
	_pose("gold_pot", 629, 247, 231, 40, -6, 8)
	_pose("crate", 844, 241, 162, 10, -44, 4)

	# Only the three large, separated wall sections visible in each crop.
	_pose("clay_shards", 407, 407, 179, 24, -55, -28, "Shard5")
	_pose("clay_shards", 337, 475, 164, 28, 73, -37, "Shard0")
	_pose("clay_shards", 438, 495, 170, 18, -32, 177, "Shard2")
	_pose("gold_shards", 572, 479, 128, 50, 66, -31, "Shard0")
	_pose("gold_shards", 628, 441, 139, 17, 132, 6, "Shard3")
	_pose("gold_shards", 695, 470, 124, 64, -124, -28, "Shard1")
	_pose("noodles", 880, 444, 234, 14, 7, 77)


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
