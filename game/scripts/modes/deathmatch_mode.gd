extends "res://scripts/modes/mode_base.gd"

# KO to refill is 3.003 s in reference falls (research/spec/gameplay/
# modes_solo_deep.md). Glade keeps the match's measured 1.2 s, as its duel
# does. Ninja Hideout keeps the timing gp_hazards_batch2_test requires.
const RESPAWN_SECONDS := 3.0
const SHORT_RESPAWN_SECONDS := 1.2
const WINDMILL_RESPAWN_SECONDS := 182.0 / 60
const DROP_HEIGHT := H
const BLINK_HZ := 5.0

# research/02, Mode 1. Carry partial tens across hits and respawns.
var _remainder := PackedInt32Array()
## Off by default: reference ends a tied round as TIE! with no overtime.
## On, a tied top score at time up plays on until one side leads alone.
## A 0-0 round, or a tie at the score limit with time left, stays a TIE.
var sudden_death := false
var overtime := false
var _respawn_ticks := PackedInt32Array()
var _rigs: Dictionary[int, Node3D] = {}


func build() -> void:
	_remainder.resize(fighters.size())
	_respawn_ticks.resize(fighters.size())


# Full lineup reset by the match. Drop all pending individual respawns.
func respawn() -> void:
	super()
	_respawn_ticks.fill(0)
	_rigs.clear()


## Returns false for an individual respawn: the arena must not reset or freeze.
## Without a seat host the ModeBase result stands and the match resets.
func tick(dt: float, resetting: bool) -> bool:
	var ko := super(dt, resetting)
	var arena := _seat_host()
	if not arena:
		return ko
	# The others keep fighting, so their next hits must still count.
	_resetting = resetting
	if winner >= 0 or resetting:
		return false
	var ticks := roundi(dt * Engine.physics_ticks_per_second)
	for i in fighters.size():
		if fighters[i].health > 0:
			_respawn_ticks[i] = 0
			_blink(i)
		elif _respawn_ticks[i] == 0:
			_go_limp(fighters[i])
			_respawn_ticks[i] = roundi(_respawn_seconds() * Engine.physics_ticks_per_second)
		else:
			_respawn_ticks[i] = maxi(0, _respawn_ticks[i] - ticks)
			if _respawn_ticks[i] == 0:
				_respawn_seat(arena, i)
	if ko:
		arena.hud.show_banner("KO")
	return false


func damage(attacker: int, amount: int) -> void:
	if damage_scoring:
		_remainder[attacker] += amount
		while _remainder[attacker] >= 10:
			_remainder[attacker] -= 10
			scores[attacker] += 1


func knockout(attacker: int, _victim: int) -> void:
	scores[attacker] += 3 if damage_scoring else 1


func self_knockout(victim: int) -> void:
	scores[victim] = maxi(0, scores[victim] - 1)


func _resolve() -> void:
	if sudden_death and remaining <= 0:
		var best := 0
		for i in fighters.size():
			best = maxi(best, score_for(i))
		# Teammates share one side.
		var leaders := {}
		for i in fighters.size():
			if score_for(i) == best:
				leaders[i if teams.is_empty() else teams[i]] = true
		if leaders.size() > 1:
			overtime = overtime or best > 0
			if overtime:
				return
	super()
	if winner < 0:
		return
	for rig in _rigs.values():
		if is_instance_valid(rig):
			rig.show()
	# The results pose needs every winner on their feet.
	var arena := _seat_host()
	if arena:
		for player in winners:
			if fighters[player - 1].health <= 0:
				_respawn_seat(arena, player - 1)


# The match that can respawn single seats, or null for a lineup reset. The
# two-player Glade duel still resets: glade_match_test requires its opening
# poses, camera and Chi again after a KO. Remove that case with the test.
func _seat_host() -> Node:
	var arena := get_parent()
	if not arena or not arena.has_method(&"_spawn_point"):
		return null
	if fighters.size() == 2 and stage.name == &"Glade":
		return null
	return arena


func _respawn_seconds() -> float:
	match stage.name:
		&"Glade", &"NinjaHideout":
			return SHORT_RESPAWN_SECONDS
		&"Windmill":
			return WINDMILL_RESPAWN_SECONDS
	return RESPAWN_SECONDS


# A ring-out or hazard KO can leave a live grip, carry or weapon behind.
func _go_limp(fighter: Fighter) -> void:
	fighter.release_action()
	fighter.set_move(0.0)
	fighter._drop()
	fighter.knocked_down = true


# The authored spawn with solid footing that is farthest from the living.
# Own mark wins a tie.
func _safe_spawn(arena: Node, seat: int) -> Vector3:
	var best: Vector3 = arena._spawn_point(seat)
	var best_gap := -1.0
	var space := stage.get_world_3d().direct_space_state
	for offset in 4:
		var point: Vector3 = arena._spawn_point((seat + offset) % 4)
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .5,
				point + Vector3.DOWN * H, Fighter.WORLD | Fighter.PLATFORM | Fighter.ONE_WAY_SOLID)
		if space.intersect_ray(ray).is_empty():
			continue
		var gap := INF
		for i in fighters.size():
			if i != seat and fighters[i].health > 0:
				gap = minf(gap, point.distance_to(fighters[i].pelvis.global_position))
		if gap > best_gap:
			best = point
			best_gap = gap
	return best


# Start above the mark for the drop-in, but stay below any deck or roof.
func _drop_point(spawn: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(spawn + Vector3.UP * .1,
			spawn + Vector3.UP * (DROP_HEIGHT + H), Fighter.WORLD | Fighter.PLATFORM | Fighter.ONE_WAY_SOLID)
	var hit := stage.get_world_3d().direct_space_state.intersect_ray(ray)
	var height := DROP_HEIGHT
	if not hit.is_empty():
		height = clampf(hit.position.y - spawn.y - H * 1.05, 0.0, DROP_HEIGHT)
	return spawn + Vector3.UP * height


# Replace one seat with a fresh fighter (full health, one Chi orb) and wire it
# as GladeMatch._spawn_fighters does. No other seat, prop or clock changes.
func _respawn_seat(arena: Node, seat: int) -> void:
	var spawn := _safe_spawn(arena, seat)
	var old := fighters[seat]
	if is_instance_valid(old.held_by):
		old.held_by._drop()
	var team := old.team
	old.free()

	var fighter: Fighter = arena.RAGDOLL.instantiate()
	arena.vfx.watch(fighter, stage)
	fighter.name = "P%d" % (seat + 1)
	fighter.position = arena.to_local(_drop_point(spawn))
	var center := 0.0
	for i in fighters.size():
		if i != seat:
			center += fighters[i].pelvis.global_position.x / (fighters.size() - 1)
	fighter.facing = 1 if spawn.x < center else -1
	var rig: Node3D = arena._outfit(seat)
	if "match_fill" in rig:
		rig.match_fill = arena.fighter_fill
		if arena._sun:
			rig.sun_direction = arena._sun.global_basis.z.normalized()
	fighter.add_child(rig)
	arena.add_child(fighter)
	fighter.bind_visual_rig(rig)
	fighter.team = team
	var stance: RefCounted = arena.ReadyStance.new(rig, fighter.facing)
	arena._stances[seat] = stance
	# No opening guard in mid-air: blend it out fully before the first draw.
	stance.release()
	stance.apply(1.0, fighter)
	fighter.damaged_by.connect(arena._on_fighter_damaged.bind(seat))
	if fighters.size() > 2:
		fighter.damaged_by.connect(_hit.bind(seat))
	fighters[seat] = fighter
	fighter.reset_physics_interpolation()
	arena.camera.set_fighters(fighters)

	arena._pending_inputs[seat].clear()
	arena._held_modifiers[seat].clear()
	arena._combo_counts[seat] = 0
	arena._combo_timers[seat] = 0.0
	arena._brains.erase(seat)
	arena._bot_life += 1

	_previous_health[seat] = fighter.health
	_hit_damage[seat] = 0
	_credit_left[seat] = 0
	_last_attacker[seat] = 1 - seat if fighters.size() == 2 else -1
	_respawn_ticks[seat] = 0
	_rigs[seat] = rig
	# Markers and stage wardrobes are applied here, as on a lineup spawn.
	arena._update_player(seat, 0.0)
	fighter.grant_spawn_shield()
	arena.vfx.audio.play_event(&"respawn")


# Blink for as long as the spawn shield holds. An attack ends both.
func _blink(seat: int) -> void:
	if not _rigs.has(seat) or not is_instance_valid(_rigs[seat]):
		return
	var shield := fighters[seat].spawn_shield
	_rigs[seat].visible = shield <= 0.0 or int(shield * BLINK_HZ * 2) % 2 == 0
