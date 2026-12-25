extends SceneTree
## Boots the real main scene and reaches Credits through the title menu.

const MAIN := preload("res://scenes/main.tscn")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
# A script error stops the test coroutine but not the SceneTree. Never hang.
const TIMEOUT_MSEC := 18000

var _checks := 0
var _failures := 0
var _started := 0
var pads: Node
var host: Node
var front: Front
var path := OS.get_temp_dir().path_join("credits-wiring-%d.cfg" % OS.get_process_id())


func _initialize() -> void:
	_started = Time.get_ticks_msec()
	_run.call_deferred()


func _process(_frame_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > TIMEOUT_MSEC:
		printerr("[CREDITS_WIRING] FAIL timed out; see the first SCRIPT ERROR above")
		quit(1)
	return false


func _expect(value: bool, reason: String) -> void:
	_checks += 1
	if not value:
		printerr("[CREDITS_WIRING] FAIL ", reason)
		_failures += 1


func _tap(button: JoyButton, id := 0) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _open_from_main_menu() -> void:
	var title := front.title
	title.cursor = 0
	_tap(JOY_BUTTON_DPAD_UP) # wraps to OPTIONS
	_expect(title.cursor == Front.Title.Item.OPTIONS, "cursor on OPTIONS")
	_tap(JOY_BUTTON_A)
	_expect(title.settings.visible and not front.credits.visible, "Options panel opens")
	_tap(JOY_BUTTON_DPAD_UP) # wraps to the last row
	_expect(title.settings.cursor == title.settings.Row.CREDITS, "Credits is the last row")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_expect(not front.credits.visible, "left and right do not open Credits")
	_tap(JOY_BUTTON_A)


func _expect_open() -> void:
	_expect(front.credits.is_visible_in_tree(), "Credits opens")
	_expect(not front.title.visible, "cover hidden under Credits")


func _expect_returned(reason: String) -> void:
	var title := front.title
	_expect(not front.credits.visible, reason + ": Credits closed")
	_expect(title.visible and not title.waiting and title.settings.visible
			and title.settings.cursor == title.settings.Row.CREDITS, reason + ": back on the Credits row")
	_tap(JOY_BUTTON_B)
	_expect(not title.settings.visible and title.visible and not title.waiting,
			reason + ": back to the main menu")


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	print("[CREDITS_WIRING] %d Hz" % rate)
	pads.simulate_connect(0, "DualSense")
	pads.simulate_connect(1, "DualSense")
	host = MAIN.instantiate()
	root.add_child(host)
	# Headless runs skip the graphical front end. Start it as a windowed boot does.
	host.begin_title()
	front = host.front
	front.title.settings.settings_path = path
	await _frames(2)
	_expect(front.title.visible and front.title.waiting, "boots to the title")
	_expect(not front.credits.visible, "Credits starts hidden")
	_tap(JOY_BUTTON_A)
	_expect(not front.title.waiting, "host claims the menu")
	var overscan: int = pads.overscan

	_open_from_main_menu()
	_expect_open()
	_expect(front.credits.music == host.music, "uses the host music director")
	_expect(host.music.current_cue == &"menu", "menu music continues")
	var scale: Vector2 = front.credits.get_global_transform().get_scale()
	_expect(scale.is_equal_approx(Front.Title.Prompts.TV.factor(overscan)), "safe area applied once")
	await _frames(rate / 2)
	_expect(front.credits.scroll > 0 and front.credits.scroll < 60, "roll moves at normal speed")
	_tap(JOY_BUTTON_B, 1)
	_expect(front.credits.visible, "a guest pad cannot close the owner's screen")
	_tap(JOY_BUTTON_B)
	_expect_returned("Circle")
	_expect(host.music.current_cue == &"menu", "menu music after return")

	_open_from_main_menu()
	_expect_open()
	_expect(front.credits.scroll == 0, "reopens from the start")
	_key(KEY_ESCAPE)
	_expect_returned("Esc")

	_open_from_main_menu()
	front.credits.scroll = front.credits.scroll_length - 1
	await _frames(rate / 4)
	_expect_returned("end of roll")
	_expect(not host.menu.visible and not host.has_node("GladeMatch"), "no other screen was started")

	host.queue_free()
	for id in 2:
		pads.leave(id)
		pads.simulate_disconnect(id)
	DirAccess.remove_absolute(path)
	await process_frame
	if _failures == 0:
		print("[CREDITS_WIRING] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)
