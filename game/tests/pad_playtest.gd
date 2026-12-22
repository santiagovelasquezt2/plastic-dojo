extends SceneTree
## Simulated joypads. Only hardware enumeration, identification and LEDs
## are replaced. Input events, polling, match, menus and physics run normally.
## godot --headless --fixed-fps 60 --script tests/pad_playtest.gd

class Devices extends InputManager:
	var pads: Array[int] = [1, 2, 3]

	func _connected_pads() -> Array[int]:
		return pads

	func _classify_joypad(id: int) -> String:
		return "xbox" if id % 2 else "dualsense"

	func _read_device_serial(id: int) -> String:
		return "pad-%d" % (id % 4)

	func update_slot_lightbar(_idx: int, _color: Color, _brightness := 1.0) -> void:
		pass

	func unplug(id: int) -> void:
		pads.erase(id)
		_on_joy_connection_changed(id, false)

	func plug(id: int) -> void:
		pads.append(id)
		_on_joy_connection_changed(id, true)


var devices := Devices.new()
var main: PlasticDojoMain
var manager: MatchManager
var checks := 0
var failures := 0
var ticks := 0
var slams := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[PAD] FAIL t=%d %s" % [ticks, label])


func _step(count := 1) -> void:
	for i in count:
		await physics_frame
		ticks += 1


func _button(id: int, button: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = id
	ev.button_index = button
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _axis(id: int, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = id
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _key(key: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _run() -> void:
	seed(778)
	main = preload("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.sfx_manager.set_muted(true)
	manager = main.match_manager
	manager._input_manager.free()
	manager.add_child(devices)
	manager.configure(main.entities_root, main.camera, main.sfx_manager, devices)
	await _step(3)
	main.start_game_mode("local_mp")
	await _step(165)
	_check(manager.fighters.size() == 4 and devices.get_slot_type(0) == "keyboard", "mixed roster")
	_key(KEY_D, true)
	_axis(1, JOY_AXIS_LEFT_X, -0.85)
	_axis(2, JOY_AXIS_LEFT_Y, -0.90)
	_button(3, JOY_BUTTON_B, true)
	await _step()
	_check(devices.get_intent(0).move == Vector2.RIGHT, "keyboard isolated")
	_check(devices.get_intent(1).move.x < -0.7 and devices.get_intent(1).move.y == 0, "Xbox X axis")
	_check(devices.get_intent(2).move.y > 0.7 and devices.get_intent(2).move.x == 0, "DualSense Y axis")
	_check(devices.get_intent(3).move == Vector2.ZERO and manager.fighters[3].state == RagdollFighter.FighterState.BLOCKING, "P4 guard")
	_key(KEY_D, false)
	_axis(1, JOY_AXIS_LEFT_X, 0.0)
	_axis(2, JOY_AXIS_LEFT_Y, 0.0)
	_button(3, JOY_BUTTON_B, false)
	await _step()
	for id in [1, 2]:
		await _specials(id)
	await _handoffs()
	await _rebound_roster()
	await _four_pads()
	await _inactive_pad()
	await _brawl_from_title()
	await _drill_reconnect()
	main.show_title_screen()
	await _step(2)
	_check(main.entities_root.get_child_count() == 0, "menu cleanup")
	main.free()
	await process_frame
	print("[PAD] checks=%d ticks=%d failures=%d" % [checks, ticks, failures])
	quit(1 if failures else 0)


func _specials(id: int) -> void:
	manager.restart_match()
	await _step(170)
	var f: RagdollFighter = manager.fighters[id]
	var chi := f.chi_system
	f.sfx_event.connect(func(event, _pos):
		if event == "slam_boom":
			slams += 1
	)
	f.set_chi(3)
	_button(id, JOY_BUTTON_LEFT_SHOULDER, true)
	await _step()
	_check(chi.ball_level == 1 and f.chi == 2, "initial orb")
	await _step(35)
	_check(chi.ball_level == 1, "no early charge")
	await _step(2)
	_check(chi.ball_level == 2 and f.chi == 1, "300 ms charge")
	_button(id, JOY_BUTTON_LEFT_SHOULDER, false)
	await _step(45)
	_check(chi.is_holding_ball() and chi.ball_level == 2 and f.chi == 1, "released charge holds without drain")
	var ball := chi.active_ball
	_axis(id, JOY_AXIS_LEFT_Y, -1.0)
	_button(id, JOY_BUTTON_X, true)
	_button(id, JOY_BUTTON_X, false)
	await _step()
	_check(is_instance_valid(ball) and ball.owner_fighter == f and ball.linear_velocity.y > 12, "short attack tap throws upward")
	_check(not chi.is_holding_ball() and f.state != RagdollFighter.FighterState.ATTACKING, "one press, one action")
	_axis(id, JOY_AXIS_LEFT_Y, 0.0)
	_button(id, JOY_BUTTON_B, true)
	_button(id, JOY_BUTTON_LEFT_SHOULDER, true)
	await _step(24)
	_check(chi.is_charging_slam() and f.chi == 0, "charge slam costs one")
	var before := slams
	_button(id, JOY_BUTTON_LEFT_SHOULDER, false)
	await _step(2)
	_check(slams == before + 1 and not chi.is_charging_slam(), "release triggers one slam")
	_button(id, JOY_BUTTON_B, false)
	_button(id, JOY_BUTTON_LEFT_SHOULDER, true)
	await _step(4)
	_check(not chi.is_holding_ball(), "insufficient energy")
	_button(id, JOY_BUTTON_LEFT_SHOULDER, false)
	await _step()
	f.health = 45
	f.set_chi(2)
	_button(id, JOY_BUTTON_RIGHT_STICK, true)
	await _step(50)
	_check(f.health == 45 and f.chi == 2, "meditation startup")
	await _step(65)
	_check(f.health > 45 and is_equal_approx(f.health - 45, (2 - f.chi) * 18), "meditation cost")
	_button(id, JOY_BUTTON_RIGHT_STICK, false)
	await _step()
	_button(id, JOY_BUTTON_Y, true)
	_button(id, JOY_BUTTON_LEFT_SHOULDER, true)
	await _step()
	_check(chi.is_in_firefly() and f.chi < 1, "dash")
	_button(id, JOY_BUTTON_Y, false)
	_button(id, JOY_BUTTON_LEFT_SHOULDER, false)
	print("[PAD] %s health=%.3f chi=%.3f slams=%d" % [devices.get_slot_type(id), f.health, f.chi, slams])


func _handoffs() -> void:
	manager.restart_match()
	await _step(180)
	var carrier: RagdollFighter = manager.fighters[1]
	var guest: RagdollFighter = manager.fighters[2]
	guest.respawn_at(carrier.get_focus_position() + Vector3(-0.85, -0.3, 0.0))
	_button(1, JOY_BUTTON_RIGHT_SHOULDER, true)
	await _step(4)
	_check(guest.is_grabbed() and carrier.is_holding_fighter(), "pad grab")
	_button(1, JOY_BUTTON_RIGHT_SHOULDER, false)
	_button(2, JOY_BUTTON_START, true)
	await _step(2)
	_button(2, JOY_BUTTON_START, false)
	_check(paused and main.pause_overlay.visible, "pause from secondary pad")
	var remaining := manager.time_remaining
	devices.unplug(1)
	_check(carrier.is_ai and not guest.is_grabbed() and not carrier.is_holding_fighter(), "disconnect releases grip while paused")
	devices.plug(5)
	_check(not carrier.is_ai and devices._slots[1].device_id == 5, "reconnect same serial")
	await _step(10)
	_check(remaining == manager.time_remaining, "clock stopped")
	_button(5, JOY_BUTTON_START, true)
	_button(5, JOY_BUTTON_START, false)
	await _step(3)
	_check(not paused and manager.time_remaining < remaining, "resume after reconnect")
	manager.set_paused(false)
	_button(5, JOY_BUTTON_LEFT_SHOULDER, true)
	await _step(3)
	_check(carrier.chi_system.is_holding_ball(), "new pad owns carrier")
	devices.unplug(5)
	_button(5, JOY_BUTTON_LEFT_SHOULDER, false)
	await _step(3)
	_check(carrier.is_ai and not carrier.chi_system.is_holding_ball(), "disconnect cancels charge")
	devices.plug(1)
	manager.restart_match()
	await _step(2)
	_check(manager.fighters.all(func(f): return f.chi == 1 and not f.is_ai and f.score == 0), "rematch fresh roster")
	_check(get_nodes_in_group("chi_balls").is_empty(), "no stale projectile")


func _rebound_roster() -> void:
	main.show_title_screen()
	devices.pads = [1, 2]
	main.title_overlay.selecting_pad = 2
	main.start_game_mode("local_mp")
	await _step(170)
	_check(manager.fighters.size() == 2 and devices._slots[0].device_id == 2, "two-pad start")
	_axis(2, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _step(5)
	_check(devices.get_intent(0).air_tilt == 0, "trigger debounce")
	await _step(5)
	_check(devices.get_intent(0).air_tilt == 1, "single trigger tilt")
	_axis(2, JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _step(2)
	_check(manager.fighters[0].state == RagdollFighter.FighterState.FREE_POSE and devices.get_intent(0).air_tilt == 0, "dual trigger pose")
	_axis(2, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(2, JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _step(3)
	var f: RagdollFighter = manager.fighters[0]
	var staff := manager.spawn_prop("staff", f.get_focus_position() + Vector3.RIGHT * 0.6) as WeaponBase
	_button(2, JOY_BUTTON_RIGHT_SHOULDER, true)
	await _step(4)
	_button(2, JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(staff.holder == f, "RB/R1 picks up staff")
	devices.unplug(2)
	_check(staff.holder == null and f.get_held_weapon() == null, "disconnect drops staff")
	devices.plug(6)
	_check(devices._slots[0].device_id == 6 and not f.is_ai, "P1 recovered with new device ID")
	manager.restart_match()
	await _step(3)
	print("[PAD] after reconnect and restart selecting=%d roster=%s" % [manager.selecting_pad, devices._slots.map(func(slot): return slot.device_id)])
	_check(manager.fighters.size() == 2 and devices._slots[0].device_id == 6 and devices._slots[1].device_id == 1, "two pads keep slots on rematch after reconnect")


func _four_pads() -> void:
	main.show_title_screen()
	devices.pads = [1, 2, 3, 4]
	main.title_overlay.selecting_pad = 1
	main.start_game_mode("four_way")
	await _step(170)
	_check(devices._keyboard_slot == -1, "four pads replace keyboard")
	for id in devices.pads:
		_button(id, JOY_BUTTON_B, true)
		await _step()
		for i in 4:
			_check((manager.fighters[i].state == RagdollFighter.FighterState.BLOCKING) == (i == id - 1), "guard isolation for device %d" % id)
		_button(id, JOY_BUTTON_B, false)
		await _step()
	var f: RagdollFighter = manager.fighters[1]
	devices.unplug(2)
	_check(f.is_ai, "four-pad CPU takeover")
	_fixture_ball(f)
	devices.plug(6)
	_check(not f.is_ai and not f.chi_system.is_holding_ball(), "incoming human does not inherit CPU charge")
	manager.restart_match()
	await _step(2)
	var roster := devices._slots.map(func(slot): return slot.device_id)
	print("[PAD] four pads after reconnect and restart ", roster)
	_check(roster == [1, 6, 3, 4], "unaffected pads retain colors")


func _fixture_ball(bot: RagdollFighter) -> void:
	# Isolate the handoff from random CPU decisions.
	var ball := ChiBall.new()
	main.entities_root.add_child(ball)
	ball.launch(manager.fighters[0], Vector2.RIGHT, bot.get_focus_position())
	bot.chi_system.accept_caught_ball(ball)


func _inactive_pad() -> void:
	main.show_title_screen()
	devices.pads = [1, 2]
	main.title_overlay.selecting_pad = 1
	main.start_game_mode("sandbox")
	await _step(160)
	var bot: RagdollFighter = manager.fighters[1]
	_fixture_ball(bot)
	_check(bot.is_ai and bot.chi_system.is_holding_ball(), "dummy setup")
	devices.unplug(2)
	_check(bot.is_ai and bot.chi_system.is_holding_ball(), "unused pad cannot interrupt CPU-held ball")
	devices.unplug(1)
	_check(devices.get_slot_type(0) == "keyboard" and not manager.fighters[0].is_ai, "solo keyboard fallback")


func _drill_reconnect() -> void:
	main.show_title_screen()
	devices.pads = [1, 2]
	main.title_overlay.selecting_pad = 2
	manager.drill_index = 0
	main.start_game_mode("drill")
	await _step(55)
	_axis(2, JOY_AXIS_LEFT_X, 1.0)
	await _step(35)
	_axis(2, JOY_AXIS_LEFT_X, 0.0)
	_check(manager.rules.hint().contains("Cross"), "DualSense advances to jump")
	devices.unplug(2)
	_check(devices.get_slot_type(0) == "keyboard" and manager.rules.hint().contains("Space"), "drill fallback prompt")
	devices.unplug(1)
	devices.plug(5) # Same serial as the previously idle Xbox pad.
	_check(devices._slots[0].device_id == 5 and manager.rules.hint().contains("Jump with A"), "returning spare pad controls solo drill")
	_check(devices._slots[1].serial_number.is_empty(), "spare reservation cleared")
	_button(5, JOY_BUTTON_A, true)
	_button(5, JOY_BUTTON_A, false)
	await _step(16)
	_check(manager.fighters[0].score == 2 and manager.rules.hint().contains("Hold B"), "replacement pad completes jump")
	devices.plug(6)
	_check(devices._slots[0].device_id == 5, "original pad cannot displace active replacement")

	main.show_title_screen()
	main.title_overlay.selecting_pad = -1
	main.start_game_mode("drill")
	devices.unplug(5)
	devices.plug(1)
	_axis(1, JOY_AXIS_LEFT_X, 1.0)
	await _step(60)
	_check(devices.get_slot_type(0) == "keyboard" and manager.rules.hint().contains("A or D"), "keyboard drill retains keyboard prompts")
	_check(manager.fighters[0]._last_intent.move == Vector2.ZERO and manager.fighters[0].score == 0, "returning pad cannot move keyboard player")
	_axis(1, JOY_AXIS_LEFT_X, 0.0)
	_key(KEY_D, true)
	await _step(35)
	_key(KEY_D, false)
	_check(manager.fighters[0].score == 1, "keyboard player completes movement")


func _brawl_from_title() -> void:
	main.show_title_screen()
	devices.plug(5)
	for i in 4:
		await process_frame
	_check(main.title_overlay._first_button.has_focus(), "title focuses first option")
	for i in 3:
		_button(5, JOY_BUTTON_DPAD_DOWN, true)
		_button(5, JOY_BUTTON_DPAD_DOWN, false)
		await process_frame
	var focused := root.gui_get_focus_owner() as Button
	_check(focused != null and focused.text == "Four-Way Brawl", "D-pad selects brawl")
	_button(5, JOY_BUTTON_A, true)
	_button(5, JOY_BUTTON_A, false)
	await _step(3)
	_check(manager.current_mode == "four_way" and manager.fighters.size() == 4, "A starts four-way")
	if manager.fighters.size() != 4:
		return
	_check(devices._slots[0].device_id == 5 and not manager.fighters[0].is_ai, "single pad owns P1")
	_check(manager.fighters.slice(1).all(func(f): return f.is_ai), "three CPU opponents")
	_check(manager.fighters[0]._jump_buffer_timer == 0, "menu press does not buffer jump")
	_button(5, JOY_BUTTON_B, true)
	await _step(3)
	_check(manager.fighters[0].state == RagdollFighter.FighterState.BLOCKING, "P1 guards after menu")
	_button(5, JOY_BUTTON_B, false)
	for round_index in 3:
		manager.time_remaining = 0.01
		await _step(5)
		await process_frame
		_check(main.winner_overlay.visible and main.winner_overlay._rematch_btn.has_focus(), "winner screen focuses rematch")
		_button(5, JOY_BUTTON_A, true)
		_button(5, JOY_BUTTON_A, false)
		await _step(4)
		_check(manager.state == MatchManager.MatchState.PLAYING and manager.fighters.size() == 4, "single pad rematch %d" % round_index)
		_check(devices._slots[0].device_id == 5 and devices._keyboard_slot == -1, "pad retains P1 without keyboard")
		_check(manager.fighters.slice(1).all(func(f): return f.is_ai), "opponents remain CPUs")
		_button(5, JOY_BUTTON_B, true)
		await _step(3)
		_check(manager.fighters[0].state == RagdollFighter.FighterState.BLOCKING, "P1 guards after rematch")
		_button(5, JOY_BUTTON_B, false)
