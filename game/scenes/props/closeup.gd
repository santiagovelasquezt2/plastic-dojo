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
	_pose("clay_shards", 412, 400, 206, -18, -56, 40, "Shard5")
	_pose("clay_shards", 336, 474, 174, 38, 66, -46, "Shard0")
	_pose("clay_shards", 440, 496, 184, 20, -34, 184, "Shard2")
	_pose("gold_shards", 562, 478, 128, 46, 56, -14, "Shard0")
	_pose("gold_shards", 631, 444, 148, -18, -39, 184, "Shard2")
	_pose("gold_shards", 698, 470, 132, 44, -114, -18, "Shard1")
	_pose("noodles", 870, 446, 250, 30, 20, 75)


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
