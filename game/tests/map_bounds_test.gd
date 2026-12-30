extends SceneTree
## Bounds rules shared by all eight stages, at match scale:
## - a fighter who tunnels through a solid floor returns to it without damage
## - a limb hanging through a one-way deck at touchdown comes up with its owner
## - a downed fighter who barely clears a deck ends on it or under it, in one piece
## - a body tumbling past a deck's end gets up again or falls, and never sticks in the boards
## - entering the space under a floor from its open side is still a fatal fall
## - a leg pinched between a floor and the foot of a cliff is soon free, and solid again
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const STAFF := preload("res://scenes/props/staff.tscn")
const STAGES := ["glade", "staring_forest", "village", "windmill",
	"whale_restaurant", "lion_temple", "ninja_hideout", "city_park"]
# Stages whose floor has an open end over water or a drop.
const OPEN := ["whale_restaurant", "ninja_hideout"]
# Solids carried by a one-way deck: both cliffs, both houses.
const DECKED := {"ninja_hideout": [-8.0, 9.0], "city_park": [-9.0, 7.5]}
# Two bodies that sit at the foot of the Hideout's right cliff with both shins in
# the seam between the landing and the rock: the hips, and the angle of each part.
const PINCHED := [
	[Vector2(7.182, 0.303), [-0.55, 0.08, 0.03, 0.27, 1.42, 1.68, 0.10, -1.71, 0.36, 1.68, -0.34]],
	[Vector2(7.102, 0.348), [-1.57, -0.87, -0.04, -0.13, 2.14, 0.66, 0.10, -2.99, -0.51, 0.66, 0.03]],
]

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
		if label in DECKED:
			for x: float in DECKED[label]:
				await _tunnel(stage, label, 25.0, x)
		if label in OPEN:
			await _side_fall(stage, label)
		if label == "whale_restaurant":
			for side in [-1.0, 1.0]:
				await _draped(stage, "WhaleRoof", side)
		if label == "glade":
			for deck in ["LowerDeck", "UpperDeck"]:
				for side in ["L", "R"]:
					await _hanging_arm(stage, deck, side)
				for apex in [0.0, .05, .15]:
					await _low_rise(stage, deck, apex)
			await _deck_change(stage)
		if label == "lion_temple":
			for side in [-1.0, 1.0]:
				await _arch_hang(stage, side)
		if label == "ninja_hideout":
			# The middle, and both ends, where an arm can swing into the landing.
			for x in [0.0, -1.8, -1.7, -1.5, 1.5, 1.75, 1.88]:
				await _bridge_drop(stage, x)
			for pose: Array in PINCHED:
				await _cliff_foot(pose[0], pose[1])
		await _beaten_over_decks(stage, label)
		await _slid_prop(stage, label)
		await _orphaned_prop(stage, label)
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


func _tunnel(stage: Node3D, label: String, speed: float, at_x := INF) -> void:
	var extent := _floor_extent(stage)
	# Spawn columns are clear of the sail and the pendulum.
	var column: float = stage.get_node("SpawnP1").global_position.x
	var fighter := await _stand(stage, at_x if is_finite(at_x) else clampf(column, extent.x + 0.8, extent.y - 0.8))
	var safe := fighter.pelvis.global_position
	_move(fighter, safe + Vector3.DOWN * 3.2, Vector3.DOWN * speed)
	await _ticks(roundi(0.6 * hz))
	var at := fighter.pelvis.global_position
	var back := at.distance_to(safe) < 0.5
	if is_finite(at_x):
		# The tiles are pitched and slippery, so a rescued fighter may slide on.
		# They must still be standing height above the solid, not inside it.
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12, at + Vector3.DOWN * 1.2, 1)
		var top := root.world_3d.direct_space_state.intersect_ray(ray)
		back = not top.is_empty() and at.y - top.position.y > 0.4 and absf(at.x - safe.x) < 1.0
	_check(fighter.health == 100 and back,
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
	# The Hideout cliff is 7 m from its top to the KO plane, partly down the face.
	for _t in roundi(3.0 * hz):
		if fighter.health == 0:
			break
		await physics_frame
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
	var worst := _widest_joint(fighter)
	_check(fighter.grounded and forearm.global_position.y > top and worst < .1,
			what + "up again, forearm %.2f m over the deck, widest joint %.2f m" % [forearm.global_position.y - top, worst])
	_check(fighter.bodies.Torso.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0
			and forearm.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0, what + "the deck is solid for him again")
	fighter.free()
	await physics_frame


## Tumbles in from beside a deck, so that limbs land on it and the hips do not.
func _draped(stage: Node3D, deck_name: String, side: float) -> void:
	var deck: StaticBody3D = stage.get_node(deck_name)
	var face := (deck.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	var end := -INF
	var top := -INF
	for v in face.get_faces():
		var at := (deck.get_child(0) as CollisionShape3D).to_global(v)
		end = maxf(end, side * at.x)
		top = maxf(top, at.y)
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(side * (end + .45), top + 1.3, 0)
	root.add_child(fighter)
	fighter.knocked_down = true
	fighter._down_time = 1.0
	fighter.grounded = false
	var hips := fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.angular_velocity = Vector3.BACK * -26.0
		part.linear_velocity = Vector3(-side * 6.0, -14.0, 0) + (Vector3.BACK * -26.0).cross(part.global_position - hips)
	await _ticks(roundi(4.0 * hz))
	_check(fighter.health <= 0 or not fighter.knocked_down, "%s %s %+d: he gets up or falls out, never stuck in the boards (hips %.2f m from the top)" % [
		stage.name, deck_name, side, fighter.pelvis.global_position.y - top])
	fighter.free()
	await physics_frame


## The landing and the cliff each push a shin in their seam into the other one.
func _cliff_foot(hips: Vector2, angles: Array) -> void:
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(hips.x, hips.y, 0)
	root.add_child(fighter)
	await physics_frame
	fighter.knocked_down = true
	fighter._down_time = 0.4
	for i in fighter._parts.size():
		var part := fighter._parts[i]
		var at := Vector3(hips.x, hips.y, 0)
		if i > 0:
			var parent: int = fighter._parents[i]
			at = fighter._parts[parent].global_position
			at += (fighter._anchors[i] - fighter._rest[parent]).rotated(Vector3.BACK, angles[parent])
			at += (fighter._rest[i] - fighter._anchors[i]).rotated(Vector3.BACK, angles[i])
		part.global_transform = Transform3D(Basis(Vector3.BACK, angles[i]), at)
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO
	var query := PhysicsPointQueryParameters3D.new()
	query.collision_mask = ActiveRagdollFighter.WORLD
	var held := 0.0 # s, until the last limb left the rock
	for i in 2 * hz:
		await physics_frame
		for part in fighter._parts:
			query.position = part.global_position
			if not root.world_3d.direct_space_state.intersect_point(query, 1).is_empty():
				held = (i + 1) / float(hz)
	var what := "ninja_hideout, sits at x=%.2f in the seam: " % hips.x
	_check(held > 0.0 and held < 1.0, what + "legs in the rock for %.2f s" % held)
	_check(fighter._parts.all(func(part: RigidBody3D) -> bool:
		return part.collision_mask & ActiveRagdollFighter.WORLD != 0), what + "every limb is solid again")
	_check(fighter.grounded and not fighter.knocked_down and fighter.health == 100, what + "stands up again")
	fighter.free()
	await physics_frame


func _widest_joint(fighter: ActiveRagdollFighter) -> float:
	var worst := 0.0
	for i in range(1, fighter._parts.size()):
		var parent: int = fighter._parents[i]
		var a := fighter._parts[parent].to_global(fighter._anchors[i] - fighter._rest[parent])
		var b := fighter._parts[i].to_global(fighter._anchors[i] - fighter._rest[i])
		worst = maxf(worst, a.distance_to(b))
	return worst


## A fighter who slips off either end of Lion Temple's bridge while pressing
## inward against the static Arch stone (layer MOVING) must slide free and fall
## rather than hanging by a shoulder/arm on the arch corner.
func _arch_hang(stage: Node3D, side: float) -> void:
	var bridge: StaticBody3D = stage.get_node("Bridge")
	var top := _deck_top(bridge).y
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(side * 3.28, top - 1.1, 0)
	root.add_child(fighter)
	await physics_frame
	_move(fighter, Vector3(side * 3.28, top - 0.35, 0), Vector3.ZERO)
	for id in ["UpperArmL", "LowerArmL", "UpperArmR", "LowerArmR"]:
		var part: RigidBody3D = fighter.bodies[id]
		if signf(part.global_position.x - fighter.pelvis.global_position.x) == -side:
			part.global_position = Vector3(side * 3.12, top + 0.08, 0)
	fighter.grounded = false
	fighter._on_deck = false
	# Press inward against the arch while the upper arm sits near the top corner.
	fighter.set_move(-side, true)
	for _i in roundi(2.0 * hz):
		await physics_frame
	_check(fighter.pelvis.global_position.y < top - 1.2,
		"lion_temple arch %+d: fighter slides off arch corner (hips %.2f m from bridge top)" % [
			side, fighter.pelvis.global_position.y - top])
	fighter.free()
	await physics_frame


## 5bfIZyc1oE0 122.6-124.2 s: down through the planks, out of the picture, a fall.
func _bridge_drop(stage: Node3D, x: float) -> void:
	# Balconies hang over both ends, so start right above the planks.
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(x, _height(stage.get_node("Bridge"), x) + 0.1, 0)
	root.add_child(fighter)
	await _ticks(hz)
	var top := _deck_top(stage.get_node("Bridge")).y
	_check(fighter.grounded and fighter._on_deck and fighter.health == 100, "bridge carries a standing fighter at %.2f" % x)
	fighter.press(&"jump", Vector2(0, -1))
	var t := 0
	while t < 3 * hz and fighter.health > 0:
		await physics_frame
		t += 1
	_check(fighter.health <= 0 and fighter.pelvis.global_position.y < top - 1.0 and not fighter.has_meta(&"floor_rescues"),
		"a drop through the bridge at %.2f is a fatal fall (hp %d, hips %+.2f m, %.2f s)" % [
			x, fighter.health, fighter.pelvis.global_position.y - top, t / float(hz)])
	fighter.free()
	await physics_frame


## A knocked-out body on its way down stays on every deck, also one that dies
## while a throw or wall slam is still running.
func _beaten_over_decks(stage: Node3D, label: String) -> void:
	for deck: StaticBody3D in get_nodes_in_group(&"one_way_platform"):
		if not stage.is_ancestor_of(deck) or not deck.has_node("SolidSlab") or deck.name.ends_with("Bar"):
			continue
		var top := _deck_top(deck)
		for slammed in [false, true]:
			var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
			fighter.position = Vector3(top.x, top.y + 0.6, 0)
			root.add_child(fighter)
			await physics_frame
			fighter.receive_hit(fighter, fighter.health, Vector3.ZERO, false)
			if slammed:
				fighter._wall_slammed = true
				fighter._throw_floor = top.y - 4.0
			var lowest := INF
			for i in hz * 3 / 2:
				await physics_frame
				# Off its end is a fall like any other.
				if absf(fighter.pelvis.global_position.x - top.x) < 0.4:
					lowest = minf(lowest, fighter.pelvis.global_position.y - _height(deck, fighter.pelvis.global_position.x))
			_check(lowest > -0.35, "%s %s: beaten body stays on the boards (slammed %s, lowest %.2f m)" % [label, deck.name, slammed, lowest])
			fighter.free()
			await physics_frame


## A prop that slid along while pressed in or held comes up where it is now.
func _slid_prop(stage: Node3D, label: String) -> void:
	const Contacts := preload("res://scripts/stages/glade_stage.gd").Contacts
	var staff: WeaponProp = STAFF.instantiate()
	var x := 2.5 if label == "ninja_hideout" else 1.0 # beside the bridge
	var from := _solid_top(x)
	var to := _solid_top(x + 1.5)
	if from == -INF or to == -INF or absf(from - to) > 0.3:
		staff.free()
		print("[MAP_BOUNDS] %s: no level floor for a slid prop at %.1f, skipped" % [label, x])
		return
	staff.position = Vector3(x, from + 0.1, 0)
	root.add_child(staff)
	staff.freeze = true
	await physics_frame
	for state in [Vector2(x, from + 0.1), Vector2(x + 0.5, _solid_top(x + 0.5) - 0.02), Vector2(x + 1.5, to - 0.02)]:
		staff.global_position = Vector3(state.x, state.y, 0)
		Contacts._contain(stage, staff, staff._parts, true)
	staff.global_position = Vector3(x + 1.5, to - 0.10, 0)
	Contacts._contain(stage, staff, staff._parts, false)
	var at := staff.global_position
	_check(absf(at.x - x - 1.5) < 0.15 and at.y > to, "%s: a slid prop comes up in place, moved %.2f m sideways, %+.2f m from the floor" % [
		label, at.x - x - 1.5, at.y - to])
	staff.free()
	await physics_frame


func _solid_top(x: float) -> float:
	var hit := root.world_3d.direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(x, 14, 0), Vector3(x, -4, 0), 1))
	return hit.position.y if hit else -INF


## Middle of a deck and the height of its top there.
func _deck_top(deck: StaticBody3D) -> Vector2:
	var x := Vector2(INF, -INF)
	for shape: CollisionShape3D in deck.get_node("SolidSlab").get_children():
		var box := shape.shape.get_debug_mesh().get_aabb()
		for corner in 8:
			var at := (shape.global_transform * box.get_endpoint(corner)).x
			x = Vector2(minf(x.x, at), maxf(x.y, at))
	var middle := (x.x + x.y) * .5
	return Vector2(middle, _height(deck, middle))


func _height(deck: StaticBody3D, x: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 14, 0), Vector3(x, -4, 0), 2)
	var others: Array[RID] = []
	for i in 8:
		ray.exclude = others
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		if hit.collider == deck:
			return hit.position.y
		others.append(hit.rid)
	return -INF


## Limbs that the deck is solid for while they hang under it.
func _locked(fighter: ActiveRagdollFighter, deck: StaticBody3D) -> Array:
	var found := []
	if fighter._solid_deck == deck:
		for id in fighter.bodies:
			var part: RigidBody3D = fighter.bodies[id]
			var depth := _height(deck, part.global_position.x) - part.global_position.y
			if part.collision_mask & ActiveRagdollFighter.ONE_WAY_SOLID != 0 and depth > .1 and depth < 1.2:
				found.append(id)
	return found


## Knocked up through the boards from below, hips topping out apex metres over them.
func _low_rise(stage: Node3D, deck_name: String, apex: float) -> void:
	var deck: StaticBody3D = stage.get_node(deck_name)
	var at := _deck_top(deck)
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(at.x, at.y + .1, 0)
	root.add_child(fighter)
	await _ticks(roundi(0.5 * hz))
	fighter._solid_deck = null
	fighter._on_deck = false
	fighter.grounded = false
	fighter._deck_grace_t = 0.0
	for part: RigidBody3D in fighter.bodies.values():
		part.collision_mask = ActiveRagdollFighter.WORLD
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	_move(fighter, Vector3(at.x, at.y - .9, 0), Vector3.UP * sqrt(2 * gravity * (apex + .9)))
	fighter._prev_pelvis_y = at.y - .9
	fighter.knocked_down = true
	fighter._down_time = .4
	fighter._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
	var locked := {}
	for i in roundi(2.5 * hz):
		await physics_frame
		for id in _locked(fighter, deck):
			locked[id] = true
	var what := "%s, hips %.2f m over it: " % [deck_name, apex]
	_check(locked.is_empty(), what + "never locked under the deck, was %s" % [locked.keys()])
	var hip := fighter.pelvis.global_position.y - at.y
	_check(hip > .5 or hip < -1.0, what + "ends on the deck or below it, hips at %.2f m" % hip)
	fighter._launch(Vector3(0, 9, 0))
	var worst := 0.0
	for i in roundi(0.4 * hz):
		await physics_frame
		worst = maxf(worst, _widest_joint(fighter))
	_check(worst < .2, what + "the next launch keeps him together, widest joint %.2f m" % worst)
	fighter.free()
	await physics_frame


## Straight from one deck to another: limbs clear of the first may hang under the next.
func _deck_change(stage: Node3D) -> void:
	var deck: StaticBody3D = stage.get_node("UpperDeck")
	var lower: StaticBody3D = stage.get_node("LowerDeck")
	var at := _deck_top(lower)
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(at.x, at.y + .1, 0)
	root.add_child(fighter)
	await _ticks(roundi(0.5 * hz))
	_check(fighter._solid_deck == lower, "deck change: stands on the lower deck")
	at = _deck_top(deck)
	_move(fighter, Vector3(at.x, at.y + .1, 0), Vector3.DOWN)
	fighter._prev_pelvis_y = at.y + .1
	fighter.knocked_down = true
	fighter._down_time = .4
	var locked := {}
	var caught := false
	for i in roundi(0.5 * hz):
		await physics_frame
		caught = caught or fighter._solid_deck == deck
		for id in _locked(fighter, deck):
			locked[id] = true
	_check(caught, "deck change: the upper deck catches him")
	_check(locked.is_empty(), "deck change: nothing locked under the upper deck, was %s" % [locked.keys()])
	fighter.free()
	await physics_frame


# A weapon ignores the limbs of the fighter who held it. When that fighter is
# removed first, containment must still return the weapon to the floor.
func _orphaned_prop(stage: Node3D, label: String) -> void:
	var fighter := await _stand(stage, stage.get_node("SpawnP1").global_position.x)
	var prop: WeaponProp = STAFF.instantiate()
	prop.position = fighter.pelvis.global_position
	root.add_child(prop)
	await physics_frame
	_check(prop.pickup(fighter), "%s hands over the staff" % label)
	await _ticks(2)
	prop.drop()
	fighter.free()
	await _ticks(2)
	var top := prop.global_position
	var ray := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 4, 1)
	var floor_y: float = root.world_3d.direct_space_state.intersect_ray(ray).position.y
	prop.global_position.y = floor_y - 0.4
	prop.linear_velocity = Vector3.DOWN * 5.0
	await _ticks(3)
	_check(prop.global_position.y > floor_y - 0.05,
		"%s returns a weapon whose last holder is gone (y=%.2f floor=%.2f)" % [label, prop.global_position.y, floor_y])
	prop.free()
	await physics_frame
