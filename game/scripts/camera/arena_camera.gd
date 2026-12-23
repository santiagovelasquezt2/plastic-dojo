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
const WINNER_HOLD := 30.0 / 60.0

class Subject:
	var floor_y: float
	var health: int
	var speed_x := 0.0
	var ko_left := 0.0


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
var _safe_low := Vector2.INF
var _safe_high := -Vector2.INF
var _top_margin := .06
var _duel := false
var _fighter_span := Vector3.ZERO
var _initialized := false
var _center := Vector3.ZERO
var _velocity := Vector3.ZERO
var _focus := Vector2.INF
var _headroom := 0.23 * H
var _takeoff_distance := 0.0
var _deepest_drop := 0.0
var _padding := 1.0
var _tier: StringName
var _ko_elapsed := KO_SECONDS
var _age := 0.0


func _ready() -> void:
	keep_aspect = KEEP_HEIGHT
	fov = 35
	global_basis = Basis.IDENTITY
	process_physics_priority = 10
	# A diagonal launch can separate the outer fighters across the full
	# width of a large arena. Allow enough dolly travel for both edges.
	var stage := get_parent() as Node3D
	if stage and &"kill_x" in stage:
		var aspect := get_viewport().get_visible_rect().size.aspect()
		max_distance = maxf(max_distance, stage.kill_x / (.88 * aspect * tan(deg_to_rad(fov * .5))))


func set_fighters(fighters: Array) -> void:
	_fighters = fighters.duplicate()


# A three- or four-seat opening can span multiple decks. Cut directly to
# their shared composition before the first draw, then use the usual springs.
func frame_opening() -> void:
	if _fighters.size() >= 3:
		_initialized = false
		_physics_process(0)
		# Outside a physics tick, unproject_position otherwise sees the
		# interpolated stage camera for one draw after the opening cut.
		if not Engine.is_in_physics_frame() and is_physics_interpolated_and_enabled():
			get_tree().physics_frame.connect(_resume_tracking.bind(physics_interpolation_mode), CONNECT_ONE_SHOT)
			physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		reset_physics_interpolation()


func _resume_tracking(previous: Node.PhysicsInterpolationMode) -> void:
	physics_interpolation_mode = previous
	reset_physics_interpolation()


## Clear all history on a round cut. Preserve authored lens offsets.
func reset_tracking(center: Vector3) -> void:
	hold_opening = false
	_safe_low = Vector2.INF
	_center = center
	_velocity = Vector3.ZERO
	_focus = Vector2.INF
	_takeoff_distance = 0.0
	_deepest_drop = 0.0
	_initialized = true
	_padding = 1.0
	_tier = &""
	_ko_elapsed = KO_SECONDS
	winner_zoom = 1.0
	_age = 0.0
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
	# A shatter or slam can also deal damage on the same physics tick.
	if _age == 0.0 and _tier != &"" and tier != &"ko":
		if _tier == &"ko" or SHAKE_SPEC[_tier].peak >= SHAKE_SPEC[tier].peak:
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
		subject.ko_left = KO_SECONDS
		_ko_elapsed = 0.0
		hold_opening = false
		shake(true)
	else:
		shake_tier(&"light" if damage > 0 and damage <= 8 else &"heavy")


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
	if tick < 12:
		return lerpf(1.0, 1.148, smoothstep(0, 12, tick))
	if tick < 52:
		return lerpf(1.148, 0.768, smoothstep(12, 52, tick))
	return lerpf(0.768, 1.0, smoothstep(52, 60, tick))


func hold_winner() -> void:
	winner_zoom = 1.20
	hold_opening = false
	global_position = Vector3(_center.x, _center.y, _center.z / winner_zoom)
	if _fighters.size() >= 3:
		_keep_in_view()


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
	var launched := false
	_safe_low = Vector2.INF
	_safe_high = -Vector2.INF
	_top_margin = .06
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
		if fighter.health <= 0 and subject.ko_left < 0.000001:
			continue
		subject.ko_left = maxf(0, subject.ko_left - dt)
		_wall_contact(fighter, subject)
		live += 1
		if &"grounded" in fighter and fighter.grounded:
			subject.floor_y = belt.y
		rise = maxf(rise, belt.y - subject.floor_y)
		fall = maxf(fall, subject.floor_y - belt.y)
		low = low.min(belt)
		high = high.max(belt)
		if fighters.size() >= 3 or &"bodies" in fighter:
			# Simple subjects supply only their belt. For a full rig, also
			# protect the soles and the overhead marker below the HUD strip.
			var bottom := Vector2(belt.x, belt.y)
			var top := bottom
			if &"bodies" in fighter:
				rigs += 1
				launched = launched or fighter.knocked_down
				_top_margin = .18
				var head: Vector3 = fighter.bodies.Head.global_position
				# A horizontal victim can lead with the head on either side.
				bottom.x = minf(bottom.x, head.x)
				bottom -= Vector2(.5, .86)
				top = top.max(Vector2(head.x, head.y)) + Vector2(.5, .55)
				if fighters.size() == 2:
					# In a tumble either boot can become the highest point.
					for part: RigidBody3D in fighter.bodies.values():
						var p := Vector2(part.global_position.x, part.global_position.y)
						bottom = bottom.min(p - Vector2(.27, .27))
						top = top.max(p + Vector2(.27, .27))
			_safe_low = _safe_low.min(bottom)
			_safe_high = _safe_high.max(top)

	# Keep the wide opening on its calibrated spring. Protect the pair
	# throughout a launch even if it carries beyond normal duel spacing.
	_fighter_span = high - low
	_duel = fighters.size() == 2 and rigs == 2 and not hold_opening and (launched or _fighter_span.x < 4.1 * H)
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
		# Presentation never feeds back into the spring or takeoff reference.
		_ko_elapsed = minf(KO_SECONDS, _ko_elapsed + dt)
		var depth := minf(max_distance, _center.z / _ko_zoom())
		global_position = Vector3(_center.x, _center.y, depth) + _shake_offset(dt, depth)
		if fighters.size() >= 3 or _duel:
			_keep_in_view()


# Limit spring lag and the transient KO punch-in to the available overscan.
# Work in the optical plane so the Glade offsets count towards the margins.
# The upper strip reserves 14% for the HUD and 4% for overhead triangle clearance.
func _keep_in_view() -> void:
	if not _safe_low.is_finite():
		return
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var aperture := 2.0 * tan(deg_to_rad(fov * .5))
	var span := _safe_high - _safe_low
	var vertical := 1.0 - _top_margin - .06
	var required := maxf(span.x / (.88 * aspect), span.y / vertical) / aperture
	var depth := clampf(maxf(required, global_position.z), 0.0 if _duel else min_distance, max_distance)
	var height := depth * aperture
	var half_width := height * aspect * .44
	var mid := (_safe_low + _safe_high) * .5
	var room_x := maxf(0, half_width - span.x * .5)
	var room_y := maxf(0, (vertical * height - span.y) * .5)
	mid.y += (_top_margin - .06) * height * .5
	global_position = Vector3(
		clampf(global_position.x + h_offset, mid.x - room_x, mid.x + room_x) - h_offset,
		clampf(global_position.y + v_offset, mid.y - room_y, mid.y + room_y) - v_offset,
		depth)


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
	var height := (span.y + pad_y) / (1.0 - 2.0 * vertical_margin)
	if _duel:
		# Only tighten when we have the full silhouettes to constrain spring lag.
		var close := 1.0 - smoothstep(3 * BODY_WIDTH, 3.75 * BODY_WIDTH, _fighter_span.x)
		var tight := H / CLOSE_HEIGHT + _fighter_span.y / (1.0 - 2.0 * vertical_margin)
		height = lerpf(height, tight, close)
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
	distance = clampf(distance, nearest, max_distance)

	var mid := (low + high) * 0.5
	if not _focus.is_finite() and _initialized:
		# Retain the opening's eye line within the range of a standing guard.
		var opening := smoothstep(0.04 * H, 0.23 * H, _center.y - mid.y)
		_headroom = lerpf(0.02 * H, 0.23 * H, opening)
	var lift := _headroom - (0.5 - LIFT_WEIGHT) * rise
	if group:
		# Offset the optical centre by 5% for ten points more room above
		# the upper belt than below the lower one.
		lift = lerpf(lift, distance * aperture * 0.05, _padding)
	# Leave the branch in view during a drop instead of chasing the
	# falling belt down to the floor.
	lift += 0.61 * minf(fall, 1.6 * H)
	var aim := Vector2(
			_pan_goal(mid.x, span.x, distance * aperture * aspect * 0.5, group),
			mid.y + lift)

	# Keep tiny reversals inside a moving dead zone, independent of spring lag.
	if not _focus.is_finite():
		_focus = aim
	else:
		_focus.x = clampf(_focus.x, aim.x - PAN_SLOP, aim.x + PAN_SLOP)
		_focus.y = clampf(_focus.y, aim.y - LIFT_SLOP, aim.y + LIFT_SLOP)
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
	var zoom_speed := HALF_STEP / maxf(zoom_half_life, 0.0001)
	if distance < _center.z:
		# Follow the descending belt through the jump's measured late
		# crest. Grounded convergence uses the slower 3P cadence.
		zoom_speed *= (AIR_RECOVERY_OMEGA if maxf(rise, fall) > 0 else IN_OMEGA) / OUT_OMEGA
	_spring(Vector3.AXIS_X, _focus.x, pan_speed, dt)
	_spring(Vector3.AXIS_Y, _focus.y, pan_speed * LIFT_OMEGA / PAN_OMEGA, dt)
	_spring(Vector3.AXIS_Z, distance, zoom_speed, dt)
	if (_center.z < nearest and _velocity.z <= 0) or _center.z > max_distance:
		_center.z = clampf(_center.z, nearest, max_distance)
		_velocity.z = 0.0


func _pan_goal(mid: float, span: float, half_view: float, group: bool) -> float:
	var stage := get_parent() as Node3D
	if not stage or &"kill_x" not in stage:
		return mid
	# Anchor the remaining 4.6% to the stage for groups. Keep authored
	# optical offsets inside the clamp without cancelling them at spawn.
	var origin := stage.global_position.x
	var pan := (mid - origin) * (2.0 * PAN_WEIGHT if group else 1.0) + h_offset
	# The study observes a hold and slight drift, but no world boundary.
	# Use the stage's safety extent as a proxy. Ease the cap by up to 3%
	# of the half-view as the outer belt approaches the last 7%.
	var edge: float = stage.kill_x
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
