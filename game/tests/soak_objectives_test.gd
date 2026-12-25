extends SceneTree
## A loose fish (Capture the Fish) or ball (Dodgeball) must never softlock a
## match. Every launch ends reset to its origin, or at rest where a standing
## fighter can take it, within SETTLE seconds. Static placement of hills,
## baskets and spawns is covered by modes_edge_cases_test.gd, not here.
##
## Run with --fixed-fps 60 and 120. SOAK_STAGE="Whale Restaurant" runs one.
##
## REACHABLE, conservatively:
##  * standing points are upward hits of vertical rays on solid (1) and
##    one-way (2) surfaces, every COLUMN metres, with room for a standing body
##    and inside the stage's and the mode's kill planes;
##  * the search starts at SpawnP1 and SpawnP2 only;
##  * a step is a walk to a neighbouring column, or a jump or fall covering at
##    most JUMP_X sideways whose climb is at most the pelvis rise of a standing
##    jump, one air jump and one upward firefly, MEASURED in this run, less
##    JUMP_MARGIN. Taunting always earns the orb back, so a flight is never
##    out of a fighter's means; the four further orbs are not counted.
##    The boxed path (up, across, down) must be clear of solid geometry.
##  * no wall jumps, wall slides, ledge grips or moving supports.
## TAKEABLE: a reachable standing pelvis lies within GRAB (the mode's own
## pickup radius) of the prop. Mid-air grabs are deliberately not counted.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const CTF := preload("res://scripts/modes/capture_the_fish_mode.gd")
const DODGE := preload("res://scripts/modes/dodgeball_mode.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H

const GRAB := 1.25
const COLUMN := 0.15
const JUMP_X := 2.5
const JUMP_MARGIN := 0.3
const WALK_STEP := 0.3
const SETTLE := 12.0 # seconds to reset or come to rest after the last blow of a sail or other moving hazard
const LONGEST := 3 * SETTLE # seconds with any number of blows; more is a trap
const BLOW := 2.0 # m/s that a moving hazard adds or takes in one tick
const QUIET := 1.0 # seconds within DRIFT that count as rest
const DRIFT := 0.05
const LANES := 16 # independent live props per mode sharing one arena
const SEED := 1224
const NAMES: Array[String] = ["fish", "ball"]
const CLEARED := [.135, .24] # centre above a deck that counts as on it: just under the height at rest
const PINCH := .05 # the temple bob squeezes a prop 9 mm into the floor for a tick; deeper is through it
const TOP_SPEED := [15.0, 23.5]

var hz: int
var cases := 0
var failures := 0
var rise := 0.0 # measured: standing jump, air jump, firefly
var stand := 0.0 # measured: pelvis height over the floor
var label := ""
var space: PhysicsDirectSpaceState3D
var pressed_through := 0 # falls through a one-way deck excused by a sail or other moving hazard
var traps := {} # "stage|prop|reason|x|y" -> [count, example]
var _point_query := PhysicsPointQueryParameters3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[SOAK_OBJ] FAIL %d Hz %s: %s" % [hz, label, text])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120], "rate %d" % hz)
	await physics_frame
	await _measure_fighter()
	var only := OS.get_environment("SOAK_STAGE")
	var began := Time.get_ticks_msec()
	for index in Menu.STAGES.size():
		var stage: String = Menu.STAGES[index]
		if only != "" and stage != only:
			continue
		label = stage
		var from := Time.get_ticks_msec()
		await _soak(index, stage)
		await _recoveries(stage)
		print("[SOAK_OBJ] %s done in %.1f s" % [label, (Time.get_ticks_msec() - from) / 1000.0])
	_print_traps()
	print("[SOAK_OBJ] %d Hz, %d passed, %d failed, %.1f s" % [hz, cases - failures, failures,
			(Time.get_ticks_msec() - began) / 1000.0])
	print("[SOAK_OBJ] %d falls through a one-way deck pressed by a moving hazard" % pressed_through)
	if not failures:
		print("[SOAK_OBJ] PASS %d cases" % cases)
	quit(int(failures > 0))


func _arena(mode: String, stage: String) -> Node:
	var arena := MATCH.instantiate()
	arena.mode_name = mode
	arena.seconds = 3000
	if stage != "Glade":
		arena.select_stage(load(Menu.stage_path(stage)))
	root.add_child(arena)
	return arena


func _close(arena: Node) -> void:
	arena.free()
	await physics_frame


func _wait(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame


# --- the fighter's real reach ----------------------------------------------

func _measure_fighter() -> void:
	label = "measure"
	var arena := _arena("Deathmatch", "Village")
	arena.set_physics_process(false)
	await _wait(1.0)
	var fighter = arena.fighters[0]
	var start: float = fighter.pelvis.global_position.y
	var under: Dictionary = arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			fighter.pelvis.global_position, fighter.pelvis.global_position + Vector3.DOWN * 3, 1))
	stand = start - under.position.y
	fighter.press(&"jump")
	var peak := start
	var second := false
	var falling := 0
	for i in 4 * hz:
		await physics_frame
		var y: float = fighter.pelvis.global_position.y
		falling = falling + 1 if y < peak - .002 else 0
		peak = maxf(peak, y)
		if not second and falling >= 2:
			second = true
			fighter.press(&"jump")
	var jumps := peak - start
	# The same climb again with one orb spent at the top.
	_check(fighter.grounded, "back on the floor before the flight")
	fighter.chi = 1
	fighter.press(&"jump")
	peak = fighter.pelvis.global_position.y
	falling = 0
	var stage_of := 0
	for i in 4 * hz:
		await physics_frame
		var y: float = fighter.pelvis.global_position.y
		falling = falling + 1 if y < peak - .002 else 0
		peak = maxf(peak, y)
		if falling >= 2 and stage_of < 2:
			stage_of += 1
			falling = 0
			fighter.press(&"jump" if stage_of == 1 else &"firefly", Vector2(0, 1 if stage_of == 2 else 0))
	_check(fighter.chi == 0, "the flight spent its orb")
	rise = peak - start
	print("[SOAK_OBJ] %d Hz measured pelvis stand %.3f m, two-jump rise %.3f m, with a firefly %.3f m" % [hz, stand, jumps, rise])
	_check(stand > .6 and stand < 1.0 and jumps > 3.0 and jumps < 8.0 and rise > jumps + 1.0 and rise < 12.0,
			"implausible measurement stand=%.3f jumps=%.3f rise=%.3f" % [stand, jumps, rise])
	await _close(arena)


# --- reachability ----------------------------------------------------------

func _cast(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, mask)
	query.hit_back_faces = false
	return space.intersect_ray(query)


func _inside(point: Vector3, mask: int) -> bool:
	_point_query.position = point
	_point_query.collision_mask = mask
	return not space.intersect_point(_point_query, 1).is_empty()


## Column index -> Array of floor heights.
func _surfaces(arena: Node) -> Dictionary:
	var body := CapsuleShape3D.new()
	body.radius = .22
	body.height = 1.3
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.collision_mask = 1
	var columns := {}
	var low := -2.0 * H
	for i in range(roundi(-18 / COLUMN), roundi(18 / COLUMN) + 1):
		var x := i * COLUMN
		var y := 25.0
		var found: Array[float] = []
		while y > low:
			var hit := _cast(Vector3(x, y, 0), Vector3(x, low, 0), 3)
			if hit.is_empty():
				break
			y = hit.position.y - .05
			if hit.normal.y <= .55:
				continue
			var pelvis := Vector3(x, hit.position.y + stand, 0)
			room.transform = Transform3D(Basis.IDENTITY, Vector3(x, hit.position.y + .95, 0))
			var out: bool = arena.stage.has_method("is_out_of_bounds") and arena.stage.is_out_of_bounds(pelvis)
			if "kill_x" in arena.stage:
				var local: Vector3 = arena.stage.to_local(pelvis)
				out = out or absf(local.x) > arena.stage.kill_x or local.y < arena.stage.kill_y
			if not out and space.intersect_shape(room, 1).is_empty():
				found.append(hit.position.y)
		if not found.is_empty():
			columns[i] = found
	return columns


func _clear_path(a: Vector2, b: Vector2) -> bool:
	var top := maxf(a.y, b.y) + stand + .2
	var path: Array[Vector3] = [Vector3(a.x, a.y + stand, 0), Vector3(a.x, top, 0),
			Vector3(b.x, top, 0), Vector3(b.x, b.y + stand, 0)]
	for i in 3:
		if path[i] != path[i + 1] and not _cast(path[i], path[i + 1], 1).is_empty():
			return false
	return true


## Standing points (x, floor y) reachable from the two 2P spawns.
func _reachable(arena: Node, columns: Dictionary) -> Array[Vector2]:
	var seen := {}
	var queue: Array[Vector2i] = [] # column, surface index
	for seat in 2:
		var mark: Vector3 = arena.stage.get_node("SpawnP%d" % (seat + 1)).global_position
		var best := Vector2i.MAX
		var gap := INF
		for i: int in columns:
			for k in columns[i].size():
				var d := Vector2(i * COLUMN - mark.x, columns[i][k] - mark.y).length()
				if d < gap:
					gap = d
					best = Vector2i(i, k)
		_check(gap < 1.0, "no standing point under SpawnP%d" % (seat + 1))
		if best != Vector2i.MAX and not seen.has(best):
			seen[best] = true
			queue.append(best)
	var span := ceili(JUMP_X / COLUMN)
	var head := 0
	while head < queue.size():
		var node := queue[head]
		head += 1
		var a := Vector2(node.x * COLUMN, columns[node.x][node.y])
		for i in range(node.x - span, node.x + span + 1):
			if not columns.has(i):
				continue
			for k in columns[i].size():
				var next := Vector2i(i, k)
				if seen.has(next):
					continue
				var b := Vector2(i * COLUMN, columns[i][k])
				var walk := absi(i - node.x) <= 2 and absf(b.y - a.y) <= WALK_STEP
				if walk or (b.y - a.y <= rise - JUMP_MARGIN and _clear_path(a, b)):
					seen[next] = true
					queue.append(next)
	var result: Array[Vector2] = []
	for node in queue:
		result.append(Vector2(node.x * COLUMN, columns[node.x][node.y]))
	return result


func _nearest(points: Array[Vector2], at: Vector3) -> float:
	var best := INF
	for p in points:
		best = minf(best, Vector2(at.x - p.x, at.y - p.y - stand).length())
	return best


# --- launches --------------------------------------------------------------

## Left end, middle and right end of every contiguous surface.
func _ledges(columns: Dictionary) -> Array[Vector2]:
	var keys := columns.keys()
	keys.sort()
	var runs: Array = []
	var open: Array = []
	for i: int in keys:
		var next: Array = []
		for y: float in columns[i]:
			var joined: Array = []
			for run: Array in open:
				var last: Vector2 = run[-1]
				if roundi(last.x / COLUMN) == i - 1 and absf(last.y - y) <= WALK_STEP:
					joined = run
					break
			if joined.is_empty():
				runs.append(joined)
			joined.append(Vector2(i * COLUMN, y))
			next.append(joined)
		open = next
	var points: Array[Vector2] = []
	for run: Array in runs:
		if run.size() < 3:
			continue
		for n: int in [1, run.size() / 2, run.size() - 2]:
			points.append(run[n])
	return points


func _jobs(arena: Node, columns: Dictionary, kind: int, stage_index: int) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	var add := func(source: String, at: Vector3, mode: int) -> void:
		# mode 0: gentle drop, 1: spread throw, 2: full-speed throw
		var number := jobs.size()
		var key := SEED * 100000 + stage_index * 10000 + kind * 5000 + number
		var rng := RandomNumberGenerator.new()
		rng.seed = key
		var velocity := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(0, 1), 0)
		if mode > 0:
			var angle := rng.randf_range(0, TAU)
			var speed: float = TOP_SPEED[kind] * (1.0 if mode == 2 else rng.randf_range(.25, 1.0))
			velocity = Vector3(cos(angle), sin(angle), 0) * speed
		if not _inside(at, 1):
			jobs.append({source = source, at = at, velocity = velocity, seed = key, mode = mode})
	for seat in 2:
		var mark: Vector3 = arena.stage.get_node("SpawnP%d" % (seat + 1)).global_position
		for n in 16:
			add.call("spawn%d" % (seat + 1), mark + Vector3.UP * 1.3, 1 + int(n % 3 == 0))
	for point in _ledges(columns):
		var at := Vector3(point.x, point.y, 0)
		for n in 2:
			add.call("drop", at + Vector3.UP * .6, 0)
		for n in 4:
			add.call("ledge", at + Vector3.UP * 1.3, 1 + int(n == 0))
	return jobs


func _shape(prop: RigidBody3D) -> CollisionShape3D:
	return prop.find_children("*", "CollisionShape3D", true, false)[0]


## True while a moving hazard touches the prop.
func _pressed(prop: RigidBody3D, core: Shape3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = core
	query.transform = prop.global_transform * _shape(prop).transform
	query.margin = .1
	query.collision_mask = Fighter.MOVING
	return not space.intersect_shape(query, 1).is_empty()


## Notes in lane.fault when the prop has gone down through a floor on its way to at.
func _watch_floor(lane: Dictionary, at: Vector3, core: Shape3D) -> void:
	var last: Vector3 = lane.last
	# A prop thrown up at a one-way deck may poke through and drop back. It is on the
	# deck once it has lain there, or once its centre has cleared the top by about the
	# height it rests at. A sail that catches it there may press it through.
	if last != at and at.y > last.y and not _cast(at, last, 2).is_empty():
		lane.crest = -INF
		lane.rested = null
	lane.crest = maxf(lane.crest, at.y)
	lane.still = lane.still + 1 if at.distance_to(last) * hz < .3 else 0
	if lane.still >= hz / 15:
		var under := _cast(at, at + Vector3.DOWN * .4, 2)
		if not under.is_empty():
			lane.rested = under.collider
	var crossed := _cast(last, at, 3) if last != at else {}
	if not crossed.is_empty() and crossed.normal.y > .5 and at.y < last.y and lane.crossing.is_empty() \
			and not _cast(Vector3(at.x, last.y, 0), at, 3).is_empty():
		var one_way: bool = crossed.collider.is_in_group(&"one_way_platform")
		var on_it: bool = lane.rested == crossed.collider or lane.crest - crossed.position.y >= CLEARED[lane.kind]
		if not one_way or on_it:
			if one_way and _pressed(lane.mode.prop, core):
				pressed_through += 1
				print("[SOAK_OBJ] %s: %s pressed through %s at %s by a moving hazard" % [
						label, NAMES[lane.kind], crossed.collider.name, crossed.position])
			else:
				lane.crossing = {y = crossed.position.y, age = lane.age,
						text = "passed down through floor %s at %s" % [crossed.collider.name, crossed.position]}
	if not lane.crossing.is_empty():
		if at.y > lane.crossing.y:
			lane.crossing = {}
		elif lane.fault == "" and (lane.crossing.y - at.y > PINCH or lane.age - lane.crossing.age >= hz / 6):
			lane.fault = lane.crossing.text


## Every live hazard, deck and wall of the stage with many loose props at once.
func _soak(index: int, stage: String) -> void:
	var arena := _arena("Capture the Fish", stage)
	arena.set_physics_process(false)
	await _wait(.5)
	space = arena.get_world_3d().direct_space_state
	var columns := _surfaces(arena)
	var reach := _reachable(arena, columns)
	# Nobody can let go of a prop where nobody can stand.
	columns = {}
	for point in reach:
		columns.get_or_add(roundi(point.x / COLUMN), []).append(point.y)
	for fighter in arena.fighters:
		# Out of the physics space: a standing dummy must not catch or block.
		fighter.spawn_shield = 1e9
		fighter.process_mode = Node.PROCESS_MODE_DISABLED
	var lanes: Array = []
	var queues: Array = [_jobs(arena, columns, 0, index), _jobs(arena, columns, 1, index)]
	var next := [0, 0]
	var done := [0, 0]
	var resets := [0, 0]
	var slowest := [0.0, 0.0]
	for kind in 2:
		for n in LANES:
			var mode: Node = arena.mode
			if kind != 0 or n != 0:
				mode = (CTF if kind == 0 else DODGE).new()
				arena.add_child(mode)
				mode.setup(arena.stage, arena.fighters, 3000, 0)
			lanes.append({mode = mode, kind = kind, job = {}, age = 0})
	var shape := PhysicsShapeQueryParameters3D.new()
	var cores: Array[Shape3D] = []
	var small_ball := SphereShape3D.new()
	small_ball.radius = .105
	var small_fish := CapsuleShape3D.new()
	small_fish.radius = .07
	small_fish.height = .72
	cores.assign([small_fish, small_ball])
	await physics_frame
	var dt := 1.0 / hz
	var busy := true
	while busy:
		busy = false
		for lane: Dictionary in lanes:
			var mode: Node = lane.mode
			var prop: RigidBody3D = mode.prop
			var kind: int = lane.kind
			var job: Dictionary = lane.job
			if job.is_empty():
				if next[kind] >= queues[kind].size():
					continue
				# Hand it to seat 0 for one tick, as a real carry does.
				lane.job = queues[kind][next[kind]]
				next[kind] += 1
				lane.age = -1
				mode.reset_prop()
				mode.carrier = 0
				prop.freeze = true
				prop.global_position = lane.job.at
				busy = true
				continue
			busy = true
			if lane.age < 0:
				# A throw carries its owner (goals and hits are live), a drop does not.
				mode._release(job.velocity, 0 if job.mode > 0 else -1)
				lane.merge({age = 0, last = job.at, anchor = job.at, quiet = 0, buried = 0, fault = "", crest = INF, crossing = {}, still = 0, rested = null, struck = 0, speed = job.velocity}, true)
				continue
			lane.age += 1
			if (prop.linear_velocity - lane.speed).length() > BLOW and _pressed(prop, _shape(prop).shape):
				lane.struck = lane.age
			lane.speed = prop.linear_velocity
			var before := prop.global_position
			mode.play(dt)
			var at := prop.global_position
			var verdict := ""
			var is_reset: bool = mode.carrier < 0 and at != before
			if is_reset:
				resets[kind] += 1
				# The reset must not hide a fall through the floor that led to it.
				_watch_floor(lane, before, cores[kind])
				if lane.fault == "" and not lane.crossing.is_empty():
					lane.fault = lane.crossing.text
				if kind == 0 and mode.fish_away():
					# A goal takes the fish out of play (f7fM3VLyGVg 78-83 s).
					if mode.thrower != -1 or not prop.freeze or prop.visible:
						verdict = "fish in play after a goal"
				elif mode.thrower != -1 or prop.freeze or (kind == 1 and (prop.armed and mode.is_armed())):
					verdict = "dirty state after reset"
			elif not at.is_finite() or not prop.linear_velocity.is_finite():
				verdict = "non-finite"
			else:
				if absf(at.z) > .05 and lane.fault == "":
					lane.fault = "left z=0 (%.2f)" % at.z
				_watch_floor(lane, at, cores[kind])
				lane.buried = lane.buried + 1 if _inside(at, 1) else 0
				if lane.buried == hz / 6 and lane.fault == "":
					lane.fault = "centre inside solid at %s" % at
				if at.distance_to(lane.anchor) > DRIFT:
					lane.anchor = at
					lane.quiet = 0
				else:
					lane.quiet += 1
				lane.last = at
				if lane.quiet >= QUIET * hz:
					var gap := _nearest(reach, at)
					if gap > GRAB:
						verdict = "rests out of reach"
						job.gap = gap
					else:
						shape.shape = cores[kind]
						shape.transform = prop.global_transform * (prop.get_node("Collision") if kind == 0 \
								else prop.get_node("CollisionShape3D")).transform
						shape.collision_mask = prop.collision_mask & (1 | Fighter.MOVING)
						if not space.intersect_shape(shape, 1).is_empty():
							verdict = "rests embedded"
					if verdict == "":
						verdict = "ok"
				elif lane.age - lane.struck >= SETTLE * hz or lane.age >= LONGEST * hz:
					verdict = "never settles"
					job.gap = _nearest(reach, at)
			if verdict == "" and not is_reset:
				continue
			if verdict == "":
				verdict = "ok"
			if not is_reset and lane.fault == "" and not lane.crossing.is_empty():
				lane.fault = lane.crossing.text
			if verdict == "ok" and lane.fault != "":
				verdict = lane.fault
			done[kind] += 1
			var took := float(lane.age) / hz
			slowest[kind] = maxf(slowest[kind], took)
			if took > SETTLE:
				print("[SOAK_OBJ] %s: %s seed=%d took %.1f s, last struck by a moving hazard at %.1f s" % [
						label, NAMES[kind], job.seed, took, float(lane.struck) / hz])
			var text := "%s seed=%d %s from (%.2f, %.2f) v=(%.2f, %.2f) end=(%.2f, %.2f) end_v=(%.2f, %.2f) after %.2f s%s" % [
					NAMES[kind], job.seed, job.source, job.at.x, job.at.y, job.velocity.x, job.velocity.y,
					at.x, at.y, prop.linear_velocity.x, prop.linear_velocity.y, took,
					" reach_gap=%.2f" % job.gap if job.has("gap") else ""]
			if verdict != "ok":
				var reason := verdict.get_slice(" at ", 0).get_slice(" (", 0)
				var key := "%s|%s|%s|%d|%d" % [label, NAMES[kind], reason, roundi(at.x / 2), roundi(at.y / 2)]
				if not traps.has(key):
					traps[key] = [0, at, text]
					_check(false, verdict + ": " + text)
				else:
					cases += 1
					failures += 1
				traps[key][0] += 1
			else:
				cases += 1
			lane.job = {}
		if busy:
			await physics_frame
	print("[SOAK_OBJ] %s launches fish=%d ball=%d, resets fish=%d ball=%d, slowest fish=%.1f ball=%.1f s, reachable points=%d" % [
			label, done[0], done[1], resets[0], resets[1], slowest[0], slowest[1], reach.size()])
	_check(done[0] == queues[0].size() and done[1] == queues[1].size() and done[0] > 60 and done[1] > 60,
			"launch count %s" % [done])
	await _close(arena)


# --- goal, reset and KO respawn through the real match controller ----------

func _rest(prop: RigidBody3D) -> bool:
	var anchor := prop.global_position
	var quiet := 0
	for i in roundi(SETTLE * hz):
		await physics_frame
		if prop.global_position.distance_to(anchor) > DRIFT:
			anchor = prop.global_position
			quiet = 0
		else:
			quiet += 1
		if quiet >= QUIET * hz:
			return true
	return false


## A mill sail may have floored him while the prop came to rest, and a downed
## fighter cannot pick anything up. Getting up has to work within the time limit.
func _on_his_feet(arena: Node) -> Node:
	for i in roundi(SETTLE * hz):
		var fighter: Node = arena.fighters[0]
		if fighter.health > 0 and not fighter.knocked_down and not fighter.in_hitstun() \
				and fighter.grounded and fighter.action == &"":
			return fighter
		await physics_frame
	_check(false, "seat 1 never got back on his feet")
	return arena.fighters[0]


## Flags, rest, reach, then a real grab by a fighter put on that spot. A prop that seat 1
## threw, or a fish that he let go of, is still his, but nothing may be armed at rest.
func _takeable(arena: Node, reach: Array[Vector2], after: String, his := false) -> void:
	var mode: Node = arena.mode
	var prop: RigidBody3D = mode.prop
	_check(mode.carrier == -1 and not prop.freeze and (his and mode.thrower == 0
			or mode.thrower == -1 and not mode.is_armed() and (not "armed" in prop or not prop.armed)),
			"%s: carrier=%d thrower=%d frozen=%s" % [after, mode.carrier, mode.thrower, prop.freeze])
	var still := await _rest(prop)
	_check(not mode.is_armed() and (not "armed" in prop or not prop.armed), after + ": armed at rest")
	var at := prop.global_position
	var gap := _nearest(reach, at)
	_check(still and gap <= GRAB, "%s: prop at (%.2f, %.2f) rest=%s reach_gap=%.2f origin=(%.2f, %.2f)" % [
			after, at.x, at.y, still, gap, mode.origin.x, mode.origin.y])
	if not still or gap > GRAB:
		return
	# A sail can sweep the very spot. Being floored by it is no failed pick-up: get up and
	# try again. Any other refusal is.
	var fighter: Node
	var got := false
	var spot := Vector2.ZERO
	var tries := 0
	while true:
		tries += 1
		fighter = await _on_his_feet(arena)
		at = prop.global_position
		var best := INF
		for p in reach:
			var d := Vector2(at.x - p.x, at.y - p.y - stand).length()
			if d < best:
				best = d
				spot = p
		var shift: Vector3 = Vector3(spot.x, spot.y + stand, 0) - fighter.pelvis.global_position
		for part: RigidBody3D in fighter.bodies.values():
			part.global_position += shift
			part.linear_velocity = Vector3.ZERO
			part.reset_physics_interpolation()
		fighter._prev_pelvis_y = INF
		await physics_frame
		got = mode.handle_input(0, &"grab", Vector2.ZERO)
		if got or tries == 5 or not (fighter.knocked_down or fighter.health <= 0):
			break
	_check(got and mode.carrier == 0, "%s: real grab from (%.2f, %.2f) failed, prop (%.2f, %.2f) pelvis %s action=%s down=%s stun=%s hp=%d carrier=%d tries=%d" % [
			after, spot.x, spot.y, prop.global_position.x, prop.global_position.y, fighter.pelvis.global_position,
			fighter.action, fighter.knocked_down, fighter.in_hitstun(), fighter.health, mode.carrier, tries])
	if tries > 1:
		print("[SOAK_OBJ] %s: %s took %d tries, floored by a hazard" % [label, after, tries])
	mode.reset_prop()
	await physics_frame


## A knockout returns only the fighter who lost. The other one keeps what he carries,
## unless a sail or another hazard knocks it out of his hands meanwhile.
func _respawn(arena: Node, what: String, carried: bool) -> void:
	var holder: Node = arena.fighters[0]
	var old: Node = arena.fighters[1]
	old.health = 0
	for i in 8 * hz:
		await physics_frame
		if carried and (arena.mode.carrier != 0 or not arena.mode.prop.freeze or not holder.holding_prop):
			carried = false
			_check(holder.in_hitstun() or holder.knocked_down or holder.health <= 0, what + ": the carrier lost it unhurt")
			print("[SOAK_OBJ] %s: %s: knocked out of the carrier's hands" % [label, what])
		if arena.fighters[1] != old:
			_check(arena.fighters[0] == holder, what + ": the other fighter was replaced as well")
			return
	_check(false, what + ": no respawn")


func _recoveries(stage: String) -> void:
	for game: String in ["Capture the Fish", "Dodgeball"]:
		var arena := _arena(game, stage)
		await _wait(.5)
		space = arena.get_world_3d().direct_space_state
		var reach := _reachable(arena, _surfaces(arena))
		var mode: Node = arena.mode
		var prop: RigidBody3D = mode.prop
		var what := game + " opening"
		await _takeable(arena, reach, what)
		if game == "Capture the Fish":
			var up: Vector3 = mode.basket.global_basis.y.normalized()
			mode.reset_prop()
			mode.carrier = 0
			prop.freeze = true
			# Released the same tick: a held fish follows the carrier's hand.
			prop.global_position = mode.basket.global_position + up * .5
			var score: int = mode.scores[0]
			mode._release(-up * 5.0, 0)
			for i in 2 * hz:
				await physics_frame
				if mode.scores[0] > score:
					break
			_check(mode.scores[0] == score + mode.goal_points, "goal not scored at %s" % mode.basket.global_position)
			_check(mode.fish_away() and prop.freeze and not prop.visible, "the goal takes the fish out of play")
			_check(not mode.handle_input(0, &"grab", Vector2.ZERO), "nobody can take it while it is away")
			for i in roundi((mode.RETURN_LANDING + .5) * hz):
				if not mode.fish_away():
					break
				await physics_frame
			_check(not mode.fish_away() and prop.visible, "the fish comes back")
			await _takeable(arena, reach, "after goal")
		# Out of bounds reset.
		prop.global_position = Vector3(0, -2 * H - 1, 0)
		await physics_frame
		await physics_frame
		_check(prop.global_position.y > -2 * H, "no reset from below the stage")
		await _takeable(arena, reach, game + " after ring-out reset")
		# KO respawn while the other fighter carries, then while it flies.
		for flying: bool in [false, true]:
			what = "%s respawn with prop %s" % [game, "thrown" if flying else "carried"]
			var taker := await _on_his_feet(arena)
			prop.global_position = taker.pelvis.global_position + Vector3.UP * .4
			await physics_frame
			var got: bool = mode.handle_input(0, &"grab", Vector2.ZERO)
			_check(got, what + ": setup grab")
			if flying and got:
				mode._release(Vector3(-4, 9, 0), 0)
				await physics_frame
			await _respawn(arena, what, got and not flying)
			if mode.carrier == 0:
				mode.drop(0)
			await _takeable(arena, reach, what, true)
		await _close(arena)


func _print_traps() -> void:
	var keys := traps.keys()
	keys.sort()
	print("[SOAK_OBJ] %d distinct trap cells (2 m), %d Hz" % [keys.size(), hz])
	for key: String in keys:
		var t: Array = traps[key]
		var parts := key.split("|")
		print("[SOAK_OBJ] TRAP %s | %s | %s | x%d | end=(%.2f, %.2f) | %s" % [
				parts[0], parts[1], parts[2], t[0], t[1].x, t[1].y, t[2]])
