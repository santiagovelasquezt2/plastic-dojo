extends SceneTree
# Dumps every live CollisionShape3D of a stage, sliced to the Z = 0 fighter lane
# and projected through the stage camera into 640 x 360 plate pixels.
# Usage: --script res://tools/bounds_overlay_dump.gd -- --out /abs/out.json


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1]
	root.size = Vector2i(640, 360)
	var result := {}
	for id in ["city_park", "staring_forest"]:
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % id).instantiate()
		root.add_child(stage)
		for i in 5:
			await physics_frame
		await process_frame
		var camera := root.get_camera_3d()
		var view := root.get_visible_rect().size
		var shapes := []
		for node: CollisionShape3D in stage.find_children("*", "CollisionShape3D", true, false):
			var body := node.get_parent() as CollisionObject3D
			var points := PackedVector3Array()
			var shape := node.shape
			if shape is BoxShape3D:
				var h: Vector3 = shape.size / 2
				for x in [-h.x, h.x]:
					for y in [-h.y, h.y]:
						points.append(Vector3(x, y, 0))
			elif shape is ConvexPolygonShape3D:
				points = shape.points
			elif shape is ConcavePolygonShape3D:
				points = shape.get_faces()
			var flat := PackedVector2Array()
			for p in points:
				var w: Vector3 = node.global_transform * p
				flat.append(Vector2(w.x, w.y))
			var hull := Geometry2D.convex_hull(flat) if flat.size() > 2 else flat
			var pixels := []
			for p in hull:
				var s := camera.unproject_position(Vector3(p.x, p.y, 0)) * Vector2(640, 360) / view
				pixels.append([s.x, s.y, p.x, p.y])
			var kind := "other"
			if body.name == &"SolidSlab":
				kind = "slab"
			elif body.is_in_group(&"one_way_platform"):
				kind = "deck"
			elif body.name == &"Floor":
				kind = "floor"
			elif body.name == &"Walls":
				kind = "wall"
			shapes.append({"path": str(stage.get_path_to(node)), "kind": kind,
					"type": shape.get_class(), "layer": body.collision_layer,
					"disabled": node.disabled, "px": pixels})
		result[id] = {"view": [view.x, view.y], "camera": str(camera.global_position),
				"fov": camera.fov, "shapes": shapes}
		stage.free()
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("[BOUNDS] wrote ", out)
	quit()
