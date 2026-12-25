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
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 2, from + Vector3(side * 40, 2, 0), 1)
	var hit := arena.get_world_3d().direct_space_state.intersect_ray(ray)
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
