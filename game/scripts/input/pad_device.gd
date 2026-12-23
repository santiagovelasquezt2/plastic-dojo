extends RefCounted
## One connection's identity and live controls. Never poll Godot's cached axes
## after unplugging a device. The next connection can reuse its integer ID.

const Actions := preload("res://scripts/input/input_actions.gd")
const SONY_PRODUCTS := [0x0ce6, 0x0df2, 0x05c4, 0x09cc, 0x0ba0, 0x0268]

var id: int
var label: String
var guid: String
var serial: String
var path: String
var kind: StringName
var model: StringName
# Keep transport history with the reservation, including when Solo borrows it.
# A true entry requires a unit identifier on that name/GUID combination.
var _transport: String
var _transports: Dictionary[String, bool] = {}
var _paths: Dictionary[String, bool] = {}
# Only disconnected reservations hold candidates. IDs are valid for one
# connection and are removed on detach or assignment.
var claimants: Array[int] = []
var _ambiguous_alias := false
var _shared_transports: Dictionary[String, bool] = {}
var claim_button := JOY_BUTTON_INVALID
var _signed_triggers := {}
var held := {}
var left := Vector2.ZERO
var right := Vector2.ZERO
var _triggers := {}
var _navigation := {}


func _init(device: int, pad_name: String, pad_guid: String, info: Dictionary) -> void:
	id = device
	label = pad_name.strip_edges()
	guid = pad_guid.strip_edges().to_lower()
	serial = str(info.get("serial_number", "")).strip_edges().to_lower()
	path = str(info.get("path", info.get("device_path", ""))).strip_edges()
	var raw := str(info.get("raw_name", "")).strip_edges()
	if label.is_empty():
		label = raw
	_transport = _compact(label) + "|" + guid
	_transports[_transport] = not serial.is_empty() or not path.is_empty()
	if not path.is_empty():
		_paths[path] = true
	var names := _compact(label + " " + raw)
	var ids := _usb_ids(guid, info.get("vendor_id", 0), info.get("product_id", 0))
	kind = _family(names, guid, ids)
	model = _model(names, ids)


static func _compact(value: String) -> String:
	return value.to_lower().replace(" ", "").replace("-", "").replace("_", "")


static func _usb_ids(pad_guid: String, vendor: int, product: int) -> Vector2i:
	# SDL GUIDs store USB VID and PID in little endian at bytes 4 and 8.
	var hex := pad_guid.replace("-", "").strip_edges()
	if hex.length() == 32 and hex.is_valid_hex_number():
		if vendor <= 0:
			vendor = (hex.substr(10, 2) + hex.substr(8, 2)).hex_to_int()
		if product <= 0:
			product = (hex.substr(18, 2) + hex.substr(16, 2)).hex_to_int()
	return Vector2i(vendor, product)


static func classify(pad_name: String, pad_guid: String, vendor: int, product: int) -> StringName:
	return _family(_compact(pad_name), pad_guid.to_lower(), _usb_ids(pad_guid, vendor, product))


static func _family(compact: String, pad_guid: String, ids: Vector2i) -> StringName:
	if ids.x == 0x054c and ids.y in SONY_PRODUCTS:
		return &"playstation"
	if ids.x == 0x045e or pad_guid.begins_with("__xinput"):
		return &"xbox"
	if ids.x == 0x057e:
		return &"switch"
	for token in ["dualsense", "dualshock", "playstation", "ps5controller", "ps4controller", "ps3controller"]:
		if token in compact:
			return &"playstation"
	if "sony" in compact and "wirelesscontroller" in compact:
		return &"playstation"
	if "xbox" in compact or "xinput" in compact or "x360" in compact or "microsoftwirelesscontroller" in compact:
		return &"xbox"
	if "nintendo" in compact or "switchpro" in compact or "joycon" in compact:
		return &"switch"
	return &"generic"


# Restrict transport aliases to compatible models. A DS4 is not a PS5
# controller, even though both display the same face glyphs.
func _model(names: String, ids: Vector2i) -> StringName:
	match kind:
		&"playstation":
			if "dualsenseedge" in names or ids.y == 0x0df2:
				return &"edge"
			if "ps5" in names or "dualsense" in names or ids.y == 0x0ce6:
				return &"ps5"
			if "ps4" in names or "dualshock4" in names or ids.y in [0x05c4, 0x09cc, 0x0ba0]:
				return &"ps4"
		&"xbox":
			if "360" in names or ids.y == 0x028e:
				return &"360"
			if "elite" in names:
				return &"elite"
			if "series" in names or ids.y in [0x0b12, 0x0b13]:
				return &"series"
			if "xboxone" in names or ids.y in [0x02d1, 0x02dd, 0x02e0, 0x02fd]:
				return &"one"
			if "xboxwirelesscontroller" in names:
				return &"wireless"
		&"switch":
			if "procontroller" in names or ids.y == 0x2009:
				return &"pro"
	return &""


enum Match { NONE, ALIAS, EXACT, PATH, SERIAL }


func remember(old: RefCounted) -> void:
	if serial.is_empty():
		serial = old.serial
	_transports.merge(old._transports)
	_paths.merge(old._paths)


func mark_ambiguous(other: RefCounted) -> void:
	_ambiguous_alias = true
	for key in _transports:
		if not _transports[key] and other._transports.get(key) == false:
			_shared_transports[key] = true


func needs_claim(pad: RefCounted, evidence: Match) -> bool:
	# A previous tie on Bluetooth does not override a unique USB identity.
	return (evidence == Match.ALIAS and _ambiguous_alias) or (
			evidence == Match.EXACT and _shared_transports.has(pad._transport))


func identity_match(old: RefCounted) -> Match:
	if kind != old.kind:
		return Match.NONE
	# A conflicting hardware identifier vetoes even an exact model match.
	if not serial.is_empty() and not old.serial.is_empty():
		return Match.SERIAL if serial == old.serial else Match.NONE
	if not path.is_empty() and not old._paths.is_empty():
		return Match.PATH if old._paths.has(path) else Match.NONE
	if old._transports.has(_transport):
		# A different or missing unit ID on an otherwise identical transport
		# is not evidence that this is the same controller.
		if old._transports[_transport] or _transports[_transport]:
			return Match.NONE
		return Match.EXACT
	if model.is_empty() or old.model.is_empty():
		return Match.NONE
	if model != old.model and not (kind == &"xbox" and &"wireless" in [model, old.model]
			and (model in [&"one", &"series"] or old.model in [&"one", &"series"])):
		return Match.NONE
	# A new GUID alone might belong to a second pad. Require a known name
	# variant or the SDL bus changing between Bluetooth (05) and USB (03).
	if _compact(label) != _compact(old.label) or (guid.left(4) in ["0300", "0500"] and old.guid.left(4) in ["0300", "0500"]
			and guid.left(4) != old.guid.left(4)):
		return Match.ALIAS
	return Match.NONE


func clear() -> void:
	claim_button = JOY_BUTTON_INVALID
	held.clear()
	left = Vector2.ZERO
	right = Vector2.ZERO
	_triggers.clear()
	_navigation.clear()


# SDL maps the raw HID axes to Godot's right stick and trigger constants.
# Mapped triggers already rest at zero. Only rescale an axis if this
# connection has actually reported a signed rest value.
func motion(event: InputEventJoypadMotion) -> float:
	var value := event.axis_value
	match event.axis:
		JOY_AXIS_LEFT_X:
			left.x = value
		JOY_AXIS_LEFT_Y:
			left.y = -value
		JOY_AXIS_RIGHT_X:
			right.x = value
		JOY_AXIS_RIGHT_Y:
			right.y = -value
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			if value < -.5:
				_signed_triggers[event.axis] = true
			if _signed_triggers.has(event.axis):
				value = (value + 1.0) * .5
			if value >= Actions.TRIGGER_PRESS:
				_triggers[event.axis] = true
			elif value <= Actions.TRIGGER_RELEASE:
				_triggers.erase(event.axis)
			if _triggers.is_empty():
				held.erase(&"pose")
			else:
				held[&"pose"] = 1.0
		_:
			return 0.0
	# Only navigate once per deflection. Re-arm at centre or on reversal.
	if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if absf(value) <= Actions.MENU_RELEASE:
			_navigation.erase(event.axis)
		elif absf(value) >= Actions.MENU_PRESS and _navigation.get(event.axis, 0) != signf(value):
			_navigation[event.axis] = signf(value)
			if event.axis == JOY_AXIS_LEFT_X:
				event.set_meta(&"pads_ui", &"ui_left" if value < 0 else &"ui_right")
			else:
				event.set_meta(&"pads_ui", &"ui_up" if value < 0 else &"ui_down")
	return absf(value)
