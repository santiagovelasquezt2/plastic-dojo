extends SceneTree
## Exercise real viewport input dispatch. No keyboard, mouse, UI methods or
## synthetic action shortcuts are used to navigate the screens.
const MAIN := preload("res://scenes/main.tscn")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
const TV := preload("res://scripts/ui/tv_layout.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const OUT := "res://../compare/controllers/couch_"
const SCREENS := [Vector2(1280, 720), Vector2(1920, 1080), Vector2(3840, 2160),
		Vector2(1728, 1080), Vector2(2520, 1080)]
const MODELS := ["DualSense Wireless Controller", "Xbox Wireless Controller"]
const DOWN := JOY_BUTTON_DPAD_DOWN
const UP := JOY_BUTTON_DPAD_UP
const RIGHT := JOY_BUTTON_DPAD_RIGHT
const LEFT := JOY_BUTTON_DPAD_LEFT
const OKAY := JOY_BUTTON_A
const BACK := JOY_BUTTON_B
const START := JOY_BUTTON_START
const QUICK := JOY_BUTTON_RIGHT_SHOULDER # R1 on the Multiplayer page
var cases := 0
var failures := 0
var pads: Prompts.Router
var host: Node
var title: Front.Title
var id := 0
var scratch := DirAccess.create_temp("dojo-couch-")
var path := scratch.get_current_dir().path_join("input.cfg")
var review := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures < 30:
			printerr("[COUCH] FAIL ", what)


func _tap(button: JoyButton, device := id) -> void:
	pads.simulate_button(device, button, true)
	pads.simulate_button(device, button, false)


func _stick(axis: JoyAxis, value: float) -> void:
	pads.simulate_motion(id, axis, value)
	pads.simulate_motion(id, axis, 0)


func _shot(label: String) -> void:
	if not review:
		return
	for frame in 3:
		await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(OUT + label + ".png") == OK, label)


func _parity() -> void:
	# Same draw and render settings as tools/render_match_4p.gd.
	root.get_node("Pads").overscan = 0
	var arena := preload("res://scenes/matches/glade_match.tscn").instantiate()
	root.add_child(arena)
	for frame in 12:
		await RenderingServer.frame_post_draw
	var observed := root.get_texture().get_image()
	var expected := Image.load_from_file("res://../compare/controllers/couch_glade_2p_main.png")
	observed.convert(Image.FORMAT_RGB8)
	expected.convert(Image.FORMAT_RGB8)
	_check(observed.get_data() == expected.get_data(), "Glade opening at zero overscan")
	if failures:
		var observed_path := OS.get_temp_dir().path_join("couch-glade-observed.png")
		observed.save_png(observed_path)
		print("[COUCH] Mismatch frame ", observed_path, " camera ", arena.camera.global_position)
	arena.free()
	if not failures:
		print("[COUCH] PASS 1 cases")
	quit(int(failures > 0))


func _run() -> void:
	if "--parity" in OS.get_cmdline_user_args():
		await _parity()
		return
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	pads.match_hints = false
	pads.overscan = 2
	review = "--review" in OS.get_cmdline_user_args()
	_check(not Front.fullscreen([], false), "desktop window")
	for detected in [false, true]:
		_check(Front.fullscreen(["--couch"], detected), "couch fullscreen")
		_check(not Front.fullscreen(["--couch", "--windowed"], detected), "windowed override")
	_check(Front.fullscreen([], true), "automatic fullscreen")
	for family in 2:
		id = 3 if family == 0 else 1
		var guest := 0
		pads.simulate_connect(guest, MODELS[1 - family])
		pads.simulate_connect(id, MODELS[family])
		if review:
			change_scene_to_packed(MAIN)
			await scene_changed
			host = current_scene
			_check(host.front != null, "graphical launch")
		else:
			host = MAIN.instantiate()
			root.add_child(host)
			host.begin_title()
		title = host.front.title
		title.settings.settings_path = path
		title.quick.settings_path = path
		await process_frame
		_check(title.visible and title.waiting and not host.menu.visible, "title")
		_tap(DOWN, guest)
		_check(title.waiting and pads.seat_device(0) == -1, "no implicit seat")
		if not family:
			await _shot("title")
		_tap(START if family == 0 else OKAY)
		_check(host.front.menu_owner == 0 and pads.seat_device(0) == id, "first Start or confirm")
		_check(not title.waiting and title.cursor == 0, "default MULTIPLAYER")
		_tap(DOWN, guest)
		_check(title.cursor == 0 and pads.seat_device(1) == -1, "only host navigates")
		if not family:
			await _shot("main_menu")
		# The Main Menu is the 5 console lines; Quick Match is R1 on Multiplayer.
		_tap(OKAY)
		_check(host.menu.visible and not title.visible, "multiplayer page")
		_tap(QUICK)
		_check(title.quick.visible and title.quick.count == 1 and title.quick.stage == -1, "open quick")
		if not family:
			await _shot("quick_match")
		_tap(RIGHT)
		_tap(DOWN)
		_tap(RIGHT)
		_check(title.quick.count == 2 and title.quick.difficulty == 2, "edit quick")
		await _shot("quick_match_ps5" if not family else "quick_match_xbox")
		_tap(BACK)
		_check(not title.quick.visible and host.menu.visible and not title.visible, "cancel quick to Multiplayer")
		_tap(BACK)
		_check(title.visible and not host.menu.visible and title.cursor == 0, "Back to Main Menu")
		if review:
			if not family:
				# Players/lobby lives inside Multiplayer now.
				_tap(OKAY) # MULTIPLAYER
				_check(host.menu.visible and not title.visible, "multiplayer menu")
				_tap(JOY_BUTTON_Y) # Players preset
				await _shot("lobby_botfill")
				_tap(JOY_BUTTON_Y)
				_tap(BACK) # Done returns to Multiplayer; Back to the Main Menu
				_tap(UP) # wraps to OPTIONS
				_tap(OKAY)
				for i in 4:
					_tap(DOWN)
				_tap(OKAY)
				await _shot("safe_area_pattern")
		else:
			await _walk(guest)
		host.free()
		for seat in 4:
			pads.leave(seat)
		pads.simulate_disconnect(guest)
		pads.simulate_disconnect(id)
		await process_frame
	for suffix in ["", ".editor"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	if failures == 0:
		print("[COUCH] PASS %d cases" % cases)
	else:
		printerr("[COUCH] FAIL %d of %d" % [failures, cases])
	quit(int(failures > 0))


func _walk(guest: int) -> void:
	var menu = host.menu
	var panel = menu.controllers
	# Main Menu has only the 5 console items. Players lobby lives inside
	# Multiplayer (MULTIPLAYER -> Y/preset).
	_stick(JOY_AXIS_LEFT_Y, .9)
	_check(title.cursor == 1, "stick to CHALLENGES")
	_stick(JOY_AXIS_LEFT_Y, -1.0)
	_check(title.cursor == 0, "stick back to MULTIPLAYER")
	_tap(OKAY)
	_check(menu.visible and not title.visible, "multiplayer menu open")
	_tap(JOY_BUTTON_Y)
	_check(panel.players and panel.cursor == 1 and not pads.auto_join, "CPU lobby")
	_tap(START, guest)
	_check(pads.seat_device(1) == guest and panel.players, "Start replaces CPU")
	_tap(BACK, guest)
	_check(pads.seat_device(1) < 0, "leave to CPU")
	_tap(BACK, guest)
	_check(panel.players and panel.owner_seat == 0, "spectator cannot dismiss lobby")
	_tap(JOY_BUTTON_Y)
	# In the console flow, Players lobby is inside Multiplayer; Done returns to the
	# Multiplayer (Level) page, not the title.
	_check(menu.visible and not panel.visible and menu.page == menu.Page.LEVEL, "Done")

	_tap(DOWN)
	_tap(OKAY)
	_check(menu.page == menu.Page.MODE, "mode")
	_tap(DOWN)
	_tap(OKAY)
	_check(menu.page == menu.Page.SETTINGS, "rules")
	_tap(RIGHT)
	_check(menu.team, "team toggle")
	_tap(BACK)
	_tap(BACK)
	_tap(JOY_BUTTON_X)
	_check(panel.visible and not panel.players, "Options")
	_tap(UP)
	_tap(UP)
	_tap(OKAY)
	_check(panel.settings.visible and panel.settings.controls, "controls")
	_tap(RIGHT)
	_check(panel.settings._page == 1, "moves")
	_tap(BACK)
	_tap(BACK)
	_tap(BACK)
	_check(title.visible, "back from mode select")
	_tap(DOWN)
	_tap(OKAY)
	var solo := host.get_node_or_null("SoloChallenges")
	_check(solo != null and solo.menu.visible, "challenge list")
	if solo:
		_safe_root(solo.menu)
		_tap(OKAY)
		_check(solo.tutorial != null and solo.tutorial.arena.frozen, "lesson")
		_safe_root(solo.tutorial.arena.hud)
		_tap(OKAY)
		_check(not solo.tutorial.arena.frozen, "dismiss lesson")
		_tap(START)
		_check(paused, "pause tutorial")
		_tap(BACK)
		_check(not paused and solo.menu.visible, "exit tutorial")
		for row in [1, 2, 4]:
			_tap(DOWN)
			if row == 4:
				# Row 3 (Capture the Fish) is listed greyed; verify it does not launch.
				_check(solo.menu.selection == 3, "cursor visits locked row 3")
				_tap(OKAY)
				_check(not solo.active and solo.menu.visible, "locked row 3 stays on menu")
				_tap(DOWN)
			_tap(OKAY)
			_check(solo.active and solo.mode == row, "start challenge %d" % row)
			solo.seconds_left = .001
			await physics_frame
			await physics_frame
			_check(solo.arena.hud.results, "timed results")
			_safe_root(solo.arena.hud)
			_tap(OKAY)
			_check(solo.menu.visible, "challenge results exit")
		_tap(BACK)
		await process_frame
	_check(title.visible, "return from solo")
	# CHALLENGES (1) -> TUTORIAL (2) -> CHARACTER EDITOR (3)
	_tap(DOWN)
	_tap(DOWN)
	_tap(OKAY)
	var editor := host.get_node_or_null("CharacterEditor")
	_check(editor != null and editor.page == editor.Page.SLOTS, "slots")
	if editor:
		_safe_root(editor)
		_safe_root(editor.get_node("Dialog"))
		editor.save_path = path + ".editor"
		for slot in 5:
			_tap(DOWN)
			var selected: int = editor.slot
			_tap(OKAY)
			if editor.page == editor.Page.SLOTS:
				_tap(OKAY)
			_check(editor.page == editor.Page.PARTS, "open slot")
			_tap(JOY_BUTTON_RIGHT_SHOULDER)
			_tap(RIGHT)
			_tap(OKAY)
			_tap(JOY_BUTTON_X)
			_check(editor.page == editor.Page.REWARDS, "rewards")
			_tap(BACK)
			_tap(BACK)
			_check(editor.page == editor.Page.EXIT, "exit dialog")
			_tap(UP)
			_tap(OKAY)
			_check(editor.page == editor.Page.PARTS, "cancel exit")
			_tap(BACK)
			_tap(OKAY)
			var cfg := ConfigFile.new()
			_check(editor.page == editor.Page.SLOTS and cfg.load(editor.save_path) == OK and
					cfg.has_section_key("custom", str(selected)), "save without text")
		_tap(BACK)
		await process_frame
	_check(title.visible, "return from editor")
	_tap(DOWN)
	_tap(OKAY)
	_check(title.settings.visible and not title.settings.controls, "settings")
	for i in 4:
		_tap(DOWN)
	_tap(OKAY)
	_check(title.settings.pattern, "adjust screen")
	for step in 5:
		_stick(JOY_AXIS_LEFT_X, .85)
		var value := (3 + step) % 5
		_check(pads.overscan == value, "live margin")
		pads.overscan = 0
		pads.load_settings(path)
		_check(pads.overscan == value, "persist margin")
		_geometry(value)
	_tap(OKAY)
	_tap(DOWN)
	_tap(RIGHT)
	_check(pads.match_hints, "enable match hints from title settings")
	_tap(BACK)
	_tap(DOWN) # OPTIONS wraps to MULTIPLAYER
	_check(title.cursor == Front.Title.Item.MULTIPLAYER, "wrap to MULTIPLAYER")
	_tap(OKAY)
	_tap(QUICK)
	_check(title.quick.visible, "Quick Match from Multiplayer")
	_tap(OKAY)
	var arena := host.get_node_or_null("GladeMatch")
	_check(arena != null, "Quick Match plays on confirm")
	if arena:
		pads.match_hints = false
		pads.load_settings(path)
		_check(pads.match_hints, "Quick Match keeps controller preferences")
		_tap(START)
		_check(paused, "manual pause")
		# Pause menu is 4 console items (Resume, Controls, Record, End Session).
		# Controls (index 1) opens the controller settings panel.
		_tap(DOWN)
		_tap(OKAY)
		_check(arena.hud.controller.settings.visible, "settings from pause")
		_safe_root(arena.hud.controller)
		_safe_root(arena.hud.controller.settings)
		arena.hud.controller.settings.settings_path = path
		_tap(UP)
		_tap(UP)
		_tap(OKAY)
		_check(not pads.match_hints, "disable match hints from pause")
		_tap(BACK)
		_tap(START)
		_check(not paused, "resume")
		pads.simulate_disconnect(id)
		_check(paused and arena.hud.controller.missing == 0, "disconnect card")
		pads.simulate_connect(id, MODELS[0 if id == 3 else 1])
		_check(not paused and pads.seat_device(0) == id, "automatic pad return")
		arena.mode.remaining = .001
		for tick in Engine.physics_ticks_per_second * 2:
			await physics_frame
			if arena.hud.result >= 0:
				break
		_check(arena.hud.result >= 0 and arena.hud.controller.visible, "result options")
		_safe_root(arena.hud.controller)
		_tap(JOY_BUTTON_Y)
		_check(arena.hud.controller.details, "score details")
		_tap(BACK)
		_stick(JOY_AXIS_LEFT_Y, 1.0)
		_check(arena.hud.controller.cursor == 1, "choose menu")
		_tap(OKAY)
		await process_frame
		await process_frame
		_check(title.visible and not host.has_node("GladeMatch"), "back to menu")
	_tap(BACK)
	_check(title.waiting and pads.seat_device(0) < 0, "release title ownership")


func _safe_root(control: Control) -> void:
	var original := pads.overscan
	for step in TV.MARGINS.size():
		pads.overscan = step
		var actual := control.get_global_transform() * Rect2(Vector2.ZERO, control.size)
		var viewport := root.get_visible_rect().size
		_check(actual.position.is_equal_approx(viewport * TV.MARGINS[step]) and
				actual.size.is_equal_approx(viewport * TV.factor(step)), "live safe area " + str(control.get_path()))
	pads.overscan = original


func _geometry(step: int) -> void:
	var hud: Control = load("res://scenes/ui/combat_hud.tscn").instantiate()
	root.add_child(hud)
	for i in 4:
		hud.set_marker(i + 1, Vector2(-400, -200))
	hud._layout_markers()
	var scale := TV.factor(step).x
	_check(TV.BODY * 1.5 * scale >= 28, "body at 1080p")
	_check(TV.PROMPT_TEXT * 1.5 * scale >= 32, "prompts at 1080p")
	var rects := [hud.footer_bounds(&"join", Vector2(252, 667), true),
			hud.footer_bounds(&"results", Vector2(717, 633)),
			Rect2(584, 658, 112, 32), Rect2(584, 14, 112, 32),
			Rect2(0, 0, 1280, 720), Rect2(50, 59, 1180, 602), Rect2(241, 652, 798, 57),
			Rect2(532, 582, 216, 63), Rect2(182, 90, 916, 540), Rect2(112, 64, 1056, 592),
			Rect2(280, 152, 720, 434), Rect2(374, 42, 532, 632), Rect2(268, 90, 744, 540)]
	for i in 4:
		rects.append(Rect2(hud.POINTERS[i] - 30, 0, 250, 106))
		rects.append(Rect2(hud._marker_layout[i + 1] - Vector2(15, 12), Vector2(30, 24)))
		var column: int = hud.POINTERS[i] + 110
		rects.append(hud.footer_bounds(&"combat", Vector2(column, 628), false, i))
		rects.append(hud.footer_bounds(&"join", Vector2(column, 604), false, i))
		var lobby := Vector2(185 + 303 * i, 503)
		rects.append(Rect2(lobby.x - 125, 147, 250, 412))
		rects.append(TV.prompt_rect(pads.prompt_kind, Prompts.row(pads, &"slot", i), lobby, 216))
		rects.append(TV.prompt_rect(pads.prompt_kind, Prompts.row(pads, &"select", i),
				Vector2(261 + 252 * i, 561), 210))
	# Check the off-centre anchors as well as the editor and lobby's
	# centred footer. Test each row with the active pad family's glyphs.
	var anchors := {&"select": Vector2(886, 674), &"main": Vector2(723, 674),
			&"controls": Vector2(640, 610), &"settings": Vector2(740, 610),
			&"identify": Vector2(740, 610), &"pause": Vector2(734, 547),
			&"disconnect": Vector2(724, 590), &"ok": Vector2(816, 591),
			&"players": Vector2(780, 674), &"again": Vector2(640, 680),
			&"lesson": Vector2(626, 630), &"quick": Vector2(640, 618)}
	for screen in Prompts.ROWS:
		var anchor: Vector2 = anchors.get(screen, Vector2(640, 674))
		var rect := TV.prompt_rect(pads.prompt_kind, Prompts.row(pads, screen), anchor, 1160)
		_check(roundi(rect.size.y * .66) * 1.5 * scale >= 32, "prompt size " + screen)
		rects.append(rect)
	for screen in SCREENS:
		var fit := minf(screen.x / TV.BASE.x, screen.y / TV.BASE.y)
		var origin: Vector2 = (screen - TV.BASE * fit) * .5
		var safe := Rect2(screen * TV.MARGINS[step], screen * scale).grow(.01)
		for control in [title, title.quick, title.settings, host.menu, host.menu.controllers, hud]:
			var bounds: Rect2 = control.get_global_transform() * Rect2(Vector2.ZERO, control.size)
			var pixels: Vector2 = TV.BASE * fit / root.get_visible_rect().size
			_check(safe.encloses(Rect2(origin + bounds.position * pixels, bounds.size * pixels)), "safe UI root")
			_check(bounds.size.is_equal_approx(root.get_visible_rect().size * scale), "single margin")
		for rect in rects:
			var box := Rect2(origin + (TV.BASE * TV.MARGINS[step] + rect.position * scale) * fit,
					rect.size * fit * scale)
			_check(safe.encloses(box), "safe rect %s at %s" % [rect, screen])
	hud.free()
