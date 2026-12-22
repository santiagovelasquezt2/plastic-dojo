class_name InputManager
extends Node
## Manages 4 local player slots (P1-P4) across Keyboard, PS5 DualSense (SDL3 sensors + lightbar),
## and Xbox Series/One controllers with strict same-room fairness and hot-plug safety.

signal slot_connected(slot: int, device_type: String)
signal slot_disconnected(slot: int)

const MAX_SLOTS: int = 4
const STICK_DEADZONE: float = 0.18
const TRIGGER_THRESHOLD: float = 0.35
const SINGLE_TRIGGER_DEBOUNCE: float = 0.06

# DualSense SDL3 sensor tuning (Godot negates accelerometer: flat ≈ (0,-9.8,0), inverted ≈ (0,+9.8,0))
const INVERT_ENTER_Y: float = 6.0
const INVERT_EXIT_Y: float = 3.5
const INVERT_HOLD_TIME: float = 0.20
const SHAKE_DELTA_THRESHOLD: float = 10.5
const SHAKE_WINDOW_SEC: float = 0.36
const SHAKE_MIN_REVERSALS: int = 3
const JOLT_HIGH_THRESHOLD: float = 16.0
const JOLT_LOW_THRESHOLD: float = 7.5
const JOLT_COOLDOWN_SEC: float = 0.28
const RUMBLE_SUPPRESS_TAIL: float = 0.08
const AIR_TILT_DEADZONE_RAD: float = 0.26 # ~15 degrees

const PLAYER_COLORS: Array[Color] = [
	Color(0.184, 0.769, 0.310), # P1 Green #2FC44F
	Color(0.180, 0.525, 0.961), # P2 Blue #2E86F5
	Color(0.961, 0.780, 0.141), # P3 Yellow #F5C724
	Color(0.890, 0.224, 0.180), # P4 Red #E3392E
]


class PlayerSlot:
	extends RefCounted
	var slot_index: int = 0
	var bound_type: String = "none" # "none", "keyboard", "dualsense", "xbox", "gamepad"
	var device_id: int = -1
	var serial_number: String = ""
	var connected: bool = false
	var motion_enabled: bool = true

	var intent: InputIntent = InputIntent.new()
	var prev_jump: bool = false
	var prev_punch: bool = false
	var prev_kick: bool = false
	var prev_grab: bool = false
	var prev_chi_mod: bool = false
	var prev_pause: bool = false

	# Single-trigger debounce so L2+R2 Free Pose stays clean
	var single_trigger_timer: float = 0.0

	# DualSense IMU state
	var accel_lp: Vector3 = Vector3(0.0, -9.8, 0.0)
	var prev_accel: Vector3 = Vector3(0.0, -9.8, 0.0)
	var has_sensor_sample: bool = false
	var invert_timer: float = 0.0
	var is_inverted: bool = false
	var shake_times: PackedFloat64Array = PackedFloat64Array()
	var shake_last_sign: int = 0
	var shake_decay: float = 0.0
	var jolt_armed: bool = true
	var jolt_cooldown: float = 0.0
	var rumble_suppress_timer: float = 0.0
	var air_tilt_ref_angle: float = 0.0


var _slots: Array[PlayerSlot] = []
var _keyboard_slot: int = -1
var _keyboard_drill := false
var _local_multiplayer := false
var _roster_size := 0
var _elapsed_time: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_slots.clear()
	for i in range(MAX_SLOTS):
		var slot := PlayerSlot.new()
		slot.slot_index = i
		_slots.append(slot)

	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)

	configure_players(false)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)


func _input(event: InputEvent) -> void:
	# A complete tap may arrive between simulation ticks. Polling alone loses it.
	if event.is_echo():
		return
	var button: int
	var slot: PlayerSlot
	if event is InputEventKey and _keyboard_slot >= 0:
		slot = _slots[_keyboard_slot]
		button = event.keycode
	elif event is InputEventJoypadButton:
		for candidate in _slots:
			if candidate.connected and candidate.device_id == event.device:
				slot = candidate
				break
		match event.button_index:
			JOY_BUTTON_A: button = KEY_SPACE
			JOY_BUTTON_X: button = KEY_J
			JOY_BUTTON_Y: button = KEY_K
			JOY_BUTTON_RIGHT_SHOULDER: button = KEY_U
			JOY_BUTTON_LEFT_SHOULDER: button = KEY_I
			JOY_BUTTON_START: button = KEY_ESCAPE
	if slot == null:
		return
	var intent := slot.intent
	if event.is_pressed():
		match button:
			KEY_SPACE: intent.jump_pressed = true
			KEY_J: intent.punch_pressed = true
			KEY_K: intent.kick_pressed = true
			KEY_U: intent.grab_pressed = true
			KEY_I: intent.chi_mod_pressed = true
			KEY_ESCAPE: intent.pause_pressed = true
	elif button == KEY_I:
		intent.chi_mod_released = true


func discard_menu_input() -> void:
	# Seed held state so accepting a menu with Cross/A cannot start a jump.
	poll_inputs(0.0)
	for slot in _slots:
		slot.intent.reset_edge_flags()


func poll_inputs(delta: float) -> void:
	_elapsed_time += delta
	for i in range(MAX_SLOTS):
		var slot: PlayerSlot = _slots[i]
		if slot.rumble_suppress_timer > 0.0:
			slot.rumble_suppress_timer = maxf(0.0, slot.rumble_suppress_timer - delta)
		if slot.jolt_cooldown > 0.0:
			slot.jolt_cooldown = maxf(0.0, slot.jolt_cooldown - delta)

		if not slot.connected:
			continue

		if slot.bound_type == "keyboard":
			_poll_keyboard(slot)
		elif slot.device_id >= 0:
			_poll_gamepad(slot, delta)


func get_intent(slot_idx: int) -> InputIntent:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return InputIntent.new()
	return _slots[slot_idx].intent


func consume_physics_intent(slot_idx: int) -> InputIntent:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return InputIntent.new()
	var slot: PlayerSlot = _slots[slot_idx]
	var snapshot: InputIntent = slot.intent.duplicate_intent()
	slot.intent.reset_edge_flags()
	return snapshot


func is_slot_connected(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return false
	return _slots[slot_idx].connected


func get_slot_type(slot_idx: int) -> String:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return "none"
	return _slots[slot_idx].bound_type


func get_connected_human_slots() -> Array[int]:
	var result: Array[int] = []
	for i in range(MAX_SLOTS):
		if _slots[i].connected:
			result.append(i)
	return result


func set_motion_enabled(slot_idx: int, enabled: bool) -> void:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	var slot: PlayerSlot = _slots[slot_idx]
	slot.motion_enabled = enabled
	if not enabled:
		slot.is_inverted = false
		slot.invert_timer = 0.0
		slot.shake_decay = 0.0
		slot.intent.shake_intensity = 0.0
		slot.intent.jolt_dir = Vector2.ZERO


func is_motion_enabled(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return false
	return _slots[slot_idx].motion_enabled


func recenter_air_tilt(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	var slot: PlayerSlot = _slots[slot_idx]
	if slot.has_sensor_sample:
		slot.air_tilt_ref_angle = atan2(slot.accel_lp.x, -slot.accel_lp.y)
	else:
		slot.air_tilt_ref_angle = 0.0


func assign_keyboard_to_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	if _keyboard_slot >= 0 and _keyboard_slot < MAX_SLOTS and _slots[_keyboard_slot].bound_type == "keyboard":
		_clear_slot(_slots[_keyboard_slot])
	var target := _clear_slot(_slots[slot_idx])
	target.bound_type = "keyboard"
	target.device_id = -1
	target.serial_number = ""
	target.connected = true
	target.intent.clear()
	_keyboard_slot = slot_idx
	slot_connected.emit(slot_idx, "keyboard")


func trigger_rumble(slot_idx: int, weak: float, strong: float, duration: float) -> void:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	var slot: PlayerSlot = _slots[slot_idx]
	if not slot.connected or slot.device_id < 0:
		return
	var clamped_weak: float = clampf(weak, 0.0, 1.0)
	var clamped_strong: float = clampf(strong, 0.0, 1.0)
	var clamped_dur: float = clampf(duration, 0.0, 2.0)
	if Input.has_method("start_joy_vibration"):
		Input.start_joy_vibration(slot.device_id, clamped_weak, clamped_strong, clamped_dur)
	# Suppress gyro/accel false triggers for 80 ms after heavy rumble.
	if clamped_strong >= 0.30 or clamped_weak >= 0.45:
		slot.rumble_suppress_timer = maxf(slot.rumble_suppress_timer, clamped_dur + RUMBLE_SUPPRESS_TAIL)


func update_slot_lightbar(slot_idx: int, color: Color, brightness: float = 1.0) -> void:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	var slot: PlayerSlot = _slots[slot_idx]
	if not slot.connected or slot.device_id < 0:
		return
	if not Input.has_method("set_joy_light"):
		return
	var b: float = clampf(brightness, 0.08, 1.0)
	var scaled := Color(color.r * b, color.g * b, color.b * b, 1.0)
	Input.call("set_joy_light", slot.device_id, scaled)


func configure_players(local_multiplayer: bool, selecting_pad: int = -1, fill_with_bots := false, keyboard_drill := false) -> void:
	_keyboard_drill = keyboard_drill
	_local_multiplayer = local_multiplayer
	_roster_size = 0
	_keyboard_slot = -1
	for slot in _slots:
		_clear_slot(slot)
	var pads := _connected_pads().duplicate()
	var pad_selected := pads.has(selecting_pad)
	if pad_selected:
		pads.erase(selecting_pad)
		pads.push_front(selecting_pad)
	var pads_only := pads.size() >= MAX_SLOTS or (pad_selected and (fill_with_bots or pads.size() >= 2))
	if _keyboard_drill or pads.is_empty() or (local_multiplayer and not pads_only):
		assign_keyboard_to_slot(0)
	for device_id in pads:
		_bind_joypad(device_id)
	_roster_size = maxi(2, get_connected_human_slots().size()) if local_multiplayer else 1
	if fill_with_bots:
		_roster_size = MAX_SLOTS
	discard_menu_input()


func _connected_pads() -> Array[int]:
	return Input.get_connected_joypads()


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if connected:
		_bind_joypad(device_id)
	else:
		_unbind_joypad(device_id)


func _bind_joypad(device_id: int) -> void:
	# Avoid duplicate binding for an already-tracked active device index.
	for slot in _slots:
		if slot.connected and slot.device_id == device_id:
			return

	var serial: String = _read_device_serial(device_id)
	var dev_type: String = _classify_joypad(device_id)

	# 1. Re-bind by stable serial_number first (hot-plug safety).
	var chosen_slot: PlayerSlot = null
	if not serial.is_empty():
		for slot in _slots:
			if slot.serial_number == serial and not slot.connected:
				chosen_slot = slot
				break

	# A returning spare pad should take the only playable solo seat, even
	# when its serial is reserved elsewhere. Keep deliberate keyboard starts.
	if not _local_multiplayer and not _keyboard_drill and _keyboard_slot == 0:
		if chosen_slot != null:
			chosen_slot.serial_number = ""
		chosen_slot = _slots[0]
		_keyboard_slot = -1

	# A replacement pad should take over a CPU-controlled fighter before
	# binding to an unused position outside the current match.
	if chosen_slot == null:
		for i in _roster_size:
			var slot := _slots[i]
			if not slot.connected:
				chosen_slot = slot
				if slot.serial_number.is_empty():
					break
	if chosen_slot == null:
		for slot in _slots:
			if not slot.connected:
				chosen_slot = slot
				break

	if chosen_slot == null:
		return

	chosen_slot = _clear_slot(chosen_slot)
	chosen_slot.bound_type = dev_type
	chosen_slot.device_id = device_id
	chosen_slot.serial_number = serial
	chosen_slot.connected = true

	update_slot_lightbar(chosen_slot.slot_index, PLAYER_COLORS[chosen_slot.slot_index], 0.85)
	slot_connected.emit(chosen_slot.slot_index, dev_type)


func _unbind_joypad(device_id: int) -> void:
	for slot in _slots:
		if slot.device_id == device_id and slot.bound_type != "keyboard":
			var idx: int = slot.slot_index
			var serial := slot.serial_number
			_clear_slot(slot).serial_number = serial
			slot_disconnected.emit(idx)
			# Keep slot.serial_number reserved for seamless reconnection.
			if idx == 0 and not _local_multiplayer:
				assign_keyboard_to_slot(0)
			return


func _clear_slot(slot: PlayerSlot) -> PlayerSlot:
	# Reset edge history, trigger timers, IMU calibration and rumble together.
	slot.intent.clear()
	var fresh := PlayerSlot.new()
	fresh.slot_index = slot.slot_index
	fresh.motion_enabled = slot.motion_enabled
	_slots[fresh.slot_index] = fresh
	return fresh


func _read_device_serial(device_id: int) -> String:
	if Input.has_method("get_joy_info"):
		var info: Dictionary = Input.get_joy_info(device_id)
		var serial_val: Variant = info.get("serial_number", "")
		if serial_val is String and not (serial_val as String).is_empty():
			return serial_val as String
	return ""


func _classify_joypad(device_id: int) -> String:
	var pad_name: String = Input.get_joy_name(device_id).to_lower()
	var info_str: String = ""
	if Input.has_method("get_joy_info"):
		var info: Dictionary = Input.get_joy_info(device_id)
		info_str = str(info).to_lower()

	if pad_name.contains("dualsense") or pad_name.contains("ps5") or pad_name.contains("dualshock") \
		or pad_name.contains("playstation") or info_str.contains("054c"):
		return "dualsense"
	if pad_name.contains("xbox") or pad_name.contains("xinput") or info_str.contains("045e"):
		return "xbox"
	return "gamepad"


func _poll_keyboard(slot: PlayerSlot) -> void:
	var intent: InputIntent = slot.intent

	var move_x: float = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var move_y: float = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var move_vec := Vector2(move_x, move_y)
	intent.move = move_vec.normalized() if move_vec.length() > 1.0 else move_vec

	var rs_x: float = float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	var rs_y: float = float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))
	var rs_vec := Vector2(rs_x, rs_y)
	intent.right_stick = rs_vec.normalized() if rs_vec.length() > 1.0 else rs_vec

	var jump_now: bool = Input.is_key_pressed(KEY_SPACE)
	var punch_now: bool = Input.is_key_pressed(KEY_J)
	var kick_now: bool = Input.is_key_pressed(KEY_K)
	var block_now: bool = Input.is_key_pressed(KEY_L)
	var grab_now: bool = Input.is_key_pressed(KEY_U)
	var chi_now: bool = Input.is_key_pressed(KEY_I)
	var med_now: bool = Input.is_key_pressed(KEY_O)
	var fp_now: bool = Input.is_key_pressed(KEY_F)
	var pause_now: bool = Input.is_key_pressed(KEY_ESCAPE)

	_apply_digital_buttons(slot, jump_now, punch_now, kick_now, block_now, grab_now, chi_now, pause_now)

	intent.meditate_held = med_now
	intent.free_pose_held = fp_now
	intent.air_tilt = float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	intent.shake_intensity = 0.0


func _poll_gamepad(slot: PlayerSlot, delta: float) -> void:
	var id: int = slot.device_id
	var intent: InputIntent = slot.intent

	# Left & Right sticks (+X = right, +Y = up; negate raw Y because SDL/Godot Y-axis is down-positive).
	var raw_ls := Vector2(
		Input.get_joy_axis(id, JOY_AXIS_LEFT_X),
		-Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)
	)
	intent.move = _apply_radial_deadzone(raw_ls, STICK_DEADZONE)

	var raw_rs := Vector2(
		Input.get_joy_axis(id, JOY_AXIS_RIGHT_X),
		-Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)
	)
	intent.right_stick = _apply_radial_deadzone(raw_rs, STICK_DEADZONE)

	var jump_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_A)
	var punch_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_X)
	var kick_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_Y)
	var block_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_B)
	var grab_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER)
	var chi_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_SHOULDER)
	var med_btn: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_STICK)
	var pause_now: bool = Input.is_joy_button_pressed(id, JOY_BUTTON_START)

	_apply_digital_buttons(slot, jump_now, punch_now, kick_now, block_now, grab_now, chi_now, pause_now)

	# Triggers: L2+R2 / LT+RT = Free Pose; single trigger (after 60 ms debounce) = air somersault.
	var lt: float = clampf(Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0)
	var rt: float = clampf(Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
	var both_triggers: bool = (lt > TRIGGER_THRESHOLD and rt > TRIGGER_THRESHOLD)
	var one_trigger: bool = (lt > TRIGGER_THRESHOLD) != (rt > TRIGGER_THRESHOLD)

	intent.free_pose_held = both_triggers
	var trigger_tilt: float = 0.0
	if both_triggers:
		slot.single_trigger_timer = 0.0
	elif one_trigger:
		slot.single_trigger_timer += delta
		if slot.single_trigger_timer >= SINGLE_TRIGGER_DEBOUNCE:
			trigger_tilt = rt - lt
	else:
		slot.single_trigger_timer = 0.0

	# DualSense IMU motion sensors (safely guarded for headless / non-IMU pads).
	var motion_tilt: float = 0.0
	var motion_meditate: bool = false
	if slot.bound_type == "dualsense" and slot.motion_enabled:
		var motion_res: Dictionary = _poll_dualsense_sensors(slot, delta)
		motion_tilt = motion_res.get("air_tilt", 0.0) as float
		motion_meditate = motion_res.get("meditate", false) as bool
	else:
		intent.shake_intensity = 0.0

	intent.meditate_held = med_btn or motion_meditate
	intent.air_tilt = trigger_tilt if absf(trigger_tilt) > absf(motion_tilt) else motion_tilt


func _apply_digital_buttons(
	slot: PlayerSlot,
	jump_now: bool,
	punch_now: bool,
	kick_now: bool,
	block_now: bool,
	grab_now: bool,
	chi_now: bool,
	pause_now: bool
) -> void:
	var intent: InputIntent = slot.intent
	# Latch rising/falling edges between physics ticks so short taps are never lost.
	if jump_now and not slot.prev_jump:
		intent.jump_pressed = true
	if punch_now and not slot.prev_punch:
		intent.punch_pressed = true
	if kick_now and not slot.prev_kick:
		intent.kick_pressed = true
	if grab_now and not slot.prev_grab:
		intent.grab_pressed = true
	if chi_now and not slot.prev_chi_mod:
		intent.chi_mod_pressed = true
	if not chi_now and slot.prev_chi_mod:
		intent.chi_mod_released = true
	if pause_now and not slot.prev_pause:
		intent.pause_pressed = true

	intent.jump_held = jump_now
	intent.punch_held = punch_now
	intent.kick_held = kick_now
	intent.block_held = block_now
	intent.grab_held = grab_now
	intent.chi_mod_held = chi_now

	slot.prev_jump = jump_now
	slot.prev_punch = punch_now
	slot.prev_kick = kick_now
	slot.prev_grab = grab_now
	slot.prev_chi_mod = chi_now
	slot.prev_pause = pause_now


func _poll_dualsense_sensors(slot: PlayerSlot, delta: float) -> Dictionary:
	var result := {"air_tilt": 0.0, "meditate": false}
	if not Input.has_method("get_joy_accelerometer"):
		return result

	var raw_accel_v: Variant = Input.call("get_joy_accelerometer", slot.device_id)
	if not (raw_accel_v is Vector3):
		return result
	var raw_accel: Vector3 = raw_accel_v as Vector3
	if raw_accel.length_squared() < 0.01:
		return result

	var raw_gyro := Vector3.ZERO
	if Input.has_method("get_joy_gyroscope"):
		var raw_gyro_v: Variant = Input.call("get_joy_gyroscope", slot.device_id)
		if raw_gyro_v is Vector3:
			raw_gyro = raw_gyro_v as Vector3

	# Low-pass filter gravity vector (Godot SDL3 convention: flat ≈ (0,-9.8,0), inverted ≈ (0,+9.8,0)).
	if not slot.has_sensor_sample:
		slot.accel_lp = raw_accel
		slot.prev_accel = raw_accel
		slot.has_sensor_sample = true
		return result

	var alpha: float = clampf(delta * 10.0, 0.05, 0.45)
	slot.accel_lp = slot.accel_lp.lerp(raw_accel, alpha)

	# 1. Meditation inversion check (filtered Y > +6.0 for >= 200 ms, hysteresis exit < +3.5).
	if slot.accel_lp.y > INVERT_ENTER_Y:
		slot.invert_timer += delta
		if slot.invert_timer >= INVERT_HOLD_TIME:
			slot.is_inverted = true
	elif slot.accel_lp.y < INVERT_EXIT_Y:
		slot.invert_timer = 0.0
		slot.is_inverted = false
	result["meditate"] = slot.is_inverted

	# 2. Air tilt angle from gravity roll (relative to take-off reference, 15° deadzone).
	var roll_angle: float = atan2(slot.accel_lp.x, -slot.accel_lp.y)
	var delta_roll: float = wrapf(roll_angle - slot.air_tilt_ref_angle, -PI, PI)
	if absf(delta_roll) > AIR_TILT_DEADZONE_RAD:
		var mag: float = clampf((absf(delta_roll) - AIR_TILT_DEADZONE_RAD) / (0.85 - AIR_TILT_DEADZONE_RAD), 0.0, 1.0)
		result["air_tilt"] = signf(delta_roll) * mag

	# Suppress dynamic jolt/shake detection for 80 ms after heavy rumble.
	if slot.rumble_suppress_timer > 0.0:
		slot.prev_accel = raw_accel
		slot.intent.shake_intensity = maxf(0.0, slot.intent.shake_intensity - delta * 3.0)
		return result

	# 3. Linear acceleration spike (gravity removed via low-pass estimate) + gyro rate.
	var dyn_accel: Vector3 = raw_accel - slot.accel_lp
	var accel_delta: Vector3 = raw_accel - slot.prev_accel
	slot.prev_accel = raw_accel

	var gyro_speed: float = raw_gyro.length()
	var spike_mag: float = dyn_accel.length() + gyro_speed * 1.4

	# Jolt detection with high/low hysteresis + cooldown.
	if not slot.jolt_armed and spike_mag < JOLT_LOW_THRESHOLD:
		slot.jolt_armed = true
	elif slot.jolt_armed and slot.jolt_cooldown <= 0.0 and spike_mag >= JOLT_HIGH_THRESHOLD:
		# Map Godot negated accel back to physical world direction (up = +Y, right = +X).
		var pulse := Vector2(-dyn_accel.x, -dyn_accel.y)
		if pulse.length_squared() < 0.01:
			pulse = Vector2(0.0, 1.0)
		else:
			pulse = pulse.normalized()
		slot.intent.jolt_dir = pulse
		slot.jolt_armed = false
		slot.jolt_cooldown = JOLT_COOLDOWN_SEC

	# Shake detection: count rapid reversals within SHAKE_WINDOW_SEC.
	var axis_signal: float = accel_delta.y if absf(accel_delta.y) >= absf(accel_delta.x) else accel_delta.x
	if absf(axis_signal) >= SHAKE_DELTA_THRESHOLD:
		var sign_now: int = 1 if axis_signal > 0.0 else -1
		if sign_now != slot.shake_last_sign:
			slot.shake_last_sign = sign_now
			slot.shake_times.append(_elapsed_time)

	# Prune stale reversals outside window.
	var kept := PackedFloat64Array()
	for t in slot.shake_times:
		if _elapsed_time - t <= SHAKE_WINDOW_SEC:
			kept.append(t)
	slot.shake_times = kept

	if slot.shake_times.size() >= SHAKE_MIN_REVERSALS:
		slot.shake_decay = clampf(float(slot.shake_times.size()) / 5.0, 0.45, 1.0)
	else:
		slot.shake_decay = maxf(0.0, slot.shake_decay - delta * 2.8)
	slot.intent.shake_intensity = slot.shake_decay

	return result


static func _apply_radial_deadzone(v: Vector2, dz: float) -> Vector2:
	var length: float = v.length()
	if length <= dz:
		return Vector2.ZERO
	var scaled: float = clampf((length - dz) / (1.0 - dz), 0.0, 1.0)
	return (v / length) * scaled
