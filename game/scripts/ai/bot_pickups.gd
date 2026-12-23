extends RefCounted
## Shared loose equipment for CPU Deathmatch on the two studied stages.
## M 4410–4556 and stage_glade [08,21]. Drop times and locations are
## estimates. Never attach to a fighter or respawn an item in their hands.
const POT := preload("res://scenes/props/gold_pot.tscn")
const STAR := preload("res://scenes/props/shuriken.tscn")
const GLADE := [preload("res://scenes/props/clay_pot.tscn"),
	preload("res://scenes/props/staff.tscn"), preload("res://scenes/props/crate.tscn"), POT]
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
	var count := 0
	for prop in arena.get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if arena.is_ancestor_of(prop):
			count += 1
	if count >= 2:
		return
	var scene: PackedScene
	if arena.stage.name == &"Windmill":
		scene = POT if _drops % 2 == 0 else STAR
	else:
		scene = GLADE[_rng.randi_range(0, GLADE.size() - 1)]
	# Seek clear ground on the main lane. Neither teams nor difficulty
	# influence which side gets first access.
	var side := 1 if _rng.randi_range(0, 1) else -1
	for x: float in [2.2 * side, -2.2 * side, 0.0, 4.0 * side, -4.0 * side]:
		var point := Vector3(x, 1.2, 0)
		var ray := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 3, ActiveRagdollFighter.WORLD)
		var floor_hit := arena.get_world_3d().direct_space_state.intersect_ray(ray)
		if floor_hit.is_empty() or floor_hit.normal.y < .7:
			continue
		point = floor_hit.position + Vector3.UP * .75
		if arena.fighters.any(func(f): return f.pelvis.global_position.distance_to(point) < 1.8):
			continue
		var item: WeaponProp = scene.instantiate()
		item.position = arena.to_local(point)
		arena.add_child(item)
		_drops += 1
		break
