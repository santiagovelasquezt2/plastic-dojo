extends SceneTree
## GAP-138. A Deathmatch KO respawns one seat. Run at --fixed-fps 60 and 120.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const WINDMILL := preload("res://scenes/stages/windmill.tscn")
const PARK := preload("res://scenes/stages/city_park.tscn")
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
	await _sudden_death()
	await _teams()
	if not failures:
		print("[DM_RESPAWN] %d Hz PASS %d cases" % [hz, cases])
	quit(int(failures > 0))


func _arena(count := 4, seconds := 60, stage: PackedScene = null, teams := false) -> Arena:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = count
	arena.seconds = seconds
	arena.team = teams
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
	arena.fighters[2].press(&"jump", Vector2.UP)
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
		for n in others.size():
			var at := arena.fighters[others[n]].pelvis.global_position
			largest_step = maxf(largest_step, at.distance_to(last[n]))
			last[n] = at
	# Glade keeps its measured 1.2 s.
	_check(absf(float(waited) / hz - 1.2) < .1, "Glade respawn delay", float(waited) / hz)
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
	var mark := Vector3.INF
	var mark_index := -1
	for i in 4:
		var point: Vector3 = arena._spawn_point(i)
		if absf(point.x - fresh.pelvis.global_position.x) < .3:
			mark = point
			mark_index = i
	_check(mark_index >= 0, "respawns on an authored mark", fresh.pelvis.global_position)
	var gap := INF
	for i in others:
		gap = minf(gap, fresh.pelvis.global_position.distance_to(arena.fighters[i].pelvis.global_position))
	_check(gap > 1.2, "clear of the other fighters", gap)
	var high := fresh.pelvis.global_position.y

	var rig: Node3D = fresh.get_node("FighterP2")
	var hidden := false
	var shown := false
	for tick in roundi(1.7 * hz):
		await physics_frame
		hidden = hidden or not rig.visible
		shown = shown or rig.visible
	_check(hidden and shown, "blinks while shielded", [hidden, shown])
	_check(fresh.spawn_shield == 0 and rig.visible, "blink ends with the shield")
	_check(high - fresh.pelvis.global_position.y > .8 and fresh.grounded, "drops in and lands",
			[high, fresh.pelvis.global_position.y])
	_check(fresh.receive_hit(arena.fighters[0], 10, Vector3.ZERO) and fresh.health < 100, "then vulnerable")
	_check(arena.mode.scores == PackedInt32Array([1, 0, 1, 0]), "scores persist", arena.mode.scores)

	# The same seat can fall again, and an attack drops the shield.
	_hit(arena, 0, 1, 100)
	await _step()
	_check(await _until_respawn(arena, 1) >= 0, "second respawn")
	arena.fighters[1].press(&"punch", Vector2.RIGHT)
	await _wait(.1)
	_check(arena.fighters[1].spawn_shield == 0 and arena.fighters[1].get_node("FighterP2").visible,
			"attack ends shield and blink")
	arena.free()


func _duels() -> void:
	# The Glade duel keeps the match's lineup reset (see _seat_host).
	var arena: Arena = await _arena(2)
	var survivor := arena.fighters[0].get_instance_id()
	_hit(arena, 0, 1, 100)
	await _step()
	_check(arena._reset_delay > 0, "Glade duel queues a lineup reset", arena._reset_delay)
	await _until_respawn(arena, 1)
	_check(arena.fighters[0].get_instance_id() != survivor, "Glade duel resets both")
	arena.free()

	# Every other duel respawns one seat.
	arena = await _arena(2, 60, PARK)
	survivor = arena.fighters[0].get_instance_id()
	_hit(arena, 0, 1, 100)
	await _step()
	_check(arena._reset_delay == 0, "other duels queue no reset", arena._reset_delay)
	_check(await _until_respawn(arena, 1) >= 0 and arena.fighters[0].get_instance_id() == survivor,
			"duel survivor kept")
	arena.free()


func _delays() -> void:
	for row in [[PARK, 3.0], [WINDMILL, 182.0 / 60]]:
		var arena: Arena = await _arena(4, 60, row[0])
		_hit(arena, 0, 1, 100)
		await _step()
		var waited: int = await _until_respawn(arena, 1) + 2
		_check(absi(waited - roundi(row[1] * hz)) <= 2, "respawn delay %.3f" % row[1], float(waited) / hz)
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


func _sudden_death() -> void:
	var arena: Arena = await _arena(4, 2)
	await _wait(2)
	_check(arena.mode.winner == 0 and not arena.mode.overtime, "0-0 stays a tie", arena.mode.winner)
	arena.free()

	# Reference default: a tie at time up is final.
	arena = await _arena(4, 2)
	arena.mode.scores[0] = 1
	arena.mode.scores[1] = 1
	await _wait(2)
	_check(arena.mode.winner == 0 and not arena.mode.overtime, "default tie", arena.mode.winner)
	arena.free()

	arena = await _arena(4, 4)
	arena.mode.sudden_death = true
	_hit(arena, 0, 2, 100)
	_hit(arena, 1, 3, 100)
	await _step()
	await _wait(4)
	_check(arena.mode.winner == -1 and arena.mode.overtime and arena.mode.remaining == 0
			and arena.hud.seconds_left == 0, "tied top score plays on", [arena.mode.winner, arena.mode.scores])
	_check(arena.fighters[2].health == 100 and arena.fighters[3].health == 100, "respawns before and into overtime")
	_hit(arena, 0, 2, 100)
	await _step()
	_check(arena.mode.winner == 1 and arena.mode.ranks == PackedInt32Array([1, 2, 3, 3]),
			"next point wins", [arena.mode.winner, arena.mode.ranks])
	await _wait(1)
	_check(arena.hud.result == 1, "winner reveal", arena.hud.result)
	arena.free()

	# A leader's self KO also breaks the tie.
	arena = await _arena(4, 2)
	arena.mode.sudden_death = true
	arena.mode.scores[0] = 2
	arena.mode.scores[1] = 2
	await _wait(2)
	_check(arena.mode.winner == -1, "overtime", arena.mode.winner)
	await _fall(arena, 1)
	_check(arena.mode.winner == 1, "self KO penalty decides", arena.mode.scores)
	arena.free()

	# A winner who is waiting to respawn must stand for the results.
	arena = await _arena(4, 2)
	arena.mode.scores[1] = 1
	_hit(arena, 0, 1, 100)
	await _step()
	arena.mode.scores[0] = 0
	await _wait(2)
	_check(arena.mode.winner == 2 and arena.fighters[1].health == 100, "dead winner revived",
			[arena.mode.winner, arena.fighters[1].health])
	await _wait(1)
	_check(arena.hud.result == 2 and arena.fighters[1].action == &"victory", "victory pose",
			arena.fighters[1].action)
	arena.free()


func _teams() -> void:
	var arena: Arena = await _arena(4, 2, null, true)
	arena.mode.sudden_death = true
	# Two teammates level with each other are one leading side.
	arena.mode.scores[0] = 1
	arena.mode.scores[2] = 1
	await _wait(2)
	_check(arena.mode.winner == 1 and not arena.mode.overtime, "team lead is not a tie", arena.mode.winner)
	arena.free()
	arena = await _arena(4, 2, null, true)
	arena.mode.sudden_death = true
	arena.mode.scores[0] = 1
	arena.mode.scores[1] = 1
	await _wait(2)
	_check(arena.mode.winner == -1 and arena.mode.overtime, "tied teams play on", arena.mode.winner)
	# The respawned seat keeps its team.
	_hit(arena, 0, 1, 100)
	await _step()
	_check(arena.mode.winner == 1 and arena.mode.winners == [1, 3], "team wins", arena.mode.winners)
	arena.free()
	arena = await _arena(4, 10, null, true)
	_hit(arena, 0, 1, 100)
	await _step()
	await _until_respawn(arena, 1)
	_check(arena.fighters[1].team == 1 and not _hit(arena, 3, 1, 10), "team restored")
	arena.free()
