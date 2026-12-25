extends SceneTree

const Credits := preload("res://scripts/ui/credits_screen.gd")
const TV := preload("res://scripts/ui/tv_layout.gd")

var _checks := 0
var _failures := 0
var _closed := 0
var _finished := 0
var _order: Array[String] = []
var _delta := 0.0
var pads: Node
# A script error stops the test coroutine but not the SceneTree. Never hang.
const TIMEOUT_MSEC := 30000
var _started := 0


class Director extends MusicDirector:
	var contexts: Array[StringName] = []

	# Stands in for a director that ships a credits cue.
	func set_context(screen: StringName, _stage: StringName = &"", _counter := 0) -> StringName:
		contexts.append(screen)
		return screen


class Host extends Control:
	var leaked := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_pressed():
			leaked += 1


func _initialize() -> void:
	_started = Time.get_ticks_msec()
	var source: GDScript = Credits
	if not source.can_instantiate():
		printerr("[CREDITS] FAIL credits_screen.gd does not compile")
		quit(1)
		return
	_run.call_deferred()


func _process(_frame_delta: float) -> bool:
	if Time.get_ticks_msec() - _started > TIMEOUT_MSEC:
		printerr("[CREDITS] FAIL timed out; see the first SCRIPT ERROR above")
		quit(1)
	return false


func _expect(value: bool, reason: String) -> void:
	_checks += 1
	if not value:
		printerr("[CREDITS] FAIL ", reason)
		_failures += 1


func _key(key: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)


func _button(button: JoyButton, pressed: bool) -> void:
	pads.simulate_button(0, button, pressed)


func _stick(value: float) -> void:
	pads.simulate_motion(0, JOY_AXIS_LEFT_Y, value)


## Seconds of real frames; returns the roll distance covered.
func _advance(screen: Credits, seconds: float) -> float:
	var start := screen.scroll
	for i in roundi(seconds / _delta):
		await process_frame
	return screen.scroll - start


func _near(value: float, target: float, reason: String) -> void:
	_expect(absf(value - target) <= target * .02 + .001, "%s: %f, want %f" % [reason, value, target])


func _run() -> void:
	pads = root.get_node("Pads")
	await process_frame
	await process_frame
	_delta = root.get_process_delta_time()
	var rate := roundi(1.0 / _delta)
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	print("[CREDITS] %d Hz" % rate)
	pads.simulate_connect(0, "DualSense")

	var host := Host.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var screen := Credits.new()
	screen.closed.connect(func():
		_closed += 1
		_order.append("closed"))
	screen.finished.connect(func():
		_finished += 1
		_order.append("finished"))
	host.add_child(screen)
	await process_frame
	_expect(not screen.visible, "starts hidden")
	_expect(await _advance(screen, .2) == 0, "no travel before open")

	_test_content(screen)
	await _test_scroll(screen)
	await _test_fast_forward(screen)
	await _test_cancel(screen, host)
	await _test_finish(screen)
	await _test_music(screen)
	await _test_framing(screen)

	pads.leave(0)
	pads.simulate_disconnect(0)
	host.queue_free()
	await process_frame
	if _failures == 0:
		print("[CREDITS] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)


func _test_content(screen: Credits) -> void:
	var text: Array = screen.lines.map(func(line): return line.text)
	for wanted in ["CAST", "Bao", "Master Mei", "Plastic Dojo", "Game Design", "Björn Sunesson",
			"MUSIC", "Credits Music", "Peter W", "Santiago Velasquez", "SPECIAL THANKS"]:
		_expect(wanted in text, "roll lists " + wanted)
	for i in range(1, screen.lines.size()):
		var above: Dictionary = screen.lines[i - 1]
		var below: Dictionary = screen.lines[i]
		_expect(below.y - above.y >= (Credits.SIZES[above.kind] + Credits.SIZES[below.kind]) * .5,
				"lines do not overlap at " + below.text)


func _test_scroll(screen: Credits) -> void:
	screen.open()
	_expect(screen.visible and screen.scroll == 0, "opens at the start")
	var first: Array = screen.visible_lines()
	_expect(not first.is_empty() and first[0].text == "CREDITS", "title visible on entry")
	var speed := screen.scroll_length / 395.0
	_near(await _advance(screen, 1.0), speed, "one second of travel")
	_near(await _advance(screen, 2.0), speed * 2, "two seconds of travel")
	var later: Array = screen.visible_lines()
	_expect(later[0].center.y < first[0].center.y, "roll moves up")
	var last := screen.scroll
	for i in 30:
		await process_frame
		_expect(screen.scroll > last and screen.scroll - last < speed * _delta * 1.01,
				"smooth per-frame step")
		last = screen.scroll
	screen.close()
	screen.open()
	_expect(screen.scroll == 0, "reopen rewinds")
	screen.close()


func _test_fast_forward(screen: Credits) -> void:
	screen.open()
	var normal := screen.scroll_length / 395.0
	_expect(Credits.FAST_FORWARD >= 4, "fast forward is a clear multiple")
	var holds := {
		"Enter": [_key.bind(KEY_ENTER, true), _key.bind(KEY_ENTER, false)],
		"Down key": [_key.bind(KEY_DOWN, true), _key.bind(KEY_DOWN, false)],
		"Cross": [_button.bind(JOY_BUTTON_A, true), _button.bind(JOY_BUTTON_A, false)],
		"D-pad down": [_button.bind(JOY_BUTTON_DPAD_DOWN, true),
				_button.bind(JOY_BUTTON_DPAD_DOWN, false)],
		"stick down": [_stick.bind(1.0), _stick.bind(0.0)],
	}
	for label in holds:
		holds[label][0].call()
		_near(await _advance(screen, .5), normal * Credits.FAST_FORWARD * .5, label + " held")
		holds[label][1].call()
		_near(await _advance(screen, .5), normal * .5, label + " released")
	# Echo repeats neither release nor stack the hold.
	_key(KEY_DOWN, true)
	_key(KEY_DOWN, true, true)
	_near(await _advance(screen, .25), normal * Credits.FAST_FORWARD * .25, "echo keeps speed")
	_key(KEY_DOWN, false)
	_expect(not screen.fast_forwarding(), "one release ends an echoed hold")
	# Two holds: releasing one keeps the other.
	_key(KEY_ENTER, true)
	_button(JOY_BUTTON_A, true)
	_key(KEY_ENTER, false)
	_expect(screen.fast_forwarding(), "second hold survives")
	_button(JOY_BUTTON_A, false)
	_expect(not screen.fast_forwarding(), "last release restores speed")
	_stick(-1.0)
	_expect(not screen.fast_forwarding(), "stick up does not fast forward")
	_stick(0.0)
	_key(KEY_DOWN, true)
	screen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not screen.fast_forwarding(), "focus loss releases the hold")
	_key(KEY_DOWN, false)
	_button(JOY_BUTTON_A, true)
	screen.close()
	screen.open()
	_expect(not screen.fast_forwarding(), "a new visit needs a new press")
	_button(JOY_BUTTON_A, false)
	screen.close()


func _test_cancel(screen: Credits, host: Host) -> void:
	for cancel in [[_key.bind(KEY_ESCAPE, true), _key.bind(KEY_ESCAPE, false)],
			[_button.bind(JOY_BUTTON_B, true), _button.bind(JOY_BUTTON_B, false)]]:
		screen.open()
		await _advance(screen, .2)
		var closed := _closed
		var finished := _finished
		host.leaked = 0
		cancel[0].call()
		_expect(not screen.visible and _closed == closed + 1, "cancel emits closed once")
		_expect(_finished == finished, "cancel is not completion")
		_expect(host.leaked == 0, "cancel does not reach the host menu")
		cancel[1].call()
		screen.close()
		_expect(_closed == closed + 1, "closing twice is silent")
		_expect(await _advance(screen, .2) == 0, "stops after cancel")
	screen.open()
	host.leaked = 0
	for key in [KEY_UP, KEY_TAB, KEY_ENTER, KEY_DOWN]:
		_key(key, true)
		_key(key, false)
	_expect(host.leaked == 0 and screen.visible, "modal while open")
	screen.close()
	_key(KEY_UP, true)
	_key(KEY_UP, false)
	_expect(host.leaked == 1, "host regains input after close")


func _test_finish(screen: Credits) -> void:
	screen.open()
	_order.clear()
	var closed := _closed
	var finished := _finished
	_button(JOY_BUTTON_A, true)
	# Jump near the end: the speed checks above cover the rest of the roll.
	var expected := 6.0
	var pace := screen.scroll_length / 395.0 * Credits.FAST_FORWARD
	screen.scroll = screen.scroll_length - pace * expected
	var frames := 0
	var limit := roundi(expected * 1.1 / _delta)
	while screen.visible and frames < limit:
		await process_frame
		frames += 1
	_button(JOY_BUTTON_A, false)
	_near(frames * _delta, expected, "time to the end at fast forward")
	_expect(_finished == finished + 1 and _closed == closed + 1, "auto end signals once")
	_expect(_order == ["finished", "closed"], "completion before return")
	_expect(screen.scroll == screen.scroll_length, "ends at the end")
	_expect(screen.visible_lines().is_empty(), "last line has left the window")
	await _advance(screen, .2)
	_expect(_finished == finished + 1, "no repeat completion")


func _test_music(screen: Credits) -> void:
	# The shipped director has no credits cue yet: the menu bed must survive.
	var real := MusicDirector.new()
	real.name = "MusicDirector"
	root.add_child(real)
	real.set_context(&"options")
	screen.music = null
	screen.open()
	_expect(screen.music == real, "finds the host director")
	_expect(real.current_cue in [&"menu", &"credits"], "music keeps playing")
	screen.close()
	_expect(real.current_cue == &"menu", "menu music after return")
	real.free()
	var fake := Director.new()
	root.add_child(fake)
	screen.music = fake
	screen.open()
	_expect(fake.contexts == [&"credits"], "requests the credits cue")
	screen.close()
	_expect(fake.contexts == [&"credits", &"options"], "restores menu cue")
	fake.free()
	screen.music = null
	screen.open()
	_expect(screen.visible, "works without a director")
	screen.close()
	await process_frame


func _test_framing(screen: Credits) -> void:
	var safe := Rect2(Vector2.ZERO, TV.BASE)
	var original: int = pads.overscan
	screen.open()
	for step in TV.MARGINS.size():
		pads.overscan = step
		await process_frame
		_expect(screen.scale.is_equal_approx(TV.factor(step)), "overscan scale %d" % step)
		var frame: Rect2 = screen.get_global_transform() * Rect2(Vector2.ZERO, screen.size)
		var margin: Vector2 = screen.size * TV.MARGINS[step]
		_expect(frame.position.is_equal_approx(margin) and frame.end.is_equal_approx(
				screen.size - margin), "centered in safe area %d" % step)
	pads.overscan = original
	var seen := {}
	var logo := Rect2(Credits.LOGO_CENTER - Vector2(100, 30), Vector2(200, 70))
	screen.scroll = 0
	while screen.scroll < screen.scroll_length:
		for line in screen.visible_lines():
			var extent := Vector2(line.width, line.height)
			var rect := Rect2(line.center - extent * .5, extent)
			_expect(safe.grow(-24).encloses(rect) and not rect.intersects(logo),
					"line framed: " + line.text)
			if line.alpha >= 1:
				seen[line.text] = true
		screen.scroll += 100
	for line in screen.lines:
		_expect(seen.has(line.text), "fully readable at some point: " + line.text)
	for kind in [&"playstation", &"xbox", &"generic", &"keyboard"]:
		pads.prompt_kind = kind
		var rect := TV.prompt_rect(kind, screen.prompt_items(), Credits.PROMPT_CENTER, 800)
		_expect(safe.grow(-20).encloses(rect) and rect.position.y > Credits.CLIP_BOTTOM,
				"prompt framed for %s" % kind)
	pads.prompt_kind = &"playstation"
	screen.close()
