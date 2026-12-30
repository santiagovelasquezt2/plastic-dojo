class_name ActiveRagdollFighter
extends Node3D
## Spawn at sole level, with identity rotation and scale. The root stays at spawn.
## Read pelvis for live position. Call set_move for continuous input, press once
## for an action. Simulation and move windows advance exclusively on physics ticks.

signal audio_cue(kind: StringName, point: Vector3)
signal prop_thrown(aim: Vector3)
signal impact(knockout: bool)
signal damaged_by(source: ActiveRagdollFighter, amount: int)
signal combat_cue(kind: StringName, point: Vector3)
signal moving_cue(kind: StringName, point: Vector3, source: Object)

const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const Combat := preload("res://scripts/physics/ground_combat.gd")
const Stick := preload("res://scripts/physics/stick_driver.gd")
const HeldLoad := preload("res://scripts/physics/held_load.gd")
const InputMapping := preload("res://scripts/input/input_actions.gd")
const H := 1.70
const PX := H / 335.0
const WORLD := 1
const PLATFORM := 2
const MOVING := 256  # Contacts.MOVING on stages with solid swinging hazards
const FIGHTER := 4
const ONE_WAY_SOLID := 512
const GROUP := &"ragdoll_fighters"

# Common ballistic arc. A stationary jump adds six anticipation ticks.
const RISE := 26.0 / 60
const FALL := 0.603
const HEIGHT := 3.55
const UP_G := 2.0 * HEIGHT / (RISE * RISE)
const DOWN_G := 2.0 * HEIGHT / (FALL * FALL)
# Share of a swing's upward speed kept by a release. A_m6GoQq-tA 105.17-105.77 s:
# let go with the body level, the head rises about 4.7 m (hips about 4 m) to the next ledge.
const SWING_LIFT := 0.35
const RUN := 4.0 * H
const WALK := 2.25 * H
const WALL_SLIDE_SPEED := 2.0 * H
const CARRY_SPEED := 3.84
const CARRY_LIFT_TICKS := 13
# bYC 14221-14229: upright 4 ticks after contact, head level with the carrier's at 12.
const SWEEP_TURN := Vector2(10, 16)
const SWEEP_LIFT := Vector2(11, 18)
const CARRY_LEAD := deg_to_rad(75)
const ARM_UPPER := 37.5 * PX
const ARM_LOWER := 63.7 * PX
const ARM_SPAN := ARM_UPPER + ARM_LOWER
const ARM_INNER := deg_to_rad(150)  # furthest a Free Pose arm rises across the body
const ARM_STOP := deg_to_rad(168)  # inside the 175 degree shoulder stop
const LOAD_READY := 23.0  # _grab_clock once the load is overhead
const LOAD_LEAD := 1.2  # rad the turning couple may lead the held body
const LOAD_TURN := 700.0  # 1/s^2, turning the held trunk
const LOAD_TURN_DAMP := 48.0
const LOAD_TURN_MAX := 260.0  # rad/s^2
const LOAD_BRACE := 460.0  # 1/s^2, waist and neck of the held body
const LOAD_BRACE_DAMP := 30.0
const LOAD_HIP := 70.0  # 1/s^2, soft: the legs still trail and swing
const LOAD_HIP_DAMP := 9.0
const AIM_RATE := 12.0  # rad/s of right-stick aim during a wind-up
# Lead upper/lower and rear upper/lower arm, world degrees, with the rim in both hands.
const POT_HOLD: Array[float] = [-76.0, -206.0, 75.0, 205.0]
const CRATE_HOLD: Array[float] = [-111.0, -196.0, 109.0, 194.0]
# rAC 01:06.0. The body folds to the floor in about four 60 Hz ticks, takes the
# pot at once and is upright again about twelve ticks after the catch.
const SCOOP_DOWN := 4.0
const SCOOP_UP := 7.0
const SCOOP_LOW := 7.0  # earliest rise, so a quick catch still folds all the way
const FLOOR_REACH := .93
const SLAM_REACH := 2.79
const SLAM_GATHER := 27
# Two-orb Slam: G 16986-17015 (gZvqGoZZ3Ys) takes 21.7 and 20 px off two
# 144 px bars, 14-15%. The one-orb wave is not seen landing, so 10 is unmeasured.
const SLAM_DAMAGE := [0, 10, 15]
const FIREFLY_DAMAGE := 16
const SLAM_TRAVEL_TICKS := 4.0
const SLIDE_DECEL := 8.81
const SLIDE_DISTANCE := 0.42
const FAST_SWEEP := 4.5
var GETUP_DWELL := .16
var GETUP_CUE := -1.0
var GETUP_SLIDE_HOLD := .15
var GETUP_BLEED := 12.5
var GETUP_ZETA := 1.0
var GETUP_TRIM := 9.0
var GETUP_CHEST := 1.0
var GETUP_RAMP := 1.5
var GETUP_PRONE_T0 := 0.82
# S 9254: the halo is already open ~9 ticks before the hips tip (9267).
var GETUP_PRONE_CUE := .17
# U 11706–11766 (qDTqTf1FLE8, 60 fps): 9.92 m/s up and a fitted 12.46 m/s²
# rise 3.94 m with the apex at 0.80 s, the ring at 1.00 s and the feet down at
# 1.65 s. One curvature covers the whole flight; at 20 m/s² the apex came at
# 0.60 s and the doll fell 0.2 s early. The vertical speed is TOSS_SPEED, with
# a lean of TOSS_LEAN (4.0 m/s sideways, down from 4.4: toss is near vertical,
# vx -0.46 m/s) so the victim lands clear of the thrower.
const TOSS_SPEED := 9.92
const TOSS_LEAN := .40
const TOSS_GRAVITY := 12.46

# 60 Hz frames: preparation, reach, recovery. See T 6592–6633, 6732–6765,
# S 27949–27977. Heavy is a rising variant of the same directional attack.
const WINDOWS := {
	&"punch": Vector3i(5, 8, 11),
	&"heavy_punch": Vector3i(6, 6, 16),
	&"kick": Vector3i(7, 4, 11),
	&"heavy_kick": Vector3i(4, 5, 11),
	&"grab": Vector3i(12, 6, 5),
	&"throw": Vector3i(20, 6, 12),
	&"firefly": Vector3i(4, 22, 12),
	&"slam": Vector3i(60, 12, 12),
	&"lightning_ball": Vector3i(24, 1, 20),
	&"meditate": Vector3i(20, 44, 24),
	&"guard": Vector3i(3, 1, 4),
	&"taunt": Vector3i(12, 24, 21),
	&"victory": Vector3i(0, 82, 0),
	&"dive": Vector3i(38, 18, 25),
}
const DASH_END := WINDOWS[&"firefly"].x + WINDOWS[&"firefly"].y
# A blow pressed during a blow waits for the end of it, as a string link does.
const BLOWS := [&"punch", &"kick", &"heavy_punch", &"heavy_kick"]
const BLOW_MEMORY := 24.0
# Rapid button mashing breaks combo chains; deliberate inputs on the combo beat
# land every 16 to 26 frames.
const MASH_GAP := 8.0
# KYnpr34hca0 f687-691 (30 fps). The shield is up again 8 frames after a light hit,
# early in the reaction. It takes WINDOWS.guard.x of them to come up.
const GUARD_RETURN := 5.0

# Spawn refill protection: a refilled fighter stays protected inside 1.5 s
# (within the 2.30 s upper bound).
# bound. It ends early once the fighter attacks. Down and get-up protection
# is unmeasured and deliberately not modelled (PLAYBOOK UNKNOWN-MEASURE).
const SPAWN_SHIELD := 1.5
# Orb share per landed strike: four hits fill the first orb and the next three
# fill the second, so 2/7 <= share < 1/3.
const HIT_CHI := 0.30
const STRIKES := [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"grab", &"throw",
	&"firefly", &"lightning_ball", &"slam", &"dive"]
var spawn_shield := 0.0

@export_enum("Left:-1", "Right:1") var facing := 1
@export_range(0, 100) var health := 100:
	set(value): health = clampi(value, 0, 100)
var taunt_charge := 0.0
@export_range(0, 5) var chi := 1:
	set(value):
		chi = clampi(value, 0, 5)
		if chi == 5:
			taunt_charge = 0

var bodies: Dictionary[StringName, RigidBody3D] = {}
var pelvis: RigidBody3D
var grounded := false
var team := -1
var action: StringName = &""
var frame := 0.0
var knocked_down := false
var holding_prop := false
var free_pose := false
var direction_track: Motion.Direction
var opening_guard := false
var pose_sticks := Vector2.ZERO
## Close-range uppercut with follow-up hand sweeps at 60 Hz frame offsets.
var juggle := false
var juggle_launch := -1
var juggle_links := PackedInt32Array([13, 21])
## Two-hand overhead press. The normal shoulder hold leaves the victim
## free to struggle or be swung into the floor.
var overhead_grab := false
var _lift_start: Array[Transform3D] = []
var _lift_time := 0.0
var _pressed_throw := false
var _banked := false
var _skip_time := 0.0
var carrying: ActiveRagdollFighter
var held_by: ActiveRagdollFighter
var grip: PinJoint3D
var held_prop: WeaponProp:
	set(prop):
		held_prop = prop
		_weapon_pause = 0
		_weapon_clock = -1

# Parent-first arrays. All anchors and offsets are in the standing bind pose.
var _parts: Array[RigidBody3D] = []
var _rest: Array[Vector3] = []
var _parents: Array[int] = []
var _anchors: Array[Vector3] = []
const SOCKET_SLACK := 0.005
var _mass := 0.0
var _visuals: Dictionary[Node3D, Transform3D] = {}
var _axis := 0.0
var _run := false
var _motion: Motion.Pose
var _gait: StringName = Motion.IDLE
var _gait_clock := 0.0
const TURN_LEG_LEAD := 3.0
const TURN_TORSO_LEAD := 5.0
# A thumb needs 30 to 100 ms to take a stick from one edge to the other or to let it
# go. On the way the stick is in the walk zone and in the centre. For this many 60 Hz
# frames after a run that still belongs to the run: he turns or stops as a runner.
const FLICK := 8.0
# rAC 7340-7349: the belt still gains speed, 2.5 to 7.4 m/s. The turn begins when the
# right shoe catches (7349, tick 7), and he is at rest at 7355 (tick 13).
const TURN_CATCH := 7.0
const TURN_REST := 13.0
var _since_run := INF
var _run_speed := 0.0
var _stick_rest := 0.0 # For how long the stick has been in the centre.
# No faster than this into the turn: a body that brakes already does not surge again.
var _turn_pace := INF
var _turning := false
var _stopping := false
var _strike: StringName
var _strike_clock := 0.0
var _strike_origin := 0.0
var _flying := false
var _kick_stall := 0.0 # Seconds a flying kick has made no headway.
var _jump_clock := -1.0
var _standing_jump := false
var _turn_from_facing := 1
var _mirror_stop := false
var _blend_from: Array[float] = []
var _blend_ticks := 0.0
var _prop_throw := false
var _guard_age := 0.0
# How long the button had been down when this guard came up. A parry is timed from the button.
var _guard_wait := 0.0
var _guard_hp := 30.0
var _diagonal_hold := false
var _grab_clock := 0.0
var _escape_meter := 0.0
var _flail_time := 0.0
var _buffered_throw := Vector3.INF
var _buffered_load: Node  # the body or item that throw was pressed for
var _scooping := false  # this grab goes for something on the floor
var _fetches := false # The stick was level or at rest, and the hand goes down for an object.
var _scoop := 0.0
var _scoop_clock := 0.0
var _held_swing := -1.0
var _swept := false # The hold has had its carried sweep.
var _swing_hit := false
var _action_tick := 0.0
var _air_take := -1
var _dive_burst := false
var _jump_take := -1
var _swing_tick := 0.0
var _throw_take := -1
var _slung := false  # two-handed pot or crate throw drawn back past the hip
var _sling_stride := 0.0  # 1 when its rear foot has to step back first
var _sling_walk := false  # thrown on the move; fixed at the start of the throw
var _carry_clock := 0.0
var _carry_base: Motion.Pose
var _weapon_clock := -1.0
var _staff_turn := false
# T 77.00-77.55 s. A turning staff rides up from the belt to the chest with
# both hands spread along it. 0 at rest, 1 in a full swing.
const STAFF_RISE := .18
const STAFF_STAND_TAU := .25
const STAFF_STAND := .13  # rAC 01:17.0: nearly straight legs with a staff in hand
var _staff_side := 1.0  # which half of a stick-turned shaft the front hand holds
var _staff_grip := 1.0
var _staff_quick := 0.0  # 1 while the shaft turns fast: no crouch, no lean
var _staff_sweep_angle := 0.0  # rad turned one way without a pause
var staff_lift := 0.0
var _staff_run := 0.0  # 1 while running or flying with the shaft in both hands
var _staff_upright := 0.0  # 1 while the run or the flight holds the trunk up
var staff_drop := 0.0  # m the shaft hangs towards the belt on the run
var _whip_turn := false
var _whip_cross := false
var _whip_plant := 0.0
var _weapon_pause := 0.0

# Measured grip-to-chain and tail-to-nose chords, in degrees every 2/60 s.
# Canonical facing is right. Keep the shaft unwrapped across the low return.
const BATON_ARC := [-62, -89, -109, -86, -76, -49, -13, 42, 81, 101, 110,
	107, 82, 45, 12, -25, -64, -98, -120, -91, -62]
const CROSS_ARC := [20, -10, -52, -85, -66, -25, 14, 45, 32, 6, -20,
	-48, -15, 35, 84, 129, 173, 222, 266, 315, 380, 427, 471, 504, 542]
const FISH_ARC := [-12, 8, 31, 56, 75, 91, 103, 108, 102, 81, 53, 29, 13,
	6, 13, 37, 62, 55, 19, -6, -20, -33, -49, -66, -79, -84, -70]
var _combo_step := 0
var _combo_buffer: StringName
var _combo_extended := false
var _landing_target: ActiveRagdollFighter
var _combo_window := 0.0
# Start, startup, active, duration. Take B begins with a kick input.
const STRING_A := [Vector4i(0,8,8,22), Vector4i(24,2,8,20), Vector4i(42,4,8,35)]
const STRING_B := [Vector4i(77,4,8,20), Vector4i(97,6,10,20), Vector4i(117,2,12,20), Vector4i(137,2,10,33)]
# 5bfIZyc1oE0 364.9-366.2 s: he runs up to 1.1 m from his rival, stops there within .21 m
# and stays for two punches. rACwTMDssIE T 6686-6700: his rival is out of reach, he closes in.
const REACH := 1.1
const FOLLOW := 2.4 # Farther away no blow out of a run ever landed.
# T 6620-6626 (at once at full speed) and 5bfIZyc1oE0 366.27-366.32 s: 3 to 6 frames after
# the last punch has launched his rival he is on his way beneath him.
const LEGS_FREE := 5.0
# T 6736-6761 and 6870-6895: the last kick is in. 25 frames later he steps off or stands.
# A step shows 3 frames after the stick has the legs.
const STEP_OFF := 22.0

enum HitTier { LIGHT, HEAVY_STAGGER, LAUNCH, SWEEP_KNOCKDOWN }
var _hit_state := -1
var _pending_pop := Vector3.ZERO
var _low_tumble := false
var _curl := false
var _hit_clock := 0.0
var _launch_speed := 0.0
var _flight := Combat.Flight.FREE
var _pop_follow := -1.0
var _recoil_start := -1.0
var _caught_on_landing := false
var _stagger_speed := 0.0
var _rise_origin := 0.0
var _slide_speed := 0.0
var _sweep_rise := false
var _roll_return := 0
var _step_into_hit := 0.0
var _roll_lean := 90.0
var _roll_lead := 0.0
var _wall_hit_pos: Vector3
var _separating := 0.0
var _getup_clip: StringName
var _getup_clock := 0.0
var _caught_sole := false
var _thrown_timer := 0.0
## Seconds since this fighter was last thrown; the VFX reads the victim's value
## through `strike_after_throw` to size the follow-up strike plume.
var thrown_age := 99.0
var strike_after_throw := false
var _throw_flight := false
var _throw_roll := false
var _throw_floor := 0.0
var _up_toss := false
var _throw_ring := false
var _sliding := false
var _wall_slammed := false
var _high_rebound := false
var _rebound_clock := 0.0
var _rebound_vx := 0.0
# Air control. A thrown fighter is helpless until the airborne recovery ring.
# At the ring the body rights itself with no input and returns reduced steering
# for a feet-first landing (U 11766–11805, H 10359–10407). That is automatic:
# the prototype base sets action_ragdoll.xml autoRecover="1" and
# recoverAirEnabled="1" (Circle/RagdollRecovery is only the manual shortcut),
# and recovery rings fire mid-air automatically with no victim input.
const RECOVER_STEER := .55
const RECOVER_MIN_HEIGHT := .55
# Voluntary airborne lean toward the steering stick, degrees (A_m6 1.83–2.47 s).
const AIR_LEAN_MAX := 24.0
const STAFF_AIR_LEAN := -10.0
# T 78.90-79.55 s: on the run the shaft rides at the belt, hands wide.
# T 79.96-80.45 s: in flight it stays across the ribs, .2 to .3 m above the belt.
const STAFF_BELT := 0.20
const STAFF_WAIST := 0.17  # T 76.0-77.07 s: at rest it lies level at the waist
const STAFF_PALM := -0.04  # palms onto the shaft's own line
const STAFF_STEEP := 0.8  # a steep shaft hardly drops, or the low hand runs out of reach
# Far enough ahead that the rear elbow never folds onto its stop.
const STAFF_RUN_AHEAD := 0.30
const AIR_LEAN_TAU := .07
var _air_recover := -1.0
var _ring_age := 0.0
# What a tumbling fighter can start in the air once the green recovery ring has
# shown, and how soon (6 ticks at 60 Hz).
const AIR_ACTS := [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"dive", &"firefly", &"grab"]
const RING_TO_ACT := 6.0
var _halo_age := -1.0 # F60 since the ring of this tumble, -1 before it
var _air_lean := 0.0
var _takeoff_side := 0.0
var _last_angles: Array[float] = []
var _last_goals: Array[Vector3] = []
var _angular: Array[float] = []
var _drives: Array[Vector3] = []
var _world_gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var _ray := PhysicsRayQueryParameters3D.new()
var _sweep_shape := CapsuleShape3D.new()
var _sweep_query := PhysicsShapeQueryParameters3D.new()
var _staff_query := PhysicsShapeQueryParameters3D.new()
var _plants := {}
var _plant_facing := 0
var _idle_x := INF
var _request: StringName
# For how many more 60 Hz frames the press waits for a busy body, and how long it has
# waited. Bots and direct callers leave no time: the move starts on this tick or never.
var _request_left := 0.0
var _request_age := 0.0
# The press that shared its tick with a jump: move, aim, hold, memory.
var _after_jump := []
var _blow_gap := INF
var _string_broken := false
var _direction := Vector3.RIGHT
var _steer := Vector3.ZERO
var _default_throw := false
var _aim := Vector3.ZERO
# Curved analog sticks from set_sticks (human seats only) and the physics
# frame they arrived on. Bots and direct set_move/press callers never set them.
var _ls := Vector2.ZERO
var _rs := Vector2.ZERO
var _guard_down := false
var _sticks_tick := -1
var _load := HeldLoad.new()
var _load_velocity := Vector3.ZERO
var _load_side := 0  # the head lies behind the facing the hold began with
var _load_struck: Dictionary[Node, float] = {}
# Filtered hand goals. Lengths are stick magnitudes.
var _arm_aim := Vector2.ZERO
var _pose_left := Vector2.ZERO
var _pose_right := Vector2.ZERO
var _dip_now := Vector2.ZERO  # eased weight and belt height, see _dip
var _dip_sticks: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # Free Pose sticks as the hips see them
var _stepped := false  # the feet are, or were left, apart by a lunge
var _step_back := 0.0  # seconds spent bringing them back
# Left-stick posture of a standing body: x leans, y stretches or crouches.
const POSTURE_TAU := 0.06
# 4FBm7 364-390 s: the belt rides on the mean height of the two hands,
# belt = min(.52, .28 + .27 * hands), in body heights (controls-truth.md 7).
const DIP_LOW := .28 * H
const DIP_HIGH := .52 * H
const DIP_FOLLOW := .27
const HANDS_LEVEL := .78 * H  # neck height of a standing fighter
const DIP_LEAN := deg_to_rad(12.0)
# 4FBm7 225.2 s: a body held low puts the holder in a lunge, soles .47 H apart.
const LUNGE := .235 * H
const STEP_BACK := 1.0  # s, tuned: the feet need about .4
const POSTURE_LEAN := deg_to_rad(30.0)
const POSTURE_CROUCH_LEAN := deg_to_rad(10.0)
const POSTURE_UP := 0.07
const POSTURE_DOWN := 0.30
# Left stick alone does not crouch or lean deeply; the deep dip belongs to
# hands driven low in Free Pose.
const POSTURE_LS := 0.4
const STANCE_SLACK := 0.06
const STANCE_HALF := 0.13  # each sole from the middle of the stance
const STANCE_MIN := 0.06  # T 76.8 s: even crossed, they are two feet, not one
const STANCE_REACH := 0.6
const POSTURE_COUNTER := -0.05
const THIGH_LENGTH := 60.2 * PX
const SHIN_LENGTH := 107.0 * PX
var _posture := Vector2.ZERO
# Struggle channels: LS x (through set_move), LS y, RS x, RS y.
const STRUGGLE_GAP := 0.10
var _struggle: Array[Stick.Latch] = [Stick.Latch.new(), Stick.Latch.new(), Stick.Latch.new(), Stick.Latch.new()]
var _struggle_age := INF
var _hold := false
var _requested_hold := false
var _held_frames := 0.0
var _taken_prop: WeaponProp
var _grab_spent := false
var _phase_started := false
var _hit: Array[Node] = []
var _landed := INF # Frame of the present blow at which it touched its first rival.
var _struck_back := false # The present blow started with a turn.
var _run_in := 0.0 # Speed at which he came into the present blow.
var _walks_in := false # He was on his way as the blow started, or the stick has moved since.
var _previous_tip := Vector3.ZERO
var _dash_tip := Vector3.ZERO
var _coast_tick := -1.0
var _dash_pause := 0.0
var _dash_chain := false
var _air_dash := false
var _dash_end := float(DASH_END)
var _dash_tumble := false
var _launch_follow := Vector3.ZERO
var _down_time := 0.0
var _rise_time := 0.0
var _jumping := false
var _flight_time := 0.0
var _drop_time := 0.0
var _ground_y := 0.0
var _on_deck := false
var _prev_pelvis_y := INF
var _deck_grace_t := 0.0
var _solid_deck: StaticBody3D
var _last_safe_pos := Vector3.INF
var _impulse_tick := -1
var _impulse_vy := 0.0
var _projectiles: Array[LightningBall] = []
var _charges := 0
var _next_pulse := 0.0


class LightningBall:
	var spent := false
	var release_offset := Vector3.ZERO
	var position: Vector3
	var velocity: Vector3
	var damage: int

	func _init(origin: Vector3, direction: Vector3, charges: int) -> void:
		position = origin
		velocity = direction * 16.43
		damage = 12 + 4 * charges


func _ready() -> void:
	add_to_group(GROUP)
	# characters_fighters selector landmarks (origin at feet, y=420).
	# Mass distribution and angular stops are simulation estimates.
	pelvis = _part("Pelvis", 0, 250, 41, 16, 3.0)
	_part("Torso", 0, 196, 69, 26, 4.0, "Pelvis", 230, 40)
	_part("Head", 0, 121, 72, 29, 2.2, "Torso", 157, 48)
	for side in [-1, 1]:
		var s := "L" if side > 0 else "R"
		var arm: int = 47 * side
		var leg: int = 19 * side
		_part("UpperArm" + s, arm, 203.5, 40, 10, 0.85, "Torso", 185, 175, 44 * side)
		_part("LowerArm" + s, 55 * side, 264.5, 85, 16, 1.0, "UpperArm" + s, 222, 148, 50 * side)
		_part("Thigh" + s, leg, 283, 64, 14, 1.65, "Pelvis", 253, 128, 16 * side)
		_part("Shin" + s, 24 * side, 366.5, 107, 14, 1.3, "Thigh" + s, 313, 140, 21 * side)
	_angular.resize(_parts.size())
	_drives.resize(_parts.size())
	_last_goals.resize(_parts.size())
	var own_bodies: Array[RID] = []
	for part in _parts:
		own_bodies.append(part.get_rid())
	_sweep_query.shape = _sweep_shape
	_sweep_query.collision_mask = FIGHTER
	_sweep_query.exclude = own_bodies
	_staff_query.collision_mask = FIGHTER
	_staff_query.exclude = own_bodies


# Jolt's iterative stop can overshoot, particularly on a loaded distal
# link. Project residual angular error around the joint pivot before sync.
class Link extends RigidBody3D:
	var proximal: Link
	var pivot: Vector3
	var limit: float
	var knee: bool
	var projected_frame := -1

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		_project(state, Engine.get_physics_frames())

	func _project(state: PhysicsDirectBodyState3D, tick: int) -> void:
		if not proximal or projected_frame == tick:
			return
		projected_frame = tick
		var parent_state := PhysicsServer3D.body_get_direct_state(proximal.get_rid())
		if not parent_state:
			return
		# Callbacks may arrive distal-first after a collision. Resolve the
		# proximal chain first so later callbacks cannot invalidate this stop.
		proximal._project(parent_state, tick)
		var pose := state.transform
		var angle := parent_state.transform.basis.x.signed_angle_to(pose.basis.x, Vector3.BACK)
		var side: int = get_parent().facing if knee else 1
		var clamped := clampf(angle * side, -limit, deg_to_rad(7.99) if knee else limit) * side
		if angle != clamped:
			var offset := pose.basis * pivot
			pose.basis = pose.basis.rotated(Vector3.BACK, clamped - angle)
			# During free flight let the joint solver close the anchor gap.
			# Translating a single link injects centre-of-mass drift.
			# Keep solving by rotation during the first compressed roll
			# too. Re-enabling translation on a loaded neck at handoff
			# can project the head through the floor after contact.
			var fighter := get_parent() as ActiveRagdollFighter
			var delta := offset - pose.basis * pivot
			# Only a sweep turns a captive fast enough to need this. A plain
			# hold and its throw keep their tuned motion.
			if fighter.held_by != null and fighter.held_by._swept and not fighter._stick_held():
				_share_spin(state, parent_state, angle - clamped)
			var near_floor := fighter.grounded and delta.y < 0.0 and pose.origin.y + delta.y < fighter._ground_y
			var spine_down := (fighter.knocked_down or (fighter._getup_clip != &"" and fighter._getup_clock < 10)) and near_floor and name in [&"Head", &"Torso"]
			if not fighter._throw_flight and not spine_down and not (fighter._throw_roll and fighter._getup_clock < 10):
				# FT-1: always enforce the angular stop/knee clamp, then guard
				# the origin shift and rotated capsule bottom tip against
				# entering a solid floor or active one-way deck.
				# Grabbed/carrying pairs follow the grip joint (throw & carry
				# poses legitimately press limbs toward the floor), so keep the
				# original unguarded correction for them.
				# A body swung on the stick has no such pose. Keep it out too,
				# and stop a joint that is still turning into its stop.
				if fighter._stick_held():
					pose.origin += _safe_shift(state, pose, delta)
					var into := state.angular_velocity.z - parent_state.angular_velocity.z
					if into * (angle - clamped) > 0:
						state.angular_velocity.z = parent_state.angular_velocity.z
				elif is_instance_valid(fighter.grip) or fighter.held_by != null or fighter.carrying != null:
					pose.origin += delta
				else:
					pose.origin += _safe_shift(state, pose, delta)
			elif knee and fighter.grounded:
				# A folded shin under a thrown body that lies down was pressed
				# through the floor. Only lift it out, without closing the joint.
				pose.origin += _safe_shift(state, pose, Vector3.ZERO)
			state.transform = pose

	# A swept captive has no floor to lean on, so a stop must not turn it. Share the
	# closing spin with the parent, and give the parent the reaction to the turn
	# the stop writes into this link. Without it that turn is an outside torque
	# and spins the whole captive.
	func _share_spin(state: PhysicsDirectBodyState3D, parent_state: PhysicsDirectBodyState3D, past: float) -> void:
		var share := inertia.z / (inertia.z + proximal.inertia.z)
		var closing: float = state.angular_velocity.z - parent_state.angular_velocity.z
		if closing * past > 0.0:
			state.angular_velocity.z -= closing * (1.0 - share)
			parent_state.angular_velocity.z += closing * share
		parent_state.angular_velocity.z += past / state.step * share

	func _safe_shift(state: PhysicsDirectBodyState3D, next_pose: Transform3D, shift: Vector3) -> Vector3:
		var space := state.get_space_state()
		if space == null:
			return shift
		var mask := collision_mask & (WORLD | PLATFORM | ONE_WAY_SOLID)
		if mask == 0:
			return shift
		var at := state.transform.origin
		var excl: Array[RID] = [get_rid()]
		for exc in get_collision_exceptions():
			if exc is CollisionObject3D:
				excl.append(exc.get_rid())
		var query := PhysicsRayQueryParameters3D.new()
		query.collision_mask = mask
		query.exclude = excl
		query.hit_back_faces = false
		var applied := shift
		if shift.length_squared() >= 1e-8:
			query.from = at
			query.to = at + shift.normalized() * (shift.length() + 0.14)
			if not space.intersect_ray(query).is_empty():
				applied = Vector3.ZERO
		var col := get_child(0) as CollisionShape3D
		if col and col.shape is CapsuleShape3D:
			var cap := col.shape as CapsuleShape3D
			var half := cap.height * 0.5
			var low_now: Vector3 = at + state.transform.basis.y * (-half if state.transform.basis.y.y >= 0.0 else half)
			var next_origin := at + applied
			var low_next: Vector3 = next_origin + next_pose.basis.y * (-half if next_pose.basis.y.y >= 0.0 else half)
			var top_y := maxf(at.y, low_now.y) + 0.12
			query.from = Vector3(low_next.x, top_y, low_next.z)
			query.to = Vector3(low_next.x, low_next.y - 0.05, low_next.z)
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and hit.normal.y > 0.55 and hit.position.y <= top_y:
				var min_y: float = hit.position.y + cap.radius * 0.25
				if low_next.y < min_y and hit.position.y <= maxf(at.y, low_now.y) + 0.08:
					applied.y += min_y - low_next.y
		return applied


func _part(id: StringName, x: int, y: float, length_px: float, radius: float, kg: float,
		parent_id: StringName = &"", pivot_y := 0, stop := 0, pivot_x := 0) -> RigidBody3D:
	var body := Link.new()
	body.name = id
	body.position = Vector3(x, 420 - y, 0) * PX
	body.mass = kg
	body.can_sleep = false
	body.continuous_cd = true
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.collision_layer = FIGHTER
	body.collision_mask = WORLD
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 1.35
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.36
	if id in [&"Head", &"Pelvis", &"Torso"]:
		body.physics_material_override.bounce = 0.28 if id == &"Head" else 0.05
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius * PX
	capsule.height = length_px * PX
	collider.shape = capsule
	body.add_child(collider)
	# Include a transverse moment for the wide shells and flared extremities.
	body.inertia = Vector3.ONE * kg * (capsule.height ** 2 / 12.0 + capsule.radius ** 2 / 4.0)
	add_child(body)
	bodies[id] = body
	_mass += kg
	_rest.append(body.position)
	_parts.append(body)
	var anchor := Vector3(pivot_x, 420 - pivot_y, 0) * PX
	_anchors.append(anchor)
	if parent_id == &"":
		_parents.append(-1)
		return body

	var parent := bodies[parent_id]
	_parents.append(_parts.find(parent))
	body.proximal = parent
	body.pivot = anchor - body.position
	body.limit = deg_to_rad(stop - 0.01)
	body.knee = id.begins_with("Shin")
	var joint := Generic6DOFJoint3D.new()
	joint.name = parent_id + "_" + id
	joint.position = anchor
	joint.node_a = NodePath("../" + parent.name)
	joint.node_b = NodePath("../" + body.name)
	for axis in ["x", "y", "z"]:
		joint.set("linear_limit_" + axis + "/enabled", true)
		joint.set("linear_limit_" + axis + "/lower_distance", 0.0)
		joint.set("linear_limit_" + axis + "/upper_distance", 0.0)
		joint.set("angular_limit_" + axis + "/enabled", true)
		var angle := deg_to_rad(stop) if axis == "z" else 0.0
		joint.set("angular_limit_" + axis + "/lower_angle", -angle)
		joint.set("angular_limit_" + axis + "/upper_angle", angle)
	add_child(joint)
	return body


## Pass a neutral, sole-origin rig. Preserve mesh pivots, nested transforms
## and authored scale, including hand and foot children of the distal shells.
func bind_visual_rig(visual_root: Node3D) -> void:
	_visuals.clear()
	for node in visual_root.find_children("*", "Node3D", true, false):
		if bodies.has(node.name):
			var bind := Transform3D(Basis.IDENTITY, _rest[_parts.find(bodies[node.name])])
			_visuals[node as Node3D] = bind.affine_inverse() * visual_root.global_transform.affine_inverse() * node.global_transform
	_sync_visuals()


func _sync_visuals() -> void:
	if _visuals.is_empty():
		return
	var poses := seated_poses()
	for node in _visuals:
		if is_instance_valid(node):
			node.global_transform = poses[_parts.find(bodies[node.name])] * _visuals[node]


## The pose to draw: one transform per part, every ball joint seated within
## SOCKET_SLACK. Jolt lets the light distal bodies leave their sockets for a few
## ticks on hard contacts; clamp visually so joints never separate. Only the drawing is
## corrected: moving the bodies changes hits, carries, wall jumps and contacts.
func seated_poses() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for part in _parts:
		poses.append(part.global_transform)
	var before := Vector3.ZERO
	var after := Vector3.ZERO
	var lows: Array[float] = []
	for i in _parts.size():
		before += poses[i].origin * _parts[i].mass
		lows.append(_low_point(i, poses[i]))
		var p := _parents[i]
		if p >= 0:
			var gap: Vector3 = poses[p] * (_anchors[i] - _rest[p]) - poses[i] * (_anchors[i] - _rest[i])
			# Close only what can be seen. A smaller gap draws as simulated.
			poses[i].origin += gap - gap.limit_length(SOCKET_SLACK)
		after += poses[i].origin * _parts[i].mass
	# Spread the correction about the centre of mass, then keep a doll on the
	# deck from being drawn into it.
	var shift := (before - after) / _mass
	var lift := 0.0
	if grounded:
		for i in _parts.size():
			lift = maxf(lift, minf(lows[i], _ground_y) - _low_point(i, poses[i]) - shift.y)
	shift.y += lift
	for i in poses.size():
		poses[i].origin += shift
	return poses


func _low_point(i: int, pose: Transform3D) -> float:
	var capsule := (_parts[i].get_child(0) as CollisionShape3D).shape as CapsuleShape3D
	return pose.origin.y - absf(pose.basis.y.y) * (capsule.height * .5 - capsule.radius) - capsule.radius


func set_move(axis: float, running := false) -> void:
	if is_instance_valid(held_by):
		var snapped := axis * _axis < -0.25
		if not _sticks_live():
			_escape_meter += 0.25 if snapped else 0.0
		# The latch catches a slow crossing that no pair of adjacent samples
		# shows. A fast one commits the latch too, so it cannot count twice.
		elif _struggle[0].update(axis) != 0 or snapped:
			if snapped:
				_struggle[0].side = 1 if axis > 0 else -1
			_shake_loose()
	_axis = clampf(axis, -1.0, 1.0)
	_run = running


func runs_toward(axis: float) -> bool:
	return _run and _axis * axis > 0


func has_melee_weapon() -> bool:
	return is_instance_valid(held_prop) and held_prop.kind in [&"staff", &"nunchaku", &"fish"]


func swing_prop(aim: Vector2, full_turn := false) -> void:
	if is_instance_valid(held_prop) and aim.length_squared() > 0.04:
		if held_prop.kind in [&"nunchaku", &"fish", &"staff"]:
			spawn_shield = 0.0
		if held_prop.kind in [&"nunchaku", &"fish"]:
			if _weapon_clock < 0:
				_weapon_clock = 0
				_whip_turn = full_turn
				_whip_cross = aim.x * facing > .55
				_whip_plant = pelvis.global_position.x
				held_prop._struck.clear()
			elif not full_turn:
				_whip_turn = false
		elif held_prop.kind == &"staff":
			if _weapon_clock < 0 or (full_turn and not _staff_turn):
				_weapon_clock = 0
				_staff_turn = full_turn
				# A stick can keep the staff turning past the stroke clock.
				# The prop decides when that continuous swing is a new pass.
				if full_turn or not held_prop._swinging:
					held_prop._struck.clear()
			elif not _staff_turn and absf(aim.x) > 0.7 and _weapon_clock < 22:
				_weapon_clock = 22
		held_prop.swing(aim)


## World XY, positive Y up. Guard latches until release_action(). For a
## platform grab, sustained meditation or a charged ball, pass hold=true.
## Punch with a captive throws. Kick swings the captive into the floor. Down + jump drops through a platform.
## Jump needs the floor or a grip. In free flight it does nothing.
## Aim a strike down in flight to dive. Taunt plays once. Victory loops on hold.
## memory: for how many 60 Hz frames the press may wait for a busy body. See _must_wait().
func press(move: StringName, aim := Vector2.ZERO, hold := false, memory := 0.0) -> void:
	if is_instance_valid(held_by):
		_escape_meter += 0.25
		return
	if move in [&"punch", &"kick"]:
		var links: bool = _air_take < 0 and action in [&"punch", &"kick"]
		if memory <= 0:
			if links and frame >= _window().x:
				_combo_buffer = move
				return
		else:
			if links and _blow_gap < MASH_GAP:
				_string_broken = true
			if links:
				_combo_buffer = &"" if _string_broken else move
			_blow_gap = 0
	if memory > 0 and _request != &"" and _request_age == 0 and not _must_wait(&"jump"):
		# Two buttons at once. The jump takes this tick and the other one the next.
		if _request == &"jump":
			_after_jump = [move, aim, hold, memory]
			return
		if move == &"jump":
			_after_jump = [_request, Vector2(_aim.x, _aim.y), _requested_hold, _request_left]
	_request = move
	_aim = Vector3(aim.x, aim.y, 0).normalized()
	_requested_hold = hold or move == &"guard"
	_request_left = memory
	_request_age = 0
	if memory > 0 and move in BLOWS and action in BLOWS:
		_request_left = maxf(memory, BLOW_MEMORY)


## The press that waits for the body, if there is one.
func waiting() -> StringName:
	return _request if _request_left > 0 and _request_age > 0 else &""


func forget_press() -> void:
	_request = &""
	_after_jump = []


# Busy with something that ends by itself. Every other refusal is final: no chi,
# nothing to throw, hanging from a deck.
func _must_wait(move: StringName) -> bool:
	if is_instance_valid(grip):
		return false
	if move == &"jump":
		return action != &"" or not grounded or (_jump_clock >= 0 and _jump_clock < 7)
	if move == &"slam" and action == &"guard" and _hold and frame >= 3:
		return false
	return action != &"" or (not grounded and move in [&"slam", &"meditate", &"taunt"])


func _keep_waiting(dt: float) -> void:
	_request_left -= dt * 60
	_request_age += dt * 60
	if _request_left <= 0:
		forget_press()


# The hands have caught something since the button went down. Do not let go of it.
func _caught_since() -> bool:
	return _request_age > 0 and (is_instance_valid(grip) or (_request == &"grab" and is_instance_valid(held_prop)))


## Update the aim of a held ball or steer during Firefly travel.
func set_aim(aim: Vector2) -> void:
	if aim.is_zero_approx():
		return
	var direction := Vector3(aim.x, aim.y, 0).normalized()
	if action in [&"lightning_ball", &"guard"] and _hold:
		_direction = direction
		if absf(direction.x) > (0.25 if action == &"guard" else 0.01):
			facing = 1 if direction.x > 0 else -1
	elif action == &"firefly":
		_steer = direction


## Human seats only: the curved left and right sticks, once per physics tick
## after set_move. Stores state only; every stick-driven behaviour stays inert
## for callers that never use it (bots, tests driving set_move or press).
## guard_down: the guard button is held. The guard then comes up again whenever the
## body is free, so a block survives the hit or the strike that took it down.
func set_sticks(ls: Vector2, rs: Vector2, guard_down := false) -> void:
	_ls = ls.limit_length()
	_rs = rs.limit_length()
	_guard_down = guard_down
	_sticks_tick = Engine.get_physics_frames()


## True when set_sticks ran on this physics frame or the one before. The
## one-frame grace covers glue that ticks after the fighter (SoloArena.tick).
func _sticks_live() -> bool:
	return _sticks_tick >= 0 and Engine.get_physics_frames() - _sticks_tick <= 1


## True when a gentle left-stick tilt shapes the standing body, not the walk.
func takes_posture() -> bool:
	return grounded and action == &"" and health > 0 and not knocked_down and not in_hitstun() \
			and not free_pose and not is_instance_valid(carrying) and not is_instance_valid(held_by) \
			and not is_instance_valid(grip) and not holding_prop \
			and not (is_instance_valid(held_prop) and held_prop.kind in [&"crate", &"clay_pot", &"gold_pot"])


func _has_staff() -> bool:
	return is_instance_valid(held_prop) and held_prop.kind == &"staff"


## The 54-tick button turn is playing. The flag alone outlives it.
func _fixed_turn() -> bool:
	return _staff_turn and _weapon_clock >= 0


## 1 while the pickup arm is the one ahead, -1 once the holder has turned round.
func _staff_near() -> float:
	return 1.0 if _right_arm_leads() == (facing < 0) else -1.0


func _staff_tick(dt: float) -> void:
	var turning := 0.0
	var quick := 0.0
	if _has_staff() and action == &"" and not _fixed_turn():
		var spin := held_prop.angular_velocity.z
		if spin * _staff_sweep_angle < 0 or absf(spin) < 3:
			_staff_sweep_angle = 0.0
		_staff_sweep_angle = clampf(_staff_sweep_angle + spin * dt, -TAU, TAU)
		# A flick to a steep angle keeps the plain grip. A swing past a
		# quarter turn brings the shaft up in front of the chest.
		quick = smoothstep(4, 9, absf(spin))
		turning = quick * smoothstep(1.35, 1.85, absf(_staff_sweep_angle))
	# T 79.33 and 79.53 s: a turn on the run stays at the belt.
	if grounded and not is_zero_approx(_axis):
		turning = 0.0
	_staff_quick = lerpf(_staff_quick, quick, Stick.exp_alpha(dt, .06 if quick > _staff_quick else .15))
	staff_lift = lerpf(staff_lift, turning, Stick.exp_alpha(dt, .06 if turning > staff_lift else .15))
	if turning == 0 and staff_lift < 1e-3:
		staff_lift = 0.0
	# Keep the hands wide through a landing, not in the wind-up. The staff stays
	# at flight height through the earlier landing transition.
	var landing := grounded and _motion != null and _motion.clip == Motion.JUMP and _jump_clock >= 69
	var moving := _has_staff() and action == &"" and not _fixed_turn() \
			and (landing or not (grounded and is_zero_approx(_axis)))
	_staff_run = lerpf(_staff_run, 1.0 if moving else 0.0, Stick.exp_alpha(dt, .08))
	# T 79.33-79.53 s: upright on the run. A landing on the spot folds (T 80.45-80.48 s).
	var upright := moving and not (landing and is_zero_approx(_axis))
	# The fold follows touchdown within 2 to 4 frames.
	_staff_upright = lerpf(_staff_upright, 1.0 if upright else 0.0, Stick.exp_alpha(dt, .08 if upright else .03))
	var hang := 0.0
	if grounded and not landing and _has_staff() and action == &"" and not _fixed_turn():
		# A swing from standing lifts it off the waist at once (T 77.07-77.15 s).
		hang = STAFF_BELT if moving else STAFF_WAIST * (1 - _staff_quick)
	# A wind-up lifts the shaft clear of the waist before it lets go.
	staff_drop = lerpf(staff_drop, hang, Stick.exp_alpha(dt, .08 if action == &"" else .03))
	if not moving and _staff_run < 1e-3:
		_staff_run = 0.0
	if staff_drop < 1e-3 and hang == 0:
		staff_drop = 0.0
	if _has_staff():
		# Swap ends once the shaft is well past vertical, so that a steep hold
		# near vertical keeps the hands apart.
		if cos(held_prop.rotation.z) * _staff_side * _staff_near() < -.35:
			_staff_side *= -1
		_staff_grip = lerpf(_staff_grip, _staff_side, Stick.exp_alpha(dt, .03))


func _stick_tick(dt: float) -> void:
	_staff_tick(dt)
	_posture_tick(dt)
	_sweep_tick(dt)
	_dip_tick(dt)
	_struggle_tick(dt)
	_aim_tick(dt)


func _posture_tick(dt: float) -> void:
	var target := Vector2.ZERO
	if _sticks_live() and takes_posture() and is_zero_approx(_axis):
		target = Vector2(clampf(_ls.x / InputMapping.C_WALK_ON, -1, 1), _ls.y) * POSTURE_LS
	var tau := POSTURE_TAU
	# T 77.00-77.55 s. The legs stay nearly straight under a staff, turning or not.
	if _has_staff() and _sticks_live() and target.y >= 0 and takes_posture() and is_zero_approx(_axis):
		target.y = 1.0 if _feet_under(dt) else 0.0
		# Straighten up gradually. A snap here kicks the body into a quick throw.
		if _posture.y >= 0:
			tau = STAFF_STAND_TAU
	elif _has_staff() and free_pose and _dip_now.x > 0 and is_zero_approx(_axis):
		# The hands set the height in Free Pose. Keep the stance at that height, so
		# letting go neither sinks the hips nor snaps them up.
		target.y = clampf((_dip_now.y - _ground_height()) / STAFF_STAND, 0, 1)
	_posture = _posture.lerp(target, Stick.exp_alpha(dt, tau))
	# Land on exact zero so a neutral stick leaves the pose untouched.
	if target == Vector2.ZERO and _posture.length() < 1e-4:
		_posture = Vector2.ZERO


## Straight legs have no slack, so feet left far out or wide apart by a run
## shuffle back under the body before it stands tall. True once they are there.
## A lunge or a landing keeps its feet: only a standing pair is moved.
func _feet_under(dt: float) -> bool:
	if _plants.is_empty():
		return false
	var step := 2.5 * dt
	if _plants.size() < 2 or _fixed_turn() or _motion.clip not in [Motion.IDLE, Motion.WALK]:
		step = 0.0
	var hip := pelvis.global_position.x
	var mid := 0.0
	for i in _plants:
		mid += (_plants[i].x - hip) / _plants.size()
	var there := true
	for i in _plants:
		var out: float = _plants[i].x - hip - mid
		var side := signf(out) if absf(out) > .005 else (1.0 if i == 10 else -1.0)
		var goal: float = hip + clampf(mid, -STANCE_SLACK, STANCE_SLACK) \
				+ side * clampf(absf(out), STANCE_MIN, STANCE_HALF)
		# A run can leave a plant further off than any leg reaches.
		var from := clampf(_plants[i].x, hip - STANCE_REACH, hip + STANCE_REACH)
		if step > 0:
			_plants[i].x = move_toward(from, goal, step)
		there = there and absf(_plants[i].x - goal) < STANCE_SLACK
	return there


## Only a free standing or strolling body bends to the stick. Strikes, hits and
## tools take over at once and the clip cross-fade hides the hand-off.
func _posing_stance() -> bool:
	return _posture != Vector2.ZERO and action == &"" and _strike == &"" and grounded and not in_hitstun() \
			and _getup_clip == &"" and not carrying and _motion.clip in [Motion.IDLE, Motion.WALK]


func _posture_height() -> float:
	if not _posing_stance():
		return 0.0
	if _posture.y <= 0:
		return _posture.y * POSTURE_DOWN
	return _posture.y * (STAFF_STAND if _has_staff() else POSTURE_UP)


# Bend the oriented motor targets. The joints still do all the moving.
func _apply_posture(angles: Array[float]) -> void:
	if not _posing_stance():
		return
	var lean := -POSTURE_LEAN * _posture.x - POSTURE_CROUCH_LEAN * maxf(0, -_posture.y) * facing
	_lean_trunk(angles, lean)
	if _motion.clip == Motion.IDLE:
		_plant_legs(angles, smoothstep(0, 0.35, absf(_posture.y)))


func _lean_trunk(angles: Array[float], lean: float) -> void:
	angles[0] += lean * 0.4
	angles[1] += lean
	angles[2] += lean * 0.4
	if not free_pose: # There the sticks alone place the arms.
		for i in [3, 4, 7, 8]:
			angles[i] += lean


# Keep both soles where they stand while the belt rises or sinks.
func _plant_legs(angles: Array[float], weight: float) -> void:
	for i in [5, 9]:
		var hip := pelvis.global_position + (_anchors[i] - _rest[0]).rotated(Vector3.BACK, angles[0])
		var sole_x: float = hip.x + sin(angles[i]) * THIGH_LENGTH + sin(angles[i + 1]) * SHIN_LENGTH
		if _plants.has(i + 1):
			sole_x = _plants[i + 1].x
		var floor_y: float = _plants[i + 1].y if _stepped and _plants.has(i + 1) else _ground_y
		var legs := Stick.two_bone(Vector2(sole_x - hip.x, floor_y - hip.y),
				THIGH_LENGTH, SHIN_LENGTH, -facing, 0.30)
		angles[i] = lerp_angle(angles[i], legs.x, weight)
		angles[i + 1] = lerp_angle(angles[i + 1], legs.y, weight)


## How far the driven hands take over the height of the belt: x is the weight,
## y the belt height above the floor. Hands low, hips low. No crouch button.
func _dip() -> Vector2:
	if not grounded or health <= 0 or knocked_down or in_hitstun() or is_instance_valid(held_by):
		return Vector2.ZERO
	if is_instance_valid(carrying) and not overhead_grab and _load.mix > 0:
		# The palms are just under the load, so belt and hands move together.
		var over := HeldLoad.CENTER.y - .10 + _load.at.y
		var belt := (DIP_LOW + DIP_FOLLOW * over) / (1.0 - DIP_FOLLOW)
		return Vector2(_load.mix, minf(belt, _ground_height()))
	var tilt := maxf(_dip_sticks[0].length(), _dip_sticks[1].length())
	if tilt == 0 or action != &"":
		return Vector2.ZERO
	# The sticks measure from the neck. Full tilt down is the floor.
	var hands := 0.0
	for y: float in [_dip_sticks[0].y, _dip_sticks[1].y]:
		hands += .5 * (HANDS_LEVEL * (1.0 + y) if y < 0 else HANDS_LEVEL + ARM_SPAN * y)
	return Vector2(smoothstep(0, .3, tilt), minf(DIP_LOW + DIP_FOLLOW * hands, DIP_HIGH))


# Ease the hand-over, or the belt is thrown up when a strike ends a squat.
func _dip_tick(dt: float) -> void:
	var goal := _dip()
	if goal.x > 0:
		_dip_now.y = goal.y if _dip_now.x == 0 else lerpf(_dip_now.y, goal.y, Stick.exp_alpha(dt, .015))
	_dip_now.x = lerpf(_dip_now.x, goal.x, Stick.exp_alpha(dt, .03))
	if knocked_down or not grounded or (goal.x == 0 and _dip_now.x < 1e-3):
		_dip_now = Vector2.ZERO
	# However the load is lost, the feet come back under the belt.
	if _lunging():
		_stepped = true
		_step_back = 0.0
		return
	if not _stepped:
		return
	if pose_ready():
		_step_back += dt
	# The soles trail their plants. Left to the idle pose early, the legs stay
	# wide apart. A wall and a rival can also hold them out, so never wait long.
	var together: bool = _plants.has(6) and _plants.has(10) and absf(_plants[10].x - _plants[6].x) < .24 \
			and _soles_apart() < .26
	if not grounded or knocked_down or not is_zero_approx(_axis) or together or _step_back > STEP_BACK:
		_stepped = false


func _soles_apart() -> float:
	var sole := Vector3.DOWN * 53.5 * PX
	return absf(_parts[10].to_global(sole).x - _parts[6].to_global(sole).x)


func _dip_depth() -> float:
	return smoothstep(_ground_height(), DIP_LOW, _dip_now.y) * _dip_now.x


## The feet step apart under a load that goes low. False leaves them alone.
func _lunging() -> bool:
	return is_instance_valid(carrying) and action != &"throw" and _dip_now.x > 0 and _dip().x > 0 and is_zero_approx(_axis)


# Move one planted foot toward its place in the lunge, or back under the belt.
# It stops short of a wall, stays on a ledge and rests on its own piece of floor.
func _step_foot(i: int, z: float) -> void:
	var side := 1 if i == 10 else -1
	var hip := pelvis.global_position.x
	var reach := lerpf(.11, LUNGE, _dip_depth()) if _lunging() else .11
	var shin := Vector3(hip, _ground_y + .25, z)
	var wall := _cast_ray(shin, shin + Vector3.RIGHT * side * (reach + .08), WORLD)
	if not wall.is_empty() and absf(wall.normal.x) > .7:
		reach = maxf(0, absf(wall.position.x - hip) - .08)
	for attempt in 4:
		var over := Vector3(hip + side * reach, _ground_y + .3, z)
		var ground := _cast_ray(over, over + Vector3.DOWN * .6, WORLD | PLATFORM)
		if not ground.is_empty():
			var at: Vector3 = _plants[i]
			at.x = move_toward(at.x, over.x, 3.6 / Engine.physics_ticks_per_second)
			at.y = lerpf(_ground_y, ground.position.y, clampf(absf(at.x - hip) / maxf(reach, .01), 0, 1))
			_plants[i] = at
			return
		reach *= .65


func _apply_dip(angles: Array[float]) -> void:
	# Out of a lunge the legs follow the feet until they are back under the belt.
	var back := _stepped and not is_instance_valid(carrying) and pose_ready() and is_zero_approx(_axis)
	# Let go of the sticks and the legs stay planted until the belt is back up.
	if not back and (_dip_now.x == 0 or (_dip().x == 0 and not pose_ready())):
		return
	var low := _dip_depth()
	if not is_instance_valid(carrying):
		_lean_trunk(angles, -DIP_LEAN * low * facing)
	# Walking legs keep their gait and only fold.
	if is_zero_approx(_axis):
		_plant_legs(angles, 1.0 if back else _dip_now.x)


# WP3: RS manipulation of a held opponent or prop (design section B).
func _sweep_tick(dt: float) -> void:
	var live := _sticks_live()
	if is_instance_valid(carrying) and not overhead_grab:
		for other: Node in _load_struck.keys():
			_load_struck[other] -= dt
			if _load_struck[other] <= 0 or not is_instance_valid(other):
				_load_struck.erase(other)
		var stick := _rs if live and _grab_clock >= LOAD_READY else Vector2.ZERO
		if action != &"" or _held_swing >= 0:
			# A throw returns to the measured wind-up path before it releases.
			stick = Vector2.ZERO
		_load.tick(dt, stick, minf(1.0, _mass / carrying._mass))
	elif _load.mix > 0:
		_load.reset()
	var alpha := Stick.exp_alpha(dt, .05)
	var aiming := _rs if live and _swings_prop() and not free_pose else Vector2.ZERO
	_arm_aim = _ease_stick(_arm_aim, aiming, alpha)
	var posing := live and free_pose
	if not pose_ready():
		# A strike or reaction owns the arms from its first tick. The clip
		# cross-fade hides the hand-over.
		posing = false
		_pose_left = Vector2.ZERO
		_pose_right = Vector2.ZERO
		if not is_instance_valid(carrying):
			_arm_aim = Vector2.ZERO
	# On film the hands lead the hips by a frame or two (4FBm7 372.2 s). The swing
	# of the arm costs more than the spring of the belt, so the two ease apart.
	# Arms eased in 20 ms overshoot and jam behind the shoulder stop at 120 Hz.
	var hips := Stick.exp_alpha(dt, .02)
	_dip_sticks[0] = _dip_sticks[0].lerp(_ls, hips) if posing else Vector2.ZERO
	_dip_sticks[1] = _dip_sticks[1].lerp(_rs, hips) if posing else Vector2.ZERO
	alpha = Stick.exp_alpha(dt, .035)
	_pose_left = _ease_stick(_pose_left, _ls if posing else Vector2.ZERO, alpha)
	_pose_right = _ease_stick(_pose_right, _rs if posing else Vector2.ZERO, alpha)


static func _ease_stick(from: Vector2, to: Vector2, alpha: float) -> Vector2:
	var next := from.lerp(to, alpha)
	return Vector2.ZERO if to == Vector2.ZERO and next.length_squared() < 1e-4 else next


## No move, load or reaction owns the arms.
func pose_ready() -> bool:
	return action == &"" and _hit_state < 0 and _getup_clip == &"" and health > 0 \
			and not knocked_down and _pending_pop == Vector3.ZERO \
			and not is_instance_valid(carrying) and not is_instance_valid(held_by) \
			and not is_instance_valid(grip)


## The right stick moves a pot or crate. Empty hands ignore it: the game's own
## card gives it only "Swing Weapon or Object". Arms move freely in Free Pose.
func _swings_prop() -> bool:
	return pose_ready() and (holding_prop or is_instance_valid(held_prop)) \
			and not has_melee_weapon() and direction_track == null


# Any stick axis thrown from side to side works the hold loose.
func _struggle_tick(dt: float) -> void:
	if not is_instance_valid(held_by):
		for latch in _struggle:
			latch.reset()
		_struggle_age = INF
		return
	if not _sticks_live():
		return
	var axes := [0.0, _ls.y, _rs.x, _rs.y]
	_struggle_age += dt
	for i in range(1, 4):
		if _struggle[i].update(axes[i]) != 0:
			_shake_loose()


# One motion of the hands counts once, however many stick axes it crosses.
func _shake_loose() -> void:
	if _struggle_age >= STRUGGLE_GAP - 1e-6:
		_struggle_age = 0.0
		_escape_meter += 0.25


# WP5: a hold or throw follows the left stick until it commits ("AIM with
# [L]", in-game card). RS only moves the load. Strikes keep their press aim.
# A level stick walks. It sent the hand down to the object, so it leaves it there.
func _aim_tick(dt: float) -> void:
	if action not in [&"grab", &"throw"] or not _sticks_live() or frame >= _window().x:
		return
	if _ls.length() < .5 or (_fetches and _is_level(_ls)):
		return
	var turn := _direction.signed_angle_to(Vector3(_ls.x, _ls.y, 0), Vector3.BACK)
	_direction = _direction.rotated(Vector3.BACK, clampf(turn, -AIM_RATE * dt, AIM_RATE * dt))
	_default_throw = false


static func _is_level(aim: Variant) -> bool:
	var y: float = aim.normalized().y
	return y >= -.3 and y < .5


func celebrate() -> void:
	_interrupt()
	_projectiles.clear()
	knocked_down = false
	holding_prop = false
	free_pose = false
	set_move(0)
	press(&"victory", Vector2.ZERO, true)


## The button of a move came up, or without a move every button.
func release_action(move := &"") -> void:
	if move == &"" or _request in [&"", move]:
		_requested_hold = false
	var follows: bool = not _after_jump.is_empty() and _after_jump[0] == move
	if move == &"":
		if _request_left > 0:
			forget_press()
	elif move in [&"guard", &"meditate"]:
		# Nobody wants a block that comes up after the button.
		if waiting() == move:
			forget_press()
		if follows:
			_after_jump = []
	elif follows:
		_after_jump[2] = false
	if move not in [&"", action] and not (move == &"grab" and is_instance_valid(grip)) \
			and not (move == &"guard" and guarding_slam()):
		return
	_hold = false
	if action == &"guard":
		frame = maxf(frame, 5)
	if action == &"meditate":
		_stop_meditating()
	if is_instance_valid(grip):
		_release_grip()


func grant_spawn_shield() -> void:
	spawn_shield = SPAWN_SHIELD
	combat_cue.emit(&"recovery_ring", pelvis.global_position)


## Hit-reaction looseness: while a standing fighter is staggered the limbs and
## head carry less angular damping, so a blow whips them before the pose
## recovers (limb whip on light/heavy hits). Only the stagger tiers use it;
## launches, throws and knockdowns keep the tuned 1.35.
const HIT_LOOSE_DAMP := {&"Head": 0.55, &"UpperArmL": 0.6, &"UpperArmR": 0.6, &"LowerArmL": 0.5, &"LowerArmR": 0.5}
## Knockdown tumble: the same idea for launches/sweeps so the limbs flop and
## bounce in a loose ragdoll sprawl instead of holding the standing pose.
const TUMBLE_LOOSE_DAMP := {&"Head": 0.7, &"UpperArmL": 0.7, &"UpperArmR": 0.7, &"LowerArmL": 0.6, &"LowerArmR": 0.6,
	&"ThighL": 0.8, &"ThighR": 0.8, &"ShinL": 0.7, &"ShinR": 0.7}
var _hit_loose := 0.0
var _tumble_loose := 0.0
var _hazard_hit := false  # self-sourced (hazard) knockbacks keep the tuned flight


func _apply_hit_looseness(dt: float) -> void:
	var target := 0.0
	if (_hit_state == HitTier.LIGHT or _hit_state == HitTier.HEAVY_STAGGER) and not knocked_down and grounded \
			and not _throw_flight and not _throw_roll and not _wall_slammed and not is_instance_valid(held_by):
		target = 1.0
	var tumble := 0.0
	if knocked_down and (_hit_state == HitTier.LAUNCH or _hit_state == HitTier.SWEEP_KNOCKDOWN) \
			and not _hazard_hit and _getup_clip == &"" and _rise_time <= 0 and pelvis.global_position.y - _ground_y > 0.35 \
			and not _throw_flight and not _throw_roll and not _wall_slammed and not is_instance_valid(held_by):
		tumble = 1.0
	if target == 0.0 and _hit_loose == 0.0 and tumble == 0.0 and _tumble_loose == 0.0:
		return
	_hit_loose = move_toward(_hit_loose, target, (10.0 if target > _hit_loose else 4.0) * dt)
	_tumble_loose = move_toward(_tumble_loose, tumble, (10.0 if tumble > _tumble_loose else 24.0) * dt)
	for id in TUMBLE_LOOSE_DAMP:
		var base := lerpf(1.35, HIT_LOOSE_DAMP.get(id, 1.35), _hit_loose)
		var body: RigidBody3D = bodies[id]
		body.angular_damp = lerpf(base, TUMBLE_LOOSE_DAMP[id], _tumble_loose)


func _physics_process(dt: float) -> void:
	_sync_visuals()
	_apply_hit_looseness(dt)
	if spawn_shield > 0.0:
		spawn_shield = 0.0 if action in STRIKES else maxf(0.0, spawn_shield - dt)
	_update_balls(dt)
	_eat_on_pickup()
	if held_prop and held_prop.kind == &"staff" and held_prop._swinging:
		_staff_sweep(held_prop)
	_drop_time = maxf(0, _drop_time - dt)
	# A tossed ragdoll passes back through high one-way platforms it
	# crossed from below. Restore deck support within the landing probe.
	# A knocked-out body keeps those states, but on the way down the boards hold it.
	var may_pass := health > 0 or _velocity().y > 0
	if may_pass and (_up_toss or _wall_slammed) and pelvis.global_position.y > _throw_floor + FLOOR_REACH:
		_drop_time = maxf(_drop_time, dt)
	# A rising shin must clear the one-way surface before the deck
	# probe can accept it. A short pop returns through the same gap.
	if knocked_down and _flight != Combat.Flight.FREE:
		if may_pass and _flight == Combat.Flight.POP or _velocity().y > 0:
			_drop_time = maxf(_drop_time, dt)
	var landing := not grounded and pelvis.linear_velocity.y < -1.0
	_probe_floor()
	if landing and grounded:
		if action == &"dive" and not _dive_burst:
			_dive_impact(_floor_point())
		else:
			combat_cue.emit(&"dust", _floor_point())
	if action != &"guard" and not guarding_slam():
		_guard_hp = minf(30, _guard_hp + dt * 9)
	_combo_window = maxf(0, _combo_window - dt * 60)
	_blow_gap += dt * 60
	# Before the held/KO/hitstun early returns so every stick tick sees each frame.
	_stick_tick(dt)
	if is_instance_valid(held_by):
		_flail_time += dt
		if _escape_meter >= 0.99999:
			var carrier := held_by
			carrier._drop()
			_launch(Vector3(carrier.facing * 3.5, 4.2, 0))
			carrier._push(Vector3(-carrier.facing * 1.8, 0, 0))
		elif not held_by.overhead_grab:
			_passive(dt, 0.08)
		return
	if health == 0:
		_request = &""
		if knocked_down:
			_passive(dt)
		return
	if _halo_age >= 0:
		_halo_age += dt * 60
	if _request in AIR_ACTS and can_act_in_air():
		_wake_in_air()
	if knocked_down and _hit_state != HitTier.LAUNCH:
		_keep_waiting(dt)
		_flop(dt)
		return
	if _pending_pop != Vector3.ZERO and _hit_clock >= (7 if _low_tumble else 4):
		_hit_state = HitTier.SWEEP_KNOCKDOWN if _low_tumble else HitTier.LAUNCH
		_hit_clock = 4 if _low_tumble else 73
		_down_time = .13
		knocked_down = true
		grounded = false
		_launch(_pending_pop)
		_curl = true
		if not _low_tumble:
			# The rising hip can graze the left deck from below.
			_drop_time = .4
			# The short swing peaks seven video frames after launch. Use
			# a steeper arc until the next grounded pose.
			for part in _parts:
				part.gravity_scale = 65.0 / _world_gravity
		_tumble(-facing * (7 if _low_tumble else 13))
		# Tuck at the knees before angular momentum straightens the legs.
		# Opposed impulses keep the launch and whole-body spin intact.
		for i in [6, 10]:
			var shin := _parts[i]
			var thigh := _parts[_parents[i]]
			var tuck := Vector3.BACK * facing * shin.inertia.z * (14 if _low_tumble else 37)
			thigh.apply_torque_impulse(tuck)
			shin.apply_torque_impulse(-tuck)
		_pending_pop = Vector3.ZERO
		if _low_tumble:
			_flop(dt)
			return
	if _guards_out_of_hit():
		_hit_state = -1
		_recoil_start = -1
		_blend_start()
	if in_hitstun():
		_keep_waiting(dt)
		_balance(dt)
		# Keep the landing side through the very last motor sample.
		if _sweep_rise and not in_hitstun():
			if _roll_return:
				facing = _roll_return
			_clear_sweep()
		return
	# A stored throw belongs to the load it was pressed for.
	if _buffered_throw.is_finite() and (not is_instance_valid(_buffered_load)
			or (_buffered_load != carrying and _buffered_load != held_prop)):
		_buffered_throw = Vector3.INF
	# A quick rethrow overlaps the pickup after four ticks of two-hand grip.
	if _buffered_throw.is_finite() and carrying and _grab_clock >= 16:
		action = &""
		_request = &"throw"
		_aim = _buffered_throw
		_buffered_throw = Vector3.INF
	if _buffered_throw.is_finite() and is_instance_valid(held_prop) and _carry_clock >= CARRY_LIFT_TICKS:
		action = &""
		_request = &"throw"
		_aim = _buffered_throw
		_buffered_throw = Vector3.INF
	_stick_rest = 0.0 if absf(_axis) > 0.05 else _stick_rest + dt * 60
	if _held_turn() and _stick_rest > (0.0 if _request != &"" else FLICK * .5):
		# A tap to the other side was enough. The next blow goes there.
		facing = -facing
		_turning = false
		_gait_clock = 0
		_blend_start()
	if _request != &"":
		if action == &"grab" and (carrying or _lifting_prop()) and _request in [&"throw", &"punch"]:
			_buffered_throw = _aim
			_buffered_load = carrying if carrying else held_prop
			_request = &""
		elif _request_left > 0 and _must_wait(_request):
			_keep_waiting(dt)
		else:
			if not _caught_since():
				if _request == &"guard":
					_guard_wait = _request_age
				_start(_request, dt)
			_request = &""
			if _after_jump:
				var after := _after_jump
				_after_jump = []
				press.callv(after)
	elif _wants_guard() and action == &"" and not (_jump_clock >= 0 and _jump_clock < 7):
		_aim = Vector3(_ls.x, _ls.y, 0).normalized()
		_requested_hold = true
		_guard_wait = INF # A parry takes a new press.
		_start(&"guard", dt)
	if is_instance_valid(grip):
		_balance(dt)
		return
	if _run and _axis * facing > 0 and grounded and action == &"":
		_since_run = 0.0
		_run_speed = _velocity().x * facing
	else:
		_since_run += dt * 60
	if action == &"" and absf(_axis) > 0.05 and not carrying:
		if _turning and _sticks_live() and _axis * _turn_from_facing > 0:
			# The stick is back on the first side.
			_turning = false
			_blend_start()
			_gait_clock = 0
		if not _turning and grounded and facing * _axis < 0 and _turns_out_of_run():
			_turn_from_facing = facing
			_turning = true
			_gait_clock = 0
			_turn_pace = INF
			if _sticks_live():
				# It began when the stick left the edge. The less speed, the less to brake.
				_gait_clock = minf(_since_run + remap(minf(_run_speed, .9 * RUN), WALK, .9 * RUN, TURN_REST, TURN_CATCH), TURN_REST)
				_turn_pace = maxf(0, _velocity().x * facing)
				_gait = Motion.RUN
				_stopping = false
				_blend_start()
		if _turning:
			if _gait_clock >= 19 and facing == _turn_from_facing:
				_blend_start()
				facing = -_turn_from_facing
		else:
			facing = 1 if _axis > 0 else -1
	if direction_track and direction_track.stop_ticks > 0:
		direction_track.stop_ticks = maxf(0, direction_track.stop_ticks - dt * 60)
		_balance(dt)
		return
	if action != &"":
		_action_tick = frame
		_advance(dt)
		if _dash_tumble:
			_flop(dt)
			return
		_track_power()
	if is_instance_valid(grip):
		return
	if is_instance_valid(carrying):
		_carry(dt)
	_balance(dt)


## He brakes and still faces the side he came from.
func _held_turn() -> bool:
	return _turning and _sticks_live() and facing == _turn_from_facing and action == &"" and not carrying


func _turns_out_of_run() -> bool:
	if not _sticks_live():
		return _gait == Motion.RUN and _run
	# One who is no faster than a walker turns on the spot like a walker.
	return _since_run <= FLICK and _run_speed > WALK


func _floor_point() -> Vector3:
	var point := pelvis.global_position
	point.y = _ground_y
	return point


# Visual offsets in the same 60 Hz clock as the held action. The health
# event stays on the debit tick even when the gesture loops past tick 188.
func heal_pulse() -> float:
	if frame < 64:
		return 0
	var age := fposmod(frame - 64, 58)
	return smoothstep(6, 13, age) * (1 - smoothstep(13, 23, age))


func hover_offset() -> float:
	var lift := smoothstep(15, 55, frame) * (1 - smoothstep(64, 75, frame) if _next_pulse == INF else 1.0)
	return lift * (.14 + .03 * sin(TAU * frame / 80 + 2.8) - .09 * heal_pulse())


# Bridge the overhand release to the ballistic path without moving
# the swept contact point or altering aim, damage or projectile speed.
func _charge_origin(t: float) -> Vector3:
	if not grounded:
		return _tip()
	var wind := smoothstep(18, 21.5, t)
	var whip := smoothstep(21.5, 24.5, t)
	var at := Vector3(0, 1.015, .21)
	var arc := Vector3(lerpf(-.16, .58, whip) * facing, 1.34 + .2 * sin(PI * whip) + .14 * whip, .16)
	return _floor_point() + at.lerp(arc, wind)


func _track_power() -> void:
	match action:
		&"dive":
			if not grounded and not _dive_burst and floori(frame) != floori(_action_tick):
				combat_cue.emit(&"dive_band", _tip())
		&"taunt":
			moving_cue.emit(&"taunt", pelvis.global_position + Vector3.UP * .14, self)
		&"meditate":
			if _next_pulse != INF:
				moving_cue.emit(&"chi_aura", pelvis.global_position + Vector3.UP * (.18 + hover_offset()), self)
		&"lightning_ball":
			if not _phase_started:
				moving_cue.emit(&"charge", _charge_origin(_action_tick), self)
		&"firefly":
			if frame >= 4 and frame <= _dash_end and _coast_tick < 0:
				var fist := pelvis.global_position + _direction * .82 + Vector3.UP * .14
				moving_cue.emit(&"firefly", fist, self)
		&"slam":
			if frame >= SLAM_GATHER + 8 and not _phase_started:
				var lift := smoothstep(41, 50, frame)
				var drop := smoothstep(54, 60, frame)
				for side in [-1, 1]:
					var hand := bodies.LowerArmL if side == 1 else bodies.LowerArmR
					var offset := Vector3(side * (.21 + .16 * lift - .22 * drop), 1.22 + .47 * lift - 1.52 * drop, .15)
					moving_cue.emit(&"palm", _floor_point() + offset, hand)


# Intersections are synchronous. Reset all variable ray fields on each cast.
func _cast_ray(start: Vector3, finish: Vector3, mask: int) -> Dictionary:
	_ray.from = start
	_ray.to = finish
	_ray.collision_mask = mask
	_ray.hit_back_faces = false
	return get_world_3d().direct_space_state.intersect_ray(_ray)


# The side rays of _cast_support bridge mesh seams. Past the end of a deck only
# one of them hits, and a falling fighter whose hips have cleared it is airborne.
# The stage's one-way support uses the same rule, so contact and state agree.
func _over_deck(deck: Object, from: Vector3, bottom: float) -> bool:
	var down := Vector3.UP * (bottom - from.y)
	if _cast_ray(from, from + down, PLATFORM).get("collider") == deck:
		return true
	for offset in [Vector3(-0.025, 0, 0.001), Vector3(0.025, 0, -0.001)]:
		if _cast_ray(from + offset, from + offset + down, PLATFORM).get("collider") != deck:
			return false
	return true


## In the air, free of a grip. `grounded` only looks under the hips, so it is also true
## for a body that flies low. A ragdoll lands when the first part of it touches a floor.
func aloft() -> bool:
	if is_instance_valid(held_by):
		return false
	if not knocked_down:
		return not grounded
	for part in _parts:
		var fall := part.linear_velocity.y
		if fall > .5: # On its way up, from the floor or through a one-way deck.
			continue
		var shape: CapsuleShape3D = part.get_child(0).shape
		var axis := part.global_basis.y * (shape.height * .5 - shape.radius)
		var end := part.global_position - axis * signf(axis.y)
		var reach := shape.radius + .03 + maxf(0, -fall) * get_physics_process_delta_time()
		var hit := _cast_ray(end, end + Vector3.DOWN * reach, WORLD | PLATFORM)
		if not hit.is_empty() and hit.normal.y > .55:
			return false
	return true


# FT-2: twin off-axis rays prevent a triangle seam on a one-way quad grid
# from slipping past the pelvis probe and clearing deck collision for a tick.
func _cast_support(start: Vector3, finish: Vector3, mask: int) -> Dictionary:
	var best := {}
	var best_y := -INF
	for offset in [Vector3.ZERO, Vector3(-0.025, 0, 0.001), Vector3(0.025, 0, -0.001)]:
		var hit := _cast_ray(start + offset, finish + offset, mask)
		if not hit.is_empty() and hit.normal.y > 0.5 and hit.position.y > best_y:
			best = hit
			best_y = hit.position.y
	return best


# Keep only the active one-way deck's solid downward slab un-excepted so a
# fighter standing on a lower deck can jump under an upper deck unimpeded.
func set_solid_deck(deck: StaticBody3D, decks: Array) -> void:
	if _solid_deck == deck:
		return
	_solid_deck = deck
	if deck == null:
		return
	for candidate in decks:
		if not is_instance_valid(candidate):
			continue
		var slab := candidate.get_node_or_null("SolidSlab") as PhysicsBody3D
		if slab == null:
			continue
		var allow: bool = candidate == deck
		for part: RigidBody3D in bodies.values():
			if allow:
				part.remove_collision_exception_with(slab)
			else:
				part.add_collision_exception_with(slab)


func _probe_floor() -> void:
	var start := pelvis.global_position
	var dt := get_physics_process_delta_time()
	if is_inf(_prev_pelvis_y):
		_prev_pelvis_y = start.y
	var floor_hit := _cast_support(start, start + Vector3.DOWN * FLOOR_REACH, WORLD)
	var was_on_deck := _on_deck
	var stood := (grounded or was_on_deck) and not _jumping
	var falling := pelvis.linear_velocity.y <= 0.5
	_on_deck = false
	if _drop_time <= 0 and (stood or falling) and not is_instance_valid(grip):
		var top_y := maxf(start.y, _prev_pelvis_y) + 0.05
		var deck := _cast_support(Vector3(start.x, top_y, start.z), start + Vector3.DOWN * FLOOR_REACH, PLATFORM)
		# Boards level with the floor underfoot carry the next step too. A walk dips
		# below the landing height of 0.71 m where rock meets bridge (Ninja Hideout).
		var carried := was_on_deck or stood and not deck.is_empty() and absf(deck.position.y - _ground_y) < 0.2
		if not deck.is_empty() and (carried or falling and (knocked_down or _rise_time > 0
				or _over_deck(deck.collider, Vector3(start.x, top_y, start.z), start.y - FLOOR_REACH))):
			var prev_gap: float = _prev_pelvis_y - deck.position.y
			var cur_gap: float = start.y - deck.position.y
			var min_gap := 0.0 if knocked_down or _rise_time > 0 else (0.15 if carried else 0.71)
			if cur_gap >= min_gap or (prev_gap >= 0.0 and (carried or ((knocked_down or _rise_time > 0 or pelvis.linear_velocity.y < -1.0) and pelvis.linear_velocity.y <= 0.5))):
				floor_hit = deck
				_on_deck = true
	if _on_deck:
		_deck_grace_t = 0.04
	elif was_on_deck and _deck_grace_t > 0.0 and _drop_time <= 0 and not _jumping and not is_instance_valid(grip):
		_deck_grace_t = maxf(0.0, _deck_grace_t - dt)
		_on_deck = true
	else:
		_deck_grace_t = 0.0
	grounded = not floor_hit.is_empty() and floor_hit.normal.y > 0.55
	if grounded:
		_ground_y = floor_hit.position.y
		if pelvis.linear_velocity.y <= 0.5:
			_jumping = false
			if start.y > -1.0:
				_last_safe_pos = start
		else:
			grounded = not _jumping and not (knocked_down and (_hit_state == HitTier.LAUNCH or _low_tumble))
	if _on_deck != was_on_deck:
		# The stage makes the deck solid for each limb once it is above the boards.
		for shin: RigidBody3D in [bodies.ShinL, bodies.ShinR]:
			shin.collision_mask = WORLD | PLATFORM | shin.collision_mask & ONE_WAY_SOLID if _on_deck else WORLD
	_prev_pelvis_y = start.y


func _start(move: StringName, dt: float) -> void:
	if move == &"jump":
		var from_grip := is_instance_valid(grip)
		var grip_y := grip.global_position.y if from_grip else 0.0
		var grip_x := grip.global_position.x if from_grip else 0.0
		var upswing := clampf(_velocity().y, 0, 9.4) if from_grip else 0.0
		if from_grip:
			_release_grip()
		elif action != &"" or (_jump_clock >= 0 and _jump_clock < 7):
			return
		elif not grounded:
			return
		elif _aim.y < -0.5 and _on_deck:
			_drop_time = 0.38
			grounded = false
			return
		_clear_motion()
		if from_grip:
			_jump_take = 2
		_standing_jump = not from_grip and absf(_axis) <= 0.05
		_jump_clock = 0.0 if _standing_jump else 6.0
		if not _standing_jump:
			_jumping = true
			_flight_time = 0
			grounded = false
			var horizontal := _velocity().x
			if from_grip and absf(_axis) < 0.05:
				horizontal = clampf((grip_x - pelvis.global_position.x) * 2, -3, 3)
			# Hanging dolls can start much lower than the normal takeoff.
			var lift := UP_G * (RISE + dt * 0.5)
			if direction_track and direction_track.lift > 0:
				lift = direction_track.lift
			if from_grip:
				if absf(_axis) > .05:
					horizontal = clampf(horizontal, -6, 6)
				lift += clampf((grip_y - pelvis.global_position.y - 1.6) * 2, 0, 2.5)
				lift += SWING_LIFT * upswing
			_launch(Vector3(horizontal, lift, 0))
			if carrying:
				carrying._launch(Vector3(horizontal, lift, 0))
		return
	if move in [&"taunt", &"victory"] and not grounded:
		return
	if move == &"dive" and grounded:
		return
	# V2 20103–20139. The shield stays up during the initial wind-up
	# only when entering slam from a sustained guard.
	var from_guard := move == &"slam" and action == &"guard" and _hold and frame >= 3
	if not WINDOWS.has(move) or (action != &"" and not from_guard) or is_instance_valid(grip):
		return
	if is_instance_valid(held_prop):
		if move == &"grab":
			held_prop.drop()
			return
		if move == &"punch":
			move = &"throw"
	elif is_instance_valid(carrying) or holding_prop:
		# A kick while carrying sweeps the captive down without releasing.
		if carrying and move == &"kick" and grounded and _grab_clock >= 48 and _held_swing < 0:
			spawn_shield = 0.0
			_held_swing = 0
			_swept = true
			_swing_hit = false
			return
		if move != &"throw" and move != &"punch":
			return
		_held_swing = -1
		move = &"throw"
	elif move == &"throw":
		return
	if not grounded and Motion.STRIKES.has(move) and _aim.y < -0.7:
		move = &"dive"
	if move in [&"slam", &"meditate"] and not grounded:
		return
	if move in [&"lightning_ball", &"firefly", &"slam", &"meditate"]:
		if chi == 0 or (move == &"meditate" and health == 100):
			return
		if move != &"meditate":
			chi -= 1
		_charges = 1
		_next_pulse = 64 if move == &"meditate" else (48 if move == &"slam" else 24)
	_struck_back = _aim.x * facing < 0
	if _struck_back:
		_combo_window = 0
	if absf(_aim.x) > (0.25 if move == &"guard" else 0.01):
		facing = 1 if _aim.x > 0 else -1
	_direction = _aim if _aim != Vector3.ZERO else Vector3.RIGHT * facing
	_fetches = false
	if move == &"grab" and grounded and _is_level(_direction) and (_aim == Vector3.ZERO or not _rival_ahead()):
		# T 3739–3745, rAC 01:06.0. Reach down for loose objects with a neutral
		# or sideways stick. A rival in arm's reach still gets the level grab.
		var low := _nearest_prop(_floor_point() + Vector3(.52 * facing, .18, 0), .64)
		if low:
			_fetches = true
			_direction = Vector3(facing, -.85, 0).normalized()
	# Only pots and crates pull the body down. Weapons come up to the hand.
	_scooping = move == &"grab" and grounded and _direction.y < -.3 and _is_load(
			_nearest_prop(_floor_point() + Vector3(.52 * facing, .18, 0), .64))
	_default_throw = _aim == Vector3.ZERO
	_steer = Vector3.ZERO
	_air_dash = move == &"firefly" and not grounded and absf(_direction.y) < .45
	_coast_tick = -1
	_dash_chain = false
	_dash_pause = 0
	_dash_end = DASH_END
	action = move
	if action in STRIKES:
		spawn_shield = 0.0
	_strike = Motion.STRIKES.get(action, &"")
	_air_take = -1
	if move == &"dive":
		_air_take = 2
		_dive_burst = false
		_direction = Vector3.DOWN
	elif not grounded and _strike != &"":
		_air_take = 1 if move.ends_with("kick") else 0
	if _air_take >= 0:
		_strike = Motion.AERIAL
		if _air_strike():
			# Redirect the rising impulse. Preserve a running approach.
			var v := _velocity()
			v.x = facing * maxf(v.x * facing, 3.6 if move == &"punch" else 3.4)
			v.y = minf(v.y, 4.8 if move == &"punch" else 8.0 + minf(_direction.y, 0) * 24)
			_launch(v)
	_strike_clock = 0
	_strike_origin = pelvis.global_position.x
	_run_in = maxf(_velocity().x * facing, 0)
	_walks_in = _run_in > 1.5
	if _sticks_live() and _run_in > WALK:
		_strike_origin += facing * _run_in / 30 # The blow steps from where the run ends.
	_flying = action == &"heavy_kick" and grounded and _aim.y > 0.5
	_kick_stall = 0
	_prop_throw = action == &"throw" and not carrying
	_throw_take = -1
	_slung = false
	if _prop_throw and is_instance_valid(held_prop):
		match held_prop.kind:
			&"clay_pot", &"gold_pot", &"crate":
				_throw_take = 3 if _aim.y > 0.7 else 0
				_slung = _throw_take == 0 and held_prop.braced
				if _slung:
					# A turn mirrors the knees one tick later and leaves the rear
					# leg behind already. Judge by the thigh, not the sole.
					var rear := bodies.ThighR if facing > 0 else bodies.ThighL
					var behind := wrapf(rear.global_rotation.z, -PI, PI) * facing < deg_to_rad(-20)
					# The stick aims the throw too, so go by the body's speed.
					_sling_walk = absf(pelvis.linear_velocity.x) > .6
					_sling_stride = 1.0 if grounded and not behind and not _sling_walk else 0.0
			&"shuriken":
				_throw_take = 1
			&"staff":
				_throw_take = 2
	if not from_guard:
		_guard_age = 0
	_grab_clock = 0 if action == &"grab" else _grab_clock
	_weapon_clock = -1
	if _air_take < 0 and _combo_window > 0 and move in [&"punch", &"kick"]:
		_next_link()
	else:
		_combo_step = 0
		_combo_extended = action == &"kick"
		_landing_target = null
	_combo_window = 0
	_string_broken = false
	if move in [&"punch", &"kick", &"heavy_punch", &"heavy_kick", &"throw"]:
		combat_cue.emit(&"whoosh", pelvis.global_position)
	elif move == &"slam":
		combat_cue.emit(&"chi_charge", pelvis.global_position)
	_hold = from_guard if move == &"slam" else _requested_hold
	_grab_spent = false
	_held_frames = 0
	frame = 0
	_phase_started = false
	_hit.clear()
	_landed = INF
	_previous_tip = _tip()


func _wall_contact_ray(reach := 0.52) -> Dictionary:
	var origin := pelvis.global_position
	for side in [facing, -facing]:
		var hit := _cast_ray(origin, origin + Vector3.RIGHT * side * reach, WORLD)
		if hit and absf(hit.normal.x) > .75:
			return hit
	return {}


func _wall_normal(reach := 0.52) -> int:
	var hit := _wall_contact_ray(reach)
	return int(signf(hit.normal.x)) if hit else 0


# T 10400–10422. The light briefly stalls halfway through travel.
func _dash_speed() -> float:
	if Motion.directed_take == &"firefly":
		return 10.2 if _dash_chain else 21.5
	return 9.54 + 3.65 * cos(TAU * (frame - 4) / 22)


func _links() -> Array:
	return STRING_B if _combo_extended else STRING_A


func _window() -> Vector3i:
	if _flying:
		return Vector3i(25, 5, 16)
	if _prop_throw and action == &"throw":
		return Vector3i(Combat.SLING_RELEASE if _slung else 8, 1, 24)
	if _combo_step > 0:
		var link: Vector4i = _links()[_combo_step]
		return Vector3i(link.y, link.z, link.w - link.y - link.z)
	return WINDOWS[action]


func _next_link() -> void:
	_combo_step += 1
	if _combo_buffer != &"":
		action = _combo_buffer
	# This was the press that waits, not another one.
	if _request == _combo_buffer:
		_request = &""
	_combo_buffer = &""
	_string_broken = false
	_strike = Motion.COMBO
	_struck_back = false
	_strike_clock = _links()[_combo_step].x
	_strike_origin = pelvis.global_position.x
	_run_in = 0
	_hit.clear()
	_landed = INF
	_phase_started = false
	frame = 0
	_previous_tip = _tip()


## Fill the next orb. Partial orbs persist; only whole orbs are spendable.
func gain_chi(amount: float) -> void:
	if chi >= 5:
		return
	taunt_charge += amount
	# Ten hits are three orbs. Do not lose the third to rounding.
	if taunt_charge >= 1 - 1e-6:
		taunt_charge = maxf(0, taunt_charge - 1)
		chi += 1


func _advance(dt: float) -> void:
	if action == &"taunt" and chi < 5:
		gain_chi(dt * 60 * .003)
	if action == &"victory" and _hold:
		frame = fposmod(frame + dt * 60, 82)
		return
	if action == &"firefly" and _steer != Vector3.ZERO and frame < _dash_end:
		var turn := _direction.signed_angle_to(_steer, Vector3.BACK)
		_direction = _direction.rotated(Vector3.BACK, clampf(turn, -6 * dt, 6 * dt))
	var window := _window()
	var reach := window.x
	var end := reach + window.y
	if guarding_slam():
		_guard_age += dt * 60
	if action == &"guard":
		_guard_age += dt * 60
		if _hold and frame >= reach:
			return
	if _flying and frame >= 3 and frame < 4 and not _jumping:
		_jumping = true
		grounded = false
		_flight_time = 0
		_launch(Vector3(6 * facing, 11.8, 0))
	if _flying and frame >= 33 and frame < 35:
		if not grounded and _kick_stall < 1.0: # Something that is not ground may hold it up.
			return
		frame = 35
		_strike_clock = 35
	if action == &"meditate" and _next_pulse != INF:
		if frame >= _next_pulse:
			chi -= 1
			health += 20
			combat_cue.emit(&"chi_pulse", bodies.Torso.global_position)
			if not _hold or chi == 0 or health == 100:
				_stop_meditating()
			else:
				_next_pulse += 58
		if _next_pulse != INF:
			frame += dt * 60
			return
	if action == &"lightning_ball" and _hold and frame >= 18:
		_held_frames += dt * 60
		if frame + _held_frames >= _next_pulse and chi > 0 and _charges < 5:
			chi -= 1
			_charges += 1
			_next_pulse += 24
		return
	if action == &"slam" and frame >= _next_pulse and chi > 0:
		chi -= 1
		_charges += 1
		_next_pulse = INF
	if action == &"grab" and _hold and not grounded and not carrying and not is_instance_valid(held_prop) and not holding_prop:
		# The hand can catch the underside before the close-grab transfer.
		_try_grip()
		if is_instance_valid(grip):
			return
		frame = minf(frame, reach)
	# A low reach can touch a loose prop before the two-hand latch.
	if action == &"grab" and frame < reach and _direction.y < -0.3 and not held_prop and not _grab_spent:
		var loose := _nearest_prop(_tip(), 0.86)
		if loose:
			loose.pickup(self)
	# Short uppercut string. Each follow-through needs a new hand
	# sweep, and the target must still be within reach.
	if juggle and action == &"heavy_punch":
		end = juggle_links[-1] + 3
		if frame == floorf(frame) and int(frame) in juggle_links:
			_hit.clear()
			_strike_impulse()
	if frame >= reach and frame < end:
		if not _phase_started:
			_phase_started = true
			_strike_impulse()
		if action == &"slam":
			_wave(minf(1, (frame - reach) / SLAM_TRAVEL_TICKS) ** 3)
		elif action in [&"punch", &"heavy_punch", &"kick", &"heavy_kick", &"grab", &"firefly", &"dive"]:
			_contact()
	_previous_tip = _tip()
	frame += dt * 60.0
	if action == &"slam" and frame >= SLAM_GATHER:
		_hold = false
	if action == &"firefly" and _hit and frame >= _dash_end:
		# Spend the recovery window travelling through contact. Release
		# the motors into a roll with the dash's remaining momentum.
		_interrupt()
		_dash_tumble = true
		knocked_down = true
		_hit_state = HitTier.SWEEP_KNOCKDOWN
		_hit_clock = 4
		_down_time = 0.12
		_tumble(-signf(_direction.x) * 5.5)
		return
	# Follow the link boundaries in the combo track. Mixed jab-to-kick
	# cancels retain their shorter transition outside the sampled strings.
	if _combo_buffer != &"" and _hit and _combo_step < _links().size() - 1:
		var link_end: int = _links()[_combo_step].w
		if _combo_step == 0 and not _combo_extended and _combo_buffer == &"kick":
			link_end = 16
		if frame >= link_end:
			_next_link()
			return
	if frame >= end + window.z or _steps_off():
		if _air_take < 0 and action in [&"punch", &"kick"] and _hit and _combo_step < _links().size() - 1 \
				and not _string_broken:
			_combo_window = 11
		else:
			_combo_step = 0
		_combo_buffer = &""
		action = &""
		_strike = &""
		_flying = false
		_air_take = -1


## With the stick held he runs out of the follow-through of a finishing blow.
func _steps_off() -> bool:
	return action in [&"punch", &"kick"] and frame - _landed >= STEP_OFF and _sticks_live() and absf(_axis) > 0.05 \
			and _stride_in_blow() == 0


## Speed that a held stick gives to a fighter who strikes. A run carries the start of the
## blow, and he follows a rival who is out of reach. In reach his feet are planted.
func _stride_in_blow() -> float:
	var window := _window()
	var goal := maxf(_axis * facing, 0) * (RUN if _run else WALK)
	var starts := frame < window.x
	if starts:
		if _struck_back: # After a turn the leg starts behind him: he steps into it.
			return goal
	else:
		if frame < minf(_landed + LEGS_FREE, window.x + window.y): # The blow is out.
			return 0.0
		var last := _combo_step == _links().size() - 1
		if last and action == &"punch":
			return goal
		if last or action not in [&"punch", &"kick"]: # He stands on one leg.
			return 0.0
	var gap := INF
	for other: ActiveRagdollFighter in get_tree().get_nodes_in_group(GROUP):
		if other == self or other.get_world_3d() != get_world_3d() or other.health <= 0 or (team >= 0 and other.team == team):
			continue
		var to := other.pelvis.global_position - pelvis.global_position
		if to.x * facing > 0 and absf(to.y) < .9:
			gap = minf(gap, to.x * facing)
	if gap <= REACH:
		return 0.0
	if gap <= FOLLOW:
		return goal
	return minf(goal, _run_in) if starts else 0.0


func _stop_meditating() -> void:
	frame = 64
	_action_tick = frame
	_next_pulse = INF


func _push(delta_v: Vector3) -> void:
	if not is_inside_tree() or not PhysicsServer3D.body_get_space(pelvis.get_rid()).is_valid():
		return  # Struck while out of the physics space (respawn/removal): Jolt rejects impulses.
	var tick_now := Engine.get_physics_frames()
	if _impulse_tick != tick_now:
		_impulse_tick = tick_now
		_impulse_vy = 0.0
	_impulse_vy += delta_v.y
	for body in _parts:
		body.apply_central_impulse(delta_v * body.mass)


func _velocity() -> Vector3:
	var total := Vector3.ZERO
	for body in _parts:
		total += body.linear_velocity * body.mass
	return total / _mass


func _launch(velocity: Vector3) -> void:
	_push(velocity - _velocity())


func _limb() -> RigidBody3D:
	var prefix := "Shin" if action in [&"kick", &"heavy_kick"] else "LowerArm"
	var rear := _combo_step % 2 == 1
	return bodies[prefix + ("L" if (facing > 0) != rear else "R")]


func hand_position() -> Vector3:
	var arm := bodies[&"LowerArmL" if facing > 0 else &"LowerArmR"]
	return arm.to_global(Vector3.DOWN * 40 * PX)


func _tip() -> Vector3:
	var limb := _limb()
	if held_prop and held_prop.kind == &"staff" and limb == held_prop._hand:
		# Use the extended fingers in the shaft plane. The staff pin is
		# under the palm, 19 bind pixels behind this contact point.
		var fingers := hand_position()
		fingers.z = held_prop.global_position.z
		return fingers
	var offset := 21
	if limb.name.begins_with("Shin"):
		offset = 40 if _jumping else 52
	elif action in [&"punch", &"heavy_punch", &"grab"]:
		offset = 40 if action == &"grab" or _jumping else 21
	return limb.to_global(Vector3.DOWN * offset * PX)


func _strike_impulse() -> void:
	match action:
		&"dive":
			_launch(Vector3(_velocity().x, -12, 0))
		&"slam":
			combat_cue.emit(&"slam", _floor_point())
		&"punch", &"heavy_punch", &"kick", &"heavy_kick":
			var limb := _limb()
			var speed := 7.0 if action.begins_with("heavy") else 4.5
			limb.apply_impulse(_direction * speed * limb.mass, _tip() - limb.global_position)
		&"throw":
			if is_instance_valid(held_prop):
				var prop := held_prop
				var aim := Vector2(_direction.x, _direction.y)
				if prop.kind == &"staff":
					if aim.y > -0.2 and aim.y < 0.12:
						aim = Vector2(aim.x, 0.12).normalized()
				elif prop.kind == &"crate" and aim.y >= 0 and aim.y < .12:
					# Clear the lower leading corner from the belt-height release.
					aim.y = .12
				prop.throw_prop(aim, _throw_take == 0)
				if prop.kind == &"staff":
					# Rotate about the released shaft centre, not the offset
					# wrist. A downward release lands broadside on the boards.
					prop.rotation.z = -.065 * facing if aim.y < -.95 else aim.angle()
			elif holding_prop:
				prop_thrown.emit(Vector3.ZERO if _default_throw else _direction)
			elif is_instance_valid(carrying):
				var victim := carrying
				var velocity := _throw_velocity()
				_drop()
				victim._take_throw(self, velocity)
				audio_cue.emit(&"throw_release", victim.pelvis.global_position)
		&"lightning_ball":
			var ball := LightningBall.new(_tip(), _direction, _charges)
			ball.release_offset = _charge_origin(24.5) - ball.position
			_projectiles.append(ball)
			moving_cue.emit(&"lightning_ball", ball.position, ball)
			if ball.spent:
				_projectiles.pop_back()


func _throw_velocity() -> Vector3:
	var dir := Vector3(facing * 9.85, 7.56, 0).normalized() if _default_throw else _direction
	# H is pitched 21.3 degrees. Preserve steeper aim and downward slams.
	# A stick held level is never exactly zero, so the band dips 5 degrees.
	if dir.y > -.087 and dir.y < 0.363:
		var side := signf(dir.x) if absf(dir.x) > .01 else float(facing)
		dir = Vector3(11.92 * side, 4.64, 0).normalized()
	var speed := lerpf(12.79, 12.42, smoothstep(0.363, 0.61, dir.y))
	if dir.y < 0:
		speed = lerpf(12.79, 12.51, smoothstep(0, 0.71, -dir.y))
	speed = lerpf(speed, 9.92, smoothstep(0.71, 1.0, dir.y))
	return dir * speed


func _take_throw(source: ActiveRagdollFighter, velocity: Vector3) -> void:
	# Dissipate the relative velocity of the two driven grip points at
	# release. Preserve total momentum before applying the launch impulse.
	var mean := _velocity()
	var pitch := velocity.normalized().y
	var toss := pitch > .94
	for part in _parts:
		part.apply_central_impulse((mean - part.linear_velocity) * part.mass * (1.0 if toss else .85))
		part.angular_velocity.z *= 0 if toss else .35
	receive_hit(source, 14, velocity, false, false, HitTier.SWEEP_KNOCKDOWN)
	_thrown_timer = 1.1
	thrown_age = 0.0
	_halo_age = -1.0
	_throw_flight = true
	_throw_floor = source._ground_y
	_up_toss = toss
	_pressed_throw = source.overhead_grab and not toss
	if _pressed_throw:
		_banked = pitch < 0
		_down_time = .80 if _banked else .72
		# Release the load cleanly, with a small backward roll for a
		# lateral throw and a tucked, forward tumble on a bank.
		for link in _parts:
			link.linear_velocity = velocity
			link.angular_velocity = Vector3.ZERO
		_tumble(source.facing * (-4.0 if _banked else .95))
	# Let the crown bounce normally on the return from a high toss.
	# Keep the low restitution for driven slams and their flat slide.
	if not toss:
		bodies.Head.physics_material_override.bounce = .015
	# Fit only the vertical toss arc, keeping normal jump gravity untouched.
	var vertical := smoothstep(0.71, 1.0, pitch)
	for part in _parts:
		part.gravity_scale = lerpf(1, TOSS_GRAVITY / 20.0, vertical)
	if toss:
		# The hands separate in sequence. Keep the measured first release,
		# then finish the push as the load clears the supporting hand.
		get_tree().physics_frame.connect(_finish_toss.bind(source.facing), CONNECT_ONE_SHOT)


func _finish_toss(side: int) -> void:
	if not _up_toss or _wall_slammed:
		return
	_launch(Vector3(side * TOSS_LEAN, 1, 0) * TOSS_SPEED)
	# U11706–40. The last supporting hand rolls the head over the
	# belt at about 108 degrees/s without changing the ballistic arc.
	_tumble(side * deg_to_rad(108.0))
	# One fitted curvature through both halves of the flight (U 11706–11805).
	for part in _parts:
		part.gravity_scale = TOSS_GRAVITY / _world_gravity


func _end_throw() -> void:
	if _throw_flight:
		bodies.Head.physics_material_override.bounce = 0.28
		for part in _parts:
			part.gravity_scale = 1
			if _sliding:
				part.physics_material_override.friction = 0.36
	_throw_flight = false
	_pressed_throw = false
	_banked = false
	_skip_time = 0.0
	_up_toss = false
	_sliding = false
	_thrown_timer = 0
	_wall_slammed = false
	_high_rebound = false
	_air_recover = -1.0
	_ring_age = 0.0


static func _fighter_precedes(a: Node, b: Node) -> bool:
	return a.is_greater_than(b)


static func _hit_precedes(a: Dictionary, b: Dictionary) -> bool:
	return a.collider.is_greater_than(b.collider)


# Swept sphere on the actual extremity. Resolve simultaneous overlaps in tree
# order because Jolt does not guarantee an order for broad-phase candidates.
func sweep_fighters(start: Vector3, finish: Vector3, radius: float) -> Array[Node]:
	var line := finish - start
	_sweep_shape.radius = radius
	_sweep_shape.height = line.length() + radius * 2.0
	_sweep_query.transform = Transform3D(Basis(Vector3.BACK, atan2(-line.x, line.y)), (start + finish) / 2)
	var found: Array[Node] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(_sweep_query, 64):
		var other: Node = hit.collider.get_parent()
		if other is ActiveRagdollFighter and other != self and other.health > 0 and not found.has(other):
			if team >= 0 and other.team == team:
				continue
			found.append(other)
	if found.size() > 1:
		found.sort_custom(_fighter_precedes)
	return found


static func _prop_before(a: WeaponProp, b: WeaponProp) -> bool:
	var pa := Vector2(a.global_position.x, a.global_position.y)
	var pb := Vector2(b.global_position.x, b.global_position.y)
	if pa != pb:
		return pa < pb
	if a.kind != b.kind:
		return String(a.kind) < String(b.kind)
	if a.linear_velocity != b.linear_velocity:
		return a.linear_velocity < b.linear_velocity
	return a.global_position.z < b.global_position.z


func _nearest_prop(point: Vector3, distance: float) -> WeaponProp:
	var nearest: WeaponProp
	var best := distance
	for prop: WeaponProp in get_tree().get_nodes_in_group(WeaponProp.GROUP):
		if prop.get_world_3d() != get_world_3d() or not prop.available():
			continue
		var offset := prop.global_position - point
		var length := offset.length()
		if not (length < distance and offset.x * facing > -.65):
			continue
		if not nearest or length < best or (length == best and _prop_before(prop, nearest)):
			best = length
			nearest = prop
	return nearest


# G5387 gives two shoulder-to-contact chords. Sweep the space between
# face and belt at extension, in addition to the moving lead hand.
func _rival_ahead() -> bool:
	for other: ActiveRagdollFighter in get_tree().get_nodes_in_group(GROUP):
		if other == self or other.get_world_3d() != get_world_3d() or other.health <= 0 or (team >= 0 and other.team == team) \
				or other.knocked_down or is_instance_valid(other.held_by):
			continue
		var gap := other.pelvis.global_position - pelvis.global_position
		if gap.x * facing > -.1 and gap.x * facing < 1.3 and absf(gap.y) < .9:
			return true
	return false


func _grab_contacts() -> Array[Node]:
	var shoulder := bodies.Torso.to_global(Vector3.UP * 11 * PX)
	var upper := shoulder + _direction.rotated(Vector3.BACK, facing * 0.57) * 0.98
	var lower := shoulder + _direction.rotated(Vector3.BACK, -facing * 0.24) * 0.85
	return sweep_fighters(lower, upper, 0.22)


func _contact() -> void:
	if action == &"firefly" and _hit:
		return
	if action == &"grab":
		if is_instance_valid(held_prop) or is_instance_valid(carrying) or holding_prop or _grab_spent:
			return
		var prop := _nearest_prop(_tip(), H * .59)
		if not prop and _direction.y < -0.3:
			prop = _nearest_prop(_floor_point() + Vector3(.52 * facing, .18, 0), .64)
		if prop and prop.pickup(self):
			return
	var radius := 0.22 if action in [&"grab", &"firefly"] else 0.145
	if juggle and action == &"heavy_punch":
		radius = .28
	var contacts := sweep_fighters(_previous_tip, _tip(), radius)
	# Sweep up from the fist on the rising links of the dock juggle.
	if juggle and juggle_launch >= 0 and frame > juggle_launch and contacts.is_empty():
		contacts = sweep_fighters(_tip(), _tip() + Vector3.UP * .83, radius)
	if action == &"grab" and contacts.is_empty():
		contacts = _grab_contacts()
	for other: ActiveRagdollFighter in contacts:
		if _hit.has(other) or is_instance_valid(other.held_by):
			continue
		if _hit.is_empty():
			_landed = frame
		_hit.append(other)
		if action == &"grab":
			if not is_instance_valid(carrying) and other.spawn_shield <= 0.0:
				other._interrupt()
				carrying = other
				_swept = false
				_diagonal_hold = _aim == Vector3.ZERO
				other.held_by = self
				other._escape_meter = 0
				other._flail_time = 0
				other.knocked_down = false
				if overhead_grab:
					_lift_time = 0
					_lift_start.clear()
					for part in other._parts:
						_lift_start.append(part.global_transform.translated(-pelvis.global_position))
						part.freeze = true
				_grab_clock = 12
				combat_cue.emit(&"grab", other.bodies.Torso.global_position)
			return
		var heavy := action.begins_with("heavy") or action == &"dive"
		var kick := action.ends_with("kick")
		var damage := (12 if heavy else 6) + (2 if kick else 0)
		var gap := other.pelvis.global_position.x - pelvis.global_position.x
		var away := signf(gap) if absf(gap) > 0.01 else float(facing)
		var launch := Vector3(3 * away, 6.2, 0) if heavy else Vector3(1.6 * away, 1.28, 0)
		var tier := HitTier.LAUNCH if heavy else HitTier.LIGHT
		var vertical := false
		if _combo_step == _links().size() - 1:
			damage = 12
			tier = HitTier.LAUNCH
			launch = Vector3(5.8 * away, 4.9, 0) if kick else Vector3(2.4 * away, 6.4, 0)
			# T 6622: drive under the rising uppercut. Catching the
			# landing with a kick sets up the T 6739 canopy launch.
			if _combo_extended and kick and other == _landing_target:
				launch = Vector3(3.05 * away, 9.85, 0)
				vertical = true
			elif _run and _axis * facing > .05 and not kick:
				launch = Vector3(.38 * away, 6.8, 0)
				vertical = true
		elif action == &"heavy_kick" and not _flying and _air_take < 0 and _direction.y > .1:
			# A shallow upward aim keeps the support foot down. Above
			# the existing .5 threshold the flying kick still takes over.
			launch = Vector3(2.35 * away, 9.85, 0)
			vertical = true
		elif _combo_step > 0:
			tier = HitTier.HEAVY_STAGGER
		elif _air_take == 1:
			tier = HitTier.LAUNCH
			launch = Vector3(4.7 * away, 3.9, 0)
		var uppercut := juggle and action == &"heavy_punch"
		if uppercut:
			damage = 4
			tier = HitTier.LIGHT
			var last := frame >= juggle_links[-1]
			launch = Vector3(1.2 * facing, -1.9 if last else 1.35, 0) / H
			if juggle_launch >= 0 and frame >= juggle_launch:
				# The guard break lifts. The following three taps keep the
				# existing ballistic velocity instead of resetting the fall.
				if frame == juggle_launch:
					damage = 0
					launch = Vector3(facing * 2.4, 12.4, 0) / H
				else:
					launch = Vector3(facing * .82, other._velocity().y, 0) / H
		if direction_track and direction_track.knockdown != Vector3.ZERO and action == &"punch":
			tier = HitTier.SWEEP_KNOCKDOWN
			launch = direction_track.knockdown / H
		if action == &"firefly":
			damage = FIREFLY_DAMAGE
			tier = HitTier.SWEEP_KNOCKDOWN
			launch = _direction * 5.0 + Vector3.UP * 2.0
			_dash_end = frame + WINDOWS[&"firefly"].z
		var landed := other.receive_hit(self, damage, launch * H, true, false, tier)
		if action == &"":
			return
		if landed:
			if vertical and other._hit_state == HitTier.LAUNCH:
				other._flight = Combat.Flight.LOFT if kick else Combat.Flight.POP
				if not kick:
					_pop_follow = 0
			if other._caught_on_landing and _combo_step == 0:
				_landing_target = other
			if other._hit_state == HitTier.LAUNCH and not vertical and not uppercut and launch.y > absf(launch.x):
				# Rising blows lift first. Carry the target outward as the
				# striking arm extends, leaving gravity to finish the arc.
				other._launch_follow = Vector3(5.6 * away, 4.9, 0) * H - launch * H
			if action == &"firefly":
				firefly_contact(_tip())
			else:
				if _air_strike():
					air_contact(_tip())
				elif action == &"dive":
					_dive_impact(_tip())
				else:
					if uppercut and frame == juggle_launch:
						combat_cue.emit(&"hit", other.bodies.Torso.global_position)
					else:
						# Anchor normal punch/kick flashes at chest/upper-torso contact height
						# while keeping _tip() unchanged for sweeps.
						var tip := _tip()
						var torso := other.bodies.Torso.global_position
						var chest := torso.lerp(other.bodies.Head.global_position, 0.20)
						var anchor := Vector3(
							chest.x + clampf((tip.x - chest.x) * 0.45, -0.26, 0.26),
							maxf(tip.y, chest.y),
							chest.z)
						strike_after_throw = other.thrown_age < 2.5
						combat_cue.emit(&"kick" if kick else &"punch", anchor)
				gain_chi(HIT_CHI)
		if action == &"firefly":
			return


func _air_strike() -> bool:
	return (_air_take == 0 or _air_take == 1) and action in [&"punch", &"kick"]


func air_contact(point: Vector3) -> void:
	# Retain the audio and gameplay cue. Replace only this strike's flash.
	combat_cue.emit(action, point)
	combat_cue.emit(&"air_hit", point)


func _dive_impact(point: Vector3) -> void:
	if not _dive_burst:
		_dive_burst = true
		combat_cue.emit(&"dive_burst", point)


# A fighter hit leads into the dash tumble. On a breakable disc,
# carry the airborne pose beyond recovery until a plant or new input.
func firefly_contact(point: Vector3, chaining := false) -> void:
	if action != &"firefly" or _coast_tick >= 0:
		return
	combat_cue.emit(&"firefly_burst", point)
	if chaining:
		_dash_pause = 1 if _dash_chain else 4
		_dash_chain = true
		return
	if _hit or not _air_dash:
		return
	frame = DASH_END
	_coast_tick = 0
	_jumping = false
	_jump_clock = -1
	_drop_time = .46
	if _dash_chain:
		_dash_pause = 2
		return
	var flight := _velocity()
	_launch(Vector3(facing * maxf(8.8, absf(flight.x) * .82), minf(-2.8, flight.y), 0))


func _wave(progress: float) -> void:
	var center := Vector3(pelvis.global_position.x, _ground_y + 0.17, pelvis.global_position.z)
	for side in [-1, 1]:
		var front: Vector3 = center + Vector3.RIGHT * side * progress * SLAM_REACH
		for other: ActiveRagdollFighter in sweep_fighters(center, front, 0.25):
			if not _hit.has(other):
				_hit.append(other)
				var impulse := Vector3(side, .8, 0)
				var tier := HitTier.LIGHT
				if _charges >= 2:
					# Only the charged wave launches. Soften its outer rim.
					var distance := absf(other.pelvis.global_position.x - center.x)
					var edge := smoothstep(2.1, SLAM_REACH, distance)
					impulse = Vector3(side * lerpf(2, .55, edge), lerpf(5, 2.48, edge), 0)
					tier = HitTier.SWEEP_KNOCKDOWN
				other.receive_hit(self, SLAM_DAMAGE[mini(_charges, 2)], impulse * H, true, false, tier)


func _update_balls(dt: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var ball := _projectiles[i]
		var start := ball.position
		# T 8916–8932. Integrate the apparent downward acceleration at mid-step.
		var dv := Vector3.DOWN * 17.8 * dt
		var finish := start + (ball.velocity + dv * 0.5) * dt
		ball.velocity += dv
		var wall := _cast_ray(start, finish, WORLD)
		var blocked := not wall.is_empty()
		var victims := sweep_fighters(start, finish, H * 0.11)
		if not blocked and not victims.is_empty():
			var target: ActiveRagdollFighter = victims[0]
			var incoming := -ball.velocity.normalized()
			if target._blocking(incoming) and target._parrying():
				target.combat_cue.emit(&"parry", finish)
				ball.velocity *= -1
				ball.position = start
				target._projectiles.append(ball)
				_projectiles.remove_at(i)
				continue
			target.receive_hit(self, ball.damage, ball.velocity * 0.5 + Vector3.UP * 4.0, true, false, -1, incoming)
		if blocked or not victims.is_empty() or finish.distance_to(pelvis.global_position) > 24 * H:
			if blocked or not victims.is_empty():
				combat_cue.emit(&"lightning_explosion", wall.position if blocked else finish)
			_projectiles.remove_at(i)
		else:
			ball.position = finish
			moving_cue.emit(&"lightning_ball", finish, ball)
			if ball.spent:
				_projectiles.remove_at(i)


func _receive(source: ActiveRagdollFighter, damage: int, velocity: Vector3, blockable := true) -> bool:
	return receive_hit(source, damage, velocity, blockable)


# On pickup, a hurt fighter eats noodles immediately (+20 HP). A full-health
# fighter keeps the carton as a throwable. The grab that eats is spent so it
# cannot also grab a second prop or fighter in the same reach.
func _eat_on_pickup() -> void:
	var prop := held_prop if is_instance_valid(held_prop) else null
	if prop and prop != _taken_prop and prop.kind == &"noodles" and prop.consume():
		prop = null
		_grab_spent = true
	_taken_prop = prop


func in_hitstun() -> bool:
	return _hit_state >= 0 or _getup_clip != &""


func guarding_slam() -> bool:
	return action == &"slam" and _hold and frame < SLAM_GATHER


func _blocking(incoming: Vector3) -> bool:
	var guarding := (action == &"guard" and _hold and frame >= 3) or guarding_slam()
	return guarding and incoming.dot(_direction) > 0.35


func _parrying() -> bool:
	return _guard_age + _guard_wait <= 6


func _wants_guard() -> bool:
	return _request == &"guard" if _request != &"" else _guard_down and _sticks_live()


# Only for a player who holds or has just pressed the button, and only after a blow that
# hurt: a parry keeps the time that it wins. Bots react on their own terms.
func _guards_out_of_hit() -> bool:
	return _hit_state == HitTier.LIGHT and _recoil_start >= 0 and _hit_clock >= GUARD_RETURN \
			and _pending_pop == Vector3.ZERO and _wants_guard() and (_request == &"" or _request_left > 0)


# The shaft travels in front of the fighter. Sweep both ends in the
# combat plane, including intermediate angles on the fast return.
func _staff_sweep(staff: WeaponProp) -> void:
	var collider: CollisionShape3D = staff.get_node("Collision")
	_staff_query.shape = collider.shape
	var pose := collider.global_transform
	pose.origin.z = pelvis.global_position.z
	var dt := 1.0 / Engine.physics_ticks_per_second
	var samples := maxi(1, ceili(absf(staff.angular_velocity.z) * 1.36 * dt / .095))
	for i in samples:
		var elapsed := dt * (samples - i - 1) / samples
		var axis := pose.basis.rotated(Vector3.BACK, -staff.angular_velocity.z * elapsed)
		var centre := pose.origin - staff.linear_velocity * elapsed
		_staff_query.transform = Transform3D(axis, centre)
		var hits := get_world_3d().direct_space_state.intersect_shape(_staff_query, 64)
		if hits.size() > 1:
			hits.sort_custom(_hit_precedes)
		for hit in hits:
			var part := hit.collider as RigidBody3D
			if not part:
				continue
			var target := part.get_parent() as ActiveRagdollFighter
			if not target or target == self or target.health <= 0 or staff._struck.has(target):
				continue
			var distance := clampf(axis.y.dot(part.global_position - centre), -1.32, 1.32)
			if absf(distance) < .49 and not part.name.begins_with("Shin"):
				continue
			var lever := axis.y * distance
			var relative := staff.linear_velocity + staff.angular_velocity.cross(lever) - part.linear_velocity
			if relative.length() >= 3:
				# The forward cap pushes away even when its tangent is vertical.
				var side := signf(target.pelvis.global_position.x - pelvis.global_position.x)
				relative.x = side * maxf(.01, absf(relative.x))
				staff._resolve(part, centre + lever, relative, 0)
				if staff.holder != self or _weapon_pause > 0:
					return


## A short swing catches the ribs before the feet leave the ground.
func receive_pop(source: ActiveRagdollFighter, damage: int, velocity: Vector3, low := false) -> bool:
	var landed := receive_hit(source, damage, Vector3.ZERO, true, false, HitTier.LIGHT)
	if landed and _hit_state == HitTier.LIGHT:
		_pending_pop = velocity
		_low_tumble = low
	return landed


func receive_hit(source: ActiveRagdollFighter, damage: int, velocity: Vector3,
		blockable := true, ceramic := false, tier := -1, incoming := Vector3.ZERO,
		stagger_speed := 0.0) -> bool:
	if team >= 0 and source != self and source.team == team:
		return false
	_hazard_hit = source == self
	if spawn_shield > 0.0 and source != self:
		return false
	if incoming == Vector3.ZERO:
		incoming = (source.pelvis.global_position - pelvis.global_position).normalized()
	if blockable and _blocking(incoming):
		if _parrying():
			_push(velocity * 0.03)
			combat_cue.emit(&"parry", _tip())
			source.receive_hit(self, 0, incoming * 1.45 * H, false, false, HitTier.LIGHT)
			return false
		_guard_hp -= damage
		if _guard_hp > 0:
			_push(velocity * 0.06)
			combat_cue.emit(&"block", _tip())
			return false
		tier = HitTier.HEAVY_STAGGER
		combat_cue.emit(&"guard_fade", _tip())
	var interrupted := _hit_state == HitTier.HEAVY_STAGGER and _hit_clock < 50
	var landing_kick := _hit_state == HitTier.LAUNCH and not knocked_down and source.action == &"kick"
	_interrupt(tier == HitTier.LIGHT and direction_track and held_prop and held_prop.kind == &"nunchaku")
	var before := health
	health -= damage
	if health < before:
		damaged_by.emit(source, before - health)
	# Legacy hazard calls carry no tier. A light strike can still
	# bypass guard without sweeping a standing fighter off their feet.
	var hazard := not blockable and tier < 0 and (source == self or damage > 8 or velocity.length() > 4.5)
	if ceramic or health == 0 or hazard:
		tier = HitTier.SWEEP_KNOCKDOWN
	elif source.juggle and source.action == &"heavy_punch":
		# Short successive uppercuts lift a standing guard without
		# imparting a full somersault on each successive contact.
		tier = HitTier.LIGHT
	elif tier != HitTier.SWEEP_KNOCKDOWN and (not grounded or velocity.y >= 4.2 * H):
		tier = HitTier.LAUNCH
	elif tier < 0:
		if damage <= 8 and velocity.y < 3 * H:
			tier = HitTier.LIGHT
		elif damage <= 12:
			tier = HitTier.HEAVY_STAGGER
		else:
			tier = HitTier.SWEEP_KNOCKDOWN
	if absf(incoming.x) > 0.01:
		facing = 1 if incoming.x > 0 else -1
	_hit_state = tier
	_caught_on_landing = landing_kick and tier == HitTier.LIGHT
	_stagger_speed = stagger_speed if tier < HitTier.LAUNCH else 0.0
	_hit_clock = [0, 50 if interrupted else 24, 73, 4][tier]
	knocked_down = tier >= HitTier.LAUNCH
	match tier:
		HitTier.LIGHT, HitTier.HEAVY_STAGGER:
			if source.juggle and source.action == &"heavy_punch":
				_launch(velocity)
			else:
				var lift := velocity.y if source.action in [&"punch", &"kick", &"slam"] else 0.0
				if grounded and not landing_kick and damage > 0 and source._air_take < 0 and source.action in [&"punch", &"kick"]:
					_recoil_start = _hit_clock
					lift = 0
				_push(Vector3(clampf(velocity.x, -3.5, 3.5), clampf(lift, 0, 1.28 * H), 0))
		HitTier.LAUNCH:
			grounded = false
			_launch_speed = velocity.y
			_launch(velocity)
			_tumble(facing * 3.8 if velocity.y > 7 * H else -facing * 5.2)
		HitTier.SWEEP_KNOCKDOWN:
			_down_time = .042 if ceramic else .27
			# Reactions to power moves, moving hazards and throws have
			# separate tumbles. Only a lifted sweep gets this plant.
			_sweep_rise = ceramic or (velocity.y > .5 and source != self and source.action == &"")
			# A fast sweep takes the feet out from under the chest. The
			# slide can run backwards, with the head toward the attacker.
			if ceramic and absf(velocity.x) > .01:
				_roll_return = facing
				facing = 1 if velocity.x > 0 else -1
				# A step into the blow leaves a foot under the belt.
				var com_velocity := _velocity()
				_step_into_hit = smoothstep(.6, 2.4, -facing * com_velocity.x)
				_down_time -= .01 * _step_into_hit
				# Stop the stepping leg pulling the hip through an extra
				# half turn. Opposing impulses preserve linear momentum.
				if _step_into_hit > 0:
					for part in _parts:
						part.apply_central_impulse((com_velocity - part.linear_velocity) * part.mass * _step_into_hit)
						part.apply_torque_impulse(-part.angular_velocity * part.inertia.z * _step_into_hit)
				velocity *= Vector3(.68 - .24 * _step_into_hit, .94 - .19 * _step_into_hit, 1)
			elif _sweep_rise and absf(velocity.x) < 9.0 and (velocity.x * facing > 0 or absf(velocity.x) > FAST_SWEEP):
				_slide_speed = clampf(velocity.x, -6, 6)
			var low_sweep := absf(velocity.y) < 0.5
			var lift := 1.5 if low_sweep and not ceramic else 0.0
			_launch(velocity + Vector3.UP * lift)
			# An unlifted sweep rotates more slowly so the hip catches
			# first and the skull can follow through on the neck hinge.
			var spin := 2.2 if low_sweep else 4.55
			if source.action == &"slam":
				spin *= clampf(absf(velocity.x) / (2 * H), .16, 1)
			if _roll_return:
				# With the supine leg tuck, 3.7 rad/s crosses 53 deg at y~0.79 m
				# (2 ticks ahead of T 3801->3828); 3.0 lands flat around +30..32 F60.
				_tumble(facing * lerpf(3.0, .75, _step_into_hit))
			elif absf(_slide_speed) > FAST_SWEEP:
				_tumble(-facing * 7.2)
			else:
				_tumble(-signf(velocity.x) * spin)
	impact.emit(health == 0)
	if health == 0 and before > 0:
		combat_cue.emit(&"ko", bodies.Torso.global_position)
	return true


func _tumble(spin: float) -> void:
	var pivot := Vector3.ZERO
	for part in _parts:
		pivot += part.global_position * part.mass
	pivot /= _mass
	for part in _parts:
		var r := part.global_position - pivot
		part.apply_central_impulse(Vector3.BACK.cross(r) * spin * part.mass)


func _wall_contact(dt: float) -> void:
	thrown_age = minf(thrown_age + dt, 99.0)
	_thrown_timer -= dt
	if _thrown_timer <= 1e-6:
		_thrown_timer = 0.0
	var v := _velocity()
	if _wall_slammed or absf(v.x) <= 4.5:
		return
	# Both hands can brake the trunk below the gate in a single step.
	# Keep one 120 Hz step of H's approach (10.92 m/s) in the sweep.
	var airborne := _throw_flight and not grounded
	var travel := maxf(absf(v.x) * dt, 10.92 / 120.0 if airborne else 0.0)
	for part in [pelvis, bodies.Torso, bodies.Head]:
		var start: Vector3 = part.global_position
		var reach := travel + (0.18 if part == bodies.Head else 0.19)
		var hit := _cast_ray(start, start + Vector3.RIGHT * signf(v.x) * reach, WORLD)
		if hit.is_empty() or absf(hit.normal.x) <= 0.65:
			continue
		_wall_slammed = true
		_rebound_clock = 30
		health -= 10
		impact.emit(health == 0)
		_wall_hit_pos = hit.position
		combat_cue.emit(&"wall_slam", hit.position)
		if health == 0:
			combat_cue.emit(&"ko", hit.position)
		if _pressed_throw:
			_rebound_vx = -v.x * .42
			_launch(Vector3(_rebound_vx, 1.8, 0))
			_tumble(signf(v.x) * 3.0)
			return
		var restitution := lerpf(0.24, 0.57, smoothstep(0.1, 0.55, v.y / absf(v.x)))
		var speed := absf(v.x) * restitution
		if airborne:
			# A limb can brake the throw before the torso ray hits. With
			# the overhead release, R turns in 7–8 frames and the upper
			# deck approach (H) takes 16 frames at 60 Hz.
			var flight := 1.1 - _thrown_timer
			var quick := 1.0 - smoothstep(.13, .24, flight)
			_high_rebound = flight < .155 and v.y > .6
			if _high_rebound:
				# The trunk kicks upward before the compressed limbs
				# separate at the flash two ticks later.
				speed = 4.6
				v.y = 8.35
				_rebound_vx = -v.x * .39
			else:
				speed = maxf(speed, lerpf(2.64, 5.57, quick))
				v.y = maxf(v.y, lerpf(2.0, 4.9, quick))
			_tumble(signf(v.x) * lerpf(-3.0, 6.0, quick))
			for link in _parts:
				link.gravity_scale = .62 if _high_rebound else 14.77 / _world_gravity
		_launch(Vector3(signf(hit.normal.x) * speed, v.y, 0))
		return


func _flop(dt: float) -> void:
	if _thrown_timer > 0:
		_wall_contact(dt)
	_hit_clock = minf(38, _hit_clock + dt * 60)
	if _wall_slammed:
		_motion = Motion.sample(Motion.THROW, minf(90, _rebound_clock))
		if _rebound_clock >= 32 and _rebound_clock - dt * 60 < 32:
			if _high_rebound:
				# R5622–40. Finish the recoil into the rising roll over
				# the thrower. H keeps its shallower deck trajectory.
				_launch(Vector3(_rebound_vx, 4.7, 0))
			combat_cue.emit(&"hit", _wall_hit_pos)
			combat_cue.emit(&"smoke", _wall_hit_pos)
		if _high_rebound and not grounded and _rebound_clock < 80:
			# R5622–5656. Turn the whole doll about its centre of mass,
			# then arrest the turn for the crown-first descent.
			var pitch := deg_to_rad(_motion.bearing("spine") * -facing)
			var spin := clampf(angle_difference(bodies.Torso.rotation.z, pitch) * 12, -8, 8)
			_tumble((spin - bodies.Torso.angular_velocity.z) * minf(1, dt * 14))
		_rebound_clock += dt * 60
	elif _thrown_timer > 0:
		_motion = Motion.sample(Motion.THROW, minf(29, 21 + _hit_clock - 4))
	else:
		_motion = Motion.sample(Motion.FLOP, _hit_clock)
		# Turn about the centre of mass. Bleed off spin before the hand
		# catches so a backward slide cannot somersault over the head.
		if _roll_return and _hit_clock > 18:
			var pitch := deg_to_rad(lerpf(92, 42, _step_into_hit) * facing)
			var spin := clampf(angle_difference(bodies.Torso.rotation.z, pitch) * 10, -4, 4)
			_tumble((spin - bodies.Torso.angular_velocity.z) * minf(1, dt * 16))
		elif absf(_slide_speed) > FAST_SWEEP and _hit_clock > 14:
			var pitch := deg_to_rad(-91 * facing)
			var spin := clampf(angle_difference(bodies.Torso.rotation.z, pitch) * 13, -6, 6)
			_tumble((spin - bodies.Torso.angular_velocity.z) * minf(1, dt * 22))
	var step := dt * 60
	_ring_age = _ring_age + step if _throw_ring else 0.0
	if _air_recover < 0 and _can_air_recover():
		_start_air_recovery()
	if _air_recover >= 0 and _air_recovery(dt):
		return
	_passive(dt)
	if _throw_flight:
		_settle_throw(dt)
	# The normal standing probe extends well beyond a curled doll.
	var skim := _slide_speed != 0 and not _throw_flight
	var catch_height := lerpf(.29, .46, _step_into_hit) if _roll_return else .48
	# S 9254 / Review 111: on a face-down sweep the halo opens while the body is
	# still descending, ~9 ticks before the hips tip (9267), not at deck contact.
	if skim and _sweep_rise and not _caught_sole and not _roll_return and grounded and _hit_clock >= 8 \
			and sin(bodies.Torso.rotation.z) * facing < 0 and _velocity().y < 0 \
			and pelvis.global_position.y - _ground_y < .52 * H:
		_recovery_halo()
	if not grounded or pelvis.global_position.y - _ground_y > catch_height or _velocity().y > 1.2:
		return
	if not skim and not _throw_flight and pelvis.global_position.y - _ground_y < .24 and absf(_velocity().x) > 3.8 and sin(bodies.Torso.rotation.z) * facing >= 0:
		# Bleed excess flat-floor skid speed on low sweeps (e.g. staff) so
		# recovery settles around target timing (~31-36 ticks) instead of dragging.
		var vx := _velocity().x
		_push(Vector3.RIGHT * (move_toward(vx, 0, GETUP_BLEED * dt) - vx))
	if absf(_velocity().x) > (6.8 if skim else 3.8):
		return
	if _throw_flight and (not _sliding or _skip_time > 0):
		return
	# A face-down skid can plant the palms before it stops moving.
	var face_up := sin(bodies.Torso.rotation.z) * facing >= 0
	if skim:
		_down_time = minf(_down_time, .06)
	elif not _throw_flight and not _roll_return and not direction_track:
		# Scripted direction tracks keep their authored hold on the floor.
		_down_time = minf(_down_time, GETUP_DWELL if face_up else .16)
	if _step_into_hit > 0:
		# Spread the load over the planted foot. The second landing
		# in T stays seated instead of bottoming out on the hips.
		var brake := maxf(0, -1.0 - _velocity().y) * _step_into_hit
		_push(Vector3.UP * brake)
	_down_time -= dt
	# S 9254 and T 3830. The halo is already broad while the body is
	# still down. Throws have their own airborne/slide trigger above.
	var cue_window := .0 if _roll_return else (.11 if skim else (GETUP_CUE if face_up else GETUP_PRONE_CUE))
	if not _throw_flight and not _caught_sole and _down_time <= cue_window:
		_recovery_halo()
	if _down_time > 0 or (_sliding and absf(_velocity().x) > 0.25 and _down_time > -(GETUP_SLIDE_HOLD if face_up else .15)):
		return
	_getup_clip = Motion.SUPINE if sin(bodies.Torso.rotation.z) * facing >= 0 else Motion.PRONE
	# A bouncing head can already be partway through the roll. Limit lead
	# so supine torso stays synchronized with pelvis crest and forward lean.
	_roll_lead = 0
	if _getup_clip == Motion.SUPINE:
		var lean := bodies.Torso.rotation_degrees.z * facing
		_roll_lean = clampf(lean, -20.0, 90.0)
		if _sweep_rise:
			while _roll_lead < 6 and Motion.sample(Motion.SUPINE, _roll_lead).targets()[1] > lean:
				_roll_lead += 1
	else:
		# The passive fall has no driven pose. Enter the mirrored clip
		# through the actual settled hinges, including both shoulders.
		# Project the passive hinge stops into the narrower motor range.
		# Keep _last_angles empty until we have valid feed-forward goals.
		_blend_from.clear()
		for part in _parts:
			_blend_from.append(part.rotation_degrees.z * facing)
		Motion.Pose._clamp_anatomical(_blend_from)
		for i in _blend_from.size():
			_blend_from[i] = deg_to_rad(_blend_from[i]) * facing
		_blend_ticks = 4
	# A bank uses the spring-up exit of the recovery, allowing the
	# defender to jump back into the fight as the feet catch.
	_getup_clock = 26 if _banked else 0
	_throw_roll = _throw_flight
	_caught_sole = _caught_sole or _throw_ring
	_dash_tumble = false
	_throw_ring = false
	_hit_state = -1
	knocked_down = false
	_rise_time = _rise_duration() / 60.0
	_rise_origin = pelvis.global_position.x
	_end_throw()
	_plants.clear()


## Hit or thrown, still in the air, and the green recovery ring has shown: the
## body can act again (e.g. Firefly back from over a pit).
func can_act_in_air() -> bool:
	return knocked_down and not grounded and health > 0 and _halo_age >= RING_TO_ACT \
			and not _sliding and not _high_rebound and not is_instance_valid(held_by)


# An input ends the tumble. Without one it runs on to the floor as before.
func _wake_in_air() -> void:
	var from: Array[float] = []
	for part in _parts:
		from.append(part.rotation_degrees.z * facing)
	Motion.Pose._clamp_anatomical(from)
	_clear_motion()
	for part in _parts:
		part.gravity_scale = 1
	_blend_from.clear()
	for angle in from:
		_blend_from.append(deg_to_rad(angle) * facing)
	_blend_ticks = 4
	knocked_down = false
	_down_time = 0


# The ring has shown while the thrown body is still clear of the floor.
func _can_air_recover() -> bool:
	if not _throw_flight or not _throw_ring or grounded or _sliding or health <= 0 or _high_rebound:
		return false
	var start := pelvis.global_position
	return _cast_ray(start, start + Vector3.DOWN * (FLOOR_REACH + RECOVER_MIN_HEIGHT), WORLD).is_empty()


func _start_air_recovery() -> void:
	_air_recover = 0.0
	_curl = false
	# Keep the throw's fitted curvature: U ring to feet is 0.65 s with it.


# U 11766–11805. Rotate the trunk upright about the mass centre, fold into the
# descending guard of the jump and steer at reduced authority. Returns false
# to hand a botched recovery (still inverted at the floor) back to the flop.
func _air_recovery(dt: float) -> bool:
	_air_recover += dt * 60
	var hold := smoothstep(0, 10, _air_recover)
	var tilt := -clampf(_axis, -1, 1) * deg_to_rad(AIR_LEAN_MAX * .6)
	var upright := angle_difference(bodies.Torso.rotation.z, tilt)
	if grounded and _velocity().y <= .5:
		if absf(upright) > deg_to_rad(60):
			_air_recover = -1.0
			return false
		_land_recovered()
		return true
	_motion = Motion.sample(Motion.JUMP, 56)
	_passive(dt)
	var spin := clampf(upright * 10, -10, 10)
	_tumble((spin - bodies.Torso.angular_velocity.z) * minf(1, dt * 12) * hold)
	var vx := _velocity().x
	_push(Vector3.RIGHT * (_axis * WALK - vx) * (1 - exp(-3.6 * RECOVER_STEER * hold * dt)))
	return true


# Hand over to the launch toe catch (HIT 103–139) instead of a floor get-up.
func _land_recovered() -> void:
	if absf(_axis) > .05:
		facing = 1 if _axis > 0 else -1
	_blend_from.clear()
	for part in _parts:
		_blend_from.append(part.rotation_degrees.z * facing)
	Motion.Pose._clamp_anatomical(_blend_from)
	for i in _blend_from.size():
		_blend_from[i] = deg_to_rad(_blend_from[i]) * facing
	_blend_ticks = 4
	_last_angles.clear()
	_end_throw()
	_throw_ring = false
	_caught_sole = true
	_hit_state = HitTier.LAUNCH
	_hit_clock = 103
	_launch_speed = 0
	_down_time = 0
	knocked_down = false


func _settle_throw(dt: float) -> void:
	if _pressed_throw:
		_settle_press(dt)
		return
	# The ring is a visual cue. Getting up still needs actual support.
	# H10359 shows the ring 37 ticks after the turn, still aloft.
	var ring_due := _thrown_timer <= 0.1 + 1e-6
	if _wall_slammed:
		ring_due = not _high_rebound and _rebound_clock >= 67
	if not _throw_ring and not grounded and ring_due:
		combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
		_throw_ring = true
		_halo_age = 0.0
	if not grounded:
		# Limit an up-toss to a short drift. On a wall rebound let the
		# body clear the thrower before slowing down for the landing.
		if _high_rebound or _up_toss:
			var air_velocity := _velocity()
			var drag := 2.2 if _up_toss else .65
			if _high_rebound and air_velocity.y < 0 and pelvis.gravity_scale != 1:
				# End the hang at the crest and fall at world gravity.
				for part in _parts:
					part.gravity_scale = 1
			if _up_toss or air_velocity.y < 0:
				_push(Vector3.LEFT * air_velocity.x * (1 - exp(-drag * dt)))
		return
	var velocity := _velocity()
	var height := pelvis.global_position.y - _ground_y
	# On a crown-first impact the compressed spine can otherwise spring
	# the entire inverted stack upward after the first solver contact.
	if height > 0.48:
		if bodies.Head.global_position.y - _ground_y <= .19 and velocity.y > .13:
			_push(Vector3.DOWN * (velocity.y - .13))
		return
	var vx := velocity.x
	# v² = 2as at the transition from rolling to the final flat slide.
	if not _sliding and absf(vx) <= sqrt(2 * SLIDE_DECEL * SLIDE_DISTANCE) + SLIDE_DECEL * dt:
		_sliding = true
		# Use one deceleration model on the flat. Jolt friction would
		# otherwise brake the slide a second time at every limb.
		for part in _parts:
			part.physics_material_override.friction = 0
		if not _throw_ring and (_wall_slammed or absf(vx) > 1):
			_throw_ring = true
			combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
	if _sliding:
		if _up_toss:
			# Absorb the tumble as the hips settle. Otherwise the legs
			# can roll the head through the floor during the first push-up.
			var retain := exp(-20 * dt)
			for part in _parts:
				if part == bodies.Head:
					continue  # Leave the crown free to bounce.
				part.angular_velocity.z *= retain
				part.apply_central_impulse((velocity - part.linear_velocity) * (1 - retain) * part.mass)
		_push(Vector3.RIGHT * (move_toward(vx, 0, SLIDE_DECEL * dt) - vx))


# One skip on the downward delivery. Apply the same kinetic friction
# throughout the slide, including while the limbs settle after the skip.
func _settle_press(dt: float) -> void:
	# Signal the recovery window during the fall, fourteen video frames
	# after the wall hit. The body remains passive until it settles.
	if _wall_slammed and not _throw_ring and _rebound_clock >= 58:
		_throw_ring = true
		combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
	_skip_time = maxf(0, _skip_time - dt)
	var velocity := _velocity()
	if not _sliding:
		if not grounded or pelvis.global_position.y - _ground_y > .42:
			return
		_sliding = true
		for part in _parts:
			part.physics_material_override.friction = 0
		if _banked:
			_skip_time = .32
			# Stop the impact rotation from immediately driving the head
			# back into the ground during the rebound.
			for link in _parts:
				link.angular_velocity *= .35
				link.linear_velocity = Vector3(signf(velocity.x) * 5.7, 3.9, 0)
			_tumble(signf(velocity.x) * 3.4)
			combat_cue.emit(&"hit", _floor_point())
		else:
			if _wall_slammed:
				_push(Vector3.RIGHT * (_rebound_vx * .85 - velocity.x))
			if not _throw_ring:
				_throw_ring = true
				combat_cue.emit(&"recovery_ring", bodies.Torso.global_position)
		return
	if _skip_time > 0:
		return
	var vx := velocity.x
	var decel := 12.0 if _banked else 8.8
	_push(Vector3.RIGHT * (move_toward(vx, 0, decel * dt) - vx))


# Relative to the standing motor. Get-up restores active balance on support.
func _motor_strength() -> float:
	if _air_recover >= 0:
		return lerpf(.09, .4, smoothstep(0, 10, _air_recover))
	if knocked_down and direction_track:
		return direction_track.spine
	if _dash_tumble:
		return 0.25
	if knocked_down and _curl and not _low_tumble:
		return .09
	if knocked_down and (_hit_state == HitTier.LAUNCH or _low_tumble):
		return 0.15
	return 1.0


# Local spring couples leave the root free to tumble. Reduced inertia
# keeps the response independent of which side of a hinge is heavier.
func _passive(dt: float, struggle := 0.0) -> void:
	for body in [pelvis, bodies.Torso]:
		body.physics_material_override.friction = 0 if _sliding else 0.24
	var targets: Array = _motion.targets() if _motion != null and struggle == 0 else []
	if knocked_down and direction_track and direction_track.pose:
		targets = direction_track.pose
	var strength := _motor_strength()
	var curl := _motion and _motion.clip == Motion.FLOP and (_roll_return or absf(_slide_speed) > FAST_SWEEP)
	var flop_tuck := _motion and _motion.clip == Motion.FLOP and not curl and not _throw_flight and not _wall_slammed and not direction_track
	var launch_tuck := knocked_down and _hit_state == HitTier.LAUNCH and _flight == Combat.Flight.FREE
	for i in range(1, _parts.size()):
		if i == 1 and not (curl and _step_into_hit > 0):
			continue
		if i in [5, 9] and not curl and not flop_tuck:
			continue
		var b := _parts[i]
		var p := _parents[i]
		var parent := _parts[p]
		var knee: bool = i in [6, 10]
		var k := 0.14 if knee else 0.06
		var target := 0.0
		if struggle > 0:
			k = struggle
			target = (-70 if knee else 0) + 48 * sin(_flail_time * 18 + _escape_meter * 4 + i)
		elif targets:
			var index: int = i if facing > 0 or i == 2 else (i + 4 if i < 7 else i - 4)
			target = targets[index] - targets[Motion.PARENT[index]]
			if knee and knocked_down and not _wall_slammed:
				target = clampf(target, -135, -35)
			if _curl and knocked_down:
				# Let the knees and elbows fold behind the rotating trunk.
				if knee:
					target = -120 if index == 6 else -95
				elif index in [4, 8]:
					target = 105
			if _wall_slammed and _rebound_clock < 41 and index == 8:
				k = 0.18
				target = 3
		if curl:
			var lead := (i >= 7) == (facing > 0)
			if i == 1:
				target = 0
				k = .84 * _step_into_hit
			elif i == 2:
				# Pitch chest-down on prone dive; curl chin on supine floor settle
				# (only after landing so T 3801->3828 flat-back timing stays exact).
				if not _roll_return:
					target = 16.0
					k = .28
				elif pelvis.global_position.y - _ground_y < .30:
					target = -18.0
					k = .28
			elif knee:
				target = (-132 if lead else -108) if _roll_return else (-118 if lead else -110)
				k = .68 if _roll_return else .90
			elif i in [5, 9]:
				target = (65 if lead else 44) if _roll_return else (34 if lead else 22)
				k = .84 if _roll_return else .88
			elif i in [3, 7]:
				target = (63 if lead else 32) if _roll_return else (58 if lead else 96)
				k = .36 if _roll_return else .26
			elif i in [4, 8]:
				target = (82 if lead else 38) if _roll_return else (88 if lead else 56)
				k = .14 if _roll_return else .16
		elif flop_tuck:
			var lead := (i >= 7) == (facing > 0)
			if knee:
				target = -124 if lead else -112
				k = .44 if _sweep_rise else .40
			elif i in [5, 9]:
				target = 42 if lead else 22
				k = .22
			elif i in [3, 7] and _sweep_rise:
				target = 86 if lead else -38
				k = .12
		elif launch_tuck and knee:
			var lead := (i >= 7) == (facing > 0)
			target = -112 if lead else -96
		if strength < 1:
			k = strength
		var delta := deg_to_rad(target * facing) - angle_difference(parent.rotation.z, b.rotation.z)
		var speed := b.angular_velocity.z - parent.angular_velocity.z
		var torque := delta * 1150 * k - speed * (1.3 if knee else 0.8) * sqrt(1150 * k)
		var impulse := Vector3.BACK * torque * dt / (1.0 / b.inertia.z + 1.0 / parent.inertia.z)
		b.apply_torque_impulse(impulse)
		parent.apply_torque_impulse(-impulse)


func _clear_sweep() -> void:
	_slide_speed = 0
	_sweep_rise = false
	_roll_return = 0
	_step_into_hit = 0


func _clear_motion() -> void:
	_scooping = false
	_scoop = 0.0
	_scoop_clock = 0.0
	_flight = Combat.Flight.FREE
	_pop_follow = -1
	_recoil_start = -1
	_clear_sweep()
	_dash_pause = 0
	_dash_chain = false
	_coast_tick = -1
	_air_dash = false
	_dash_tumble = false
	_pending_pop = Vector3.ZERO
	_low_tumble = false
	_curl = false
	_launch_follow = Vector3.ZERO
	_jump_take = -1
	_air_take = -1
	_carry_clock = 0
	_carry_base = null
	_combo_step = 0
	_landing_target = null
	_combo_buffer = &""
	_combo_window = 0
	_weapon_clock = -1
	_blend_ticks = 0
	_throw_roll = false
	_getup_clip = &""
	_hit_state = -1
	_rise_time = 0
	_caught_on_landing = false
	_caught_sole = false
	_halo_age = -1.0
	_end_throw()
	_throw_ring = false
	_strike = &""
	_flying = false
	_jump_clock = -1
	_standing_jump = false
	_turning = false
	_stopping = false
	_plants.clear()
	_last_angles.clear()


func _interrupt(keep_weapon := false) -> void:
	_clear_motion()
	for part in _parts:
		part.gravity_scale = 1
	action = &""
	forget_press()
	_jumping = false
	_release_grip()
	if not keep_weapon:
		_drop()
	if is_instance_valid(held_by):
		held_by._drop()


# Blend the whole bind skeleton into a single rigid load over seven
# video frames. Local offsets preserve the length of every limb.
func _press_overhead(dt: float) -> void:
	_lift_time += dt * 60
	var lift := smoothstep(0, 6 if direction_track else 14, _lift_time)
	var release := smoothstep(12, 20, frame) if action == &"throw" else 0.0
	var anchor := pelvis.global_position + Vector3(facing * (.04 + .78 * release), 1.06 + .12 * release, 0)
	# Frozen links skip the next integration step. Carry them with the
	# holder through takeoff, especially at lower physics rates.
	if _jumping:
		var travel := pelvis.linear_velocity
		if _flight_time == 0:
			travel.y = UP_G * (RISE - dt * .5)
		anchor += travel * dt
	var roll := -facing * PI * .5
	if _direction.y > 0 and action == &"throw":
		roll *= 1.0 - release
	var rotation := Basis(Vector3.BACK, roll)
	for i in carrying._parts.size():
		var link := carrying._parts[i]
		var rest := carrying._rest[i] - carrying._rest[0]
		var start := _lift_start[i].translated(pelvis.global_position)
		link.global_transform = start.interpolate_with(Transform3D(rotation, anchor + rotation * rest), lift)


# G5387–5411. Track the midpoint between the two grips and the
# head-to-belt axis separately. A common impulse moves the load without
# folding its spine. Only the end corrections rotate it, leaving limbs free.
func _carry(dt: float) -> void:
	if overhead_grab:
		_press_overhead(dt)
		return
	# A completed struggle releases this tick. Do not add a support
	# impulse to the independent escape launch when the carrier ticks first.
	if carrying._escape_meter >= .99999:
		return
	var head := carrying.bodies.Head
	var belt := carrying.pelvis
	var center := (head.global_position + belt.global_position) * .5
	var axis := head.global_position - belt.global_position
	var lift := smoothstep(11, 17, _grab_clock)
	var offset := Vector2(.79, .43).lerp(Vector2(0, 1.15), lift)
	var pitch := lerpf(0, 90, lift)
	var swing := _held_swing >= 0
	if action == &"throw":
		# Stay above the crown through the draw. Lower the load only
		# once it is forward of the brim, on the downward bank throw.
		var draw := smoothstep(0, 6, frame)
		var cast := smoothstep(7, 19, frame)
		var down := smoothstep(.1, .7, -_direction.y)
		offset = Vector2(-.32 * draw + 1.29 * cast, 1.15 + .11 * draw)
		offset.x *= 1 - smoothstep(.7, 1, _direction.y)
		offset.y -= down * .77 * smoothstep(12, 20, frame)
		pitch = 90 + 14 * draw - (17 + down * 62) * cast
	elif swing:
		var amount := _sweep_depth(SWEEP_LIFT)
		offset = offset.lerp(Vector2(.78, _ground_y - pelvis.global_position.y - .1), amount)
		pitch -= 180 * _sweep_depth(SWEEP_TURN)
	elif _grab_clock >= 18:
		var fold := smoothstep(17, 23, _grab_clock) * (1 - smoothstep(24, 34, _grab_clock))
		offset += Vector2(.16, -.11) * fold
		# A neutral latch settles diagonally. A forward reach keeps
		# the head and belt level over the two supporting hands.
		if _diagonal_hold:
			var settle := smoothstep(23, 38, _grab_clock)
			pitch -= 40 * settle
			offset.y += .15 * settle
		else:
			pitch += sin(_grab_clock * .35) * 5
	var target := pelvis.global_position + Vector3(offset.x * facing, offset.y, 0)
	var velocity := (head.linear_velocity + belt.linear_velocity) * .5
	# A sweep flips the target by half a turn in a few ticks. Aiming straight at
	# a target behind the body has no turning direction, and the load could go
	# round the wrong way. Lead it by at most 75 degrees, over the front.
	var tilt := Vector3.UP.signed_angle_to(axis, Vector3.BACK)
	var aim := deg_to_rad(pitch * facing)
	if _swept:
		aim = tilt + clampf(aim - tilt, -CARRY_LEAD, CARRY_LEAD)
	var desired := Vector3.UP.rotated(Vector3.BACK, aim) * .64
	var mix := 0.0 if swing else _load.mix
	var feed := Vector3.ZERO
	var lead := Vector3.ZERO
	var twist := 0.0
	var strength := 235.0
	if mix > 0:
		# The hands carry the body past the front of the chest, still level.
		var rest := Vector2(offset.x * facing, offset.y) - HeldLoad.CENTER
		var place := HeldLoad.CENTER + rest.lerp(_load.at, mix)
		target = pelvis.global_position + Vector3(place.x, place.y, 0)
		if _load_side == 0:
			_load_side = facing
		var heading := lerpf(PI / 2 + deg_to_rad(pitch * facing),
				PI / 2 + _load_side * PI / 2 + HeldLoad.hang(_load.at), mix)
		if grounded:
			# Leave room for the half of the body that hangs below its centre.
			target.y = maxf(target.y, _ground_y + .18 + .32 * absf(sin(heading)))
		twist = clampf(angle_difference(atan2(axis.y, axis.x), heading), -LOAD_LEAD, LOAD_LEAD)
		desired = Vector3(cos(heading), sin(heading), 0) * .64
		# Lead the moving goal, or the load trails the stick.
		feed = Vector3(_load.speed.x, _load.speed.y, 0) * mix
		lead = Vector3(_load.push.x, _load.push.y, 0) * mix
		strength *= minf(1.0, _mass / carrying._mass)
	var accel := (target - center) * 680 + (pelvis.linear_velocity + feed - velocity) * 40 + lead
	var step := (accel + Vector3.UP * _world_gravity).limit_length(strength) * dt
	if mix == 0:
		_load_side = 0
	else:
		var floor_hit := _load_floor()
		_check_load_contacts(velocity, dt, floor_hit)
		if not is_instance_valid(carrying):
			return
		if not floor_hit.is_empty():
			# The floor carries the body now. Arms may lift it, not press it in.
			step.y = maxf(step.y, 0.0)
	carrying._push(step)
	var correction := (desired - axis) * 530 - (head.linear_velocity - belt.linear_velocity) * 29
	var couple := correction.limit_length(270) * (1 - mix) * dt / (1.0 / head.mass + 1.0 / belt.mass)
	head.apply_central_impulse(couple)
	belt.apply_central_impulse(-couple)
	if mix > 0:
		_turn_load(twist, mix, dt)
		_brake_load(dt)
	# The support legs bear the load once planted. Transmit the initial
	# catch through the trunk, without repeatedly tipping the carrier.
	if grounded:
		bodies.Torso.apply_central_impulse(-step * carrying._mass * (.12 if _grab_clock < 23 else .04))
	if swing:
		if not _swing_hit:
			_check_held_impact()
		_held_swing += dt * 60
		if _held_swing >= 22:
			_held_swing = -1


## How far a carried sweep is down: 0 overhead, 1 at the floor. back: ticks in which it returns.
func _sweep_depth(back: Vector2) -> float:
	return smoothstep(0, 5, _held_swing) * (1 - smoothstep(back.x, back.y, _held_swing))


## Contacts of a stick-driven load with the floor, walls and rivals. Damage
## comes only from the speed carried into the surface.
func _check_load_contacts(velocity: Vector3, dt: float, floor_hit: Dictionary) -> void:
	# The solver has already braked the load on the contact tick.
	if _load_velocity.length_squared() * exp(-dt / .04) < velocity.length_squared():
		_load_velocity = velocity
	else:
		_load_velocity *= exp(-dt / .08)
	if action != &"":
		return
	var captive := carrying
	if _load.cooldown <= 0 and HeldLoad.damage(-_load_velocity.y) > 0 and not floor_hit.is_empty():
		combat_cue.emit(&"hit", floor_hit.position)
		_load_hurt(-_load_velocity.y)
		return
	var relative := velocity - pelvis.linear_velocity
	if _load.mix < .5 or relative.length() < 4.0:
		return
	if _load.cooldown <= 0:
		for part: RigidBody3D in [captive.bodies.Head, captive.pelvis]:
			var side := signf(_load_velocity.x)
			var hit := _cast_ray(part.global_position, part.global_position
				+ Vector3.RIGHT * side * (.2 + absf(_load_velocity.x) * dt), WORLD)
			if hit.is_empty() or absf(hit.normal.x) < .65:
				continue
			if HeldLoad.damage(absf(_load_velocity.x)) > 0:
				captive.combat_cue.emit(&"wall_slam", hit.position)
				_load_hurt(absf(_load_velocity.x))
				return
	for other: ActiveRagdollFighter in sweep_fighters(captive.pelvis.global_position, captive.bodies.Head.global_position, .2):
		if other == captive or _load_struck.has(other) or is_instance_valid(other.held_by):
			continue
		_load_struck[other] = HeldLoad.COOLDOWN
		spawn_shield = 0.0
		var hard := relative.length() > 8
		var knock := Vector3(clampf(relative.x * .5, -6, 6), 4.5 if hard else 1.3, 0)
		if other.receive_hit(self, HeldLoad.damage(relative.length()), knock, true, false, HitTier.LAUNCH if hard else HitTier.HEAVY_STAGGER):
			combat_cue.emit(&"punch", other.bodies.Torso.global_position)


func _load_hurt(speed: float) -> void:
	_load.cooldown = HeldLoad.COOLDOWN
	_load_velocity = Vector3.ZERO
	spawn_shield = 0.0
	carrying._take_slam(self, HeldLoad.damage(speed))


## Damage that leaves the hold intact.
func _take_slam(source: ActiveRagdollFighter, amount: int) -> void:
	if amount <= 0 or health <= 0 or (team >= 0 and source.team == team):
		return
	var before := health
	health -= amount
	damaged_by.emit(source, before - health)
	impact.emit(health == 0)
	if health == 0:
		combat_cue.emit(&"ko", bodies.Torso.global_position)
		source._drop()


## True while a carrier's right stick swings this body.
func _stick_held() -> bool:
	return is_instance_valid(held_by) and held_by.carrying == self and held_by._load.mix > 0


## Turn the held trunk as one piece about its own centre. A couple on the head
## and belt alone is too weak for the legs it swings, and folds the spine.
func _turn_load(twist: float, mix: float, dt: float) -> void:
	var trunk: Array[RigidBody3D] = [carrying.pelvis, carrying.bodies.Torso, carrying.bodies.Head]
	var states: Array[PhysicsDirectBodyState3D] = []
	var mass := 0.0
	var center := Vector3.ZERO
	var drift := Vector3.ZERO
	for part in trunk:
		var state := PhysicsServer3D.body_get_direct_state(part.get_rid())
		states.append(state)
		mass += part.mass
		center += part.global_position * part.mass
		drift += state.linear_velocity * part.mass
	center /= mass
	drift /= mass
	var inertia := 0.0
	var momentum := 0.0
	for i in trunk.size():
		var arm := trunk[i].global_position - center
		var travel := states[i].linear_velocity - drift
		inertia += trunk[i].inertia.z + trunk[i].mass * (arm.x * arm.x + arm.y * arm.y)
		momentum += trunk[i].inertia.z * states[i].angular_velocity.z + trunk[i].mass * (arm.x * travel.y - arm.y * travel.x)
	var push := twist * LOAD_TURN - momentum / inertia * LOAD_TURN_DAMP
	var most := LOAD_TURN_MAX * minf(1.0, _mass / carrying._mass)
	var change := clampf(push, -most, most) * mix * dt
	for part in trunk:
		part.apply_central_impulse(Vector3.BACK.cross(part.global_position - center) * change * part.mass)
		part.apply_torque_impulse(Vector3.BACK * part.inertia.z * change)
	# Nothing else holds a captive's waist. Keep the back from folding with
	# equal and opposite torques, so the body still hangs over the hands.
	for i in [1, 2]:
		var bend := angle_difference(trunk[i - 1].rotation.z, trunk[i].rotation.z)
		var rate := states[i].angular_velocity.z - states[i - 1].angular_velocity.z
		var brace := Vector3.BACK * (-bend * LOAD_BRACE - rate * LOAD_BRACE_DAMP) * mix * dt \
				/ (1.0 / trunk[i].inertia.z + 1.0 / trunk[i - 1].inertia.z)
		trunk[i].apply_torque_impulse(brace)
		trunk[i - 1].apply_torque_impulse(-brace)
	# The hips have no motor either, and free legs fold up over the head. On film
	# they trail in line with the trunk (4FBm7 224.8-226.6 s).
	for i: int in [5, 9]:
		var thigh := carrying._parts[i]
		var bend := angle_difference(carrying.pelvis.rotation.z, thigh.rotation.z)
		var rate := PhysicsServer3D.body_get_direct_state(thigh.get_rid()).angular_velocity.z - states[0].angular_velocity.z
		var pull := Vector3.BACK * (-bend * LOAD_HIP - rate * LOAD_HIP_DAMP) * mix * dt \
				/ (1.0 / thigh.inertia.z + 1.0 / carrying.pelvis.inertia.z)
		thigh.apply_torque_impulse(pull)
		carrying.pelvis.apply_torque_impulse(-pull)


## Limbs of a whirled body cross up to .3 m in a tick, deeper than a contact
## can push back. Slow each one to arrive at the floor instead of inside it.
func _brake_load(dt: float) -> void:
	for part in carrying._parts:
		# The node caches its velocity. Read the one this tick's pushes made.
		var state := PhysicsServer3D.body_get_direct_state(part.get_rid())
		var fall := -state.linear_velocity.y * dt
		var shape: CapsuleShape3D = part.get_child(0).shape
		var half := part.global_basis * Vector3(0, shape.height * .5 - shape.radius, 0)
		var low := part.global_position - half * signf(half.y)
		# Start above the limb, so one already inside the floor still finds it.
		var above := Vector3(low.x, part.global_position.y + .3, low.z)
		var hit := _cast_ray(above, low + Vector3.DOWN * (shape.radius + maxf(0, fall)), WORLD)
		if hit.is_empty() or hit.normal.y <= .55:
			continue
		# Leave a buried limb rising at no more than 3 m/s.
		var gap := maxf(low.y - shape.radius - hit.position.y, -3.0 * dt)
		if gap < fall:
			part.apply_central_impulse(Vector3.UP * (fall - gap) / dt * part.mass)


func _check_held_impact() -> void:
	var hit := _load_floor()
	if not hit.is_empty():
		_swing_hit = true
		combat_cue.emit(&"hit", hit.position)


## First floor contact under the held body, or empty.
func _load_floor() -> Dictionary:
	# Rotation can put a hand or foot on the floor before the crown.
	for part in carrying._parts:
		var shape: CapsuleShape3D = part.get_child(0).shape
		var axis := part.global_basis.y * (shape.height * .5 - shape.radius)
		var start := part.global_position - axis * signf(axis.y)
		var end := start + Vector3.DOWN * (shape.radius + .02)
		var hit := _cast_ray(start, end, WORLD | PLATFORM)
		if not hit.is_empty() and hit.normal.y > .55:
			return hit
	return {}


func _drop() -> void:
	_held_swing = -1
	_buffered_throw = Vector3.INF
	if is_instance_valid(held_prop):
		held_prop.drop()
	if is_instance_valid(carrying):
		if not _lift_start.is_empty():
			for part in carrying._parts:
				part.freeze = false
				part.linear_velocity = pelvis.linear_velocity
				part.angular_velocity = Vector3.ZERO
			_lift_start.clear()
		carrying.held_by = null
		carrying.knocked_down = true
		carrying._down_time = 0.2
		carrying._hit_state = HitTier.SWEEP_KNOCKDOWN
		carrying._hit_clock = 4
	carrying = null
	_load.reset()
	_load_velocity = Vector3.ZERO
	_load_struck.clear()


func _exit_tree() -> void:
	_drop()
	if is_instance_valid(held_by):
		held_by.carrying = null


func _try_grip() -> void:
	var hand := _tip()
	var hit := _cast_ray(hand + Vector3.UP * 0.26, hand - Vector3.UP * 0.15, PLATFORM)
	if hit.is_empty():
		return
	# Shed the approach velocity along the hanging arm, retain the swing.
	_push(Vector3.DOWN * _velocity().y)
	for part in _parts:
		part.gravity_scale = 1
	_clear_motion()
	_swing_tick = 180
	grip = PinJoint3D.new()
	grip.position = to_local(hand)
	grip.node_a = NodePath("../" + _limb().name)
	grip.node_b = NodePath("../" + str(get_path_to(hit.collider)))
	add_child(grip)
	action = &""
	_jumping = false


func _release_grip() -> void:
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.queue_free()
		grip = null


# Solve the two planar links to a point relative to each shoulder. The
# forward hand carries the physical pin, the support hand slides on the shaft.
func _staff_arm(target: Vector2, lead: bool) -> Vector2:
	var arm := Vector2(6, -37) * PX
	var forearm := Vector2(5, -63.5 if lead else -82.5) * PX
	var a := arm.length()
	var b := forearm.length()
	var d := clampf(target.length(), b - a + 0.04, a + b - 0.002)
	var reach := atan2(target.x, -target.y)
	var shoulder := acos(clampf((a*a + d*d - b*b) / (2*a*d), -1, 1))
	var elbow := acos(clampf((b*b + d*d - a*a) / (2*b*d), -1, 1))
	var side := 1 if lead else -1
	return Vector2(rad_to_deg(reach - shoulder - side * atan2(arm.x, -arm.y)),
		rad_to_deg(reach + elbow - side * atan2(forearm.x, -forearm.y)))


# Both arms for a turning shaft: front upper, front lower, rear upper, rear lower.
func _staff_hands(shaft: Vector2, lean: float, rise: float, grip := INF, ahead := 0.22, near := 1.0) -> Array[float]:
	# Slide across centre at each hand-off so the pinned hand
	# stays above the lower tip through both vertical passes.
	var span := shaft * 0.33
	# The longer forward end needs extra floor clearance as
	# the shaft rotates through the downward vertical.
	var centre := Vector2(ahead, 0.09 + rise + .04 * maxf(0, -shaft.y))
	if is_finite(grip):
		span *= grip
	elif shaft.y < 0:
		span *= -1
	if span.x < 0 and not is_finite(grip):
		span.x = -span.x
		span.y *= 1 - 2 * smoothstep(0, 0.20, span.x)
	var shoulder := Vector2.RIGHT.rotated(deg_to_rad(lean)) * 44 * PX * near
	var front := _staff_arm(centre + span - shoulder, true)
	var back := _staff_arm(centre - span + shoulder, false)
	return [front.x, front.y, back.x, back.y]


func _staff_lead(upper: float, lower: float) -> Vector2:
	return Vector2.RIGHT * 88 * PX + Vector2(6 * PX, -37 * PX).rotated(deg_to_rad(upper)) \
			+ Vector2(5 * PX, -63.5 * PX).rotated(deg_to_rad(lower))


func _staff_support(upper: float, lower: float) -> Vector2:
	var arm := 37 * PX
	var forearm := 63.5 * PX
	var lead := _staff_lead(upper, lower)
	var shaft := Vector2.RIGHT.rotated(held_prop.rotation.z * facing)
	var along := lead.dot(shaft)
	var target := lead - shaft * signf(along) * clampf(absf(along), .3, .69)
	var d := clampf(target.length(), forearm - arm + .01, arm + forearm)
	var reach := atan2(target.x, -target.y)
	var shoulder := acos(clampf((arm*arm + d*d - forearm*forearm) / (2*arm*d), -1, 1))
	var elbow := acos(clampf((forearm*forearm + d*d - arm*arm) / (2*forearm*d), -1, 1))
	return Vector2(rad_to_deg(reach - shoulder), rad_to_deg(reach + elbow))


# Locomotion clocks are in source frames. Walk 23–28 is a stop, and run
# 0–34 is a reversal filmed separately from the 35–55 sprint.
func _blend_start() -> void:
	_blend_from = _last_angles.duplicate()
	_blend_ticks = 4.0 if _blend_from else 0.0


func _locomotion(step: float) -> Motion.Pose:
	var gait := Motion.IDLE if absf(_axis) <= 0.05 else (Motion.RUN if _run else Motion.WALK)
	if _held_turn() and _axis * facing <= 0:
		gait = Motion.RUN # The stick may still be on its way to one of the edges.
	if gait == Motion.IDLE and _gait == Motion.WALK and not _stopping and not (_sticks_live() and _since_run <= FLICK):
		_stopping = true
		_mirror_stop = _motion.right
		_blend_start()
		_gait_clock = 15
	if _stopping and (gait != Motion.IDLE or _gait_clock >= 29):
		_stopping = false
	# A ground turn needs support; past a ledge its drive pulled the body back
	# below the deck against the stick (e.g. left cliff of Ninja Hideout).
	if _turning and (gait != Motion.RUN or _gait_clock >= 35 or not grounded):
		_turning = false
		_blend_start()
		_gait_clock = 0
	if not _stopping and gait != _gait:
		_gait = gait
		_gait_clock = 0
	var tick := _gait_clock if _turning or _stopping else Motion.loop_tick(_gait, _gait_clock)
	if _gait == Motion.WALK and not _stopping:
		var walk := Motion.walk(_gait_clock)
		_gait_clock += step * clampf(absf(_velocity().x) / 4.2, 0.45, 1.25)
		return walk
	_gait_clock += step
	var p := Motion.sample(_gait, tick)
	p.mirror_legs = _stopping and _mirror_stop
	return p


func _gather() -> float:
	if _turning and facing == _turn_from_facing and action == &"":
		return smoothstep(14, 18.5, _gait_clock)
	return 0.0


func _recovery_halo() -> void:
	_caught_sole = true
	_halo_age = 0.0
	var center := pelvis.global_position.lerp(bodies.Torso.global_position, .85 if absf(_slide_speed) > FAST_SWEEP else .35)
	if grounded:
		center.y = maxf(center.y, _ground_y + (.43 if _sweep_rise else .28) * H)
	combat_cue.emit(&"recovery_ring", center)


func _rise_duration() -> int:
	if _getup_clip == Motion.PRONE:
		return 30
	return 28 if _sweep_rise else 51


func _reaction(step: float) -> Motion.Pose:
	if _getup_clip != &"":
		var supine := _getup_clip == Motion.SUPINE
		# At the top of the roll the hands fold back toward the
		# attacker. Turn over the planted foot before returning control.
		if supine and _roll_return and facing != _roll_return and _getup_clock >= 13 - 4 * _step_into_hit:
			_blend_start()
			facing = _roll_return
		elif not supine and _slide_speed * facing < -FAST_SWEEP and _getup_clock >= 23 and _axis * facing < -.5:
			_blend_start()
			facing = -facing
		var catch_tick := 3 if supine else 9
		var pose := Motion.sample(_getup_clip, _getup_clock)
		if not _caught_sole and _getup_clock >= catch_tick:
			_recovery_halo()
		_getup_clock += step
		_rise_time = maxf(0, _rise_time - step / 60)
		if _getup_clock >= _rise_duration() or (absf(_axis) > 0.05 and _getup_clock >= 35):
			_throw_roll = false
			_getup_clip = &""
			_rise_time = 0
		return pose
	if _hit_state == HitTier.LAUNCH and knocked_down:
		# The high launch flashes at the canopy. A short pop flashes on
		# descent, a few frames before the soles reach the floor.
		if not _caught_sole and _launch_speed >= 4.2 * H and _hit_clock >= 76:
			var at_canopy := _launch_speed > 7 * H
			var threshold := (.24 if at_canopy else -.52) * _launch_speed
			if _flight == Combat.Flight.POP:
				threshold = -.92 * _launch_speed
			elif _flight == Combat.Flight.LOFT:
				threshold = .11 * _launch_speed
			if _velocity().y <= threshold:
				_recovery_halo()
		if grounded and _velocity().y <= 0 and _hit_clock >= 76:
			_blend_start()
			_hit_clock = 103
			knocked_down = false
			if not _caught_sole:
				_recovery_halo()
		elif _hit_clock > 92:
			# Keep the airborne curl moving without entering the toe-catch
			# section until we actually meet a support surface.
			var curl := Motion.sample(Motion.HIT, 92 + pingpong(_hit_clock - 92, 10))
			_hit_clock += step
			return curl
	var pose := Motion.sample(Motion.HIT, _hit_clock)
	_hit_clock += step
	if _hit_clock >= [24, 73, 139][_hit_state]:
		_hit_state = -1
		_recoil_start = -1
		_flight = Combat.Flight.FREE
	return pose


func _timeline(dt: float) -> Motion.Pose:
	var step := dt * 60
	if is_instance_valid(grip):
		var swing := Motion.sample(Motion.SWING, _swing_tick)
		if floori(_swing_tick) != floori(_swing_tick + step) and _velocity().length() > 5.0:
			var foot: RigidBody3D = bodies.ShinR if facing > 0 else bodies.ShinL
			combat_cue.emit(&"swing_wake", foot.to_global(Vector3.DOWN * 40 * PX))
		_swing_tick += step
		if _swing_tick >= 364:
			_swing_tick -= 49
		return swing
	if in_hitstun():
		return _reaction(step)
	if _coast_tick >= 0:
		# V2 19148–19190. The pitch peaks twelve ticks after contact.
		if grounded:
			_coast_tick = maxf(_coast_tick, 32)
		var tick := _coast_tick
		_coast_tick += step
		if _coast_tick > 48:
			_coast_tick = -1
		return Motion.sample(Motion.MEDITATE, 259 + tick)
	var base: Motion.Pose
	if _jump_clock >= 0:
		if _jump_clock >= 7 and _jump_clock < 69 and grounded and not _jumping:
			_jump_clock = 69
		if not grounded and _jump_clock >= 65 and _jump_clock < 69:
			_jump_clock = 65
		base = Motion.sample(Motion.JUMP, _jump_clock)
		if _jump_take == 2 and _jump_clock < 24:
			# The release off a swing keeps the swing clip for its first ticks.
			base = Motion.sample(Motion.SWING, _jump_clock - 6 + 365)
		if _standing_jump and _jump_clock >= 6 and _jump_clock < 7 and not _jumping:
			_jumping = true
			grounded = false
			_flight_time = 0
			var launch := Vector3(_velocity().x, UP_G * (RISE + dt * 0.5), 0)
			_launch(launch)
			if carrying:
				carrying._launch(launch)
		_jump_clock += step
		if _jump_clock >= 83:
			_jump_clock = -1
			_jump_take = -1
			_standing_jump = false
	else:
		base = _locomotion(step)
	if held_prop and held_prop.braced and (action in [&"", &"grab"] or action == &"throw" and _slung):
		# The hand can dip during pickup. Keep the hull centred on
		# the pin until the lift clears the floor.
		if _carry_clock >= CARRY_LIFT_TICKS and held_prop.global_position.y > _ground_y + .84:
			held_prop.seat_rim()
	if has_melee_weapon() and _weapon_pause > 0:
		_weapon_pause = maxf(0, _weapon_pause - step)
		if _weapon_clock >= 0 and _motion:
			return _motion
	var special := _special_pose(step, base)
	if special and not guarding_slam():
		return special
	if action == &"guard" or guarding_slam():
		var tick := _guard_age - step
		if not _hold:
			tick = 62 + maxf(0, frame - 3 - step)
		elif tick >= 21:
			tick = 21 + fposmod(tick - 21, 29)
		return Motion.sample(Motion.BLOCK, tick)
	if (action == &"grab" and not (_hold and not grounded) and not held_prop) or (carrying and action != &"throw"):
		var pose := Motion.sample(Motion.GRAB, _grab_clock)
		_grab_clock += step
		if _grab_clock >= 84:
			_grab_clock = 48
		return pose
	if _weapon_clock >= 0 and is_instance_valid(held_prop) and held_prop.kind == &"staff":
		# A light stick sweep leaves the walking and jumping legs in control.
		var pose := Motion.sample(Motion.STAFF, _weapon_clock) if _staff_turn else base
		if _staff_turn:
			# Compensate for the shaft motor's ~45 ms response time.
			var next := Motion.sample(Motion.STAFF, _weapon_clock + 2.5)
			held_prop.swing(Vector2.from_angle(deg_to_rad(next.bearing("wrist_L") * facing)))
			var shaft := deg_to_rad(pose.bearing("wrist_L") * facing)
			held_prop.angular_velocity.z = clampf(angle_difference(held_prop.rotation.z, shaft) * 60 / step, -28, 28)
		_weapon_clock += step
		if _weapon_clock >= 54:
			_weapon_clock = -1
			if _staff_turn:
				held_prop.swing(Vector2.RIGHT)
		return pose
	if _strike == &"":
		return base
	var tick := _strike_clock
	if not _flying or tick < 33 or grounded:
		_strike_clock += step
	if _strike == &"kick_heavy" and not _flying:
		tick += 21
	return Motion.sample(_strike, tick)


func _special_pose(step: float, base: Motion.Pose) -> Motion.Pose:
	var t := _action_tick
	if _air_take >= 0:
		return Motion.timed(Motion.AERIAL, _air_take, t, _window(), [12, 39, 106][_air_take])
	match action:
		&"taunt", &"victory":
			return Motion.sample(Motion.TAUNT, t + (57 if action == &"victory" else 0))
		&"lightning_ball":
			if t <= 18:
				return Motion.sample(Motion.LIGHTNING, t + minf(_held_frames, 18))
			return Motion.sample(Motion.LIGHTNING, remap(t, 18, 24, 37, 55) if t < 24 else minf(72, 55 + t - 24))
		&"slam":
			# V2 20127–20159. Hold the low gather, then a single
			# continuous rise, a short apex and a rapid downstroke.
			var tick := 73 + clampf(t - SLAM_GATHER, 0, 24)
			if t >= 51:
				tick = remap(t, 51, 60, 97, 105) if t < 60 else remap(t, 60, 83, 105, 140)
			return Motion.sample(Motion.LIGHTNING, minf(140, tick))
		&"meditate":
			var tick := t if t < 188 else 24 + fposmod(t - 24, 164)
			if _next_pulse == INF:
				tick = minf(238, remap(t, 64, 87, 188, 238))
			return Motion.sample(Motion.MEDITATE, tick)
		&"firefly":
			var tick := remap(t, 0, 4, 239, 253)
			if t >= 4:
				tick = remap(t, 4, _dash_end, 253, 259) if t < _dash_end else remap(t, 26, 37, 259, 321)
			return Motion.sample(Motion.MEDITATE, tick)
		&"throw":
			if _throw_take >= 0:
				return Motion.timed(Motion.PROP_THROW, _throw_take, t, _window(), [16, 55, 99, 125][_throw_take])
	if not is_instance_valid(held_prop):
		_carry_clock = 0
		_weapon_clock = -1
		return null
	if held_prop.kind in [&"nunchaku", &"fish"] and _weapon_clock >= 0:
		var fish := held_prop.kind == &"fish"
		var duration := 48 if _whip_cross and _whip_turn else 40
		if fish:
			duration = 52 if _whip_turn else (21 if _whip_cross else 33)
		var sample_tick := _weapon_clock * 21.0 / duration if fish else minf(_weapon_clock, 39)
		var pose := Motion.sample(Motion.WHIP, sample_tick + (40 if fish else 0))
		if _whip_turn:
			var keys := FISH_ARC if fish else (CROSS_ARC if _whip_cross else BATON_ARC)
			var at := minf((_weapon_clock + 1.5) * 0.5, keys.size() - 1)
			var angle := lerpf(keys[floori(at)], keys[ceili(at)], fmod(at, 1))
			var axis := Vector2.from_angle(deg_to_rad(angle))
			held_prop.swing(Vector2(axis.x * facing, axis.y))
		_weapon_clock += step
		if _weapon_clock >= duration:
			_weapon_clock = -1
		return pose
	if held_prop.kind in [&"clay_pot", &"gold_pot", &"crate"] and action in [&"", &"grab"]:
		# The take turns at 34. Rock through its steady section while the
		# locomotion clock continues to supply the legs and sole contacts.
		_carry_base = base
		var tick := 9 + _carry_clock
		if tick > 22:
			tick = 22 + pingpong(tick - 22, 12 if absf(_axis) > 0.05 else 4)
		_carry_clock += step
		var pose := Motion.sample(Motion.CARRY, tick)
		pose.left = base.lead_planted()
		pose.right = base.rear_planted()
		return pose
	return null


# Absolute bearings from the vertical, positive counterclockwise. Send these
# through the same hinge limits and impulse controller as the measured poses.
func _blend_air(start: Array[float], finish: Array[float], weight: float) -> Array[float]:
	for i in start.size():
		start[i] = lerpf(start[i], finish[i], weight)
	return _oriented(start)


func _aerial_pose(aim: float) -> Array[float]:
	var t := _action_tick
	var gather: Array[float] = [-5, -14, -5, -25, 81, 39, -42, 32, 127, 73, -28]
	if _air_take == 1:
		# qDT 3052–3066. Heel leads, rear knee folds under the belt.
		var drive := smoothstep(0, 4, t) * (1 - smoothstep(9, 15, t))
		return _blend_air(gather, [14, 43, 23, -24, 74, 41, -56, 32, 129, 81 + aim, 74 + aim], drive)
	# rAC 2496–2500, 2513–2518. Return to the ribs between reaches.
	var first := 1 - smoothstep(6, 10, t)
	var second := smoothstep(12, 15, t) * (1 - smoothstep(19, 23, t))
	var pitch := lerpf(-56, -76, second)
	var arm := clampf(105 + aim - second * 16, 20, 169 + pitch)
	return _blend_air(gather, [pitch + 29, pitch, pitch + 19, -65, -34, -42, -60,
		arm, arm + 7, 46, -22], maxf(first, second))


func _swing_pose() -> Array[float]:
	# Measure the actual radius instead of playing a rotation on a
	# timer. The wrist pin stays put when a pump reverses direction.
	var r := pelvis.global_position - grip.global_position
	var roll := rad_to_deg(atan2(r.x, -r.y)) * facing
	var bend := lerpf(72, 9, smoothstep(210, 243, _swing_tick))
	var chains: Array[float] = [0, 0, 7, 157, 169, bend * .5, -bend * .5, -164, -178, bend * .65, -bend * .35]
	for i in chains.size():
		chains[i] += roll
	return _oriented(chains)


# The grip and the outer cap peak at different times. Lead the arm
# motors by two ticks and allow the hanging link to follow the wrist.
func _whip_pose(angles: Array[float]) -> Array[float]:
	var t := _motion.tick + 2
	if _motion.tick >= 40:
		t = (_motion.tick - 40) * 52.0 / 21.0 + 2
		var hoist := smoothstep(0, 11, t)
		var coil := smoothstep(14, 24, t)
		var slap := smoothstep(29, 37, t)
		var settle := smoothstep(40, 52, t)
		angles[1] = 34 * hoist - 14 * coil - 45 * slap + 17 * settle
		angles[3] = -22 - 47 * hoist + 37 * slap
		angles[4] = 68 - 92 * hoist + 83 * slap
		angles[7] = 34 + 80 * hoist - 61 * coil + 24 * slap - 53 * settle
		angles[8] = 102 + 46 * hoist - 22 * coil - 27 * slap - 31 * settle
		if _whip_turn:
			# Keep the fist high as the cheek swings down past the knee.
			angles[7] += 23 * settle
			angles[8] += 47 * settle
	elif _whip_cross and _whip_turn:
		var reach := smoothstep(0, 10, t) - smoothstep(25, 34, t)
		var lift := smoothstep(21, 32, t)
		angles[1] = 8 - 47 * reach
		angles[3] = -25 - 126 * reach - 114 * smoothstep(31, 39, t)
		angles[4] = 72 - 236 * reach - 220 * smoothstep(31, 39, t)
		angles[7] = 40 + 34 * reach + 95 * lift
		angles[8] = 114 - 58 * reach + 61 * lift
	else:
		var raise := smoothstep(3, 11, t) - smoothstep(13, 22, t)
		var low := smoothstep(21, 32, t) - smoothstep(34, 42, t)
		angles[1] = -17 + 6 * raise + 12 * low
		angles[3] = -4 - 16 * raise
		angles[4] = 110 + 14 * raise
		angles[7] = 78 + 63 * raise - 84 * low
		angles[8] = 91 + 66 * raise - 68 * low
	angles[0] = angles[1] * .29
	angles[2] = angles[1] * .82
	if grounded and absf(_axis) < .05:
		angles[5] = 6
		angles[6] = -12
		angles[9] = 23
		angles[10] = -3
	return _oriented(angles)


# A moving solid can trap a low, rigid shin between itself and the
# floor. Keep the yielding high stance while subject to those contacts.
func _bow_guard() -> bool:
	return action == &"guard" and not (pelvis.collision_mask & MOVING)


func _pose() -> Array[float]:
	if direction_track and direction_track.pose:
		return _oriented(direction_track.pose.duplicate())
	if _motion.clip == Motion.SWING and is_instance_valid(grip):
		return _swing_pose()
	if _pop_follow >= 7:
		return _oriented(Combat.pass_under(_pop_follow))
	if _sweep_rise and _motion.clip in [Motion.PRONE, Motion.SUPINE]:
		var prone := _motion.clip == Motion.PRONE
		var lead := _step_into_hit * 7 if not prone else 0.0
		var turned := (_motion.tick >= 23 and facing * _slide_speed > 0) if prone else (_roll_return != 0 and facing == _roll_return)
		return _oriented(Combat.rise(_motion.tick + lead, prone, turned))
	if _motion.clip == Motion.HIT:
		if _recoil_start >= 0:
			return _oriented(Combat.flinch(_motion.tick - _recoil_start))
		if _flight != Combat.Flight.FREE:
			if knocked_down:
				return _oriented(Combat.flight(_hit_clock - 73, _flight == Combat.Flight.LOFT))
			return _oriented(Combat.flinch(0))
	var pose_angles := _motion.targets()
	if juggle and action == &"heavy_punch":
		var sweep := sin((frame - 5) * PI / 4)
		return _oriented([-5, -13, 0, 16, 95, -6, -43, 89 + sweep * 31, 130 + sweep * 25, 48, -18])
	if overhead_grab and carrying:
		var pose := Motion.Pose.performance_key(Motion.PRESS, _lift_time)
		if action == &"throw":
			var release := smoothstep(12, 20, frame)
			for arm in [3, 4, 7, 8]:
				pose[arm] = lerpf(pose[arm], 91, release)
		if not grounded:
			pose[5] = 34
			pose[6] = -68
			pose[9] = 75
			pose[10] = -42
		return _oriented(pose)
	if _motion.clip == Motion.WHIP and held_prop and held_prop.short_swing:
		return _oriented(Motion.Pose.performance_key(Motion.SHORT_SWING, _weapon_clock))
	if holding_prop and action != &"throw" and Motion.directed_take == &"fish_arc":
		pose_angles[7] = -16
		pose_angles[8] = 60
		return _oriented(pose_angles)
	if _air_take == 0 and Motion.directed_take == &"air_punch":
		return _oriented([-5, -16, 4, -50, 28, 45, -72, 106, 115, 91, -34])
	var lean := pose_angles[1]
	var head := pose_angles[2]
	if _motion.clip == Motion.SUPINE and not _sweep_rise and _motion.tick < 24:
		# Never drive the chest back toward the floor the body has already
		# left: T 13990-14040 shows a monotonic trunk rise from flat.
		var floor_lean := _roll_lean - GETUP_RAMP * _motion.tick
		lean = minf(lean, floor_lean)
		head = minf(head, floor_lean + 6.0)
	if _motion.clip == Motion.SUPINE and _sweep_rise and _motion.tick < 12:
		var lead := _roll_lead * (1.0 - smoothstep(4, 12, _motion.tick))
		var roll := Motion.sample(Motion.SUPINE, _motion.tick + lead).targets()
		lean = roll[1]
		head = roll[2]
	if _motion.clip == Motion.SUPINE and not _sweep_rise:
		# The chest swings past the keyed lean on the pelvis' momentum. Aim
		# behind the keys through the crest so the measured peak is ~+12 deg.
		lean += GETUP_TRIM * smoothstep(18, 27, _motion.tick) * (1.0 - smoothstep(30, 42, _motion.tick))
	if _motion.clip == Motion.HIT and _motion.tick < 24 and _stagger_speed != 0:
		# Catch a light projectile on the rear foot without folding at the waist.
		lean = minf(lean, 25) * (1 - smoothstep(14, 23, _motion.tick))
	if _motion.clip == Motion.IDLE and action == &"" and not holding_prop and not held_prop:
		# Center the load over the soles at rest.
		lean += 2.5
		head += 5
	var rear_upper := pose_angles[3]
	var rear_lower := pose_angles[4]
	var rear_thigh := pose_angles[5]
	var rear_shin := pose_angles[6]
	var upper := pose_angles[7]
	var lower := pose_angles[8]
	var thigh := pose_angles[9]
	var shin := pose_angles[10]
	if _turning and _motion.clip == Motion.RUN and action == &"" and facing != _turn_from_facing:
		# The leg hinges follow their targets a few ticks late, so the
		# stride opening landed after the frame. Aim the legs
		# ahead by the follow lag; trunk and belt stay on the true clock.
		var lead := TURN_LEG_LEAD * smoothstep(19, 22, _motion.tick) * (1.0 - smoothstep(28, 34, _motion.tick))
		if lead > 0.0:
			var ahead := Motion.sample(Motion.RUN, minf(34.0, _motion.tick + lead)).targets()
			rear_thigh = ahead[5]
			rear_shin = ahead[6]
			thigh = ahead[9]
			shin = ahead[10]
	if _motion.clip == Motion.HIT and _caught_on_landing:
		# T 6694–6708. A kick interrupts the toe catch. Keep the head
		# behind the hips until the second shoe comes down.
		var arch := smoothstep(0, 7, _motion.tick) * (1 - smoothstep(19, 24, _motion.tick))
		lean = lerpf(lean, 84, arch)
		head = lerpf(head, 96, arch)
		upper = lerpf(upper, 89, arch)
		lower = lerpf(lower, 93, arch)
		thigh = lerpf(thigh, 79, arch)
		shin = lerpf(shin, -8, arch)
		rear_upper = lerpf(rear_upper, 31, arch)
		rear_lower = lerpf(rear_lower, 17, arch)
	if _motion.clip == Motion.JUMP and _jumping:
		# Advance the rapidly moving thighs to account for their inertia.
		var next := Motion.sample(Motion.JUMP, minf(_motion.tick + 2.5, 65)).targets()
		thigh = next[9]
		rear_thigh = next[5]
	if _motion.clip == Motion.JUMP and _jumping and _motion.tick >= 52:
		thigh += lerpf(-15, 21, smoothstep(57, 62, _motion.tick))
	if _motion.clip == Motion.JUMP and not _standing_jump and _jumping:
		# Brace the upper body into the travel direction on running jumps.
		var curl := smoothstep(22, 29, _motion.tick) * (1.0 - smoothstep(40, 52, _motion.tick))
		lean = lean * 0.19 + 48 * curl
		head = head * 0.12 - 15 * curl
		curl *= 0.55
		thigh = lerpf(thigh, 118, curl)
		rear_thigh = lerpf(rear_thigh, 105, curl)
		shin = lerpf(shin, -12, curl)
		rear_shin = lerpf(rear_shin, -25, curl)
		upper = lerpf(upper, 120, curl)
		lower = lerpf(lower, 156, curl)
		rear_upper = lerpf(rear_upper, -110, curl)
		rear_lower = lerpf(rear_lower, -162, curl)
	if _motion.clip == Motion.JUMP and _jumping and _run and absf(_axis) > .05 and _motion.tick < 22:
		# The chin stays above the collar as the front knee comes up.
		var drive := 1 - smoothstep(15, 22, _motion.tick)
		lean = lerpf(lean, -15, drive)
		head = lerpf(head, -7, drive)
		thigh = lerpf(thigh, 72, drive)
		shin = lerpf(shin, -15, drive)
		rear_thigh = lerpf(rear_thigh, 9, drive)
		rear_shin = lerpf(rear_shin, -29, drive)
		upper = lerpf(upper, 32, drive)
		lower = lerpf(lower, 119, drive)
		rear_upper = lerpf(rear_upper, -32, drive)
		rear_lower = lerpf(rear_lower, 55, drive)
	if _motion.clip == Motion.RUN and _turning:
		var turn_weight := smoothstep(0, 8, _motion.tick)
		lean *= turn_weight
		head = lerpf(0, clampf(head, -20, 20), turn_weight)
	var aim := rad_to_deg(atan2(_direction.y, absf(_direction.x)))
	match _motion.clip:
		Motion.AERIAL:
			if _air_strike():
				return _aerial_pose(aim)
			if _air_take == 2 and _action_tick >= 34 and _action_tick < 55:
				var fold := smoothstep(34, 37, _action_tick) * (1 - smoothstep(50, 55, _action_tick))
				return _blend_air(pose_angles, [-56, -83, -70, 148, 153, -52, -88, -20, -24, -44, -77], fold)
			if _air_take == 1:
				if _motion.tick < 43:
					pose_angles[10] = Motion.sample(Motion.AERIAL, _motion.tick + 0.35).targets()[10]
				aim -= 6 * smoothstep(37, 41, _motion.tick)
			if _air_take != 2:
				var limb := 9 if _air_take == 1 else 7
				pose_angles[limb] += aim
				pose_angles[limb + 1] += aim
			return _oriented(pose_angles)
		Motion.CARRY:
			var gait := _carry_base.targets()
			for i in [5, 6, 9, 10]:
				pose_angles[i] = gait[i]
			if not held_prop.braced:
				return _oriented(pose_angles)
			# T3965 pickup fold, T3977–3989 front-facing bracket. The
			# two forearms turn in toward the rim as the feet pass.
			var fold := 1 - smoothstep(0, CARRY_LIFT_TICKS, _carry_clock)
			var land := _carry_landing()
			lean = -5 - 29 * fold - 23 * land
			pose_angles[0] = lean * .4
			pose_angles[1] = lean
			pose_angles[2] = lean * .26
			# rAC 01:06.5. Elbows low, so a pot rides on the belly under the chin.
			# A crate hangs deeper below its rim and keeps the higher hold.
			var hold := CRATE_HOLD if held_prop.kind == &"crate" else POT_HOLD
			pose_angles[7] = lerpf(hold[0], -76, fold)
			pose_angles[8] = lerpf(hold[1], -137, fold)
			pose_angles[3] = lerpf(hold[2], 67, fold)
			pose_angles[4] = lerpf(hold[3], 139, fold)
			if grounded:
				var bend := maxf(fold, land)
				pose_angles[5] = lerpf(gait[5], 23, bend)
				pose_angles[6] = lerpf(gait[6], -52, bend)
				pose_angles[9] = lerpf(gait[9], 66, bend)
				pose_angles[10] = lerpf(gait[10], -32, bend)
			return _oriented(pose_angles)
		Motion.PROP_THROW:
			if _throw_take == 0 and not _slung:
				# Push from the belly hold. Lead the physical wrist by a few ticks.
				var extension := smoothstep(1, 6, _action_tick) * (1 - smoothstep(14, 24, _action_tick))
				pose_angles[7] = lerpf(-22, 75, extension)
				pose_angles[8] = lerpf(68, 89 + aim, extension)
				pose_angles[3] = lerpf(12, 65, extension)
				pose_angles[4] = lerpf(94, 92 + aim, extension)
			elif _throw_take == 0:
				var hold := CRATE_HOLD if held_prop and held_prop.kind == &"crate" else POT_HOLD
				return _oriented(Combat.sling(frame, aim, hold, _sling_stride))
			elif _throw_take == 1:
				# Q6 3367–72. Draw behind the near shoulder, extend past
				# the brim, then let the hand fall before returning to guard.
				var lift := smoothstep(37, 49, _motion.tick)
				var snap := smoothstep(48, 55, _motion.tick)
				var drop := smoothstep(55, 62, _motion.tick)
				var settle := smoothstep(62, 77, _motion.tick)
				pose_angles[7] = 25 + 115 * lift + (aim - 55) * snap - (aim + 65) * drop + 10 * settle
				pose_angles[8] = 94 + 106 * lift + (aim - 110) * snap - (aim + 50) * drop + 54 * settle
			elif _throw_take == 2:
				var load := smoothstep(84, 91, _motion.tick)
				var cast := smoothstep(91, 99, _motion.tick)
				var recover := smoothstep(102, 110, _motion.tick)
				pose_angles[1] = 15 * load - 42 * cast + 24 * recover
				pose_angles[0] = pose_angles[1] * .4
				pose_angles[2] = pose_angles[1] * .72
				pose_angles[7] = 16 - 54 * load + 122 * cast - 46 * recover
				pose_angles[8] = 96 + 48 * load - 49 * cast + 30 * recover
				pose_angles[3] = -44 + 100 * cast - 68 * recover
				pose_angles[4] = 54 + 30 * cast + 32 * recover
				if held_prop:
					var pitch := 24 * load + (aim - 24) * cast
					if _direction.y < -.95:
						pitch = -5 * cast
					# Both ends are alike. Point the nearer one, or the shaft leaves half turned.
					var line := Vector2.from_angle(deg_to_rad(pitch * facing))
					held_prop.swing(line if line.dot(Vector2.from_angle(held_prop.rotation.z)) >= 0 else -line)
			return _oriented(pose_angles)
		Motion.WHIP, Motion.TAUNT, Motion.LIGHTNING, Motion.MEDITATE:
			if action == &"slam":
				var lift := smoothstep(27, 44, frame)
				var drop := smoothstep(47, 57, frame)
				for i in [3, 7]:
					var side := 1 if i == 7 else -1
					pose_angles[i] = side * (43 + 112 * lift - 160 * drop)
					pose_angles[i + 1] = side * (5 + 157 * lift - 190 * drop)
			if action == &"lightning_ball" and _action_tick >= 24:
				# Push along the throw, easing out of the lean over six video frames.
				var elapsed := _action_tick - 24
				var relax := smoothstep(0, 12, elapsed)
				var pitch := clampf(aim, -35, 35) * (1 - relax) + 6
				lean = lerpf(-16, 0, relax)
				return _oriented([lean * 0.4, lean, lean * 0.5,
					80 + pitch - relax * 28, 98 + pitch - relax * 15, 4, -18,
					87 + pitch - relax * 24, 92 + pitch - relax * 12, 22, -4])
			if _motion.clip == Motion.WHIP and (_whip_turn or (_whip_cross and _motion.tick >= 40)):
				return _whip_pose(pose_angles)
			if _coast_tick >= 0:
				var dive := smoothstep(0, 11, _coast_tick)
				var skim := smoothstep(13, 31, _coast_tick)
				var rise := smoothstep(32, 45, _coast_tick)
				var pitch := -87 - 46 * dive + 31 * skim + 116 * rise
				var boot := pitch + 12 + 22 * skim
				return _oriented([pitch + 8, pitch, pitch + 5, pitch + 31, pitch + 7,
					boot, boot - 28, pitch + 105 - 71 * dive, pitch + 129 - 104 * dive, boot + 8, boot - 27])
			if action == &"firefly" and frame <= _dash_end:
				if _air_dash and frame > 1:
					var fly := smoothstep(1, 7, frame)
					var pitch := lerpf(-16, -85, fly) + aim
					var boot := pitch - 6
					return _oriented([pitch + 8, pitch, pitch + 10, pitch - 6, pitch - 13,
						boot, boot - 12, 79 + aim, 90 + aim, boot + 18, boot])
				# Aim the fist along the dash even when the reference turns
				# past vertical. Keep its arm on the forward shoulder arc.
				var tilt := minf(0, lean) + aim
				pose_angles[0] = tilt - clampf(tilt * 0.6, -37, 37)
				pose_angles[1] = tilt
				pose_angles[2] += aim
				pose_angles[7] = 89 + aim
				pose_angles[8] = 92 + aim
			return _oriented(pose_angles)
	if _strike != &"":
		if _strike == Motion.COMBO:
			if action == &"kick":
				return _oriented(Combat.kick(frame, aim, _combo_step % 2 == 1))
			if _combo_step == STRING_A.size() - 1 and not _combo_extended:
				return _oriented(Combat.uppercut(frame, aim))
			if _landing_target and _combo_extended and _combo_step in [1, 2]:
				return _oriented(Combat.intercept(frame, aim, _combo_step == 1))
			return _oriented(Combat.punch(frame, aim, _combo_step % 2 == 1))
		elif _strike.begins_with("punch"):
			if _strike == &"punch_heavy":
				return _oriented(Combat.heavy_punch(frame, aim))
			if _jumping:
				lean -= 12
			upper += aim
			lower += aim
		elif not _flying:
			if _strike == &"kick_light" and _landing_target and frame > 10:
				return _oriented(Combat.kick(frame - 3, aim, false))
			if _strike == &"kick_light" and _motion.tick >= 12:
				thigh -= 75 * smoothstep(10, 14, _motion.tick)
				shin = thigh - lerpf(25, 95, smoothstep(12, 16, _motion.tick))
			if _strike == &"kick_light" and _motion.tick <= 10:
				shin = Motion.sample(_strike, _motion.tick + 1.25).targets()[10]
				# Lead the shin from the hip so the knee can stay inside its stop.
				thigh += 32 * smoothstep(0, 6, _motion.tick)
			thigh += aim
			shin += aim
			if _strike == &"kick_heavy":
				# Hold through the orb, then pull the knee back before
				# returning control at the end of the existing window.
				var hold := minf(frame, 11) + maxf(0, frame - 16) * 1.75
				return _oriented(Combat.kick(hold, aim * .28, false))
		elif _flying and _motion.tick >= 21:
			# V2 3053–3063. Fold the trailing boot under the counter-
			# leaning hip, then open it for the first landing contact.
			var tuck := smoothstep(21, 25, _motion.tick) * (1 - smoothstep(29, 35, _motion.tick))
			rear_thigh = lerpf(rear_thigh, 18, tuck)
			rear_shin = lerpf(rear_shin, -66, tuck)
	elif action != &"" and _motion.clip not in [Motion.BLOCK, Motion.GRAB]:
		# Two-handed tools, powers and grips need a stable shoulder base.
		lean = -12.0 * absf(_axis) * (1.0 if _run else WALK / RUN)
		head = lean * 0.4
		upper = 43
		lower = 132
		rear_upper = -5
		rear_lower = 129
		thigh = 34
		shin = -2
		rear_thigh = 3
		rear_shin = -28
		if not grounded:
			thigh = 60
			shin = -20
			rear_thigh = -12
			rear_shin = -50
			rear_upper = -50
			rear_lower = -75
	if free_pose and action == &"" and not _sticks_live():
		upper = pose_sticks.x
		lower = upper + 12
		rear_upper = pose_sticks.y
		rear_lower = rear_upper - 12

	if _turning and _motion.clip == Motion.RUN and action == &"":
		# Keep upper-body turn lag without whipping into a stiff ~39 deg
		# backward board while the belt is elevated through the turn.
		# Keep the clamp window (peak lag ~+33 deg)
		# and keep the head over the shoulders like the grounded squat.
		var lag := smoothstep(15, 22, _motion.tick) * (1.0 - smoothstep(28, 34, _motion.tick))
		lean = lerpf(lean, clampf(lean, -29.0, 29.0), lag)
		head = lerpf(head, lean * 0.60, lag * 0.6)
		if facing != _turn_from_facing:
			# The torso snaps from +33 to -8 deg in 4 ticks; the
			# trunk hinge trails its target ~3 ticks, so aim ahead on the rebound.
			var rebound := smoothstep(28, 31, _motion.tick) * (1.0 - smoothstep(38, 44, _motion.tick))
			if rebound > 0.0:
				var ahead := Motion.sample(Motion.RUN, _motion.tick + TURN_TORSO_LEAD).targets()
				lean = lerpf(lean, ahead[1], rebound)
				head = lerpf(head, ahead[2], rebound)
		thigh = lerpf(thigh, thigh * 0.82, lag * 0.4)
		shin = lerpf(shin, thigh - 22.0, lag * 0.5)

	if _motion.clip == Motion.GRAB and grounded and not carrying and _direction.y >= -.3:
		var reach := smoothstep(4, 11, _motion.tick)
		lean = lerpf(5, -12, reach)
		return _oriented([lean * .4, lean, -4, 35 + 50 * reach, 132 - 30 * reach,
			12, -32, 42 + 21 * reach + aim, 132 - 10 * reach + aim, 55, -16])
	if carrying and _motion.clip == Motion.GRAB:
		var t := _motion.tick
		var fold := smoothstep(14, 21, t) * (1 - smoothstep(23, 33, t))
		var press := smoothstep(12, 19, t)
		var sweep := _sweep_depth(SWEEP_LIFT)
		lean = -7 - 60 * fold - 25 * sweep
		head = -3 - 22 * fold
		rear_upper = lerpf(80, 135, press) - 58 * fold - 115 * sweep
		rear_lower = lerpf(119, 201, press) - 17 * fold - 143 * sweep
		upper = lerpf(107, 128, press) - 61 * fold - 115 * sweep
		lower = lerpf(125, 183, press) - 26 * fold - 142 * sweep
		if _jumping:
			thigh = 81
			shin = -15
			rear_thigh = 42
			rear_shin = -48
		elif t >= 40 and absf(_axis) > .05:
			var legs := Motion.walk(_gait_clock).targets()
			rear_thigh = legs[5]
			rear_shin = legs[6]
			thigh = legs[9]
			shin = legs[10]
		else:
			# rAC 5423: once the captive is up the feet are planted well apart.
			# The rear knee picks its foot up so it can step there.
			var brace := smoothstep(33, 42, t)
			var step := smoothstep(30, 34, t) * (1 - smoothstep(38, 43, t))
			thigh = lerpf(39 + 47 * fold, 30, brace)
			shin = lerpf(-10 - 18 * fold, 8, brace)
			rear_thigh = lerpf(2 + 20 * fold, -24, brace)
			rear_shin = lerpf(-32 - 19 * fold, -34, brace) - 62 * step
		return _oriented([lean * .48, lean, head, rear_upper, rear_lower, rear_thigh, rear_shin, upper, lower, thigh, shin])

	var aim_angle := aim
	var pose := &"guard" if guarding_slam() else action
	if action != &"":
		var window := _window()
		if frame > window.x + window.y and not (action == &"meditate" and _next_pulse != INF):
			pose = &""
	match pose:
		&"grab":
			if _motion.clip == Motion.GRAB:
				if _motion.tick < 12:
					upper += aim
					lower += aim
				if grounded and not carrying:
					var reach := smoothstep(7, 11, _motion.tick)
					upper = lerpf(upper, 94 + aim, reach)
					lower = lerpf(lower, 88 + aim, reach)
				return _oriented([pose_angles[0], lean, head, rear_upper, rear_lower, rear_thigh, rear_shin, upper, lower, thigh, shin])
			lean -= 13
			upper = 89 + aim_angle
			lower = 92 + aim_angle
		&"guard":
			if _bow_guard():
				return _oriented(Combat.guard(aim, _hold))
			if _hold and _guard_age > 5:
				var high := Motion.sample(Motion.BLOCK, 53 + fposmod(_guard_age, 7)).targets()
				var mix := clampf(aim / 80, 0, 1)
				var drop := minf(aim, 0) * 0.85
				upper = lerpf(upper, high[7], mix) + drop
				lower = lerpf(lower, high[8], mix) + drop
				rear_upper = lerpf(rear_upper, high[3], mix) + drop
				rear_lower = lerpf(rear_lower, high[4], mix) + drop
		&"throw":
			upper = 164 if frame <= 3 else 78
			if holding_prop and frame > 3:
				upper += aim * 0.5 * smoothstep(45, 90, aim)
			lower = upper + 14
	if action == &"throw" and not _prop_throw:
		return _oriented(Combat.heave(frame, smoothstep(0, .7, -_direction.y)))
	if holding_prop and action != &"throw":
		lean = 0
		head = 0
		upper = 164
		lower = 181
	if is_instance_valid(held_prop) and action != &"throw":
		if held_prop.kind == &"staff":
			if _motion.clip != Motion.STAFF or not _staff_turn:
				if _motion.clip == Motion.JUMP:
					# T 80.00-80.44 s. The trunk stays over the shaft in the air
					# and folds straight into the landing.
					lean = minf(lean, STAFF_AIR_LEAN)
				if grounded:
					# A hand on the shaft leans into it. A full swing stands tall.
					var wind := clampf(held_prop.angular_velocity.z * facing / 10, -1, 1) * (1 - _staff_quick)
					wind *= 1 - _staff_upright
					lean += 16 * wind
					thigh += 22 * absf(wind)
					shin -= 11 * absf(wind)
				upper = 23 + 62 * absf(sin(held_prop.rotation.z))
				lower = 125 + 35 * absf(sin(held_prop.rotation.z))
				var support := _staff_support(upper, lower)
				rear_upper = support.x
				rear_lower = support.y
				var spread := maxf(staff_lift, _staff_run)
				if spread < .05:
					# Start the turn from the half the front hand already holds.
					var ahead := _staff_lead(upper, lower) + Vector2.RIGHT * 88 * PX * (_staff_near() - 1)
					_staff_side = signf(ahead.dot(Vector2.RIGHT.rotated(held_prop.rotation.z * facing)))
					_staff_grip = _staff_side
				if spread > 0:
					var phase: float = held_prop.rotation.z * facing + held_prop.angular_velocity.z * facing / 30.0
					var hands := _staff_hands(Vector2.from_angle(phase), lean,
							lerpf(STAFF_PALM - staff_drop, STAFF_RISE, staff_lift / spread), _staff_grip,
							lerpf(STAFF_RUN_AHEAD, 0.22, staff_lift / spread), _staff_near())
					upper = rad_to_deg(lerp_angle(deg_to_rad(upper), deg_to_rad(hands[0]), spread))
					lower = rad_to_deg(lerp_angle(deg_to_rad(lower), deg_to_rad(hands[1]), spread))
					rear_upper = rad_to_deg(lerp_angle(deg_to_rad(rear_upper), deg_to_rad(hands[2]), spread))
					rear_lower = rad_to_deg(lerp_angle(deg_to_rad(rear_lower), deg_to_rad(hands[3]), spread))
			else:
				var phase := Motion.sample(Motion.STAFF, _motion.tick + 2).bearing("wrist_L")
				var shaft := Vector2.from_angle(deg_to_rad(phase))
				var torque := smoothstep(6, 18, _motion.tick) - smoothstep(27, 39, _motion.tick)
				lean = lerpf(lean, -24, torque * .65)
				thigh = lerpf(thigh, 52, torque)
				shin = lerpf(shin, -11, torque)
				var hands := _staff_hands(shaft, lean, STAFF_RISE * staff_lift)
				upper = hands[0]
				lower = hands[1]
				rear_upper = hands[2]
				rear_lower = hands[3]
		elif held_prop.kind in [&"nunchaku", &"fish"]:
			var hanging := held_prop.kind == &"fish" and held_prop.global_basis.x.y < -.65
			upper = 47 if hanging else 32
			lower = 120 if hanging else 119
			rear_upper = -14
			rear_lower = 93
		elif held_prop.kind == &"shuriken":
			upper = 25
			lower = 94
		else:
			upper = 112
			lower = 149
	if _air_lean != 0.0 and _voluntary_air():
		# Tip the whole doll into the pull of the stick. Hands reach ahead
		# and the shoes trail, so steering reads before the arc bends.
		var tilt := -_air_lean * facing
		lean += tilt
		head += tilt * 1.15
		upper += tilt * 1.6
		lower += tilt * 1.6
		rear_upper += tilt * 1.6
		rear_lower += tilt * 1.6
		thigh += tilt * 1.3
		shin += tilt * 1.3
		rear_thigh += tilt * 1.3
		rear_shin += tilt * 1.3
	var hip := lean - clampf(lean * 0.6, -37, 37)
	return _oriented([hip, lean, head, rear_upper, rear_lower, rear_thigh, rear_shin, upper, lower, thigh, shin])


## Hand goals from the sticks, applied to oriented body angles (radians).
## The joint motors do the rest. Neutral sticks return the pose untouched.
func _stick_pose(angles: Array[float]) -> Array[float]:
	if is_instance_valid(carrying) and not overhead_grab and _load.mix > 0:
		var mix := _load.mix
		var belt := carrying.pelvis.global_position
		var chest := carrying.bodies.Torso.global_position
		var lead := 7 if facing > 0 else 3
		_reach_arm(angles, lead, belt.lerp(chest, .5) - _shoulder(lead), mix)
		_reach_arm(angles, 10 - lead, belt - _shoulder(10 - lead), mix)
		# Lean away from the weight, about 25 deg over the lunge (4FBm7 225.2 s)
		# and nearly upright with the load at the chest (226.6 s).
		var lean := deg_to_rad(16 + 36 * _dip_depth()) * _load.at.x / HeldLoad.RADIUS * mix
		angles[0] += lean * .4
		angles[1] += lean
		return angles
	if _pose_left != Vector2.ZERO or _pose_right != Vector2.ZERO:
		# Each stick is the hand on its own side of the screen, measured from the
		# neck. The fighter faces the player, so pushing both apart opens the arms.
		var neck := bodies.Torso.to_global(_anchors[2] - _rest[1])
		for arm: int in [3, 7]:
			# The right stick swings a weapon, so it takes the hand that holds it.
			var swap := is_instance_valid(held_prop) and held_prop._hand == bodies.LowerArmR
			var stick := _pose_left if (arm == 3) != swap else _pose_right
			# Full tilt is the end of the reach on every bearing.
			var reach := _arm_reach(arm, neck, stick.normalized())
			var goal := neck + Vector3(stick.x, stick.y, 0) * reach - _shoulder(arm)
			_reach_arm(angles, arm, goal, smoothstep(0, .2, stick.length()), true)
		return angles
	if _arm_aim != Vector2.ZERO:
		var mix := smoothstep(.05, .45, _arm_aim.length())
		# The palms close on one point, so the load lies on the bearing.
		var chest := (_shoulder(3) + _shoulder(7)) * .5
		var bearing := _arm_aim.normalized()
		var goal := chest + Vector3(_arm_aim.x, _arm_aim.y, 0) * minf(_arm_reach(3, chest, bearing), _arm_reach(7, chest, bearing))
		var lead := 7 if facing > 0 else 3
		_reach_arm(angles, lead, goal - _shoulder(lead), mix)
		_reach_arm(angles, 10 - lead, goal - _shoulder(10 - lead), mix)
		angles[1] -= deg_to_rad(10) * _arm_aim.x
		angles[2] -= deg_to_rad(6) * _arm_aim.x
	return angles


func _shoulder(arm: int) -> Vector3:
	return bodies.Torso.to_global(_anchors[arm] - _rest[1])


# Blend one arm toward a hand offset from its shoulder. Work in local hinge
# angles so neither joint can take a short cut through its stop. An overhead
# goal can lie on either side of the stop and either way round the elbow, so
# take the reachable solution nearest the arm, which also keeps it from flipping.
func _reach_arm(angles: Array[float], arm: int, goal: Vector3, weight: float, open := false) -> void:
	var side := 1 if arm == 7 else -1
	var skew := Vector2(atan2(6, 37), atan2(5, 63.5)) * side
	var hand := Vector2(goal.x, goal.y).limit_length(ARM_SPAN - .002)
	var now := Vector2(angle_difference(bodies.Torso.rotation.z, _parts[arm].rotation.z),
			angle_difference(_parts[arm].rotation.z, _parts[arm + 1].rotation.z))
	var best := Vector2.ZERO
	var least := INF
	for bend: int in [facing, -facing]:
		var solved := Stick.two_bone(hand, ARM_UPPER, ARM_LOWER, bend, .19)
		var local := angle_difference(angles[1], solved.x - skew.x)
		for turn: float in [local, local - TAU * signf(local)]:
			var shoulder := clampf(turn, -ARM_STOP, ARM_STOP)
			var upper := angles[1] + shoulder + skew.x
			var lower := solved.y
			if shoulder != turn:
				# Held by the stop. The forearm still points at the goal.
				lower = Stick.theta(hand - Vector2(sin(upper), -cos(upper)) * ARM_UPPER)
			var elbow := clampf(angle_difference(upper - skew.x, lower - skew.y), -2.5, 2.5)
			var tip := Stick.two_bone_tip(Vector2(upper, upper - skew.x + elbow + skew.y), ARM_UPPER, ARM_LOWER)
			var cost := 4 * tip.distance_to(hand) / ARM_SPAN + .25 * absf(shoulder - now.x) \
					+ .1 * absf(elbow - now.y) + (0.0 if bend == facing else .3)
			# An open arm raised across the body jams at the stop with a bent
			# elbow. Send it round its own outer side.
			if open and turn * side < -ARM_INNER:
				cost += 3.0
			if cost < least:
				least = cost
				best = Vector2(shoulder, elbow)
	var pose := Vector2(angle_difference(angles[1], angles[arm]), angle_difference(angles[arm], angles[arm + 1]))
	pose = pose.lerp(best, weight)
	angles[arm] = angles[1] + pose.x
	angles[arm + 1] = angles[arm] + pose.y


## How far from a point the palm of one arm gets along a bearing.
func _arm_reach(arm: int, from: Vector3, bearing: Vector2) -> float:
	var root := _shoulder(arm) - from
	var along := bearing.x * root.x + bearing.y * root.y
	var across := root.x * root.x + root.y * root.y - along * along
	return along + sqrt(maxf(0, ARM_SPAN * ARM_SPAN - across))


## Free flight under the fighter's own control.
func _voluntary_air() -> bool:
	return not grounded and not knocked_down and action == &"" and _hit_state < 0 \
		and _getup_clip == &"" and not is_instance_valid(grip) \
		and _jump_take < 0 and not _flying and not carrying and not free_pose \
		and not is_instance_valid(held_by)


## Fraction of the stick's target speed still missing, signed toward the stick.
## Zero while the stick only holds the current drift, such as a running jump.
func _steer_effort(velocity: Vector3) -> float:
	if not _voluntary_air() or absf(_axis) <= .05:
		return 0.0
	var side := signf(_axis)
	var short := (_axis * (RUN if _run else WALK) - velocity.x) * side
	return side * clampf((short - .5) / 4.0, 0, 1)


func _update_air_lean(dt: float, velocity: Vector3) -> void:
	if grounded:
		_takeoff_side = signf(_axis) if absf(_axis) > .05 else 0.0
	# A stick already held at takeoff is the jump's own direction, keeping the
	# jump pose un-leaned. Lean answers a stick
	# that starts or reverses in the air.
	var held := _takeoff_side != 0.0 and signf(_axis) == _takeoff_side
	var goal := 0.0 if held else AIR_LEAN_MAX * _steer_effort(velocity)
	if goal == 0.0 and absf(_air_lean) < .01:
		_air_lean = 0.0
		return
	_air_lean = lerpf(_air_lean, goal, 1.0 - exp(-dt / AIR_LEAN_TAU))


## &"grounded", &"held", &"steer" (own jump), &"helpless" (thrown or launched,
## ignoring the stick), &"recovering" (righting after the ring) or &"action".
func air_control_state() -> StringName:
	if is_instance_valid(held_by):
		return &"held"
	if _air_recover >= 0:
		return &"recovering"
	if knocked_down:
		return &"helpless"
	if grounded:
		return &"grounded"
	return &"steer" if _voluntary_air() else &"action"


## Horizontal air acceleration available to the stick, relative to a jump.
func air_steer_authority() -> float:
	match air_control_state():
		&"steer":
			return 1.0
		&"recovering":
			return RECOVER_STEER * smoothstep(0, 10, _air_recover)
		&"grounded":
			return 1.0
	return 0.0


## Smoothed whole-body tilt toward the stick in degrees. Positive leans right.
func air_lean_degrees() -> float:
	return _air_lean if _voluntary_air() else 0.0


func _right_arm_leads() -> bool:
	# The pin stays on the pickup arm when the holder turns around.
	return held_prop._hand == bodies.LowerArmR if has_melee_weapon() else facing < 0


func _oriented(angles: Array[float]) -> Array[float]:
	Motion.Pose._clamp_anatomical(angles)
	var lead_right := _right_arm_leads()
	for i in range(3, 7):
		var mirror := lead_right if i < 5 else facing < 0
		if mirror:
			var tmp := angles[i]
			angles[i] = angles[i + 4]
			angles[i + 4] = tmp
	for i in angles.size():
		angles[i] = deg_to_rad(angles[i] * facing)
	return angles


## Trunk level with the ground over a folded front knee, back leg straight out.
func _apply_scoop(angles: Array[float]) -> void:
	var fold := _scoop_weight()
	if fold == 0:
		return
	var low := _oriented([-30, -74, -70, -20, 60, -62, -72, 62, 74, 96, -38])
	for i in angles.size():
		if i in [3, 4, 7, 8] and is_instance_valid(held_prop):
			continue
		angles[i] = lerp_angle(angles[i], low[i], fold)


## Both palms are on the load. After a turn it still hangs from the pickup arm,
## which is folded across the chest and cannot draw back, so the other takes it.
func _lead_palm(prop: WeaponProp) -> bool:
	var palm := bodies.LowerArmL if facing > 0 else bodies.LowerArmR
	if prop._hand == palm or not is_instance_valid(prop.grip):
		return false
	prop._hand = palm
	prop.grip.node_a = NodePath()
	prop.global_position = palm.to_global(Vector3.DOWN * 21 * PX)
	prop.linear_velocity = palm.linear_velocity
	prop.grip.node_a = prop.grip.get_path_to(palm)
	return true


func _lifting_prop() -> bool:
	return _is_load(held_prop)


static func _is_load(prop: WeaponProp) -> bool:
	return is_instance_valid(prop) and prop.kind in [&"clay_pot", &"gold_pot", &"crate"]


func _scoop_tick(dt: float) -> void:
	_scoop_clock = _scoop_clock + dt * 60 if _scooping else 0.0
	var seeking := not is_instance_valid(held_prop) and frame < WINDOWS[&"grab"].x + WINDOWS[&"grab"].y
	var down := _scooping and action == &"grab" and grounded and not carrying and (seeking or _scoop_clock < SCOOP_LOW)
	_scooping = down
	_scoop = move_toward(_scoop, 1.0 if down else 0.0, dt * 60 / (SCOOP_DOWN if down else SCOOP_UP))


func _scoop_weight() -> float:
	return smoothstep(0, 1, _scoop) if grounded and action in [&"", &"grab"] else 0.0


func _carry_landing() -> float:
	if not _carry_base or _carry_base.clip != Motion.JUMP:
		return 0
	var t := _carry_base.tick
	return smoothstep(68, 73, t) * (1 - smoothstep(73, 82, t))


func _ground_height() -> float:
	if direction_track and direction_track.height >= 0:
		return direction_track.height
	if overhead_grab and carrying:
		return .79 - .22 * smoothstep(0, 5, _lift_time) * (1 - smoothstep(6, 13, _lift_time))
	if _pop_follow >= 7:
		return .82 - .54 * smoothstep(10, 24, _pop_follow) + .49 * smoothstep(38, 52, _pop_follow)
	if _turning:
		if action == &"grab":
			return 0.99
		# Belt rises ~0.18 m through the
		# gathered turn (t=10..26), then drops ~0.20 m back into the sprint
		# base by t=34 (the t=7..10 dip already lives in the knee bend).
		var t := _motion.tick if _motion else _gait_clock
		return 0.78 + 0.13 * smoothstep(10, 26, t) - 0.14 * smoothstep(26, 34, t)
	var y := _motion.root.y
	var datum: float = Motion.CLIP_SPEC[_motion.clip].datum_y
	match _motion.clip:
		Motion.AERIAL, Motion.SWING:
			return 0.76 if _motion.clip == Motion.SWING or not (_motion.left or _motion.right) else clampf(y, 0.34, 0.82)
		Motion.MEDITATE:
			if action == &"meditate":
				if Motion.directed_take == &"meditate":
					# The directed lotus keys already measure the belt from the floor.
					return y
				# Follow the measured rise and return, easing into the crest.
				return minf(y + .09 * smoothstep(6, 16, frame), 1.77 + .045 * sin(frame * .071))
			return clampf(y, 0.55, 0.78)
		Motion.TAUNT:
			return .835 + .016 * sin(frame * .25) if action == &"taunt" else clampf(y + datum, .71, .86)
		Motion.CARRY:
			var crouch := maxf(1 - smoothstep(0, CARRY_LIFT_TICKS, _carry_clock), _carry_landing())
			return .75 - .26 * crouch
		Motion.WHIP:
			return .77 if absf(_axis) < .05 else clampf(y + datum, .55, .83)
		Motion.LIGHTNING, Motion.PROP_THROW:
			if action == &"lightning_ball" and _action_tick >= 24:
				return lerpf(0.7, 0.79, smoothstep(24, 36, _action_tick))
			if action == &"throw" and _slung and grounded:
				return Combat.sling_height(frame)
			return clampf(y + datum, 0.32, 0.86)
		Motion.PRONE:
			if _sweep_rise:
				return .26 + .50 * smoothstep(2, 19, _motion.tick)
			return maxf(y, .24 + .48 * smoothstep(2, 20, _motion.tick))
		Motion.SUPINE:
			if _sweep_rise:
				var t := _motion.tick + 6 * _step_into_hit
				return .36 + .46 * smoothstep(0, 11, t) - .025 * smoothstep(13, 23, t)
		Motion.HIT:
			if _caught_on_landing:
				return .57
			if _recoil_start >= 0 or _flight != Combat.Flight.FREE:
				return .77
			return clampf(y + datum, 0.44, 0.81)
		Motion.COMBO:
			if action == &"kick":
				return .56 + .2 * smoothstep(13, 20, frame)
			if not _combo_extended and _combo_step == 2:
				return .57 + .26 * smoothstep(1, 7, frame) - .06 * smoothstep(10, 20, frame)
			return .69 + .08 * smoothstep(12, 19, frame)
		Motion.GRAB:
			if _direction.y < -.3 and not carrying:
				return clampf(y, .55, .87)
			if carrying:
				var fold := smoothstep(14, 20, _motion.tick) * (1 - smoothstep(23, 32, _motion.tick))
				return .81 - .27 * fold
			return .73
		Motion.STAFF:
			return clampf(y, 0.55, 0.87)
		Motion.IDLE:
			return maxf(0.72, y + datum) if opening_guard else y + datum + 0.03 * (1 - smoothstep(9, 18, _gait_clock))
		Motion.BLOCK, Motion.WALK:
			if _bow_guard():
				return .56 if _hold else .44
			return y + datum + (0.06 if _stopping else 0.0)
		Motion.RUN:
			# Remove the downhill trend in take B.
			return 0.79 + (y + maxf(0, _motion.tick - 35) * 0.0096 - 0.75) * 0.5
		Motion.JUMP:
			if _motion.tick >= 67 and _motion.tick <= 74:
				return clampf(y, 0.34, 0.55)
			return y
		&"punch_heavy":
			return clampf(datum + y * 0.45, 0.56, 0.78)
		&"kick_light":
			return datum + y
		&"kick_heavy":
			if not _flying:
				return .56 + .2 * smoothstep(16, 20, frame)
			return datum if _motion.tick < 35 else clampf(0.45 + y - 1.22, 0.45, 0.80)
	return y


func _drive_root(dt: float, velocity: Vector3, gravity: float) -> Vector3:
	if is_instance_valid(grip):
		var radius := pelvis.global_position - grip.global_position
		var tangent := Vector3.BACK.cross(radius).normalized()
		var pump := smoothstep(201, 245, _swing_tick)
		var desired := _axis * lerpf(2, 9.4, pump)
		var acceleration := clampf((desired - velocity.dot(tangent)) * 8, -30, 30)
		return tangent * acceleration
	var speed := _axis * (RUN if _run else WALK)
	var rate := 14.0 if grounded else 3.6
	if not grounded or _motion.clip != Motion.IDLE or action != &"" or _rise_time > 0:
		_idle_x = INF
	if _turning and _motion.clip == Motion.RUN and action == &"":
		speed = _turn_from_facing * minf(_motion.velocity.x, _turn_pace)
		rate = 35
		if _sticks_live() and _motion.tick >= 26:
			# The runner of this take stops beside his rival (A 7372-7376). One who runs on does not.
			speed = minf(speed * _turn_from_facing, -absf(_axis) * RUN) * _turn_from_facing
	# The end of a walk used to go on in the blow and threw a kick .6 m back.
	_walks_in = _walks_in or _axis != 0
	var strikes := _walks_in and _sticks_live() and grounded and _strike != &"" and _air_take < 0 and not _flying
	if strikes:
		speed = facing * _stride_in_blow()
		rate = 30
	elif _stopping:
		speed = velocity.x * 0.78
		rate = 16
	if action in [&"meditate", &"slam"]:
		speed = 0
	elif grounded and action == &"" and _strike == &"":
		if _motion.clip == Motion.IDLE:
			# Moved well away without a run, he stands where he is now instead of
			# gliding back to the old spot.
			if is_inf(_idle_x) or absf(velocity.x) > 0.75 or absf(_idle_x - pelvis.global_position.x) > .5:
				_idle_x = pelvis.global_position.x
			var x_error := clampf(_idle_x + POSTURE_COUNTER * _posture.x - pelvis.global_position.x, -0.1, 0.1)
			speed += 4.5 * x_error + (_motion.root.x * 7 + _motion.velocity.x) * facing
		elif _motion.clip == Motion.RUN and not _turning:
			speed *= lerpf(1, -_motion.velocity.x / 5.93, 0.32)
		elif _motion.clip == Motion.WALK and not _stopping:
			speed *= lerpf(1, -_motion.velocity.x / 4.16, 0.35)
	elif grounded and _strike != &"" and _strike != &"kick_heavy":
		match _strike:
			&"punch_light":
				if _motion.tick <= 14:
					var error := -_motion.root.x - (pelvis.global_position.x - _strike_origin) * facing
					speed += facing * clampf(-_motion.velocity.x * 0.55 + error * 9, -2.5, 3.8)
			&"kick_light":
				if _motion.tick <= 11:
					var error := -_motion.root.x - (pelvis.global_position.x - _strike_origin) * facing
					speed += facing * clampf(-_motion.velocity.x * 0.45 + error * 23 - 2.9, -2, 2.8)
			&"punch_heavy":
				var goal := _strike_origin + facing * clampf(-_motion.root.x, 0, 0.85)
				speed = clampf((goal - pelvis.global_position.x) * 22, -3, 5)
			Motion.COMBO:
				speed += facing * clampf(_motion.velocity.x * _motion.direction(), 0, 3.5)
		if strikes and _axis * facing > 0:
			speed = facing * maxf(speed * facing, 0) # He does not give ground to a held stick.
		rate = 30
	if _motion.clip == Motion.WHIP and _motion.tick >= 40 and grounded and not _whip_turn and not _whip_cross:
		speed = 0
		rate = 32
	if _motion.clip == Motion.HIT:
		# Preserve the impulse. Stagger can add retreat but never pull
		# the victim forward to an earlier world-space position.
		speed = 0
		rate = 8.4
		if _flight == Combat.Flight.LOFT:
			# Preserve the skid across the lip. Once clear of the
			# deck, ease out the carry as the victim rights itself.
			speed = -facing * 4.9 * (1 - smoothstep(111, 135, _motion.tick))
			rate = 24
		elif _recoil_start >= 0:
			rate = 13
		elif _motion.tick < 24 and _stagger_speed != 0:
			speed = _stagger_speed * (1 - smoothstep(10, 22, _motion.tick))
		elif _motion.tick >= 73:
			rate = 70
		elif _motion.tick >= 24:
			speed = minf(0, _motion.velocity.x) * facing
			rate = 35 if _motion.velocity.x < 0 else 14
			if _stagger_speed != 0:
				rate = 70
				speed = lerpf(_stagger_speed, speed, smoothstep(34, 43, _motion.tick))
	elif _motion.clip == Motion.GRAB and overhead_grab:
		speed = _axis * CARRY_SPEED
	elif _motion.clip == Motion.GRAB:
		speed = _axis * CARRY_SPEED
		if _motion.tick < 40 and not _jumping:
			speed = clampf(_motion.velocity.x * facing * .65, -4.5, 4.5) if carrying or _direction.y < -.3 else 0
	elif _motion.clip == Motion.SUPINE:
		var offset := 0.0 if _sweep_rise else facing * _motion.root.x
		speed = clampf((_rise_origin - offset - pelvis.global_position.x) * 12, -2, 2)
	elif _motion.clip == Motion.PRONE and grounded:
		if _slide_speed != 0 and not _throw_roll:
			speed = lerpf(_slide_speed, _axis * RUN, smoothstep(17, 30, _motion.tick))
			rate = 23
		else:
			# Non-sweep prone rises in place; preserve pre-existing throw-roll carry speed.
			var cap := 3.0 if _throw_roll else 0.8
			speed = velocity.x * 0.65 if _motion.tick < 9 else clampf(_motion.velocity.x * facing, -cap, cap)
	elif _motion.clip == Motion.BLOCK:
		speed = _axis * RUN if direction_track else 0.0
	elif _motion.clip == Motion.WHIP and grounded and _whip_cross and _whip_turn and absf(_axis) < .05 and _motion.tick < 40:
		# Transfer the weight toward the sweeping hand as the torso
		# folds. Resist the outward slide caused by the free cap.
		var load := smoothstep(0, 9, _motion.tick) - smoothstep(23, 35, _motion.tick)
		speed = clampf((_whip_plant + facing * .10 * load - pelvis.global_position.x) * 14, -1.3, 1.3)
		rate = 28
	elif _motion.clip == Motion.STAFF and _staff_turn:
		# Step into the first pass, then rock back over the rear shoe.
		speed += clampf(_motion.velocity.x, -1.9, 1.9) * facing
		rate = 23
	if _air_strike() and not grounded:
		# A running kick crosses the bridge gap. On release the feet draw
		# back under the hips instead of hanging at the jump apex.
		speed = facing * maxf(speed * facing, 4.5 if _air_take == 0 else 6.4)
		rate = 2.0 if _air_take == 1 and frame < 8 else 8.0
		if _hit:
			speed *= .38
	if juggle and action == &"heavy_punch":
		speed = _axis * RUN
		rate = 23
	_separating = _separation()
	if _separating * speed < 0:
		speed = 0
	var accel := Vector3.RIGHT * ((speed - velocity.x) * rate + _separating)
	if _dash_pause > 0:
		_dash_pause = maxf(0, _dash_pause - dt * 60)
		# Local hit-stop leaves the rest of the arena on the Jolt clock.
		if _coast_tick >= 0 and _dash_pause == 0:
			return (Vector3(14.1 * facing, -11.8, 0) - velocity) / dt
		return -velocity / dt
	if _coast_tick >= 0 and not grounded:
		return Vector3(-.42 * velocity.x, 0, 0)
	if action == &"firefly" and frame <= 4:
		_dash_tip = _tip()
	if action == &"firefly" and frame > 4 and frame <= _dash_end:
		if _hit:
			return (_direction * _dash_speed() * 0.6 - velocity) / dt
		# Propulsion follows the leading fist. Share the travel between
		# the hand swinging out and the center of mass.
		var tip_speed := (_tip() - _dash_tip) / dt
		_dash_tip = _tip()
		var swing := (tip_speed - velocity).limit_length(10)
		return (_direction * _dash_speed() - velocity - swing * 0.55) / dt
	if action == &"grab" and _turning:
		accel.x = (_axis * RUN * 1.06 - velocity.x) * 24
	# Pushing on into a wall would pin the kick there: friction beats gravity and it
	# never lands. Once a wall or anything else has stopped it, it just falls.
	if _flying and _jumping:
		_kick_stall = _kick_stall + dt if velocity.x * facing < 1.0 else 0.0
	if _flying and _jumping and velocity.x * facing < 1.0 and (_kick_stall > .15 or facing * _wall_normal(1.1) < 0):
		accel.x = 0
	elif _flying and _jumping:
		accel.x = ((5.35 + smoothstep(8, 20, _motion.tick) * 1.25) * facing - velocity.x) * 21
	if grounded or action == &"meditate":
		var dip := _dip_now
		var height := lerpf(lerpf(_ground_height(), .30, _scoop_weight()) + _posture_height(), dip.y, dip.x)
		var error := height + _ground_y - pelvis.global_position.y
		var braking := -100.0 if _rise_time > 0 or _motion.clip == Motion.JUMP or _scoop_weight() > 0 or dip.x > 0 else -25.0
		var damping := 25 if _motion.clip == Motion.JUMP and velocity.y < 0 else 33
		accel.y = clampf(gravity + error * 520 - velocity.y * damping, braking, 115)
		if _motion.clip in [Motion.SUPINE, Motion.PRONE]:
			var hand_push := _motion.clip == Motion.PRONE and _motion.tick >= 2
			if not _motion.left and not _motion.right and not _roll_return and not hand_push:
				accel.y = 0
			else:
				# Lift hips cleanly so pelvis crest leads forward torso lean (~7 ticks)
				# and prone quadruped push-up clears the planks before first sole plant.
				var max_vy := 1.85 if _motion.clip == Motion.SUPINE else (1.55 if not _motion.left and not _motion.right else 1.90)
				accel.y = clampf(gravity + error * 310 - velocity.y * 28, -25, 40)
				if _sweep_rise:
					var fast := _roll_return != 0 or absf(_slide_speed) > FAST_SWEEP
					max_vy = 2.85 if fast else (1.55 if hand_push and not _motion.left and not _motion.right else 1.85)
					accel.y = clampf(gravity + error * (440 if fast else 310) - velocity.y * 32, -30, 56 if fast else 40)
				if _roll_return:
					# The hand catches the body first. Brake the downward
					# momentum while the knees are tucked, before sole support.
					accel.y = clampf(gravity + error * 530 - velocity.y * 34, -30, 91)
				var com_limit := 3.1 if _roll_return else (2.55 if absf(_slide_speed) > FAST_SWEEP else 2.18)
				var headroom := minf(max_vy - pelvis.linear_velocity.y, com_limit - velocity.y)
				accel.y = minf(accel.y, gravity + headroom / dt)
	return accel


func _separation() -> float:
	var push := 0.0
	for other: ActiveRagdollFighter in get_tree().get_nodes_in_group(GROUP):
		if other == self or other == carrying or other.held_by or other.health <= 0 or other.get_world_3d() != get_world_3d():
			continue
		var d := pelvis.global_position - other.pelvis.global_position
		var staff_pass := grounded and other.grounded and (
			(_weapon_clock >= 0 and held_prop and held_prop.kind == &"staff") or
			(other._weapon_clock >= 0 and other.held_prop and other.held_prop.kind == &"staff"))
		if absf(d.y) >= 0.65 * H or absf(d.z) > 0.4 or absf(d.x) >= (1.85 if staff_pass else .75 * H):
			continue
		var side := signf(d.x) if d.x != 0 else (1.0 if is_greater_than(other) else -1.0)
		var closing := maxf(0, -side * (pelvis.linear_velocity.x - other.pelvis.linear_velocity.x))
		# Reserve braking distance for a head-on sprint before the roots
		# reach the contact radius. Leave airborne crossovers free.
		var braking := 0.0
		if grounded and other.grounded and (_run or other._run):
			braking = minf(0.45, closing * closing / 360)
		# A descending launch needs clearance before the toe catch.
		# Above the vertical gate the attacker can still pass underneath.
		var landing := (not grounded and pelvis.linear_velocity.y < -1 and d.y > 0) \
			or (not other.grounded and other.pelvis.linear_velocity.y < -1 and d.y < 0)
		var trading := (_strike == Motion.COMBO and _combo_extended) or (other._strike == Motion.COMBO and other._combo_extended)
		if _air_strike() or other._air_strike():
			var gap := .56 * H - absf(d.x)
			if gap > -minf(.28, closing * .06):
				push += side * (maxf(0, gap) * 260 + closing * 17)
			continue
		var span := H * (.50 if landing or trading else .42)
		if staff_pass:
			span = maxf(span, 1.33)
			braking = maxf(braking, minf(.38, closing * .075))
		elif grounded and other.grounded and not direction_track:
			if action == &"guard" or other.action == &"guard":
				span = .59 * H
			elif _strike == Motion.COMBO or other._strike == Motion.COMBO:
				span = (.50 if _caught_on_landing or other._caught_on_landing else .60) * H
			elif _strike == &"punch_light" or other._strike == &"punch_light":
				span = .61 * H
		if absf(d.x) >= span + .02 * H + braking:
			continue
		var pressure := maxf(0, span - absf(d.x)) * (220 if landing or trading else 135) + closing * 12
		push += side * pressure * (1.0 if grounded and other.grounded else (.9 if landing else .35))
	return clampf(push, -68, 68)


# Soften support at release. The anchor pulls only within a short radius
# so a turn or a ledge cannot hold a puppet suspended by one shin.
func _support(i: int, body: RigidBody3D) -> Vector3:
	if not grounded or (action == &"grab" and _motion.clip not in [Motion.GRAB, Motion.STAFF, Motion.CARRY]):
		_plants.erase(i)
		return Vector3.ZERO
	var lead := (i == 10) == (facing > 0)
	var planted := _motion.lead_planted() if lead else _motion.rear_planted()
	if _motion.clip == Motion.WHIP and absf(_axis) < .05:
		planted = true
	if not lead and (_strike == &"kick_heavy" and not _flying or _strike == &"punch_heavy" and _motion.tick <= 11):
		planted = true
	elif lead and action == &"throw" and _slung:
		planted = frame > Combat.SLING_RELEASE + 12  # rAC 4000-4022: the front foot is off the floor through the sling
	elif not lead and action == &"throw" and _slung:
		# rAC 3992-4021: from a stand it steps back under the draw, then the
		# whole sling turns over it.
		planted = frame >= 4 or _sling_stride == 0
	elif not lead and action == &"throw" and _throw_take < 0:
		planted = _prop_throw or frame >= 9  # it steps back under the wind-up, then takes the drive
	if _strike == Motion.COMBO or (_strike == &"kick_heavy" and not _flying):
		planted = not action.ends_with("kick") or body != _limb()
		if lead and _landing_target and _combo_extended and action == &"punch":
			planted = frame < 11 if _combo_step == 1 else frame > 3
	if _recoil_start >= 0 or _bow_guard():
		planted = true
	if carrying and _motion.clip == Motion.GRAB and _motion.tick >= 48 and absf(_axis) > 0.05:
		planted = false
	if not planted and not _lunging():
		_plants.erase(i)
		return Vector3.ZERO
	var sole := body.to_global(Vector3.DOWN * 53.5 * PX)
	if not _plants.has(i):
		_plants[i] = Vector3(sole.x, _ground_y, sole.z)
	# A crossed wrist follows the turn, but the two soles stay on the
	# same sides of the pelvis. Do not inherit a walk's outstretched toe.
	if _motion.clip == Motion.WHIP and _whip_turn and _whip_cross and absf(_axis) < .05 \
			and held_prop and held_prop.kind == &"nunchaku":
		var foot := _whip_plant + (.12 if i == 10 else -.12)
		_plants[i].x = move_toward(_plants[i].x, foot, 2.4 / Engine.physics_ticks_per_second)
	if _lunging() or (_stepped and action == &"" and not in_hitstun()):
		_step_foot(i, sole.z)
	# rAC 3999-4021: feet .65 H apart, the rear one stays put under the throw.
	# On the walk it is caught mid-stride, so it finishes its step under the
	# draw and is held there against the recoil until the load has left. From a
	# stand it is held down firmly but not sideways, or the lunge folds up.
	var sling := not lead and action == &"throw" and _slung and frame < Combat.SLING_RELEASE + (1 if _sling_walk else 12)
	if sling and _sling_walk and frame < 4:
		var back: float = (pelvis.global_position.x - _plants[i].x) * facing
		if back > .26:
			_plants[i].x = pelvis.global_position.x - .26 * facing
	var delta: Vector3 = _plants[i] - sole
	if not _stepped:
		delta.y = _ground_y - sole.y
	var speed := body.linear_velocity + body.angular_velocity.cross(sole - body.global_position)
	var support := (delta * 370 - speed * 10).limit_length(36)
	if sling and _sling_walk:
		support = (delta * 900 - speed * 20).limit_length(120)
	if sling:
		# This foot is well behind the hip, so take the floor under the foot.
		var top := sole + Vector3.UP * .4
		var floor_hit := _cast_support(top, sole + Vector3.DOWN * .4, WORLD | PLATFORM if _on_deck else WORLD)
		support.y = clampf((floor_hit.position.y - sole.y) * 900 - speed.y * 20, -120, 120) if floor_hit else 0.0
	if absf(_separating) > 8 and support.x * _separating < 0:
		_plants[i].x = sole.x
		support.x = 0
	return support


func _balance(dt: float) -> void:
	_motion = _timeline(0 if direction_track and direction_track.stop_ticks > 0 else dt)
	if _pop_follow >= 0:
		_pop_follow += dt * 60
		if _pop_follow >= 52 or not grounded or (action != &"" and _strike != Motion.COMBO):
			_pop_follow = -1
	if knocked_down and _hit_state == HitTier.LAUNCH and _flight == Combat.Flight.FREE:
		# Use hinge couples only. World-space goals would right the torso
		# and pull the limbs into the standing pose during the somersault.
		if _launch_follow != Vector3.ZERO:
			var t := _motion.tick - 73
			# The elbow clears the ribs before the uppercut travels
			# outward. Decay the upward impulse from first contact.
			var onset := 6 if _launch_speed > 6.3 * H else 0
			var prev := t - dt * 60
			var side := smoothstep(onset, 16, t) - smoothstep(onset, 16, prev)
			var rise := smoothstep(0, 16, t) - smoothstep(0, 16, prev)
			_push(_launch_follow * Vector3(side, rise, 0))
			if t >= 16:
				_launch_follow = Vector3.ZERO
		_passive(dt)
		return
	for body in [pelvis, bodies.Torso]:
		if body.physics_material_override.friction < 0.3:
			body.physics_material_override.friction = 0.36
	var velocity := _velocity()
	_update_air_lean(dt, velocity)
	_scoop_tick(dt)
	var angles := _pose()
	_apply_scoop(angles)
	_apply_posture(angles)
	_apply_dip(angles)
	angles = _stick_pose(angles)
	var gravity := _world_gravity
	var gather := _gather()
	if gather > 0:
		# Bring the shoes under the belt and open both knees so the
		# facing swap needs no projection through the knee stop.
		for i in [6, 10]:
			var p := _parents[i]
			var knee := angle_difference(angles[p], angles[i])
			angles[p] = lerp_angle(angles[p], angles[0], gather * .45)
			angles[i] = angles[p] + knee * (1 - gather * .9)
	if _blend_ticks > 0:
		# Interpolate local hinges inside their legal interval. Taking
		# the shortest world arc can wrap an elbow through its stop.
		var weight := 1.0 - _blend_ticks / 4
		for i in range(10, 0, -1):
			var parent := _parents[i]
			var start := angle_difference(_blend_from[parent], _blend_from[i])
			var finish := angle_difference(angles[parent], angles[i])
			angles[i] = lerpf(start, finish, weight)
			if i == 6 or i == 10:
				angles[i] = -absf(angles[i]) * facing
		angles[0] = lerp_angle(_blend_from[0], angles[0], weight)
		for i in range(1, 11):
			angles[i] += angles[_parents[i]]
		_blend_ticks -= dt * 60
	# Aim, IK and transitions between clips can bypass the baked track.
	# Rate-limit elbow travel in the open interval even across facing changes.
	if _last_angles:
		for i in [4, 8]:
			var p := _parents[i]
			var old := angle_difference(_last_angles[p], _last_angles[i])
			var next := angle_difference(angles[p], angles[i])
			angles[i] = angles[p] + move_toward(old, next, deg_to_rad(52) * dt * 60)
	if _flight == Combat.Flight.LOFT and not grounded:
		gravity = 31.0
	if _flying and _jumping:
		gravity = 36.8 if _flight_time < 0.33 else DOWN_G
		_flight_time += dt
	elif _jumping:
		gravity = DOWN_G * (0.98 if _standing_jump else 1.05)
		if is_equal_approx(_flight_time, RISE):
			gravity = (UP_G + DOWN_G) * 0.5
		elif _flight_time < RISE:
			gravity = UP_G
		_flight_time += dt
	if action == &"firefly" and frame > 4 and frame <= _dash_end:
		gravity = 0
	if _air_strike() and not grounded:
		gravity = 34.0 if _air_take == 0 else 43.0
	if direction_track and direction_track.gravity > 0 and not grounded:
		gravity = direction_track.gravity
	var launched := knocked_down and _flight != Combat.Flight.FREE
	if launched:
		gravity = 31.0 if _flight == Combat.Flight.LOFT else 27.0
	var accel := Vector3.ZERO if launched else _drive_root(dt, velocity, gravity)
	if not grounded and action == &"" and not in_hitstun() and not grip:
		# Probe ahead while running in. A neutral vertical jump needs
		# actual shoulder contact before it slides.
		var wall := _wall_normal(0.30 if _standing_jump and is_zero_approx(_axis) else 0.52)
		if wall and velocity.x * wall < 0.5:
			# Cancel the climb, then ease into a bounded descent. Correct
			# the whole rig so a single clamped link cannot stretch the hip.
			# Start down gently to overcome wall friction and the upward
			# velocity of the hip relative to the centre of mass.
			var slide := clampf(velocity.y - DOWN_G * dt, -WALL_SLIDE_SPEED, -0.65 * H)
			accel.y = gravity + (slide - velocity.y) / dt
			_flight_time = RISE + dt
	var driven_clip := _motion.clip in [Motion.GRAB, Motion.BLOCK, Motion.CARRY,
		Motion.PROP_THROW, Motion.LIGHTNING, Motion.MEDITATE, Motion.TAUNT]
	var driving := (action == &"" or _strike != &"" or driven_clip) and not free_pose and not holding_prop
	var stiffness := _motion.stiffness if driving else 1.0
	var damping := _motion.damping if driving else 0.72
	var tension := 1.0
	if _motion.clip in [Motion.SUPINE, Motion.PRONE]:
		tension = lerpf(0.56 if _motion.clip == Motion.SUPINE else GETUP_PRONE_T0, 1.0, smoothstep(2, 11, _motion.tick))
		if _sweep_rise:
			tension = lerpf(.62, 1.0, smoothstep(1, 8, _motion.tick))
	var braced := _strike in [Motion.COMBO, &"punch_heavy"] or (_strike == &"kick_heavy" and not _flying) \
		or _bow_guard() or _recoil_start >= 0 or _caught_on_landing or _pop_follow >= 7 \
		or (_landing_target != null and action == &"kick")
	if braced:
		stiffness = 1.48
		damping = .88
	elif launched:
		stiffness = .6
		damping = .82
	var follow := driving and _last_angles.size() == angles.size() and facing == _plant_facing
	if facing != _plant_facing:
		_plants.clear()
		_plant_facing = facing

	# Compute target velocities in pelvis space. Subtract the total internal
	# impulse so changing pose in flight cannot accelerate the centre of mass.
	var punching := (_strike == &"punch_light" or _strike == &"punch_heavy") and _motion.tick <= 15
	var lead := 3 if _right_arm_leads() else 7
	var turning_staff := _motion.clip == Motion.STAFF and _staff_turn
	var pressing := carrying != null or (action == &"throw" and not _prop_throw)
	var loaded := is_instance_valid(held_prop) and (held_prop.kind in [&"nunchaku", &"fish"] or
		_motion.clip == Motion.CARRY or _motion.clip == Motion.PROP_THROW or turning_staff)
	var reaching := (_posture.y > 0 and _posing_stance()) or _arm_aim != Vector2.ZERO \
			or _pose_left != Vector2.ZERO or _pose_right != Vector2.ZERO
	# An undamped forearm carries the shoulder past its stop, and the arm then
	# goes round and round.
	var posing := _pose_left != Vector2.ZERO or _pose_right != Vector2.ZERO
	var trailing := -1 # Shin of a kicking leg that starts far behind him.
	var fold := 0.0
	if grounded and _air_take < 0 and action in [&"kick", &"heavy_kick"] and _motion.phase != &"recovery":
		trailing = _parts.find(_limb())
		fold = smoothstep(35, 50, -rad_to_deg(angle_difference(pelvis.rotation.z, _parts[trailing - 1].rotation.z)) * facing)
	var mean := Vector3.ZERO
	for i in _parts.size():
		var body := _parts[i]
		var p := _parents[i]
		var goal := Vector3.ZERO
		if p >= 0:
			goal = _last_goals[p] + (_anchors[i] - _rest[p]).rotated(Vector3.BACK, angles[p])
			goal += (_rest[i] - _anchors[i]).rotated(Vector3.BACK, angles[i])
		var relative := body.linear_velocity - velocity
		var shin := i == 6 or i == 10
		var forearm := i == 4 or i == 8
		var distal := i == 2 or forearm or shin
		var arm := i == 3 or i == 7 or forearm
		var leading_arm := i == lead or i == lead + 1
		var spin := body.angular_velocity.z
		if follow:
			relative -= ((goal - _last_goals[i]) / dt).limit_length(6) * 0.58
			spin -= clampf(angle_difference(_last_angles[i], angles[i]) / dt, -22, 22) * (0.25 if distal else 0.58)
		# Parent-first order lets children read this tick's goal after
		# each part has consumed its own previous goal for feed-forward.
		_last_goals[i] = goal
		var k := stiffness
		if distal and _motion.phase == &"overshoot":
			k *= 0.55
		if action == &"firefly" and arm:
			k *= 1.35
		if (turning_staff or _motion.clip == Motion.WHIP) and arm:
			k *= 1.6
		if _motion.clip == Motion.RUN and i == 1:
			k *= 1.18
		if _motion.clip == Motion.HIT:
			k *= 0.55 if i == 2 else (0.72 if i == 1 else 1.0)
		if holding_prop and action != &"throw" and arm:
			k *= 1.18
		if driving and (forearm or shin) and _motion.phase == &"recovery":
			k *= 0.8
		if punching and leading_arm:
			k *= 1.05 if _strike == &"punch_heavy" else 0.85
		if _strike == &"kick_light" and _motion.phase == &"active" and i == lead + 3:
			k *= 1.5
		var error := goal + pelvis.global_position - body.global_position
		var drive := Vector3.ZERO
		if not distal:
			drive = error * (420 * k) - relative * (2 * damping * sqrt(420 * k))
		if (loaded or pressing or posing) and forearm:
			# Drive the loaded forearm toward its goal. Keep the other
			# hand under the rim without adding a second hard joint.
			drive += (error * 680 - relative * 38).limit_length(120)
		if shin:
			drive += _support(i, body)
		_drives[i] = drive
		mean += drive * body.mass
		var turn := angle_difference(body.rotation.z, angles[i])
		if p >= 0:
			# A shortest absolute turn may cross the forbidden side of a
			# hinge. Unwind in local space through the open interval.
			var hinge := angle_difference(_parts[p].rotation.z, body.rotation.z)
			var target := angle_difference(angles[p], angles[i])
			turn = clampf(target - hinge + angle_difference(_parts[p].rotation.z, angles[p]), -PI, PI)
			if i == trailing:
				# The shin is light and gets forward first. The knee locks, the shoe catches on
				# the floor and the kick never comes. Fold it and swing the leg through.
				turn = lerpf(turn, -deg_to_rad(95) * facing - hinge, fold)
		if _flying and i == lead + 3 and _motion.tick >= 24 and _motion.tick <= 30:
			turn += 2.3 * (angle_difference(angles[p], angles[i]) - angle_difference(_parts[p].rotation.z, body.rotation.z))
		var zeta := (0.46 if i == 2 else 0.52) if distal else damping
		if (action == &"slam" or _motion.clip == Motion.CARRY) and arm:
			zeta = 0.9
		if (pressing or reaching or _motion.clip == Motion.CARRY) and arm:
			# Brake relative shoulder motion before crossing the far
			# stop during the fast pickup and weight transfer.
			if not forearm:
				var shoulder := angle_difference(bodies.Torso.rotation.z, body.rotation.z)
				if absf(shoulder) > 2.35 and shoulder * spin > 0:
					spin *= 1 + 2 * smoothstep(2.35, 2.94, absf(shoulder))
		if (pressing and (arm or i == 2)) or (reaching and arm):
			zeta = .93
		if (punching or action == &"firefly") and leading_arm:
			zeta = 0.72
		if braced:
			zeta = .88
			if distal:
				# Supply the missing translational damping at the boot
				# and wrist. The mean is subtracted below as for the hip.
				_drives[i] += (error * 620 - relative * 38).limit_length(170)
				mean += (_drives[i] - drive) * body.mass
		if _motion.clip == Motion.PRONE and shin and _motion.tick <= 14:
			# Damp the shin through the prone tuck so the thigh swing does not
			# whip the knee straight without inflating reaction torque on the thigh.
			zeta = maxf(zeta, 0.95)
		if _motion.clip == Motion.PRONE and arm and _motion.tick >= 16:
			# The forearm has ~5x the upper arm's inertia; soften its snap
			# across the standing turn so it cannot whip the shoulder past 140 deg.
			if forearm:
				k *= 0.35
			zeta = maxf(zeta, 0.95)
		if _motion.clip == Motion.SUPINE and i == 1 and _motion.tick >= 14:
			zeta = lerpf(0.58, GETUP_ZETA, smoothstep(14, 22, _motion.tick))
		if _motion.clip == Motion.JUMP and _jumping and _run and absf(_axis) > .05 and i == 2:
			k = 1.8
			zeta = .86
		if _air_strike():
			k = 2.15 if i < 3 or leading_arm else 1.65
			zeta = .81
		if direction_track and i in [1, 2]:
			k *= direction_track.spine
		var torque := turn * 1150 * k - spin * (2 * zeta * sqrt(1150 * k))
		_angular[i] = torque
	# During a fast extension, include the forearm's reflected inertia
	# about the shoulder. Both links still receive angular impulses only.
	if holding_prop or action == &"firefly" or action == &"lightning_ball" or punching or (_motion.clip == Motion.WHIP and _whip_turn):
		var upper := _parts[lead]
		var lower := _parts[lead + 1]
		var coupling := cos(lower.rotation.z - upper.rotation.z)
		var a := _angular[lead]
		var b := _angular[lead + 1]
		if action == &"firefly" and frame <= 6:
			# Chase a bounded angular rate through the draw.
			a = (clampf((angles[lead] - upper.rotation.z) * 40, -45, 45) - upper.angular_velocity.z) * 68
			b = (clampf((angles[lead + 1] - lower.rotation.z) * 40, -80, 80) - lower.angular_velocity.z) * 68
		_angular[lead] = (a * 0.046 + b * 0.039 * coupling) / upper.inertia.z
		_angular[lead + 1] = (b * 0.062 + a * 0.039 * coupling) / lower.inertia.z
	for i in _parts.size():
		var body := _parts[i]
		var joint_tension := tension
		if i <= 1 and _motion.clip == Motion.SUPINE and not _sweep_rise:
			# The chest is held firm so the trunk rises monotonically while
			# the weakened legs fold and swing under the hips.
			joint_tension = lerpf(tension, 1.0, GETUP_CHEST)
		body.apply_torque_impulse(Vector3.BACK * body.inertia.z * _angular[i] * joint_tension * dt)
	mean /= _mass
	var scale_factor := gravity / _world_gravity
	for i in _parts.size():
		var body := _parts[i]
		if body.gravity_scale != scale_factor:
			body.gravity_scale = scale_factor
		body.apply_central_impulse((accel + (_drives[i] - mean) * tension) * body.mass * dt)
	_last_angles = angles
