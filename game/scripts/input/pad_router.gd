extends Node
## Pads autoload. Seats are zero based. P1/P2 always retain their keyboard
## layouts, even with four gamepads. An empty or disconnected pad ID is -1.

signal action_pressed(seat: int, action: StringName)
signal action_released(seat: int, action: StringName)
signal seat_joined(seat: int)
signal seat_disconnected(seat: int)
signal seat_reconnected(seat: int)
signal seat_rerouted(seat: int)
signal connections_settled
signal match_join_requested(device: int)
signal menu_convention_changed
signal prompts_changed
signal safe_area_changed(factor: Vector2)

const TV := preload("res://scripts/ui/tv_layout.gd")
var overscan := 2:
	set(value):
		overscan = clampi(value, 0, TV.MARGINS.size() - 1)
		safe_area_changed.emit(TV.factor(overscan))

const Actions := preload("res://scripts/input/input_actions.gd")
const Device := preload("res://scripts/input/pad_device.gd")
const SETTINGS := "user://input.cfg"
const SETTINGS_MAX_BYTES := 65536
# Weak motor, strong motor, seconds.
const RUMBLE := {
	&"hit": Vector3(.42, .18, .08), &"big_hit": Vector3(.56, .66, .15),
	&"knockdown": Vector3(.6, .9, .24),
	&"grab": Vector3(.24, .14, .06), &"throw": Vector3(.45, .55, .13),
	&"victory": Vector3(.65, .55, .45),
}

var swap_confirm_back := false:
	set(value):
		swap_confirm_back = value
		Actions.configure_menu(value)
		menu_convention_changed.emit()
		prompts_changed.emit()
var rumble_intensity := 1.0:
	set(value): rumble_intensity = clampf(value, 0.0, 1.0)
const DEADZONES := ["Default", "Loose", "Tight"]
var deadzone := 0:
	set(value):
		deadzone = clampi(value, 0, DEADZONES.size() - 1)
		for seat in Actions.SEATS:
			_refresh(seat)
var prompt_kind := &"keyboard"
var _received_input := false
var auto_join := true
# Keyboard layouts work even when unreserved. Only explicit reservations
# count as human seats and block a gamepad from claiming that slot.
var keyboard_seats: Array[int] = []
var seat_kinds: Array[StringName]:
	get:
		var kinds: Array[StringName] = []
		for seat in Actions.SEATS:
			kinds.append(device_kind(seat) if seat_device(seat) >= 0 or seat in keyboard_seats else &"")
		return kinds
var rumble_enabled := true:
	set(value):
		rumble_enabled = value
		if not value:
			for seat in Actions.SEATS:
				stop_rumble(seat)
# Live match preference for newly joined pads. Preserve existing ownership
# and fall back to ordinary signup when all human seats are occupied.
var preferred_seats: Array[int] = []
# Lowest seat waiting for one of its look-alike pads to press a button.
var claim_seat := -1
var _claim_filter: Callable
var _seats: Array[Device] = [null, null, null, null]
# Retain every reported interface until its actual removal. Only one live
# input/rumble endpoint per physical controller belongs in _connected.
var _devices: Dictionary[int, Device] = {}
var _connected: Dictionary[int, Device] = {}
var _hardware_ids: Array[int] = []
var _removed := {}
var _scan_queued := false
var reconciling := false
var _keys := [{}, {}]
var _strengths := [{}, {}, {}, {}]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Actions.register()
	# Headless runs start with an empty device list and factory defaults.
	# Synthetic connections and explicit settings fixtures still use the
	# normal routing path, independently of the host machine.
	if DisplayServer.get_name() == "headless":
		return
	load_settings()
	Input.joy_connection_changed.connect(_connection_changed)
	_scan()


static func classify(pad_name: String, guid := "", vendor = 0, product = 0) -> StringName:
	# Input.get_joy_info supplies integers. Also accept USB IDs in hex notation.
	var vid: int = vendor.hex_to_int() if vendor is String else vendor
	var pid: int = product.hex_to_int() if product is String else product
	return Device.classify(pad_name, guid, vid, pid)


func _connection_changed(id: int, connected: bool) -> void:
	# Godot defers this signal. By delivery time both the index and its
	# metadata may refer to a different connection. Coalesce a whole burst.
	if not connected:
		_removed[id] = true
	if not _scan_queued:
		_scan_queued = true
		_scan.call_deferred()


func _enumerate() -> Dictionary[int, Device]:
	var devices: Dictionary[int, Device] = {}
	for id in Input.get_connected_joypads():
		var info := Input.get_joy_info(id).duplicate()
		info.mapped = Input.is_joy_known(id)
		var pad := Device.new(id, Input.get_joy_name(id), Input.get_joy_guid(id), info)
		devices[id] = pad
		if not _devices.has(id) or not pad.same_report(_devices[id]):
			print_verbose("[Pads] %s GUID=%s VID=%04x PID=%04x serial available=%s" % [
				pad.label, pad.guid, int(info.get("vendor_id", 0)), int(info.get("product_id", 0)),
				not pad.serial.is_empty()])
	return devices


func _scan() -> void:
	_scan_queued = false
	_reconcile(_enumerate())


func _reconcile(current: Dictionary[int, Device]) -> void:
	var had_pads := has_pads()
	reconciling = true
	# Retire all lost/reused indices before matching any owners. A real
	# disconnect resets held state even if the same unit kept the same ID.
	for id in _hardware_ids:
		if _removed.has(id) or not current.has(id) or not _devices.has(id) or (
				not current[id].same_report(_devices[id])):
			_detach(id)
	_removed.clear()
	_hardware_ids = current.keys()
	_hardware_ids.sort()
	for id in _hardware_ids:
		_attach(current[id])
	reconciling = false
	if has_pads() != had_pads:
		_presence_changed()
	elif not _received_input and has_pads() and _connected.values()[0].kind != prompt_kind:
		_set_prompt(_connected.values()[0].kind)
	connections_settled.emit()


func _presence_changed() -> void:
	if not has_pads():
		_received_input = false
		_set_prompt(&"keyboard")
	elif not _received_input:
		_set_prompt(_connected.values()[0].kind)
	menu_convention_changed.emit()


func _attach(pad: Device) -> void:
	if pad.id < 0:
		return
	if _devices.has(pad.id):
		if pad.same_report(_devices[pad.id]):
			return
		_detach(pad.id)
	_devices[pad.id] = pad
	_devices.sort()
	if pad.usable and not pad.needs_button:
		_activate(pad)


func _activate(pad: Device) -> void:
	# Names and GUIDs can be shared by a whole group of identical pads.
	# Only fold interfaces with unit evidence. Prefer wired while present.
	for other in _connected.values():
		if pad.identity_match(other) >= Device.Match.PATH:
			if pad.wired or not other.wired:
				_reroute(other, pad)
			return
	_connected[pad.id] = pad
	_connected.sort()
	if not reconciling and _connected.size() == 1:
		_presence_changed()
	# Only newly attached devices can be candidates. Never sweep up a
	# spectator who was connected before the owners went missing.
	var best := Device.Match.NONE
	var owners: Array[int] = []
	for seat in Actions.SEATS:
		var old := _seats[seat]
		if not old or old.id >= 0:
			continue
		var evidence := pad.identity_match(old)
		if evidence > best:
			best = evidence
			owners.clear()
		if evidence == best and best != Device.Match.NONE:
			owners.append(seat)
	if owners.is_empty():
		return
	if owners.size() == 1 and not _seats[owners[0]].needs_claim(pad, best):
		_assign(owners[0], pad)
		return
	if _claim_group_full(owners):
		return
	for seat in owners:
		var old := _seats[seat]
		old.claimants.append(pad.id)
		# Keep the final seat in a group explicit even when the last pad
		# arrives late. A unique serial, path or distinct transport still wins.
		for other in owners:
			if other != seat:
				old.mark_ambiguous(_seats[other])
	_update_claim()


func _reroute(previous: Device, pad: Device) -> void:
	Input.stop_joy_vibration(previous.id)
	previous.clear()
	pad.clear()
	pad.remember(previous)
	_connected.erase(previous.id)
	_connected[pad.id] = pad
	_connected.sort()
	var seat := _seats.find(previous)
	if seat >= 0:
		_seats[seat] = pad
		_refresh(seat)
		seat_rerouted.emit(seat)
	else:
		# Preserve a pending claim without giving it another vote.
		for owner in _seats:
			if owner and previous.id in owner.claimants:
				owner.claimants.erase(previous.id)
				owner.claimants.append(pad.id)
	prompts_changed.emit()


func _detach(id: int) -> void:
	_devices.erase(id)
	_devices.sort()
	var pad := _connected.get(id) as Device
	if not pad:
		return
	for other in _devices.values():
		if other.usable and not other.needs_button and not _connected.has(other.id) and (
				other.identity_match(pad) >= Device.Match.PATH):
			_reroute(pad, other)
			return
	Input.stop_joy_vibration(id)
	_connected.erase(id)
	_connected.sort()
	if not reconciling and _connected.is_empty():
		_presence_changed()
	var seat := _seats.find(pad)
	_remove_claimant(id)
	pad.clear()
	pad.id = -1
	if seat >= 0:
		_refresh(seat)
		seat_disconnected.emit(seat)
	_update_claim()


## In a match, only the live human seats held by PadPause can be reclaimed.
## In menus all reservations participate, including borrowed Solo slots.
func set_claim_filter(filter: Callable) -> void:
	_claim_filter = filter
	_update_claim()


func claim_seats() -> Array[int]:
	var seats: Array[int] = []
	for seat in Actions.SEATS:
		if disconnected(seat) and not _seats[seat].claimants.is_empty():
			if not _claim_filter.is_valid() or _claim_filter.call(seat):
				seats.append(seat)
	return seats


func is_claimant(id: int) -> bool:
	for old in _seats:
		if old and id in old.claimants:
			return true
	return false


func _claim_group_full(owners: Array[int]) -> bool:
	# Once this group has a waiting pad per player, a spectator plugging
	# in meanwhile cannot displace one, even with the same model and GUID.
	# An alias that could also belong to a different group is not counted.
	var waiting := 0
	for id in _seats[owners[0]].claimants:
		var matches: Array[int] = []
		for seat in Actions.SEATS:
			if _seats[seat] and id in _seats[seat].claimants:
				matches.append(seat)
		if matches == owners:
			waiting += 1
	return waiting >= owners.size()


func _remove_claimant(id: int) -> void:
	for old in _seats:
		if old:
			old.claimants.erase(id)


func _update_claim() -> void:
	var seats := claim_seats()
	claim_seat = -1 if seats.is_empty() else seats[0]


## Look-alike pads cannot be told apart, so any button on one takes the lowest
## seat it may own. Nothing is drawn: there is no seat to pick or cancel.
func _claim_input(event: InputEventJoypadButton) -> void:
	if not _control_press(event):
		return
	for seat in claim_seats():
		if event.device in _seats[seat].claimants:
			var pad := _connected[event.device]
			pad.clear()
			pad.claim_button = event.button_index
			_assign(seat, pad)
			return


## An unseated pad takes over a seat whose own pad is gone. Without this a lost
## pad would hold its seat until it came back. A seat with returning look-alikes
## waits for them instead.
func adopt(id: int, requested := -1) -> int:
	var pad := _connected.get(id) as Device
	if not pad or _seats.has(pad) or is_claimant(id):
		return -1
	for seat in Actions.SEATS:
		if (requested >= 0 and seat != requested) or not disconnected(seat) \
				or not _seats[seat].claimants.is_empty() \
				or (_claim_filter.is_valid() and not _claim_filter.call(seat)):
			continue
		leave(seat)
		pad.clear()
		_assign(seat, pad)
		return seat
	return -1


## Only leave() releases a reservation. A disconnected owner still occupies
## the slot even though seat_device() returns -1.
func join(id: int, requested := -1, limit := Actions.SEATS) -> int:
	var pad := _connected.get(id) as Device
	limit = clampi(limit, 0, Actions.SEATS)
	if not pad or requested >= limit or is_claimant(id):
		return -1
	var seat := _seats.find(pad)
	if seat >= 0:
		return seat
	if requested >= 0:
		if _seats[requested] or requested in keyboard_seats:
			return -1
		seat = requested
	else:
		for i in preferred_seats:
			if i >= 0 and i < limit and not _seats[i] and i not in keyboard_seats:
				seat = i
				break
		if seat < 0:
			for i in limit:
				if not _seats[i] and i not in keyboard_seats:
					seat = i
					break
	if seat >= 0:
		_assign(seat, pad)
	return seat


func _assign(seat: int, pad: Device) -> void:
	var reconnect := _seats[seat] != null
	if reconnect:
		pad.remember(_seats[seat])
		_remove_claimant(pad.id)
	_seats[seat] = pad
	_refresh(seat)
	if is_inside_tree():
		print("[Pads] P%d %s (%s, device %d)" % [seat + 1, pad.label, pad.kind, pad.id])
	if reconnect:
		_update_claim()
		seat_reconnected.emit(seat)
	else:
		seat_joined.emit(seat)


func leave(seat: int) -> void:
	if seat < 0 or seat >= Actions.SEATS:
		return
	stop_rumble(seat)
	keyboard_seats.erase(seat)
	if _seats[seat]:
		# Cancel can still be down when the lobby releases this seat. Its
		# eventual button-up will have no seat to send the release to.
		_seats[seat].clear()
	_seats[seat] = null
	_refresh(seat)
	_update_claim()


func join_keyboard(seat: int) -> bool:
	if seat not in [0, 1] or _seats[seat] or seat in keyboard_seats:
		return false
	keyboard_seats.append(seat)
	keyboard_seats.sort()
	seat_joined.emit(seat)
	return true


## Close a gap between selected fighters without disconnecting a controller
## or losing its identity, held buttons and reconnection reservation.
func move_reservation(source: int, target: int) -> void:
	assert(source > target and remembered_kind(target).is_empty())
	if source in keyboard_seats:
		keyboard_seats.erase(source)
		keyboard_seats.append(target)
		keyboard_seats.sort()
	else:
		_seats[target] = _seats[source]
		_seats[source] = null
	_refresh(source)
	_refresh(target)
	_update_claim()


## SoloArena reads seat zero for actions, axes, hotplug and rumble. Lend it
## the selecting pad until the challenge menu returns. Swapping device
## objects (not instance IDs) also handles a reconnect under a new ID.
func swap_pad_slots(seat: int) -> void:
	if seat <= 0 or seat >= Actions.SEATS:
		return
	var first := _seats[0]
	_seats[0] = _seats[seat]
	_seats[seat] = first
	_refresh(0)
	_refresh(seat)
	_update_claim()


func seat_label(seat: int) -> String:
	if seat in keyboard_seats:
		return "Keyboard %d" % (seat + 1)
	return _seats[seat].label if _seats[seat] else "Empty / CPU"


func remembered_kind(seat: int) -> StringName:
	if _seats[seat]:
		return _seats[seat].kind
	return &"keyboard" if seat in keyboard_seats else &""


func disconnected(seat: int) -> bool:
	return _seats[seat] != null and _seats[seat].id < 0


func _set_prompt(kind: StringName) -> void:
	if kind != prompt_kind:
		prompt_kind = kind
		prompts_changed.emit()


func seat_device(seat: int) -> int:
	if seat < 0 or seat >= Actions.SEATS or not _seats[seat]:
		return -1
	return _seats[seat].id


func device_kind(seat: int) -> StringName:
	if seat_device(seat) >= 0:
		return _seats[seat].kind
	return &"keyboard" if seat in [0, 1] else &""


## Number of physically connected pads (including simulated ones in tests).
func connected_count() -> int:
	return _connected.size()


func pad_count() -> int:
	return connected_count()


func has_pads() -> bool:
	return not _connected.is_empty()


func event_seat(event: InputEvent) -> int:
	if event is InputEventKey:
		var key := Actions.key(event)
		for i in Actions.KEYS.size():
			if Actions.KEYS[i].has(key):
				return i
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if _connected.has(event.device):
			return _seats.find(_connected[event.device])
	return -1


func event_action(event: InputEvent) -> StringName:
	if event.is_echo():
		return &""
	if event is InputEventKey:
		var seat := event_seat(event)
		if seat >= 0:
			return Actions.KEYS[seat][Actions.key(event)]
	if event is InputEventJoypadButton:
		return Actions.BUTTONS.get(event.button_index, &"")
	return &""


# Capture the pad modifier on the button edge, even for taps shorter than
# a physics tick. R3 never changes a keyboard strike on the shared seat.
func combat_action(event: InputEvent, action: StringName) -> StringName:
	if event is InputEventJoypadButton and is_pressed(event_seat(event), &"heavy"):
		return Actions.MODIFIED.get(action, action)
	return action


func _control_press(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index in Actions.BUTTONS and (
			event.button_index not in [JOY_BUTTON_GUIDE, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_MISC1])


func _accept_device(event: InputEvent) -> bool:
	var id := event.device
	if _connected.has(id):
		return true
	var pad := _devices.get(id) as Device
	if not pad:
		# Standalone headless menu tests also send unenumerated shortcuts.
		return DisplayServer.get_name() == "headless" and not has_pads() and not get_tree().paused
	# Unmapped raw joysticks have no button count in Input.get_joy_info.
	# Motion alone cannot prove this is a controller or resume a match.
	if not pad.usable or not pad.needs_button or not _control_press(event):
		return false
	pad.needs_button = false
	_activate(pad)
	if _seats.has(pad):
		pad.claim_button = event.button_index
		return false
	return _connected.has(id)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not _accept_device(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		_received_input = true
		_set_prompt(&"keyboard")
	var seat := event_seat(event)
	var held: Dictionary
	if event is InputEventKey and seat >= 0:
		# A viewport can forward shortcuts without changing the physical
		# keyboard state. Only real key holds should steer subsequent scenes.
		if event.pressed and not (Input.is_physical_key_pressed(Actions.key(event))
				or (not event.physical_keycode and Input.is_key_pressed(event.keycode))):
			return
		held = _keys[seat]
	elif (event is InputEventJoypadButton or event is InputEventJoypadMotion) and _connected.has(event.device):
		var pad := _connected[event.device]
		if event is InputEventJoypadButton and pad.claim_button == event.button_index:
			# Its release must not queue a guard or grab release after resume.
			if not event.pressed:
				pad.claim_button = JOY_BUTTON_INVALID
			get_viewport().set_input_as_handled()
			return
		if seat < 0 and is_claimant(event.device):
			# Consume the claim before it can double as Join, Start, a menu
			# selection or a combat action on the first resumed tick.
			get_viewport().set_input_as_handled()
			if event is InputEventJoypadButton:
				_claim_input(event)
			return
		if event is InputEventJoypadMotion:
			if pad.motion(event) >= Actions.MENU_RELEASE:
				_received_input = true
				_set_prompt(pad.kind)
			if seat >= 0:
				_refresh(seat)
			elif get_tree().paused:
				get_viewport().set_input_as_handled()
			return
		if _control_press(event):
			pad.deliberate_press()
			_received_input = true
			_set_prompt(pad.kind)
		if event.button_index not in Actions.BUTTONS or event.button_index in [
				JOY_BUTTON_GUIDE, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_MISC1]:
			# Preserve raw action edges for rebinding without forwarding
			# system/capture buttons to menu or match shortcuts.
			get_viewport().set_input_as_handled()
		var joining: bool = seat < 0 and event.pressed and auto_join and (
				event.button_index == JOY_BUTTON_START or ui_action(event) == &"ui_accept")
		# In a live match a lost player's seat comes before a CPU's.
		if joining and _claim_filter.is_valid() and adopt(event.device) >= 0:
			pad.claim_button = event.button_index
			get_viewport().set_input_as_handled()
			return
		if seat < 0 and get_tree().paused:
			# An unseated pad cannot resume a pause or navigate its options.
			get_viewport().set_input_as_handled()
			return
		if joining:
			if match_join_requested.has_connections():
				match_join_requested.emit(event.device)
				get_viewport().set_input_as_handled()
				return
			seat = join(event.device)
			if seat < 0:
				seat = adopt(event.device)
		held = pad.held
	if seat < 0:
		return
	var action := event_action(event)
	if action == &"":
		return
	if event.is_pressed():
		held[action] = 1.0
	else:
		held.erase(action)
	# W and Up double as jump and vertical aim.
	if event is InputEventKey and action == &"jump":
		if event.pressed:
			held[&"move_up"] = 1.0
		else:
			held.erase(&"move_up")
	_refresh(seat)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for keys in _keys:
			keys.clear()
		for pad in _connected.values():
			pad.clear()
		for seat in Actions.SEATS:
			_refresh(seat)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		# A stick held at the rim sends nothing new. Without this the fighter would
		# stand still until the thumb moves. Buttons wait for a new press.
		for pad: Device in _connected.values():
			pad.left = pad.reads(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
			pad.right = pad.reads(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		for seat in Actions.SEATS:
			_refresh(seat)


func keyboard_direction(seat: int) -> Vector2:
	return Actions.direction(_keys[seat]) if seat in [0, 1] else Vector2.ZERO


func get_move(seat: int) -> Vector2:
	var axis := keyboard_direction(seat)
	if seat_device(seat) >= 0:
		var pad := _seats[seat]
		axis += Actions.direction(pad.held) + Actions.curve(pad.left, pad.kind, Actions.MOVE_POWER, deadzone)
	return axis.limit_length()


func get_sweep(seat: int) -> Vector2:
	var sweep := Actions.sweep_direction(_keys[seat]) if seat in [0, 1] else Vector2.ZERO
	if seat_device(seat) >= 0:
		var pad := _seats[seat]
		sweep += Actions.curve(pad.right, pad.kind, Actions.AIM_POWER, deadzone)
	return sweep.limit_length()


## True while a Free Pose key is held. E is Firefly in the solo modes, so
## only the backquote alias poses there.
func keyboard_posing(seat: int, solo := false) -> bool:
	return seat in [0, 1] and (_keys[seat].has(&"pose_alt") or (not solo and _keys[seat].has(&"pose")))


## True while Free Pose is held on the seat's trigger or keys.
func posing(seat: int, solo := false) -> bool:
	return keyboard_posing(seat, solo) or (seat_device(seat) >= 0 and _seats[seat].held.has(&"pose"))


## "AIM with the left stick". The right stick only fills in
## while the left one rests.
func get_aim(seat: int) -> Vector2:
	var move := get_move(seat)
	return get_sweep(seat) if move.is_zero_approx() else move


func running(seat: int, movement: float) -> bool:
	if absf(movement) <= .05:
		return false
	if is_pressed(seat, &"run"):
		return true
	if keyboard_direction(seat).x != 0:
		return false
	# Test the original physical threshold before response shaping.
	if seat_device(seat) >= 0:
		var pad := _seats[seat]
		var raw := Actions.direction(pad.held)
		if pad.left.length() > Actions.inner_radius(pad.kind, deadzone):
			raw += pad.left
		movement = raw.limit_length().x
	return absf(movement) > Actions.THRESHOLDS.x


## A run that has begun goes on with less tilt than running() asks for. Keys have no
## tilt: there the run key alone decides.
func keeps_running(seat: int, movement: float) -> bool:
	return absf(movement) >= Actions.C_RUN_OFF and seat_device(seat) >= 0 and keyboard_direction(seat).x == 0


func is_pressed(seat: int, action: StringName) -> bool:
	return seat >= 0 and seat < Actions.SEATS and _strengths[seat].has(action)


func _refresh(seat: int) -> void:
	var next := {}
	if seat in [0, 1]:
		next.merge(_keys[seat])
	if seat_device(seat) >= 0:
		next.merge(_seats[seat].held)
	var move := get_move(seat)
	var aim := get_aim(seat)
	_directions(next, "move_", move)
	_directions(next, "aim_", aim)
	# Canonicalize after key releases and axis erases before emitting
	# simultaneous action edges. Old was sorted on the preceding refresh.
	next.sort()
	var old: Dictionary = _strengths[seat]
	_strengths[seat] = next
	for action in old:
		if not next.has(action):
			Input.action_release(Actions.action_name(seat, action))
			action_released.emit(seat, action)
	for action in next:
		if old.get(action, 0) != next[action]:
			Input.action_press(Actions.action_name(seat, action), float(next[action]))
			if not old.has(action):
				action_pressed.emit(seat, action)


func _directions(actions: Dictionary, prefix: String, axis: Vector2) -> void:
	var values := [-axis.x, axis.x, -axis.y, axis.y]
	for i in 4:
		var action := StringName(prefix + Actions.DIRECTIONS[i])
		if values[i] > 0:
			actions[action] = values[i]
		else:
			actions.erase(action)


func ui_action(event: InputEvent, circle_selects := swap_confirm_back, solo := false) -> StringName:
	if event is InputEventJoypadMotion:
		return event.get_meta(&"pads_ui", &"")
	if not event.is_pressed() or event.is_echo():
		return &""
	if event is InputEventJoypadButton:
		var button := event_action(event)
		if button in [&"jump", &"guard"]:
			return &"ui_accept" if (button == &"guard") == circle_selects else &"ui_cancel"
		return Actions.UI_BUTTONS.get(button, &"")
	if event is InputEventKey:
		var key := Actions.key(event)
		if solo and key in [KEY_W, KEY_S]:
			return &"ui_up" if key == KEY_W else &"ui_down"
		if Actions.UI_KEYS.has(key):
			return Actions.UI_KEYS[key]
	for action in [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		if event.is_action_pressed(action):
			return action
	return &""


func solo_command(event: InputEvent, reviewing: bool) -> StringName:
	if event.is_echo():
		return &""
	if event is InputEventKey:
		var key := Actions.key(event)
		if Actions.SOLO_KEYS.has(key):
			return Actions.SOLO_KEYS[key]
		if event_seat(event) != 0:
			return &""
	elif event_seat(event) != 0:
		return &""
	var action := event_action(event)
	if event is InputEventJoypadButton:
		if reviewing and swap_confirm_back and action in [&"jump", &"guard"]:
			return &"jump" if action == &"guard" else &"guard"
		if Actions.SOLO_PAD.has(action):
			return Actions.SOLO_PAD[action]
	return action if action in Actions.COMBAT else &""


static func _readable_config(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() <= SETTINGS_MAX_BYTES


func load_settings(path := SETTINGS) -> void:
	var config := ConfigFile.new()
	var error: Error = ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(path):
		error = config.load(path) if _readable_config(path) else ERR_FILE_CORRUPT
	var raw_overscan: Variant = config.get_value("input", "overscan_step", 2)
	if raw_overscan is int:
		overscan = raw_overscan
	elif raw_overscan is float and is_finite(raw_overscan) and raw_overscan == floorf(raw_overscan):
		overscan = int(raw_overscan)
	else:
		overscan = 2
	var raw_swap: Variant = config.get_value("input", "swap_confirm_back", false)
	swap_confirm_back = raw_swap if raw_swap is bool else false
	var raw_rumble: Variant = config.get_value("input", "rumble", true)
	rumble_enabled = raw_rumble if raw_rumble is bool else true
	var raw_intensity: Variant = config.get_value("input", "rumble_intensity", 1.0)
	if (raw_intensity is float or raw_intensity is int) and is_finite(float(raw_intensity)):
		rumble_intensity = float(raw_intensity)
	else:
		rumble_intensity = 1.0
	var raw_deadzone: Variant = config.get_value("input", "deadzone", "Default")
	deadzone = maxi(0, DEADZONES.find(raw_deadzone)) if raw_deadzone is String else 0
	if error == ERR_FILE_NOT_FOUND:
		save_settings(path)


func save_settings(path := SETTINGS) -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path) and _readable_config(path):
		config.load(path) # Preserve other sections.
	config.set_value("input", "overscan_step", overscan)
	config.set_value("input", "swap_confirm_back", swap_confirm_back)
	config.set_value("input", "rumble", rumble_enabled)
	config.set_value("input", "rumble_intensity", rumble_intensity)
	config.set_value("input", "deadzone", DEADZONES[deadzone])
	var target := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var pending := target + ".tmp"
	var error := config.save(pending)
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return error


func rumble(seat: int, weak: float, strong: float, duration: float) -> void:
	var id := seat_device(seat)
	if rumble_enabled and rumble_intensity > 0 and id >= 0:
		_start_joy_vibration(id, clampf(weak, 0, 1) * rumble_intensity,
				clampf(strong, 0, 1) * rumble_intensity, maxf(duration, 0))


func _start_joy_vibration(id: int, weak: float, strong: float, duration: float) -> void:
	Input.start_joy_vibration(id, weak, strong, duration)


func stop_rumble(seat: int) -> void:
	var id := seat_device(seat)
	if id >= 0:
		Input.stop_joy_vibration(id)


func rumble_preset(seat: int, preset: StringName) -> void:
	if RUMBLE.has(preset):
		var pulse: Vector3 = RUMBLE[preset]
		rumble(seat, pulse.x, pulse.y, pulse.z)


# Simulation only substitutes enumeration. Events take the normal viewport path.
func simulate_connect(id: int, pad_name: String, guid := "", vendor := 0, product := 0,
		serial := "", path := "", raw_name := "", button_count := -1, mapped := true) -> void:
	_attach(Device.new(id, pad_name, guid, {"vendor_id": vendor, "product_id": product,
			"serial_number": serial, "path": path, "raw_name": raw_name,
			"button_count": button_count, "mapped": mapped}))


func simulate_disconnect(id: int) -> void:
	_detach(id)
	# SDL normally clears Godot's raw device cache on removal. Synthetic pads
	# bypass SDL, so neutralize that cache *after* testing the router's cleanup.
	for button in Actions.BUTTONS:
		if Input.is_joy_button_pressed(id, button):
			simulate_button(id, button, false)
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		if Input.get_joy_axis(id, axis) != 0:
			simulate_motion(id, axis, 0.0)


func simulate_button(id: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func simulate_motion(id: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
