extends SceneTree

const Glyphs := preload("res://scripts/input/pad_glyphs.gd")
const BUTTONS := [
	&"south", &"east", &"west", &"north", &"l1", &"r1", &"l2", &"r2", &"l3", &"r3",
	&"start", &"select", &"dpad", &"dpad_up", &"dpad_down", &"dpad_left", &"dpad_right",
	&"stick_left", &"stick_right", &"stick_left_rotate", &"stick_right_rotate",
]
const DIRECTIONS := ["D-pad", "D-pad Up", "D-pad Down", "D-pad Left", "D-pad Right",
	"Left stick", "Right stick", "Rotate left stick", "Rotate right stick"]
const LABELS := {
	&"playstation": ["Cross", "Circle", "Square", "Triangle", "L1", "R1", "L2", "R2",
		"L3", "R3", "Options", "Create"] + DIRECTIONS,
	&"xbox": ["A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "Menu", "View"] + DIRECTIONS,
	&"generic": ["Button 1", "Button 2", "Button 3", "Button 4", "Button 5", "Button 6",
		"Button 7", "Button 8", "Button 11", "Button 12", "Button 10", "Button 9"] + DIRECTIONS,
	&"keyboard": ["W", "R", "F", "G", "T", "H", "E", "E", "Shift", "C/V", "Esc", "B",
		"Arrows", "Up", "Down", "Left", "Right", "WASD", "Arrows", "WASD", "A/D"],
}
const GAMEPLAY := {
	&"jump": &"south", &"punch": &"west", &"kick": &"north", &"grab": &"r1",
	&"guard": &"east", &"firefly": &"l1", &"pose": &"l2", &"pause": &"start",
	&"aim": &"stick_right", &"move": &"stick_left",
}
const ALIASES := {&"throw": &"punch", &"block": &"guard", &"slam": &"guard", &"chi": &"firefly"}
const HELP := ["Kick", "Punch/Throw", "Block/Slam", "Jump", "Swing weapon or object",
	"Move/Aim", "Pick Up/Grab/Drop", "Free Pose", "Firefly/Chi", "Pause/Options"]
const SIZES := [24, 33, 48, 72, 96]
const CENTERS := [52, 150, 290, 489, 743]
# Approximate hue angles for south, east, west and north, in degrees.
const FACE_HUES := {&"playstation": [190, 352, 314, 141], &"xbox": [99, 4, 204, 49]}
var cases := 0
var failures := 0
var drawn := 0
var bounds: Array[Rect2] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[GLYPHS] FAIL ", reason)


func _run() -> void:
	_check(Glyphs.BUTTONS == BUTTONS and Glyphs.KINDS == LABELS.keys(), "sheet coverage")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(2176, 2688)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	root.add_child(viewport)
	for kind: StringName in LABELS:
		_mappings(kind)
		_controls(kind)
		var buttons := BUTTONS.duplicate()
		if kind == &"keyboard":
			buttons.append_array([&"enter", &"esc", &"staff"])
		drawn = 0
		bounds.clear()
		var canvas := Node2D.new()
		canvas.draw.connect(_draw_checks.bind(canvas, kind, buttons), CONNECT_ONE_SHOT)
		viewport.add_child(canvas)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		# CanvasItem.draw also runs with the dummy rendering server.
		await process_frame
		await process_frame
		_check(drawn == buttons.size() * SIZES.size(), "%s draw callback coverage" % kind)
		if DisplayServer.get_name() != "headless":
			_check_pixels(viewport.get_texture().get_image(), kind)
		canvas.free()
	viewport.free()
	if not failures:
		print("[GLYPHS] PASS %d cases" % cases)
	quit(1 if failures else 0)


func _mappings(kind: StringName) -> void:
	var reverse := {}
	for i in BUTTONS.size():
		var button: StringName = BUTTONS[i]
		var name := Glyphs.label(kind, button)
		_check(not name.is_empty() and name == LABELS[kind][i], "%s %s label %s" % [kind, button, name])
		if kind != &"keyboard":
			_check(not reverse.has(name), "%s ambiguous button %s" % [kind, name])
			reverse[name] = button
	var seen := {}
	for action: StringName in GAMEPLAY:
		var button := Glyphs.action_button(kind, action)
		var name := Glyphs.label(kind, button)
		_check(button == GAMEPLAY[action], "%s %s maps to %s" % [kind, action, button])
		_check(not seen.has(name), "%s duplicated gameplay glyph %s" % [kind, name])
		seen[name] = action
		if kind != &"keyboard":
			_check(reverse.get(name) == button, "%s %s round trip" % [kind, action])
	for alias: StringName in ALIASES:
		_check(Glyphs.action_button(kind, alias) == GAMEPLAY[ALIASES[alias]], "%s %s" % [kind, alias])
	var confirm := Glyphs.action_button(kind, &"confirm")
	var cancel := Glyphs.action_button(kind, &"cancel")
	_check(confirm != cancel, "%s menu actions must be distinct" % kind)
	if kind == &"keyboard":
		_check(Glyphs.label(kind, confirm) == "Enter" and Glyphs.label(kind, cancel) == "Esc", "menu keys")
	else:
		_check(confirm == GAMEPLAY.jump and cancel == GAMEPLAY.guard, "%s south confirm, east cancel" % kind)
	_check(Glyphs.action_button(kind, &"unknown") == &"", "unknown action")


func _controls(kind: StringName) -> void:
	var rows := Glyphs.controls_text(kind)
	var expected := [&"north", &"west", &"east", &"south", &"stick_right", &"stick_left",
		&"r1", &"l2", &"l1", &"start"]
	if kind == &"keyboard":
		expected[4] = &"staff"
	_check(rows.size() == HELP.size(), "%s help row count" % kind)
	for i in HELP.size():
		var description: String = HELP[i]
		if i == 4 and kind == &"keyboard":
			description = "Swing staff"
		if i == 7 and kind != &"keyboard":
			description += " (or %s)" % Glyphs.label(kind, &"r2")
		_check(rows[i] == [expected[i], description], "%s help row %d" % [kind, i])


func _draw_checks(canvas: Node2D, kind: StringName, buttons: Array) -> void:
	for i in buttons.size():
		var button: StringName = buttons[i]
		for j in SIZES.size():
			var size: float = SIZES[j]
			var center := Vector2(CENTERS[j], 56 + 112 * i)
			var tint := Color(0.7, 0.85, 1, 0.6) if j == 1 else Color.WHITE
			Glyphs.draw(canvas, kind, button, center, size, tint)
			drawn += 1
			var width := Glyphs.glyph_width(kind, button, size)
			var rect := Rect2(Vector2.ZERO, Vector2(width, size))
			rect.position = center - rect.size * 0.5
			_check(width >= size and width <= size * 3, "%s %s at %d px" % [kind, button, size])
			bounds.append(rect)
	var footer := [[Glyphs.action_button(kind, &"confirm"), "Select"],
			[Glyphs.action_button(kind, &"cancel"), "Back"]]
	var origin := Vector2(920, 32)
	_check(Glyphs.prompt_row(canvas, kind, [], origin, 36) == Rect2(origin, Vector2.ZERO), "empty row")
	for items in [footer, [[&"l1", "Previous"], [&"r1", "Next"]], [[&"start", ""]]]:
		for size: int in SIZES:
			var measured := Glyphs.prompt_row(null, kind, items, Vector2.ZERO, size)
			var row := Glyphs.prompt_row(canvas, kind, items, origin, size)
			_check(row.position == origin and row.size.is_equal_approx(measured.size), "%s measured origin" % kind)
			_check(row.size.y == size and row.end.x <= 2160, "%s row fit at %d" % [kind, size])
			var content := 0.0
			for item in items:
				content += Glyphs.prompt_row(null, kind, [item], Vector2.ZERO, size).size.x
			if items.size() == 1:
				_check(is_equal_approx(row.size.x, Glyphs.glyph_width(kind, &"start", size)), "no trailing gap")
			else:
				_check(row.size.x > content and row.size.x < content + size, "positive inter-item gap")
			bounds.append(row)
			origin.y += 112


# Optional GPU readback checks actual ink against predicted positions. Allow
# two pixels for edge antialiasing and baseline rounding at odd sizes.
func _check_pixels(img: Image, kind: StringName) -> void:
	for rect in bounds:
		var region := Rect2i(rect.grow(6))
		var ink := Rect2(img.get_region(region).get_used_rect())
		ink.position += Vector2(region.position)
		_check(rect.grow(2).encloses(ink) and ink.size.x >= 0.9 * rect.size.x
				and ink.size.y >= 0.9 * rect.size.y, "%s ink %s outside %s" % [kind, ink, rect])
	# Distinct names should also give distinct rendered gameplay prompts.
	var seen := []
	for button in GAMEPLAY.values():
		var index := BUTTONS.find(button) * SIZES.size() + SIZES.size() - 1
		var pixels := img.get_region(Rect2i(bounds[index])).get_data()
		_check(not seen.has(pixels), "%s duplicate pixels for %s" % [kind, button])
		seen.append(pixels)
	if FACE_HUES.has(kind):
		for face in 4:
			for j in [0, SIZES.size() - 1]:
				var region := Rect2i(bounds[face * SIZES.size() + j])
				var hue := deg_to_rad(FACE_HUES[kind][face])
				var colored := 0
				for y in range(region.position.y, region.end.y):
					for x in range(region.position.x, region.end.x):
						var c := img.get_pixel(x, y)
						if c.s > 0.45 and c.v > 0.7 and absf(angle_difference(c.h * TAU, hue)) < 0.25:
							colored += 1
				_check(colored > region.get_area() * 0.05, "%s %s color at %d" % [kind, BUTTONS[face], SIZES[j]])
