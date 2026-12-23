extends RefCounted
## One connection's identity and live controls. Never poll Godot's cached axes
## after unplugging a device. The next connection can reuse its integer ID.

const Actions := preload("res://scripts/input/input_actions.gd")
const SONY_PRODUCTS := [0x0ce6, 0x0df2, 0x05c4, 0x09cc, 0x0ba0, 0x0268]

var id: int
var label: String
var guid: String
var serial: String
var kind: StringName
var held := {}
var left := Vector2.ZERO
var right := Vector2.ZERO
var _triggers := {}
var _navigation := {}


func _init(device: int, pad_name: String, pad_guid: String, info: Dictionary) -> void:
	id = device
	label = pad_name
	guid = pad_guid.to_lower()
	serial = info.get("serial_number", "")
	kind = classify(label + " " + str(info.get("raw_name", "")), guid,
		info.get("vendor_id", 0), info.get("product_id", 0))


static func classify(pad_name: String, pad_guid: String, vendor: int, product: int) -> StringName:
	# SDL GUIDs store USB VID and PID in little endian at bytes 4 and 8.
	var hex := pad_guid.replace("-", "").strip_edges()
	if hex.length() == 32 and hex.is_valid_hex_number():
		if vendor <= 0:
			vendor = (hex.substr(10, 2) + hex.substr(8, 2)).hex_to_int()
		if product <= 0:
			product = (hex.substr(18, 2) + hex.substr(16, 2)).hex_to_int()
	if vendor == 0x054c and product in SONY_PRODUCTS:
		return &"playstation"
	if vendor == 0x045e or pad_guid.to_lower().begins_with("__xinput"):
		return &"xbox"
	var compact := pad_name.to_lower().replace(" ", "").replace("-", "").replace("_", "")
	for token in ["dualsense", "dualshock", "playstation", "ps5controller", "ps4controller", "ps3controller"]:
		if token in compact:
			return &"playstation"
	if "sony" in compact and "wirelesscontroller" in compact:
		return &"playstation"
	if "xbox" in compact or "xinput" in compact or "x360" in compact or "microsoftwirelesscontroller" in compact:
		return &"xbox"
	if vendor == 0x057e or "nintendo" in compact or "switchpro" in compact or "joycon" in compact:
		return &"switch"
	return &"generic"


func matches(other: RefCounted) -> bool:
	if not serial.is_empty() and not other.serial.is_empty():
		return serial == other.serial
	return label == other.label and guid == other.guid


func clear() -> void:
	held.clear()
	left = Vector2.ZERO
	right = Vector2.ZERO
	_triggers.clear()
	_navigation.clear()


func motion(event: InputEventJoypadMotion) -> void:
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
			if value >= Actions.TRIGGER_PRESS:
				_triggers[event.axis] = true
			elif value <= Actions.TRIGGER_RELEASE:
				_triggers.erase(event.axis)
			if _triggers.is_empty():
				held.erase(&"pose")
			else:
				held[&"pose"] = 1.0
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
