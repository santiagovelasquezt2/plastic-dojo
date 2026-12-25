extends SceneTree
## A flying kick into a wall has to come down and hand the controls back.
## It used to push on against the wall, where friction held it up for good.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const STAGES := ["glade", "city_park"]
var hz := 60
var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[KICK_WALL] FAIL %d Hz %s" % [hz, what])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var pinned := 0
	for stage: String in STAGES:
		for side in [-1, 1]:
			for gap in [.7, 1.2, 2.0, 3.0]:
				pinned += int(await _kick(stage, side, gap))
	var caught := 0
	for top in [1.6, 2.2, 2.8, 3.4]:
		caught += int(await _lip(top))
	print("[KICK_WALL] shelves a kick met: %d" % caught)
	_check(caught >= 1, "some kicks meet a shelf, %d did" % caught)
	_check(pinned >= 4, "some kicks reach the wall in the air, %d did" % pinned)
	print("[KICK_WALL] %s %d cases at %d Hz" % ["FAIL" if failures else "PASS", cases, hz])
	quit(int(failures > 0))


## True if the kick met the wall before it landed.
func _kick(stage: String, side: int, gap: float) -> bool:
	var arena := MATCH.instantiate()
	arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.player_count = 2
	root.add_child(arena)
	await physics_frame
	var player: ActiveRagdollFighter = arena.fighters[0]
	arena.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	var from := player.pelvis.global_position + Vector3.UP * .6
	# At chest height, so it finds the wall he would meet and not one behind a roof.
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3(side * 40, 0, 0), 1)
	var hit: Dictionary = arena.get_world_3d().direct_space_state.intersect_ray(ray)
	var label := "%s side %d gap %.1f" % [stage, side, gap]
	if hit.is_empty():
		_check(false, label + ": no wall found")
		arena.free()
		return false
	var by := Vector3(hit.position.x - side * gap - player.pelvis.global_position.x, .6, 0)
	for part: RigidBody3D in player.bodies.values():
		part.global_position += by
	for i in hz * 2:
		await physics_frame
		if i > hz / 2 and player.grounded and player.action == &"":
			break
	player.facing = side
	player.press(&"heavy_kick", Vector2(side * .3, .9))
	var met := false
	var flew := false
	var landed := -1
	for i in hz * 3:
		await physics_frame
		flew = flew or player._flying
		met = met or flew and not player.grounded and player._velocity().x * side < 1 and player._wall_normal(1.1) == -side
		if flew and player.grounded and player.action == &"":
			landed = i
			break
	_check(flew, label + ": the flying kick starts")
	_check(landed >= 0, "%s: lands and ends, action '%s' frame %.0f grounded %s at %s" % [label, player.action, player.frame, player.grounded, player.pelvis.global_position])
	arena.free()
	await physics_frame
	return met


## A thin shelf edge the pelvis probe can miss, at several heights. True if the kick met it.
func _lip(top: float) -> bool:
	var arena := MATCH.instantiate()
	arena.select_stage(load("res://scenes/stages/city_park.tscn"))
	arena.player_count = 2
	root.add_child(arena)
	await physics_frame
	var player: ActiveRagdollFighter = arena.fighters[0]
	arena.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	for i in hz / 2:
		await physics_frame
	var shelf := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(.6, .16, 2)
	shelf.add_child(shape)
	arena.add_child(shelf)
	var at := player.pelvis.global_position
	shelf.global_position = Vector3(at.x + player.facing * 1.7, player._ground_y + top, 0)
	player.press(&"heavy_kick", Vector2(player.facing * .3, .9))
	var ended := false
	var flew := false
	var met := false
	var base := player._ground_y
	for i in hz * 4:
		await physics_frame
		flew = flew or player._flying
		# He comes down on top of it, or it stops him in the air.
		met = met or flew and (player.grounded and player._ground_y > base + top - .2 or player._kick_stall > .05)
		if i > hz / 5 and flew and player.grounded and player.action == &"":
			ended = true
			break
	_check(flew, "shelf at %.1f m: the flying kick starts" % top)
	_check(ended, "shelf at %.1f m: the kick ends, action '%s' frame %.0f at %s" % [top, player.action, player.frame, player.pelvis.global_position])
	arena.free()
	await physics_frame
	return met
