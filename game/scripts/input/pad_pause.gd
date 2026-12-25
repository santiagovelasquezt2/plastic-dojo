extends Node
## Lives only for the duration of a match. Only a player pauses. Losing a pad
## clears its held input and keeps its seat; play goes on and shows nothing.

signal exit_requested
signal changed(manual: bool)
signal menu_input(event: InputEvent)
signal interrupted(seat: int)

const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")

var players := 2
var bot_seats: Array[int] = []
var roster_locked := false
var _manual := false
var _owns_pause := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	pads.seat_disconnected.connect(_interrupt)
	pads.seat_rerouted.connect(_interrupt)
	pads.action_released.connect(_released)


func _exit_tree() -> void:
	if is_instance_valid(pads):
		pads.set_claim_filter(Callable())
	if _owns_pause:
		get_tree().paused = false


## Called after the HUD subscribes. Limits seat recovery to this match's humans.
func check_reservations() -> void:
	pads.set_claim_filter(_human_seat)


func _human_seat(seat: int) -> bool:
	return seat < players and seat not in bot_seats


func pause() -> void:
	if not _manual:
		VoiceBank.cue(&"pause.open")
	_manual = true
	_update()


func resume(ending := false) -> void:
	if _manual:
		VoiceBank.cue(&"pause.end" if ending else &"pause.resume")
	_manual = false
	_update()


func quit_to_menu() -> void:
	# This node can still receive signals until the queued scene exits.
	players = 0
	resume(true)
	exit_requested.emit()


func _interrupt(seat: int) -> void:
	if _human_seat(seat):
		interrupted.emit(seat)


func _released(seat: int, action: StringName) -> void:
	# The match cannot consume releases while paused. Preserve the other
	# players' grips and guards if they are still held when play resumes.
	if _owns_pause and seat < players and seat not in bot_seats and action in [&"grab", &"guard", &"firefly", &"move_down", &"taunt", &"lightning_ball", &"meditate"]:
		interrupted.emit(seat)


func _update() -> void:
	if _manual:
		if not get_tree().paused:
			_owns_pause = true
			get_tree().paused = true
	elif _owns_pause:
		_owns_pause = false
		get_tree().paused = false
	changed.emit(_manual)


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
