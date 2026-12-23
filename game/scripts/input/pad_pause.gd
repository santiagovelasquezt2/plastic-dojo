extends Node
## Lives only for the duration of a match. A manual pause survives hotplug,
## and an automatic pause lasts until every missing player is back.

signal exit_requested
signal interrupted(seat: int)

const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")

var players := 2
var bot_seats: Array[int] = []
var _missing := {}
var _manual := false
var _owns_pause := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	pads.seat_disconnected.connect(_disconnected)
	pads.seat_reconnected.connect(_reconnected)
	pads.action_released.connect(_released)


func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false


func pause() -> void:
	_manual = true
	_update()


func _disconnected(seat: int) -> void:
	if seat < players and seat not in bot_seats:
		print("[Pads] P%d disconnected" % (seat + 1))
		_missing[seat] = true
		interrupted.emit(seat)
		_update()


func _reconnected(seat: int) -> void:
	if _missing.erase(seat):
		_update()


func _released(seat: int, action: StringName) -> void:
	# The match cannot consume releases while paused. Preserve the other
	# players' grips and guards if they are still held when play resumes.
	if _owns_pause and seat < players and seat not in bot_seats and action in [&"grab", &"guard", &"firefly", &"move_down"]:
		interrupted.emit(seat)


func _update() -> void:
	if _manual or not _missing.is_empty():
		if not get_tree().paused:
			_owns_pause = true
			get_tree().paused = true
			print("[Pads] Paused. Reconnect missing pads, or use Back to exit.")
	elif _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not _owns_pause or not event.is_pressed() or event.is_echo():
		return
	var action := pads.ui_action(event)
	if action == &"ui_cancel":
		get_viewport().set_input_as_handled()
		_missing.clear()
		_manual = false
		_update()
		exit_requested.emit()
	elif pads.event_action(event) == &"pause" or action == &"ui_accept":
		get_viewport().set_input_as_handled()
		_manual = false
		_update()
