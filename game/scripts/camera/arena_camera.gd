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

# camera_impact_shake, 720p. Peak vector displacement, relative axis
# amplitudes, frequency and decay. Wall contacts share the slam response.
const DEFAULT_STRENGTH := 0.0042
const SHAKE_SPEC := {
	&"light": {"peak": 0.48, "axes": Vector2(1, 0.32), "hz": 5.0, "decay": 12.0},
	&"heavy": {"peak": 0.53, "axes": Vector2(0.67, 1), "hz": 10.0, "decay": 14.0},
	&"pot": {"peak": 0.95, "axes": Vector2(0.55, 1), "hz": 10.0, "decay": 11.0},
	&"slam": {"peak": 0.60, "axes": Vector2(0.77, 1), "hz": 10.0, "decay": 12.0},
	&"ko": {"peak": 0.20, "axes": Vector2(0.60, 1), "hz": 7.5, "decay": 13.0},
}
const KO_SECONDS := 1.0
# A duel eases out across the one-second mark, so the shot is back on the
# survivor 1.75 s after the hit (ragdoll_physics_test). 3P and 4P shots cross
# more of the stage and need the full hold to stay within the step limit.
const KO_SECONDS_DUEL := 0.85
const KO_ZOOM_SECONDS := 90.0 / 60.0
const WINNER_HOLD := 30.0 / 60.0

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
# fill 81-86% of the width, and a stacked 2P pair keeps about 1.6 H of headroom.
const BRAWL_FILL := 0.84
const STACKED_PAD := 1.6 * H
# Share of the tracking zoom speed left while the KO lens is moving, so the
# two never stack into one lurch.
const KO_TRACKING := 0.45
# Fastest zoom-in of a KO shot, in ln per second. Reference's 4P push-in
# p99 is 0.94 and its KO punch-in peaks at 1.03, so only a snap is limited: a
# released visibility barrier must not drop the lens back onto its spring.
const CLOSE_RATE := 1.1
# A KO'd body eases out of the composition once its one-second focus ends.
const KO_RELEASE := 0.30
# How far past the side planes a live body still leads the visibility box.
const LIVE_REACH := 3.0
# On a KO that lead, and the limbs beyond it, ease back to the planes.
const KO_REACH_FADE := 0.6
const LIMB_REACH := 1.5
# Its visibility box takes longer: it can shrink by the width of the stage.
const KO_BOX_RELEASE := 0.45

class Arrival:
	var point: Vector3
	var drop := 0.0
	var age := 0.0
	var landing := false # The fighter is back and dropping onto the mark.

class Subject:
	var floor_y: float
	var health: int
	var speed_x := 0.0
	var ko_left := 0.0
	var launched := false
	# Framing points this tick: pelvis, and the rig's padded silhouette.
	var belt := Vector3.ZERO
	var bottom := Vector2.ZERO
	var top := Vector2.ZERO
	var boxed := false


@export var min_distance := 5.60 * H
@export var max_distance := 14.3 * H
@export_range(0.0, 0.4) var side_margin := 0.15
@export_range(0.0, 0.4) var vertical_margin := 0.16
@export var zoom_half_life := HALF_STEP / OUT_OMEGA
@export var pan_half_life := HALF_STEP / PAN_OMEGA
# Retain the legacy strength control in metres as a gain on the calibrated kick.
@export var shake_strength := DEFAULT_STRENGTH

var objectives: Array[Node3D] = []
var hold_opening := false
var winner_zoom := 1.0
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
# Weight of the visibility limit on behalf of a returning fighter.
var _arrival_blend := 0.0
var _expected: Dictionary[int, Arrival] = {}
var _safe_low := Vector2.INF
var _safe_high := -Vector2.INF
var _top_margin := .06
var _duel := false
var _duel_blend := 0.0
var _launch_blend := 0.0
var _brawl := false
var _fighter_span := Vector3.ZERO
# Height between the decks a live 2P pair stands on. Jumps do not change it.
var _deck_span := 0.0
var _initialized := false
var _center := Vector3.ZERO
var _velocity := Vector3.ZERO
var _focus := Vector2.INF
var _zoom_focus := INF
var _headroom := 0.23 * H
var _takeoff_distance := 0.0
var _deepest_drop := 0.0
var _padding := 1.0
var _tier: StringName
var _ko_elapsed := KO_ZOOM_SECONDS
# Lens value and tracked depth when the current KO zoom began.
var _ko_from := 1.0
var _ko_base := 0.0
# Depth of the previous picture while the zoom-in limit applies, else 0.
var _closing_from := 0.0
var _age := 0.0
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
# Last composed picture without shake.
var _shown := Vector3.INF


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
		_closing_from = 0.0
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
	hold_opening = false
	_safe_low = Vector2.INF
	_duel = false
	_duel_blend = 0.0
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
	_deepest_drop = 0.0
	_initialized = true
	_padding = 1.0
	_tier = &""
	_ko_elapsed = KO_ZOOM_SECONDS
	winner_zoom = 1.0
	_age = 0.0
	_kick_age = INF
	_barrier_dz = 0.0
	_barrier_dv = 0.0
	_barrier_latched = false
	_opening_capped = false
	_dropping = false
	_closing_from = 0.0
	_shown = Vector3.INF
	for fighter in _subjects.keys():
		_unwatch(fighter)
	global_position = center
	reset_physics_interpolation()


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


func shake(knockout := false) -> void:
	shake_tier(&"ko" if knockout else &"heavy")


func shake_tier(tier: StringName) -> void:
	if tier == &"wall_slam":
		tier = &"slam"
	if not SHAKE_SPEC.has(tier):
		return
	# A shatter or slam can also deal damage on the same or a later tick.
	# Never let a weaker kick (or a repeat of the same one) cut a live shake.
	if _tier != &"" and tier != &"ko":
		if _tier == &"ko" and _age == 0.0:
			return
		var live: float = SHAKE_SPEC[_tier].peak * exp(-SHAKE_SPEC[_tier].decay * _age)
		if live >= SHAKE_SPEC[tier].peak or (tier == _tier and _age < 0.1):
			return
	_tier = tier
	_age = 0.0


func _shake_offset(dt: float, depth: float) -> Vector3:
	if _tier == &"":
		return Vector3.ZERO
	_age += dt
	if _age >= 0.6:
		_tier = &""
		return Vector3.ZERO
	var spec: Dictionary = SHAKE_SPEC[_tier]
	var phase: float = TAU * spec.hz * _age
	var wave: Vector2 = Vector2(sin(phase), sin(phase + 0.7)) * spec.axes
	var envelope := smoothstep(0, 0.025, _age) * exp(-spec.decay * _age)
	# Normalize the damped first lobe, then cap the combined axes even
	# when an old scene overrides shake_strength.
	var gain := maxf(shake_strength, 0.0) / DEFAULT_STRENGTH
	var pixels := (wave * envelope * 1.65 * gain).limit_length() * float(spec.peak)
	return Vector3(pixels.x, pixels.y, 0) * depth * (2 * tan(deg_to_rad(fov / 2)) / 720)


func _unwatch(fighter) -> void:
	if is_instance_valid(fighter):
		fighter.impact.disconnect(_impact.bind(fighter))
		if fighter.has_signal(&"combat_cue"):
			fighter.combat_cue.disconnect(_cue)
	_subjects.erase(fighter)


func _impact(knockout: bool, fighter: Node3D) -> void:
	var subject := _subjects[fighter]
	var damage: int = subject.health - fighter.health
	subject.health = fighter.health
	if knockout:
		subject.ko_left = _ko_focus()
		# A second KO continues from the lens on screen instead of snapping it.
		_ko_from = _ko_zoom()
		# While pulled back, rebase at the depth on screen if tracking has since
		# widened past the first KO's pull-back.
		_ko_base = _center.z if _ko_from >= 1.0 else maxf(_ko_base, _center.z * _ko_from)
		_ko_elapsed = 0.0
		# The zoom-in limit holds from the picture before the KO.
		if _shown.is_finite():
			_closing_from = _shown.z
		hold_opening = false
		shake(true)
	else:
		shake_tier(&"light" if damage > 0 and damage <= 8 else &"heavy")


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


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind in [&"slam", &"wall_slam"]:
		shake_tier(kind)


# There is no fighter wall-contact signal. Confirm an abrupt horizontal
# stop against a solid wall before adding a camera-only slam.
func _wall_contact(fighter: Node3D, subject: Subject) -> void:
	if not fighter.pelvis is RigidBody3D or &"knocked_down" not in fighter:
		return
	var incoming := subject.speed_x
	subject.speed_x = fighter.pelvis.linear_velocity.x
	# The fighter emits its own wall_slam cue for fast contacts.
	if &"_wall_slammed" in fighter and fighter._wall_slammed:
		return
	if not fighter.knocked_down or absf(incoming) < 5 or subject.speed_x / incoming > 0.25:
		return
	var belt: Vector3 = fighter.pelvis.global_position
	var probe := Vector3.RIGHT * signf(incoming) * H * 0.4
	var ray := PhysicsRayQueryParameters3D.create(belt, belt + probe, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and absf(hit.normal.x) > 0.8:
		shake_tier(&"slam")


# camera_slowmo_timing: no in-round simulation retiming. The flash is
# F8, the peak F20. Let the lens open on the bounce, then hand back to
# ordinary tracking before the one-second focus expires.
func _ko_zoom() -> float:
	var tick := _ko_elapsed * 60.0
	if tick < 12.0:
		return lerpf(_ko_from, 1.148, smoothstep(0.0, 12.0, tick))
	if tick < 52.0:
		return lerpf(1.148, 0.768, smoothstep(12.0, 52.0, tick))
	return lerpf(0.768, 1.0, smoothstep(52.0, 90.0, tick))


# The measured 0.768 pull-back is reference's whole zoom-out, so tracking that
# also widens after the KO counts towards it instead of adding to it.
func _ko_depth() -> float:
	var zoom := _ko_zoom()
	if zoom >= 1.0:
		return _center.z / zoom
	return maxf(_center.z, minf(_center.z, _ko_base) / zoom)


# Seconds a KO'd body stays part of the shot, easing included.
func _ko_focus() -> float:
	return (KO_SECONDS_DUEL if _subjects.size() == 2 else KO_SECONDS) + KO_BOX_RELEASE


func hold_winner() -> void:
	winner_zoom = 1.20
	hold_opening = false
	# Punch in from the picture on screen (including visibility corrections).
	# The tracking floor (min_distance) does not apply to this presentation
	# shot: pan to keep the live fighters framed, and widen only when they
	# cannot fit, never beyond the picture already shown.
	var shown := global_position
	var depth := shown.z / winner_zoom
	if not _safe_low.is_finite():
		global_position.z = depth
		reset_physics_interpolation()
		return
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * .5))
	var span := _safe_high - _safe_low
	var width_frac := 1.0 - 2.0 * SIDE_MARGIN_LIVE
	var vertical := 1.0 - _top_margin - BOTTOM_MARGIN_LIVE
	var needed := maxf(span.x / (width_frac * aspect), span.y / vertical) / aperture
	depth = minf(shown.z, maxf(depth, needed))
	var height := depth * aperture
	var room := Vector2(
			maxf(0.0, (height * aspect * width_frac - span.x) * .5),
			maxf(0.0, (height * vertical - span.y) * .5))
	var mid := (_safe_low + _safe_high) * .5
	mid.y += (_top_margin - BOTTOM_MARGIN_LIVE) * height * .5
	global_position = Vector3(
			clampf(shown.x + h_offset, mid.x - room.x, mid.x + room.x) - h_offset,
			clampf(shown.y + v_offset, mid.y - room.y, mid.y + room.y) - v_offset,
			depth)
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if winner_zoom > 1.0:
		return
	var fighters := _fighters if not _fighters.is_empty() else get_tree().get_nodes_in_group(&"ragdoll_fighters")
	for fighter in _subjects.keys():
		if not is_instance_valid(fighter) or not fighter.is_inside_tree() or not fighters.has(fighter):
			_unwatch(fighter)

	var low := Vector3.INF
	var high := -Vector3.INF
	var rise := 0.0
	var fall := 0.0
	var live := 0
	var rigs := 0
	var seat_rigs := 0
	var launched := false
	var framed: Array[Subject] = []
	var edge := _stage_half_width()
	var origin := (get_parent() as Node3D).global_position.x if edge > 0.0 else 0.0
	var reach := edge if edge > 0.0 else INF
	var pit := _stage_floor_limit()
	_safe_low = Vector2.INF
	_safe_high = -Vector2.INF
	_top_margin = .06
	_kick_age += dt
	for fighter in fighters:
		if not is_instance_valid(fighter) or not fighter.is_inside_tree():
			continue
		var belt: Vector3 = fighter.pelvis.global_position
		if not _subjects.has(fighter):
			fighter.impact.connect(_impact.bind(fighter))
			if fighter.has_signal(&"combat_cue"):
				fighter.combat_cue.connect(_cue)
			_subjects[fighter] = Subject.new()
			_subjects[fighter].floor_y = belt.y
		var subject := _subjects[fighter]
		subject.health = fighter.health
		if &"bodies" in fighter:
			seat_rigs += 1
		if fighter.health <= 0 and subject.ko_left < 0.000001:
			continue
		subject.ko_left = maxf(0, subject.ko_left - dt)
		_wall_contact(fighter, subject)
		if _launch_edge(fighter, subject) and fighters.size() == 2:
			_start_launch_kick()
		live += 1
		if &"grounded" in fighter and fighter.grounded:
			subject.floor_y = belt.y
		rise = maxf(rise, belt.y - subject.floor_y)
		fall = maxf(fall, subject.floor_y - belt.y)
		# A ring-out is over at the kill planes. Never chase a body past them.
		# A live one still counts at full width for the zoom: _pan_goal already
		# holds the pan, and its visibility box stops LIVE_REACH past the plane.
		var out: bool = fighter.health <= 0
		var lead := 1.0
		if out:
			lead -= smoothstep(0.0, KO_REACH_FADE, _ko_focus() - subject.ko_left)
		var led := reach + LIVE_REACH * lead
		var inside := Vector3(clampf(belt.x, origin - led, origin + led), maxf(belt.y, pit), belt.z)
		var past := Vector2(belt.x - inside.x, belt.y - inside.y)
		if out:
			belt.x = inside.x
		belt.y = inside.y
		subject.belt = belt
		subject.boxed = false
		framed.append(subject)
		if fighters.size() >= 3 or &"bodies" in fighter:
			# Simple subjects supply only their belt. For a full rig, also
			# protect the soles and the overhead marker below the HUD strip.
			var bottom := Vector2(fighter.pelvis.global_position.x, fighter.pelvis.global_position.y)
			var top := bottom
			if &"bodies" in fighter:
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
			bottom -= past
			top -= past
			if out:
				var limb := LIMB_REACH * lead
				var side := led + 0.42 + limb
				bottom = Vector2(clampf(bottom.x, origin - side, origin + side), maxf(bottom.y, pit - 0.78 - limb))
				top = Vector2(clampf(top.x, origin - side, origin + side), maxf(top.y, pit - limb))
			subject.bottom = bottom
			subject.top = top
			subject.boxed = true

	# Survivors first, then the KO'd bodies, which shrink into the survivors'
	# box before their focus expires so nothing leaves the shot in one tick.
	for subject in framed:
		if subject.health > 0:
			low = low.min(subject.belt)
			high = high.max(subject.belt)
			if subject.boxed:
				_safe_low = _safe_low.min(subject.bottom)
				_safe_high = _safe_high.max(subject.top)
	var alive_low := low
	var alive_high := high
	var alive_safe_low := _safe_low
	var alive_safe_high := _safe_high
	# With nobody standing, bodies ease out to the middle of the present shot
	# and a returning fighter opens it from there.
	var middle := Vector3(_center.x, _center.y, 0)
	var safe_middle := Vector2(global_position.x + h_offset, global_position.y + v_offset)
	if not alive_low.is_finite():
		alive_low = middle
		alive_high = middle
	if not alive_safe_low.is_finite():
		alive_safe_low = safe_middle
		alive_safe_high = safe_middle
	for subject in framed:
		if subject.health > 0:
			continue
		var hold := smoothstep(KO_BOX_RELEASE - KO_RELEASE, KO_BOX_RELEASE, subject.ko_left)
		var box_hold := smoothstep(0.0, KO_BOX_RELEASE, subject.ko_left)
		var belt := subject.belt
		if alive_low.is_finite():
			belt = belt.clamp(alive_low, alive_high).lerp(belt, hold)
		low = low.min(belt)
		high = high.max(belt)
		if subject.boxed:
			var bottom := subject.bottom
			var top := subject.top
			if alive_safe_low.is_finite():
				bottom = bottom.clamp(alive_safe_low, alive_safe_high).lerp(bottom, box_hold)
				top = top.clamp(alive_safe_low, alive_safe_high).lerp(top, box_hold)
			_safe_low = _safe_low.min(bottom)
			_safe_high = _safe_high.max(top)
	var expecting := 0.0
	_arrival_blend = 0.0
	for seat: int in _expected.keys():
		var arrival := _expected[seat]
		arrival.age += dt
		var share := smoothstep(0.0, 1.0, arrival.age / EXPECT_SECONDS)
		if arrival.landing:
			share = 1.0 - smoothstep(LANDING_HOLD, LANDING_HOLD + LANDING_FADE, arrival.age)
			if share <= 0.0:
				_expected.erase(seat)
				continue
		else:
			expecting = maxf(expecting, share)
			live += 1
		_arrival_blend = maxf(_arrival_blend, share)
		var belt := arrival.point + Vector3.UP * 0.45 * H
		var bottom := Vector2(belt.x - 0.42, belt.y - 0.78)
		var top := Vector2(belt.x + 0.42, belt.y + arrival.drop + 0.55 * H)
		if not low.is_finite():
			low = middle
			high = middle
		if not _safe_low.is_finite():
			_safe_low = safe_middle
			_safe_high = safe_middle
		low = low.lerp(low.min(belt), share)
		high = high.lerp(high.max(belt), share)
		_safe_low = _safe_low.lerp(_safe_low.min(bottom), share)
		_safe_high = _safe_high.lerp(_safe_high.max(top), share)

	# Keep the wide opening on its calibrated spring. Smoothly blend duel
	# framing below 4.1 H and protect launches cleanly through landing.
	_fighter_span = high - low
	_deck_span = 0.0
	if fighters.size() == 2 and rigs == 2:
		_deck_span = absf(framed[0].floor_y - framed[1].floor_y)
	_dropping = fighters.size() == 2 and fall > 0.0
	if dt <= 0.0:
		_launch_blend = 1.0 if launched else 0.0
	else:
		_launch_blend = move_toward(_launch_blend, 1.0 if launched else 0.0,
				dt / (LAUNCH_RAMP_IN if launched else LAUNCH_RAMP_OUT))
	# A KO'd seat waiting to respawn still belongs to the 3P/4P shot.
	_brawl = fighters.size() >= 3 and seat_rigs == fighters.size() and live > 0
	if fighters.size() == 2 and expecting > 0.0 and not hold_opening and dt > 0.0:
		# Take up duel framing with the opening shot, not on the refill tick.
		var near := 1.0 - smoothstep(DUEL_BLEND_NEAR, DUEL_BLEND_FAR, _fighter_span.x)
		_duel_blend = move_toward(_duel_blend, maxf(_launch_blend, near * (1.0 if rigs == 2 else expecting)), dt / LAUNCH_RAMP_OUT)
	elif fighters.size() == 2 and rigs == 2 and not hold_opening:
		_duel_blend = maxf(_launch_blend, 1.0 - smoothstep(DUEL_BLEND_NEAR, DUEL_BLEND_FAR, _fighter_span.x))
	elif fighters.size() == 2 and rigs == 1 and not hold_opening and dt > 0.0:
		# Smoothly release duel framing after a KO expires instead of snapping.
		_duel_blend = move_toward(_duel_blend, 0.0, dt / LAUNCH_RAMP_OUT)
	else:
		_duel_blend = 0.0
	if fighters.size() != 2 or hold_opening:
		_arrival_blend = 0.0
	_duel = _duel_blend > 0.0 or _arrival_blend > 0.0
	if _brawl:
		_top_margin = TOP_MARGIN_BRAWL
	elif _duel:
		_top_margin = lerpf(TOP_MARGIN_DUEL, TOP_MARGIN_LAUNCH, _launch_blend)
	elif rigs > 0:
		_top_margin = TOP_MARGIN_BRAWL
	if live > 0:
		for objective in objectives:
			if is_instance_valid(objective) and objective.is_inside_tree():
				low = low.min(objective.global_position)
				high = high.max(objective.global_position)
				if _duel:
					# Keep a loose ball in view without counting its distance
					# from the floor as a difference in fighter elevation.
					var point := Vector2(objective.global_position.x, objective.global_position.y)
					_safe_low = _safe_low.min(point - Vector2(.25, .25))
					_safe_high = _safe_high.max(point + Vector2(.25, .25))
		_track(low, high, rise, fall, live, dt)
	if _initialized:
		if live == 0 and _shown.is_finite():
			# Everyone is out: hold the last picture until the round cut.
			global_position = _shown
			return
		# Presentation never feeds back into the spring or takeoff reference.
		_ko_elapsed = minf(KO_ZOOM_SECONDS, _ko_elapsed + dt)
		var depth := minf(max_distance, _ko_depth())
		var kick := _shake_offset(dt, depth)
		global_position = Vector3(_center.x, _center.y, depth) + kick
		var floor_z := _closing_from * exp(-CLOSE_RATE * dt)
		if fighters.size() >= 3 or _duel:
			_keep_in_view(dt, floor_z)
		elif _barrier_dz > 0.0 or _opening_capped:
			_release_barrier(dt)
		global_position.z = maxf(global_position.z, floor_z)
		# Past the KO zoom the limit stays only until the shot has caught up.
		var limited := _ko_elapsed < KO_ZOOM_SECONDS or global_position.z <= floor_z + 0.0001
		_closing_from = global_position.z if limited else 0.0
		_shown = global_position - kick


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


# Limit spring lag and the transient KO punch-in smoothly without brick-wall
# snaps. Work in the optical plane so Glade offsets count towards the margins.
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


# The room for panning counts any extra depth the zoom-in limit (floor_z) holds.
func _keep_in_view(dt: float = 1.0 / 60.0, floor_z := 0.0) -> void:
	if not _safe_low.is_finite():
		return
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * .5))
	var span := _safe_high - _safe_low
	var bottom_margin := BOTTOM_MARGIN_LIVE if (_brawl or _duel) else 0.06
	var width_frac := 1.0 - 2.0 * SIDE_MARGIN_LIVE
	var vertical := 1.0 - _top_margin - bottom_margin
	var required := maxf(span.x / (width_frac * aspect), span.y / vertical) / aperture
	var z_need := required
	# During unlaunched 2P jumps, let dolly Z smoothly absorb top/bottom edge
	# pressure before Y cushioning engages so the Y spring preserves its
	# console-calibrated +150-217 ms vertical apex lag even in close duels.
	if _duel and not _brawl and _launch_blend < 1.0:
		var opt_y := global_position.y + v_offset
		var req_top := (_safe_high.y - opt_y) / ((0.5 - _top_margin - 0.01) * aperture)
		var req_bot := (opt_y - _safe_low.y) / ((0.5 - bottom_margin - 0.01) * aperture)
		var z_vert := minf(max_distance, maxf(required, maxf(req_top, req_bot)))
		z_need = lerpf(z_vert, required, _launch_blend)
	if not _duel:
		z_need = maxf(z_need, min_distance)
	var z_cushion := maxf(0.06 * z_need, 0.35) if (_brawl or _duel) else 0.0
	var z_soft := _soft_min_bound(global_position.z, z_need, z_cushion)
	var depth := clampf(z_soft, 0.0 if _duel else min_distance, max_distance)
	# While the barrier is sprung the lens can be wider than the limit asks.
	var room_z := maxf(depth, floor_z)
	var widest := minf(max_distance, _shown.z + DROP_OPEN_SPEED * dt)
	if _duel and not _brawl and _barrier_latched:
		room_z = maxf(room_z, minf(widest, global_position.z + _barrier_dz))
	var height := room_z * aperture
	var half_width := height * aspect * (0.5 * width_frac)
	var mid := (_safe_low + _safe_high) * .5
	var room_x := maxf(0.0, half_width - span.x * .5)
	var room_y := maxf(0.0, (vertical * height - span.y) * .5)
	mid.y += (_top_margin - bottom_margin) * height * .5
	var clamped: Vector3
	if _brawl or _duel:
		clamped = Vector3(
			_soft_clamp_range(global_position.x + h_offset, mid.x - room_x, mid.x + room_x,
					0.04 * height * aspect) - h_offset,
			_soft_clamp_range(global_position.y + v_offset, mid.y - room_y, mid.y + room_y,
					0.04 * height) - v_offset,
			depth)
	else:
		clamped = Vector3(
			clampf(global_position.x + h_offset, mid.x - room_x, mid.x + room_x) - h_offset,
			clampf(global_position.y + v_offset, mid.y - room_y, mid.y + room_y) - v_offset,
			depth)
	var blend := 1.0 if (_brawl or not _duel) else maxf(_duel_blend, _arrival_blend)
	# global_position is rebuilt from the spring centre every tick, so this is
	# a static partial correction, not a filter: identical at any tick rate
	# and on the dt = 0 opening cut.
	var target := global_position.lerp(clamped, clampf(blend, 0.0, 1.0))
	if _duel and not _brawl and dt <= 0.0 and _barrier_latched:
		target.z = global_position.z + maxf(0.0, _barrier_dz)
	elif _duel and not _brawl and dt > 0.0:
		# A fast platform drop can move the visibility limit far faster than
		# reference's measured pull-out rate. While a fighter is falling (and until
		# the lag has been absorbed) spring the barrier's own dolly push. Jumps
		# and launches keep the exact limit so framing stays strict.
		var goal := target.z - global_position.z
		if _dropping:
			_barrier_latched = true
		if _barrier_latched:
			_spring_barrier(goal, lerpf(BARRIER_OMEGA, 60.0, _launch_blend), dt)
			if not _dropping and absf(_barrier_dz - goal) < 0.01 and absf(_barrier_dv) < 0.05:
				_barrier_latched = false
		else:
			_barrier_dz = goal
			_barrier_dv = 0.0
		target.z = global_position.z + maxf(0.0, _barrier_dz)
	else:
		_barrier_latched = false
		_barrier_dz = 0.0
		_barrier_dv = 0.0
	if _duel and not _brawl and (_barrier_latched or _opening_capped) and _shown.is_finite():
		_opening_capped = target.z > widest
		target.z = minf(target.z, widest)
	else:
		_opening_capped = false
	global_position = target


func _framing_distance(span: Vector3, count: int, aperture: float, aspect: float) -> float:
	var group := count > 1
	# Keep the available side clearance on cuts into an already tight
	# tracking shot. A held Glade opening always releases into full padding.
	var slope := minf(span.y * span.y / (0.7 * H), 0.35 * H)
	var cut := _initialized and not _focus.is_finite() and not hold_opening
	if cut and group and _center.z > min_distance and not is_equal_approx(_center.z, min_distance):
		var room := _center.z * aperture * aspect * (1 - 2 * side_margin)
		_padding = clampf((room - span.x - slope) / (1.15 * H), 0, 1)
	# Reclaim padding as a tight pair closes.
	if group:
		_padding = maxf(_padding, 1.0 - smoothstep(3 * H, 4.1 * H, span.x))
	var pad_x := 1.15 * H * _padding if group else 0.65 * H
	var pad_y := (1.45 + _padding) * H if group else 1.85 * H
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
		pad_y = lerpf(pad_y, minf(pad_y, STACKED_PAD), smoothstep(0.6 * H, 1.6 * H, _deck_span))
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
	var nearest := minf(min_distance, H / (CLOSE_HEIGHT * aperture)) if _duel else min_distance
	# Open from the last grounded composition. During a jump from below a
	# platform the vertical span initially shrinks even as the belt climbs.
	if maxf(rise, fall) <= 0.0:
		_deepest_drop = 0.0
		_takeoff_distance = clampf(minf(distance, _center.z), nearest, max_distance)
	else:
		# Recover the extra drop clearance as the low belt rebounds.
		_deepest_drop = maxf(_deepest_drop, fall)
		var clearance := minf(0.8 * _deepest_drop, H) - 1.4 * (_deepest_drop - fall)
		# A jump toward a higher deck can actually shrink the pair's
		# bounds. With both rigs present, fit that change directly.
		if not _duel:
			distance = maxf(distance, _takeoff_distance + maxf(1.4 * rise, clearance))
	# Feed visibility pressure into the spring goal before integration so the
	# spring itself handles almost all framing changes without post-clamp snaps.
	var req_hard := 0.0
	if (_brawl or _duel) and _safe_low.is_finite():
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
	distance = clampf(distance, nearest, max_distance)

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
			var duel_out := lerpf(zoom_speed, DUEL_OUT_OMEGA, _duel_blend)
			var urgency := smoothstep(0.90, 1.15, req_hard / maxf(_center.z, 0.1))
			zoom_speed = lerpf(duel_out, DUEL_URGENT_OUT_OMEGA, urgency * _duel_blend)
			if _kick_age < LAUNCH_KICK_HOLD:
				zoom_speed = maxf(zoom_speed, DUEL_KICK_OUT_OMEGA)
	elif closing:
		# Follow the descending belt through the jump's measured late
		# crest. Grounded convergence uses the slower 3P cadence.
		zoom_speed *= (AIR_RECOVERY_OMEGA if maxf(rise, fall) > 0 else IN_OMEGA) / OUT_OMEGA
	if _ko_elapsed < KO_ZOOM_SECONDS:
		zoom_speed *= KO_TRACKING
	_spring(Vector3.AXIS_X, _focus.x, pan_speed, dt)
	_spring(Vector3.AXIS_Y, _focus.y, lift_speed, dt)
	# Only stop the spring at the zoom floor. A shot already closer than the
	# floor (duel framing just ended, or an authored opening) springs out to it.
	var floored := _center.z >= nearest
	_spring(Vector3.AXIS_Z, _zoom_focus, zoom_speed, dt)
	if (floored and _center.z < nearest) or _center.z > max_distance:
		_center.z = clampf(_center.z, nearest, max_distance)
		_velocity.z = 0.0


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
