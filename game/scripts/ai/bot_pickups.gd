extends RefCounted
## Shared loose equipment. Stage choices are based on bot_ai_footage_evidence.md.
## The order, contents and 2.4 s / 12–18 s schedule are estimates.
const ITEMS := {
	&"clay_pot": preload("res://scenes/props/clay_pot.tscn"),
	&"gold_pot": preload("res://scenes/props/gold_pot.tscn"),
	&"crate": preload("res://scenes/props/crate.tscn"),
	&"staff": preload("res://scenes/props/staff.tscn"),
	&"nunchaku": preload("res://scenes/props/nunchaku.tscn"),
	&"fish": preload("res://scenes/props/fish.tscn"),
	&"noodles": preload("res://scenes/props/noodles.tscn"),
	&"shuriken": preload("res://scenes/props/shuriken.tscn"),
}
const POOLS := {
	&"Glade": [&"clay_pot", &"staff", &"crate", &"gold_pot", &"noodles"],
	&"Village": [&"gold_pot", &"crate", &"clay_pot"],
	&"Windmill": [&"gold_pot", &"shuriken", &"clay_pot", &"nunchaku"],
	&"WhaleRestaurant": [&"crate", &"nunchaku", &"staff", &"gold_pot", &"fish"],
	&"LionTemple": [&"gold_pot", &"fish", &"staff"],
	&"StaringForest": [&"shuriken", &"clay_pot", &"crate"],
	&"CityPark": [&"clay_pot", &"staff", &"gold_pot"],
	&"NinjaHideout": [&"clay_pot", &"nunchaku", &"staff"],
}
var _rng := RandomNumberGenerator.new()
var _ticks: int
var _drops := 0


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_ticks = roundi(2.4 * Engine.physics_ticks_per_second)


func tick(arena: Node3D, ticks: int) -> void:
	_ticks -= ticks
	if _ticks > 0:
		return
	_ticks = _rng.randi_range(12, 18) * Engine.physics_ticks_per_second
	var occupied: Array[Vector3] = []
	for prop: WeaponProp in arena.get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if not arena.is_ancestor_of(prop) or prop.is_queued_for_deletion() or prop.kind == &"chi_statue":
			continue
		# Loose bodies can float in the water or fall through a cliff lane.
		# Neither should consume a slot for the rest of the round.
		if prop.available() and prop.global_position.y < -1.0:
			prop.queue_free()
		else:
			occupied.append(prop.global_position)
	if occupied.size() >= 2:
		return
	var pool: Array = POOLS[arena.stage.name]
	var choice := _drops % pool.size() if arena.stage.name == &"Windmill" else _rng.randi_range(0, pool.size() - 1)
	var kind: StringName = pool[choice]
	if "prop" in arena.mode:
		occupied.append(arena.mode.prop.global_position)
		if kind == &"fish" and "basket" in arena.mode:
			kind = &"gold_pot" # only one scoring fish
	for fighter in arena.fighters:
		occupied.append(fighter.pelvis.global_position)
	var side := 1 if _rng.randi_range(0, 1) else -1
	var probes: Array[Vector3] = []
	# Let the hill fight draw gear upstairs without requiring a detour.
	if "zone" in arena.mode:
		var zone: Node3D = arena.mode.zone
		for fraction in [.28 * side, -.28 * side, 0.0]:
			probes.append(zone.global_position + Vector3(zone.width * fraction, 1.2, 0))
	for x: float in [2.2 * side, -2.2 * side, 0.0, 4.0 * side, -4.0 * side]:
		probes.append(Vector3(x, 1.2, 0))
	var space := arena.get_world_3d().direct_space_state
	for start in probes:
		var mask := ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM
		var ray := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 2.5, mask)
		var floor_hit := space.intersect_ray(ray)
		if floor_hit.is_empty() or floor_hit.normal.y < .7:
			continue
		var point: Vector3 = floor_hit.position + Vector3.UP * .75
		if occupied.any(func(p): return p.distance_squared_to(point) < 1.8 * 1.8):
			continue
		if not _supported(space, point, mask):
			continue
		var item: WeaponProp = ITEMS[kind].instantiate()
		if kind == &"gold_pot":
			item.contents = ITEMS[&"shuriken"]
		elif kind == &"clay_pot":
			item.contents = ITEMS[&"noodles"]
		elif kind == &"crate":
			item.contents = ITEMS[&"nunchaku"]
		item.position = arena.to_local(point)
		arena.add_child(item)
		_drops += 1
		break


# Leave room for a fighter on either side. Check both ends of slopes too.
func _supported(space: PhysicsDirectSpaceState3D, point: Vector3, mask: int) -> bool:
	for side: float in [-.85, .85]:
		var start := point + Vector3.RIGHT * side
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start,
				start + Vector3.DOWN * 1.3, mask))
		if hit.is_empty() or hit.normal.y < .7:
			return false
	return true
