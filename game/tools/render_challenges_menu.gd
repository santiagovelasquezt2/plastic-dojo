extends SceneTree
## Capture the Challenges menu per focused row, plus a side-by-side against the
## reference frame. Run: godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720
## --script res://tools/render_challenges_menu.gd -- <output directory>
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const REF := "res://../research/spec/frames/ui/13-challenges.jpg"
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(label: String) -> Image:
	for i in 30:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(output.path_join(label + ".png"))
	print("[CHMENU] ", label, " ", img.get_size())
	return img


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if args else "/tmp/challenges_menu"
	DirAccess.make_dir_recursive_absolute(output)
	var solo := SOLO.instantiate()
	root.add_child(solo)
	await physics_frame
	var shots: Array[Image] = []
	for row in [0, 1, 3, 4, 8]:
		solo.menu.selection = row
		solo.menu.bar_row = row
		shots.append(await _shot("row_%d" % row))
	var ref := Image.load_from_file(ProjectSettings.globalize_path(REF))
	if ref:
		ref.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		ref.convert(Image.FORMAT_RGBA8)
		for s in shots:
			s.convert(Image.FORMAT_RGBA8)
		var out := Image.create(2568, 720, false, Image.FORMAT_RGBA8)
		out.blit_rect(ref, Rect2i(0, 0, 1280, 720), Vector2i.ZERO)
		out.blit_rect(shots[0], Rect2i(0, 0, 1280, 720), Vector2i(1288, 0))
		out.save_png(output.path_join("sbs_retail_vs_ours.png"))
	quit()
