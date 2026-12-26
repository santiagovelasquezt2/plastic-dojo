extends SceneTree
## Run from the checkout root with a real renderer:
## xvfb-run -a ./play.sh --rendering-driver opengl3 --script res://tools/render_pad_glyphs_sheet.gd

const Glyphs := preload("res://scripts/input/pad_glyphs.gd")
const SHEET := Vector2i(1360, 1480)
const SIZES := [24, 48, 96]
const CENTERS := [235, 337, 524]
const COLUMNS := [
	[&"south", &"east", &"west", &"north", &"start", &"select",
		&"dpad", &"dpad_up", &"dpad_down", &"dpad_left", &"dpad_right"],
	[&"l1", &"r1", &"l2", &"r2", &"l3", &"r3",
		&"stick_left", &"stick_right", &"stick_left_rotate", &"stick_right_rotate"],
]
const NAMES := ["PlayStation", "Xbox", "Generic", "Keyboard"]
const INK := Color("221503")
const WINE := Color("74001b")
const GOLD := Color("ffda0a")
var _font := FontVariation.new()


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a graphical display or xvfb-run to render the glyph sheets.")
		quit(1)
		return
	var dir := OS.get_temp_dir().path_join("plastic-dojo-glyphs")
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--out":
			dir = args[i + 1]
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_error("Could not create " + dir)
		quit(1)
		return
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.9
	var all := Image.create_empty(SHEET.x * 2, SHEET.y * 2, false, Image.FORMAT_RGB8)
	var viewport := SubViewport.new()
	viewport.size = SHEET
	viewport.disable_3d = true
	root.add_child(viewport)
	for i in Glyphs.KINDS.size():
		var canvas := Node2D.new()
		canvas.draw.connect(_draw_sheet.bind(canvas, i))
		viewport.add_child(canvas)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var img := viewport.get_texture().get_image()
		canvas.free()
		if img == null or img.get_size() != SHEET:
			push_error("Failed to read the controller sheet viewport.")
			quit(1)
			return
		img.convert(Image.FORMAT_RGB8)
		if not _save(img, dir, Glyphs.KINDS[i]):
			return
		all.blit_rect(img, Rect2i(Vector2i.ZERO, SHEET), Vector2i(i % 2, i >> 1) * SHEET)
	if _save(all, dir, &"all"):
		quit()


func _save(img: Image, dir: String, kind: StringName) -> bool:
	var path := dir.path_join("glyph_sheet_%s.png" % kind)
	var err := img.save_png(path)
	if err != OK:
		push_error("Cannot write %s (%s)" % [path, error_string(err)])
		quit(1)
		return false
	print("[GLYPHS] Saved " + path)
	return true


func _text(canvas: Node2D, pos: Vector2, value: String, pixels: int, ink: Color, centered := false) -> void:
	if centered:
		pos.x -= _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5
	pos.y += pixels * 0.36
	canvas.draw_string(_font, pos.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, ink)


func _draw_sheet(canvas: Node2D, index: int) -> void:
	var kind: StringName = Glyphs.KINDS[index]
	canvas.draw_rect(Rect2(Vector2.ZERO, SHEET), Color("fffdfa"))
	canvas.draw_rect(Rect2(14, 14, 1332, 1452), GOLD)
	canvas.draw_rect(Rect2(14, 14, 1332, 72), Color("fff00b"))
	_text(canvas, Vector2(680, 50), NAMES[index], 40, WINE, true)
	canvas.draw_rect(Rect2(26, 86, 1308, 1290), Color("fff6c7"))
	canvas.draw_rect(Rect2(26, 86, 1308, 48), Color("ffe655"))
	canvas.draw_line(Vector2(680, 86), Vector2(680, 1376), Color("e7bc51"), 2)
	for col in COLUMNS.size():
		var x := 26 + 654 * col
		_text(canvas, Vector2(x + 22, 110), "Button", 20, WINE)
		for j in SIZES.size():
			_text(canvas, Vector2(x + CENTERS[j], 110), "%d px" % SIZES[j], 20, WINE, true)
		for row: int in COLUMNS[col].size():
			var y := 190 + row * 112
			var button: StringName = COLUMNS[col][row]
			var name := Glyphs.label(kind, button)
			var id := String(button).replace("_", " ").to_upper()
			canvas.draw_line(Vector2(x + 18, y - 56), Vector2(x + 636, y - 56), Color("ead693"), 1)
			_text(canvas, Vector2(x + 22, y - 12), name, 21, INK)
			_text(canvas, Vector2(x + 22, y + 16), id, 15, Color("83531a"))
			for j in SIZES.size():
				Glyphs.draw(canvas, kind, button, Vector2(x + CENTERS[j], y), SIZES[j])
	var confirm := Glyphs.action_button(kind, &"confirm")
	var cancel := Glyphs.action_button(kind, &"cancel")
	canvas.draw_rect(Rect2(681, 1254, 653, 122), Color("39271e"))
	_text(canvas, Vector2(722, 1315), "HUD", 19, Color("ffdb1c"))
	var half := Glyphs.glyph_width(kind, confirm, 50) * 0.5
	_text(canvas, Vector2(983 - half, 1315), "Press", 31, Color.WHITE, true)
	Glyphs.draw(canvas, kind, confirm, Vector2(1040, 1315), 50)
	_text(canvas, Vector2(1103 + half, 1315), "to join", 31, Color.WHITE, true)
	canvas.draw_rect(Rect2(26, 1376, 1308, 5), Color("ed910b"))
	var footer := [[confirm, "Select"], [cancel, "Back"]]
	Glyphs.prompt_row(canvas, kind, footer, Vector2(58, 1405), 36)
	if kind == &"keyboard":
		Glyphs.prompt_row(canvas, kind, [[&"staff", "Swing staff"]], Vector2(551, 1405), 36)
	else:
		Glyphs.prompt_row(canvas, kind, [[&"north", "Details"]], Vector2(570, 1405), 36)
	var dialog := [[cancel, "Back"], [confirm, "Ok"]]
	var width := Glyphs.prompt_row(null, kind, dialog, Vector2.ZERO, 36).size.x
	Glyphs.prompt_row(canvas, kind, dialog, Vector2(1302 - width, 1405), 36)
