extends SceneTree

const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Hud := preload("res://scripts/ui/combat_hud.gd")
const MENU_SCENE := preload("res://scenes/ui/mode_level_select.tscn")
const HUD_SCENE := preload("res://scenes/ui/combat_hud.tscn")

var _checks := 0
var _failures := 0
var _selection: Array = []
var _went_back := false


# Record the real draw calls even on the headless renderer.
class PromptHud extends Hud:
	var footers := []

	func _draw() -> void:
		footers.clear()
		super()

	func _footer(screen: StringName, center: Vector2, press := false, seat := -1) -> void:
		footers.append([screen, seat, press])
		super(screen, center, press, seat)


class Seats extends Node:
	var bot_seats := []


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool, reason: String) -> void:
	_checks += 1
	if not value:
		printerr("[UI_HUD] FAIL ", reason)
		_failures += 1


func _run() -> void:
	await _test_menu()
	await _test_hud()
	await _test_overhead_markers()
	await _test_seat_prompts()
	await process_frame
	if _failures == 0:
		print("[UI_HUD] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)


func _press(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _test_menu() -> void:
	var menu: Menu = MENU_SCENE.instantiate()
	root.add_child(menu)
	menu.confirmed.connect(func(stage, mode, team, seconds, limit, damage):
		_selection = [stage, mode, team, seconds, limit, damage])
	menu.back_requested.connect(func(): _went_back = true)
	await process_frame
	_expect(menu.size == root.get_visible_rect().size, "menu fills canvas")
	_expect(Menu.STAGES == ["Whale Restaurant", "Lion Temple", "Glade", "Staring Forest",
			"Village", "City Park", "Windmill", "Ninja Hideout"], "stage order")
	_expect(Menu.MODES == ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"],
			"mode order")
	_press(JOY_BUTTON_DPAD_DOWN)
	_expect(menu.stage_index == 1, "D-pad moves to Lion Temple")
	_press(JOY_BUTTON_DPAD_UP)
	_press(JOY_BUTTON_B)
	_expect(menu.page == Menu.Page.MODE, "Circle selects")
	_press(JOY_BUTTON_A)
	_expect(menu.page == Menu.Page.LEVEL, "Cross backs out")
	menu.circle_selects = false
	_press(JOY_BUTTON_A)
	_expect(menu.page == Menu.Page.MODE, "alternate Cross selects")
	_press(JOY_BUTTON_B)
	menu.circle_selects = true
	var allowed := [[0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 3], [0, 1, 2, 3], [0, 2, 3], [0, 1], [0, 1, 2, 3], [0, 1, 2]]
	for stage in 8:
		_expect(menu.stage_index == stage, "stage navigation")
		menu.accept()
		for mode in allowed[stage]:
			_expect(menu.mode_index == mode, "availability at stage %d" % stage)
			await process_frame
			menu.move_cursor(1)
		_expect(menu.mode_index == 0, "mode wrap")
		menu.back()
		menu.move_cursor(1)
		await process_frame
	_expect(menu.stage_index == 0, "stage wrap")
	menu.move_cursor(-2)
	menu.accept()
	menu.accept()
	menu.change_setting(1)
	menu.move_cursor(2)
	menu.change_setting(1)
	await process_frame
	menu.back()
	_expect(not menu.team and menu.score_limit == 0, "cancel restores settings")
	menu.accept()
	menu.change_setting(1)
	menu.move_cursor(2)
	menu.change_setting(1)
	menu.move_cursor(1)
	menu.change_setting(-1)
	await create_timer(.25).timeout
	menu.accept()
	_expect(_selection == ["Windmill", "Deathmatch", true, 180, 1, true], "accept payload")
	menu.back()
	menu.back()
	_expect(_went_back, "back to parent")
	menu.queue_free()
	await process_frame


func _test_hud() -> void:
	var hud: Hud = HUD_SCENE.instantiate()
	root.add_child(hud)
	await process_frame
	_expect(hud.size == root.get_visible_rect().size, "HUD fills canvas")
	_expect(hud.banner == "Go!" and hud.timer_text() == "02:59", "round start")
	await create_timer(1.04).timeout
	_expect(hud.banner.is_empty(), "start burst clears")
	for player in range(1, 5):
		_expect(Hud.ORBS[player - 1].size() == 5, "five Chi sockets")
		hud.set_health(player, player * .125)
		hud.set_chi(player, player + .25)
		hud.set_score(player, [3, 1, 0, 2][player - 1])
		hud.set_marker(player, Vector2(player * 100, 300))
	hud.set_timer(103)
	await create_timer(.08).timeout
	_expect(hud.timer_text() == "01:43", "timer format")
	_expect(hud.displayed_health[0] < 1 and hud.displayed_health[0] > .125, "animated damage")
	for i in 4:
		_expect(hud.chi[i] == i + 1.25 and hud.health[i] == (i + 1) * .125, "per-player vitals")
	await create_timer(.55).timeout
	_expect(hud.health == hud.displayed_health, "health settled")
	_expect(hud.scores == PackedInt32Array([3, 1, 0, 2]), "scores")
	hud.set_chi(1, -1)
	hud.set_chi(2, 6)
	hud.set_health(3, 2)
	hud.set_health(4, -2)
	hud.set_marker(1, null)
	hud.show_banner("KO")
	hud.set_timer(.1)
	hud.countdown = true
	await create_timer(.25).timeout
	_expect(hud.timer_text() == "00:00" and hud.seconds_left == 0, "timer stops at zero")
	_expect(hud.chi[0] == 0 and hud.chi[1] == 5, "Chi clamps")
	_expect(hud.displayed_health[2] == 1 and hud.health[3] == 0, "health clamps")
	_expect(hud.banner == "KO", "KO event")
	hud.show_banner("FIGHT!")
	hud.timer_at_top = true
	await process_frame
	_expect(hud.banner == "FIGHT!", "round event")
	hud.queue_free()


func _test_overhead_markers() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(Hud.BASE)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(viewport)
	var hud: Hud = HUD_SCENE.instantiate()
	hud.show_start = false
	viewport.add_child(hud)
	for player in range(1, 5):
		hud.set_marker(player, Vector2(player * 200, 300))
	await process_frame
	await process_frame
	_expect(hud._marker_layout.size() == 4, "four overhead triangles")
	var first: Vector2 = hud._marker_layout.get(1, Vector2.ZERO)
	_expect((hud.get_transform() * first).is_equal_approx(Vector2(200, 300)), "triangle tracks its screen position with overscan")
	if DisplayServer.get_name() != "headless":
		# Only the 30 × 24 pointer cell may leave ink in each transparent crop.
		var frame := viewport.get_texture().get_image()
		for player in range(1, 5):
			var crop := frame.get_region(Rect2i(player * 200 - 32, 252, 64, 80))
			var ink := crop.get_used_rect()
			_expect(ink.has_area() and Rect2i(17, 36, 30, 24).encloses(ink),
					"P%d marker stays within the triangle bounds" % player)
	viewport.free()


func _test_seat_prompts() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(Hud.BASE)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var hud := PromptHud.new()
	hud.size = Hud.BASE
	hud.show_start = false
	hud.player_count = 2
	viewport.add_child(hud)
	hud.set_process(false) # Advance the four-second window explicitly.
	var pads := hud.pads
	var saved := pads.match_hints
	pads.match_hints = false
	pads.join_keyboard(0)
	pads.join_keyboard(1)
	await process_frame
	await process_frame
	var graphical := DisplayServer.get_name() != "headless"
	var baseline := viewport.get_texture().get_image() if graphical else null

	var seats := Seats.new()
	hud.add_child(seats)
	hud.controller = Hud.Overlay.new()
	hud.add_child(hud.controller)
	hud.controller.arena = seats
	hud.controller.pause = Hud.Overlay.Pause.new()
	hud.controller.add_child(hud.controller.pause)
	hud.queue_redraw()
	await process_frame
	_expect(hud.footers.is_empty(), "no opening footers for two reserved seats by default")
	if graphical:
		_expect(viewport.get_texture().get_image().get_data() == baseline.get_data(), "default pixels match the HUD without prompts")

	seats.bot_seats = [1]
	hud.queue_redraw()
	await process_frame
	_expect(hud.footers == [[&"join", 1, false]], "opening invite does not enable P1 hints")
	pads.match_hints = true
	await process_frame
	_expect(hud.footers == [[&"combat", 0, false], [&"join", 1, false]], "P1 hints coexist with P2 invite")
	seats.bot_seats.clear()
	hud.queue_redraw()
	await process_frame
	var hints := [[&"combat", 0, false], [&"combat", 1, false]]
	_expect(hud.footers == hints, "opt-in draws Jump and Guard for both players")
	if graphical:
		var frame := viewport.get_texture().get_image()
		for seat in 2:
			var center := hud.get_transform() * Vector2(Hud.POINTERS[seat] + 110, 628)
			_expect(frame.get_pixelv(Vector2i(center)).a > .5, "P%d hint painted" % (seat + 1))
	hud._process(3.99)
	await process_frame
	_expect(hud.footers == hints, "hints last through the opening")
	hud._process(.01)
	await process_frame
	_expect(hud.footers.is_empty(), "hints expire at four seconds")

	seats.bot_seats = [1]
	pads.match_hints = false
	await process_frame
	_expect(hud.footers == [[&"join", 1, false]], "seat invite survives the hint timeout")
	pads.leave(1)
	await process_frame
	_expect(hud.footers == [[&"join", -1, true]], "vacant seat keeps the shared Press to join prompt")
	pads.leave(0)
	pads.match_hints = saved
	viewport.free()
