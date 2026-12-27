extends SceneTree
## Adversarial floor fall-through audit: all eight stages and the solo challenges.
## - static: finite transforms, upward deck faces, a floor under each spawn,
##   no holes in the floor
## - bare Jolt probes (no rescue code) slammed at -18 m/s into every seam,
##   edge and platform
## - real fighters slammed the same way, sampled each tick, so that a tunnel
##   which the floor rescue repairs afterwards still counts as a failure
## - negative controls prove that the detectors can fail
## Stage hazards (sails, pendulum) are parked. They are not floor geometry.
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const CHALLENGES := preload("res://scenes/challenges/solo_challenges.tscn")
const STAGES := ["glade", "lion_temple", "ninja_hideout", "whale_restaurant",
	"windmill", "village", "city_park", "staring_forest"]
# Stages with a floor that ends over water or a drop. All others are wall to wall.
const OPEN := ["ninja_hideout", "whale_restaurant"]
# The pit under the Ninja Hideout bridge, in world metres. Its boards are a
# one-way deck ("Bridge"), and each landing is a solid Floor span of its own.
const PITS := {"ninja_hideout": [Vector2(-1.90, 1.95), "Bridge"]}
const SLAM := 18.0
const SOLID := ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM
const PROBE_RADII := [0.05, 0.2]
# Metres below the top face. A probe centre this deep is through the face.
const PROBE_DEPTH := 0.1
const PELVIS_DEPTH := 0.1
const LIMB_DEPTH := 0.3
# Narrower platforms are grip bars. A whole fighter cannot stand on them.
const FIGHTER_MIN_WIDTH := 1.2

var hz := 60
var pit := Vector2.ZERO # x from, x to. Equal: the floor has no gap.
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> bool:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[QA_BOUNDS] FAIL %d Hz %s" % [hz, msg])
	return ok


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	_check(hz in [60, 120], "run with --fixed-fps 60 or 120")
	Engine.physics_ticks_per_second = hz
	await _controls()
	for label: String in STAGES:
		await _audit(label, label)
	await _audit("city_park", "city_park_hill", {hill_rise = 0.4})
	await _challenges()
	for _i in 3:
		await process_frame
	_check(get_node_count_in_group(ActiveRagdollFighter.GROUP) == 0, "no fighter is left")
	print("[QA_BOUNDS] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(1 if failures else 0)


# --- stage setup -------------------------------------------------------------

func _load_stage(label: String, props := {}) -> Node3D:
	var stage: Node3D = load("res://scenes/stages/%s.tscn" % label).instantiate()
	# The match applies this scale. Staring Forest resets it itself.
	stage.scale = Vector3.ONE * ActiveRagdollFighter.H
	for key: String in props:
		stage.set(key, props[key])
	root.add_child(stage)
	await _ticks(3)
	if label == "lion_temple":
		stage.swing_enabled = false
		stage.get_node("Bob").collision_layer = 0
		stage.get_node("Pendulum").monitoring = false
	elif label == "windmill":
		for sail: Node in stage.find_children("Sail?", "AnimatableBody3D", false, false):
			sail.collision_layer = 0
			for sensor: Area3D in sail.find_children("*", "Area3D", false, false):
				sensor.monitoring = false
	await _ticks(2)
	return stage


func _bodies(stage: Node3D) -> Array:
	return stage.find_children("*", "StaticBody3D", true, false)


func _shapes(body: Node) -> Array:
	return body.find_children("*", "CollisionShape3D", false, false).filter(
		func(s: CollisionShape3D) -> bool: return not s.disabled and s.shape != null)


func _points(shape: CollisionShape3D) -> PackedVector3Array:
	var local := PackedVector3Array()
	if shape.shape is ConvexPolygonShape3D:
		local = shape.shape.points
	elif shape.shape is ConcavePolygonShape3D:
		local = shape.shape.get_faces()
	else:
		var box: AABB = shape.shape.get_debug_mesh().get_aabb()
		for i in 8:
			local.append(box.get_endpoint(i))
	var world := PackedVector3Array()
	for point in local:
		world.append(shape.global_transform * point)
	return world


func _span(body: Node) -> Vector2:
	var span := Vector2(INF, -INF)
	for shape: CollisionShape3D in _shapes(body):
		for point in _points(shape):
			span = Vector2(minf(span.x, point.x), maxf(span.y, point.x))
	return span


# The floors of a body: one, or one on each side of the pit.
func _spans(body: Node) -> Array:
	var span := _span(body)
	if body.name == &"Floor" and pit.x < pit.y:
		return [Vector2(span.x, pit.x), Vector2(pit.y, span.y)]
	return [span]


# Vertex columns: the joints between slabs, where a seam miss would occur.
func _seams(body: Node, span: Vector2) -> Array:
	var seams := []
	for shape: CollisionShape3D in _shapes(body):
		for point in _points(shape):
			var x := point.x
			if x > span.x + 0.06 and x < span.y - 0.06 \
					and seams.all(func(o: float) -> bool: return absf(o - x) > 0.05):
				seams.append(x)
	return seams


func _ray(from: Vector3, to: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.hit_back_faces = false
	return root.world_3d.direct_space_state.intersect_ray(query)


# Top face of one body at x. Other bodies above or below are skipped.
func _top(body: CollisionObject3D, x: float, z := 0.0) -> float:
	var exclude: Array[RID] = []
	for _i in 24:
		var hit := _ray(Vector3(x, 40, z), Vector3(x, -15, z), body.collision_layer, exclude)
		if hit.is_empty():
			break
		if hit.collider == body:
			return hit.position.y
		exclude.append(hit.rid)
	return NAN


func _surfaces(stage: Node3D) -> Array:
	var out := []
	for body: StaticBody3D in _bodies(stage):
		if body.name == &"Floor" or body.is_in_group(&"one_way_platform"):
			out.append(body)
	return out


# --- static audit ------------------------------------------------------------

func _static_audit(stage: Node3D, label: String, tag: String) -> void:
	var finite := true
	var shape_count := 0
	var mirrored := []
	for node: Node in [stage] + stage.find_children("*", "Node3D", true, false):
		var xf := (node as Node3D).global_transform
		finite = finite and xf.is_finite()
		if node is CollisionShape3D and (node as CollisionShape3D).shape:
			shape_count += 1
			if xf.basis.determinant() <= 0.0:
				mirrored.append(node.get_path())
	_check(finite, "%s has only finite transforms" % tag)
	_check(mirrored.is_empty(), "%s has no mirrored or flat collision shape %s" % [tag, mirrored])

	var faces := 0
	var inverted := 0
	for body: StaticBody3D in _surfaces(stage):
		for shape: CollisionShape3D in _shapes(body):
			if shape.shape is ConcavePolygonShape3D:
				var v := _points(shape)
				for i in range(0, v.size(), 3):
					faces += 1
					if not Plane(v[i], v[i + 1], v[i + 2]).normal.y > 0.5:
						inverted += 1
	_check(inverted == 0, "%s has %d deck faces that do not point up" % [tag, inverted])

	var spawns := []
	for i in 4:
		var mark := stage.get_node_or_null("SpawnP%d" % (i + 1)) as Node3D
		if not _check(mark != null and mark.global_position.is_finite(), "%s SpawnP%d exists" % [tag, i + 1]):
			continue
		var at := mark.global_position
		var hit := _ray(at + Vector3.UP * 0.2, at + Vector3.DOWN * 4.0, SOLID)
		if _check(not hit.is_empty() and hit.normal.y > 0.7, "%s SpawnP%d has a floor below, at=%s" % [tag, i + 1, at]):
			var drop: float = at.y - hit.position.y
			# Feet must start on the surface, not high above it or inside it.
			_check(drop > -0.2 and drop < 0.5, "%s SpawnP%d starts on %s (height %.2f)" % [
				tag, i + 1, hit.collider.name, drop])
			spawns.append("P%d=%s:%.2f" % [i + 1, hit.collider.name, drop])

	# Coverage: between the tall walls, or the floor's own ends on open stages.
	var span := _span(stage.get_node("Floor"))
	if label not in OPEN:
		var inner := Vector2(-INF, INF)
		for body: StaticBody3D in _bodies(stage):
			for shape: CollisionShape3D in _shapes(body):
				if shape.shape is BoxShape3D and shape.shape.size.y > 10:
					var x := _points(shape)
					var lo := INF
					var hi := -INF
					for point in x:
						lo = minf(lo, point.x)
						hi = maxf(hi, point.x)
					if (lo + hi) / 2 < stage.global_position.x:
						inner.x = maxf(inner.x, hi)
					else:
						inner.y = minf(inner.y, lo)
		if is_finite(inner.x) and is_finite(inner.y):
			span = inner
	var columns := 0
	var holes := []
	var x := span.x + 0.005
	while x < span.y - 0.004:
		for z in [-0.1, 0.0, 0.1]:
			columns += 1
			# A ray exactly on a slab joint can report the side normal. That
			# is not a hole if a ray 1 mm to the side finds an upward face.
			var floored := false
			for nudge in [0.0, -0.001, 0.001]:
				var hit := _ray(Vector3(x + nudge, 40, z), Vector3(x + nudge, -15, z),
					ActiveRagdollFighter.WORLD)
				if hit.is_empty():
					break
				floored = hit.normal.y > 0.5
				if floored:
					break
			if x > pit.x and x < pit.y: # no rock below, and whole boards above
				floored = not floored and not is_nan(_top(stage.get_node(PITS[label][1]), x, z))
			if not floored:
				holes.append(snappedf(x, 0.01))
		x += 0.02
	_check(holes.is_empty(), "%s floor has holes at x=%s" % [tag, holes.slice(0, 8)])
	print("[QA_BOUNDS] %s %d Hz shapes=%d deck_faces=%d floor_x=[%.2f, %.2f] columns=%d holes=%d spawns: %s" % [
		tag, hz, shape_count, faces, span.x, span.y, columns, holes.size(), " ".join(spawns)])


# --- slam harness ------------------------------------------------------------

func _probe(at: Vector3, radius: float, mask: int) -> RigidBody3D:
	var probe := RigidBody3D.new()
	probe.collision_layer = 0
	probe.collision_mask = mask
	probe.continuous_cd = true
	probe.can_sleep = false
	probe.axis_lock_linear_z = true
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = radius
	shape.shape = ball
	probe.add_child(shape)
	probe.position = at
	root.add_child(probe)
	probe.linear_velocity = Vector3.DOWN * SLAM
	return probe


# A subject stops being judged when it slides past the end of its surface.
func _subject(parts: Array, surface: StaticBody3D, label: String, x := 0.0) -> Dictionary:
	var spans := _spans(surface)
	return {parts = parts, surface = surface, span = spans[-1] if x > spans[0].y else spans[0], label = label,
		left = false, reached = false, deepest = -INF, bad = ""}


func _sample(subject: Dictionary, lead: RigidBody3D, lead_depth: float, other_depth: float) -> void:
	var span: Vector2 = subject.span
	var head := lead.global_position
	if not head.is_finite():
		subject.bad = "non-finite position"
		return
	if head.x <= span.x + 0.02 or head.x >= span.y - 0.02:
		subject.left = true
	if subject.left:
		return
	for part: RigidBody3D in subject.parts:
		var p := part.global_position
		if not p.is_finite():
			subject.bad = "non-finite position of %s" % part.name
			return
		if p.x <= span.x + 0.02 or p.x >= span.y - 0.02:
			continue
		var top := _top(subject.surface, p.x)
		if is_nan(top):
			continue
		var depth := top - p.y
		if part == lead:
			subject.reached = subject.reached or p.y - top < 1.0
		subject.deepest = maxf(subject.deepest, depth)
		if depth > (lead_depth if part == lead else other_depth) and subject.bad == "":
			subject.bad = "%s is %.2f m below the top face at %s" % [part.name, depth, p]


func _slam_probes(stage: Node3D, tag: String) -> void:
	var subjects := []
	for surface: StaticBody3D in _surfaces(stage):
		var columns := []
		for span: Vector2 in _spans(surface):
			columns.append_array([span.x + 0.06, lerpf(span.x, span.y, 0.25), lerpf(span.x, span.y, 0.5),
				lerpf(span.x, span.y, 0.75), span.y - 0.06])
			columns.append_array(_seams(surface, span))
		for x: float in columns:
			var top := _top(surface, x)
			if not _check(not is_nan(top), "%s %s has a top face at x=%.2f" % [tag, surface.name, x]):
				continue
			for radius: float in PROBE_RADII:
				var mask := ActiveRagdollFighter.WORLD
				if surface.is_in_group(&"one_way_platform"):
					mask = ActiveRagdollFighter.PLATFORM | ActiveRagdollFighter.ONE_WAY_SOLID
				# Drop from just above, so no other platform is in the path.
				var probe := _probe(Vector3(x, top + radius + 0.55, 0), radius, mask)
				subjects.append(_subject([probe], surface,
					"%s %s r=%.2f x=%.2f" % [tag, surface.name, radius, x], x))
	for _i in roundi(0.8 * hz):
		await physics_frame
		for s: Dictionary in subjects:
			_sample(s, s.parts[0], PROBE_DEPTH, PROBE_DEPTH)
	_report(subjects, tag, "probe")
	for s: Dictionary in subjects:
		s.parts[0].free()


func _report(subjects: Array, tag: String, kind: String) -> void:
	var worst := {}
	var counts := {}
	for s: Dictionary in subjects:
		var key := String(s.surface.name)
		counts[key] = counts.get(key, 0) + 1
		worst[key] = maxf(worst.get(key, -INF), s.deepest)
		_check(s.bad == "", "%s %s tunnelled: %s" % [s.label, kind, s.bad])
		_check(s.reached or s.left, "%s %s never reached its surface, stopped at %s" % [
			s.label, kind, s.parts[0].global_position if kind == "probe" else s.fighter.pelvis.global_position])
	var line := []
	for key: String in counts:
		line.append("%s x%d deepest=%.2f" % [key, counts[key], worst[key]])
	print("[QA_BOUNDS] %s %d Hz %s slams: %s" % [tag, hz, kind, "; ".join(line)])


func _launch(fighter: ActiveRagdollFighter, to: Vector3) -> void:
	var shift := to - fighter.global_position
	fighter.global_position = to
	for part: RigidBody3D in fighter.bodies.values():
		# Children of the fighter moved with it. Move independent parts only.
		if part.top_level:
			part.global_position += shift
		part.linear_velocity = Vector3.DOWN * SLAM
		part.reset_physics_interpolation()


# True if no wall or riser is inside the width of a fighter at x. A fighter
# spawned overlapping solid geometry tests the spawn overlap, not the floor.
func _clear(x: float, top: float) -> bool:
	for i in range(-6, 7):
		var at := x + i * 0.1
		var hit := _ray(Vector3(at, 40, 0), Vector3(at, -15, 0), ActiveRagdollFighter.WORLD)
		if not hit.is_empty() and hit.position.y > top + 0.4:
			return false
	return true


# True if a higher platform would catch the fighter before it gets to x, top.
func _covered(surface: StaticBody3D, x: float, top: float) -> bool:
	return [-0.4, 0.0, 0.4].any(func(dx: float) -> bool:
		return not _ray(Vector3(x + dx, top + 2.6, 0), Vector3(x + dx, top + 0.05, 0),
			ActiveRagdollFighter.PLATFORM, [surface.get_rid()]).is_empty())


func _slam_fighters(stage: Node3D, tag: String) -> void:
	var targets := []
	for i in 4:
		var mark := stage.get_node("SpawnP%d" % (i + 1)) as Node3D
		var at := mark.global_position
		var hit := _ray(at + Vector3.UP * 0.2, at + Vector3.DOWN * 4.0, SOLID)
		if not hit.is_empty():
			targets.append([hit.collider, at.x, "SpawnP%d" % (i + 1)])
	var skipped := []
	for surface: StaticBody3D in _surfaces(stage):
		if _span(surface).y - _span(surface).x < FIGHTER_MIN_WIDTH:
			skipped.append(String(surface.name))
			continue
		for span: Vector2 in _spans(surface):
			var columns := [lerpf(span.x, span.y, 0.5), span.x + 0.5, span.y - 0.5]
			if surface.name == &"Floor":
				# Each joint, and both sides of it: this covers the riser edges.
				for seam: float in _seams(surface, span):
					columns.append_array([seam - 0.65, seam, seam + 0.65])
			for x: float in columns:
				if x < span.x + 0.5 - 0.001 or x > span.y - 0.5 + 0.001:
					continue
				var top := _top(surface, x)
				if _covered(surface, x, top) or (surface.name == &"Floor" and not _clear(x, top)):
					continue
				targets.append([surface, x, "x=%.2f" % x])
	var subjects := []
	var fighters := []
	for target: Array in targets:
		var surface: StaticBody3D = target[0]
		var top := _top(surface, target[1])
		if not _check(not is_nan(top), "%s %s top face at %s" % [tag, surface.name, target[2]]):
			continue
		var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
		fighter.position = Vector3(target[1], top + 1.0, 0)
		root.add_child(fighter)
		fighters.append(fighter)
		_launch(fighter, fighter.global_position)
		var s := _subject(fighter.bodies.values(), surface,
			"%s %s %s" % [tag, surface.name, target[2]], target[1])
		s.fighter = fighter
		subjects.append(s)
	for _i in roundi(1.0 * hz):
		await physics_frame
		for s: Dictionary in subjects:
			_sample(s, s.fighter.pelvis, PELVIS_DEPTH, LIMB_DEPTH)
	_report(subjects, tag, "fighter")
	for s: Dictionary in subjects:
		_check(s.fighter.health == 100, "%s fighter keeps full health (hp=%d at=%s)" % [
			s.label, s.fighter.health, s.fighter.pelvis.global_position])
	if not skipped.is_empty():
		print("[QA_BOUNDS] %s %d Hz grip bars, probes only: %s" % [tag, hz, ", ".join(skipped)])
	for fighter: Node in fighters:
		fighter.free()


func _audit(label: String, tag: String, props := {}) -> void:
	var stage := await _load_stage(label, props)
	pit = PITS[label][0] if label in PITS else Vector2.ZERO
	_static_audit(stage, label, tag)
	await _slam_probes(stage, tag)
	await _slam_fighters(stage, tag)
	stage.free()
	await physics_frame


# --- negative controls -------------------------------------------------------

# A detector that cannot fail proves nothing. Remove a floor, then confirm
# that the ray and the probe sampler both report it.
func _controls() -> void:
	var floor_body := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 0.4, 2)
	slab.shape = box
	slab.position.y = -0.2
	floor_body.add_child(slab)
	root.add_child(floor_body)
	await _ticks(2)
	_check(is_zero_approx(_top(floor_body, 0.0)), "control: the top face is found")
	var probe := _probe(Vector3(0, 0.6, 0), 0.05, ActiveRagdollFighter.WORLD)
	var subject := _subject([probe], floor_body, "control")
	# The probe ignores the floor, as if the floor had no collision.
	probe.collision_mask = 0
	for _i in roundi(0.3 * hz):
		await physics_frame
		_sample(subject, probe, PROBE_DEPTH, PROBE_DEPTH)
	_check(subject.bad != "", "control: the sampler detects a tunnelled probe")
	probe.free()
	slab.disabled = true
	await _ticks(2)
	_check(is_nan(_top(floor_body, 0.0)), "control: a missing floor is detected")
	floor_body.free()
	await physics_frame


# --- solo challenges ---------------------------------------------------------

func _challenges() -> void:
	var solo: Node3D = CHALLENGES.instantiate()
	root.add_child(solo)
	await _ticks(3)
	var modes := {tutorial = 0, survival = 1, sharpshooter = 2, acrobatics = 4}
	for tag: String in modes:
		await _challenge(solo, modes[tag], tag)
	solo.show_menu()
	await _ticks(2)
	solo.free()
	await physics_frame


func _challenge(solo: Node3D, row: int, tag: String) -> void:
	solo.start_challenge(row)
	await _ticks(roundi(0.5 * hz))
	var arena: Node = solo.tutorial.arena if row == 0 else solo.arena
	if row == 0:
		# The opening lesson card pauses physics. Close it.
		await _unfreeze(arena)
	var player: ActiveRagdollFighter = arena.player
	var stage: Node3D = arena.stage
	if row == 1:
		# Keep the opponent but stop its spawn loop from hitting the player.
		arena.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	var start := player.pelvis.global_position
	var floor_body: StaticBody3D = stage.get_node("Floor")
	var span := _span(floor_body)
	var spots := {spawn = Vector2(start.x, 0)}
	spots.left = Vector2(span.x + 0.6, 0)
	spots.right = Vector2(span.y - 0.6, 0)
	var results := []
	for spot: String in spots:
		await _unfreeze(arena)
		var x: float = spots[spot].x
		# The nearest surface under the spot, platform or floor.
		var from_y := start.y if spot == "spawn" else 40.0
		var hit := _ray(Vector3(x, from_y, 0), Vector3(x, -15, 0), SOLID)
		if not _check(not hit.is_empty() and hit.collider is StaticBody3D,
				"%s has a surface at %s x=%.2f, hit=%s" % [tag, spot, x, hit]):
			continue
		var surface: StaticBody3D = hit.collider
		# A spot under a wall top is not playable space.
		if surface.name == &"Walls":
			surface = floor_body
		var top := _top(surface, x)
		_move(player, Vector3(x, top + 1.9, 0))
		var s := _subject(player.bodies.values(), surface, "%s %s on %s" % [tag, spot, surface.name])
		for _i in roundi(0.8 * hz):
			await _unfreeze(arena)
			await physics_frame
			_sample(s, player.pelvis, PELVIS_DEPTH, LIMB_DEPTH)
		_check(s.bad == "", "%s tunnelled: %s" % [s.label, s.bad])
		_check(s.reached or s.left, "%s never reached its surface" % s.label)
		_check(player.health > 0, "%s player survives (hp=%d at=%s)" % [
			s.label, player.health, player.pelvis.global_position])
		results.append("%s=%s deepest=%.2f" % [spot, surface.name, s.deepest])
	if row != 0:
		_check(solo.active, "%s is still in play after the slams" % tag)
	print("[QA_BOUNDS] challenge %s %d Hz stage=%s %s" % [tag, hz, stage.name, "; ".join(results)])
	solo.show_menu()
	await _ticks(3)


# A tutorial lesson card pauses physics: at the start and after each lesson.
func _unfreeze(arena: Node) -> void:
	if arena.frozen:
		arena.set_frozen(false)
		await _ticks(3)


# Teleport the whole rig so that the pelvis is at `to`, then slam it.
func _move(fighter: ActiveRagdollFighter, to: Vector3) -> void:
	var shift := to - fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += shift
		part.linear_velocity = Vector3.DOWN * SLAM
		part.angular_velocity = Vector3.ZERO
		part.reset_physics_interpolation()
