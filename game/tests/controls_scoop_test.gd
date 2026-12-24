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
	if failures == 0:
		print("[SCOOP] PASS %d Hz %d cases" % [hz, checks])
	quit(1 if failures else 0)


func _scoop(facing: int, aim: Vector2, name: String) -> void:
	var label := "%s facing %d " % [name, facing]
	var fighter := _spawn(0, facing)
	var pot: WeaponProp = Pot.instantiate()
	pot.position = Vector3(.8 * facing, .3, 0)
	root.add_child(pot)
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
	_check(not is_instance_valid(pot) or (pot.holder == null and pot.global_position.x * facing > 1.0),
			label + "throw pressed during the lift", fighter.held_prop)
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
