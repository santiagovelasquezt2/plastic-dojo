extends SceneTree
## Saving / Creating / Highscore / Reset modal. Run with --fixed-fps 60 and 120.

const Modal := preload("res://scripts/ui/save_indicator_modal.gd")
const TV := preload("res://scripts/ui/tv_layout.gd")

var _checks := 0
var _failures := 0
var _rate := 60
var _pads: Node
var _done: Array = []
var _cancels := 0
var _resets := 0
var _leaked: Array = []


# Record the real draw calls, also on the headless renderer.
class Probe extends Modal:
	var labels := []
	var spinners := []

	func _draw() -> void:
		labels.clear()
		spinners.clear()
		super()

	func _label(text: String, center: Vector2, height: int, ink: Color, edge := Color.TRANSPARENT,
			max_width := 720.0, aspect := .8, shadow := Color.TRANSPARENT) -> void:
		var width := face.get_string_size(text, 0, -1, height).x
		width *= minf(aspect, max_width / maxf(width, 1))
		labels.append([text, Rect2(center - Vector2(width, height) / 2, Vector2(width, height))])
		super(text, center, height, ink, edge, max_width, aspect, shadow)

	func _draw_yin_yang(center: Vector2, radius: float, alpha := 1.0) -> void:
		spinners.append(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2))
		super(center, radius, alpha)

	func texts() -> Array:
		return labels.map(func(entry: Array) -> String: return entry[0])


class Listener extends Node:
	var presses := 0
	var releases := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey:
			if event.pressed:
				presses += 1
			else:
				releases += 1


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool, reason: String) -> void:
	_checks += 1
	if not value:
		printerr("[SAVE_MODAL] FAIL ", reason)
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _make(parent: Node = null) -> Probe:
	var modal := Probe.new()
	(parent if parent else root as Node).add_child(modal)
	modal.completed.connect(func(mode: int) -> void: _done.append(mode))
	modal.cancelled.connect(func() -> void: _cancels += 1)
	modal.reset_confirmed.connect(func() -> void: _resets += 1)
	return modal


func _key(key: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	root.push_input(event)


func _tap(key: Key) -> void:
	_key(key)
	_key(key, false)


## Frames from now until the dialog closes.
func _frames_to_close(modal: Modal) -> int:
	var count := 0
	while modal.is_open() and count < _rate * 10:
		await process_frame
		count += 1
	return count


func _run() -> void:
	_pads = root.get_node("Pads")
	await process_frame
	_rate = roundi(1.0 / root.get_process_delta_time())
	_expect(_rate in [60, 120], "run with --fixed-fps 60 or 120, got %d" % _rate)
	Engine.physics_ticks_per_second = _rate
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await _test_modes()
	await _test_spin()
	await _test_hold()
	await _test_animation()
	await _test_reset()
	await _test_input_block()
	await _test_layout()
	_test_yin_outline()
	for node in _leaked:
		node.queue_free()
	await _frames(3)
	_expect(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "orphan nodes")
	if _failures == 0:
		print("[SAVE_MODAL] PASS %d checks at %d Hz" % [_checks, _rate])
	quit(0 if _failures == 0 else 1)


func _test_modes() -> void:
	var headings := {
		Modal.Mode.SAVING: "Saving Game",
		Modal.Mode.CREATING: "Creating Save Game",
		Modal.Mode.HIGHSCORE: "Registering Highscore",
		Modal.Mode.RESET_CONFIRM: "Reset to Defaults",
	}
	for mode in headings:
		var modal := _make()
		_expect(not modal.visible and not modal.is_open(), "hidden before open")
		_expect(modal.get_child_count() == 0, "no child nodes")
		_expect(modal.open(mode), "open %d" % mode)
		await _frames(_rate / 2)
		var texts := modal.texts()
		_expect(modal.visible and headings[mode] in texts, "%s drawn: %s" % [headings[mode], texts])
		if mode == Modal.Mode.RESET_CONFIRM:
			_expect("Yes" in texts and "No" in texts and modal.spinners.is_empty(), "question state")
		else:
			_expect(" ".join(Modal.HDD_LINES) == Modal.HDD_NOTICE, "notice wrap")
			for line in Modal.HDD_LINES:
				_expect(line in texts, "HDD notice in mode %d" % mode)
			_expect(modal.spinners.size() == 1, "one spinner in mode %d" % mode)
		modal.queue_free()
	await process_frame


func _test_spin() -> void:
	var modal := _make()
	modal.open(Modal.Mode.SAVING)
	await process_frame
	var last := modal.angle
	var total := 0.0
	var steady := true
	for i in _rate * 3 / 4:
		await process_frame
		var step := fposmod(modal.angle - last, TAU)
		steady = steady and is_equal_approx(step, Modal.SPIN_SPEED / _rate)
		total += step
		last = modal.angle
	# The same angle for 0.75 s of game time at either rate.
	_expect(steady, "even spin step")
	_expect(absf(total - Modal.SPIN_SPEED * .75) < .001, "0.75 s spin %f" % total)
	modal.queue_free()
	await process_frame


func _test_hold() -> void:
	_done.clear()
	var modal := _make()
	modal.open(Modal.Mode.SAVING)
	modal.finish() # The write ends in the same frame as open.
	_expect(not modal.open(Modal.Mode.HIGHSCORE), "busy dialog refuses a second open")
	var frames: int = await _frames_to_close(modal)
	var want := Modal.ENTER_TIME + Modal.MIN_HOLD + Modal.LEAVE_TIME
	_expect(absf(float(frames) / _rate - want) <= 2.0 / _rate, "lifetime %f" % (float(frames) / _rate))
	_expect(_done == [Modal.Mode.SAVING], "completed once %s" % [_done])
	_expect(not modal.visible, "hidden after completed")
	modal.finish()
	await _frames(5)
	_expect(_done.size() == 1, "no second completed")

	# A slow write keeps the dialog, then leaves at once.
	_done.clear()
	modal.open(Modal.Mode.HIGHSCORE)
	await _frames(_rate * 4)
	_expect(modal.phase == Modal.Phase.SHOWN and _done.is_empty(), "stays until finish")
	modal.finish()
	frames = await _frames_to_close(modal)
	_expect(absf(float(frames) / _rate - Modal.LEAVE_TIME) <= 2.0 / _rate, "late finish")
	_expect(_done == [Modal.Mode.HIGHSCORE], "completed highscore")

	# One huge hitch frame cannot eat the hold.
	_done.clear()
	modal.open(Modal.Mode.CREATING)
	modal.finish()
	modal.advance(30.0)
	_expect(modal.is_open() and _done.is_empty(), "hitch does not flash the dialog")
	# Same duration from pure deltas at both rates.
	for rate in [60, 120]:
		while modal.is_open():
			modal.advance(.1)
		modal.open(Modal.Mode.SAVING)
		modal.finish()
		var steps := 0
		while modal.is_open():
			modal.advance(1.0 / rate)
			steps += 1
		_expect(absf(float(steps) / rate - want) <= 2.0 / rate, "%d Hz deltas %f" % [rate, float(steps) / rate])

	# Saving must run while the match tree is paused.
	paused = true
	modal.open(Modal.Mode.SAVING)
	modal.finish()
	await _frames_to_close(modal)
	_expect(not modal.is_open(), "runs while paused")
	paused = false
	modal.queue_free()
	await process_frame


func _test_animation() -> void:
	var modal := _make()
	modal.open(Modal.Mode.SAVING)
	_expect(modal.slide_offset() < -Modal.PANEL.end.y, "starts above the screen")
	var last := modal.slide_offset()
	var down := true
	while modal.phase == Modal.Phase.ENTER:
		await process_frame
		down = down and modal.slide_offset() >= last
		last = modal.slide_offset()
	_expect(down and is_zero_approx(modal.slide_offset()), "slides down to rest")
	modal.finish()
	while modal.phase == Modal.Phase.SHOWN:
		await process_frame
	var up := true
	last = 0.0
	while modal.is_open():
		up = up and modal.slide_offset() <= last
		last = modal.slide_offset()
		await process_frame
	_expect(up and last < -100.0, "retracts upward %f" % last)
	modal.queue_free()
	await process_frame


func _test_reset() -> void:
	var modal := _make()
	for key in [KEY_ENTER, KEY_ESCAPE]:
		_done.clear()
		_cancels = 0
		_resets = 0
		modal.open(Modal.Mode.RESET_CONFIRM)
		_expect(modal.cursor == 1, "default is No")
		modal.finish()
		_tap(KEY_ENTER) # Too early: the question has not landed.
		await _frames(_rate / 2)
		_expect(modal.asking and modal.phase == Modal.Phase.SHOWN, "waits for an answer")
		_tap(key)
		await _frames_to_close(modal)
		_expect(_cancels == 1 and _resets == 0 and _done.is_empty(), "safe cancel by %d" % key)

	_done.clear()
	_cancels = 0
	_resets = 0
	modal.open(Modal.Mode.RESET_CONFIRM)
	await _frames(_rate / 2)
	_tap(KEY_UP)
	_expect(modal.cursor == 0, "cursor to Yes")
	_tap(KEY_ENTER)
	_expect(_resets == 1 and not modal.asking, "reset confirmed once")
	await _frames(2)
	_expect("Resetting Save Data" in modal.texts(), "progress heading")
	_tap(KEY_ENTER)
	_tap(KEY_ESCAPE)
	await _frames(_rate * 3)
	_expect(_resets == 1 and _cancels == 0 and modal.is_open(), "input ignored while resetting")
	modal.finish()
	await _frames_to_close(modal)
	_expect(_done == [Modal.Mode.RESET_CONFIRM], "completed reset")

	# A handler that finishes inside the signal still gets the full hold.
	_done.clear()
	modal.reset_confirmed.connect(modal.finish)
	modal.open(Modal.Mode.RESET_CONFIRM)
	await _frames(_rate / 2)
	_tap(KEY_UP)
	_tap(KEY_ENTER)
	var frames: int = await _frames_to_close(modal)
	_expect(float(frames) / _rate >= Modal.MIN_HOLD, "hold restarts after Yes %d" % frames)

	# Pad: swapped confirm/back still cannot wipe from the default.
	_cancels = 0
	_resets = 0
	_pads.simulate_connect(0, "PS5 Controller", "050000004c050000e60c000000010000", 0, 0, "ps-a")
	_pads.join(0)
	modal.open(Modal.Mode.RESET_CONFIRM)
	await _frames(_rate / 2)
	for button in [JOY_BUTTON_A, JOY_BUTTON_B]:
		_pads.simulate_button(0, button, true)
		_pads.simulate_button(0, button, false)
		await process_frame
	await _frames_to_close(modal)
	_expect(_cancels == 1 and _resets == 0, "pad default is safe %d %d" % [_cancels, _resets])
	_pads.leave(0)
	_pads.simulate_disconnect(0)
	modal.queue_free()
	await process_frame


func _test_input_block() -> void:
	var listener := Listener.new()
	root.add_child(listener)
	var modal := _make()
	_tap(KEY_ENTER)
	_expect(listener.presses == 1 and listener.releases == 1, "closed dialog ignores input")
	modal.open(Modal.Mode.SAVING)
	await process_frame
	_tap(KEY_ENTER)
	_expect(listener.presses == 1, "press blocked while saving")
	_expect(listener.releases == 2, "release passes")
	modal.queue_free()
	listener.queue_free()
	await process_frame


func _test_layout() -> void:
	var safe := Rect2(Modal.BASE * .05, Modal.BASE * .9)
	var modal := _make()
	_expect(modal.scale.is_equal_approx(TV.factor(_pads.overscan)), "safe-area scale")
	_expect(modal.size.is_equal_approx(root.get_visible_rect().size), "fills the viewport")
	var before: int = _pads.overscan
	_pads.overscan = 4
	_expect(modal.scale.is_equal_approx(TV.factor(4)), "follows the setting")
	_pads.overscan = before
	_expect(safe.encloses(Modal.PANEL), "panel inside 5 percent frame")
	for mode in Modal.Mode.values():
		modal.open(mode)
		await _frames(_rate / 2)
		var frame := safe if mode == Modal.Mode.CREATING else Modal.PANEL.grow(-11)
		for entry in modal.labels:
			_expect(frame.encloses(entry[1]), "%s inside %s" % [entry, frame])
		for i in modal.labels.size():
			for j in i:
				_expect(not modal.labels[i][1].grow(-5).intersects(modal.labels[j][1].grow(-5)),
						"%s overlaps %s" % [modal.labels[i], modal.labels[j]])
			for spinner in modal.spinners:
				_expect(not modal.labels[i][1].intersects(spinner), "spinner overlaps text")
		for spinner in modal.spinners:
			_expect(frame.encloses(spinner), "spinner inside %s %s" % [frame, spinner])
		modal.finish()
		if mode == Modal.Mode.RESET_CONFIRM:
			_tap(KEY_ESCAPE)
		await _frames_to_close(modal)
	modal.queue_free()
	# Under an already fitted parent the margin must not apply twice.
	var parent := Control.new()
	root.add_child(parent)
	var nested := _make(parent)
	_expect(nested.scale.is_equal_approx(Vector2.ONE), "nested keeps unit scale")
	_leaked.append(parent)
	await process_frame


func _test_yin_outline() -> void:
	var half := Modal.yin_outline(20)
	_expect(not Geometry2D.triangulate_polygon(half).is_empty(), "outline triangulates")
	# The two halves of a yin-yang have equal area: pi r^2 / 2.
	var area := 0.0
	for i in half.size():
		area += half[i].cross(half[(i + 1) % half.size()]) / 2
	_expect(absf(absf(area) - PI * 200) < 3, "half area %f" % area)
	_expect(Geometry2D.is_point_in_polygon(Vector2(0, 10), half), "lower dot sits in the dark half")
	_expect(not Geometry2D.is_point_in_polygon(Vector2(0, -10), half), "upper dot sits in the light half")
