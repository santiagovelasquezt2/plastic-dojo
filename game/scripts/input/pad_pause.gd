extends Node
## Lives only for the duration of a match. A manual pause survives hotplug,
## and an automatic pause lasts until every missing player is back.

signal exit_requested
signal changed(manual: bool, missing: Array)
signal menu_input(event: InputEvent)
signal interrupted(seat: int)

const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")

var players := 2
var bot_seats: Array[int] = []
var roster_locked := false
var _missing := {}
var _reported_missing: Array = []
var _manual := false
var _owns_pause := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	pads.seat_disconnected.connect(_disconnected)
	pads.seat_reconnected.connect(_reconnected)
	pads.seat_rerouted.connect(_rerouted)
	pads.connections_settled.connect(_settled)
	pads.action_released.connect(_released)


func _exit_tree() -> void:
	if is_instance_valid(pads):
		pads.set_claim_filter(Callable())
	if _owns_pause:
		get_tree().paused = false


## Called after the HUD subscribes. A lobby owner may have lost their
## connection before the match and its pause node existed.
func check_reservations() -> void:
	pads.set_claim_filter(_human_seat)
	for seat in players:
		if pads.disconnected(seat) and not _missing.has(seat):
			_disconnected(seat)


func _human_seat(seat: int) -> bool:
	return seat < players and seat not in bot_seats


func pause() -> void:
	if not _manual:
		VoiceBank.cue(&"pause.open")
	_manual = true
	_update()


func resume(ending := false) -> void:
	if _manual or (_owns_pause and ending):
		VoiceBank.cue(&"pause.end" if ending else &"pause.resume")
	_manual = false
	_update()


func replace_missing(seat: int) -> void:
	_reconnected(seat)


func quit_to_menu() -> void:
	# This node can still receive signals until the queued scene exits.
	players = 0
	_missing.clear()
	resume(true)
	exit_requested.emit()


func _disconnected(seat: int) -> void:
	if _human_seat(seat) and not _missing.has(seat):
		print("[Pads] P%d disconnected" % (seat + 1))
		_missing[seat] = true
		interrupted.emit(seat)
		if not pads.reconciling:
			_update()


func _reconnected(seat: int) -> void:
	if _missing.erase(seat) and not pads.reconciling:
		_update()


func _rerouted(seat: int) -> void:
	if _human_seat(seat):
		interrupted.emit(seat)


func _settled() -> void:
	# A same-frame index swap clears stale controls without briefly opening
	# a disconnect card or closing Controller Settings during manual pause.
	_missing.sort()
	if _reported_missing != _missing.keys():
		_update()


func _released(seat: int, action: StringName) -> void:
	# The match cannot consume releases while paused. Preserve the other
	# players' grips and guards if they are still held when play resumes.
	if _owns_pause and seat < players and seat not in bot_seats and action in [&"grab", &"guard", &"firefly", &"move_down", &"taunt", &"lightning_ball", &"meditate"]:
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
	_missing.sort()
	_reported_missing = _missing.keys()
	changed.emit(_manual, _reported_missing)


func _unhandled_input(event: InputEvent) -> void:
	if not _owns_pause or event.is_echo():
		return
	if roster_locked and event is not InputEventKey and pads.event_seat(event) in bot_seats:
		get_viewport().set_input_as_handled()
		return
	if menu_input.has_connections():
		get_viewport().set_input_as_handled()
		menu_input.emit(event)
		return
	if not event.is_pressed():
		return
	var action := pads.ui_action(event)
	if action == &"ui_cancel":
		get_viewport().set_input_as_handled()
		quit_to_menu()
	elif pads.event_action(event) == &"pause" or action == &"ui_accept":
		get_viewport().set_input_as_handled()
		resume()
