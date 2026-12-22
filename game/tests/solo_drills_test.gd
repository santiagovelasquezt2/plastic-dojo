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
	_check(DRILLS.DRILLS.size() == 9 and DRILLS.DRILLS[0].name.ends_with("Tutorial"), "tutorial first")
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
			DRILLS.CATCH:
				_check(spec.name == "Cleaning Up", "catch challenge title")
				await _catch()
			DRILLS.JUGGLE:
				_check(spec.name == "Kung Fu Juggling" and rules.hint().contains("frog"), "juggling instructions")
				var frog := q._torso.get_node_or_null("JugglingFrog") as Node3D
				_check(frog != null and frog.scene_file_path == "res://assets/models/props/juggling_frog.glb" and frog.is_visible_in_tree(), "live frog model")
				for holder: Node3D in q._visual_nodes.values():
					_check(not holder.is_visible_in_tree(), "hide partner meshes")
				var fallback := DRILLS._make_frog("res://missing_frog.glb")
				_check(fallback.find_children("*", "MeshInstance3D", true, false).size() >= 7, "procedural frog")
				fallback.free()
				var start_height := q.get_focus_position().y
				q.receive_hit(3, Vector3.UP * 10, p)
				_check(p.score == 0, "ground contact")
				await _advance(18)
				_check(frog != null and frog.global_position.y > start_height, "frog follows launch")
				q.receive_hit(3, Vector3.UP * 10, p)
				_check(p.score == 1, "air contact")
			DRILLS.HILL:
				p.respawn_at(Vector3(0, 1, 0))
				await _advance(90)
				_check(p.score == 1, "uncontested hold")
			DRILLS.FISH:
				var goal = rules.objective
				goal.ball.last_thrower = p
				goal.ball.global_position = Vector3(goal.GOAL + 0.1, goal.HEIGHT, 0)
				rules.tick(0.01)
				_check(p.score == 2, "solo goal")
			DRILLS.STARS:
				tape.input.grab_pressed = true
				await _advance(5)
				_check(p.get_held_weapon() == rules.supply, "grab stars")
				tape.input.move = Vector2(1, 0.13).normalized()
				tape.input.punch_pressed = true
				await _advance()
				tape.input.clear()
				await _advance(68)
				_check(p.score == 1, "fire across arena")
				var star := ShurikenWeapon.new()
				room.add_child(star)
				star.launch_as_projectile(p, Vector2.RIGHT, rules.hoop.position)
				rules.tick(0.01)
				_check(p.score == 2, "moving target")
			DRILLS.DASH:
				_check(spec.name == "Way of the Firefly", "firefly challenge title")
				p.respawn_at(rules.hoop.position)
				rules.tick(0.01)
				_check(p.score == 0, "walking cannot score")
				p.chi_system._start_firefly(tape.input, p.get_focus_position())
				rules.tick(0.01)
				_check(p.score == 1, "firefly through ring")
			DRILLS.SURVIVAL:
				_check(spec.name == "Survival", "survival challenge title")
				q._trigger_ko(p, "melee")
				await _advance(365)
				_check(p.score == 1 and q.is_alive and q.ai_level == 2, "next wave")
				p._trigger_ko(q, "melee")
				_check(manager.time_remaining == 0, "last life")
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
	_check(rules.hint().begins_with("Master Bao   1/12"), "tutorial coach")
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

	tape.input.clear()
	await _advance(50)
	tape.input.kick_pressed = true
	await _advance()
	tape.input.clear()
	await _advance(31)
	tape.input.punch_pressed = true
	await _advance()
	tape.input.clear()
	await _advance(55)
	_check(p.score == 7, "heavy combo")
	tape.input.jump_pressed = true
	await _advance()
	tape.input.clear()
	tape.input.air_tilt = 1
	await _advance(120)
	_check(p.score == 8, "flip")
	tape.input.clear()
	tape.input.meditate_held = true
	await _advance(12)
	_check(p.score == 9, "meditate")
	tape.input.clear()
	await _advance(10)
	tape.input.chi_mod_held = true
	await _advance(30)
	tape.input.punch_pressed = true
	await _advance()
	tape.input.clear()
	await _advance(30)
	_check(p.score == 10, "lightning")
	tape.input.move = Vector2.UP
	tape.input.punch_held = true
	tape.input.chi_mod_pressed = true
	await _advance()
	tape.input.clear()
	await _advance(145)
	_check(p.score == 11, "dash")
	tape.input.block_held = true
	tape.input.chi_mod_held = true
	tape.input.chi_mod_pressed = true
	await _advance(240)
	_check(p.score == 13, "slam and speed bonus")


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
