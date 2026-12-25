extends SceneTree
## Device classification, badge pixels, hot switching and the footer bar, run at
## 60 and 120 physics ticks. With `-- --sheet=/path.png` it also writes a
## contact sheet of every badge for review.

const Renderer := preload("res://scripts/ui/pad_prompt_renderer.gd")
const ACTIONS := [&"confirm", &"back", &"toggle", &"start",
	&"south", &"east", &"west", &"north", &"l1", &"r1"]
const NAMES := {
	&"playstation": ["Cross", "Circle", "Triangle", "Options", "Cross", "Circle", "Square", "Triangle", "L1", "R1"],
	&"xbox": ["A", "B", "Y", "Menu", "A", "B", "X", "Y", "LB", "RB"],
	&"keyboard": ["Enter", "Esc", "Home", "Tab", "W", "R", "F", "G", "T", "H"],
}
const DEVICES := {
	"DualSense Wireless Controller": &"playstation", "PS5 Controller": &"playstation",
	"console Controller": &"playstation", "Sony Interactive Entertainment Wireless Controller": &"playstation",
	"DUALSHOCK 4": &"playstation", "ps4 pad": &"playstation",
	"Xbox Series X Controller": &"xbox", "XInput Gamepad": &"xbox", "xbox 360 pad": &"xbox",
	"Generic X-Input": &"xbox", "USB Gamepad": &"keyboard", "Pro Controller": &"keyboard",
	"": &"keyboard",
}
const PADS := {0: "DualSense Wireless Controller", 1: "Xbox Wireless Controller", 2: "USB Gamepad"}

var cases := 0
var failures := 0
var connected: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 25:
			printerr("[PADPROMPT] FAIL ", reason)


func _run() -> void:
	var started := Time.get_ticks_msec()
	_classification()
	_mappings()
	_textures()
	_badge_colors()
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await _hot_switch(hz)
		await _layout(hz)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--sheet="):
			_sheet(argument.trim_prefix("--sheet="))
	Renderer.clear_cache()
	_check(Renderer.cache_size() == 0, "cache clears")
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "orphan nodes")
	_check(root.get_child_count() == _autoload_count(), "nodes left on root")
	_check(Time.get_ticks_msec() - started < 25000, "time budget")
	if not failures:
		print("[PADPROMPT] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _autoload_count() -> int:
	var count := 0
	for property in ProjectSettings.get_property_list():
		if property.name.begins_with("autoload/"):
			count += 1
	return count


func _classification() -> void:
	for device: String in DEVICES:
		_check(Renderer.classify(device) == DEVICES[device], "classify '%s'" % device)


func _mappings() -> void:
	for family: StringName in NAMES:
		for i in ACTIONS.size():
			var caption := Renderer.button_name(family, ACTIONS[i])
			_check(caption == NAMES[family][i], "%s %s is '%s'" % [family, ACTIONS[i], caption])
		_check(Renderer.button_name(family, &"jump") == "", "unknown action name")
	_check(Renderer.action_button(&"confirm") == &"south" and Renderer.action_button(&"back") == &"east", "default face")
	_check(Renderer.action_button(&"confirm", true) == &"east" and Renderer.action_button(&"back", true) == &"south", "swapped face")
	_check(Renderer.button_name(&"playstation", &"confirm", true) == "Circle", "swapped name")
	_check(Renderer.button_name(&"keyboard", &"confirm", true) == "Enter", "keyboard never swaps")
	_check(Renderer.button_name(&"generic", &"confirm") == "", "unknown family name")
	_check(Renderer.glyph_image(&"generic", &"confirm", 32) == null, "unknown family image")
	_check(Renderer.glyph_texture(&"xbox", &"jump", 32) == null, "unknown action texture")
	_check(Renderer.glyph_size(&"xbox", &"jump", 32) == Vector2.ZERO, "unknown action size")
	_check(Renderer.glyph_size(&"xbox", &"confirm", 0) == Vector2.ZERO, "zero height")


func _textures() -> void:
	for family: StringName in NAMES:
		var seen := {}
		for action: StringName in ACTIONS:
			for pixels in [16, 32, 64]:
				var texture := Renderer.glyph_texture(family, action, pixels)
				var tag := "%s %s %d" % [family, action, pixels]
				_check(texture != null, tag + " texture")
				if texture == null:
					continue
				_check(texture.get_size() == Renderer.glyph_size(family, action, pixels), tag + " size")
				_check(Renderer.glyph_texture(family, action, pixels) == texture, tag + " cached")
				var image := texture.get_image()
				_check(image.has_mipmaps(), tag + " mipmaps")
				_check(image.get_pixel(0, 0).a < 0.05, tag + " clear corner")
				_check(image.get_pixel(image.get_width() / 2, pixels / 2).a > 0.95, tag + " solid face")
				var used := image.get_used_rect()
				_check(used.size.x >= image.get_width() - 4 and used.size.y >= pixels * 0.8, tag + " fills badge")
				var soft := 0
				for y in image.get_height():
					for x in image.get_width():
						var alpha := image.get_pixel(x, y).a
						soft += int(alpha > 0.1 and alpha < 0.9)
				_check(soft > 0, tag + " antialiased edge")
			# Two actions that share a button must match. All others must differ.
			var caption := Renderer.button_name(family, action)
			var data := Renderer.glyph_image(family, action, 48).get_data()
			if seen.has(caption):
				_check(seen[caption] == data, "%s %s same button art" % [family, caption])
			else:
				_check(not seen.values().has(data), "%s %s distinct art" % [family, caption])
				seen[caption] = data
	_check(Renderer.glyph_image(&"xbox", &"confirm", 1).get_height() == Renderer.MIN_PIXELS, "min clamp")
	_check(Renderer.glyph_image(&"xbox", &"confirm", 4000).get_height() == Renderer.MAX_PIXELS, "max clamp")
	for pad: StringName in [&"playstation", &"xbox"]:
		_check(Renderer.glyph_image(pad, &"confirm", 48, true).get_data()
				== Renderer.glyph_image(pad, &"east", 48).get_data(), "%s swapped art" % pad)
	Renderer.clear_cache()
	for i in 600:
		Renderer.key_texture(str(i), 8)
	_check(Renderer.cache_size() <= 512, "bounded cache")
	for caption in ["Q", "E", "R", "Home", "Tab", "Up", "F1", "C/V", "A/D", "Shift", "0123456789"]:
		_check(Renderer.key_texture(caption, 32) != null, "keycap " + caption)
	_check(Renderer.key_image("", 32) == null and Renderer.key_image("?", 32) == null, "uncovered keycap")
	Renderer.clear_cache()


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.12


func _count(image: Image, color: Color) -> int:
	var total := 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			total += int(pixel.a > 0.95 and _near(pixel, color))
	return total


func _badge_colors() -> void:
	var expected := {
		&"playstation": {&"south": Renderer.CROSS_COLOR, &"east": Renderer.CIRCLE_COLOR,
			&"west": Renderer.SQUARE_COLOR, &"north": Renderer.TRIANGLE_COLOR},
		&"xbox": Renderer.XBOX_COLORS,
	}
	for family: StringName in expected:
		for button: StringName in expected[family]:
			var image := Renderer.glyph_image(family, button, 64)
			for other: StringName in expected[family]:
				var found := _count(image, expected[family][other])
				if other == button:
					_check(found > 100, "%s %s colour ink %d" % [family, button, found])
				else:
					_check(found == 0, "%s %s shows %s colour" % [family, button, other])
	# Hue families named in the brief: blue-cyan, red, pink, green.
	_check(Renderer.CROSS_COLOR.b > 0.8 and Renderer.CROSS_COLOR.r < 0.5, "cross is blue")
	_check(Renderer.CIRCLE_COLOR.r > 3.0 * Renderer.CIRCLE_COLOR.g, "circle is red")
	_check(Renderer.SQUARE_COLOR.r > 0.9 and Renderer.SQUARE_COLOR.b > 0.7, "square is pink")
	_check(Renderer.TRIANGLE_COLOR.g > 0.9 and Renderer.TRIANGLE_COLOR.r < 0.4, "triangle is green")
	# Shape, not only colour: the ring is hollow and the cross is solid at centre.
	var ring := Renderer.glyph_image(&"playstation", &"east", 64)
	_check(not _near(ring.get_pixel(32, 32), Renderer.CIRCLE_COLOR), "circle hollow")
	_check(_near(ring.get_pixel(32 + 18, 32), Renderer.CIRCLE_COLOR), "circle radius")
	var cross := Renderer.glyph_image(&"playstation", &"south", 64)
	_check(_near(cross.get_pixel(32, 32), Renderer.CROSS_COLOR), "cross centre")
	_check(not _near(cross.get_pixel(32, 20), Renderer.CROSS_COLOR), "cross diagonal arms")


func _button(device: int, pressed := true) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = JOY_BUTTON_A
	event.pressed = pressed
	root.push_input(event)


func _motion(device: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	root.push_input(event)


func _key(pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)


func _bar() -> Renderer.PromptBar:
	var bar := Renderer.PromptBar.new()
	bar.name_provider = func(device: int) -> String: return PADS.get(device, "")
	bar.devices_provider = func() -> Array: return connected.duplicate()
	bar.size = Vector2(900, 40)
	return bar


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame
	await process_frame


func _hot_switch(hz: int) -> void:
	connected = []
	var bar := _bar()
	var changes: Array[StringName] = []
	bar.family_changed.connect(func(family: StringName) -> void: changes.append(family))
	root.add_child(bar)
	await _frames(2)
	_check(bar.family == &"keyboard" and bar.draw_count > 0, "%d initial keyboard draw" % hz)
	var drawn := bar.draw_count

	_button(0)
	_check(bar.family == &"playstation" and bar.active_device == 0, "%d DualSense press" % hz)
	await _frames(2)
	_check(bar.draw_count == drawn + 1, "%d one redraw per switch, %d" % [hz, bar.draw_count - drawn])
	_button(1)
	_check(bar.family == &"xbox", "%d Xbox press" % hz)
	_button(0, false)
	_check(bar.family == &"xbox", "%d release is ignored" % hz)
	_motion(0, 0.2)
	_motion(0, -0.49)
	_check(bar.family == &"xbox", "%d stick drift is ignored" % hz)
	_motion(0, -0.8)
	_check(bar.family == &"playstation", "%d stick push" % hz)
	_key(true, true)
	_key(false)
	_check(bar.family == &"playstation", "%d key repeat and release ignored" % hz)
	var travel := InputEventMouseMotion.new()
	travel.relative = Vector2(40, 0)
	root.push_input(travel)
	_check(bar.family == &"playstation", "%d mouse travel ignored" % hz)
	_key()
	_check(bar.family == &"keyboard" and bar.active_device == -1, "%d key press" % hz)
	_button(1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click)
	_check(bar.family == &"keyboard", "%d mouse click" % hz)
	_button(2)
	_check(bar.family == &"keyboard" and bar.active_device == 2, "%d unknown pad fallback" % hz)
	_check(changes == [&"playstation", &"xbox", &"playstation", &"keyboard", &"xbox", &"keyboard"],
			"%d change signals %s" % [hz, changes])

	# Unplug: an idle pad is ignored, the active pad hands over, the last falls back.
	connected = [0, 1]
	_button(0)
	Input.joy_connection_changed.emit(1, false)
	_check(bar.family == &"playstation", "%d idle unplug" % hz)
	connected = [1]
	Input.joy_connection_changed.emit(0, false)
	_check(bar.family == &"xbox" and bar.active_device == 1, "%d handover" % hz)
	connected = []
	Input.joy_connection_changed.emit(1, false)
	_check(bar.family == &"keyboard" and bar.active_device == -1, "%d last pad gone" % hz)

	paused = true
	_button(1)
	_check(bar.family == &"xbox", "%d switches while paused" % hz)
	paused = false
	bar.auto_detect = false
	_button(0)
	_key()
	_check(bar.family == &"xbox", "%d manual family is locked" % hz)
	bar.family = &"generic"
	_check(bar.family == &"xbox", "%d bad family refused" % hz)
	bar.auto_detect = true

	await _frames(2)
	drawn = bar.draw_count
	Renderer.clear_cache()
	bar.queue_redraw()
	await _frames(2)
	var cached := Renderer.cache_size()
	drawn = bar.draw_count
	var nodes := get_node_count()
	await _frames(hz)
	_check(bar.draw_count == drawn and Renderer.cache_size() == cached, "%d idle second is still" % hz)
	for i in 30:
		_button(i % 2)
		await physics_frame
	await _frames(2)
	_check(bar.family == &"xbox" and get_node_count() == nodes, "%d rapid switching" % hz)
	_check(Renderer.cache_size() <= 2 * bar.prompts().size(), "%d switching cache stays small" % hz)
	bar.free()
	_check(Input.joy_connection_changed.get_connections().all(
			func(link: Dictionary) -> bool: return link.callable.is_valid()), "%d signal released" % hz)

	# A pad that is present at startup decides the first legend.
	connected = [1]
	var late := _bar()
	root.add_child(late)
	_check(late.family == &"xbox", "%d startup detection" % hz)
	late.free()


func _layout(hz: int) -> void:
	connected = []
	var bar := _bar()
	root.add_child(bar)
	_check(bar.prompts() == [[&"back", "Back"], [&"confirm", "Confirm"]], "%d default footer" % hz)
	_check(bar.set_prompts([&"confirm", &"back", &"toggle", &"start"]), "%d action list" % hz)
	_check(bar.prompts() == [[&"confirm", "Confirm"], [&"back", "Back"],
			[&"toggle", "Toggle"], [&"start", "Start"]], "%d default labels" % hz)
	_check(not bar.set_prompts([&"confirm", &"jump"]) and not bar.set_prompts([[]]), "%d bad entry refused" % hz)
	_check(bar.prompts().size() == 4, "%d refused call keeps footer" % hz)
	for family: StringName in NAMES:
		bar.family = family
		var natural := bar.preferred_width()
		var tag := "%d %s" % [hz, family]
		_check(natural > 4 * 32 and natural < 900, "%s width %s" % [tag, natural])
		var rect := bar.content_rect()
		_check(is_equal_approx(rect.size.x, natural) and rect.size.y == 32, tag + " full size")
		_check(absf(rect.get_center().x - 450) <= 1, tag + " centred")
		bar.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_check(bar.content_rect().position.x == 0, tag + " left")
		bar.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_check(absf(bar.content_rect().end.x - 900) <= 1, tag + " right")
		bar.alignment = HORIZONTAL_ALIGNMENT_CENTER
		bar.size.x = 200
		rect = bar.content_rect()
		_check(rect.size.x <= 200.01 and rect.size.y < 32 and rect.position.x >= 0, tag + " shrinks to fit")
		bar.size.x = 900
		var drawn := bar.draw_count
		await _frames(2)
		_check(bar.draw_count > drawn, tag + " draws")
	bar.badge_height = 41
	_check(bar.get_minimum_size().y == 41 and bar.content_rect().size.y == 41, "%d height change" % hz)
	bar.swap_confirm_back = true
	bar.ink = Color.WHITE
	bar.family = &"playstation"
	Renderer.clear_cache()
	await _frames(2)
	_check(Renderer.glyph_texture(&"playstation", &"confirm", 82, true).get_image().get_data()
			== Renderer.glyph_texture(&"playstation", &"east", 82).get_image().get_data(), "%d swapped badge" % hz)
	bar.set_prompts([[&"start", ""]])
	_check(bar.preferred_width() == Renderer.glyph_size(&"playstation", &"start", 41).x, "%d glyph only" % hz)
	bar.set_prompts([])
	_check(bar.preferred_width() == 0 and not bar.content_rect().has_area(), "%d empty footer" % hz)
	await _frames(2)
	bar.free()


# Reference footer yellow behind every badge, for eyes rather than assertions.
func _sheet(path: String) -> void:
	var sheet := Image.create_empty(1500, 330, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("ffd401"))
	var y := 20
	for family: StringName in NAMES:
		var x := 20
		for action: StringName in ACTIONS:
			var badge := Renderer.glyph_image(family, action, 80)
			sheet.blend_rect(badge, Rect2i(Vector2i.ZERO, badge.get_size()), Vector2i(x, y))
			x += badge.get_width() + 16
		y += 105
	sheet.save_png(path)
