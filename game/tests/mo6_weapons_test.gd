extends SceneTree
## Live controls, physical grips and visible weapons, one fixed tick at a time.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const MELEE := ["staff", "nunchaku", "fish"]
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")

var checks := 0
var failures := 0
var hz: int
var step: int


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[FAIL] ", label, " ", detail)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] expected --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	seed(402)
	await physics_frame
	await _bindings()
	print("[MO6_WEAPONS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(0 if failures == 0 else 1)


func _equip(f: ActiveRagdollFighter, kind: String) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	f.get_parent().add_child(item)
	_check(item.pickup(f), kind + " pickup")
	return item


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _bindings() -> void:
	var pads := root.get_node("Pads")
	for id in 2:
		pads.simulate_connect(id, "Xbox Controller")
		pads.join(id, id)
	for solo in [false, true]:
		var arena = SOLO.instantiate() if solo else MATCH.instantiate()
		root.add_child(arena)
		if solo:
			arena.setup("glade")
		await physics_frame
		for i in arena.fighters.size():
			var f: ActiveRagdollFighter = arena.fighters[i]
			for kind in MELEE:
				for event in [_key(KEY_F if i == 0 else KEY_J), _key(KEY_G if i == 0 else KEY_K),
						_pad(JOY_BUTTON_X), _pad(JOY_BUTTON_Y)]:
					var item := _equip(f, kind)
					if solo:
						arena.control(arena.command(event), true)
					else:
						# Route the simulated pad through the normal event queue.
						event.device = i
						arena._unhandled_input(event)
						arena._drain_input()
					_check(f._weapon_clock == 0 and f._request == &"", kind + " light swing", event)
					_check(arena._stances[i].released, kind + " opening stance")
					for frame in 12 * step:
						await physics_frame
						_check(f.held_prop == item and item.holder == f and f.action != &"throw",
							kind + " retained through release window", frame)
					if solo:
						arena.control(arena.command(_key(KEY_V)), true)
					else:
						arena._press(i, &"heavy_punch", Vector2.RIGHT)
					_check(f._request == &"throw", kind + " heavy throw")
					# Exercise drop on the same attachment before the queued throw starts.
					if solo:
						arena.control(arena.command(_key(KEY_H)), true)
					else:
						arena._press(i, &"grab", Vector2.ZERO)
					await physics_frame
					_check(item.available() and not f.held_prop, kind + " grab drops")
					item.free()
			var star := _equip(f, "shuriken")
			_check(not f.has_melee_weapon(), "star remains throwable")
			if solo:
				arena.control(arena.command(_key(KEY_F)), true)
			else:
				arena._press(i, &"punch", Vector2.UP)
			for frame in 10 * step:
				await physics_frame
			_check(not f.held_prop and f.action == &"throw", "star release by punch")
			if is_instance_valid(star):
				star.free()
		arena.free()
	for id in 2:
		pads.simulate_disconnect(id)
