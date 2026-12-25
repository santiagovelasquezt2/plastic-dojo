class_name ArenaCamera
extends Camera3D
## Shared side-on camera. All tracking is in metres on the Z = 0 play plane.
## See research/motion/camera_* for lens, tracking and impact calibration.

const H := 1.70
# (1 + t) exp(-t) = 0.5 at this many spring time constants.
const HALF_STEP := 1.67834699
const PAN_OMEGA := 10.795
const LIFT_OMEGA := 10.6964
const OUT_OMEGA := 8.4
const IN_OMEGA := 4.2
const AIR_RECOVERY_OMEGA := 10.0
const PAN_WEIGHT := 0.477
const LIFT_WEIGHT := 0.41013
const PAN_SLOP := 0.012
const LIFT_SLOP := 0.003
const BODY_WIDTH := 0.35 * H
const CLOSE_HEIGHT := 0.43

const WINNER_HOLD := 30.0 / 60.0
# Height of the middle of the end shot above the winner's belt.
const WINNER_LIFT := 0.14 * H

# Live-match feel calibration (docs/feel/camera_motion.md).
# Study replays (no full rigs) and wide openings (>= 4.1 H) keep the
# exact study constants above; live 2P duels and 3P/4P brawls add
# progressive spacing transitions, zoom hysteresis and C1-smooth barriers.
const DUEL_BLEND_NEAR := 3.5 * H
const DUEL_BLEND_FAR := 4.1 * H
const CLOSE_NEAR := 1.20
const CLOSE_FAR := 3.00
const CLOSE_Y_DEADZONE := 0.35 * H
const DUEL_PAN_OMEGA := 7.2
const DUEL_OUT_OMEGA := 4.2
const DUEL_URGENT_OUT_OMEGA := 7.5
const DUEL_IN_OMEGA := 3.8
const DUEL_AIR_IN_OMEGA := 3.9
const BRAWL_PAN_OMEGA := 9.5
const BRAWL_LIFT_OMEGA := 9.5
const BRAWL_OUT_OMEGA := 7.4
const BRAWL_IN_OMEGA := 4.0
const DUEL_PAN_SLOP_ADD := 0.10
const DUEL_LIFT_SLOP_ADD := 0.04
const BRAWL_PAN_SLOP_ADD := 0.03
const BRAWL_LIFT_SLOP_ADD := 0.02
const DUEL_ZOOM_SLOP_MID := 0.015
const DUEL_ZOOM_SLOP_CLOSE := 0.050
const BRAWL_ZOOM_SLOP := 0.020
const TOP_MARGIN_DUEL := 0.03
const TOP_MARGIN_LAUNCH := 0.155
const TOP_MARGIN_BRAWL := 0.065
const BOTTOM_MARGIN_LIVE := 0.055
const SIDE_MARGIN_LIVE := 0.06
const LAUNCH_RAMP_IN := 0.08
const LAUNCH_RAMP_OUT := 0.40

# Launch pull-back (reference Glade 5bfIZyc1oE0 hits at 366.33 s, 372.33 s and
# 380.78 s): the 2P lens starts widening within two frames of a launching
# hit, before the victim has left the frame, and recovers over ~3 s. A
# critically damped step of 0.34 ln-zoom at omega 5.5 reproduces the clean
# take (-0.12 @ +0.2 s, -0.26 @ +0.4 s, bottom -0.37 @ +0.7 s); bigger
# launches add visibility pressure on top. See docs/feel/camera_motion.md.
const LAUNCH_KICK_LN := 0.34
const LAUNCH_KICK_HOLD := 0.50
const LAUNCH_KICK_FALL := 2.80
const DUEL_KICK_OUT_OMEGA := 5.5
const BARRIER_OMEGA := 5.0
# Fastest 2P pull-out while following a drop, in metres per second. Slower would
# read calmer but loses a fast faller from the frame.
const DROP_OPEN_SPEED := 34.0
# Reference held openings (camera_footage_static.md): the outer belts of a 4P shot
# fill 81-86% of the width.
const BRAWL_FILL := 0.84
# Height a pair's shot keeps beyond the distance between the two belts: the
# stacked 2P openings (5bfIZyc1oE0 70.5 s Ninja Hideout, 178.0 s Whale) and the
# widest view of the tutorial jump (rACwTMDssIE 214.95 s, scale 0.656).
const PAIR_PAD_Y := 1.6 * H
# A KO'd fighter leaves the shot at once: the body is never followed (reference
# 5bfIZyc1oE0 347.25 s, victim already out of frame; no zoom pulse at
# 4RphqKqOZOE 36.2-36.8 s). Reference returns only the KO'd fighter, with no cut
# (5bfIZyc1oE0 76.7-80.1 s). The shot is composed for the fighters in play from
# the tick the cast changes; the difference eases out over this many seconds,
# which with the zoom spring reframes a survivor in about two seconds
# (5bfIZyc1oE0 114.8-117.0 s, scale 1.00 to 1.26).
const CAST_EASE := 1.5
# The springs answer a fighter who joins a running shot at once (reference has
# him back in view 0.15 s after his bar refills, with no cut: 5bfIZyc1oE0
# 79.76-79.91 s). The visibility limit takes him on over the time the zoom-out
# spring needs for 99% of a step: (1 + x) exp(-x) = 0.01 at x = 6.64.
const JOIN_SECONDS := 6.64 / OUT_OMEGA
# Share of the frame, each way, in which the visibility limit is soft.
const VIEW_CUSHION := 0.04
# How far past the side planes a live body still leads the visibility box.
const LIVE_REACH := 3.0
# Under the arena floor there is nothing to land on. The picture goes down with
# a fighter who falls there, but its centre stays within this distance of the
# floor and the lens does not open for him: on Ninja Hideout the floor line
# rises from 0.64 to 0.39 of the frame height at scale 1.00 and the faller
# leaves through the bottom edge (5bfIZyc1oE0 112.5-113.0 s; 0.40-0.48 with
# both fighters under the frame at 129.5-130.5 s).
const PIT_VIEW := 0.35 * H
# The last part of that distance is taken softly, so the picture does not stop dead.
const PIT_CUSHION := 0.15 * H
# Probe spacing for the lowest floor of the arena, in metres.
const FLOOR_PROBE_STEP := 0.25

class Arrival:
	var point: Vector3
	var drop := 0.0
	var age := 0.0
	var landing := false # The fighter is back and dropping onto the mark.

class Subject:
	var floor_y: float
	# In play: alive.
	var live := false
	# Seconds since this fighter joined a shot that was already running.
	var joined := INF
	var launched := false
	# The rig's padded silhouette on its last tick in play.
	var bottom := Vector2.ZERO
	var top := Vector2.ZERO
	var boxed := false
	# Belt height on the mark a returning fighter drops onto, until he lands.
	var land_y := INF


## The silhouette a fighter who leaves the shot keeps in the visibility limit
## while it closes on the fighters in play.
class Leaver:
	var bottom: Vector2
	var top: Vector2
	# Seconds the silhouette takes to close, and how many of them are left.
	var ease := CAST_EASE
	var left := CAST_EASE


@export var min_distance := 5.60 * H
@export var max_distance := 14.3 * H
@export_range(0.0, 0.4) var side_margin := 0.15
@export_range(0.0, 0.4) var vertical_margin := 0.16
@export var zoom_half_life := HALF_STEP / OUT_OMEGA
@export var pan_half_life := HALF_STEP / PAN_OMEGA

var objectives: Array[Node3D] = []
## Holds the authored opening shot of a 2P match until the match releases it.
## glade_match.gd sets it for the Glade duel only and releases it when a
## fighter leaves the guard. Reference has no such special shot (5bfIZyc1oE0
## 357.4-363.6 s: the usual spawn group shot, held until "Go!"). The recording
## tools and their replay tests use the hold to keep a directed lens still, so
## the flag goes with the match intro wiring in the lane hook patch.
var hold_opening := false
# Match end: the picture shown stays until reset_tracking().
var _held := false
# Match end: the fighters the lens closes on. Empty during play.
var _finalists: Array = []
# How far the way to the close shot is open for them, 0 to 1.
var _close := 0.0
var _fighters: Array = []
# Untyped keys allow pruning a fighter that has already been freed.
var _subjects: Dictionary[Variant, Subject] = {}
# Marks where a beaten fighter is about to return, by seat. The shot opens
# towards them before the refill: in B 79.8 s and M 106.8-108.3 s the fighter is
# in the picture from the first visible frame, with no cut. The length is ours.
const EXPECT_SECONDS := 1.0
# The mark stays in the shot through the drop (18 ticks), then eases out.
const LANDING_HOLD := 0.4
const LANDING_FADE := 0.6
# Fastest that the aim and the distance of the shot go to a place of return, in
# metres per second. The springs follow, so the lens stays under this speed.
const OPEN_SPEED := 28.0
# Weight of the visibility limit on behalf of a returning fighter.
var _arrival_blend := 0.0
var _expected: Dictionary[int, Arrival] = {}
# A place of return became known on this tick.
var _announced := false
# What the shot still has to give up to frame the places of return.
var _opening := Vector3.ZERO
var _safe_low := Vector2.INF
var _safe_high := -Vector2.INF
var _top_margin := .06
var _duel := false
var _duel_blend := 0.0
var _launch_blend := 0.0
var _brawl := false
var _fighter_span := Vector3.ZERO
var _initialized := false
var _center := Vector3.ZERO
var _velocity := Vector3.ZERO
var _focus := Vector2.INF
var _zoom_focus := INF
var _headroom := 0.23 * H
var _takeoff_distance := 0.0
# Height between the two belts when the pair was last on the ground.
var _takeoff_span := 0.0
var _deepest_drop := 0.0
var _padding := 1.0
# The visibility limit holds for every pair of full rigs, close or wide.
var _guard := false
var _guard_blend := 0.0
var _kick_age := INF
var _kick_base := 0.0
# Visibility-barrier push (extra dolly beyond the spring) is itself sprung so a
# fast platform drop cannot snap the lens faster than the reference pull-out rate.
var _barrier_dz := 0.0
var _barrier_dv := 0.0
var _barrier_latched := false
# The pull-out limit is holding the lens back; keep it until it has caught up.
var _opening_capped := false
var _dropping := false
# Last composed picture.
var _shown := Vector3.INF
# Top of the lowest floor of the arena in world metres, once probed.
var _floor := -INF
var _floor_probes := 0
# The arena floor this tick, and how far under it the middle of the shot is.
var _ground := -INF
var _sink := 0.0
# Fighters in play the last time there were any, and the box they filled.
var _cast := 0
var _cast_low := Vector3.INF
var _cast_high := -Vector3.INF
# A fighter went out on this tick.
var _recast := false
# Nobody was in play on the last tick.
var _vacant := false
# The aim and distance the springs follow, what a KO'd fighter added to them,
# and the seconds left to ease that out.
var _goal := Vector3.ZERO
var _release_offset := Vector3.ZERO
var _release := 0.0
var _leavers: Array[Leaver] = []


func _ready() -> void:
	keep_aspect = KEEP_HEIGHT
	fov = 35
	global_basis = Basis.IDENTITY
	process_physics_priority = 10
	# A diagonal launch can separate the outer fighters across the full
	# width of a large arena. Allow enough dolly travel for both edges.
	if _stage_half_width() > 0.0:
		var aspect := get_viewport().get_visible_rect().size.aspect()
		max_distance = maxf(max_distance, _stage_half_width() / (.88 * aspect * tan(deg_to_rad(fov * .5))))


## Half width of the playable set in world metres. Stages with their own
## is_out_of_bounds test kill_x as a world offset; the shared StageContacts
## monitor (City Park, Village, Ninja Hideout, Staring Forest) tests it in
## stage-local units, so scale those by the stage transform.
func _stage_half_width() -> float:
	var stage := get_parent() as Node3D
	if not stage or &"kill_x" not in stage:
		return 0.0
	var edge: float = stage.kill_x
	if not stage.has_method(&"is_out_of_bounds"):
		edge *= stage.global_basis.x.length()
	return edge


## Lowest point worth framing: the ring-out plane, in world metres.
func _stage_floor_limit() -> float:
	var stage := get_parent() as Node3D
	if not stage or &"kill_y" not in stage:
		return -INF
	var drop: float = stage.kill_y
	if not stage.has_method(&"is_out_of_bounds"):
		drop *= stage.global_basis.y.length()
	return stage.global_position.y + drop


## Top of the lowest floor between the side planes, in world metres: the
## lowest surface a fighter can stand on. Probed once from the stage colliders
## (world and one-way decks); the ring-out plane stands in until they exist.
func _arena_floor(dt: float) -> float:
	var pit := _stage_floor_limit()
	if is_finite(_floor) or _floor_probes >= 3 or dt <= 0.0 or not is_finite(pit):
		return maxf(_floor, pit)
	_floor_probes += 1
	var edge := _stage_half_width()
	var origin := (get_parent() as Node3D).global_position.x
	var space := get_world_3d().direct_space_state
	var found := INF
	var x := origin - edge
	while x <= origin + edge:
		# The top face of each body in this column, from the highest down.
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, pit + 80.0, 0), Vector3(x, pit, 0), 3)
		var seen: Array[RID] = []
		for body in 16:
			ray.exclude = seen
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				break
			if hit.collider is StaticBody3D and hit.normal.y > 0.7:
				found = minf(found, hit.position.y)
			seen.append(hit.rid)
		x += FLOOR_PROBE_STEP
	if is_finite(found):
		_floor = found
	return maxf(_floor, pit)


func set_fighters(fighters: Array) -> void:
	_fighters = fighters.duplicate()


## Open the shot towards the mark where a seat returns in EXPECT_SECONDS.
func expect(seat: int, mark: Vector3, drop: float) -> void:
	# A last landing may still be easing out of the shot. Let it finish.
	if _expected.has(seat):
		_expected[-1 - seat] = _expected[seat]
	var arrival := Arrival.new()
	arrival.point = mark
	arrival.drop = drop
	_expected[seat] = arrival
	_announced = true


## The seat is back: its own fighter leads the shot from here.
func arrived(seat: int) -> void:
	if _expected.has(seat):
		_expected[seat].landing = true
		_expected[seat].age = 0.0


# Reference's first picture after the mode card is already the spawn group shot.
# Cut directly to it before the first draw, then use the usual springs. Only
# the Glade duel holds its authored lens.
# Solo challenges also open on a cut to the player (force).
func frame_opening(force := false) -> void:
	if force or _fighters.size() >= 3 or (_fighters.size() == 2 and not hold_opening):
		_initialized = false
		_barrier_latched = false
		_opening_capped = false
		_physics_process(0)
		# Outside a physics tick, unproject_position otherwise sees the
		# interpolated stage camera for one draw after the opening cut.
		var resume := _resume_tracking.bind(physics_interpolation_mode)
		if not Engine.is_in_physics_frame() and is_physics_interpolated_and_enabled() \
				and not get_tree().physics_frame.is_connected(_resume_tracking):
			get_tree().physics_frame.connect(resume, CONNECT_ONE_SHOT)
			physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		reset_physics_interpolation()


func _resume_tracking(previous: Node.PhysicsInterpolationMode) -> void:
	physics_interpolation_mode = previous
	reset_physics_interpolation()


## Clear all history on a round cut. Preserve authored lens offsets.
func reset_tracking(center: Vector3) -> void:
	_expected.clear()
	_arrival_blend = 0.0
	_announced = false
	_opening = Vector3.ZERO
	hold_opening = false
	_safe_low = Vector2.INF
	_duel = false
	_duel_blend = 0.0
	_guard = false
	_guard_blend = 0.0
	_launch_blend = 0.0
	_brawl = false
	# An authored opening wider than the tracker's range would be clamped
	# in a single tick on every round start. Keep it reachable instead.
	max_distance = maxf(max_distance, center.z)
	_center = center
	_velocity = Vector3.ZERO
	_focus = Vector2.INF
	_zoom_focus = INF
	_takeoff_distance = 0.0
	_takeoff_span = 0.0
	_deepest_drop = 0.0
	_initialized = true
	_padding = 1.0
	_held = false
	_finalists = []
	_close = 0.0
	_kick_age = INF
	_barrier_dz = 0.0
	_barrier_dv = 0.0
	_barrier_latched = false
	_opening_capped = false
	_dropping = false
	_shown = Vector3.INF
	_sink = 0.0
	_cast = 0
	_recast = false
	_vacant = false
	_release = 0.0
	_leavers.clear()
	for fighter in _subjects.keys():
		_unwatch(fighter)
	global_position = center
	reset_physics_interpolation()


## Recording aid, not part of the game: no game code calls it. Only
## tools/record_gameplay_sbs.gd and the replay tests that extend that tool
## direct their takes with it. It moves into the tool with the lane hook patch.
## A directed camera can frame a moving subject more tightly than the
## match tracker. Keep a safety margin even for a fast reversal at a wall.
func follow_action(focus: Vector3, depth: float, dt: float, response := 6.0, keep_group := true) -> void:
	var goal := Vector3(focus.x, focus.y, depth)
	var next := global_position.lerp(goal, 1 - exp(-response * dt))
	var half_height := tan(deg_to_rad(fov * .5))
	var half_width := half_height * get_viewport().get_visible_rect().size.aspect()
	if keep_group:
		for actor: ActiveRagdollFighter in _fighters:
			var belt := actor.pelvis.global_position
			next.z = maxf(next.z, (absf(next.x - belt.x) + .35) / (.84 * half_width))
			next.z = maxf(next.z, (absf(next.y - belt.y) + 1) / (.92 * half_height))
	global_position = next


## Reference has no impact shake: the camera_impact_shake study finds a fast
## residual under one 720p pixel with no oscillator or decay, the same size as
## its compression and tracking noise. glade_match.gd still calls this on a pot
## break; it does nothing and goes with that call (see the lane hook patch).
func shake_tier(_tier: StringName) -> void:
	pass


func _unwatch(fighter) -> void:
	_subjects.erase(fighter)


# True on the tick a fighter is struck into a launch (not a sweep, trip or
# wall rebound). The hit sets the tier and knocked_down on the same tick.
func _launch_edge(fighter: Node3D, subject: Subject) -> bool:
	var down: bool = &"knocked_down" in fighter and fighter.knocked_down \
			and &"_hit_state" in fighter and fighter._hit_state == ActiveRagdollFighter.HitTier.LAUNCH
	var edge := down and not subject.launched
	subject.launched = down
	return edge


func _start_launch_kick() -> void:
	# A kick that is still widening keeps its original base so a juggle
	# does not stack zoom-outs without limit.
	if _kick_age >= LAUNCH_KICK_HOLD + LAUNCH_KICK_FALL:
		_kick_base = _center.z
	_kick_age = 0.0
	# Drop any inward drift of the settling shot so the lens widens at once.
	_velocity.z = maxf(_velocity.z, 0.0)


## Current extra zoom-out (ln of distance) from the launch pull-back.
func launch_kick() -> float:
	if _kick_age >= LAUNCH_KICK_HOLD + LAUNCH_KICK_FALL:
		return 0.0
	return LAUNCH_KICK_LN * (1.0 - smoothstep(LAUNCH_KICK_HOLD, LAUNCH_KICK_HOLD + LAUNCH_KICK_FALL, _kick_age))


## Match end: the lens leaves the other fighters and closes on the winners,
## with its usual springs. Reference does so from the moment the clock runs out
## (4RphqKqOZOE 71.47-72.91 s; cOZJkHw1MEw 255.9-257.6 s) and after the last KO
## (5bfIZyc1oE0 346.9-348.4 s). There is no cut and no step in the zoom.
func close_on(winners: Array) -> void:
	_finalists = winners.duplicate()
	hold_opening = false
	_expected.clear()
	_arrival_blend = 0.0
	_announced = false
	# A KO reframe that is in progress continues to the new shot.
	_recast = _recast or _release > 0.0


## Match end: the picture shown stays (reference 4RphqKqOZOE 72.907-73.374 s).
func hold_winner() -> void:
	_held = true
	hold_opening = false


func _physics_process(dt: float) -> void:
	if _held:
		return
	var fighters := _fighters if not _fighters.is_empty() else get_tree().get_nodes_in_group(&"ragdoll_fighters")
	for fighter in _subjects.keys():
		if not is_instance_valid(fighter) or not fighter.is_inside_tree() or not fighters.has(fighter):
			_unwatch(fighter)

	var low := Vector3.INF
	var high := -Vector3.INF
	var deep_low := INF
	var deep_high := -INF
	var rise := 0.0
	var fall := 0.0
	var live := 0
	var rigs := 0
	var seat_rigs := 0
	var launched := false
	var joining := 1.0
	var edge := _stage_half_width()
	var origin := (get_parent() as Node3D).global_position.x if edge > 0.0 else 0.0
	var reach := edge if edge > 0.0 else INF
	var pit := _stage_floor_limit()
	_ground = _arena_floor(dt)
	# What the last picture showed well inside the visibility limit. A
	# fighter who joins a running shot starts from it.
	var seen_low := Vector2.INF
	var seen_high := -Vector2.INF
	if dt > 0.0 and _shown.is_finite():
		var height := _shown.z * 2.0 * tan(deg_to_rad(fov * .5))
		var half_width := height * get_viewport().get_visible_rect().size.aspect() \
				* (0.5 - SIDE_MARGIN_LIVE - VIEW_CUSHION)
		var eye := Vector2(_shown.x + h_offset, _shown.y + v_offset)
		seen_low = eye - Vector2(half_width, height * (0.5 - BOTTOM_MARGIN_LIVE - VIEW_CUSHION))
		seen_high = eye + Vector2(half_width, height * (0.5 - _top_margin - VIEW_CUSHION))
	_safe_low = Vector2.INF
	_safe_high = -Vector2.INF
	_top_margin = .06
	_kick_age += dt
	if not _finalists.is_empty():
		_close = move_toward(_close, 1.0, dt / LAUNCH_RAMP_OUT)
	# How far the shot is open for each seat that returns: it opens before the
	# refill, stays through the drop, then lets the mark go.
	var shares: Dictionary[int, float] = {}
	for seat: int in _expected.keys():
		var arrival := _expected[seat]
		# A mark that is easing out waits while the shot stays.
		if not (arrival.landing and _vacant):
			arrival.age += dt
		var share := smoothstep(0.0, 1.0, arrival.age / EXPECT_SECONDS)
		if arrival.landing:
			share = 1.0 - smoothstep(LANDING_HOLD, LANDING_HOLD + LANDING_FADE, arrival.age)
			if share <= 0.0:
				_expected.erase(seat)
				continue
		shares[seat] = share
	for seat in fighters.size():
		var fighter = fighters[seat]
		if not is_instance_valid(fighter) or not fighter.is_inside_tree():
			continue
		var belt: Vector3 = fighter.pelvis.global_position
		if not _subjects.has(fighter):
			_subjects[fighter] = Subject.new()
		var subject := _subjects[fighter]
		var rig: bool = &"bodies" in fighter
		if rig:
			seat_rigs += 1
		if fighter.health <= 0:
			# A KO'd fighter is out of the shot from this tick, and the body
			# is never followed. Only his last silhouette closes on the rest.
			if subject.live:
				subject.live = false
				subject.launched = false
				hold_opening = false
				_recast = true
				if subject.boxed:
					var leaver := Leaver.new()
					leaver.bottom = subject.bottom
					leaver.top = subject.top
					_leavers.append(leaver)
			continue
		if not (_finalists.is_empty() or _finalists.has(fighter)):
			# Match end: the springs take the lens to the winners. The
			# visibility limit lets go of the others as it lets go of a pair.
			if subject.live:
				subject.live = false
				subject.launched = false
				if subject.boxed:
					var loser := Leaver.new()
					loser.bottom = subject.bottom
					loser.top = subject.top
					loser.ease = LAUNCH_RAMP_OUT
					loser.left = LAUNCH_RAMP_OUT
					_leavers.append(loser)
			continue
		if not subject.live:
			subject.live = true
			subject.floor_y = belt.y
			subject.joined = 0.0 if seen_low.is_finite() else INF
			subject.land_y = INF
			if shares.has(seat) and _expected[seat].landing:
				# The shot opened for him before he came. If it stayed on a
				# place nobody is in now, it leaves that place with an ease.
				subject.joined = INF
				_recast = _recast or _vacant
				subject.land_y = belt.y - _expected[seat].drop
				subject.floor_y = subject.land_y
		else:
			subject.joined += dt
		if is_finite(subject.land_y):
			# Reference does not move the shot when the fighter drops in: its goal
			# is the place of return (cOZJkHw1MEw 107.53-107.93 s, distance
			# x1.000-1.002). The visibility limit below keeps the real body.
			if (&"grounded" in fighter and fighter.grounded) or not (shares.has(seat) and _expected[seat].landing):
				subject.land_y = INF
			else:
				belt.y = lerpf(belt.y, minf(belt.y, subject.land_y), shares[seat])
		joining = minf(joining, smoothstep(0.0, JOIN_SECONDS, subject.joined))
		live += 1
		if _launch_edge(fighter, subject) and fighters.size() == 2:
			_start_launch_kick()
		if &"grounded" in fighter and fighter.grounded:
			subject.floor_y = belt.y
		# A ring-out is over at the kill planes. Never chase a body past them.
		# A live one still counts at full width for the zoom: _pan_goal already
		# holds the pan, and its visibility box stops LIVE_REACH past the plane.
		var led := reach + LIVE_REACH
		var past := belt.x - clampf(belt.x, origin - led, origin + led)
		belt.y = maxf(belt.y, pit)
		var sink := maxf(0.0, _ground - belt.y)
		rise = maxf(rise, belt.y - subject.floor_y)
		# A drop counts down to the arena floor and fades out under it.
		fall = maxf(fall, subject.floor_y - belt.y - 2.0 * sink)
		deep_low = minf(deep_low, belt.y)
		deep_high = maxf(deep_high, belt.y)
		# The box that sets the zoom stops at the arena floor.
		belt.y += sink
		low = low.min(belt)
		high = high.max(belt)
		subject.boxed = fighters.size() >= 3 or rig
		if subject.boxed:
			# Simple subjects supply only their belt. For a full rig, also
			# protect the soles and the overhead marker below the HUD strip.
			var bottom := Vector2(belt.x, fighter.pelvis.global_position.y)
			var top := bottom
			if rig:
				rigs += 1
				launched = launched or fighter.knocked_down
				var head: Vector3 = fighter.bodies.Head.global_position
				# A horizontal victim can lead with the head on either side.
				bottom.x = minf(bottom.x, head.x)
				bottom -= Vector2(0.42, 0.78)
				top = top.max(Vector2(head.x, head.y)) + Vector2(0.42, 0.24 if fighters.size() >= 3 else 0.14)
				if fighters.size() == 2:
					# In a tumble either boot can become the highest point.
					for part: RigidBody3D in fighter.bodies.values():
						var p := Vector2(part.global_position.x, part.global_position.y)
						bottom = bottom.min(p - Vector2(0.18, 0.18))
						top = top.max(p + Vector2(0.18, 0.18))
			bottom = Vector2(bottom.x - past, maxf(bottom.y, _ground))
			top = Vector2(top.x - past, maxf(top.y, _ground))
			subject.bottom = bottom
			subject.top = top
			if subject.joined < JOIN_SECONDS and seen_low.is_finite():
				# The visibility limit takes a newcomer on from the picture
				# already shown.
				var taken := smoothstep(0.0, JOIN_SECONDS, subject.joined)
				bottom = bottom.clamp(seen_low, seen_high).lerp(bottom, taken)
				top = top.clamp(seen_low, seen_high).lerp(top, taken)
			_safe_low = _safe_low.min(bottom)
			_safe_high = _safe_high.max(top)
	_sink = maxf(0.0, (low.y + high.y - deep_low - deep_high) * 0.5) if live > 0 else 0.0

	# The silhouettes of KO'd fighters close on the fighters in play. With
	# nobody in play they stay, and so does the shot.
	if live > 0 and dt > 0.0:
		_release = maxf(0.0, _release - dt)
		var alive_low := _safe_low
		var alive_high := _safe_high
		for leaver in _leavers:
			# The share of the way back that is left after this tick.
			var before := smoothstep(0.0, leaver.ease, leaver.left)
			leaver.left = maxf(0.0, leaver.left - dt)
			var keep := smoothstep(0.0, leaver.ease, leaver.left) / before if before > 0.0 else 0.0
			if alive_low.is_finite():
				leaver.bottom = leaver.bottom.clamp(alive_low, alive_high).lerp(leaver.bottom, keep)
				leaver.top = leaver.top.clamp(alive_low, alive_high).lerp(leaver.top, keep)
		_leavers = _leavers.filter(func(leaver: Leaver) -> bool: return leaver.left > 0.0)
	for leaver in _leavers:
		_safe_low = _safe_low.min(leaver.bottom)
		_safe_high = _safe_high.max(leaver.top)

	# The shot opens towards the mark of a seat that is about to return, so the
	# fighter is in the picture from his first tick. With nobody in play it
	# opens from the shot that stayed.
	var in_play := live
	var play_low := low
	var play_high := high
	var middle := Vector3(_center.x, _center.y, 0)
	var safe_middle := Vector2(global_position.x + h_offset, global_position.y + v_offset)
	var expecting := 0.0
	_arrival_blend = 0.0
	for seat: int in shares:
		var arrival := _expected[seat]
		var share := shares[seat]
		_arrival_blend = maxf(_arrival_blend, share)
		var belt := arrival.point + Vector3.UP * 0.45 * H
		var bottom := Vector2(belt.x - 0.42, belt.y - 0.78)
		var top := Vector2(belt.x + 0.42, belt.y + arrival.drop + 0.55 * H)
		if not low.is_finite():
			low = _cast_low if _cast > 0 else middle
			high = _cast_high if _cast > 0 else middle
		if not _safe_low.is_finite():
			_safe_low = safe_middle
			_safe_high = safe_middle
		if arrival.landing:
			# The fighter is on the mark. The mark eases out of the shot.
			low = low.lerp(low.min(belt), share)
			high = high.lerp(high.max(belt), share)
		else:
			# The place of return is a member of the cast from the tick it is
			# known, and the shot goes there at OPEN_SPEED. So the shot is at
			# rest when the fighter comes: reference does not move the lens at a
			# return, near or far (cOZJkHw1MEw 107.53-107.93 s, distance
			# x1.000-1.002; 1ueveCIqD-Q 36.4-38.2 s, a return across the
			# stage, scale 0.985-1.00).
			expecting = maxf(expecting, share)
			live += 1
			low = low.min(belt)
			high = high.max(belt)
		_safe_low = _safe_low.lerp(_safe_low.min(bottom), share)
		_safe_high = _safe_high.lerp(_safe_high.max(top), share)

	# Keep the wide opening on its calibrated spring. Smoothly blend duel
	# framing below 4.1 H and protect launches cleanly through landing.
	if live > 0:
		_fighter_span = high - low
	_dropping = fighters.size() == 2 and fall > 0.0
	if dt <= 0.0:
		_launch_blend = 1.0 if launched else 0.0
	else:
		_launch_blend = move_toward(_launch_blend, 1.0 if launched else 0.0,
				dt / (LAUNCH_RAMP_IN if launched else LAUNCH_RAMP_OUT))
	if in_play > 0:
		_cast = in_play
	# A KO'd seat waiting to return still belongs to the 3P/4P shot.
	_brawl = fighters.size() >= 3 and seat_rigs == fighters.size() and (_cast > 0 or live > 0)
	var near := 1.0 - smoothstep(DUEL_BLEND_NEAR, DUEL_BLEND_FAR, _fighter_span.x)
	if hold_opening:
		_duel_blend = 0.0
	elif fighters.size() == 2 and expecting > 0.0 and dt > 0.0:
		# Take up duel framing with the opening shot, not on the refill tick.
		# With nobody in play there is no duel to frame.
		var partner := 1.0 if rigs == 2 else (expecting if rigs == 1 else 0.0)
		_duel_blend = move_toward(_duel_blend, maxf(_launch_blend, near * partner), dt / LAUNCH_RAMP_OUT)
	elif fighters.size() == 2 and rigs == 2:
		# A fighter who has just come back eases into the duel framing.
		_duel_blend = minf(joining, maxf(_launch_blend, near))
	elif fighters.size() == 2 and seat_rigs == 2 and dt > 0.0:
		# A fighter is out: the visibility limit lets go smoothly, not at once.
		_duel_blend = move_toward(_duel_blend, 0.0, dt / LAUNCH_RAMP_OUT)
	else:
		_duel_blend = 0.0
	if fighters.size() != 2 or hold_opening:
		_arrival_blend = 0.0
	_duel = _duel_blend > 0.0
	if hold_opening:
		_guard_blend = 0.0
	elif fighters.size() == 2 and rigs == 2:
		# The limit comes on smoothly, as it lets go, except on the opening cut.
		var on := 1.0 if dt <= 0.0 else move_toward(_guard_blend, 1.0, dt / LAUNCH_RAMP_OUT)
		_guard_blend = minf(joining, on)
	elif fighters.size() == 2 and seat_rigs == 2 and dt > 0.0:
		_guard_blend = move_toward(_guard_blend, 0.0, dt / LAUNCH_RAMP_OUT)
	else:
		_guard_blend = 0.0
	# The limit also holds the mark of a returning fighter.
	_guard = _guard_blend > 0.0 or _arrival_blend > 0.0
	if _brawl:
		_top_margin = TOP_MARGIN_BRAWL
	elif _guard:
		_top_margin = lerpf(TOP_MARGIN_DUEL, TOP_MARGIN_LAUNCH, _launch_blend)
	elif rigs > 0:
		_top_margin = TOP_MARGIN_BRAWL
	if live > 0:
		for objective in objectives:
			if is_instance_valid(objective) and objective.is_inside_tree():
				low = low.min(objective.global_position)
				high = high.max(objective.global_position)
				play_low = play_low.min(objective.global_position)
				play_high = play_high.max(objective.global_position)
				if _duel:
					# Keep a loose ball in view without counting its distance
					# from the floor as a difference in fighter elevation.
					var point := Vector2(objective.global_position.x, objective.global_position.y)
					_safe_low = _safe_low.min(point - Vector2(.25, .25))
					_safe_high = _safe_high.max(point + Vector2(.25, .25))
	# The seats that take part in the shot: with nobody in play, the last cast
	# and the seats that are about to return.
	var seats := live if in_play > 0 else _cast + live
	if in_play > 0:
		_cast_low = play_low
		_cast_high = play_high
	if seats > 0:
		# With a fighter of a pair out, the shot is composed for the one in
		# play; only the visibility limit still fades. A mark that a fighter
		# returns to is part of the composition.
		var duel := _duel_blend
		var limit := _guard_blend
		var guarded := _guard
		if rigs < 2 and _arrival_blend <= 0.0:
			_duel_blend = 0.0
			_duel = false
			_guard_blend = 0.0
			_guard = false
		if live > 0:
			_track(low, high, rise, fall, seats, dt)
		else:
			# Everyone is out: the shot stays where the last fighters were, as
			# at reference 5bfIZyc1oE0 130.0-130.5 s, until one of them returns.
			_track(_cast_low, _cast_high, 0.0, 0.0, _cast, dt)
		_duel_blend = duel
		_duel = duel > 0.0
		_guard_blend = limit
		_guard = guarded
	_vacant = in_play == 0
	if _initialized:
		global_position = Vector3(_center.x, _center.y, minf(max_distance, _center.z))
		if fighters.size() >= 3 or _guard:
			_keep_in_view(dt)
		elif _barrier_dz > 0.0 or _opening_capped:
			_release_barrier(dt)
		_shown = global_position


# C1-continuous rational soft barriers: identity in the interior, exact slope 1
# at entry, asymptotically bounded strictly inside limit (zero velocity kinks).
static func _soft_max_bound(value: float, limit: float, cushion: float) -> float:
	if cushion <= 0.0001:
		return minf(value, limit)
	var start := limit - cushion
	if value <= start:
		return value
	var u := (value - start) / cushion
	return start + cushion * (u / (1.0 + u))


static func _soft_min_bound(value: float, limit: float, cushion: float) -> float:
	return -_soft_max_bound(-value, -limit, cushion)


static func _soft_clamp_range(value: float, lo: float, hi: float, cushion: float) -> float:
	if hi <= lo:
		return (lo + hi) * 0.5
	var c := minf(cushion, (hi - lo) * 0.45)
	if value < lo + c:
		return _soft_min_bound(value, lo, c)
	if value > hi - c:
		return _soft_max_bound(value, hi, c)
	return value


# Limit spring lag smoothly without brick-wall snaps. Work in the optical
# plane so Glade offsets count towards the margins.
# Critically damped step of the barrier's own dolly push.
func _spring_barrier(goal: float, omega: float, dt: float) -> void:
	var d := _barrier_dz - goal
	var u := (_barrier_dv + omega * d) * dt
	var decay := exp(-omega * dt)
	_barrier_dz = goal + (d + u) * decay
	_barrier_dv = (_barrier_dv - omega * u) * decay


# Duel framing ended with the push still on, as when a pair drifts apart during
# a drop. Ease it out instead of dropping the lens back onto its spring.
func _release_barrier(dt: float) -> void:
	_spring_barrier(0.0, BARRIER_OMEGA, dt)
	if _barrier_dz < 0.01:
		_barrier_dz = 0.0
		_barrier_dv = 0.0
		_barrier_latched = false
	var goal := global_position.z + _barrier_dz
	var widest := minf(max_distance, _shown.z + DROP_OPEN_SPEED * dt) if _shown.is_finite() else max_distance
	_opening_capped = goal > widest
	global_position.z = minf(goal, widest)


func _keep_in_view(dt: float = 1.0 / 60.0) -> void:
	if not _safe_low.is_finite():
		return
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * .5))
	var span := _safe_high - _safe_low
	var bottom_margin := BOTTOM_MARGIN_LIVE if (_brawl or _guard) else 0.06
	var width_frac := 1.0 - 2.0 * SIDE_MARGIN_LIVE
	var vertical := 1.0 - _top_margin - bottom_margin
	var across := span.x / (width_frac * aspect * aperture)
	var required := maxf(across, span.y / (vertical * aperture))
	var z_need := required
	# During unlaunched 2P jumps, let dolly Z smoothly absorb top/bottom edge
	# pressure before Y cushioning engages so the Y spring preserves its
	# console-calibrated +150-217 ms vertical apex lag even in close duels.
	if _guard and not _brawl and _launch_blend < 1.0:
		var opt_y := global_position.y + v_offset
		var req_top := (_safe_high.y - opt_y) / ((0.5 - _top_margin - 0.01) * aperture)
		var req_bot := (opt_y - _safe_low.y) / ((0.5 - bottom_margin - 0.01) * aperture)
		var z_vert := minf(max_distance, maxf(required, maxf(req_top, req_bot)))
		z_need = lerpf(z_vert, required, _launch_blend)
	# A wide pair follows the measured jump response (rACwTMDssIE
	# 214.08-215.11 s: the head comes within 6% of the top edge and the lens
	# does not hurry). The limit holds such a pair only from side to side.
	var upright := 1.0 if (_brawl or not _guard) else maxf(_duel_blend, _arrival_blend)
	z_need = lerpf(across, z_need, upright)
	var nearest := _nearest(aperture)
	if not _guard:
		z_need = maxf(z_need, nearest)
	var z_cushion := maxf(0.06 * z_need, 0.35) if (_brawl or _guard) else 0.0
	var z_soft := _soft_min_bound(global_position.z, z_need, z_cushion)
	var depth := clampf(z_soft, 0.0 if _guard else nearest, max_distance)
	var blend := clampf(1.0 if (_brawl or not _guard) else maxf(_guard_blend, _arrival_blend), 0.0, 1.0)
	# global_position is rebuilt from the spring centre every tick, so this is
	# a static partial correction, not a filter: identical at any tick rate
	# and on the dt = 0 opening cut.
	var dolly := lerpf(global_position.z, depth, blend)
	# The depth that the pan and tilt limits are for.
	var room_z := depth
	var widest := minf(max_distance, _shown.z + DROP_OPEN_SPEED * dt)
	if _guard and not _brawl and dt <= 0.0 and _barrier_latched:
		dolly = global_position.z + maxf(0.0, _barrier_dz)
	elif _guard and not _brawl and dt > 0.0:
		# A fast platform drop can move the visibility limit far faster than
		# reference's measured pull-out rate. While a fighter is falling (and until
		# the lag has been absorbed) spring the barrier's own dolly push. Jumps
		# and launches keep the exact limit so framing stays strict.
		var goal := dolly - global_position.z
		if _dropping:
			_barrier_latched = true
		if _barrier_latched:
			_spring_barrier(goal, lerpf(BARRIER_OMEGA, 60.0, _launch_blend), dt)
			if not _dropping and absf(_barrier_dz - goal) < 0.01 and absf(_barrier_dv) < 0.05:
				_barrier_latched = false
		else:
			_barrier_dz = goal
			_barrier_dv = 0.0
		dolly = global_position.z + maxf(0.0, _barrier_dz)
	else:
		_barrier_latched = false
		_barrier_dz = 0.0
		_barrier_dv = 0.0
	if _guard and not _brawl and (_barrier_latched or _opening_capped) and _shown.is_finite():
		_opening_capped = dolly > widest
		dolly = minf(dolly, widest)
		# While the push is sprung or held back, the lens is not at the depth
		# that the limit asks for. The pan and tilt limits are for the depth
		# that the lens has, so they hold a faller whom the lens cannot yet.
		room_z = dolly
	else:
		_opening_capped = false
	var height := room_z * aperture
	var half_width := height * aspect * (0.5 * width_frac)
	var mid := (_safe_low + _safe_high) * .5
	var room_x := maxf(0.0, half_width - span.x * .5)
	var room_y := maxf(0.0, (vertical * height - span.y) * .5)
	mid.y += (_top_margin - bottom_margin) * height * .5
	var clamped: Vector2
	if _brawl or _guard:
		clamped = Vector2(
			_soft_clamp_range(global_position.x + h_offset, mid.x - room_x, mid.x + room_x,
					VIEW_CUSHION * height * aspect) - h_offset,
			_soft_clamp_range(global_position.y + v_offset, mid.y - room_y, mid.y + room_y,
					VIEW_CUSHION * height) - v_offset)
	else:
		clamped = Vector2(
			clampf(global_position.x + h_offset, mid.x - room_x, mid.x + room_x) - h_offset,
			clampf(global_position.y + v_offset, mid.y - room_y, mid.y + room_y) - v_offset)
	clamped.y = lerpf(global_position.y, clamped.y, upright)
	global_position = Vector3(
			lerpf(global_position.x, clamped.x, blend),
			lerpf(global_position.y, clamped.y, blend),
			dolly)


func _framing_distance(span: Vector3, count: int, aperture: float, aspect: float) -> float:
	var group := count > 1
	# Keep the available side clearance on cuts into an already tight
	# tracking shot.
	var slope := minf(span.y * span.y / (0.7 * H), 0.35 * H)
	var cut := _initialized and not _focus.is_finite() and not hold_opening
	if count == 2:
		# A pair's side padding follows its width alone, so the game frames a
		# wide pair as the replays of the reference shots do.
		_padding = 1.0 - smoothstep(3 * H, 4.1 * H, span.x)
	else:
		if cut and group and _center.z > min_distance and not is_equal_approx(_center.z, min_distance):
			var room := _center.z * aperture * aspect * (1 - 2 * side_margin)
			_padding = clampf((room - span.x - slope) / (1.15 * H), 0, 1)
		# Reclaim padding as a tight group closes.
		if group:
			_padding = maxf(_padding, 1.0 - smoothstep(3 * H, 4.1 * H, span.x))
	var pad_x := 1.15 * H * _padding if group else 0.65 * H
	var pad_y := (1.45 + _padding) * H if group else 1.85 * H
	if count == 2:
		pad_y = PAIR_PAD_Y
	# The 3P and 4P canopy shots let the belts occupy up to 60% vertically.
	if count >= 3:
		pad_y = maxf(1.15 * H, 2.45 * H - 0.85 * span.y)
		pad_x = minf(pad_x, 0.5 * H)
		slope = 0
	var width := (span.x + pad_x + slope) / (1.0 - 2.0 * side_margin)
	if count == 2:
		# The widest duels use more of the screen (76% between belts).
		var wide := maxf(5 * H / (1 - 2 * side_margin), span.x / 0.76)
		width = lerpf(minf(width, wide), width, _padding)
	elif _brawl:
		width = minf(width, maxf(5 * H / (1 - 2 * side_margin), span.x / BRAWL_FILL))
	var height := (span.y + pad_y) / (1.0 - 2.0 * vertical_margin)
	if _duel:
		# Spread the close-to-mid transition across 1.6 m so neutral footsies
		# do not pump zoom; ignore minor grounded elevation jitter.
		var close := 1.0 - smoothstep(CLOSE_NEAR, CLOSE_FAR, _fighter_span.x)
		var y_excess := maxf(0.0, _fighter_span.y - CLOSE_Y_DEADZONE)
		var tight := H / CLOSE_HEIGHT + y_excess / 0.70
		height = lerpf(height, tight, close * _duel_blend)
	return maxf(width / aspect, height) / aperture


func _track(low: Vector3, high: Vector3, rise: float, fall: float, count: int, dt: float) -> void:
	var group := count > 1
	if count != 2:
		rise = 0.0
		fall = 0.0
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * 0.5))
	var span := high - low
	var distance := _framing_distance(span, count, aperture, aspect)
	var close_up := minf(min_distance, H / (CLOSE_HEIGHT * aperture))
	var nearest := _nearest(aperture)
	if _duel:
		# Only a close pair goes nearer than the usual shot.
		var near := 1.0 - smoothstep(CLOSE_NEAR, CLOSE_FAR, _fighter_span.x)
		nearest = lerpf(nearest, close_up, near * _duel_blend)
	# The nearest goal of the zoom spring. The lens itself stays behind `nearest`.
	var goal_floor := nearest
	if not _finalists.is_empty():
		# The end shot is the close shot of the game (4RphqKqOZOE 72.4 s: the
		# winner 40-42% of the picture height).
		goal_floor = minf(nearest, close_up)
		if count == 1:
			distance = close_up
	# Open from the last grounded composition. During a jump from below a
	# platform the vertical span initially shrinks even as the belt climbs.
	if maxf(rise, fall) <= 0.0:
		_deepest_drop = 0.0
		_takeoff_distance = clampf(minf(distance, _center.z), nearest, max_distance)
		_takeoff_span = span.y
	else:
		# Recover the extra drop clearance as the low belt rebounds.
		_deepest_drop = maxf(_deepest_drop, fall)
		var clearance := minf(0.8 * _deepest_drop, H) - 1.4 * (_deepest_drop - fall)
		# The lens opens 1.4 m for each metre of a jump, from the first airborne
		# frame (rACwTMDssIE 214.25-214.95 s: scale 0.982 four frames after
		# takeoff, 0.656 at the widest). A pair of full rigs in duel range opens
		# only for the height the jump puts between the two: a jump up to a
		# partner on a higher deck brings the pair together.
		var opening := maxf(1.4 * rise, clearance)
		if _duel:
			opening = lerpf(opening, 1.4 * minf(rise, maxf(0.0, span.y - _takeoff_span)), _duel_blend)
		distance = maxf(distance, _takeoff_distance + opening)
	# Feed visibility pressure into the spring goal before integration so the
	# spring itself handles almost all framing changes without post-clamp snaps.
	var req_hard := 0.0
	if (_brawl or _guard) and _safe_low.is_finite():
		var safe_span := _safe_high - _safe_low
		var vertical := 1.0 - _top_margin - BOTTOM_MARGIN_LIVE
		var width_frac := 1.0 - 2.0 * SIDE_MARGIN_LIVE
		req_hard = maxf(safe_span.x / (width_frac * aspect), safe_span.y / vertical) / aperture
		if _duel and not _brawl and _initialized and _launch_blend < 1.0:
			var opt_y := _center.y + v_offset
			var req_top := (_safe_high.y - opt_y) / ((0.5 - _top_margin) * aperture)
			var req_bot := (opt_y - _safe_low.y) / ((0.5 - BOTTOM_MARGIN_LIVE) * aperture)
			var z_vert := minf(max_distance, maxf(req_hard, maxf(req_top, req_bot)))
			req_hard = lerpf(z_vert, req_hard, _launch_blend)
		var live_weight := 1.0 if _brawl else _duel_blend
		distance = maxf(distance, req_hard * (1.0 + 0.04 * live_weight))
	var kick := launch_kick()
	if kick > 0.0 and _duel and not _brawl:
		distance = maxf(distance, _kick_base * exp(kick))
	distance = clampf(distance, goal_floor, max_distance)

	var mid := (low + high) * 0.5
	if not _focus.is_finite() and _initialized:
		# Retain the opening's eye line within the range of a standing guard.
		var opening := smoothstep(0.04 * H, 0.23 * H, _center.y - mid.y)
		_headroom = lerpf(0.02 * H, 0.23 * H, opening)
	var lift := _headroom - (0.5 - LIFT_WEIGHT) * rise
	if group:
		# Offset the optical centre by 5% for ten points more room above
		# the upper belt than below the lower one. Keep jump lift anchored
		# to takeoff depth in live duels so vertical crest lags naturally.
		var lift_depth := lerpf(distance, minf(distance, _takeoff_distance), _duel_blend) if _duel else distance
		var group_lift := lift_depth * aperture * 0.05
		if _duel:
			group_lift -= (0.5 - LIFT_WEIGHT) * rise * _duel_blend
		lift = lerpf(lift, group_lift, _padding)
	# Leave the branch in view during a drop instead of chasing the
	# falling belt down to the floor.
	lift += 0.61 * minf(fall, 1.6 * H)
	var aim := Vector2(
			_pan_goal(mid.x, span.x, distance * aperture * aspect * 0.5, group),
			mid.y + lift)
	if not _finalists.is_empty():
		# The winner is in the middle of the picture from side to side, the
		# soles 74% of the way down (4RphqKqOZOE 72.4 s).
		aim = Vector2(mid.x - h_offset, mid.y + WINNER_LIFT - v_offset)
	if _sink > 0.0:
		# The middle of the picture is v_offset from the camera. A shot that
		# is already under the limit stays where it is.
		var deepest := minf(aim.y, _ground - PIT_VIEW - v_offset)
		aim.y = _soft_min_bound(aim.y - _sink, deepest, minf(PIT_CUSHION, aim.y - deepest))
	# A KO or a return recomposes the shot for the fighters in play. Carry the
	# difference over and ease it out, so the picture never jumps or waits.
	var composed := Vector3(aim.x, aim.y, distance)
	var running := _initialized and _focus.is_finite()
	_opening = _opening.move_toward(Vector3.ZERO, OPEN_SPEED * dt)
	if _announced:
		# A place of return takes the shot over, also from a KO reframe that
		# is in progress. The shot goes there at once, so that it is at rest
		# when the fighter comes.
		_announced = false
		_recast = false
		_release = 0.0
		_opening = _goal - composed if running else Vector3.ZERO
	elif _recast:
		_recast = false
		if running:
			_release_offset = _goal - composed - _opening
			_release = CAST_EASE
	var carried := _opening
	if _release > 0.0:
		carried += _release_offset * smoothstep(0.0, CAST_EASE, _release)
	aim += Vector2(carried.x, carried.y)
	distance += carried.z
	_goal = Vector3(aim.x, aim.y, distance)

	var pan_slop := PAN_SLOP
	var lift_slop := LIFT_SLOP
	var zoom_slop := 0.0
	if _brawl:
		pan_slop += BRAWL_PAN_SLOP_ADD
		lift_slop += BRAWL_LIFT_SLOP_ADD
		zoom_slop = BRAWL_ZOOM_SLOP
	elif _duel:
		var close := 1.0 - smoothstep(CLOSE_NEAR, CLOSE_FAR, _fighter_span.x)
		pan_slop += DUEL_PAN_SLOP_ADD * _duel_blend
		lift_slop += DUEL_LIFT_SLOP_ADD * _duel_blend
		zoom_slop = lerpf(DUEL_ZOOM_SLOP_MID, DUEL_ZOOM_SLOP_CLOSE, close) * _duel_blend

	# Keep tiny reversals inside a moving dead zone, independent of spring lag.
	if not _focus.is_finite():
		_focus = aim
	else:
		_focus.x = clampf(_focus.x, aim.x - pan_slop, aim.x + pan_slop)
		_focus.y = clampf(_focus.y, aim.y - lift_slop, aim.y + lift_slop)
	if not is_finite(_zoom_focus) or not _initialized:
		_zoom_focus = distance
	elif zoom_slop > 0.0:
		var z_band := _zoom_focus * zoom_slop
		_zoom_focus = clampf(_zoom_focus, distance - z_band, distance + z_band)
	else:
		_zoom_focus = distance
	if not _initialized:
		_center = Vector3(aim.x, aim.y, distance)
		_takeoff_distance = distance
		_initialized = true
		return
	# Keep tracking the belts during the ready pose so the springs can
	# start from the authored shot with current targets and zero velocity.
	if hold_opening and group and objectives.is_empty():
		return

	var pan_speed := HALF_STEP / maxf(pan_half_life, 0.0001)
	var lift_speed := pan_speed * LIFT_OMEGA / PAN_OMEGA
	var zoom_speed := HALF_STEP / maxf(zoom_half_life, 0.0001)
	var closing := _zoom_focus < _center.z
	if _brawl:
		pan_speed = BRAWL_PAN_OMEGA
		lift_speed = BRAWL_LIFT_OMEGA
		zoom_speed = BRAWL_IN_OMEGA if closing else BRAWL_OUT_OMEGA
	elif _duel:
		pan_speed = lerpf(pan_speed, DUEL_PAN_OMEGA, _duel_blend)
		if closing:
			var air := maxf(rise, fall) > 0.0
			var study_in := zoom_speed * ((AIR_RECOVERY_OMEGA if air else IN_OMEGA) / OUT_OMEGA)
			zoom_speed = lerpf(study_in, DUEL_AIR_IN_OMEGA if air else DUEL_IN_OMEGA, _duel_blend)
		else:
			var duel_out := lerpf(zoom_speed, zoom_speed if rise > 0.0 else DUEL_OUT_OMEGA, _duel_blend)
			var urgency := smoothstep(0.90, 1.15, req_hard / maxf(_center.z, 0.1))
			zoom_speed = lerpf(duel_out, DUEL_URGENT_OUT_OMEGA, urgency * _duel_blend)
			if _kick_age < LAUNCH_KICK_HOLD:
				zoom_speed = maxf(zoom_speed, DUEL_KICK_OUT_OMEGA)
	elif closing:
		# Follow the descending belt through the jump's measured late
		# crest. Grounded convergence uses the slower 3P cadence.
		zoom_speed *= (AIR_RECOVERY_OMEGA if maxf(rise, fall) > 0 else IN_OMEGA) / OUT_OMEGA
	_spring(Vector3.AXIS_X, _focus.x, pan_speed, dt)
	_spring(Vector3.AXIS_Y, _focus.y, lift_speed, dt)
	# Only stop the spring at the zoom floor. A shot already closer than the
	# floor (duel framing just ended, or an authored opening) springs out to it.
	var floored := _center.z >= nearest
	_spring(Vector3.AXIS_Z, _zoom_focus, zoom_speed, dt)
	if (floored and _center.z < nearest) or _center.z > max_distance:
		_center.z = clampf(_center.z, nearest, max_distance)
		_velocity.z = 0.0


## The nearest the lens goes. The end shot of a match opens the way to the
## close shot over the time the visibility limit takes to let go.
func _nearest(aperture: float) -> float:
	return lerpf(min_distance, minf(min_distance, H / (CLOSE_HEIGHT * aperture)), smoothstep(0.0, 1.0, _close))


func _pan_goal(mid: float, span: float, half_view: float, group: bool) -> float:
	var stage := get_parent() as Node3D
	var edge := _stage_half_width()
	if edge <= 0.0:
		return mid
	# Anchor the remaining 4.6% to the stage for groups. Keep authored
	# optical offsets inside the clamp without cancelling them at spawn.
	var origin := stage.global_position.x
	var pan := (mid - origin) * (2.0 * PAN_WEIGHT if group else 1.0) + h_offset
	# The study observes a hold and slight drift, but no world boundary.
	# Use the stage's safety extent as a proxy. Ease the cap by up to 3%
	# of the half-view as the outer belt approaches the last 7%.
	var outer := absf(mid - origin) + 0.5 * span
	var relief := clampf(outer - edge + 0.07 * half_view, 0.0, 0.07 * half_view)
	var limit := maxf(0.0, edge - 0.74 * half_view + 0.375 * relief)
	return origin + clampf(pan, -limit, limit) - h_offset


## Exact critically damped response to a goal held for dt seconds.
func _spring(axis: int, goal: float, omega: float, dt: float) -> void:
	var d := _center[axis] - goal
	var u := (_velocity[axis] + omega * d) * dt
	var decay := exp(-omega * dt)
	_center[axis] = goal + (d + u) * decay
	_velocity[axis] = (_velocity[axis] - omega * u) * decay
