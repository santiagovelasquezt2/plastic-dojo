extends SceneTree
## Multiplayer "Options" card: focus restoration, padless Confirm/Back and
## held-stick repeat. Run with --fixed-fps 60 and 120.

const Menu := preload("res://scripts/ui/controller_menu.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const DELAY := .45
const INTERVAL := .12
var pads: Router
var menu: Menu
var cases := 0
var failures := 0
var path := OS.get_temp_dir().path_join("menu-focus-%d.cfg" % OS.get_process_id())


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[FOCUS] FAIL ", reason)


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	print("[FOCUS] Physics %d Hz" % Engine.physics_ticks_per_second)
	_clear()
	menu = Menu.new()
	root.add_child(menu)
	menu.settings.settings_path = path
	_padless()
	_restore()
	await _repeat()
	await _interrupts()
	await _two_pads()
	await _party()
	menu.free()
	_clear()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if failures == 0:
		print("[FOCUS] PASS %d cases" % cases)
	else:
		printerr("[FOCUS] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _clear() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 4:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event)


func _stick(id: int, value: float) -> void:
	pads.simulate_motion(id, JOY_AXIS_LEFT_Y, value)


func _connect(id: int) -> void:
	pads.simulate_connect(id, ["DualSense", "Xbox Controller"][id])
	_tap(id, JOY_BUTTON_X) # A deliberate press ends the wake-up quarantine.


## Run for a span of game time. Return [time, step] for every cursor change.
func _watch(seconds: float, list: Object = null) -> Array:
	if not list:
		list = menu
	var changes := []
	var last: int = list.cursor
	var time := 0.0
	while time < seconds - .0001:
		await process_frame
		time += root.get_process_delta_time()
		if list.cursor != last:
			changes.append([time, list.cursor - last])
			last = list.cursor
	return changes


func _padless() -> void:
	_check(not pads.has_pads(), "starts with no gamepad")
	for swapped in [false, true]:
		pads.swap_confirm_back = swapped
		var yes := JOY_BUTTON_B if swapped else JOY_BUTTON_A
		var no := JOY_BUTTON_A if swapped else JOY_BUTTON_B
		menu.open()
		_tap(0, JOY_BUTTON_DPAD_UP)
		_tap(0, yes)
		_check(menu.visible and menu.settings.visible and menu.cursor == 5, "padless confirm %s" % swapped)
		_tap(0, no)
		_check(menu.visible and not menu.settings.visible and menu.cursor == 5, "padless back keeps row %s" % swapped)
		_tap(0, no)
		_check(not menu.visible, "padless back closes %s" % swapped)
		# Enter / Escape never swap.
		menu.open()
		_key(KEY_UP)
		_key(KEY_ENTER)
		_check(menu.settings.visible, "Enter confirms %s" % swapped)
		_key(KEY_ESCAPE)
		_key(KEY_ESCAPE)
		_check(not menu.visible, "Escape backs %s" % swapped)
	pads.swap_confirm_back = false
	_check(not pads.has_pads(), "no gamepad was added")


func _restore() -> void:
	for i in 20:
		menu.open()
		_check(menu.visible and menu.cursor == 0 and not menu.settings.visible, "rapid open %d" % i)
		_key(KEY_UP)
		if i % 2:
			_key(KEY_ENTER)
		menu.hide() # The host may close the card with a sub-page still open.
	menu.open()
	_check(menu.cursor == 0 and not menu.settings.visible and not menu.settings.pattern, "no stale sub-page")
	_key(KEY_UP)
	_key(KEY_UP)
	_key(KEY_UP)
	menu.hide()
	menu.show()
	_check(menu.cursor == 3, "hide/show keeps the row")
	menu.hide()


func _repeat() -> void:
	_connect(0)
	menu.open()
	_stick(0, .3)
	_check(menu.cursor == 0 and (await _watch(.7)).is_empty(), "drift never moves")
	_stick(0, 1.0)
	_check(menu.cursor == 1, "edge moves at once")
	var changes := await _watch(1.6)
	var frame := root.get_process_delta_time()
	_check(changes.size() == 10, "repeat count %d" % changes.size())
	for i in changes.size():
		_check(changes[i][1] in [1, -5], "one row per step")
		_check(absf(changes[i][0] - (DELAY + INTERVAL * i)) <= frame + .001,
				"repeat %d at %f" % [i, changes[i][0]])
	# Analog noise above the release point neither adds steps nor lets go.
	menu.open()
	_stick(0, 0.0)
	_stick(0, 1.0)
	for value in [.6, .9, .4, .7, 1.0]:
		_stick(0, value)
	_check(menu.cursor == 1, "jitter adds no step")
	_stick(0, .4)
	_check((await _watch(.5)).size() == 1, "held above release repeats")
	_stick(0, .2)
	_check((await _watch(.7)).is_empty(), "release stops")
	_stick(0, -1.0)
	var row := menu.cursor
	menu._process(5.0)
	_check(menu.cursor == posmod(row - 1, 6), "slow frame steps once")
	_stick(0, 1.0) # Flick across without resting.
	row = menu.cursor
	changes = await _watch(DELAY + .05)
	_check(changes.size() == 1 and menu.cursor == posmod(row + 1, 6), "reversal restarts the delay")
	_stick(0, 0.0)
	# Settings rows use the same throttle.
	menu.open()
	_tap(0, JOY_BUTTON_DPAD_UP)
	_tap(0, JOY_BUTTON_A)
	_stick(0, 1.0)
	changes = await _watch(DELAY + INTERVAL * 2 + .06, menu.settings)
	_check(menu.settings.cursor == 4 and changes.size() == 3, "settings repeat %d" % menu.settings.cursor)
	_stick(0, 0.0)
	menu.hide()


func _interrupts() -> void:
	menu.open()
	_stick(0, -1.0)
	_tap(0, JOY_BUTTON_A) # Row 5, settings, stick still held.
	_check(menu.settings.visible and (await _watch(1.0, menu.settings)).is_empty()
			and menu.settings.cursor == 0, "held stick does not carry into a sub-page")
	_tap(0, JOY_BUTTON_B)
	_check((await _watch(1.0)).is_empty() and menu.cursor == 5, "back restores the row and stays")
	for i in 10:
		menu.hide()
		menu.open()
	_check((await _watch(1.0)).is_empty() and menu.cursor == 0, "rapid open/close with a held stick")
	for cause in ["hide", "focus", "key", "parent", "unplug"]:
		_stick(0, 0.0)
		menu.open()
		_stick(0, 1.0)
		match cause:
			"hide":
				menu.hide()
				menu.show()
			"focus": menu.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"key": _key(KEY_DOWN)
			"parent":
				var card := Control.new()
				root.add_child(card)
				menu.reparent(card)
				_stick(0, 0.0)
				_stick(0, 1.0)
				card.hide()
				card.show()
				menu.reparent(root)
				card.free()
			"unplug": pads.simulate_disconnect(0)
		_check((await _watch(1.0)).is_empty(), "no repeat after " + cause)
	menu.hide()
	_clear()


func _two_pads() -> void:
	_connect(0)
	_connect(1)
	menu.open()
	_stick(0, 1.0)
	_stick(1, 1.0)
	_check(menu.cursor == 2, "two edges, two steps")
	_check((await _watch(DELAY + INTERVAL * 3 + .06)).size() == 4, "two sticks do not double the rate")
	_stick(0, 0.0)
	_check((await _watch(.5)).size() >= 3, "older release keeps the latest repeat")
	_stick(0, 1.0)
	_stick(0, 0.0)
	_check((await _watch(1.0)).is_empty(), "latest release stops with another still held")
	_stick(1, 0.0)
	menu.hide()
	_clear()


func _party() -> void:
	_connect(0)
	_connect(1)
	pads.join(0)
	pads.join(1)
	menu.couch = true
	menu.owner_seat = 0
	menu.open(true)
	_check(menu.cursor == 2, "lobby focus on first CPU seat")
	_stick(0, 1.0)
	_check(menu.cursor == 3, "host moves")
	_stick(1, 1.0) # A guest may not steer, or cancel the host repeat.
	_check((await _watch(DELAY + .05)).size() == 1 and menu.cursor == 2, "host repeat survives guest")
	_stick(0, 0.0)
	_check((await _watch(1.0)).is_empty(), "guest held stick never repeats")
	_stick(1, 0.0)
	menu.hide()
	menu.players = false
	menu.couch = false
	_clear()
