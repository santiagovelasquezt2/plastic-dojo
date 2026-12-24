extends SceneTree
## UI-1 / UI-2 regression test:
## - Verifies every literal UI atlas source Rect2 lies within its PNG texture.
## - Verifies Challenges highlight rect in options.png is opaque hot-pink.
## - Verifies 9-row Challenges cursor navigation, easing, locked-row deny,
##   hold-to-repeat on game timers, and single owner device gating.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const SoloHud := preload("res://scripts/challenges/solo_hud.gd")
const CombatHud := preload("res://scripts/ui/combat_hud.gd")
const Router := preload("res://scripts/input/pad_router.gd")

const UI_SCRIPTS := [
	"res://scripts/ui/combat_hud.gd",
	"res://scripts/challenges/solo_hud.gd",
	"res://scripts/ui/controller_panel.gd",
	"res://scripts/ui/controller_menu.gd",
	"res://scripts/ui/mode_level_select.gd",
	"res://scripts/ui/quick_match.gd",
	"res://scripts/ui/select_character.gd",
	"res://scripts/ui/character_editor.gd",
]

var cases := 0
var failures := 0
var rate := 60


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[UI_ATLAS] FAIL %d Hz %s" % [rate, msg])


func _run() -> void:
	rate = roundi(1.0 / root.get_process_delta_time()) if Engine.physics_ticks_per_second <= 0 else Engine.physics_ticks_per_second
	_audit_atlas_rects()
	_audit_highlight_pixels()
	await _test_challenges_nav()
	if failures == 0:
		print("[UI_ATLAS] PASS %d cases (%d Hz)" % [cases, rate])
	else:
		printerr("[UI_ATLAS] FAIL %d of %d (%d Hz)" % [failures, cases, rate])
	quit(int(failures > 0))


func _rect_inside(rect: Rect2, tex_size: Vector2, label: String) -> void:
	var ok := rect.size.x > 0 and rect.size.y > 0 \
		and rect.position.x >= 0 and rect.position.y >= 0 \
		and rect.end.x <= tex_size.x and rect.end.y <= tex_size.y
	_check(ok, "%s %s outside %s" % [label, rect, tex_size])


func _parse_preloads(text: String) -> Dictionary:
	var out := {}
	var re := RegEx.new()
	re.compile("const\\s+(\\w+)\\s*:=\\s*preload\\(\"(res://scenes/ui/[^\"]+\\.png)\"\\)")
	for m in re.search_all(text):
		out[m.get_string(1)] = m.get_string(2)
	return out


func _parse_rect_consts(text: String) -> Dictionary:
	var out := {}
	var re := RegEx.new()
	re.compile("const\\s+(\\w+)\\s*:=\\s*Rect2\\(\\s*([0-9.\\-]+)\\s*,\\s*([0-9.\\-]+)\\s*,\\s*([0-9.\\-]+)\\s*,\\s*([0-9.\\-]+)\\s*\\)")
	for m in re.search_all(text):
		out[m.get_string(1)] = Rect2(
			m.get_string(2).to_float(), m.get_string(3).to_float(),
			m.get_string(4).to_float(), m.get_string(5).to_float())
	return out


func _audit_atlas_rects() -> void:
	var tex_sizes := {}
	var texts := {}
	var consts := {}
	var rects := {}
	for path in UI_SCRIPTS:
		var f := FileAccess.open(path, FileAccess.READ)
		_check(f != null, "open " + path)
		if f == null:
			continue
		var txt := f.get_as_text()
		texts[path] = txt
		var pmap := _parse_preloads(txt)
		consts[path] = pmap
		rects[path] = _parse_rect_consts(txt)
		for tex_path in pmap.values():
			if not tex_sizes.has(tex_path):
				var tex: Texture2D = load(tex_path)
				_check(tex != null, "load " + tex_path)
				if tex:
					tex_sizes[tex_path] = tex.get_size()
	# Merge inherited constants.
	var solo_path := "res://scripts/challenges/solo_hud.gd"
	var combat_path := "res://scripts/ui/combat_hud.gd"
	consts[solo_path] = consts[combat_path].merged(consts[solo_path], true)
	var menu_path := "res://scripts/ui/controller_menu.gd"
	var panel_path := "res://scripts/ui/controller_panel.gd"
	consts[menu_path] = consts[panel_path].merged(consts[menu_path], true)

	var re_region := RegEx.new()
	re_region.compile("draw_texture_rect_region\\((\\w+),\\s*Rect2\\([^)]*\\),\\s*Rect2\\(\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+)\\)")
	var re_region_const := RegEx.new()
	re_region_const.compile("draw_texture_rect_region\\((\\w+),\\s*Rect2\\([^)]*\\),\\s*([A-Z_]+)\\)")
	var re_stamp := RegEx.new()
	re_stamp.compile("_stamp\\((\\w+),\\s*Rect2\\(\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+)\\)")
	var re_stamp_const := RegEx.new()
	re_stamp_const.compile("_stamp\\((\\w+),\\s*([A-Z_]+)[,\\)]")
	var re_sc_stamp := RegEx.new()
	re_sc_stamp.compile("_stamp\\(Rect2\\(\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+),\\s*([0-9.\\-]+)\\)")

	var checked := 0
	for path in UI_SCRIPTS:
		var pmap: Dictionary = consts[path]
		var rmap: Dictionary = rects[path]
		var lines := (texts[path] as String).split("\n")
		for idx in lines.size():
			var line := lines[idx].strip_edges()
			if line.begins_with("#"):
				continue
			for m in re_region.search_all(line):
				var tex_key := m.get_string(1)
				if pmap.has(tex_key):
					var tp: String = pmap[tex_key]
					var r := Rect2(m.get_string(2).to_float(), m.get_string(3).to_float(),
						m.get_string(4).to_float(), m.get_string(5).to_float())
					_rect_inside(r, tex_sizes[tp], "%s:%d %s" % [path, idx + 1, tp])
					checked += 1
			for m in re_region_const.search_all(line):
				var tex_key := m.get_string(1)
				var rkey := m.get_string(2)
				if pmap.has(tex_key) and rmap.has(rkey):
					var tp: String = pmap[tex_key]
					_rect_inside(rmap[rkey], tex_sizes[tp], "%s:%d %s.%s" % [path, idx + 1, tp, rkey])
					checked += 1
			for m in re_stamp.search_all(line):
				var tex_key := m.get_string(1)
				if pmap.has(tex_key):
					var tp: String = pmap[tex_key]
					var r := Rect2(m.get_string(2).to_float(), m.get_string(3).to_float(),
						m.get_string(4).to_float(), m.get_string(5).to_float())
					_rect_inside(r, tex_sizes[tp], "%s:%d %s" % [path, idx + 1, tp])
					checked += 1
			for m in re_stamp_const.search_all(line):
				var tex_key := m.get_string(1)
				var rkey := m.get_string(2)
				if pmap.has(tex_key) and rmap.has(rkey):
					var tp: String = pmap[tex_key]
					_rect_inside(rmap[rkey], tex_sizes[tp], "%s:%d %s.%s" % [path, idx + 1, tp, rkey])
					checked += 1
			if path == "res://scripts/ui/select_character.gd":
				for m in re_sc_stamp.search_all(line):
					var tp: String = pmap["STAMPS"]
					var r := Rect2(m.get_string(1).to_float(), m.get_string(2).to_float(),
						m.get_string(3).to_float(), m.get_string(4).to_float())
					_rect_inside(r, tex_sizes[tp], "%s:%d %s" % [path, idx + 1, tp])
					checked += 1
	# Also verify CombatHud banner rects against TYPE (start.png).
	var start_size: Vector2 = CombatHud.TYPE.get_size()
	for banner in CombatHud.BANNERS:
		_rect_inside(CombatHud.BANNERS[banner], start_size, "combat_hud.BANNERS[%s]" % banner)
		checked += 1
	_check(checked >= 20, "audited %d atlas rects" % checked)


func _audit_highlight_pixels() -> void:
	var options_tex: Texture2D = SoloHud.OPTIONS
	var rect: Rect2 = SoloHud.HIGHLIGHT
	_rect_inside(rect, options_tex.get_size(), "solo_hud.HIGHLIGHT")
	var img := options_tex.get_image()
	if img == null or img.is_empty():
		var loaded := Image.load_from_file(ProjectSettings.globalize_path("res://scenes/ui/options.png"))
		img = loaded
	_check(img != null and not img.is_empty(), "options.png pixels loaded")
	if img == null or img.is_empty():
		return
	var crop := img.get_region(Rect2i(Vector2i(rect.position), Vector2i(rect.size)))
	var sum_r := 0.0
	var sum_g := 0.0
	var sum_b := 0.0
	var sum_a := 0.0
	var n := crop.get_width() * crop.get_height()
	for y in crop.get_height():
		for x in crop.get_width():
			var c := crop.get_pixel(x, y)
			sum_r += c.r
			sum_g += c.g
			sum_b += c.b
			sum_a += c.a
	_check(sum_a / n > 0.9, "HIGHLIGHT mean alpha %.3f" % (sum_a / n))
	_check(sum_r / n > 0.8 and sum_b / n > 0.4 and sum_g / n < 0.35,
		"HIGHLIGHT magenta avg (%.2f, %.2f, %.2f)" % [sum_r / n, sum_g / n, sum_b / n])


func _push_key(key: Key, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.keycode = key
	ev.pressed = pressed
	root.push_input(ev)


func _test_challenges_nav() -> void:
	var pads: Router = root.get_node("Pads")
	for seat in 4:
		pads.leave(seat)
	pads.simulate_connect(0, "DualSense", "ui-atlas-p1")
	pads.simulate_connect(1, "Xbox Controller", "ui-atlas-p2")
	pads.join(0, 0)
	pads.join(1, 1)

	var solo := SOLO.instantiate()
	root.add_child(solo)
	await process_frame
	_check(solo.menu.menu and solo.menu.visible, "Challenges menu opened")
	_check(solo.menu.selection == 0 and is_equal_approx(solo.menu._bar_row, 0.0), "starts on Tutorial")
	_check(solo.menu.ROWS.size() == 9, "all 9 reference rows listed")

	# Non-owner pad cannot move the cursor or accept.
	pads.simulate_button(1, JOY_BUTTON_DPAD_DOWN, true)
	pads.simulate_button(1, JOY_BUTTON_DPAD_DOWN, false)
	_check(solo.menu.selection == 0, "non-owner pad ignored on Challenges down")
	pads.simulate_button(1, JOY_BUTTON_A, true)
	pads.simulate_button(1, JOY_BUTTON_A, false)
	_check(solo.menu.visible and solo.tutorial == null, "non-owner pad ignored on Challenges accept")

	# Walk all 9 rows down without skipping Capture the Fish (3) or rows 5..8.
	for expected in range(1, 9):
		_push_key(KEY_DOWN, true)
		_push_key(KEY_DOWN, false)
		_check(solo.menu.selection == expected, "down lands on row %d (got %d)" % [expected, solo.menu.selection])
	_push_key(KEY_DOWN, true)
	_push_key(KEY_DOWN, false)
	_check(solo.menu.selection == 0, "down wraps 8 -> 0")
	_push_key(KEY_UP, true)
	_push_key(KEY_UP, false)
	_check(solo.menu.selection == 8, "up wraps 0 -> 8")

	# Locked/unimplemented row (3 = Capture the Fish) does not launch.
	solo.menu.selection = 3
	_push_key(KEY_ENTER, true)
	_push_key(KEY_ENTER, false)
	_check(solo.menu.visible and solo.mode == -1, "locked row 3 stays on menu")

	# Highlight easing (~80 ms to settle).
	solo.menu.selection = 0
	solo.menu._bar_row = 0.0
	solo.menu.selection = 4
	solo.menu._process(0.02)
	_check(solo.menu._bar_row > 0.0 and solo.menu._bar_row < 4.0, "bar eases mid-flight %.2f" % solo.menu._bar_row)
	for _i in 6:
		solo.menu._process(0.025)
	_check(absf(solo.menu._bar_row - 4.0) < 0.05, "bar settles near target %.2f" % solo.menu._bar_row)

	# Hold-to-repeat uses game timers (~0.45 s delay, then ~0.11 s interval).
	solo.menu.selection = 0
	_push_key(KEY_DOWN, true)
	_check(solo.menu.selection == 1, "initial down press steps once")
	for _i in ceili(0.30 * rate):
		await physics_frame
	_check(solo.menu.selection == 1, "no repeat before delay (row %d)" % solo.menu.selection)
	for _i in ceili(0.35 * rate):
		await physics_frame
	_check(solo.menu.selection >= 2, "hold repeats after delay (row %d)" % solo.menu.selection)
	var after_hold: int = solo.menu.selection
	_push_key(KEY_DOWN, false)
	for _i in ceili(0.25 * rate):
		await physics_frame
	_check(solo.menu.selection == after_hold, "repeat stops on release")

	solo.free()
	await process_frame
	pads.leave(0)
	pads.leave(1)
	pads.simulate_disconnect(0)
	pads.simulate_disconnect(1)
