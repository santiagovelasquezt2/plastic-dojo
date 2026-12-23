class_name BotWorld
extends RefCounted
## Read-only observations, world XY in metres, Y up. Each snapshot is a new
## value tree shared by the seats and retained by their reaction queues.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
var _surfaces: Array[CollisionShape3D] = []
var _hazards: Array[CollisionShape3D] = []
var _boxes: Array[AABB] = []
var _hazard_positions := {}
var _hazard_tick := 0
var _bounds := Vector2(INF, -INF)


func _init(stage: Node3D) -> void:
	for shape: CollisionShape3D in stage.find_children("*", "CollisionShape3D", true, false):
		var body := shape.get_parent() as StaticBody3D
		if not body or not shape.shape:
			continue
		if body is AnimatableBody3D and body.collision_layer & 256:
			_hazards.append(shape)
		elif body.collision_layer & (Fighter.WORLD | Fighter.PLATFORM):
			var local := shape.shape.get_debug_mesh().get_aabb()
			var box := shape.global_transform * local
			# Narrow convex floor slabs in Forest and Hideout still provide
			# footing. Only the tall box barriers are vertical walls.
			if shape.shape is BoxShape3D and box.size.x < box.size.y:
				continue
			_surfaces.append(shape)
			_boxes.append(local)
			if body.collision_layer & Fighter.WORLD:
				_bounds.x = minf(_bounds.x, box.position.x)
				_bounds.y = maxf(_bounds.y, box.end.x)


static func xy(point: Vector3) -> Vector2:
	return Vector2(point.x, point.y)


static func observe(fighter: Fighter, seat: int, team: int) -> Dictionary:
	return {
		seat=seat, team=team, pos=xy(fighter.pelvis.global_position),
		vel=xy(fighter.pelvis.linear_velocity), facing=fighter.facing,
		health=fighter.health, chi=fighter.chi, action=fighter.action,
		frame=fighter.frame, guarding=fighter.action == &"guard" and fighter._hold,
		guard_dir=xy(fighter._direction) if fighter.action == &"guard" and fighter._hold else Vector2.ZERO,
		knocked_down=fighter.knocked_down, airborne=not fighter.grounded,
		stunned=fighter.in_hitstun(), held=is_instance_valid(fighter.held_by),
		carrying=is_instance_valid(fighter.carrying), objective=fighter.holding_prop,
		weapon=fighter.held_prop.kind if is_instance_valid(fighter.held_prop) else &"",
	}


# Equal-cost pickups and simultaneous hazards must have stable priority
# after a respawn or a scene reordering. Positions are already projected.
static func _prop_before(a: Dictionary, b: Dictionary) -> bool:
	if a.pos != b.pos:
		return a.pos < b.pos
	if a.kind != b.kind:
		return String(a.kind) < String(b.kind)
	return a.vel < b.vel


# Sample the same visible moving points as hazards. This stays behind the
# reaction queue, including when a sail changes direction relative to a bot.
func _sweeps(tick: int) -> Array[Vector4]:
	var result: Array[Vector4] = []
	var hz := Engine.physics_ticks_per_second
	var dt := float(tick - _hazard_tick) / hz
	for shape in _hazards:
		if not is_instance_valid(shape) or shape.disabled:
			continue
		var pos := xy(shape.global_position)
		var speed := Vector2.ZERO
		if dt > 0 and dt < .1 and _hazard_positions.has(shape):
			speed = (pos - _hazard_positions[shape]) / dt
		result.append(Vector4(pos.x, pos.y, speed.x, speed.y))
		_hazard_positions[shape] = pos
	_hazard_tick = tick
	result.sort()
	return result


func snapshot(arena: Node, teams: Array[int], sim_tick := -1) -> Dictionary:
	var fighters := []
	for i in arena.fighters.size():
		fighters.append(observe(arena.fighters[i], i, teams[i] if i < teams.size() else -1))
	var props := []
	for prop: WeaponProp in arena.get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if arena.is_ancestor_of(prop) and prop.available():
			props.append({kind=prop.kind, pos=xy(prop.global_position), vel=xy(prop.linear_velocity)})
	props.sort_custom(_prop_before)
	var hazards: Array[Vector2] = []
	for shape in _hazards:
		if is_instance_valid(shape) and not shape.disabled:
			hazards.append(xy(shape.global_position))
	hazards.sort() # All hazards share one avoidance rule.
	# A support interval is (left, right, top). Reproject for moving decks.
	var platforms := []
	for i in _surfaces.size():
		var shape := _surfaces[i]
		if is_instance_valid(shape) and not shape.disabled and shape.get_parent().collision_layer:
			var box := shape.global_transform * _boxes[i]
			platforms.append(Vector3(box.position.x, box.end.x, box.end.y))
	platforms.sort()
	var goal := {}
	var mode = arena.mode
	if mode and "zone" in mode:
		goal = {pos=xy(mode.zone.global_position), width=mode.zone.width}
	elif mode and "prop" in mode:
		goal = {pos=xy(mode.prop.global_position), vel=xy(mode.prop.linear_velocity),
			carrier=mode.carrier, armed=mode.is_armed()}
		if "basket" in mode:
			goal.basket = xy(mode.basket.global_position)
			goal.side = absf(mode.basket.rotation.z) > 1
			goal.radius = mode.basket.radius
			goal.thrower = mode.thrower
			if not hazards.is_empty():
				var tick := sim_tick if sim_tick >= 0 else (int(arena.sim_tick) if "sim_tick" in arena else 0)
				goal.sweeps = _sweeps(tick)
			goal.speed = mode.launch_velocity(Vector3.RIGHT, 1).length()
			goal.gravity = mode.prop.gravity_scale * ProjectSettings.get_setting("physics/3d/default_gravity")
	return {fighters=fighters, props=props, hazards=hazards, platforms=platforms,
		bounds=_bounds if _bounds.x < _bounds.y else Vector2(-8, 8),
		mode=arena.mode_name, goal=goal}
