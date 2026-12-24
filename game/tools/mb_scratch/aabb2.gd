extends SceneTree
func _initialize() -> void:
	_r.call_deferred()
func _r() -> void:
	var st: Node3D = load("res://scenes/stages/whale_restaurant.tscn").instantiate()
	root.add_child(st)
	await physics_frame
	var mm: MeshInstance3D = st.get_node("Scenery/timber")
	var vv: PackedVector3Array = mm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bk := {}
	for p in vv:
		if absf(p.y) < 0.03 and p.z > -0.8 and p.z < 1.2:
			var b := int(floor(p.x * 2.0))
			bk[b] = bk.get(b, 0) + 1
	var kk := bk.keys()
	kk.sort()
	var ss := ""
	for k in kk:
		ss += "%.1f:%d " % [k * 0.5, bk[k]]
	print("timber y0 buckets: ", ss)
	for nm in ["timber", "rock"]:
		var m: MeshInstance3D = st.get_node("Scenery/" + nm)
		var v: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var idx = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var lo := INF; var hi := -INF; var zl := INF; var zh := -INF; var n := 0
		for p in v:
			if absf(p.y) < 0.03 and p.z > -1.5 and p.z < 1.5:
				lo = minf(lo, p.x); hi = maxf(hi, p.x); zl = minf(zl, p.z); zh = maxf(zh, p.z); n += 1
		print(nm, " y~0 verts n=", n, " x[", lo, ",", hi, "] z[", zl, ",", zh, "]")
	quit()
