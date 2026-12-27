extends SceneTree
## Capture the 5-item Main Menu with --fixed-fps 60 --resolution 1280x720 -- <output directory>.
## Produces per-item frames, a sheet.png of all states, and sbs.png vs the reference frame.
const MAIN := preload("res://scenes/main.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const REF := "res://../research/spec/frames/ui/02-menu.jpg"
const ITEMS := ["multiplayer", "challenges", "tutorial", "character_editor", "options"]
var pads: Router
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _tap(device: int, button: JoyButton) -> void:
	pads.simulate_button(device, button, true)
	pads.simulate_button(device, button, false)


func _capture(label: String) -> Image:
	for frame in 40:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if shot.get_size() != Vector2i(1280, 720):
		push_error("Wrong size for " + label + ": " + str(shot.get_size()))
		quit(1)
		return null
	if shot.save_png(output.path_join(label + ".png")) != OK:
		push_error("Capture failed for " + label)
		quit(1)
		return null
	print("[MENU] Captured ", label, " ", shot.get_size())
	return shot


func _sbs(ref: Image, ours: Image) -> Image:
	# Scale reference to 720p height to match our 1280x720 frame.
	var rh := 720
	var rw := int(round(float(ref.get_width()) * rh / float(ref.get_height())))
	var ref_scaled := ref.duplicate() as Image
	ref_scaled.convert(Image.FORMAT_RGBA8)
	ref_scaled.resize(rw, rh, Image.INTERPOLATE_LANCZOS)
	var ours_rgba := ours.duplicate() as Image
	ours_rgba.convert(Image.FORMAT_RGBA8)
	var gap := 8
	var w := rw + gap + ours_rgba.get_width()
	var h := maxi(rh, ours_rgba.get_height())
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color("1a1208"))
	out.blit_rect(ref_scaled, Rect2i(Vector2i.ZERO, ref_scaled.get_size()), Vector2i(0, 0))
	out.blit_rect(ours_rgba, Rect2i(Vector2i.ZERO, ours_rgba.get_size()), Vector2i(rw + gap, 0))
	return out


func _sheet(images: Array[Image], labels: Array[String]) -> Image:
	var cols := images.size()
	var cell_w := images[0].get_width()
	var cell_h := images[0].get_height()
	var header := 28
	var out := Image.create(cell_w * cols, cell_h + header, false, Image.FORMAT_RGBA8)
	out.fill(Color("1a1208"))
	for i in range(cols):
		out.blit_rect(images[i], Rect2i(Vector2i.ZERO, images[i].get_size()), Vector2i(i * cell_w, header))
	return out


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	pads = root.get_node("Pads")
	pads.overscan = 0
	pads.simulate_connect(0, "DualSense Wireless Controller", "menu-render")
	var host := MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	for frame in 10:
		await RenderingServer.frame_post_draw
	var title = host.front.title
	# Claim the menu (press Start) to move past the "PRESS START BUTTON" title.
	_tap(0, JOY_BUTTON_START)
	for frame in 20:
		await RenderingServer.frame_post_draw
	# Ensure we are on the main menu, not waiting.
	if title.waiting:
		_tap(0, JOY_BUTTON_A)
		for frame in 10:
			await RenderingServer.frame_post_draw
	var shots: Array[Image] = []
	var labels: Array[String] = []
	for i in ITEMS.size():
		# Move to item i from current cursor.
		while title.cursor != i:
			_tap(0, JOY_BUTTON_DPAD_DOWN)
			for frame in 4:
				await RenderingServer.frame_post_draw
		for frame in 20:
			await RenderingServer.frame_post_draw
		var img := await _capture("menu_%s" % ITEMS[i])
		shots.append(img)
		labels.append(ITEMS[i])
	# Side-by-side: reference frame vs our default MULTIPLAYER-selected frame.
	var ref := Image.load_from_file(ProjectSettings.globalize_path(REF))
	if ref == null or ref.is_empty():
		push_error("Could not load reference: " + REF)
		quit(1)
		return
	var sbs := _sbs(ref, shots[0])
	if sbs.save_png(output.path_join("sbs.png")) != OK:
		push_error("sbs save failed")
		quit(1)
	print("[MENU] Captured sbs.png ", sbs.get_size())
	# Sheet of all menu states.
	var sheet := _sheet(shots, labels)
	if sheet.save_png(output.path_join("sheet.png")) != OK:
		push_error("sheet save failed")
		quit(1)
	print("[MENU] Captured sheet.png ", sheet.get_size())
	host.free()
	quit()
