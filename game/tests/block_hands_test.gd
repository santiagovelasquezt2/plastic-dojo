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
		_check((_shown(hand, ["Fist"]) == 0) == open, label + " fist " + side)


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
			fighter.release_action()
			for k in ticks / 30:
				await physics_frame
			await process_frame
			_expect(rig, false, "released P%d" % (i + 1))
			for k in ticks / 2:
				await physics_frame
	print("block_hands_test: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(mini(_failed, 1))
