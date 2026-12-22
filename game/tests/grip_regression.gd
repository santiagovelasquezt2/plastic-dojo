extends SceneTree
## Exercise a jump, beam grab, sustained rotations and release through input.

var fighter := RagdollFighter.new()
var tick := 0
var max_gap := 0.0
var turn := 0.0
var last := 0.0
var caught := -1
var taps := 0
var idle_taps := 0
var tangent := Vector2.ZERO
var failures := 0


func _initialize() -> void:
	root.add_child(load("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	fighter.setup(0, Color.GREEN, Vector3(-5.8, 1.3, 0))
	root.add_child(fighter)
	fighter.sfx_event.connect(func(event, _pos):
		if event == "foot_tap":
			taps += 1
	)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("[GRIP] FAIL ", message)


func _physics_process(dt: float) -> bool:
	tick += 1
	var intent := InputIntent.new()
	intent.jump_pressed = tick == 240
	intent.jump_held = tick >= 240 and tick < 320
	intent.grab_held = tick >= 255 and tick < 720
	if tick == 120:
		idle_taps = taps
	if tick == 239:
		_check(idle_taps == taps, "no steps at rest")
	if fighter.state == RagdollFighter.FighterState.SWINGING:
		var gap := fighter._swing_anchor.distance_to(fighter._get_right_hand_tip())
		var offset := fighter.get_focus_position() - fighter._swing_anchor
		var angle := atan2(offset.y, offset.x)
		if caught == -1:
			caught = tick
			last = angle
		if tick > caught + 60:
			max_gap = maxf(max_gap, gap)
		turn += angle_difference(last, angle)
		last = angle
		intent.move = Vector2(-sin(angle), cos(angle))
		intent.kick_pressed = tick % 90 == 0
		if tick == 720:
			tangent = intent.move
	if tick == 721:
		print("[GRIP] caught=",caught," max hand gap=",max_gap," turns=",turn / TAU," launch=",fighter.get_linear_velocity(), " taps=",taps)
		var v := fighter.get_linear_velocity()
		_check(caught > 240 and max_gap < 0.10 and turn > 2.0 * TAU, "sustain beam grip through two turns")
		_check(fighter.state != RagdollFighter.FighterState.SWINGING and Vector2(v.x, v.y).dot(tangent) > 3.0, "release preserves momentum")
		fighter.reset_for_match(Vector3(-3, 1.3, 0))
		taps = 0
	if tick == 961:
		_check(taps == 1, "landing tap")
		taps = 0
	if tick >= 961:
		intent.move = Vector2.RIGHT
	if tick == 1081:
		_check(taps >= 2 and taps <= 5, "run cadence")
		print("[GRIP] run taps=", taps, " failures=", failures)
		quit(1 if failures else 0)
		return true
	fighter.apply_intent(intent, dt)
	return false
