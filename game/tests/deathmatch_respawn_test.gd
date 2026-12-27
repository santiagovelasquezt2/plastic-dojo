extends SceneTree
## GAP-138. A KO respawns one seat in every mode. The others, the ball or
## fish, the hill holder and the clock continue. Run at --fixed-fps 60 and 120.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const WINDMILL := preload("res://scenes/stages/windmill.tscn")
const PARK := preload("res://scenes/stages/city_park.tscn")
const HIDEOUT := preload("res://scenes/stages/ninja_hideout.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")

var hz: int
var cases := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, measured: Variant = "") -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("[DM_RESPAWN] FAIL %d Hz %s %s" % [hz, label, measured])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_check(hz in [60, 120], "physics rate", hz)
	await physics_frame
	await _continuity()
	await _duels()
	await _delays()
	await _credit()
	await _hill()
	await _fish()
	await _dodgeball()
	await _winner()
	await _teams()
	if not failures:
		print("[DM_RESPAWN] %d Hz PASS %d cases" % [hz, cases])
	quit(int(failures > 0))


func _arena(count := 4, seconds := 60, stage: PackedScene = null, teams := false,
		mode := "Deathmatch") -> Arena:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = count
	arena.seconds = seconds
	arena.team = teams
	arena.mode_name = mode
	if stage:
		arena.select_stage(stage)
	root.add_child(arena)
	await _wait(.5)
	return arena


func _wait(seconds: float) -> void:
	for tick in roundi(seconds * hz):
		await physics_frame


# physics_frame precedes the node callbacks, so two frames resolve one tick.
func _step() -> void:
	await physics_frame
	await physics_frame


func _hit(arena: Arena, attacker: int, victim: int, amount: int) -> bool:
	arena.fighters[victim].spawn_shield = 0
	return arena.fighters[victim].receive_hit(arena.fighters[attacker], amount, Vector3.ZERO, false)


func _until_respawn(arena: Arena, seat: int) -> int:
	for tick in 5 * hz:
		if arena.fighters[seat].health > 0:
			return tick
		await physics_frame
	return -1


func _continuity() -> void:
	var arena: Arena = await _arena()
	var others := [0, 2, 3]
	var old: ActiveRagdollFighter = arena.fighters[1]
	var old_id := old.get_instance_id()
	var ids := []
	for i in others:
		ids.append(arena.fighters[i].get_instance_id())
	var staff: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
	staff.position = Vector3(0, 6, 0)
	arena.add_child(staff)
	arena.fighters[0].press(&"taunt")
	# P3 stands on the upper deck, where a jump with the stick down drops through.
	arena.fighters[2].press(&"jump", Vector2.ZERO)
	await _wait(.3)
	var action := arena.fighters[0].action
	var rising := arena.fighters[2].pelvis.linear_velocity.y
	_check(action != &"" and rising > 1, "others are busy", [action, rising])
	var spot := arena.fighters[2].pelvis.global_position
	var clock := arena.mode.remaining
	_hit(arena, 0, 1, 100)
	await _step()
	_check(arena.hud.scores[0] == 1 and arena.hud.health[1] == 0, "KO scored", arena.mode.scores)
	_check(arena._reset_delay == 0, "no arena reset queued", arena._reset_delay)
	_check(arena.fighters[0].action == action, "action continues", arena.fighters[0].action)
	_check(arena.fighters[2].pelvis.global_position.distance_to(spot) > .02
			and arena.fighters[2].pelvis.linear_velocity.length() > 1, "jump continues")

	# A second exchange during the wait must still be credited.
	arena.mode.damage_scoring = true
	_hit(arena, 2, 3, 10)
	await _step()
	_check(arena.mode.scores[2] == 1, "scoring continues during respawn wait", arena.mode.scores)
	arena.mode.damage_scoring = false

	var last: Array[Vector3] = []
	for i in others:
		last.append(arena.fighters[i].pelvis.global_position)
	var largest_step := 0.0
	var waited := 0
	while arena.fighters[1].health == 0 and waited < 5 * hz:
		await physics_frame
		waited += 1
		if waited == hz: # Off the deck, so that one mark away from the fight is free.
			arena.fighters[2].press(&"jump", Vector2.UP)
		for n in others.size():
			var at := arena.fighters[others[n]].pelvis.global_position
			largest_step = maxf(largest_step, at.distance_to(last[n]))
			last[n] = at
	_check(absf(float(waited) / hz - 3.0) < .1, "Glade respawn delay", float(waited) / hz)
	_check(largest_step < 30.0 / hz, "no teleport for survivors", largest_step)
	for n in others.size():
		_check(arena.fighters[others[n]].get_instance_id() == ids[n], "survivor kept", others[n])
	_check(is_instance_valid(staff) and staff.is_inside_tree(), "loose prop kept")
	_check(arena.mode.remaining < clock - 1, "clock keeps running", [clock, arena.mode.remaining])

	var fresh := arena.fighters[1]
	_check(fresh.get_instance_id() != old_id and arena.mode.fighters[1] == fresh, "seat replaced")
	_check(fresh.health == 100 and fresh.chi == 1 and fresh.name == &"P2", "full health, one Chi", [fresh.health, fresh.chi])
	_check(fresh.spawn_shield > 1.4, "spawn shield", fresh.spawn_shield)
	_check(not fresh.receive_hit(arena.fighters[0], 20, Vector3.ZERO) and fresh.health == 100,
			"invulnerable on arrival")
	# Respawn picks another open mark away from the fight, never the fighter's own one.
	var near := range(4).filter(func(k): return absf(fresh.pelvis.global_position.x - arena._spawn_point(k).x) < .3)
	_check(not near.is_empty() and not 1 in near, "returns to another mark", [near, fresh.pelvis.global_position])
	await _wait(1.7)
	_check(fresh.spawn_shield == 0, "shield ends")
	_check(fresh.receive_hit(arena.fighters[0], 10, Vector3.ZERO) and fresh.health < 100, "then vulnerable")
	_check(arena.mode.scores == PackedInt32Array([1, 0, 1, 0]), "scores persist", arena.mode.scores)

	# The same seat can fall again, and an attack drops the shield.
	_hit(arena, 0, 1, 100)
	await _step()
	_check(await _until_respawn(arena, 1) >= 0, "second respawn")
	arena.fighters[1].press(&"punch", Vector2.RIGHT)
	await _wait(.1)
	_check(arena.fighters[1].spawn_shield == 0, "attack ends the shield")
	arena.free()


func _duels() -> void:
	for stage in [null, PARK]:
		var arena: Arena = await _arena(2, 60, stage)
		var survivor := arena.fighters[0].get_instance_id()
		_hit(arena, 0, 1, 100)
		await _step()
		_check(await _until_respawn(arena, 1) >= 0 and arena.fighters[0].get_instance_id() == survivor,
				"duel survivor kept", arena.stage.name)
		arena.free()


func _delays() -> void:
	for row in [[PARK, "Deathmatch", 3.0], [HIDEOUT, "Deathmatch", 3.0],
			[WINDMILL, "Deathmatch", 182.0 / 60], [WINDMILL, "King of the Hill", 3.0],
			[PARK, "Capture the Fish", 3.0], [null, "Dodgeball", 84.0 / 60]]:
		var arena: Arena = await _arena(4, 60, row[0], false, row[1])
		_hit(arena, 0, 1, 100)
		await _step()
		var waited: int = await _until_respawn(arena, 1) + 2
		_check(absi(waited - roundi(row[2] * hz)) <= 2, "%s delay %.3f" % [row[1], row[2]], float(waited) / hz)
		arena.free()


func _fall(arena: Arena, seat: int) -> void:
	var fighter := arena.fighters[seat]
	# Keep the stage's tunnelling rescue from undoing the teleport.
	fighter._last_safe_pos = Vector3.INF
	var shift := -5.0 - fighter.pelvis.global_position.y
	for body: RigidBody3D in fighter.bodies.values():
		body.global_position.y += shift
	await _step()


func _credit() -> void:
	var arena: Arena = await _arena()
	var scores := arena.mode.scores
	await _fall(arena, 3)
	_check(arena.mode.scores[3] == 0, "self KO floors at zero", arena.mode.scores)
	arena.mode.scores[1] = 2
	# Last attacker wins the credit.
	_hit(arena, 0, 1, 5)
	_hit(arena, 2, 1, 100)
	await _step()
	_check(arena.mode.scores == PackedInt32Array([0, 2, 1, 0]), "last attacker", arena.mode.scores)
	await _until_respawn(arena, 1)
	await _wait(.5)
	# The new life starts with no attacker, even inside the old window.
	await _fall(arena, 1)
	_check(arena.mode.scores[1] == 1 and arena.mode.scores[2] == 1, "attribution cleared on respawn", arena.mode.scores)
	await _until_respawn(arena, 1)
	# A knockdown fall inside the 2 s window credits the attacker.
	_hit(arena, 0, 1, 15)
	await _wait(.1)
	arena.fighters[1].knocked_down = true
	await _fall(arena, 1)
	_check(arena.mode.scores[0] == 1 and arena.mode.scores[1] == 1, "credited ring out", arena.mode.scores)
	await _until_respawn(arena, 1)
	# After the window the same fall is a self KO.
	_hit(arena, 0, 1, 5)
	await _wait(2.2)
	await _fall(arena, 1)
	_check(arena.mode.scores[0] == 1 and arena.mode.scores[1] == 0, "expired window", arena.mode.scores)
	for i in 4:
		_check(arena.hud.scores[i] == scores[i] or arena.hud.scores[i] == arena.mode.scores[i], "scoreboard", i)
	arena.free()


func _hill() -> void:
	var arena: Arena = await _arena(4, 60, null, false, "King of the Hill")
	var mode := arena.mode
	# 4Rph 1-10 s: P3 starts on the upper deck, which is Glade's hill.
	var fighter := arena.fighters[2]
	await _wait(.5)
	_check(mode.holder == 2, "P3 holds", mode.holder)
	var score := mode.scores[2]
	var spot := fighter.pelvis.global_position
	_hit(arena, 0, 1, 100)
	await _step()
	_check(await _until_respawn(arena, 1) >= 0, "hill respawn")
	_check(arena.fighters[2] == fighter and fighter.pelvis.global_position.distance_to(spot) < .3,
			"holder does not move", fighter.pelvis.global_position)
	_check(mode.holder == 2 and mode.scores[2] >= score + 5, "holder scores during the wait",
			[mode.holder, score, mode.scores[2]])
	# A dead holder loses the hill.
	_hit(arena, 1, 2, 100)
	await _step()
	await _step()
	_check(mode.holder != 2, "dead holder released", mode.holder)
	arena.free()


func _fish() -> void:
	var arena: Arena = await _arena(4, 60, PARK, false, "Capture the Fish")
	var mode := arena.mode
	# A fish that another fighter carries stays in that hand.
	mode.prop.global_position = arena.fighters[2].pelvis.global_position
	_check(mode.handle_input(2, &"grab", Vector2.ZERO), "P3 takes the fish")
	_hit(arena, 0, 1, 100)
	await _step()
	await _until_respawn(arena, 1)
	_check(mode.carrier == 2 and arena.fighters[2].holding_prop, "carrier keeps the fish", mode.carrier)
	# The new fighter can carry and throw.
	mode.drop(2)
	mode.prop.global_position = arena.fighters[1].pelvis.global_position
	_check(mode.handle_input(1, &"grab", Vector2.ZERO) and mode.carrier == 1, "respawned seat takes the fish")
	arena.fighters[1].prop_thrown.emit(Vector3.RIGHT)
	_check(mode.carrier == -1 and mode.thrower == 1, "respawned seat throws", [mode.carrier, mode.thrower])
	# A carrier's KO leaves the fish where it fell, not at the start.
	mode.prop.global_position = arena.fighters[3].pelvis.global_position
	mode.prop.linear_velocity = Vector3.ZERO
	mode.thrower = -1
	_check(mode.handle_input(3, &"grab", Vector2.ZERO), "P4 takes the fish")
	var at := arena.fighters[3].pelvis.global_position
	_hit(arena, 0, 3, 100)
	await _step()
	await _until_respawn(arena, 3)
	_check(mode.carrier == -1 and mode.prop.global_position.distance_to(mode.origin) > .5,
			"fish does not return to its start", [at, mode.prop.global_position, mode.origin])
	arena.free()


func _dodgeball() -> void:
	var arena: Arena = await _arena(4, 60, null, false, "Dodgeball")
	var mode := arena.mode
	mode.prop.global_position = Vector3(3, 6, 0)
	mode.prop.freeze = true
	_hit(arena, 0, 1, 100)
	await _step()
	await _until_respawn(arena, 1)
	_check(mode.prop.global_position.distance_to(Vector3(3, 6, 0)) < .05, "ball stays", mode.prop.global_position)
	arena.free()


# A round can end while a seat waits. The wait must not restart the lineup.
func _winner() -> void:
	var arena: Arena = await _arena(4, 2)
	arena.mode.scores[0] = 3
	_hit(arena, 0, 1, 100)
	await _step()
	var ids := arena.fighters.map(func(f): return f.get_instance_id())
	await _wait(2)
	_check(arena.mode.winner == 1 and arena.fighters.map(func(f): return f.get_instance_id()) == ids,
			"round ends during a wait", arena.mode.winner)
	arena.free()


func _teams() -> void:
	var arena: Arena = await _arena(4, 10, null, true)
	_hit(arena, 0, 1, 100)
	await _step()
	await _until_respawn(arena, 1)
	_check(arena.fighters[1].team == 1 and not _hit(arena, 3, 1, 10), "team restored")
	arena.free()
