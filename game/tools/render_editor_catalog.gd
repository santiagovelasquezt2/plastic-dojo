extends SceneTree
## Capture the character editor for reference comparison.
## --fixed-fps 60 --resolution 1280x720 -s res://tools/render_editor_catalog.gd -- <output directory> [tab,tab] [name=h,t,ha,l,f,e,hr ...]
## With no tab list every category is captured, one screen per three rows.
## Each named outfit is captured in the case, front on, then at two yaws.
const EDITOR := preload("res://scenes/ui/character_editor.tscn")
const Parts := preload("res://scripts/ui/editor_parts.gd")
const TABS := ["head", "top", "hands", "legs", "feet", "eyes", "hair"]
var editor: Control
var output: String
var scratch := DirAccess.create_temp("dojo-catalog-")


func _initialize() -> void:
	_run.call_deferred()


func _capture(label: String) -> void:
	for frame in 3:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if shot.save_png(output.path_join(label + ".png")) != OK:
		push_error("Capture failed for " + label)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var tabs: Array = range(TABS.size())
	var outfits := {}
	for arg in args.slice(1):
		if "=" in arg:
			outfits[arg.get_slice("=", 0)] = Array(arg.get_slice("=", 1).split(",")).map(func(v: String) -> int: return v.to_int())
		else:
			tabs = Array(arg.split(",", false)).map(func(v: String) -> int: return TABS.find(v))
	editor = EDITOR.instantiate()
	editor.save_path = scratch.get_current_dir().path_join("editor.cfg")
	root.get_node("Pads").overscan = 0
	root.add_child(editor)
	await process_frame
	editor.set_process(false)
	for tab: int in tabs:
		if tab < 0:
			continue
		editor.category = tab
		var rows := ceili(Parts.GRID[tab].size() / 4.0)
		var first := 0
		while first < rows:
			editor._scroll = mini(first, maxi(0, rows - 3))
			editor.cursor = editor._scroll * 4
			editor._thumbnails()
			await _capture("%s_r%d" % [TABS[tab], editor._scroll + 1])
			first += 3
	for label: String in outfits:
		if not Parts.valid(outfits[label]):
			push_error("Invalid outfit " + label)
			continue
		editor.parts = outfits[label]
		editor._fade = 0.0
		editor._refresh_fighter(false)
		for yaw: float in [0.0, 50.0, -90.0, 180.0]:
			editor._turntable.rotation.y = deg_to_rad(yaw)
			editor._preview.render_target_update_mode = SubViewport.UPDATE_ONCE
			await _capture("%s_y%d" % [label, int(yaw)])
	editor.free()
	print("[CATALOG] Done")
	quit()
