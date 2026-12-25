extends SceneTree
## Return to play after a KO, against 15 returns in the reference capture
## 5bfIZyc1oE0 (docs/fp1224/cod27/08_respawn_invuln_timing.md): the wait, the
## return points on the real stages, the drop of a real fighter, the protection
## limits, the bubble, the marker limits, and no blink in a real match.
const Policy := preload("res://scripts/matches/respawn_policy.gd")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H

# For each return point, from the reference frames: the platform below the fighter,
# the height of the body above it in H, and the landing in frames after the refill.
# 0 is a landing that the capture does not show. An empty list is a stage with no
# measured return.
const REFERENCE := {
	"ninja_hideout": [["Floor", .83, 23], ["LowerRight", .91, 25], ["LeftCliff", .69, 23]],
	"whale_restaurant": [["Balcony", 1.18, 0], ["RightLower", .85, 24]],
	"windmill": [["Floor", .95, 27], ["MillDeck", 2.05, 40], ["Floor", 1.20, 29], ["RightDeck", 1.70, 35]],
	"glade": [["UpperDeck", 3.27, 48], ["Floor", 4.2, 53]],
	"lion_temple": [], "staring_forest": [], "village": [], "city_park": [],
}
# Mean of 9 reference falls in H/s2 (11.7 to 15.8). Ours is 11.8.
const REFERENCE_GRAVITY := 13.4

var hz := 60
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[RESPAWN_INVULN] FAIL %d Hz %s" % [hz, msg])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_wait()
	_protection()
	_bubble()
	_marker()
	for label: String in REFERENCE:
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % label).instantiate()
		stage.scale = Vector3.ONE * H
		root.add_child(stage)
		# The sails and the pendulum can hit a fighter at any time. Without them the
		# drop is the only cause of what this test sees.
		stage.set_physics_process(false)
		for hazard in stage.find_children("*", "AnimatableBody3D", true, false):
			hazard.free()
		for _i in 3:
			await physics_frame
		var marks: Array[Vector3] = []
		for i in 4:
			marks.append((stage.get_node("SpawnP%d" % (i + 1)) as Marker3D).position)
		var unit := H / stage.scale.y # Staring Forest sets its own scale.
		_choice(label, marks, unit)
		var points := Policy.return_points(label, marks, unit)
		_check(Policy.return_points(stage.name, marks, unit) == points, "%s points by node name" % stage.name)
		for i in points.size():
			var reference: Array = REFERENCE[label][i] if i < REFERENCE[label].size() else ["", 0, 0]
			_place(stage, label, points[i], reference[0], reference[1])
			await _drop(stage, label, points[i], reference[2])
		stage.free()
		await physics_frame
	await _no_blink()
	print("[RESPAWN_INVULN] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(1 if failures else 0)


# A reference frame number after the refill, as an age in ticks.
func _age(frame: float) -> int:
	return roundi(frame * hz / 60.0)


func _wait() -> void:
	# Seconds from the KO to the full bar. The names are the match's own.
	for row in [["Deathmatch", 3.0], ["Dodgeball", 1.4], ["King of the Hill", 3.0], ["Capture the Fish", 3.0]]:
		_check(absf(Policy.wait_ticks(row[0], hz) / float(hz) - row[1]) < .5 / hz, "%s wait" % row[0])


func _protection() -> void:
	# 22989: the ball touches P2 nine frames after the refill, without effect.
	_check(Policy.is_protected(0, hz) and Policy.is_protected(_age(9), hz), "protected at the reference ball contact")
	# The same ball KOs P2 at 54. In Deathmatch 5359, P2 takes damage at 73.
	for frame in [54, 73, 180]:
		_check(not Policy.is_protected(_age(frame), hz), "a hit counts at frame %d" % frame)


func _bubble() -> void:
	# 7050 and 7622, on a dark wall: first light at 3, full by 9, gone at 32. The
	# last radius is .52, .53 and .54 with three rulers.
	for frame in [0, 1, 2, 32, 60]:
		_check(Policy.bubble(_age(frame), hz).y == 0.0, "no bubble at frame %d" % frame)
	for row in [[4, .41], [6, .88], [12, 1.0], [20, 1.0], [25, .75], [27, .49], [30, .27]]:
		_check(absf(Policy.bubble(_age(row[0]), hz).y - row[1]) < .1, "bubble light at frame %d" % row[0])
	for row in [[3, .28], [5, .37], [10, .47], [20, .52], [30, .54]]:
		_check(absf(Policy.bubble(_age(row[0]), hz).x - row[1]) < .03, "bubble radius at frame %d" % row[0])
	for age in range(1, _age(32)):
		_check(Policy.bubble(age, hz).x >= Policy.bubble(age - 1, hz).x, "bubble grows at tick %d" % age)


func _marker() -> void:
	var view := Vector2(1280, 720)
	# Middle of the drawn marker at each limit, for a fighter far outside.
	for row in [[Vector2(600, 3000), Vector2(600, 696.6)], [Vector2(600, -900), Vector2(600, 22.7)],
			[Vector2(-900, 300), Vector2(41.3, 300)], [Vector2(3000, 300), Vector2(1238.9, 300)],
			[Vector2(-50, 800), Vector2(41.3, 696.6)]]:
		var at := Policy.clamp_marker(row[0], view)
		_check(at.distance_to(row[1]) < 1, "marker for %s is at %s, reference %s" % [row[0], at, row[1]])
		_check(Policy.clamp_marker(row[0] * 1.5, view * 1.5).distance_to(at * 1.5) < .01, "same limit at 1080p")
	for point in [Vector2(640, 360), Vector2(60, 690), Vector2(1230, 30)]:
		_check(Policy.clamp_marker(point, view) == point, "marker on the screen does not move")


func _choice(label: String, marks: Array[Vector3], unit: float) -> void:
	var points := Policy.return_points(label, marks, unit)
	var measured: bool = not REFERENCE[label].is_empty()
	_check(points.size() == (REFERENCE[label].size() if measured else marks.size()), label + " point count")
	for point in points:
		for mark in marks:
			_check(point.distance_to(mark) > .5 * unit, "%s returns in the air, not on a start mark" % label)
	var rng := RandomNumberGenerator.new()
	var twin := RandomNumberGenerator.new()
	rng.seed = 22989
	twin.seed = 22989
	var counts := {}
	for _i in 2000:
		var point := Policy.pick_return_point(label, marks, unit, rng)
		_check(point == Policy.pick_return_point(label, marks, unit, twin), label + " seeded replay")
		counts[point] = counts.get(point, 0) + 1
	for point in points:
		_check(absf(counts.get(point, 0) * points.size() / 2000.0 - 1) < .2, "%s uses every point" % label)
	_check(counts.size() == points.size(), label + " uses only its points")


# Free space around the body, and the reference platform and height below it.
func _place(stage: Node3D, label: String, point: Vector3, platform: String, height: float) -> void:
	var at := stage.to_global(point)
	var space := PhysicsShapeQueryParameters3D.new()
	space.shape = SphereShape3D.new()
	space.shape.radius = .35 * H
	space.transform.origin = at
	space.collision_mask = 0x7fffffff
	_check(root.world_3d.direct_space_state.intersect_shape(space).is_empty(), "%s %s is in free space" % [label, point])
	var below := _ray(at, 0x7fffffff)
	_check(not below.is_empty(), "%s %s has solid ground below" % [label, point])
	if below.is_empty() or platform == "":
		return
	# One-way decks have a second body, SolidSlab, at the same height.
	var deck: Node3D = stage.get_node(platform)
	var top := _ray(at, deck.collision_layer)
	_check(top.get("collider") == deck and absf(top.position.y - below.position.y) < .02,
			"%s %s is above %s, not %s" % [label, point, platform, below.collider.name])
	var over: float = (at.y - below.position.y) / H
	_check(absf(over - height) < .1, "%s %s is %.2f H above the surface, reference %.2f" % [label, point, over, height])


func _ray(from: Vector3, mask: int) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 5 * H, mask)
	return root.world_3d.direct_space_state.intersect_ray(ray)


# A real fighter, limp and horizontal at the return point: still for the hold,
# then a free fall, a landing at the reference frame, and up without damage.
func _drop(stage: Node3D, label: String, point: Vector3, landing: int) -> void:
	var name := "%s %s" % [label, point]
	var fighter: Fighter = FIGHTER.instantiate()
	root.add_child(fighter)
	# The game's own limp state: a launch reaction with no force and no damage.
	fighter.receive_hit(fighter, 0, Vector3.ZERO, false, false, Fighter.HitTier.LAUNCH)
	var hip := fighter.pelvis.global_position
	var turn := Transform3D(Basis(Vector3.BACK, PI / 2), stage.to_global(point))
	for body: RigidBody3D in fighter.bodies.values():
		body.global_transform = turn * Transform3D(Basis.IDENTITY, -hip) * body.global_transform
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.freeze = true
	var start := fighter.pelvis.global_position
	var age := 0
	while Policy.is_held(age, hz):
		await physics_frame
		age += 1
		_check(fighter.pelvis.global_position.distance_to(start) < .01, name + " moves during the hold")
	# Nine returns hold for 8.0 to 10.7 frames.
	_check(age * 60.0 / hz > 7.9 and age * 60.0 / hz < 10.7, "%s holds for %.1f frames" % [name, age * 60.0 / hz])
	for body: RigidBody3D in fighter.bodies.values():
		body.freeze = false
	var fastest := 0.0
	var landed := 0.0
	var standing := 0
	while age < _age(240) and standing < _age(12):
		await physics_frame
		age += 1
		if age == _age(18):
			var fell := start.y - fighter.pelvis.global_position.y
			var free: float = .5 * float(ProjectSettings.get_setting("physics/3d/default_gravity")) * .15 * .15
			_check(absf(fell / free - 1) < .3, "%s falls %.3f m in 9 frames, free fall is %.3f m" % [name, fell, free])
		# The same measure as on the reference marker: half of the highest fall speed.
		var speed := -fighter.pelvis.linear_velocity.y
		fastest = maxf(fastest, speed)
		if landed == 0 and age > _age(18) and speed < .5 * fastest:
			landed = age * 60.0 / hz
		var stands := fighter.grounded and not fighter.knocked_down and not fighter.in_hitstun() \
				and fighter.bodies.Head.global_position.y > fighter.pelvis.global_position.y + .45
		standing = standing + 1 if stands else 0
	if landing:
		# The reference landing, for a fall with our gravity. The height and the landing
		# are read to 2 frames each.
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity")) / H
		var expected: float = Policy.HOLD + (landing - Policy.HOLD) * sqrt(REFERENCE_GRAVITY / gravity)
		var result := "%s lands at frame %.1f, reference %d, %.1f with our gravity" % [name, landed, landing, expected]
		print("[RESPAWN_INVULN] %d Hz %s" % [hz, result])
		_check(absf(landed - expected) <= 5, result)
	_check(standing >= _age(12), "%s stands up (at %s)" % [name, fighter.pelvis.global_position])
	_check(fighter.health == 100, "%s takes no damage from the drop" % name)
	fighter.free()
	await physics_frame


# Reference draws the returned fighter in every frame.
func _no_blink() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for _i in _age(30):
		await physics_frame
	var old: int = arena.fighters[1].get_instance_id()
	arena.fighters[1].health = 0
	var waited := 0
	while waited < _age(300) and (arena.fighters[1].get_instance_id() == old or arena.fighters[1].health == 0):
		await physics_frame
		waited += 1
	_check(arena.fighters[1].health == 100, "the KO'd seat returns with a full bar")
	var hidden := 0
	for _i in _age(120):
		await physics_frame
		var rig: Node3D = arena.fighters[1].get_node("FighterP2")
		if not rig.is_visible_in_tree():
			hidden += 1
	_check(hidden == 0, "the returned fighter is hidden in %d ticks" % hidden)
	arena.free()
