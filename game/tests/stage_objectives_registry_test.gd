extends SceneTree
## GAP-278: the objective registry against the real collision of all eight
## stages at match scale. Run at --fixed-fps 60 and 120.
const Registry := preload("res://scripts/modes/stage_objectives_registry.gd")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const FISH := preload("res://scenes/props/fish.tscn")
const BALL := preload("res://scenes/modes/dodgeball.tscn")
const H := Registry.H
const SCENES := {
	&"Glade": "glade", &"StaringForest": "staring_forest", &"Village": "village",
	&"Windmill": "windmill", &"WhaleRestaurant": "whale_restaurant",
	&"LionTemple": "lion_temple", &"NinjaHideout": "ninja_hideout", &"CityPark": "city_park",
}
## Layer 1 is solid ground, layer 2 the pass-through decks.
const WALKABLE := 1 | 2

var hz := 60
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[OBJECTIVES] FAIL %d Hz %s" % [hz, msg])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(Registry.stage_ids().size() == 8 and SCENES.size() == 8, "eight stages")
	_validator()
	for id: StringName in SCENES:
		_check(Registry.has_stage(id), "%s registered" % id)
		if not Registry.has_stage(id):
			continue
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % SCENES[id]).instantiate()
		_check(stage.name == id, "%s matches the scene root name %s" % [id, stage.name])
		stage.scale = Vector3.ONE * H
		if id == &"Windmill":
			# Timed against the sail contacts before they moved onto the drawn
			# sails (cOZJkHw1MEw M1, about 107 s). 38.7 degrees keeps that
			# timing: a sail rail sweeps the left end of this hill.
			stage.opening_degrees = 38.7
		root.add_child(stage)
		await _ticks(3)
		var entry := Registry.objectives(id)
		var bounds := _bounds(stage)
		var errors := Registry.validate_against_stage_bounds(id, bounds)
		_check(errors.is_empty(), "%s in %s: %s" % [id, bounds, errors])
		_baskets(id, stage, entry, bounds)
		_decks(id, stage, entry)
		await _rest(id, "fish", FISH, entry.fish_spawn, bounds)
		await _rest(id, "ball", BALL, entry.dodgeball_spawn, bounds)
		for hill: Dictionary in entry.koth_hills:
			await _stand(id, hill)
		stage.free()
		await physics_frame
	print("[OBJECTIVES] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(1 if failures else 0)


func _validator() -> void:
	var roomy := AABB(Vector3(-20, -1, -2), Vector3(40, 30, 4))
	_check(Registry.validate_against_stage_bounds(&"Nowhere", roomy).size() == 1, "unknown stage")
	_check(not Registry.validate_against_stage_bounds(&"Glade", AABB()).is_empty(), "empty bounds")
	_check(not Registry.validate_against_stage_bounds(&"Glade",
		AABB(Vector3(-1, -1, -2), Vector3(2, 30, 4))).is_empty(), "narrow bounds rejected")
	_check(not Registry.validate_against_stage_bounds(&"Glade",
		AABB(Vector3(-20, 1, -2), Vector3(40, 30, 4))).is_empty(), "high floor rejected")
	var copy := Registry.objectives(&"Glade")
	copy.fish_spawn = copy.baskets[0].position
	_check(Registry.validate_entry(&"Glade", copy, roomy).size() == 1, "overlap rejected")
	copy.fish_spawn = Vector3(NAN, 1, 0)
	_check(not Registry.validate_entry(&"Glade", copy, roomy).is_empty(), "NaN rejected")
	copy = Registry.objectives(&"Glade")
	copy.koth_hills.append(copy.koth_hills[0].duplicate())
	_check(not Registry.validate_entry(&"Glade", copy, roomy).is_empty(), "stacked hills rejected")
	_check(Registry.objectives(&"Glade").koth_hills.size() == 1, "objectives returns a copy")
	_check(Registry.objectives(&"Nowhere").is_empty(), "no default entry")


# Arena limits in fighter heights, read from the live collision shapes. Walls
# give the X limits. The open Whale dock uses the reach of its floor and decks.
func _bounds(stage: Node3D) -> AABB:
	var left := INF
	var right := -INF
	var walls := stage.get_node_or_null("Walls")
	if walls:
		# The end walls are the two outermost shapes. Measure their inner faces.
		var boxes := _shape_boxes(walls)
		var lowest := INF
		var highest := -INF
		for box: AABB in boxes:
			if box.get_center().x < lowest:
				lowest = box.get_center().x
				left = box.end.x
			if box.get_center().x > highest:
				highest = box.get_center().x
				right = box.position.x
	else:
		for child in stage.get_children():
			if child is StaticBody3D:
				for box: AABB in _shape_boxes(child):
					left = minf(left, box.position.x)
					right = maxf(right, box.end.x)
		# Ninja Hideout has open sky past both cliffs (5bfIZyc1oE0 about 75 s,
		# 4E_mzoBrWxg 303 s) and the reference net hangs over the left abyss
		# (15XpiA3d4AU). The air out to the stage's own side limit is in play.
		if stage.name == &"NinjaHideout":
			left = minf(left, -stage.kill_x * stage.global_basis.x.length())
			right = maxf(right, stage.kill_x * stage.global_basis.x.length())
	var floor_y := INF
	for box: AABB in _shape_boxes(stage.get_node("Floor")):
		for i in range(1, 20):
			var x := lerpf(box.position.x, box.end.x, i / 20.0)
			var hit := _ray(Vector3(x, box.end.y + 0.1, 0), box.position.y - 0.1, 1)
			if not hit.is_empty() and hit.normal.y > 0.5:
				floor_y = minf(floor_y, hit.position.y)
	_check(is_finite(left) and is_finite(right) and is_finite(floor_y),
		"%s has measurable bounds" % stage.name)
	return AABB(Vector3(left, floor_y - 0.01, -H) / H, Vector3(right - left, 20 * H, 2 * H) / H)


func _shape_boxes(body: Node) -> Array:
	var boxes := []
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
		if not shape.disabled:
			boxes.append(shape.global_transform * shape.shape.get_debug_mesh().get_aabb())
	return boxes


func _ray(from: Vector3, to_y: float, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, Vector3(from.x, to_y, from.z), mask)
	return root.world_3d.direct_space_state.intersect_ray(query)


func _baskets(id: StringName, stage: Node3D, entry: Dictionary, bounds: AABB) -> void:
	for basket: Dictionary in entry.baskets:
		var at := Registry.world_position(basket.position)
		var hit := _ray(at, -4.0, WALKABLE)
		var drop: float = basket.position.y if hit.is_empty() else (at.y - hit.position.y) / H
		_check(absf(drop - basket.height_clearance) < 0.05,
			"%s height_clearance %.3f, measured %.3f" % [id, basket.height_clearance, drop])
		_check(basket.position.y > bounds.position.y + 0.3,
			"%s basket above the floor" % id)
		_check(basket.team == -1 and basket.slot >= 0, "%s basket seat" % id)


# Ground under the whole hill strip must be the named platform, at its height.
func _decks(id: StringName, stage: Node3D, entry: Dictionary) -> void:
	for hill: Dictionary in entry.koth_hills:
		var deck := stage.get_node_or_null(NodePath(hill.elevated_platform_name))
		_check(deck is StaticBody3D, "%s platform %s exists" % [id, hill.elevated_platform_name])
		if deck == null:
			continue
		for t in [-0.95, -0.5, 0.0, 0.5, 0.95]:
			var x: float = hill.center.x + t * hill.half_extents.x
			var y: float = hill.center.y + (x - hill.center.x) * tan(hill.tilt)
			var hit := _ray(Vector3(x, y + 0.2, 0) * H, (y - 0.3) * H, WALKABLE)
			var found: bool = not hit.is_empty() and (hit.collider == deck or deck.is_ancestor_of(hit.collider))
			_check(found and absf(hit.position.y / H - y) < 0.06,
				"%s hill at t=%.2f is on %s at y=%.3f (hit %s)" % [id, t, hill.elevated_platform_name, y,
				"nothing" if hit.is_empty() else "%s y=%.3f" % [hit.collider.name, hit.position.y / H]])


# A loose prop released at the spawn must land inside the arena and stay.
func _rest(id: StringName, label: String, scene: PackedScene, spawn: Vector3, bounds: AABB) -> void:
	var prop: RigidBody3D = scene.instantiate()
	if prop is WeaponProp:
		prop.mode_managed = true
	prop.position = Registry.world_position(spawn)
	root.add_child(prop)
	await _ticks(2 * hz)
	var at := prop.global_position / H
	_check(at.is_finite() and at.x > bounds.position.x and at.x < bounds.end.x
		and at.y > bounds.position.y and at.y > spawn.y - 1.2,
		"%s %s rests on the stage: spawn %s now %s" % [id, label, spawn, at])
	prop.free()
	await physics_frame


# A fighter standing anywhere along the strip satisfies the hill mode's rule.
func _stand(id: StringName, hill: Dictionary) -> void:
	for t in [-0.7, 0.0, 0.7]:
		var x: float = hill.center.x + t * hill.half_extents.x
		var y: float = hill.center.y + (x - hill.center.x) * tan(hill.tilt)
		var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
		fighter.position = Vector3(x, y, 0) * H + Vector3.UP * 0.1
		root.add_child(fighter)
		await _ticks(hz / 2)
		var local := Transform3D(Basis(Vector3.BACK, hill.tilt),
			Registry.world_position(hill.center)).affine_inverse() * fighter.pelvis.global_position
		_check(fighter.grounded and fighter.health == 100
			and absf(local.x) <= hill.half_extents.x * H
			and absf(local.y - 0.795) < hill.half_extents.y * H,
			"%s hill holds a fighter at t=%.1f (grounded=%s hp=%d local=%s)" % [
			id, t, fighter.grounded, fighter.health, local])
		fighter.free()
		await physics_frame
