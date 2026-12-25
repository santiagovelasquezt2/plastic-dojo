extends SceneTree
## Reference opens both hands exactly while the block shield is held
## (5bfIZyc1oE0 242.9-244.1 s) and shows fists the moment it drops.
const MATCH := preload("res://scenes/matches/glade_match.tscn")

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error(what)


func _shown(hand: Node3D, prefixes: Array) -> int:
	var count := 0
	for part in hand.get_children():
		for prefix: String in prefixes:
			if String(part.name).begins_with(prefix) and part.visible:
				count += 1
	return count


func _expect(rig: Node3D, open: bool, label: String) -> void:
	for side: String in ["L", "R"]:
		var hand := rig.find_child("Hand" + side, true, false) as Node3D
		_check(_shown(hand, ["Palm", "Fingers"]) == (2 if open else 0), label + " open hand " + side)
		_check((_shown(hand, ["Fist", "Mitt"]) == 0) == open, label + " fist " + side)


# The hand nearest the camera is raised, the far one stays low.
func _expect_raised(rig: Node3D, facing: int, label: String) -> void:
	var near := rig.find_child("HandR" if facing > 0 else "HandL", true, false) as Node3D
	var far := rig.find_child("HandL" if facing > 0 else "HandR", true, false) as Node3D
	var lift := near.global_position.y - far.global_position.y
	_check(lift > .03, label + " near hand only %.3f m above the far one" % lift)


# Wraps, a wrist band or a fingerless glove leave the fingers free. The glove is
# moulded to the fist, so its colour moves to the open palm. A boxing mitt has
# no fingers to open.
func _editor_hands() -> void:
	for case: Array in [[3, true, "Cover"], [4, true, "Cover"], [6, true, "Wrap"], [7, true, "Cover"], [11, false, "Mitt_leather"]]:
		var arena := MATCH.instantiate()
		arena.player_count = 2
		var parts := [4, 6, case[0], 6, 1, 0, 5]
		arena.selection = [{"preset": 1, "parts": parts}, {"preset": 0, "parts": []}] as Array[Dictionary]
		arena.custom_slots = [1, 0] as Array[int]
		root.add_child(arena)
		var ticks := Engine.physics_ticks_per_second
		for i in ticks:
			await physics_frame
		var fighter: ActiveRagdollFighter = arena.fighters[0]
		var rig := fighter.get_node("FighterP1") as Node3D
		var label := "hands %d" % case[0]
		var worn := rig.find_child("HandL", true, false).get_node_or_null(String(case[2]))
		_check(worn != null, label + " is not wearing " + case[2])
		fighter.press(&"guard", Vector2(fighter.facing, 0), true)
		for i in ticks / 6:
			await physics_frame
		await process_frame
		_check(fighter.action == &"guard", label + " is not blocking")
		_expect(rig, case[1], label)
		if case[0] in [3, 4, 6, 7]:
			for side: String in ["L", "R"]:
				var bare := rig.find_child("Hand" + side, true, false) as Node3D
				_check(_shown(bare, ["Cover", "Diamond"]) == (1 if case[0] == 7 else 0), label + " moulded glove " + side)
				var palm := bare.get_node("Palm" + side) as MeshInstance3D
				var fingers := bare.get_node("Fingers" + side) as MeshInstance3D
				_check(palm.material_override != null and fingers.material_override != null, label + " painted " + side)
				_check((palm.material_override == fingers.material_override) == (case[0] == 7), label + " palm wears the glove " + side)
		# Turn round behind the shield. The arms swing across, never jump.
		var faced := fighter.facing
		fighter.set_aim(Vector2(-faced, 0))
		var hand := rig.find_child("HandL", true, false) as Node3D
		var arm := hand.get_parent().get_parent() as Node3D
		var last := hand.global_position - arm.global_position
		var jump := 0.0
		for i in ticks / 4:
			await physics_frame
			await process_frame
			var now := hand.global_position - arm.global_position
			jump = maxf(jump, now.distance_to(last))
			last = now
		_check(fighter.facing == -faced, label + " did not turn round")
		_expect_raised(rig, fighter.facing, label + " turned")
		_check(jump < .2 * 60 / ticks + .06, label + " arm jumped %.2f m on a turn" % jump)
		arena.queue_free()
		await process_frame


func _run() -> void:
	var arena := MATCH.instantiate()
	arena.player_count = 2
	root.add_child(arena)
	var ticks := Engine.physics_ticks_per_second
	for i in ticks:
		await physics_frame
	for i in 2:
		var fighter: ActiveRagdollFighter = arena.fighters[i]
		var rig := fighter.get_node("FighterP%d" % (i + 1)) as Node3D
		_expect(rig, false, "ready P%d" % (i + 1))
		for turn in 2: # Block, release, block again.
			fighter.press(&"guard", Vector2(fighter.facing, 0), true)
			for k in ticks / 6:
				await physics_frame
			await process_frame
			_check(fighter.action == &"guard", "P%d is not blocking" % (i + 1))
			_expect(rig, true, "block P%d" % (i + 1))
			_expect_raised(rig, fighter.facing, "block P%d" % (i + 1))
			fighter.release_action()
			for k in ticks / 30:
				await physics_frame
			await process_frame
			_expect(rig, false, "released P%d" % (i + 1))
			for k in ticks / 2:
				await physics_frame
	arena.queue_free()
	await process_frame
	await _editor_hands()
	print("block_hands_test: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(mini(_failed, 1))
