extends SceneTree
## Dense containment sweep of all eight stages at match scale. Every case runs
## in its own physics world, so a stage's cases step together in one process.
## Usage: --fixed-fps 60|120 --script ... [-- stage[,stage] [only=<case text>]]
##
## A case fails when a body
## - sits inside a solid (floor, wall, foundation) for 0.2 s or longer
## - goes past the inner face of an end wall
## - needs the tunnelling rescue, or is KO'd anywhere but in an open fall
## - passes down through a one-way deck, since no case ever asks to drop
## - loses the 2D plane, or a fighter ends up neither supported nor KO'd
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Items := preload("res://scripts/ai/bot_pickups.gd").ITEMS
const H := ActiveRagdollFighter.H
const STAGES := ["glade", "staring_forest", "village", "windmill",
	"whale_restaurant", "lion_temple", "ninja_hideout", "city_park"]
const OPEN := ["whale_restaurant", "ninja_hideout"] # a drop or water beside the floor
const WORLDS := 24
const SECONDS := 1.8
const EMBED := 0.2 # s; at twice game speed the solver may need a few ticks to push a limb out
const MAX_RETURNS := 45
const MAX_PROP_RETURNS := 6 # one prop returned more often than this is stuck
const MAX_CATCHES := 4 # fighters lifted back onto a deck, per stage
const FAST := 30.0 # m/s, above any speed the game's own hits reach (17.6)

var hz := 60
var only := ""
var cases := 0
var failed := 0
var assertions := 0
var catches := 0 # fighters the deck guard lifted back
var returns := 0 # props the containment guard put back


class Case:
	var id: String
	var at: Vector3
	var velocity: Vector3
	var spin: float
	var kind: StringName # empty for a fighter
	var fighter: ActiveRagdollFighter
	var prop: WeaponProp
	var parts: Array = []
	var inside := {}
	var under := {} # part -> [height of the solid top it crossed, ticks below it]
	var beyond := {} # part -> ticks past an end wall
	var seen := {} # part -> position last tick
	var faults := {}
	var legal_ko := false
	var last := Vector3.INF
	var deck_low := 0 # readings in a row well below that deck
	var deck_through := false # it went under the deck itself, not off its end
	var deck_y := -INF # top of a deck the body has passed through from above


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var names: Array = STAGES
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			only = arg.trim_prefix("only=")
		else:
			names = arg.split(",")
	for label: String in names:
		await _sweep(label)
	print("[MAP_SWEEP] %s %d Hz cases=%d failed=%d assertions=%d" % [
		"PASS" if failed == 0 and cases > 0 else "FAIL", hz, cases, failed, assertions])
	print("[MAP_SWEEP] props returned by the guard: %d" % returns)
	quit(1 if failed or cases == 0 else 0)


func _sweep(label: String) -> void:
	var started := Time.get_ticks_msec()
	var worlds: Array = []
	for i in WORLDS:
		var view := SubViewport.new()
		view.own_world_3d = true
		view.size = Vector2i(2, 2)
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(view)
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % label).instantiate()
		stage.scale = Vector3.ONE * H
		view.add_child(stage)
		worlds.append(stage)
	for _i in 3:
		await physics_frame
	var span := _span(worlds[0], label)
	var todo := _cases(worlds[0], span)
	var bad := 0
	var returned := returns
	var caught := catches
	var total := todo.size()
	while not todo.is_empty():
		var batch: Array = todo.slice(0, WORLDS)
		todo = todo.slice(WORLDS)
		await _run_batch(batch, worlds, label, span)
		for case: Case in batch:
			assertions += 6
			if not case.faults.is_empty():
				bad += 1
				printerr("[MAP_SWEEP] FAIL %d Hz %s %s %s" % [hz, label, case.id, case.faults])
	for stage: Node3D in worlds:
		stage.get_parent().free()
	await physics_frame
	# The guard is a last resort. At 30 m/s it returned up to 41 props on a
	# stage. Far more would mean the props' own collision has stopped working.
	assertions += 1
	if returns - returned > MAX_RETURNS:
		bad += 1
		printerr("[MAP_SWEEP] FAIL %d Hz %s guard returned %d props" % [hz, label, returns - returned])
	assertions += 1
	print("[MAP_SWEEP] %d Hz %s guards: props %d, decks %d" % [hz, label, returns - returned, catches - caught])
	if catches - caught > MAX_CATCHES:
		bad += 1
		printerr("[MAP_SWEEP] FAIL %d Hz %s deck guard fired %d times" % [hz, label, catches - caught])
	cases += total
	failed += bad
	print("[MAP_SWEEP] %d Hz %-17s cases=%d failed=%d x=[%.2f, %.2f] %.0fs" % [
		hz, label, total, bad, span.x, span.y, (Time.get_ticks_msec() - started) / 1000.0])


## The limits of legal travel: the end walls, or the far edges of an open stage.
func _span(stage: Node3D, label: String) -> Vector2:
	var span := Vector2(-INF, INF)
	var space := stage.get_world_3d().direct_space_state
	for side in [-1, 1]:
		var hit := _ray(space, Vector3(0, 9 * H, 0), Vector3(side * 60, 9 * H, 0), 1)
		if not hit.is_empty():
			span[0 if side < 0 else 1] = hit.position.x
	assertions += 1
	if label not in OPEN and not (is_finite(span.x) and is_finite(span.y)):
		failed += 1
		printerr("[MAP_SWEEP] FAIL %s has an open side %s" % [label, span])
	return span


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


## Every place to stand at this x, highest first. Decks (2) and solid ground (1).
func _tops(space: PhysicsDirectSpaceState3D, x: float) -> Array:
	var tops: Array = []
	var y := 14.0 * H
	while tops.size() < 6:
		var hit := _ray(space, Vector3(x, y, 0), Vector3(x, -3, 0), 1 | 2)
		if hit.is_empty() or hit.position.y > 13.9 * H:
			break
		tops.append(hit.position.y)
		if hit.collider.collision_layer & 1:
			break
		y = hit.position.y - 0.05
		# A deck can lie on rock. Ground that runs on inside the rock is no place
		# to stand.
		var below := PhysicsPointQueryParameters3D.new()
		below.position = Vector3(x, y, 0)
		below.collision_mask = 1
		if not space.intersect_point(below, 1).is_empty():
			break
	return tops


func _cases(stage: Node3D, span: Vector2) -> Array:
	var list: Array = []
	var space := stage.get_world_3d().direct_space_state
	var low := maxf(span.x, -10.0 * H)
	var high := minf(span.y, 10.0 * H)
	var columns: Array[float] = []
	var x := low + 0.3
	while x < high - 0.2:
		if not _tops(space, x).is_empty():
			columns.append(x)
		x += 0.37
	if columns[-1] < high - 0.35 and not _tops(space, high - 0.3).is_empty():
		columns.append(high - 0.3)
	var kinds: Array = Items.keys()
	for i in columns.size():
		x = columns[i]
		for top: float in _tops(space, x):
			var at := Vector3(x, top, 0)
			var name := "x=%.2f top=%.2f" % [x, top]
			_add(list, "drop " + name, at + Vector3.UP * 1.0, Vector3.ZERO, 0)
			_add(list, "slam " + name, at + Vector3.UP * 0.9, Vector3.DOWN * FAST, 0)
			var lean := 1.0 if i % 2 else -1.0
			_add(list, "tumble " + name, at + Vector3.UP * 1.0, Vector3(lean * 0.6, -0.8, 0) * FAST, 15 * lean)
			_add(list, "prop " + name, at + Vector3.UP * 1.0, Vector3(lean * 6, -FAST, 0), 8 * lean, kinds[i % kinds.size()])
	for side in [-1, 1]:
		var face: float = span.x if side < 0 else span.y
		if not is_finite(face):
			continue
		for up in [0.1, 1.5, 4.0, 9.0, 16.0]:
			for rise in [0.0, 0.5]:
				var from := Vector3(face - side * 1.4, up * H, 0)
				var inside := _ray(space, from + Vector3.UP * 12, from + Vector3.DOWN * 0.3, 1)
				if not inside.is_empty() and inside.position.y > from.y:
					from.y = inside.position.y + 0.1
				var velocity := Vector3(side, rise, 0).normalized() * FAST
				var name := "side=%d up=%.1f rise=%.1f" % [side, up, rise]
				_add(list, "wall " + name, from, velocity, 0)
				_add(list, "wallspin " + name, from, velocity, -side * 20)
				_add(list, "wallprop " + name, from + Vector3.UP, velocity, 9, kinds[(list.size()) % kinds.size()])
	return list.filter(func(c: Case) -> bool: return only == "" or c.id.contains(only))


func _add(list: Array, id: String, at: Vector3, velocity: Vector3, spin: float, kind: StringName = &"") -> void:
	var case := Case.new()
	case.id = id if kind == &"" else "%s %s" % [id, kind]
	case.at = at
	case.velocity = velocity
	case.spin = spin
	case.kind = kind
	list.append(case)


func _run_batch(batch: Array, worlds: Array, label: String, span: Vector2) -> void:
	for i in batch.size():
		var case: Case = batch[i]
		var view: Node = worlds[i].get_parent()
		if case.kind == &"":
			case.fighter = FIGHTER.instantiate()
			case.fighter.position = case.at
			case.fighter.facing = 1 if case.at.x < 0 else -1
			view.add_child(case.fighter)
			case.parts = case.fighter.bodies.values()
		else:
			case.prop = Items[case.kind].instantiate()
			case.prop.position = case.at
			view.add_child(case.prop)
			case.parts = case.prop._parts.duplicate()
		_clear_spawn(case, span)
	await physics_frame
	for case: Case in batch:
		# Never clear a knockdown here: the pendulum may already have hit a
		# fighter on its first tick, and the game always resets both together.
		if case.fighter and case.spin != 0:
			case.fighter.knocked_down = true
			case.fighter._down_time = 0.4
		for part: RigidBody3D in case.parts:
			part.linear_velocity = case.velocity
			part.angular_velocity = Vector3(0, 0, case.spin)
	for _t in roundi(SECONDS * hz):
		await physics_frame
		for i in batch.size():
			_watch(batch[i], worlds[i], label, span)
	# A fighter tipping over an edge has nothing below for a moment. Look again
	# half a second later: by then one that hovers is the only one still there.
	var airborne := batch.any(func(c: Case) -> bool:
		return c.fighter and c.fighter.health > 0 and not _supported(c, worlds[batch.find(c)]))
	if airborne:
		for _t in roundi(0.5 * hz):
			await physics_frame
			for i in batch.size():
				_watch(batch[i], worlds[i], label, span)
	for i in batch.size():
		var case: Case = batch[i]
		if case.fighter:
			if case.fighter.health > 0 and case.at.y < 6 * H and not _supported(case, worlds[i]):
				case.faults["unsupported at %s" % case.fighter.pelvis.global_position] = true
			catches += int(case.fighter.get_meta(&"deck_catches", 0))
			case.fighter.free()
		elif is_instance_valid(case.prop):
			var times := int(case.prop.get_meta(&"solid_returns", 0))
			returns += times
			if times > MAX_PROP_RETURNS:
				case.faults["stuck: returned %d times" % times] = true
			if times > 3 and only != "":
				print("[MAP_SWEEP] guard returned %s %d times, now at %s" % [case.id, times, case.prop.global_position])
			case.prop.free()
	await physics_frame


## Nobody starts inside a wall: slide a case inward until every part is clear.
func _clear_spawn(case: Case, span: Vector2) -> void:
	var over := 0.0
	for part: RigidBody3D in case.parts:
		var x := part.global_position.x
		var side := 1.0 if case.at.x > 0 else -1.0
		var face := span.y if side > 0 else span.x
		if is_finite(face):
			over = maxf(over, (x - face) * side + 0.08)
	if over > 0.0:
		var root_body: Node3D = case.fighter if case.fighter else case.prop
		root_body.position.x -= signf(case.at.x) * over


func _supported(case: Case, stage: Node3D) -> bool:
	var hip := case.fighter.pelvis.global_position
	if case.fighter.pelvis.linear_velocity.length() > 1.5:
		return true # still moving
	var space := stage.get_world_3d().direct_space_state
	if not _ray(space, hip, hip + Vector3.DOWN * 1.2, 1 | 2 | 256).is_empty():
		return true
	# Draped over a deck edge: the hip hangs past it while a limb rests on top.
	for part: RigidBody3D in case.parts:
		var p := part.global_position
		var rest := _ray(space, p, p + Vector3.DOWN * 0.35, 1 | 2 | 256)
		if not rest.is_empty() and rest.normal.y > 0.5:
			return true
	return false


## Follow the body's centre from tick to tick. A brief dip into a deck is a hard
## landing. Ending up a third of a metre below it is a fall-through.
## Moving solids are left out: a sail sweeps past a fighter instead of holding one.
func _watch_decks(case: Case, space: PhysicsDirectSpaceState3D) -> void:
	var body: Node3D = case.fighter.pelvis if case.fighter else case.prop
	if not is_instance_valid(body):
		return
	var p := body.global_position
	var inner := false # crossed since the last reading, clear of the deck's ends
	if case.last.is_finite() and p.y < case.last.y:
		var ray := PhysicsRayQueryParameters3D.create(case.last, p, 2)
		ray.hit_back_faces = false
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y > 0.5:
			if hit.position.y > case.deck_y:
				case.deck_y = hit.position.y
				inner = [-0.35, 0.35].all(func(dx: float) -> bool:
					var at: Vector3 = hit.position + Vector3(dx, 0.4, 0)
					return not _ray(space, at, at + Vector3.DOWN * 0.8, 2).is_empty())
	# This reads the pose before the stage's own tick. The guard acts in it, so
	# only a hip that is still below on the next reading has fallen through.
	case.deck_low = case.deck_low + 1 if p.y < case.deck_y - 0.35 else 0
	if p.y > case.deck_y:
		case.deck_y = -INF
	elif case.deck_low == 1:
		case.deck_through = inner or not _ray(space, p, Vector3(p.x, case.deck_y + 0.3, p.z), 2).is_empty()
	elif case.deck_low >= 2:
		# Sliding along the top and off the end is not a fall-through.
		if not case.deck_through:
			case.deck_y = -INF
		else:
			case.faults["fell through a deck"] = "%.2f m below, guard fired %d times" % [
				case.deck_y - p.y, body.get_meta(&"deck_catches", 0)]
	case.last = p


func _watch(case: Case, stage: Node3D, label: String, span: Vector2) -> void:
	var space := stage.get_world_3d().direct_space_state
	if case.legal_ko:
		return # a finished fall may drift under the end walls
	_watch_decks(case, space)
	for part in case.parts:
		if not is_instance_valid(part):
			continue
		var p: Vector3 = part.global_position
		if case.prop and label in OPEN and p.y < -1.0:
			return # lost equipment; bot_pickups.gd collects it
		if not p.is_finite() or absf(p.z) > 0.05:
			case.faults["left the plane"] = true
		# This runs before the stage's own tick, so the overshoot its guard is
		# about to correct shows for one tick. Two in a row is an escape.
		var past := p.x < span.x - 0.02 or p.x > span.y + 0.02
		case.beyond[part] = case.beyond.get(part, 0) + 1 if past else 0
		if case.beyond[part] >= 2:
			case.faults["%s past the wall" % part.name] = true
		# The centre of a limb or prop belongs outside every solid.
		var query := PhysicsPointQueryParameters3D.new()
		query.position = p
		query.collision_mask = 1
		var deep := not space.intersect_point(query, 1).is_empty()
		case.inside[part] = case.inside.get(part, 0) + 1 if deep else 0
		# A thin floor hides a limb that went right through, so follow crossings.
		var was: Vector3 = case.seen.get(part, p)
		case.seen[part] = p
		if p.y < was.y and case.fighter:
			var top := _ray(space, was, p, 1)
			if not top.is_empty() and top.normal.y > 0.5 and not case.under.has(part):
				case.under[part] = [top.position.y, 0]
		if case.under.has(part):
			case.under[part][1] += 1
			if p.y > case.under[part][0] or case.fighter.pelvis.global_position.y < case.under[part][0]:
				case.under.erase(part)
			elif case.under[part][1] >= roundi(EMBED * hz):
				case.faults["%s under a floor" % part.name] = true
		if case.inside[part] >= roundi(EMBED * hz):
			case.faults["%s inside a solid" % part.name] = snappedf(case.inside[part] / float(hz), 0.01)
	if case.fighter:
		if case.fighter.has_meta(&"floor_rescues"):
			case.faults["fell through a floor"] = true
		if case.fighter.health <= 0 and not case.legal_ko:
			var hip := case.fighter.pelvis.global_position
			# Rescues are counted above, so a KO below an open stage is a side fall.
			# It must be in the open: a floor overhead means it went through.
			case.legal_ko = label in OPEN and hip.y < 0 and _ray(space, hip + Vector3.UP * 20, hip, 1).is_empty()
			if not case.legal_ko:
				case.faults["KO"] = true
	elif is_instance_valid(case.prop) and label not in OPEN and case.prop.global_position.y < -0.6:
		case.faults["prop under the floor"] = true
