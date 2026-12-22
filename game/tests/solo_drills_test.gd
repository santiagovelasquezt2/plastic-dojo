extends SceneTree
## Use the real match clock, fighters, arena and catch/throw contacts.
const DRILLS = preload("res://scripts/match/solo_drills.gd")
var manager := MatchManager.new()
var room := Node3D.new()
var tape := Tape.new()
var p: RagdollFighter
var q: RagdollFighter
var rules: DRILLS
var failures := 0


class Tape extends Node:
	var input := InputIntent.new()
	func get_intent(slot: int) -> InputIntent:
		return input if slot == 0 else null


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[DRILL] FAIL ", label, " score=", p.score, " hint=", rules.hint())


func _advance(count := 1) -> void:
	for tick in count:
		manager._physics_process(1.0 / 120)
		await physics_frame


func _run() -> void:
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	root.add_child(room)
	root.add_child(manager)
	root.add_child(tape)
	manager.configure(room, null, null, tape)
	manager.set_physics_process(false)
	manager.set_damage_scoring(true)
	for index in DRILLS.DRILLS.size():
		manager.drill_index = index
		manager.start_match("drill", 2)
		rules = manager.rules
		p = manager.fighters[0]
		q = manager.fighters[1]
		tape.input.clear()
		var spec: Dictionary = DRILLS.DRILLS[index]
		_check(spec.gold > spec.silver and spec.silver > spec.bronze and spec.bronze > 0, "medals")
		_check(manager.time_remaining == 60 and p.score == 0 and q.ai_level == 0, "clean start")
		await _advance(155)
		_check(p.score == 0, "waiting gives no points")
		match index:
			DRILLS.BASICS: await _tutorial()
			DRILLS.CIRCUIT: await _circuit()
			DRILLS.CATCH: await _catch()
		print("[DRILL] ", spec.name, " score=", p.score, " hint=", rules.hint())
		manager.time_remaining = 0.001
		await _advance()
		var final_score := p.score
		rules.tick(1)
		_check(manager.state == MatchManager.MatchState.FINISHED and p.score == final_score, "buzzer")
	manager.return_to_menu()
	await process_frame
	_check(room.get_child_count() == 0 and get_nodes_in_group("chi_balls").is_empty(), "cleanup")
	print("[DRILL] failures=", failures)
	quit(int(failures > 0))


func _tutorial() -> void:
	tape.input.punch_pressed = true
	await _advance(50)
	_check(p.score == 0, "out of order")
	tape.input.move = Vector2.RIGHT
	await _advance(25)
	tape.input.clear()
	tape.input.jump_pressed = true
	await _advance(150)
	_check(p.score == 2, "walk and jump")
	tape.input.block_held = true
	await _advance(20)
	tape.input.clear()
	tape.input.punch_pressed = true
	await _advance(50)
	_check(p.score == 3, "guard once, miss earns nothing")
	p.respawn_at(q.get_focus_position() + Vector3(-0.8, 0.15, 0))
	await _advance(25)
	tape.input.move = Vector2.RIGHT
	tape.input.punch_pressed = true
	await _advance(4)
	tape.input.clear()
	await _advance(44)
	_check(p.score == 4, "punch connects")
	p.respawn_at(q.get_focus_position() + Vector3(-0.8, 0.15, 0))
	tape.input.grab_pressed = true
	await _advance(10)
	_check(p.score == 5, "grab")
	tape.input.punch_pressed = true
	await _advance(10)
	_check(p.score == 6 and rules.step == 0 and not p.is_holding_fighter(), "throw and repeat")


func _circuit() -> void:
	p.respawn_at(DRILLS.ROUTE[2])
	await _advance()
	_check(p.score == 0, "wrong hoop")
	p.respawn_at(Vector3(-4.5, 1.3, 0))
	for tick in 2400:
		var to_ring := rules.hoop.position - p.get_focus_position()
		tape.input.clear()
		tape.input.move.x = clampf(to_ring.x * 2, -1, 1)
		var run_up := 2.95 if rules.step == 2 else 3.8
		if p.is_grounded() and absf(to_ring.x) < run_up and to_ring.y > 1.3:
			tape.input.jump_pressed = true
		elif p.is_grounded() and absf(to_ring.x) < 1 and to_ring.y < -1.5:
			tape.input.move = Vector2(0, -1)
			tape.input.jump_pressed = true
		await _advance()
		if p.score >= 6:
			print("[DRILL] lap in ", tick, " ticks")
			break
	_check(p.score == 6 and rules.step == 0, "lap via movement inputs")


func _catch() -> void:
	for tick in 450:
		if is_instance_valid(rules.serve) and rules.serve.global_position.distance_to(p.get_focus_position()) < 1.4:
			tape.input.grab_pressed = true
			await _advance()
			break
		await _advance()
	_check(p.score == 1 and p.chi_system.is_holding_ball(), "catch incoming serve")
	await _advance(25)
	_check(p.score == 1, "holding does not repeat")
	tape.input.move = Vector2.RIGHT
	tape.input.punch_pressed = true
	await _advance()
	tape.input.clear()
	await _advance(115)
	_check(p.score == 3 and q.health < 100, "hit with return")
	await _advance(400)
	_check(p.score == 3, "missed serve earns nothing")
