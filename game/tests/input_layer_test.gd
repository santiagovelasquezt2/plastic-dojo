extends SceneTree
## Test the actual autoload, viewport, InputMap, and match loop. No fake Input singleton.

const Router := preload("res://scripts/input/pad_router.gd")
const MAIN := preload("res://scenes/main.tscn")
const EDITOR := preload("res://scenes/ui/character_editor.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const MODELS := [
	["PS5 Controller", &"playstation", .22],
	["DualShock 4 Wireless Controller", &"playstation", .22],
	["Xbox Series X Controller", &"xbox", .18],
	["Xbox 360 Controller", &"xbox", .18],
	["USB Gamepad", &"generic", .20],
	["Nintendo Switch Pro Controller", &"switch", .20],
]
# Independent oracle for the physical layout.
const BUTTONS := {
	JOY_BUTTON_A: &"jump", JOY_BUTTON_B: &"guard", JOY_BUTTON_X: &"punch", JOY_BUTTON_Y: &"kick",
	JOY_BUTTON_LEFT_SHOULDER: &"firefly", JOY_BUTTON_RIGHT_SHOULDER: &"grab",
	JOY_BUTTON_LEFT_STICK: &"taunt", JOY_BUTTON_RIGHT_STICK: &"heavy",
	JOY_BUTTON_BACK: &"bot_toggle", JOY_BUTTON_START: &"pause",
	JOY_BUTTON_GUIDE: &"guide", JOY_BUTTON_MISC1: &"capture", JOY_BUTTON_TOUCHPAD: &"touchpad",
	JOY_BUTTON_DPAD_UP: &"move_up", JOY_BUTTON_DPAD_DOWN: &"move_down",
	JOY_BUTTON_DPAD_LEFT: &"move_left", JOY_BUTTON_DPAD_RIGHT: &"move_right",
}
const KEYS := [
	{KEY_W: &"jump", KEY_A: &"move_left", KEY_S: &"move_down", KEY_D: &"move_right",
		KEY_SHIFT: &"run", KEY_C: &"heavy_punch", KEY_V: &"heavy_kick", KEY_F: &"punch", KEY_G: &"kick",
		KEY_H: &"grab", KEY_R: &"guard", KEY_T: &"firefly", KEY_E: &"pose", KEY_ESCAPE: &"pause",
		KEY_B: &"bot_toggle", KEY_Q: &"taunt"},
	{KEY_UP: &"jump", KEY_LEFT: &"move_left", KEY_DOWN: &"move_down", KEY_RIGHT: &"move_right",
		KEY_PERIOD: &"run", KEY_N: &"heavy_punch", KEY_M: &"heavy_kick", KEY_J: &"punch", KEY_K: &"kick",
		KEY_L: &"grab", KEY_I: &"guard", KEY_O: &"firefly", KEY_U: &"pose", KEY_P: &"taunt"},
]

var pads: Router
var cases := 0
var last := 0
var failures := 0
var pressed := []
var released := []
var lost := []
var restored := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[INPUT] FAIL ", reason)


func _section(label: String) -> void:
	print("[INPUT] %s %d cases" % [label, cases - last])
	last = cases


func _run() -> void:
	pads = root.get_node("Pads")
	pads.action_pressed.connect(func(seat, action): pressed.append([seat, action]))
	pads.action_released.connect(func(seat, action): released.append([seat, action]))
	pads.seat_disconnected.connect(func(seat): lost.append(seat))
	pads.seat_reconnected.connect(func(seat): restored.append(seat))
	pads.swap_confirm_back = false
	_classification()
	_keyboard()
	_buttons()
	_analog()
	_hotplug()
	_settings()
	await _menus()
	await _match()
	await _solo()
	await process_frame
	if failures == 0:
		print("[INPUT] PASS %d cases" % cases)
	else:
		printerr("[INPUT] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


func _classification() -> void:
	var names := {
		&"playstation": ["DualSense", "DualSense Edge Wireless Controller", "Dual Sense", "DUALSHOCK 4",
			"PS5 Controller", "PS4 Controller", "Sony DualShock3", "DualShock 4 Wireless Controller",
			"Sony Interactive Entertainment DualSense Wireless Controller", "Sony console Controller",
			"console Controller", "PS4-Controller", "the publisher console Controller",
			"Sony Interactive Entertainment DualSense Edge", "dual_shock 3"],
		&"xbox": ["Xbox", "Xbox Wireless Controller", "Xbox Series X Controller", "Xbox One S",
			"Microsoft X-Box 360 pad", "Controller (XBOX 360 For Windows)", "Controller (Xbox One For Windows)",
			"Xbox Elite Wireless Controller Series 2", "Xbox Series S", "Xbox 360 Wireless Receiver",
			"Xbox One Controller", "XInput Gamepad", "Microsoft X-Box One Elite pad", "X360"],
		&"switch": ["Nintendo Switch Pro Controller", "Joy-Con (L)", "Joy-Con (R)", "Switch Pro Controller"],
		&"generic": ["", "Wireless Controller", "USB Gamepad", "Logitech F310", "8BitDo", "HID-compliant game controller"],
	}
	for family in names:
		for label in names[family]:
			_check(Router.classify(label) == family, "classify " + label)
	for pid in [0x0ce6, 0x0df2, 0x05c4, 0x09cc, 0x0ba0, 0x0268]:
		_check(Router.classify("Wireless Controller", "", 0x054c, pid) == &"playstation", "Sony PID %x" % pid)
		var guid := "030000004c050000%02x%02x000000010000" % [pid & 255, pid >> 8]
		_check(Router.classify("", guid) == &"playstation", "SDL Sony GUID " + guid)
	for pid in [0x028e, 0x02d1, 0x02e0, 0x0b13]:
		_check(Router.classify("Wireless Controller", "", 0x045e, pid) == &"xbox", "Microsoft PID %x" % pid)
	_check(Router.classify("", "050000005E040000130B000000050000") == &"xbox", "BT GUID")
	_check(Router.classify("", "03000000-4c05-0000-e60c-000000010000") == &"playstation", "hyphenated GUID")
	_check(Router.classify("Controller", "__XINPUT_DEVICE__") == &"xbox", "XInput GUID")
	_check(Router.classify("", "ZZZZ00004c050000e60c000000010000") == &"generic", "bad GUID")
	_check(Router.classify("Controller", "", 0x057e, 0) == &"switch", "Nintendo VID")
	_check(Router.classify("Controller", "", 0x054c, 0xffff) == &"generic", "unknown Sony device")
	_check(Router.classify("Wireless Controller", "", "054c", "0ce6") == &"playstation", "hex Sony IDs")
	_check(Router.classify("", "", "0x045e", "0x028e") == &"xbox", "hex Microsoft IDs")
	_check(Router.classify("Sony Interactive Entertainment Wireless Controller") == &"playstation", "DS4 raw name")
	_check(Router.classify("Microsoft Wireless Controller") == &"xbox", "Xbox raw name")
	_section("classification")


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _state(seat: int, action: StringName, down: bool) -> bool:
	var id := "p%d_%s" % [seat + 1, action]
	return InputMap.has_action(id) and Input.is_action_pressed(id) == down and pads.is_pressed(seat, action) == down


func _keyboard() -> void:
	for seat in 2:
		_check(pads.device_kind(seat) == &"keyboard" and pads.seat_device(seat) == -1, "keyboard fallback")
		for key in KEYS[seat]:
			var action: StringName = KEYS[seat][key]
			pressed.clear()
			released.clear()
			_key(key, true)
			_check(_state(seat, action, true) and pressed.has([seat, action]), "key down " + action)
			_check(not pads.is_pressed(1 - seat, action), "key ownership " + action)
			_key(key, true)
			_check(pressed.count([seat, action]) == 1, "held key repeats " + action)
			if action == &"jump":
				_check(pads.get_aim(seat) == Vector2(0, 1) and _state(seat, &"move_up", true), "jump also aims up")
			_key(key, false)
			_check(_state(seat, action, false) and released.has([seat, action]), "key up " + action)
	_key(KEY_A, true)
	_key(KEY_RIGHT, true)
	_check(pads.get_move(0) == Vector2.LEFT and pads.get_move(1) == Vector2.RIGHT, "keyboard split")
	_check(not pads.running(0, -1) and not pads.running(1, 1), "keyboard walk")
	_key(KEY_SHIFT, true)
	_check(pads.running(0, -1) and not pads.running(1, 1), "only Shift")
	_key(KEY_PERIOD, true)
	_check(pads.running(0, -1) and pads.running(1, 1), "both running")
	for key in [KEY_SHIFT, KEY_PERIOD, KEY_A, KEY_RIGHT]:
		_key(key, false)
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_DOWN
	shortcut.pressed = true
	root.push_input(shortcut)
	_check(pads.get_move(1) == Vector2.ZERO, "forwarded shortcut cannot stick")
	_section("keyboard")


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _buttons() -> void:
	for model in MODELS:
		var id := 6
		pads.simulate_connect(id, model[0])
		for button in BUTTONS:
			var action: StringName = BUTTONS[button]
			var label: String = model[0] + " " + action
			pressed.clear()
			released.clear()
			pads.simulate_button(id, button, true)
			_check(pads.device_kind(0) == model[1] and _state(0, action, true), label + " down")
			_check(pressed.has([0, action]) and not pads.is_pressed(1, action), label + " ownership")
			pads.simulate_button(id, button, true)
			_check(pressed.count([0, action]) == 1 and _state(0, action, true), label + " hold")
			pads.simulate_button(id, button, false)
			_check(_state(0, action, false) and released.count([0, action]) == 1, label + " up")
			pads.simulate_button(id, button, true)
			pads.simulate_disconnect(id)
			_check(_state(0, action, false) and released.count([0, action]) == 2, label + " unplug")
			_check(not Input.is_joy_button_pressed(id, button), label + " engine cache")
			if button in [JOY_BUTTON_A, JOY_BUTTON_B]:
				_check(not Input.is_action_pressed("ui_accept") and not Input.is_action_pressed("ui_cancel"), label + " UI released")
			pads.simulate_connect(id, model[0])
			_check(_state(0, action, false) and pads.seat_device(0) == id, label + " replug")
			pads.simulate_button(id, button, false)
		pads.simulate_disconnect(id)
		pads.leave(0)
	_section("button edges, holds and unplug")


func _stick(id: int, right: bool, v: Vector2) -> void:
	pads.simulate_motion(id, JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X, v.x)
	pads.simulate_motion(id, JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y, -v.y)


func _analog() -> void:
	for model in MODELS:
		pads.simulate_connect(5, model[0])
		pads.join(5)
		var inner: float = model[2]
		for degrees in range(0, 361, 5):
			var direction := Vector2.from_angle(deg_to_rad(degrees))
			for radius in [0.0, .12, inner - .001, inner, inner + .001, .4, .77, .85, .949, .95, 1.0]:
				var ratio := clampf((radius - inner) / (.95 - inner), 0, 1)
				var label := "%s %d deg %.3f" % [model[0], degrees, radius]
				_stick(5, false, direction * radius)
				_stick(5, true, direction * radius)
				var move := pads.get_move(0)
				var aim := pads.get_sweep(0)
				_check(move.distance_to(direction * pow(ratio, 1.5)) < .00001, label + " move")
				_check(aim.distance_to(direction * pow(ratio, 1.05)) < .00001, label + " sweep")
				# Reference cards: "AIM with the left stick". The right one aims alone.
				_check(pads.get_aim(0).distance_to(move) < .00001, label + " left aims first")
				_stick(5, false, Vector2.ZERO)
				_check(pads.get_aim(0).distance_to(aim) < .00001, label + " right aims alone")
		_stick(5, true, Vector2.ZERO)
		for x in [-1.0, -.851, -.85, -.5, 0, .5, .85, .851, 1.0]:
			_stick(5, false, Vector2(x, 0))
			_check(pads.running(0, pads.get_move(0).x) == (absf(x) > .85), "raw run %.3f" % x)
			_check(pads.get_aim(0) == pads.get_move(0), "left aim fallback")
		pads.simulate_button(5, JOY_BUTTON_DPAD_LEFT, true)
		_check(pads.get_move(0) == Vector2.ZERO and not pads.is_pressed(0, &"move_left"), "opposing d-pad")
		_stick(5, false, Vector2(.17, 0))
		_check(pads.get_move(0) == Vector2.LEFT and pads.running(0, -1), "centre drift cannot slow d-pad")
		_stick(5, false, Vector2(0, 1))
		_check(pads.get_move(0).is_equal_approx(Vector2(-1, 1).normalized()), "d-pad plus stick diagonal")
		pads.simulate_button(5, JOY_BUTTON_DPAD_LEFT, false)
		_check(_state(0, &"move_up", true) and _state(0, &"aim_up", true), "positive Y")
		_stick(5, true, Vector2.RIGHT)
		# "AIM with the left stick" (cards rACwTMDssIE 0:33, 0:55; n7a2gDxcmUo 22:17, 37:01):
		# the right one steers on its own but does not re-aim.
		_check(_state(0, &"move_up", true) and _state(0, &"aim_up", true) and _state(0, &"aim_right", false)
				and pads.get_sweep(0).is_equal_approx(Vector2.RIGHT), "independent sticks")
		# Our choice, not a reference fact: the right stick may aim while the left rests.
		_stick(5, false, Vector2.ZERO)
		_check(_state(0, &"move_up", false) and _state(0, &"aim_right", true), "right stick aims alone")
		for axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			for step in [[.49, false], [.5, true], [.9, true], [.49, true], [.351, true], [.35, false], [.4, false]]:
				pads.simulate_motion(5, axis, step[0])
				_check(_state(0, &"pose", step[1]), "trigger %s" % [step])
		pads.simulate_motion(5, JOY_AXIS_TRIGGER_LEFT, .9)
		pads.simulate_motion(5, JOY_AXIS_TRIGGER_RIGHT, .6)
		pads.simulate_motion(5, JOY_AXIS_TRIGGER_LEFT, 0)
		_check(_state(0, &"pose", true), "other trigger still held")
		pads.simulate_disconnect(5)
		_check(_state(0, &"pose", false) and pads.get_move(0) == Vector2.ZERO and pads.get_aim(0) == Vector2.ZERO,
			"unplug analog neutral")
		pads.leave(0)
	_section("radial response, aim, run, d-pad, triggers")


func _hotplug() -> void:
	for count in range(1, 5):
		lost.clear()
		restored.clear()
		for id in count:
			pads.simulate_connect(id, MODELS[id][0], "guid%d" % id)
			pads.simulate_motion(id, JOY_AXIS_LEFT_X, .8)
			_check(pads.seat_device(0) == -1, "stick drift cannot claim")
		for seat in count:
			var id := count - seat - 1
			_tap(id, JOY_BUTTON_X)
			_check(pads.seat_device(seat) == -1, "attack cannot sign up a new controller")
			_tap(id, JOY_BUTTON_START)
			_check(pads.seat_device(seat) == id and pads.join(id) == seat, "reverse press order")
			_check(_state(seat, &"move_right", true), "pre-join axis state")
		for id in count:
			pads.simulate_disconnect(id)
			var seat := count - id - 1
			_check(lost.count(seat) == 1 and pads.seat_device(seat) == -1, "disconnect in reverse")
		for id in count:
			var seat := count - id - 1
			pads.simulate_connect(seat, MODELS[id][0], "guid%d" % id)
			_check(restored.count(seat) == 1 and pads.seat_device(seat) == seat, "reused ID by identity")
			_check(pads.get_move(seat).is_zero_approx(), "no stale axes")
		for seat in count:
			pads.leave(seat)
			pads.simulate_disconnect(seat)
	for id in 5:
		pads.simulate_connect(id, "DualSense", "same", 0, 0, str(id))
		_check(pads.join(id) == (id if id < 4 else -1), "capacity %d" % id)
	_key(KEY_F, true)
	_key(KEY_K, true)
	_check(pads.is_pressed(0, &"punch") and pads.is_pressed(1, &"kick"), "keyboard coexists with four pads")
	pads.simulate_button(0, JOY_BUTTON_X, true)
	pads.simulate_disconnect(0)
	_check(_state(0, &"punch", true), "keyboard still held across pad loss")
	_key(KEY_F, false)
	_key(KEY_K, false)
	pads.simulate_disconnect(1)
	pads.simulate_connect(0, "DualSense", "same", 0, 0, "1")
	pads.simulate_connect(1, "DualSense", "same", 0, 0, "0")
	_check(pads.seat_device(0) == 1 and pads.seat_device(1) == 0, "identical pads swap IDs by serial")
	pads.simulate_disconnect(2)
	pads.simulate_connect(2, "Xbox", "different")
	_check(pads.seat_device(2) == -1, "ID reuse does not steal a seat")
	_tap(2, JOY_BUTTON_START)
	_check(pads.seat_device(2) == 2 and pads.device_kind(2) == &"xbox", "replacement on press")
	for seat in 4:
		pads.leave(seat)
	for id in 5:
		pads.simulate_disconnect(id)
	for id in 2:
		pads.simulate_connect(id, "Generic", "same")
		_check(pads.join(id, 1 - id) == 1 - id, "explicit lobby seat")
	for id in 2:
		pads.simulate_disconnect(id)
	for id in 2:
		pads.simulate_connect(id, "Generic", "same")
		_check(pads.disconnected(0) and pads.disconnected(1), "identical returns wait for a claim")
	for id in 2:
		_check(pads.claim_seat == id, "indistinguishable pads prompt for first matching vacancy")
		_tap(id, JOY_BUTTON_A)
		_check(pads.seat_device(id) == id, "indistinguishable pads claim first matching vacancy on press")
	for id in 2:
		pads.simulate_disconnect(id)
		pads.leave(id)
	_section("seat order and hotplug")


func _settings() -> void:
	var path := OS.get_temp_dir().path_join("pads-test-%d.cfg" % OS.get_process_id())
	pads.simulate_connect(7, "DualSense")
	pads.join(7)
	pads.rumble_enabled = true
	for preset in [&"hit", &"knockdown", &"grab", &"throw", &"victory"]:
		pads.rumble_preset(0, preset)
		_check(Input.get_joy_vibration_strength(7).length() > 0 and Input.get_joy_vibration_duration(7) > 0, preset)
		pads.stop_rumble(0)
		_check(Input.get_joy_vibration_strength(7) == Vector2.ZERO, "stop rumble")
	pads.rumble(0, 2, -.5, .1)
	_check(Input.get_joy_vibration_strength(7) == Vector2.RIGHT, "clamped motors")
	pads.rumble_enabled = false
	pads.rumble_preset(0, &"victory")
	_check(Input.get_joy_vibration_strength(7) == Vector2.ZERO, "rumble disabled")
	pads.swap_confirm_back = true
	_check(pads.save_settings(path) == OK, "save config")
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	pads.load_settings(path)
	_check(pads.swap_confirm_back and not pads.rumble_enabled, "config round trip")
	# Tampered/type-confused/NaN/oversized settings must fall back safely without errors.
	var bad := FileAccess.open(path, FileAccess.WRITE)
	bad.store_string("[input]\noverscan_step=\"bad\"\nswap_confirm_back=\"yes\"\nrumble=123\nrumble_intensity=nan\ndeadzone=[1, 2]\n")
	bad.close()
	pads.load_settings(path)
	_check(pads.overscan == 2 and not pads.swap_confirm_back and pads.rumble_enabled
			and is_equal_approx(pads.rumble_intensity, 1.0) and pads.deadzone == 0,
			"corrupt type-confused config falls back safely")
	var huge := FileAccess.open(path, FileAccess.WRITE)
	huge.store_string("[input]\nswap_confirm_back=true\n; " + "x".repeat(Router.SETTINGS_MAX_BYTES + 64) + "\n")
	huge.close()
	pads.load_settings(path)
	_check(not pads.swap_confirm_back, "oversized config rejected safely")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	pads.simulate_disconnect(7)
	pads.leave(0)
	pads.swap_confirm_back = false
	pads.rumble_enabled = true
	_section("settings and rumble commands")


func _menus() -> void:
	var main := MAIN.instantiate()
	root.add_child(main)
	var menu = main.menu
	for model in MODELS:
		pads.simulate_connect(4, model[0])
		for swap in [false, true]:
			pads.swap_confirm_back = swap
			var confirm := JOY_BUTTON_B if swap else JOY_BUTTON_A
			var cancel := JOY_BUTTON_A if swap else JOY_BUTTON_B
			pads.simulate_button(4, confirm, true)
			_check(menu.page == menu.Page.MODE and menu.circle_selects == swap, model[0] + " accept")
			_check(Input.is_action_pressed("ui_accept"), "ui_accept mapping")
			pads.simulate_button(4, confirm, false)
			pads.simulate_button(4, cancel, true)
			_check(menu.page == menu.Page.LEVEL, model[0] + " cancel")
			_check(Input.is_action_pressed("ui_cancel"), "ui_cancel mapping")
			pads.simulate_button(4, cancel, false)
		var start: int = menu.stage_index
		for value in [.6, .75, .99, .46]:
			pads.simulate_motion(4, JOY_AXIS_LEFT_Y, value)
		_check(menu.stage_index == start + 1, "one step per deflection")
		pads.simulate_motion(4, JOY_AXIS_LEFT_Y, .1)
		pads.simulate_motion(4, JOY_AXIS_LEFT_Y, -.6)
		_check(menu.stage_index == start, "reverse navigation")
		pads.simulate_disconnect(4)
		pads.leave(0)
	main.free()
	pads.swap_confirm_back = false
	pads.simulate_connect(4, "Xbox")
	var editor := EDITOR.instantiate()
	editor.save_path = OS.get_temp_dir().path_join("pads-editor-test-%d.cfg" % OS.get_process_id())
	root.add_child(editor)
	_tap(4, JOY_BUTTON_RIGHT_SHOULDER)
	_check(editor.category == 1 and not editor.circle_selects, "editor shoulder")
	_tap(4, JOY_BUTTON_B)
	_check(editor.page == editor.Page.EXIT, "editor back")
	pads.simulate_disconnect(4)
	pads.leave(0)
	editor.free()
	await process_frame
	_section("menus and swapped convention")


func _match() -> void:
	pads.simulate_connect(1, "DualSense", "sony")
	pads.simulate_connect(0, "Xbox", "ms")
	var main := MAIN.instantiate()
	root.add_child(main)
	for i in 3:
		_tap(1, JOY_BUTTON_A)
	await physics_frame
	_check(main.has_node("GladeMatch"), "launch Glade with Cross")
	if not main.has_node("GladeMatch"):
		main.free()
		return
	var arena = main.get_node("GladeMatch")
	_tap(0, JOY_BUTTON_START)
	_tap(0, JOY_BUTTON_Y)
	_tap(1, JOY_BUTTON_X)
	await physics_frame
	_check(arena.fighters[0].action == &"punch" and arena.fighters[1].action == &"kick", "fighter ownership")
	_tap(0, JOY_BUTTON_BACK)
	_check(not arena.bot_enabled, "view never adds a bot")
	pads.simulate_button(1, JOY_BUTTON_RIGHT_STICK, true)
	_tap(1, JOY_BUTTON_BACK)
	pads.simulate_button(1, JOY_BUTTON_RIGHT_STICK, false)
	_check(not arena.bot_enabled, "create disables bot")
	arena._spawn_pair()
	_check(pads.seat_device(0) == 1 and pads.seat_device(1) == 0, "respawn retains seats")
	for tick in 32:
		await physics_frame
	pads.simulate_button(1, JOY_BUTTON_RIGHT_STICK, true)
	_tap(1, JOY_BUTTON_B)
	pads.simulate_button(1, JOY_BUTTON_RIGHT_STICK, false)
	pads.simulate_button(0, JOY_BUTTON_RIGHT_STICK, true)
	_tap(0, JOY_BUTTON_X)
	pads.simulate_button(0, JOY_BUTTON_RIGHT_STICK, false)
	await physics_frame
	_check(arena.fighters[0].action == &"slam" and arena.fighters[1].action == &"heavy_punch", "modified attacks")
	arena._spawn_pair()
	pads.simulate_button(0, JOY_BUTTON_B, true)
	pads.simulate_button(1, JOY_BUTTON_B, true)
	await physics_frame
	_check(arena.fighters[0]._hold, "guard held")
	var time: float = arena.mode.remaining
	pads.simulate_disconnect(1)
	_check(not paused and not arena.fighters[0]._hold, "unplug clears hold without pausing")
	_check(arena.fighters[1]._hold, "other guard preserved")
	pads.simulate_button(0, JOY_BUTTON_B, false)
	await physics_frame
	_check(not arena.fighters[1]._hold, "release reaches the other fighter")
	pads.simulate_disconnect(0)
	pads.simulate_connect(1, "Xbox", "ms")
	_check(not paused and pads.seat_device(1) == 1, "first pad returns")
	pads.simulate_connect(0, "DualSense", "sony")
	_check(not paused and pads.seat_device(0) == 0, "last pad returns")
	await physics_frame
	await physics_frame
	_check(arena.mode.remaining < time and not pads.is_pressed(0, &"guard"), "clock runs on with neutral controls")
	_tap(1, JOY_BUTTON_START)
	_check(paused, "Menu pauses")
	pads.simulate_disconnect(0)
	pads.simulate_connect(2, "DualSense", "sony")
	_check(paused, "manual pause survives reconnect")
	_tap(2, JOY_BUTTON_START)
	_check(not paused, "Options resumes")
	_tap(2, JOY_BUTTON_START)
	_tap(2, JOY_BUTTON_B)
	await process_frame
	await process_frame
	_check(not paused and main.menu.visible and not main.has_node("GladeMatch"), "pause then back to menu")
	_check(pads.seat_device(0) == 2 and pads.seat_device(1) == 1, "menu retains seats")
	main._start_match("Glade", "King of the Hill", false, 60, 0, false)
	await physics_frame
	arena = main.get_node("GladeMatch")
	_check(pads.seat_device(0) == 2 and pads.seat_device(1) == 1, "rematch retains seats")
	_stick(1, true, Vector2.RIGHT)
	pads.simulate_motion(1, JOY_AXIS_TRIGGER_RIGHT, .8)
	await physics_frame
	_check(arena.fighters[1].free_pose and not arena.fighters[0].free_pose, "P2 pose only")
	pads.simulate_motion(1, JOY_AXIS_TRIGGER_RIGHT, .3)
	await physics_frame
	_check(not arena.fighters[1].free_pose, "pose release")
	pads.simulate_disconnect(1)
	pads.simulate_connect(1, "Replacement", "new")
	_tap(1, JOY_BUTTON_START)
	_check(not paused and pads.seat_device(1) == 1 and not arena.bot_enabled,
			"replacement takes the lost seat and its Start cannot pause")
	pads.simulate_disconnect(1)
	pads.simulate_disconnect(2)
	pads.simulate_connect(3, "Other", "spare")
	_tap(3, JOY_BUTTON_B)
	_check(not paused and not main.menu.visible, "a spare pad's Circle does nothing with both pads missing")
	main.free()
	_check(not paused, "scene teardown leaves nothing paused")
	pads.simulate_disconnect(3)
	pads.leave(0)
	pads.leave(1)
	pads.simulate_connect(2, "DualSense")
	main = MAIN.instantiate()
	root.add_child(main)
	main.bot_seats.clear()
	main._start_match("Glade", "Capture the Fish", false, 60, 0, false)
	_tap(2, JOY_BUTTON_START)
	_check(pads.seat_device(0) == 2 and not main.get_node("GladeMatch").bot_enabled, "human duel before Create")
	_tap(2, JOY_BUTTON_BACK)
	await physics_frame
	_check(not main.get_node("GladeMatch").bot_enabled, "Create cannot toggle bot in Capture the Fish")
	main.free()
	pads.simulate_disconnect(2)
	pads.leave(0)
	_section("live match, pause and rematch")


func _solo() -> void:
	pads.simulate_connect(4, "DualShock 4")
	pads.swap_confirm_back = true
	var solo := SOLO.instantiate()
	root.add_child(solo)
	_tap(4, JOY_BUTTON_B)
	_check(solo.tutorial != null, "swapped tutorial entry")
	if solo.tutorial:
		_tap(4, JOY_BUTTON_B)
		_check(not solo.tutorial.arena.frozen, "swapped card accept")
		var powers := {JOY_BUTTON_LEFT_SHOULDER: &"lightning_ball", JOY_BUTTON_LEFT_STICK: &"firefly",
			JOY_BUTTON_RIGHT_STICK: &"slam", JOY_BUTTON_DPAD_DOWN: &"meditate"}
		for button in powers:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			event.device = 4
			event.pressed = true
			_check(solo.tutorial.arena.command(event) == powers[button], "solo powers")
		_tap(4, JOY_BUTTON_START)
		_check(paused, "pause solo")
		_tap(4, JOY_BUTTON_A)
		_check(not paused and solo.menu.visible, "swapped back from solo")
	solo.free()
	await process_frame
	pads.simulate_disconnect(4)
	pads.leave(0)
	pads.swap_confirm_back = false
	_section("solo")
