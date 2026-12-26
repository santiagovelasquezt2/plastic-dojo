extends SceneTree
## ST-1 probe: render Glade Basin LowerDeck across camera eye_heights 0.30-2.00
## and save frames plus exact projected LowerDeck collider coordinates as JSON.
const STAGE := preload("res://scenes/stages/glade.tscn")
const H := 1.70
const EYES := [0.30, 0.73, 1.00, 1.48, 2.00]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else OS.get_temp_dir().path_join("glade_st1")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stage := STAGE.instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	var cam := stage.get_node("Camera3D") as Camera3D
	cam.current = true
	cam.rotation = Vector3.ZERO
	await physics_frame
	await physics_frame
	var lower := stage.get_node("LowerDeck") as StaticBody3D
	var meta := {"eyes": [], "scale": H, "viewport": [root.get_visible_rect().size.x, root.get_visible_rect().size.y]}
	for eye in EYES:
		cam.global_position = stage.to_global(Vector3(-1.35, eye, 4.4))
		cam.reset_physics_interpolation()
		for _i in 4:
			await process_frame
		RenderingServer.force_draw(false)
		var img := root.get_viewport().get_texture().get_image()
		var fname := "eye_%0.2f.png" % eye
		img.save_png(out_dir.path_join(fname))
		# Project the exact LowerDeck collision surface (front & back edges at z=-0.63..0.63)
		var front_pts := []
		var back_pts := []
		var mid_pts := []
		var glade_script := preload("res://scripts/stages/glade_stage.gd")
		for p: Vector2 in glade_script.LOWER:
			var wf := cam.unproject_position(stage.to_global(Vector3(p.x, p.y, 0.63)))
			var wb := cam.unproject_position(stage.to_global(Vector3(p.x, p.y, -0.63)))
			var wm := cam.unproject_position(stage.to_global(Vector3(p.x, p.y, 0.0)))
			front_pts.append([wf.x, wf.y])
			back_pts.append([wb.x, wb.y])
			mid_pts.append([wm.x, wm.y])
		# Also project the Scenery/timber LowerDeck vertices' min/max X at current eye_height
		# (matches vertex() shader logic if present).
		var raw_xs := PackedFloat32Array()
		var timber := stage.get_node("Scenery/timber") as MeshInstance3D
		var arrays := timber.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in verts.size():
			if cols[i].a < 0.999 and verts[i].y > 1.3 and verts[i].y < 1.85:
				raw_xs.append(verts[i].x)
		raw_xs.sort()
		var has_shader_shift: bool = glade_script.SURFACE.contains("eye_height")
		var blend := (1.0 - smoothstep(0.73, 1.48, eye)) if has_shader_shift else 0.0
		var shift_x := 0.439 * blend
		meta["eyes"].append({
			"eye": eye,
			"file": fname,
			"blend": blend,
			"front": front_pts,
			"back": back_pts,
			"mid": mid_pts,
			"mesh_left_x": raw_xs[0] if raw_xs.size() > 0 else 0.0,
			"mesh_right_x": raw_xs[raw_xs.size() - 1] if raw_xs.size() > 0 else 0.0,
			"est_shader_shift_left": shift_x,
			"lower_collider_exists": lower.get_child_count() > 0,
		})
	var f := FileAccess.open(out_dir.path_join("meta.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t"))
	f.close()
	print("[GLADE_ST1] wrote ", out_dir)
	quit()
