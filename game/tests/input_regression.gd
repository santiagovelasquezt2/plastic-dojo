extends SceneTree
## Run with godot --headless --path game --script res://tests/input_regression.gd

class TestDevices extends InputManager:
	var pads: Array[int] = []
	var serials := {}

	func _connected_pads() -> Array[int]:
		return pads

	func _read_device_serial(id: int) -> String:
		return serials.get(id, "")

	func _classify_joypad(id: int) -> String:
		return "dualsense" if id % 2 else "xbox"

	func update_slot_lightbar(_idx: int, _color: Color, _brightness: float = 1.0) -> void:
		pass

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	var devices := TestDevices.new()
	root.add_child(devices)
	var mgr := MatchManager.new()
	var entities := Node3D.new()
	root.add_child(entities)
	root.add_child(mgr)
	mgr.configure(entities, null, null, devices)
	for count in 5:
		devices.pads.clear()
		for i in count:
			devices.pads.append(i + 1)
		mgr.start_match("local_mp")
		_check(mgr.fighters.size() == clampi(count + 1, 2, 4), "local roster %d" % count)
		_check((devices.get_slot_type(0) == "keyboard") == (count < 4), "keyboard slot %d" % count)
		for i in mgr.fighters.size():
			_check(mgr.fighters[i].is_ai == (count == 0 and i == 1), "bot assignment %d" % count)
		mgr.start_match("four_way")
		_check(mgr.fighters.size() == 4, "full brawl roster")
		for i in 4:
			_check(mgr.fighters[i].is_ai == (i > count), "brawl fills open slots")
		if count == 0:
			devices._on_joy_connection_changed(3, true)
			_check(not mgr.fighters[1].is_ai, "join brawl in progress")
			devices._on_joy_connection_changed(3, false)
			_check(mgr.fighters[1].is_ai, "leave brawl in progress")
		mgr.start_match("deathmatch")
		_check(devices.get_slot_type(0) == ("keyboard" if count == 0 else "dualsense"), "solo P1")
		_check(mgr.fighters[1].is_ai, "solo opponent stays CPU")
		if count >= 2:
			mgr.selecting_pad = count
			mgr.start_match("local_mp")
			_check(mgr.fighters.size() == count, "controllers only %d" % count)
			_check(devices._slots[0].device_id == count, "selecting controller gets P1")
			mgr.selecting_pad = -1

	devices.pads = [5]
	mgr.start_match("drill")
	_check(devices.get_slot_type(0) == "keyboard" and mgr.rules.hint().contains("A or D"), "keyboard starts drill with idle pad")
	mgr.set_ai_difficulty(3)
	_check(mgr.fighters[1].ai_level == 0, "training dummy stays passive")
	mgr.selecting_pad = 5
	mgr.start_match("drill")
	_check(devices._slots[0].device_id == 5 and mgr.rules.hint().contains("Left stick"), "pad starts drill with idle keyboard")
	mgr.start_match("four_way")
	for attempt in 2:
		_check(devices._slots[0].device_id == 5 and devices._keyboard_slot == -1, "one pad owns P1 on start and rematch")
		_check(mgr.fighters.slice(1).all(func(f): return f.is_ai), "three active CPU opponents")
		mgr.restart_match()
	mgr.selecting_pad = -1
	devices.pads = [1, 2, 3, 4]
	devices.serials = {2: "two", 3: "three", 5: "three", 6: "two"}
	mgr.start_match("local_mp")
	devices._on_joy_connection_changed(2, false)
	devices._on_joy_connection_changed(3, false)
	_check(mgr.fighters[1].is_ai and mgr.fighters[2].is_ai, "CPU takeover")
	devices._on_joy_connection_changed(5, true)
	devices._on_joy_connection_changed(6, true)
	_check(devices._slots[2].device_id == 5 and devices._slots[1].device_id == 6, "serial reconnect")
	_check(not mgr.fighters[1].is_ai and not mgr.fighters[2].is_ai, "return control")
	var pad_event := InputEventJoypadButton.new()
	pad_event.device = 5
	pad_event.button_index = JOY_BUTTON_X
	for down in [true, false]:
		pad_event.pressed = down
		devices._input(pad_event)
	devices.poll_inputs(1.0 / 120)
	_check(devices.consume_physics_intent(2).punch_pressed, "short pad tap")
	_check(not devices.consume_physics_intent(2).punch_pressed, "edge consumption")
	_check(not devices.get_intent(1).punch_pressed, "device isolation")
	devices.pads = [1, 2]
	mgr.selecting_pad = 1
	mgr.start_match("local_mp")
	devices._on_joy_connection_changed(2, false)
	devices._on_joy_connection_changed(5, true)
	_check(devices._slots[1].device_id == 5 and not mgr.fighters[1].is_ai, "replacement pad takes active slot")
	mgr.selecting_pad = -1
	devices.pads.clear()
	mgr.start_match("sandbox")
	var key := InputEventKey.new()
	key.keycode = KEY_I
	for down in [true, false]:
		key.pressed = down
		devices._input(key)
	devices.poll_inputs(1.0 / 120)
	var intent := devices.consume_physics_intent(0)
	_check(intent.chi_mod_pressed and intent.chi_mod_released and not intent.chi_mod_held, "short Chi tap")
	mgr.set_paused(true)
	key.pressed = true
	devices._input(key)
	mgr.set_paused(false)
	_check(not devices.get_intent(0).chi_mod_pressed, "discard menu edges")
	_check_chi(mgr)
	mgr.return_to_menu()
	mgr.free()
	entities.free()
	devices.free()

	var main := preload("res://scenes/main.tscn").instantiate() as PlasticDojoMain
	root.add_child(main)
	main.sfx_manager.set_muted(true)
	for i in 5:
		await process_frame
	_check_safe_area(main.title_overlay)
	_pad_tap(JOY_BUTTON_DPAD_DOWN)
	_check(not main.title_overlay._first_button.has_focus(), "D-pad moves focus")
	_pad_tap(JOY_BUTTON_DPAD_UP)
	_check(main.title_overlay._first_button.has_focus(), "D-pad restores focus")
	var controls := main.title_overlay.find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool: return button.text == "Controls"
	)
	controls[0].grab_focus()
	_pad_tap(JOY_BUTTON_A)
	_check(main.title_overlay.selecting_pad == 5, "controller selection on title")
	_check(main.pause_overlay.visible, "Cross/A opens controls")
	for i in 5:
		await process_frame
	_check_safe_area(main.pause_overlay)
	_pad_tap(JOY_BUTTON_B)
	_check(main.title_overlay._first_button.has_focus(), "title focus restored")
	key.keycode = KEY_ENTER
	main.title_overlay._input(key)
	_check(main.title_overlay.selecting_pad == -1, "keyboard selection on title")
	main.start_game_mode("sandbox")
	_key(KEY_ESCAPE, true)
	_check(paused and main.pause_overlay.visible, "pause via Escape")
	_key(KEY_ESCAPE, false)
	for i in 5:
		await process_frame
	_check_safe_area(main.pause_overlay)
	pad_event.button_index = JOY_BUTTON_START
	pad_event.pressed = true
	Input.parse_input_event(pad_event.duplicate())
	Input.flush_buffered_events()
	_check(not paused and not main.pause_overlay.visible, "resume with Start")
	pad_event.pressed = false
	Input.parse_input_event(pad_event)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	_check(not paused, "pause does not repeat on following tick")
	main.free()
	await process_frame
	await process_frame
	print("Input and menu failures = ", failures)
	quit(1 if failures else 0)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad_tap(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 5
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _check_chi(mgr: MatchManager) -> void:
	const DT := 1.0 / 120
	var player := mgr.fighters[0] as RagdollFighter
	var chi := player.chi_system
	_key(KEY_I, true)
	mgr._drive_inputs(DT)
	_check(chi.is_holding_ball(), "hold I charges Lightning Ball")
	_key(KEY_J, true)
	mgr._drive_inputs(DT)
	_check(not chi.is_holding_ball(), "J throws Lightning Ball")
	_key(KEY_J, false)
	_key(KEY_I, false)
	mgr._drive_inputs(DT)
	chi.reset(1)
	_key(KEY_L, true)
	_key(KEY_I, true)
	mgr._drive_inputs(DT)
	_check(chi.is_charging_slam(), "L + I charges Chi Slam")
	_key(KEY_I, false)
	for tick in 20:
		mgr._drive_inputs(DT)
	_check(not chi.is_charging_slam(), "release I to slam")
	_key(KEY_L, false)
	chi.reset(1)
	_key(KEY_K, true)
	_key(KEY_I, true)
	mgr._drive_inputs(DT)
	_check(chi.is_in_firefly(), "hold K and tap I for Firefly")
	_key(KEY_I, false)
	_key(KEY_K, false)


func _check_safe_area(overlay: Control) -> void:
	var safe := Rect2(overlay.size * 0.05, overlay.size * 0.9)
	for child in overlay.find_children("*", "Control", true, false):
		if child.is_visible_in_tree() and (child is Button or child is Label or child is PanelContainer):
			_check(safe.encloses(child.get_global_rect()), "%s %s" % [child, child.get_global_rect()])
