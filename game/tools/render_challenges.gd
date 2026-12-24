extends SceneTree
## Capture the Challenges menu with --fixed-fps 60 --resolution 1280x720 -- <output directory>.
## Produces challenges_row0.png, challenges_row3.png, challenges_row5.png,
## and sbs_challenges.png (reference 13-challenges.jpg vs ours).

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const REF := "res://../research/spec/frames/ui/13-challenges.jpg"
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _capture(label: String) -> Image:
	for _f in 25:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if shot.get_size() != Vector2i(1280, 720):
		push_error("Wrong size for " + label + ": " + str(shot.get_size()))
		quit(1)
		return null
	if shot.save_png(output.path_join(label + ".png")) != OK:
		push_error("Failed to save " + label)
		quit(1)
		return null
	print("[CHAL] Captured ", label, " ", shot.get_size())
	return shot


func _sbs(ref: Image, ours: Image) -> Image:
	var rh := 720
	var rw := int(round(float(ref.get_width()) * rh / float(ref.get_height())))
	var ref_scaled := ref.duplicate()
	ref_scaled.convert(Image.FORMAT_RGBA8)
	ref_scaled.resize(rw, rh, Image.INTERPOLATE_LANCZOS)
	var ours_rgba := ours.duplicate()
	ours_rgba.convert(Image.FORMAT_RGBA8)
	var gap := 8
	var out := Image.create(rw + gap + ours_rgba.get_width(), maxi(rh, ours_rgba.get_height()), false, Image.FORMAT_RGBA8)
	out.fill(Color("1a1208"))
	out.blit_rect(ref_scaled, Rect2i(Vector2i.ZERO, ref_scaled.get_size()), Vector2i(0, 0))
	out.blit_rect(ours_rgba, Rect2i(Vector2i.ZERO, ours_rgba.get_size()), Vector2i(rw + gap, 0))
	return out


func _verify_strip(img: Image, row: int) -> void:
	# Sample strip box excluding text pixels (right half of the highlight bar).
	var y0 := 167 + 44 * row + 8
	var y1 := 167 + 44 * row + 38
	var magenta := 0
	var total := 0
	for y in range(y0, y1):
		for x in range(830, 1050):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r > 0.85 and c.b > 0.35 and c.g < 0.40:
				magenta += 1
	var frac := float(magenta) / float(total)
	print("[CHAL] row=%d magenta_frac=%.3f (%d/%d)" % [row, frac, magenta, total])
	if frac < 0.65:
		push_error("Row %d highlight strip missing or faint: %.3f" % [row, frac])
		quit(1)


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	var pads = root.get_node("Pads")
	pads.overscan = 0
	pads.simulate_connect(0, "DualSense Wireless Controller", "chal-render")
	var solo := SOLO.instantiate()
	root.add_child(solo)
	# Populate realistic example records & awards matching UI spec layout for row comparison.
	solo.menu.records = {1: 11222, 2: 13080, 3: 0, 4: 22275, 5: 0, 6: 0, 7: 0, 8: 0}
	solo.menu.awards = {0: 4, 1: 2, 2: 1, 4: 3}
	solo.menu.statistics = {
		1: {"Enemies Defeated": 14, "Lightning Ball Hits": 7, "Firefly Hits": 5},
		2: {"Large Targets": 19, "Medium Targets": 11, "Small Targets": 4, "Longest Combo": 9},
		4: {"Longest Combo": 12},
	}

	solo.menu.selection = 0
	solo.menu._bar_row = 0.0
	var row0 := await _capture("challenges_row0")
	_verify_strip(row0, 0)

	solo.menu.selection = 3
	solo.menu._bar_row = 3.0
	var row3 := await _capture("challenges_row3")
	_verify_strip(row3, 3)

	solo.menu.selection = 1
	solo.menu._bar_row = 1.0
	var row1 := await _capture("challenges_row1_stats")
	_verify_strip(row1, 1)

	var ref := Image.load_from_file(ProjectSettings.globalize_path(REF))
	if ref == null or ref.is_empty():
		push_error("Could not load reference: " + REF)
		quit(1)
		return
	var sbs := _sbs(ref, row0)
	if sbs.save_png(output.path_join("sbs_challenges.png")) != OK:
		push_error("Failed to save sbs_challenges.png")
		quit(1)
		return
	print("[CHAL] Captured sbs_challenges.png ", sbs.get_size())
	solo.free()
	quit()
