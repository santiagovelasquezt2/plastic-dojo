extends SceneTree
## Edge-case matrix for the fighter ragdoll: fast impacts, corners, ledges,
## slides, squeezes and pile-ups on plain boxes, at 60 and 120 physics ticks.
## Prints measurements only. It has no pass limits.
##   ./play.sh --headless --fixed-fps 120 --script res://tools/physics_edge_probe.gd
## After "--": --shard=0/3 runs every third case from case 0, --only=wall runs
## the cases whose name contains "wall", --trace prints each tick with a gap.
## Output: EDGE|hz|case|key=value ...

const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const H := 1.70

var hz := 60
var arena: Node3D
var boxes: Array[AABB] = []
var shard := 0
var shards := 1
var case_index := -1
var only := ""
var trace := false
var attacker: ActiveRagdollFighter


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	for option in OS.get_cmdline_user_args():
		trace = trace or option == "--trace"
		if option.begins_with("--only="):
			only = option.trim_prefix("--only=")
		if option.begins_with("--shard="):
			var pair := option.trim_prefix("--shard=").split("/")
			shard = int(pair[0])
			shards = int(pair[1])
	for rate: int in [60, 120]:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await physics_frame
		for v: float in [10.0, 20.0, 40.0, 60.0]:
			await _case("floor_drop_%d" % v, [], Vector3(0, 4, 0), Vector3(0, -v, 0))
		for v: float in [10.0, 20.0, 40.0]:
			await _case("wall_%d" % v, [_box(3, 0, 1, 12)], Vector3(0, 1.5, 0), Vector3(v, 2, 0))
		await _case("corner_inside", [_box(3, 0, 1, 12)], Vector3(1, 3, 0), Vector3(14, -14, 0))
		await _case("corner_outside", [_box(2, 0, 6, 2)], Vector3(0, 1.0, 0), Vector3(12, 0, 0))
		await _case("ceiling_20", [_box(-6, 5, 12, 1)], Vector3(0, .5, 0), Vector3(0, 20, 0))
		for v: float in [3.0, 6.0, 10.0]:
			await _case("slide_%d" % v, [], Vector3.ZERO, Vector3(v, 1.0, 0))
		# A 4 m block whose right end is x = 0. The offset is the start pelvis x.
		for x: float in [-.35, -.15, 0.0, .15]:
			await _case("ledge_lying_%.2f" % x, [_box(-4, 0, 4, 3)], Vector3(x, 3.6, 0), Vector3(0, -1, 0))
			await _case("ledge_standing_%.2f" % x, [_box(-4, 0, 4, 3)], Vector3(x, 3.0, 0), Vector3.ZERO, false)
		# Slots narrower than a lying body.
		await _case("slot_0.6", [_box(-4, 0, 3.7, 3), _box(.3, 0, 4, 3)], Vector3(0, 4.5, 0), Vector3(0, -8, 0))
		await _case("slot_1.0", [_box(-4, 0, 3.5, 3), _box(.5, 0, 4, 3)], Vector3(0, 4.5, 0), Vector3(0, -8, 0))
		await _pile()
	if is_instance_valid(arena):
		arena.free()
	print("[EDGE] COMPLETE shard %d/%d" % [shard, shards])
	quit(0)


## Whether this process owns the next case.
func _mine(label: String) -> bool:
	if only and not label.contains(only):
		return false
	case_index += 1
	return case_index % shards == shard


func _box(x: float, y: float, w: float, h: float) -> AABB:
	return AABB(Vector3(x, y, -3), Vector3(w, h, 6))


func _setup(extra: Array) -> void:
	if is_instance_valid(arena):
		arena.free()
	seed(42)
	Motion.directed_take = &""
	arena = Node3D.new()
	root.add_child(arena)
	boxes.assign([_box(-200, -1, 400, 1)])
	boxes.append_array(extra)
	for box in boxes:
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		collider.shape = shape
		body.add_child(collider)
		body.position = box.get_center()
		arena.add_child(body)
	# Hits need a source. It stands far outside every case.
	attacker = _fighter(Vector3(150, 0, 0))


func _fighter(at: Vector3) -> ActiveRagdollFighter:
	var f: ActiveRagdollFighter = FighterScene.instantiate()
	f.position = at
	f.facing = 1
	arena.add_child(f)
	return f


## Deepest overlap of any limb's spine line with any box, plus its radius.
## Uses sampled points on the capsule axis, so it is a lower bound.
func _depth(f: ActiveRagdollFighter) -> Array:
	var worst := 0.0
	var who := &""
	for part: RigidBody3D in f._parts:
		var cap := (part.get_child(0) as CollisionShape3D).shape as CapsuleShape3D
		var half := cap.height * .5 - cap.radius
		for i in 9:
			var p := part.global_transform * Vector3(0, lerpf(-half, half, i / 8.0), 0)
			for box in boxes:
				var c := box.get_center()
				var e := box.size * .5
				var q := Vector2(absf(p.x - c.x) - e.x, absf(p.y - c.y) - e.y)
				var out := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0)
				if cap.radius - out > worst:
					worst = cap.radius - out
					who = part.name
	return [worst, who]


## Widest joint gap in metres and worst angle past a stop in degrees.
func _joints(f: ActiveRagdollFighter) -> Array:
	var gap := 0.0
	var over := 0.0
	var who := &""
	var bent := ""
	for i in f._parts.size():
		var p: int = f._parents[i]
		if p < 0:
			continue
		var child: RigidBody3D = f._parts[i]
		var parent: RigidBody3D = f._parts[p]
		var anchor: Vector3 = f._anchors[i]
		var open := (child.global_transform * (anchor - f._rest[i])).distance_to(
				parent.global_transform * (anchor - f._rest[p]))
		if open > gap:
			gap = open
			who = child.name
		var angle := parent.global_basis.x.signed_angle_to(child.global_basis.x, Vector3.BACK)
		if child.knee:
			angle *= f.facing
			if rad_to_deg(angle) - 8.0 > over:
				over = rad_to_deg(angle) - 8.0
				bent = "%s forward facing %d" % [child.name, f.facing]
		if rad_to_deg(absf(angle) - child.limit) > over:
			over = rad_to_deg(absf(angle) - child.limit)
			bent = child.name
	return [gap, over, who, bent]


func _com(f: ActiveRagdollFighter) -> Vector3:
	var total := Vector3.ZERO
	for part: RigidBody3D in f._parts:
		total += part.global_position * part.mass
	return total / f._mass


func _speed(f: ActiveRagdollFighter) -> Vector3:
	var total := Vector3.ZERO
	for part: RigidBody3D in f._parts:
		total += part.linear_velocity * part.mass
	return total / f._mass


func _case(label: String, extra: Array, at: Vector3, velocity: Vector3, knock := true) -> void:
	if not _mine(label):
		return
	_setup(extra)
	var f := _fighter(at)
	if at.y <= 0:
		for i in hz:
			await physics_frame
	else:
		await physics_frame
	if knock:
		f.receive_hit(attacker, 1, velocity, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
		# receive_hit clamps some launches. The case asks for an exact speed.
		var add := velocity - _speed(f)
		for part: RigidBody3D in f._parts:
			part.linear_velocity += add
	await _watch(label, [f])


func _pile() -> void:
	if not _mine("pile_4"):
		return
	_setup([])
	var all: Array = []
	for i in 4:
		all.append(_fighter(Vector3(i * .1, i * 2.2, 0)))
	await physics_frame
	for f: ActiveRagdollFighter in all:
		f.receive_hit(attacker, 1, Vector3(0, -3, 0), false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
	await _watch("pile_4", all)


func _watch(label: String, all: Array) -> void:
	var start := _com(all[0])
	var deep := 0.0
	var part := &""
	var deep_ticks := 0
	var gap := 0.0
	var over := 0.0
	var over_note := ""
	var gap_part := &""
	var gap_at := 0
	var gap_ticks := 0
	var fast := 0.0
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	var up := false
	var finite := true
	var up_at := -1
	var still_at := -1
	var tail := 0.0
	for tick in 5 * hz:
		await physics_frame
		for f: ActiveRagdollFighter in all:
			var d := _depth(f)
			if d[0] > deep:
				deep = d[0]
				part = d[1]
			deep_ticks += int(d[0] > .05)
			var j := _joints(f)
			if j[0] > gap:
				gap = j[0]
				gap_part = j[2]
				gap_at = tick
			gap_ticks += int(j[0] > .05)
			if trace and j[0] > .03:
				var child: RigidBody3D = f.bodies[j[2]]
				var bend := rad_to_deg(child.proximal.global_basis.x.signed_angle_to(child.global_basis.x, Vector3.BACK))
				print("TRACE|%d|%s|%d|%s gap=%.3f bend=%.1f spin=%.1f/%.1f grounded=%s clip=%s" % [hz, label, tick, j[2], j[0],
						bend, child.angular_velocity.z, child.proximal.angular_velocity.z, f.grounded, f._motion.clip if f._motion else &""])
			if j[1] > over:
				over = j[1]
				over_note = "%s@%.0f" % [j[3], tick * 60.0 / hz]
			for body: RigidBody3D in f._parts:
				finite = finite and body.global_position.is_finite()
				fast = maxf(fast, body.linear_velocity.length())
		var f: ActiveRagdollFighter = all[0]
		var v := _speed(f)
		low = low.min(v)
		high = high.max(v)
		var standing := f.grounded and not f.knocked_down and not f.in_hitstun()
		if standing and not up:
			up_at = tick
		up = standing
		if v.length() > .15:
			still_at = tick
		if tick >= 4 * hz:
			tail = maxf(tail, v.length())
	var f: ActiveRagdollFighter = all[0]
	print("EDGE|%d|%s|deep=%.3f %s ticks=%.1f gap=%.3f %s at=%.0f open_f60=%.0f over=%.1f %s fastest=%.1f vx=%.2f..%.2f vy=%.2f..%.2f travel=%.2f end=(%.2f,%.2f) up=%s up_f60=%.0f still_f60=%.0f tail=%.2f finite=%s" % [
			hz, label, deep, part, deep_ticks * 60.0 / hz, gap, gap_part, gap_at * 60.0 / hz, gap_ticks * 60.0 / hz, over, over_note, fast, low.x, high.x, low.y, high.y,
			_com(f).x - start.x, f.pelvis.global_position.x, f.pelvis.global_position.y, up,
			up_at * 60.0 / hz, still_at * 60.0 / hz, tail, finite])
