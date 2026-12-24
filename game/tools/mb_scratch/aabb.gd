extends SceneTree
func _initialize() -> void:
	_r.call_deferred()
func _r() -> void:
	var st: Node3D = load("res://scenes/stages/whale_restaurant.tscn").instantiate()
	root.add_child(st)
	await physics_frame
	for m: MeshInstance3D in st.get_node("Scenery").get_children():
		print(m.name, " aabb=", m.get_aabb(), " pos=", m.position)
	var mesh: MeshInstance3D = st.get_node("Scenery/rock")
	var arr := mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	# top silhouette: max y per 0.5-wide x bucket
	var top := {}
	for p in v:
		var b := int(floor(p.x * 2.0))
		top[b] = maxf(top.get(b, -99.0), p.y)
	var keys := top.keys()
	keys.sort()
	var s := ""
	for k in keys:
		s += "%.1f:%.2f " % [k * 0.5, top[k]]
	print("rock top (local units): ", s)
	var t: MeshInstance3D = st.get_node("Scenery/timber")
	var v2: PackedVector3Array = t.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var tt := {}
	for p in v2:
		if p.y < 1.0 and p.y > -1.5:
			var b := int(floor(p.x * 2.0))
			tt[b] = [minf(tt.get(b, [99.0, -99.0])[0], p.y), maxf(tt.get(b, [99.0, -99.0])[1], p.y)]
	var ks := tt.keys()
	ks.sort()
	var s2 := ""
	for k in ks:
		s2 += "%.1f:[%.2f,%.2f] " % [k * 0.5, tt[k][0], tt[k][1]]
	print("timber low band: ", s2)
	quit()
