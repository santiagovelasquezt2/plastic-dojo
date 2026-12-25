extends SceneTree
## Picking a pot up off the floor with the left stick at rest or held sideways.
## Reference: rAC 01:06.0, fold in about 4 ticks, standing again about 13 later.
## Run with --fixed-fps 60 and 120. Every bound must hold at both rates.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
const Pot = preload("res://scenes/props/clay_pot.tscn")

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[SCOOP] FAIL %d Hz %s got %s" % [hz, label, actual])


func _spawn(x: float, facing: int) -> Fighter:
	var fighter: Fighter = Scene.instantiate()
	fighter.position = Vector3(x, .03, 0)
	fighter.facing = facing
	root.add_child(fighter)
	return fighter


func _wait(seconds: float) -> void:
	for tick in roundi(seconds * hz):
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 1
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -.5
	root.add_child(floor_body)
	for facing: int in [1, -1]:
		await _scoop(facing, Vector2.ZERO, "neutral")
		await _scoop(facing, Vector2(facing, 0), "sideways")
		await _scoop(facing, Vector2(facing, .3).normalized(), "slightly up")
		await _rival_first(facing)
		await _reach_up(facing)
		await _stale_throw(facing, true)
		await _stale_throw(facing, false)
		await _interrupted(facing)
		await _downed_rival(facing)
		for kind: String in ["crate", "gold_pot", "staff", "fish", "nunchaku"]:
			await _other_loads(facing, kind)
		for kind: String in ["clay_pot", "gold_pot", "crate"]:
			await _braced(facing, kind)
	if failures == 0:
		print("[SCOOP] PASS %d Hz %d cases" % [hz, checks])
	quit(1 if failures else 0)


func _scoop(facing: int, aim: Vector2, name: String) -> void:
	var label := "%s facing %d " % [name, facing]
	var fighter := _spawn(0, facing)
	var pot: WeaponProp = Pot.instantiate()
	pot.position = Vector3(.8 * facing, .3, 0)
	root.add_child(pot)
	# The load has to leave the hands whole. Breaking on the way up is a failure.
	var events: Array[String] = []
	pot.released.connect(func(v: Vector3) -> void:
		events.append("thrown" if v.x * facing > pot.throw_speed * .8 else "dropped"))
	pot.shattered.connect(func(_p: Vector3, _i: float) -> void: events.append("shattered"))
	await _wait(.8)
	var rest := fighter.pelvis.global_position.y
	fighter.press(&"grab", aim)
	var caught := -1.0
	var lowest := INF
	var fold := 0.0
	for tick in roundi(.4 * hz):
		await physics_frame
		if caught < 0 and is_instance_valid(pot) and pot.holder == fighter:
			caught = float(tick + 1) / hz
		lowest = minf(lowest, fighter.pelvis.global_position.y)
		fold = maxf(fold, -rad_to_deg(fighter.bodies.Torso.rotation.z) * facing)
		if tick == roundi(.2 * hz):
			# Square during the lift waits for it instead of getting lost.
			fighter.press(&"punch", Vector2(facing, 0))
	print("[SCOOP] %d Hz %scaught %.3f drop %.2f fold %.0f" % [hz, label, caught, rest - lowest, fold])
	_check(caught > 0 and caught < .15, label + "catch time", caught)
	_check(rest - lowest > .22, label + "body drops to the floor", rest - lowest)
	_check(fold > 35, label + "trunk folds over the pot", fold)
	await _wait(.35)
	_check(not events.is_empty() and events[0] == "thrown", label + "throw pressed during the lift", events)
	await _wait(1.0)
	_check(absf(fighter.pelvis.global_position.y - rest) < .12 and not fighter.knocked_down,
			label + "stands up again", fighter.pelvis.global_position.y - rest)
	if is_instance_valid(pot):
		pot.queue_free()
	fighter.queue_free()
	await _wait(.1)


## A sideways grab with a rival in reach still takes the rival, not the pot.
func _rival_first(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var rival := _spawn(.85 * facing, -facing)
	var pot: WeaponProp = Pot.instantiate()
	pot.position = Vector3(.45 * facing, .3, .0)
	root.add_child(pot)
	await _wait(.8)
	rival.spawn_shield = 0.0
	fighter.press(&"grab", Vector2(facing, 0))
	await physics_frame
	await physics_frame
	_check(fighter._direction.y > -.3 and not fighter._scooping, "rival first facing %d" % facing, fighter._direction)
	await _wait(.1)
	for node: Node in [fighter, rival, pot]:
		if is_instance_valid(node):
			node.queue_free()
	await _wait(.1)


## Aiming up over a pot must not turn into a scoop.
func _reach_up(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var pot: WeaponProp = Pot.instantiate()
	pot.position = Vector3(.8 * facing, .3, 0)
	root.add_child(pot)
	await _wait(.8)
	var rest := fighter.pelvis.global_position.y
	fighter.press(&"grab", Vector2(facing, 1).normalized())
	var lowest := INF
	for tick in roundi(.3 * hz):
		await physics_frame
		lowest = minf(lowest, fighter.pelvis.global_position.y)
	_check(not fighter._scooping and rest - lowest < .15, "reach up facing %d" % facing, rest - lowest)
	pot.queue_free()
	fighter.queue_free()
	await _wait(.1)


func _floor_item(scene: PackedScene, x: float) -> WeaponProp:
	var item: WeaponProp = scene.instantiate()
	item.position = Vector3(x, .3, 0)
	root.add_child(item)
	return item


## A throw stored for one pot must die with that pot, not fire on the next one.
func _stale_throw(facing: int, dropped: bool) -> void:
	var label := "%s pot facing %d " % ["dropped" if dropped else "broken", facing]
	var fighter := _spawn(0, facing)
	var first := _floor_item(Pot, .8 * facing)
	await _wait(.8)
	fighter.press(&"grab", Vector2(facing, 0))
	await _wait(.1)
	_check(fighter.held_prop == first, label + "first catch")
	fighter.press(&"punch", Vector2(facing, 0))
	await physics_frame
	await physics_frame
	_check(fighter._buffered_throw.is_finite(), label + "throw waits for the lift")
	if dropped:
		first.drop()
	else:
		first.shatter(1e6)
	await _wait(.6)
	if is_instance_valid(first):
		first.queue_free()
	await _wait(.1)
	var second := _floor_item(Pot, fighter.pelvis.global_position.x + .8 * facing)
	await _wait(.8)
	fighter.press(&"grab", Vector2(facing, 0))
	await _wait(.8)
	_check(is_instance_valid(second) and fighter.held_prop == second, label + "next pot stays in hand", fighter.action)
	if is_instance_valid(second):
		second.queue_free()
	fighter.queue_free()
	await _wait(.1)


## A hit in the middle of the fold leaves nothing of it behind.
func _interrupted(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var pot := _floor_item(Pot, .8 * facing)
	await _wait(.8)
	fighter.press(&"grab", Vector2(facing, 0))
	await _wait(.05)
	_check(fighter._scoop > 0, "folding before the hit facing %d" % facing, fighter._scoop)
	fighter._interrupt()
	_check(fighter._scoop == 0 and not fighter._scooping, "hit clears the fold facing %d" % facing, fighter._scoop)
	pot.queue_free()
	fighter.queue_free()
	await _wait(.1)


## A rival who is already on the floor does not hide a pot next to them.
func _downed_rival(facing: int) -> void:
	var fighter := _spawn(0, facing)
	var rival := _spawn(1.1 * facing, -facing)
	await _wait(.5)
	rival.knocked_down = true
	_check(not fighter._rival_ahead(), "downed rival facing %d" % facing)
	rival.knocked_down = false
	_check(fighter._rival_ahead(), "standing rival facing %d" % facing)
	fighter.queue_free()
	rival.queue_free()
	await _wait(.1)


func _other_loads(facing: int, kind: String) -> void:
	var label := "%s facing %d " % [kind, facing]
	var fighter := _spawn(0, facing)
	var item := _floor_item(load("res://scenes/props/%s.tscn" % kind), .8 * facing)
	await _wait(.8)
	var rest := fighter.pelvis.global_position.y
	fighter.press(&"grab", Vector2(facing, 0))
	var lowest := INF
	for tick in roundi(.7 * hz):
		await physics_frame
		if is_instance_valid(item) and item.holder == fighter:
			lowest = minf(lowest, item.global_position.y)
	print("[SCOOP] %d Hz %slowest %.2f" % [hz, label, lowest])
	_check(is_instance_valid(item) and item.holder == fighter, label + "caught and kept")
	_check(lowest > -.05, label + "stays above the floor", lowest)
	_check(absf(fighter.pelvis.global_position.y - rest) < .3, label + "stands again", fighter.pelvis.global_position.y - rest)
	if is_instance_valid(item):
		item.queue_free()
	fighter.queue_free()
	await _wait(.1)


## With a rival alive the load sits in both hands: pots on the belly, crates
## clear of the thighs (mo6_grab_throw_test holds the same floor of .12 m).
func _braced(facing: int, kind: String) -> void:
	var label := "braced %s facing %d " % [kind, facing]
	var fighter := _spawn(0, facing)
	var rival := _spawn(3.5 * facing, -facing)
	var item := _floor_item(load("res://scenes/props/%s.tscn" % kind), .8 * facing)
	await _wait(.8)
	fighter.press(&"grab", Vector2(facing, 0))
	await _wait(.7)
	var held := is_instance_valid(item) and item.holder == fighter
	_check(held and item.braced, label + "scooped with a rival in sight")
	if held:
		var low := INF
		var high := -INF
		for tick in roundi(.4 * hz):
			await physics_frame
			var height: float = item.get_node("Model").global_position.y - fighter.pelvis.global_position.y
			low = minf(low, height)
			high = maxf(high, height)
		print("[SCOOP] %d Hz %scentre %.2f to %.2f" % [hz, label, low, high])
		_check(low > .12 and high < (.45 if kind == "crate" else .32), label + "carry height", [low, high])
	for node: Node in [fighter, rival, item]:
		if is_instance_valid(node):
			node.queue_free()
	await _wait(.1)
