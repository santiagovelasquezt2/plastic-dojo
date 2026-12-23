extends Node3D
## QA only. Centre and projected pixels/metre on the 960 × 540 panel.
## Rotate in the view plane after aligning the visible face to the lens.


func _ready() -> void:
	_pose("staff", 252, 69, 167, 0, 0, 8)
	_pose("fish", 643, 72, 173, 10, 0, -35)
	_pose("shuriken", 866, 70, 346, 8, 0, 0)

	_pose("nunchaku", 106, 226, 284, 0, 0, -22)
	_pose("chain", 195, 299, 280, 0, 0, -75)
	_pose("nunchaku", 236, 417, 280, 0, 0, 111)
	_pose("clay_pot", 405, 243, 220, 4, -27, -21)
	_pose("gold_pot", 629, 247, 231, 40, -6, 8)
	_pose("crate", 844, 241, 155, 10, -44, 4)

	# Only the three large, separated wall sections visible in each crop.
	_pose("clay_shards", 405, 402, 192, -29, -88, 31, "Shard5")
	_pose("clay_shards", 337, 475, 171, 35, 86, -43, "Shard0")
	_pose("clay_shards", 438, 495, 170, 29, -30, 183, "Shard2")
	_pose("gold_shards", 575, 480, 137, 50, 66, -31, "Shard0")
	_pose("gold_shards", 629, 445, 141, 16, 119, 20, "Shard3")
	_pose("gold_shards", 692, 469, 131, 53, -122, -30, "Shard1")
	_pose("noodles", 891, 448, 248, -17, -6, 78)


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
