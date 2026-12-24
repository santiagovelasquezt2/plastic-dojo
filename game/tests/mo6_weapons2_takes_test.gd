extends "res://tools/record_gameplay_sbs.gd"
## Replay the movie inputs at their native 120 Hz Jolt step at both output rates.
var checks := 0
var failures := 0
var events := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			printerr("[FAIL] ", shot, " ", tick, " ", label, " ", events)


func _mark(event: String) -> void:
	if not events.has(event):
		events[event] = []
	events[event].append(tick / 2.0)


func _run() -> void:
	await process_frame
	var hz := roundi(1 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[FAIL] expected --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = 120
	await physics_frame
	await _take("nunchaku", 35, [0, 1])
	await _take("fish", 30, [-1, 2, 4])
	await _take("staff", 78, [3, -1])
	print("[MO6_WEAPONS2_TAKES] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))


func _take(id: String, frames: int, slots: Array) -> void:
	seed(42)
	shot = id
	tick = 0
	down = false
	observed.clear()
	events.clear()
	_start_take()
	_check(move_shot and arena.fighters.size() == slots.size(), "roster")
	for i in slots.size():
		_check(arena.custom_slots[i] == slots[i], "editor slot")
		if slots[i] >= 0:
			_check(arena._custom_parts.has(i) and arena._custom_parts[i] != Arena.Parts.PRESETS[slots[i]],
				"take wardrobe loaded")
	var start := arena.camera.position
	var left: Node3D
	var right: Node3D
	if id == "nunchaku":
		left = p2.get_node("FighterP2").find_child("FootL", true, false)
		right = p2.get_node("FighterP2").find_child("FootR", true, false)
	for i in (frames * 4 + 8):
		_drive()
		await physics_frame
		_check(arena.camera.position.is_finite(), "finite camera")
		_check(arena.hud.player_count == (2 if id == "nunchaku" else 1), "player strips")
		match id:
			"nunchaku":
				if i >= 68:
					var stance := left.global_position - right.global_position
					_check(absf(stance.x) < .46 and absf(stance.y) < .055, "close foot plant")
				if i >= 86 and i <= 98:
					_check(absf(p2.bodies.Torso.rotation_degrees.z - 43) < 6, "counter-lean")
				_check(p1.held_prop == prop and p2.held_prop != null, "both armed")
				_check(p1.health == 100 and p2.health == 100, "no collision")
			"fish":
				var dock: ActiveRagdollFighter = arena.fighters[2]
				_check(dock.pelvis.global_position.x > p1.pelvis.global_position.x + 2, "clear dock")
				_check(dock.health == 100 and p2.held_prop == prop, "one combat pair")
				if i < 86:
					_check(p1.health == 100 and not events.has("hit"), "no early hit")
			"staff":
				if i < 294:
					_check(p1.held_prop == prop, "keeps lever")
				_check(p1.health == 100 and p2.health == 100, "target-only take")
	_check(not events.has("drop"), "no accidental drop")
	match id:
		"nunchaku":
			_check(observed.has("planted") and observed.has("lean"), "counterbalance")
			_check(start.is_equal_approx(arena.camera.position), "fixed framing")
		"fish":
			_check(observed.has("launch") and observed.has("retained"), "up and clear")
			_check(events.get("hit", []).size() == 1 and absf(events.hit[0] - 45) <= 1, "one slap at +20.5")
		"staff":
			_check(observed.has("jump") and observed.has("deck") and observed.has("flat"), "deck and release")
			_check(events.get("ground_target", []).size() == 1 and events.ground_target[0] < 4, "ground pre-roll")
			_check(events.get("target", []).size() == 3 and targets.discs.is_empty(), "three targets")
			if events.get("target", []).size() == 3:
				_check(absf(events.target[0] - 78) < 2 and absf(events.target[1] - 79) < 2, "paired breaks")
				_check(events.get("throw", []).size() == 1 and absf(events.throw[0] - events.target[2]) < 2, "last disc on release")
			_check(arena.camera.position.z < start.z - 1, "lens follows the climb")
	arena.free()
	await physics_frame
