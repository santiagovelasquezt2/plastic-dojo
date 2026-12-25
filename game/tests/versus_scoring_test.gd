extends SceneTree
## What each Versus event is worth and how the strip shows it, against reference:
## f7fM3VLyGVg (Capture the Fish), J9AukvdDzvQ and GDZtyUstCy8 (Dodgeball),
## 1ueveCIqD-Q and 4FBm7_KmQbI (King of the Hill).

const MATCH := preload("res://scenes/matches/glade_match.tscn")
var checks := 0
var failed := 0
var hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, got: Variant = null) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("[VERSUS] FAIL %d Hz %s %s" % [hz, what, got])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	await _fish()
	await _dodgeball()
	await _duel_falls()
	await _hill()
	if failed == 0:
		print("[VERSUS] PASS %d checks at %d Hz" % [checks, hz])
	quit(int(failed > 0))


## Two players: a fall nobody caused pays nobody, a real hit still does.
func _duel_falls() -> void:
	for mode in ["Capture the Fish", "Dodgeball"]:
		var arena := await _open(mode, "", 2)
		arena.fighters[0].health = 0
		arena.mode.tick(1.0 / hz, false)
		_check(arena.mode.scores == PackedInt32Array([0, 0]), mode + ": an unforced fall pays nobody", arena.mode.scores)
		arena.free()
		arena = await _open(mode, "", 2)
		_knock_out(arena, 1, 0)
		_check(arena.mode.scores[0] == 0 and arena.mode.scores[1] > 0, mode + ": a hit pays the rival", arena.mode.scores)
		arena.free()


func _open(mode: String, stage := "", count := 4) -> Node:
	var arena := MATCH.instantiate()
	if stage:
		arena.select_stage(load(stage))
	arena.mode_name = mode
	arena.player_count = count
	arena.seconds = 600
	root.add_child(arena)
	await physics_frame
	return arena


func _knock_out(arena: Node, attacker: int, victim: int) -> void:
	arena.fighters[victim].receive_hit(arena.fighters[attacker], 100, Vector3.UP, false)
	arena.mode.tick(1.0 / hz, false)


func _fish() -> void:
	var arena := await _open("Capture the Fish")
	var mode = arena.mode
	_knock_out(arena, 1, 0)
	_check(mode.scores == PackedInt32Array([0, 3, 0, 0]), "a knockout pays 3", mode.scores)
	mode.thrower = 2
	mode.previous = mode.basket.to_global(Vector3.UP * .2)
	mode.prop.global_position = mode.basket.to_global(Vector3.DOWN * .2)
	mode.in_flight(1.0 / hz)
	_check(mode.scores == PackedInt32Array([0, 3, 10, 0]), "a fish pays 10", mode.scores)
	var hud = arena.hud
	_check(mode.callout.visible and mode.callout.seat == 2 and mode.callout.get_parent() == hud
			and hud._score_left.count(0.0) == hud._score_left.size(), "one Score!, for the scorer", mode.callout.seat)
	# The counter passes through values between 0 and 10 and arrives in 0.15 s.
	hud.set_score(3, 10)
	var between := false
	for i in ceili(.15 * hz) + 1:
		hud._roll_scores(1.0 / hz)
		between = between or (hud._shown_scores[2] > 1 and hud._shown_scores[2] < 9)
	_check(between and hud._shown_scores[2] == 10, "counter rolls to 10", hud._shown_scores)
	for i in ceili(2.51 * hz):
		mode.callout._physics_process(1.0 / hz)
	_check(not mode.callout.visible, "Score! goes away after 2.5 s", mode.callout.ticks_left)
	arena.free()


func _dodgeball() -> void:
	var arena := await _open("Dodgeball")
	var mode = arena.mode
	_knock_out(arena, 1, 0)
	_check(mode.scores == PackedInt32Array([0, 1, 0, 0]), "a knockout without the ball pays 1", mode.scores)
	mode._hit_victims.append(2)
	mode.knockout(1, 2)
	_check(mode.scores[1] == 6, "a knockout with the ball pays 5", mode.scores)
	mode._self_hit_victims.append(1)
	mode.knockout(0, 1)
	_check(mode.scores == PackedInt32Array([0, 1, 0, 0]), "your own ball costs 5 and pays nobody", mode.scores)
	mode.scores[3] = 10
	mode.self_knockout(3)
	_check(mode.scores[3] == 10, "a fall of your own costs nothing", mode.scores)
	mode.scores[3] = 3
	mode._self_hit_victims.append(3)
	mode.self_knockout(3)
	_check(mode.scores[3] == 0, "never below zero", mode.scores)
	# The ball sweeps a victim and a guarding fighter in one tick. The guard ends
	# the flight, but the knockout is still a ball knockout.
	arena.set_physics_process(false)
	mode._clear_hits()
	mode.scores.fill(0)
	# One tick handles its hits from the last seat to the first.
	var victim = arena.fighters[2]
	var guard = arena.fighters[1]
	var at: Vector3 = arena.fighters[0].pelvis.global_position + Vector3(6, 6, 0)
	for i in 2:
		var other = [victim, guard][i]
		var by: Vector3 = at + Vector3(i * 1.2, 0, 0) - other.pelvis.global_position
		for part: RigidBody3D in other.bodies.values():
			part.global_position += by
		other.spawn_shield = 0.0
	await physics_frame
	await physics_frame
	guard.facing = -1
	guard.action = &"guard"
	guard.frame = 5
	mode.carrier = -1
	mode.thrower = 0
	mode._outbound_x = 23.5
	mode.previous = at + Vector3.LEFT * 1.5
	mode.prop.global_position = at + Vector3.RIGHT * 2.5
	mode.prop.linear_velocity = Vector3.RIGHT * 23.5
	mode.in_flight(1.0 / hz)
	_check(victim.health == 0 and mode.thrower == 1, "one tick hits the victim and meets the guard", [victim.health, mode.thrower])
	mode.knockout(0, 2)
	_check(mode.scores == PackedInt32Array([5, 0, 0, 0]), "a guard in the same tick keeps the 5", mode.scores)
	_check(mode._ball_kills.is_empty(), "the credit is spent")
	arena.free()


func _hill() -> void:
	var arena := await _open("King of the Hill")
	var mode = arena.mode
	var zone = mode.zone
	mode.scores.fill(0)
	mode._fraction = 0.0
	mode.holder = 0
	zone.spawn_crown(arena.fighters[0].pelvis.global_position)
	_check(zone.crowns().size() == 1, "a point pops a crown")
	var low: float = zone.crowns()[0].global_position.y
	for i in ceili(.3 * hz):
		zone._physics_process(1.0 / hz)
	_check(zone.crowns().size() == 1 and zone.crowns()[0].global_position.y > low + .2, "it rises")
	for i in ceili(.45 * hz):
		zone._physics_process(1.0 / hz)
	_check(zone.crowns().is_empty(), "and is gone after 0.75 s")
	# One turn of the edge colour: mostly white, green for 11 of 52 frames (S 1207-1209 s), nobody's seat colour.
	var white := 0
	var green := 0
	var steps := roundi(zone.PERIOD * hz)
	for i in steps:
		zone._physics_process(1.0 / hz)
		var c: Color = zone.stripe.material_override.albedo_color
		white += int(minf(c.r, minf(c.g, c.b)) > .8)
		green += int(c.g > c.r + .1 and c.g > c.b + .1)
	_check(white > steps * .4 and green < steps * .25, "edge is mostly white", [white, green, steps])
	arena.free()
	# City Park: the hill is the courtyard from wall to wall (1uev 29 s).
	arena = await _open("King of the Hill", "res://scenes/stages/city_park.tscn")
	zone = arena.mode.zone
	var lane: CollisionShape3D = arena.stage.get_node("Floor/Lane")
	var middle := lane.global_position.x
	var wide: float = lane.shape.size.x * lane.global_basis.get_scale().x
	_check(absf(zone.global_position.x - middle) < .05 and absf(zone.width - wide) < .1,
			"City Park hill spans the courtyard", [zone.global_position.x, middle, zone.width, wide])
	arena.free()
