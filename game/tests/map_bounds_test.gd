extends SceneTree
## Bounds rules shared by all eight stages, at match scale:
## - a fighter who tunnels through a solid floor returns to it without damage
## - an arm hanging through a one-way deck at touchdown comes up with its owner
## - entering the space under a floor from its open side is still a fatal fall
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAGES := ["glade", "staring_forest", "village", "windmill",
	"whale_restaurant", "lion_temple", "ninja_hideout", "city_park"]
# Stages whose floor has an open end over water or a drop.
const OPEN := ["whale_restaurant", "ninja_hideout"]

var hz := 60
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[MAP_BOUNDS] FAIL %d Hz %s" % [hz, msg])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	for label in STAGES:
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % label).instantiate()
		stage.scale = Vector3.ONE * ActiveRagdollFighter.H
		root.add_child(stage)
		await _ticks(3)
		for speed in [0.0, 25.0]:
			await _tunnel(stage, label, speed)
		if label in OPEN:
			await _side_fall(stage, label)
		if label == "glade":
			for deck in ["LowerDeck", "UpperDeck"]:
				for side in ["L", "R"]:
					await _hanging_arm(stage, deck, side)
		stage.free()
		await physics_frame
	print("[MAP_BOUNDS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(1 if failures else 0)


func _floor_extent(stage: Node3D) -> Vector2:
	var x := Vector2(INF, -INF)
	for shape: CollisionShape3D in stage.get_node("Floor").find_children("*", "CollisionShape3D", false, false):
		if shape.disabled:
			continue
		var box := shape.shape.get_debug_mesh().get_aabb()
		for corner in 8:
			var at := (shape.global_transform * box.get_endpoint(corner)).x
			x = Vector2(minf(x.x, at), maxf(x.y, at))
	return x


func _stand(stage: Node3D, x: float) -> ActiveRagdollFighter:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 14, 0), Vector3(x, -4, 0), 1)
	var top: Vector3 = root.world_3d.direct_space_state.intersect_ray(ray).position
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = top + Vector3.UP * 0.1
	root.add_child(fighter)
	await _ticks(roundi(0.5 * hz))
	_check(fighter.grounded and fighter.health == 100, "%s stands at x=%.2f" % [stage.name, x])
	return fighter


func _move(fighter: ActiveRagdollFighter, to: Vector3, velocity: Vector3) -> void:
	var shift := to - fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += shift
		part.linear_velocity = velocity


func _tunnel(stage: Node3D, label: String, speed: float) -> void:
	var extent := _floor_extent(stage)
	# Spawn columns are clear of the sail and the pendulum.
	var column: float = stage.get_node("SpawnP1").global_position.x
	var fighter := await _stand(stage, clampf(column, extent.x + 0.8, extent.y - 0.8))
	var safe := fighter.pelvis.global_position
	_move(fighter, safe + Vector3.DOWN * 3.2, Vector3.DOWN * speed)
	await _ticks(roundi(0.6 * hz))
	var at := fighter.pelvis.global_position
	_check(fighter.health == 100 and at.distance_to(safe) < 0.5,
		"%s returns a tunnelled fighter at %.0f m/s (hp=%d at=%s)" % [label, speed, fighter.health, at])
	fighter.free()
	await physics_frame


func _side_fall(stage: Node3D, label: String) -> void:
	var extent := _floor_extent(stage)
	var fighter := await _stand(stage, extent.y - 0.8)
	var top := fighter.pelvis.global_position.y
	_move(fighter, Vector3(extent.y + 1.0, top, 0), Vector3.ZERO)
	await _ticks(2)
	_move(fighter, Vector3(extent.y + 1.0, top - 2.6, 0), Vector3(-6, -3, 0))
	await _ticks(roundi(1.2 * hz))
	_check(fighter.health == 0, "%s still KOs a legal side fall (hp=%d at=%s)" % [
		label, fighter.health, fighter.pelvis.global_position])
	fighter.free()
	await physics_frame


## Lands with one arm below the deck, as after a jump from underneath. Locked
## under the solid slab, that arm used to be torn off by the next launch.
func _hanging_arm(stage: Node3D, deck_name: String, side: String) -> void:
	var deck: StaticBody3D = stage.get_node(deck_name)
	var x := Vector2(INF, -INF)
	for shape: CollisionShape3D in deck.get_node("SolidSlab").get_children():
		var box := shape.shape.get_debug_mesh().get_aabb()
		for corner in 8:
			var at := (shape.global_transform * box.get_endpoint(corner)).x
			x = Vector2(minf(x.x, at), maxf(x.y, at))
	var middle := (x.x + x.y) * .5
	var ray := PhysicsRayQueryParameters3D.create(Vector3(middle, 14, 0), Vector3(middle, -4, 0), 2)
	if deck_name == "LowerDeck":
		ray.from.y = 5.0
	var top: float = root.world_3d.direct_space_state.intersect_ray(ray).position.y
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(middle, top + .1, 0)
	root.add_child(fighter)
	await _ticks(roundi(0.5 * hz))
	var what := "%s, arm %s: " % [deck_name, side]
	_check(fighter.grounded and absf(fighter.pelvis.global_position.y - top) < 1.0, what + "stands on the deck")
	# Just above the boards, in the air, with the arm through them.
	_move(fighter, fighter.pelvis.global_position + Vector3.UP * .2, Vector3.DOWN)
	fighter._solid_deck = null
	fighter._on_deck = false
	for part: RigidBody3D in fighter.bodies.values():
		part.collision_mask = ActiveRagdollFighter.WORLD
	var forearm: RigidBody3D = fighter.bodies["LowerArm" + side]
	var drop := top - .3 - forearm.global_position.y
	for id in ["UpperArm" + side, "LowerArm" + side]:
		fighter.bodies[id].global_position.y += drop
	var trapped := false
	for i in roundi(0.75 * hz):
		await physics_frame
		var solid := forearm.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0
		trapped = trapped or solid and forearm.global_position.y < top - .1
	_check(not trapped, what + "never locked under the deck")
	var worst := 0.0
	for i in range(1, fighter._parts.size()):
		var parent: int = fighter._parents[i]
		var a := fighter._parts[parent].to_global(fighter._anchors[i] - fighter._rest[parent])
		var b := fighter._parts[i].to_global(fighter._anchors[i] - fighter._rest[i])
		worst = maxf(worst, a.distance_to(b))
	_check(fighter.grounded and forearm.global_position.y > top and worst < .1,
			what + "up again, forearm %.2f m over the deck, widest joint %.2f m" % [forearm.global_position.y - top, worst])
	_check(fighter.bodies.Torso.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0
			and forearm.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0, what + "the deck is solid for him again")
	fighter.free()
	await physics_frame
