extends SceneTree
func _initialize() -> void:
	_r.call_deferred()
func _r() -> void:
	var st: Node3D = load("res://scenes/stages/whale_restaurant.tscn").instantiate()
	st.scale = Vector3.ONE * 1.7
	root.add_child(st)
	await physics_frame
	await physics_frame
	var ss := root.world_3d.direct_space_state
	for x in [-14.0,-13.0,-12.0,-11.5,-11.0,-10.0,-9.5,-9.3,-9.0,-8.0,0.0,5.0,8.0,8.3,8.4,9.0,12.0]:
		var out := "x=%.1f:" % x
		for mask in [1, 2, 256, 0xFFFF]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 12, 0), Vector3(x, -12, 0), mask)
			q.hit_back_faces = true
			var h := ss.intersect_ray(q)
			out += "  m%d=%s" % [mask, "none" if h.is_empty() else "%s@%.2f" % [h.collider.name, h.position.y]]
		print(out)
	# static colliders list
	for c in st.get_children():
		if c is CollisionObject3D:
			var s := ""
			for k in c.get_children():
				if k is CollisionShape3D:
					s += " %s" % k.shape.get_class()
				elif k is CollisionObject3D:
					s += " [%s layer=%d n=%d]" % [k.name, k.collision_layer, k.get_child_count()]
			print(c.name, " layer=", c.collision_layer, " mask=", c.collision_mask, " kids=", c.get_child_count(), s)
	quit()
