extends SceneTree
## Real-match fall-through on City Park and Staring Forest. A fighter who ends
## up below the solid floor is put back in play, not scored as a ring-out.
## The match mode (priority 20) judges the fall before the stage (30) rescues,
## so these cases must run inside a match, not on a bare stage.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Pickups := preload("res://scripts/ai/bot_pickups.gd")
const STAFF := preload("res://scenes/props/staff.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const H := Fighter.H
# Spawn point (NAN) plus a second spot well inside the walls: the raised left
# terrace of the Forest and the left half of the Park lane.
const STAGES := {"city_park": -5.2, "staring_forest": -10.5}
const NORMAL_FALL := 8.0 # m/s, about a 1.7 m drop at the fighter's fall gravity
const FAST_FALL := 30.0 # m/s, half a metre per tick at 60 Hz
# Jolt contact slop plus the capsule settling into a resting contact.
const SINK_TOL := 0.05
# A rescue starts from rest, so nothing should ever exceed the run speed.
const MAX_SPEED := Fighter.RUN
# Staff may swing this much further from the hips than in the held pose.
const HOLD_SLACK := 0.75
const SCORE := 5 # non-zero, or a self knock-out (floored at 0) would not show

var hz := 60
var assertions := 0
var failures := 0
var label := ""
var case_failures: Array[String] = []
var failed_cases: Array[String] = []
var cases := 0
var ring_outs := 0


# Runs after the match and the stage, so it sees their decision on the same tick.
class Sinker extends Node:
	var fighter: ActiveRagdollFighter
	var prop: WeaponProp
	var speed := 0.0
	var safe_override := Vector3.INF
	var outcome := ""
	var last_y := INF
	var low_y := INF
	var end_y := 0.0
	var dt_seen := 0.0

	func _init() -> void:
		process_physics_priority = 100

	func _ready() -> void:
		for part: RigidBody3D in fighter.bodies.values():
			part.collision_mask &= ~ActiveRagdollFighter.WORLD

	func _physics_process(dt: float) -> void:
		if outcome != "":
			return
		dt_seen = dt
		var y := fighter.pelvis.global_position.y
		end_y = y
		if fighter.health <= 0:
			_stop("KO")
		elif y > last_y + 0.25:
			_stop("rescued")
		elif y < -12.0:
			_stop("lost")
		else:
			last_y = y
			low_y = minf(low_y, y)
			if safe_override.is_finite():
				fighter._last_safe_pos = safe_override
			for part: RigidBody3D in fighter.bodies.values():
				part.linear_velocity = Vector3.DOWN * speed
				part.angular_velocity = Vector3.ZERO
			if is_instance_valid(prop) and prop.holder == fighter:
				prop.linear_velocity = Vector3.DOWN * speed

	func _stop(why: String) -> void:
		outcome = why
		for part: RigidBody3D in fighter.bodies.values():
			part.collision_mask |= ActiveRagdollFighter.WORLD


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		case_failures.append(msg)
		printerr("[BOUNDS_MATCH] FAIL %d Hz %s: %s" % [hz, label, msg])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _seconds(s: float) -> int:
	return roundi(s * hz)


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	label = "setup"
	_check(hz in [60, 120] and root.world_3d.direct_space_state.get_class()
			== "JoltPhysicsDirectSpaceState3D", "Jolt at 60 or 120 Hz (got %d)" % hz)
	for stage: String in STAGES:
		await _case_sink(stage, "sink-normal", NORMAL_FALL, NAN)
		await _case_sink(stage, "sink-fast", FAST_FALL, NAN)
		await _case_sink(stage, "sink-normal-side", NORMAL_FALL, STAGES[stage])
		await _case_teleport(stage)
		await _case_lying_safe(stage)
		await _case_staff(stage)
		await _case_damage_ko(stage)
		await _case_ringout(stage)
	if failures == 0:
		print("[BOUNDS_MATCH] PASS %d Hz cases=%d assertions=%d" % [hz, cases, assertions])
	else:
		printerr("[BOUNDS_MATCH] FAIL %d Hz cases=%d/%d failed, assertions=%d failures=%d: %s" %
				[hz, failed_cases.size(), cases, assertions, failures, ", ".join(failed_cases)])
	quit(0 if failures == 0 else 1)


# ------------------------------------------------------------------ match
func _open(stage: String, name: String) -> Node3D:
	label = "%s/%s" % [stage, name]
	cases += 1
	case_failures.clear()
	ring_outs = 0
	seed(1224)
	var arena: Node3D = MATCH.instantiate()
	arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.bot_seed = 1
	arena.seconds = 600
	root.add_child(arena)
	# No loose equipment may wander into a case.
	arena._pickups = Pickups.new(1)
	arena._pickups._ticks = 1 << 30
	arena.fighters[0].audio_cue.connect(func(cue: StringName, _at: Vector3) -> void:
		if cue == &"ring_out":
			ring_outs += 1)
	await _ticks(_seconds(1.5))
	arena.mode.scores[0] = SCORE
	arena.mode.scores[1] = SCORE
	return arena


func _close(arena: Node3D, note: String) -> void:
	if not case_failures.is_empty():
		failed_cases.append(label)
	print("[BOUNDS_MATCH] %d Hz %-32s %s %s" %
			[hz, label, "ok " if case_failures.is_empty() else "BAD", note])
	arena.free()
	await physics_frame


func _surface(x: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 12, 0), Vector3(x, -6, 0), Fighter.WORLD)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else NAN


## Deepest capsule below the floor under it, in metres (negative is clear).
func _penetration(f: Fighter) -> Array:
	var worst := -INF
	var who := ""
	for id: StringName in f.bodies:
		var shape := f.bodies[id].get_child(0) as CollisionShape3D
		var capsule := shape.shape as CapsuleShape3D
		var axis := shape.global_basis.y * maxf(0.0, capsule.height * 0.5 - capsule.radius)
		for end: Vector3 in [shape.global_position + axis, shape.global_position - axis]:
			var depth := _surface(end.x) - (end.y - capsule.radius)
			if depth > worst:
				worst = depth
				who = id
	return [worst, who]


func _standing(f: Fighter) -> bool:
	var hip := f.pelvis.global_position
	return f.grounded and not f.knocked_down and hip.y - _surface(hip.x) > 0.70 \
			and f.bodies.Head.global_position.y > hip.y + 0.5 and f.bodies.Torso.global_basis.y.y > 0.9


func _move_to(f: Fighter, x: float) -> void:
	var hip := f.pelvis.global_position
	var shift := Vector3(x - hip.x, _surface(x) - _surface(hip.x) + 0.02, 0)
	for part: RigidBody3D in f.bodies.values():
		part.global_position += shift
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO
		part.reset_physics_interpolation()
	f._prev_pelvis_y = INF
	f._last_safe_pos = Vector3.INF
	await _ticks(_seconds(1.5))


func _precondition(f: Fighter) -> void:
	var pen := _penetration(f)
	_check(_standing(f) and f.health == 100 and f._last_safe_pos.is_finite(),
			"precondition: settled and standing with a safe position")
	_check(pen[0] <= SINK_TOL, "precondition: standing clear of floor (%.3f m, %s)" % pen)


# ------------------------------------------------------------------ verdicts
func _check_not_scored(arena: Node3D) -> void:
	var f: Fighter = arena.fighters[0]
	_check(f.health == 100, "health unchanged (hp=%d)" % f.health)
	_check(arena.mode.scores[0] == SCORE and arena.mode.scores[1] == SCORE,
			"scores unchanged (%d/%d, were %d/%d)" %
			[arena.mode.scores[0], arena.mode.scores[1], SCORE, SCORE])
	_check(ring_outs == 0 and arena._reset_delay == 0 and arena._respawn_ticks[0] == 0,
			"no ring-out declared (cues=%d reset_delay=%d refill=%d)" %
			[ring_outs, arena._reset_delay, arena._respawn_ticks[0]])


## Watch 2 s after the rescue: clear of the floor, calm, and back on its feet.
func _check_recovery(arena: Node3D, prop: WeaponProp = null) -> String:
	var f: Fighter = arena.fighters[0]
	await _ticks(3)
	var hip := f.pelvis.global_position
	_check(hip.y > _surface(hip.x), "pelvis above floor 3 ticks after rescue (y=%.2f floor=%.2f)" %
			[hip.y, _surface(hip.x)])
	var first_pen := _penetration(f)
	var worst := -INF
	var worst_part := ""
	var fastest := 0.0
	var stood := -1.0
	var last_stood := -1
	var lowest_origin := INF
	for t in _seconds(2.0):
		await physics_frame
		for part: RigidBody3D in f.bodies.values():
			fastest = maxf(fastest, part.linear_velocity.length())
			lowest_origin = minf(lowest_origin, part.global_position.y - _surface(part.global_position.x))
		if is_instance_valid(prop):
			fastest = maxf(fastest, prop.linear_velocity.length())
		# 0.1 s for the solver to resolve the placement itself.
		if t >= _seconds(0.1):
			var pen := _penetration(f)
			if pen[0] > worst:
				worst = pen[0]
				worst_part = pen[1]
		if _standing(f):
			last_stood = t
			if stood < 0:
				stood = float(t + 4) / hz
	_check(worst <= SINK_TOL, "no part embedded after rescue (%s %.3f m)" % [worst_part, worst])
	_check(lowest_origin > 0.0, "no part centre below floor (%.3f m)" % lowest_origin)
	_check(fastest <= MAX_SPEED, "no violent launch (peak %.2f m/s)" % fastest)
	# The idle breath moves the hips through 0.68-0.74 m, across the 0.70 m bar.
	# Look for a stand within the last half second, one breath, not at one instant.
	_check(stood >= 0 and last_stood >= _seconds(1.5) and f.grounded and not f.knocked_down,
			"standing again within 2 s (first=%.2f s)" % stood)
	_check_not_scored(arena)
	return "at-rescue %.3f m (%s), later %.3f m, peak %.2f m/s, stood %.2f s" % [
			first_pen[0], first_pen[1], worst, fastest, stood]


func _sink(arena: Node3D, speed: float, safe := Vector3.INF, prop: WeaponProp = null) -> Sinker:
	var sinker := Sinker.new()
	sinker.fighter = arena.fighters[0]
	sinker.speed = speed
	sinker.safe_override = safe
	sinker.prop = prop
	arena.add_child(sinker)
	for _t in _seconds(3.0):
		await physics_frame
		if sinker.outcome != "":
			break
	_check(is_equal_approx(sinker.dt_seen, 1.0 / hz), "physics tick is 1/%d s" % hz)
	_check(sinker.outcome == "rescued", "rescued, not %s (pelvis y=%.2f, mode ring-out line %.2f)" %
			["left falling" if sinker.outcome == "" else sinker.outcome, sinker.end_y, -2 * H])
	return sinker


# ------------------------------------------------------------------ cases
func _case_sink(stage: String, name: String, speed: float, x: float) -> void:
	var arena := await _open(stage, name)
	var f: Fighter = arena.fighters[0]
	if not is_nan(x):
		await _move_to(f, x)
	_precondition(f)
	var from := f.pelvis.global_position
	var sinker := await _sink(arena, speed)
	var note := "%s from %s at %.0f m/s, pelvis end y=%.2f" % [sinker.outcome, from, speed, sinker.end_y]
	if sinker.outcome == "rescued":
		note += "; " + await _check_recovery(arena)
	else:
		_check_not_scored(arena)
	await _close(arena, note)


## Skips the floor and every threshold in one tick.
func _case_teleport(stage: String) -> void:
	var arena := await _open(stage, "teleport-to-y-6")
	var f: Fighter = arena.fighters[0]
	_precondition(f)
	var drop := Vector3(0, -6.0 - f.pelvis.global_position.y, 0)
	for part: RigidBody3D in f.bodies.values():
		part.global_position += drop
		part.reset_physics_interpolation()
	await _ticks(3)
	var y := f.pelvis.global_position.y
	_check(y > _surface(f.pelvis.global_position.x), "back above floor within 3 ticks (y=%.2f)" % y)
	_check_not_scored(arena)
	var note := "hp=%d pelvis y=%.2f" % [f.health, y]
	if f.health > 0 and y > 0:
		note += "; " + await _check_recovery(arena)
	await _close(arena, note)


## The recorded safe position is a lying pose; the doll is upright when rescued.
func _case_lying_safe(stage: String) -> void:
	var arena := await _open(stage, "lying-safe-pos-upright")
	var f: Fighter = arena.fighters[0]
	f.knocked_down = true
	f._down_time = 99.0
	# The fighter picks itself up again quickly: keep the lowest position it
	# records as safe while it is down.
	var lying := Vector3.INF
	var lying_height := INF
	for _t in _seconds(2.0):
		await physics_frame
		var at := f._last_safe_pos
		if f.knocked_down and at.is_finite() and at.y - _surface(at.x) < lying_height:
			lying = at
			lying_height = at.y - _surface(at.x)
	_check(lying.is_finite() and lying_height < 0.45,
			"precondition: safe position recorded lying (%.2f m above floor)" % lying_height)
	for _t in _seconds(5.0):
		await physics_frame
		if _standing(f):
			break
	await _ticks(_seconds(0.5))
	_precondition(f)
	var sinker := await _sink(arena, NORMAL_FALL, lying)
	var note := "%s, safe height %.2f m" % [sinker.outcome, lying_height]
	if sinker.outcome == "rescued":
		note += "; " + await _check_recovery(arena)
	else:
		_check_not_scored(arena)
	await _close(arena, note)


func _case_staff(stage: String) -> void:
	var arena := await _open(stage, "holding-staff")
	var f: Fighter = arena.fighters[0]
	var staff: WeaponProp = STAFF.instantiate()
	staff.position = arena.to_local(f.pelvis.global_position + Vector3(f.facing * 0.3, 0.2, 0))
	arena.add_child(staff)
	await physics_frame
	var picked := staff.pickup(f)
	await _ticks(_seconds(1.5))
	_precondition(f)
	_check(picked and f.held_prop == staff and staff.holder == f, "precondition: staff in hand")
	var reach := staff.global_position.distance_to(f.pelvis.global_position)
	var sinker := await _sink(arena, NORMAL_FALL, Vector3.INF, staff)
	var note := "%s, staff %.2f m from hips" % [sinker.outcome, reach]
	if sinker.outcome == "rescued":
		note += "; " + await _check_recovery(arena, staff)
		var shape := staff.get_node("Collision") as CollisionShape3D
		var at := shape.global_position
		var gap := staff.global_position.distance_to(f.pelvis.global_position)
		if staff.holder == f:
			_check(f.held_prop == staff and gap <= reach + HOLD_SLACK,
					"held staff stays with fighter (%.2f m, was %.2f)" % [gap, reach])
		# Held or dropped, the shaft's middle must be above the floor.
		_check(at.y > _surface(at.x) - SINK_TOL, "staff above floor (y=%.2f floor=%.2f)" %
				[at.y, _surface(at.x)])
		note += ", staff %s %.2f m from hips y=%.2f" % ["held" if staff.holder == f else "dropped", gap, at.y]
	else:
		_check_not_scored(arena)
	await _close(arena, note)


## Control: the match still knocks out and scores by damage. Only the beaten seat
## waits, and it refills after 3 s (5bfIZyc1oE0 B 7442-7622, a fall). The round goes on.
func _case_damage_ko(stage: String) -> void:
	var arena := await _open(stage, "control-damage-ko")
	var f: Fighter = arena.fighters[0]
	var other: Fighter = arena.fighters[1]
	_precondition(f)
	f.receive_hit(other, f.health, Vector3(3, 2, 0), false)
	await _ticks(3)
	_check(f.health == 0, "damage knocks out (hp=%d)" % f.health)
	_check(arena.mode.scores[0] == SCORE and arena.mode.scores[1] == SCORE + 1,
			"attacker scores one (%d/%d)" % [arena.mode.scores[0], arena.mode.scores[1]])
	_check(arena._respawn_ticks[0] > 0 and arena._respawn_ticks[1] == 0 and arena._reset_delay == 0,
			"refill scheduled for this seat only (%s, reset %d)" % [arena._respawn_ticks, arena._reset_delay])
	var waited := 3
	var deepest := INF
	while is_instance_valid(f) and arena.fighters[0] == f and waited < _seconds(4.0):
		for part: RigidBody3D in f.bodies.values():
			deepest = minf(deepest, part.global_position.y - _surface(part.global_position.x))
		await physics_frame
		waited += 1
	_check(absf(waited / float(hz) - 3.0) < 0.05, "seat refilled after 3 s (%.3f s)" % (waited / float(hz)))
	_check(arena.fighters[0].health == 100 and arena._respawn_ticks[0] == 0, "refilled at full health")
	_check(arena.fighters[1] == other and other.health == 100 and arena._reset_delay == 0, "the other fighter plays on")
	_check(deepest > 0.0, "beaten body stays above the floor (%.3f m)" % deepest)
	_check(arena.mode.scores[0] == SCORE and arena.mode.scores[1] == SCORE + 1,
			"scored once (%d/%d)" % [arena.mode.scores[0], arena.mode.scores[1]])
	await _close(arena, "refill %.3f s, body clear by %.3f m, scores %d/%d" % [waited / float(hz), deepest,
			arena.mode.scores[0], arena.mode.scores[1]])


## Control: leaving the stage sideways and falling is still a ring-out.
func _case_ringout(stage: String) -> void:
	var arena := await _open(stage, "control-ringout-outside-stage")
	var f: Fighter = arena.fighters[0]
	_precondition(f)
	var out := Vector3(18.0, -6.0, 0) - f.pelvis.global_position
	for part: RigidBody3D in f.bodies.values():
		part.global_position += out
		part.reset_physics_interpolation()
	await _ticks(3)
	_check(f.health == 0, "ring-out knocks out (hp=%d)" % f.health)
	_check(arena.mode.scores[0] == SCORE - 1 and arena.mode.scores[1] == SCORE,
			"self ring-out costs one (%d/%d)" % [arena.mode.scores[0], arena.mode.scores[1]])
	await _close(arena, "hp=%d scores %d/%d" % [f.health, arena.mode.scores[0], arena.mode.scores[1]])
