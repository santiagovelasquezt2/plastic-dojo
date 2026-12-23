extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Shadow := preload("res://scenes/characters/contact_shadow.gd")
const KEYS := {
	&"lightning_ball": [KEY_Z, KEY_SEMICOLON], &"slam": [KEY_Y, KEY_SLASH], &"firefly": [KEY_T, KEY_O],
	&"meditate": [KEY_X, KEY_COMMA], &"taunt": [KEY_Q, KEY_P],
}
const BUTTONS := {
	&"lightning_ball": JOY_BUTTON_LEFT_SHOULDER, &"slam": JOY_BUTTON_RIGHT_STICK,
	&"firefly": JOY_BUTTON_LEFT_STICK, &"meditate": JOY_BUTTON_DPAD_DOWN, &"taunt": JOY_BUTTON_DPAD_UP,
}
var checks := 0
var failed := 0
var step := 1


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, data = null) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("[FAIL] ", label, " ", data)


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		step = hz / 60
		checks = 0
		await physics_frame
		await _bindings()
		await _winner()
		print("[TAUNT_CHI] %d Hz %d assertions" % [hz, checks])
	if failed == 0:
		print("[TAUNT_CHI] PASS")
	quit(1 if failed else 0)


func _key(code: int, pressed := true) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = pressed
	return key


func _button(index: int, device: int, pressed := true) -> InputEventJoypadButton:
	var button := InputEventJoypadButton.new()
	button.button_index = index
	button.device = device
	button.pressed = pressed
	return button


func _bindings() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	var pads = arena.pads
	for i in 2:
		pads.simulate_connect(i, "Xbox")
		pads.join(i, i)
	var solo := SOLO.instantiate()
	root.add_child(solo)
	for move in KEYS:
		var key: int = {&"lightning_ball": KEY_Q, &"taunt": KEY_Z, &"firefly": KEY_E, &"slam": KEY_C, &"meditate": KEY_M}.get(move, KEYS[move][0])
		_check(solo.command(_key(key)) == move, "solo keyboard", move)
		_check(solo.command(_button(BUTTONS[move], 0)) == move, "solo pad", move)
		for pad in [false, true]:
			arena._spawn_pair()
			await physics_frame
			var button: int = {&"firefly": JOY_BUTTON_LEFT_SHOULDER, &"taunt": JOY_BUTTON_LEFT_STICK,
				&"lightning_ball": JOY_BUTTON_LEFT_SHOULDER, &"slam": JOY_BUTTON_B, &"meditate": JOY_BUTTON_LEFT_STICK}[move]
			for i in 2:
				var f: Fighter = arena.fighters[i]
				f.health = 40
				f.chi = 3
				if pad:
					var modified: bool = move in [&"slam", &"lightning_ball", &"meditate"]
					if modified:
						pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, true)
					pads.simulate_button(i, button, true)
					if modified:
						pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, false)
					if move not in arena.Actions.HELD:
						pads.simulate_button(i, button, false)
				else:
					arena._unhandled_input(_key(KEYS[move][i]))
			await physics_frame
			for f: Fighter in arena.fighters:
				_check(f.action == move, "match dispatch", [f.name, move, pad, f.action])
				_check(f._hold == (move in arena.Actions.HELD), "hold", move)
			if move in arena.Actions.HELD:
				for i in 2:
					arena._unhandled_input(_key(KEY_R if i == 0 else KEY_I, false))
					_check(arena.fighters[i]._hold, "unrelated release", move)
					if pad:
						pads.simulate_button(i, button, false)
					else:
						arena._unhandled_input(_key(KEYS[move][i], false))
				await physics_frame
				for f: Fighter in arena.fighters:
					_check(not f._hold, "release", move)
	arena._spawn_pair()
	arena.mode_name = "King of the Hill"
	await physics_frame
	for code in [KEY_E, KEY_U]:
		arena._unhandled_input(_key(code))
	await physics_frame
	_check(arena.fighters[0].action == &"" and arena.fighters[1].action == &"", "hill pose reserved")
	for code in [KEY_Y, KEY_SEMICOLON]:
		arena._unhandled_input(_key(code))
	await physics_frame
	_check(arena.fighters[0].action == &"slam" and arena.fighters[1].action == &"lightning_ball", "hill aliases")
	arena.free()
	solo.free()
	for i in 2:
		pads.leave(i)
		pads.simulate_disconnect(i)


func _winner() -> void:
	for i in 2:
		var arena := MATCH.instantiate()
		arena.score_limit = 1
		root.add_child(arena)
		await physics_frame
		var f: Fighter = arena.fighters[i]
		f.press(&"guard")
		await physics_frame
		arena.fighters[1 - i].health = 0
		await physics_frame
		for j in 30 * step:
			_check(not f.can_process() and not arena._rays, "freeze", j)
			await physics_frame
		_check(arena.hud.result == i + 1 and arena._rays != null, "live reveal", i)
		for j in 120 * step:
			await physics_frame
			_check(f.action == &"victory" and f._hold, "winner loop", [i, j])
			var phase: float = arena._rays.get_shader_parameter("phase")
			_check(absf(phase - deg_to_rad(78) * (j + 1) / (60 * step)) < .001, "ray phase", j)
			_check(absf(arena.camera.unproject_position(f.pelvis.global_position).x - root.get_visible_rect().size.x * .5) < 24, "centred winner")
		arena.free()
