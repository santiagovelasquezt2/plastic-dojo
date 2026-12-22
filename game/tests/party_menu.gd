extends SceneTree
## godot --headless --path game --fixed-fps 60 --script res://tests/party_menu.gd
## Set DOJO_PARTY_FRAME to a PNG path with a real renderer for a review frame.

class OnePad extends InputManager:
	func _connected_pads() -> Array[int]:
		return [2]

	func _classify_joypad(_id: int) -> String:
		return "xbox"

	func _read_device_serial(_id: int) -> String:
		return "party-pad"

	func update_slot_lightbar(_slot: int, _color: Color, _brightness := 1.0) -> void:
		pass

var main: PlasticDojoMain
var requests: Array = []
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[PARTY] FAIL ", label, " focus=", root.gui_get_focus_owner())


func _tap(code: int, pad := false) -> void:
	for down in [true, false]:
		var event: InputEvent
		if pad:
			event = InputEventJoypadButton.new()
			event.device = 2
			event.button_index = code
		else:
			event = InputEventKey.new()
			event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _click(label: String, x_fraction := 0.5) -> void:
	for button in main.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == label:
			for down in [true, false]:
				var mouse := InputEventMouseButton.new()
				var rect: Rect2 = button.get_global_rect()
				mouse.position = rect.position + rect.size * Vector2(x_fraction, 0.5)
				mouse.button_index = MOUSE_BUTTON_LEFT
				mouse.pressed = down
				root.push_input(mouse, true)
			return
	_check(false, "button missing " + label)


func _frames() -> void:
	for i in 4:
		await process_frame


func _focused(label: String) -> bool:
	var button := root.gui_get_focus_owner() as Button
	return button != null and button.text == label


func _pause_action(label: String, pad: bool) -> void:
	if pad:
		_tap(JOY_BUTTON_START, true)
	else:
		_tap(KEY_ESCAPE)
	await _frames()
	_check(paused and _focused("Resume"), "paused before " + label)
	if pad:
		for step in 6:
			if _focused(label):
				break
			_tap(JOY_BUTTON_DPAD_DOWN, true)
		_check(_focused(label), "pad reaches " + label)
		_tap(JOY_BUTTON_A, true)
	else:
		_click(label)
	await _frames()


func _check_layout() -> void:
	var size := main.title_overlay.size
	var safe := Rect2(size * 0.05, size * 0.9)
	for control in main.title_overlay.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree():
			continue
		if control is Button or control is Label:
			_check(safe.encloses(control.get_global_rect()), "overscan " + control.text)
			if control.get_parent() is Button:
				_check(control.get_parent().get_global_rect().encloses(control.get_global_rect()), "rule fits " + control.text)


func _run() -> void:
	var frame_path := OS.get_environment("DOJO_PARTY_FRAME")
	if not frame_path.is_empty():
		RenderingServer.render_loop_enabled = false
	main = preload("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.sfx_manager.set_muted(true)
	var mgr := main.match_manager
	mgr._input_manager.free()
	var devices := OnePad.new()
	mgr.add_child(devices)
	mgr.configure(main.entities_root, main.camera, main.sfx_manager, devices)
	main.title_overlay.party_requested.connect(func(mode: String, pairs: bool) -> void: requests.append([mode, pairs]))
	await _frames()
	_check_layout()
	for i in 4:
		_tap(JOY_BUTTON_DPAD_DOWN, true)
	_check(_focused("Party Rules"), "D-pad opens fifth item")
	_tap(JOY_BUTTON_A, true)
	await _frames()
	_check(_focused("Deathmatch"), "party menu starts at Deathmatch")
	_check_layout()
	for label in ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]:
		_check(main.title_overlay._party_menu.get_children().any(func(n): return n is Button and n.text == label), label)
	if not frame_path.is_empty():
		RenderingServer.force_draw()
		_check(root.get_texture().get_image().save_png(frame_path) == OK, "save frame")
	_tap(JOY_BUTTON_B, true)
	_check(_focused("Party Rules"), "B returns to party entry")
	_tap(KEY_ENTER)
	_tap(KEY_ESCAPE)
	_check(_focused("Party Rules"), "Esc returns to party entry")
	_click("Party Rules")
	await _frames()
	_click("Back")
	_check(_focused("Party Rules") and requests.is_empty(), "mouse back without starting")
	var modes := ["four_way", "beacon", "kiteball", "ricochet"]
	for i in 4:
		var mode: String = modes[i]
		var pad := i < 2
		var accept: int = JOY_BUTTON_A if pad else KEY_ENTER
		var down: int = JOY_BUTTON_DPAD_DOWN if pad else KEY_DOWN
		if i > 0:
			for step in 4:
				_tap(down, pad)
		_tap(accept, pad)
		await _frames()
		if i == 1 or i == 3:
			for step in 4:
				_tap(down, pad)
			_tap(accept, pad)
			if i == 1:
				_tap(JOY_BUTTON_DPAD_RIGHT, true)
				_check(main.title_overlay.pairing == 1, "pad swaps teammate")
				_tap(JOY_BUTTON_DPAD_RIGHT, true)
				_check(main.title_overlay.pairing == 2, "pad selects P2 teammate")
				_check(main.title_overlay.teams == [0, 0, 1, 1], "preset updates seat colors")
				_tap(JOY_BUTTON_DPAD_RIGHT, true)
				_check(main.title_overlay.teams == [0, 1, 0, 1], "partner wraps to P3")
			await _frames()
			_check_layout()
			if i == 1:
				_check(_focused("Teams (Red vs Blue)     On"), "teams toggle")
				_click("Teams (Red vs Blue)     On", 0.9)
				_check(main.title_overlay.pairing == 1, "right chevron switches partner")
				_click("Teams (Red vs Blue)     On", 0.1)
				_check(main.title_overlay.pairing == 0, "left chevron restores partner")
				_check(_focused("Teams (Red vs Blue)     On"), "chevrons preserve toggle and focus")
				_tap(down, pad)
				_tap(JOY_BUTTON_DPAD_RIGHT, true)
				_tap(accept, pad)
				_check(_focused("P2   Red"), "pad changes P2")
				_check(main.title_overlay.teams == [0, 0, 0, 1] and main.title_overlay.pairing == -1, "uneven roster replaces preset")
				_click("P3   Red")
				_check(main.title_overlay.teams == [0, 0, 1, 1], "mouse changes P3")
				_check(main.title_overlay.pairing == 2, "seat edits restore P2 preset")
				_tap(JOY_BUTTON_DPAD_UP, true)
			for step in (3 if i == 1 else 2):
				_tap(down, pad)
		if i == 2:
			# Exercise the unlocked headgear path without touching the saved profile.
			main.profile.slots[0][0] = 6
			main.profile.selected[2] = 0
			_click("Capture the Fish")
		else:
			for step in i:
				_tap(down, pad)
			_tap(accept, pad)
		await _frames()
		var paired := i == 1 or i == 2
		_check(requests.size() == i + 1 and requests.back() == [mode, paired], "one request for " + mode)
		_check(mgr.state == MatchManager.MatchState.PLAYING and mgr.current_mode == mode, "start " + mode)
		if mgr.state != MatchManager.MatchState.PLAYING:
			break
		_check(mgr.fighters.size() == 4 and mgr.pairs == paired, "rules and roster " + mode)
		_check(is_instance_valid(mgr.rules) == (i != 0) and main.game_hud.visible, "rules loaded " + mode)
		if paired:
			_check(mgr.fighters.map(func(f): return f.team_id) == [0, 0, 1, 1], "custom roster")
			_check(mgr.pairing == 2 and mgr.fighters.map(func(f): return f.player_id) == [0, 1, 2, 3], "same pairing and seats at kickoff")
			var panels: Array = main.game_hud._snapshot.panels
			_check(panels.map(func(p): return p.team) == [0, 0, 1, 1] and panels[1].player_id == 1, "HUD groups by roster")
		if i == 2:
			var head: Node = mgr.fighters[2]._visual_nodes.head
			_check(head.has_node("TeamBand") and head.has_node("ClubTrim"), "team stripe and unlocked hood coexist")
		if pad:
			_check(devices._slots[0].device_id == 2 and mgr.fighters.slice(1).all(func(f): return f.is_ai), "single pad and bots")
		else:
			_check(devices.get_slot_type(0) == "keyboard" and devices._slots[1].device_id == 2, "keyboard plus pad")
		var first_id := mgr.fighters[0].get_instance_id()
		await _pause_action("Restart", pad)
		_check(not paused and mgr.fighters[0].get_instance_id() != first_id, "restart " + mode)
		_check(mgr.current_mode == mode and mgr.pairs == paired, "preserve choice " + mode)
		if paired:
			_check(mgr.fighters[1].is_ally(mgr.fighters[0]), "preserve roster on restart")
		_check(is_instance_valid(mgr.rules) == (i != 0), "restart rules " + mode)
		if paired:
			_check(mgr.fighters[0].is_ally(mgr.fighters[1]), "preserve changed teams")
			mgr.award(mgr.fighters[3], 7)
			var rankings := mgr._build_rankings()
			_check(mgr.fighters[2].score == mgr.fighters[3].score and rankings[0].player_id == 1 and rankings[0].name == "Blue  P3 + P4", "team ledger and winners")
		await _pause_action("Main Menu", pad)
		_check(_focused("Play Match") and mgr.fighters.is_empty(), "clean return from " + mode)
	main.free()
	await process_frame
	print("[PARTY] requests=", requests, " checks=", checks, " failures=", failures)
	quit(int(failures > 0))
