class_name RagdollFighter
extends Node3D
## 12-body active-ragdoll martial-arts puppet for Plastic Dojo (Godot 4.8 + Jolt Physics 5.6.0).
## Built strictly from RigidBody3D + Generic6DOFJoint3D on Z = 0.0 (never PhysicalBone3D).

signal damaged(fighter: Node, amount: float, attacker: Node)
signal ko_occurred(victim: Node, attacker: Node, cause: String)
signal juggle_hit(attacker: Node, victim: Node, combo_count: int)
signal chi_changed(fighter: Node, chi_orbs: float)
signal health_changed(fighter: Node, hp: float, max_hp: float)
signal sfx_event(event_name: String, world_pos: Vector3)
signal spawn_requested(kind: String, pos: Vector3, vel: Vector3)

# Physics layer bits matching ARCHITECTURE_CONTRACTS.md §1
const LAYER_WORLD: int = 1
const LAYER_ONEWAY: int = 2
const LAYER_FIGHTER_BODY: int = 4
const LAYER_FIGHTER_HITBOX: int = 8
const LAYER_WEAPON_PROP: int = 16
const LAYER_PICKUP: int = 32
const LAYER_PROJECTILE: int = 64
const LAYER_GRAB_ZONE: int = 128

const MAX_HEALTH: float = 100.0
const TARGET_STAND_HEIGHT: float = 0.84
const MOVE_SPEED: float = 6.2
const BLOCK_MOVE_SPEED: float = 3.2
const CARRY_MOVE_SPEED: float = 3.8
const JUMP_VELOCITY: float = 12.0
const COYOTE_TIME: float = 0.10
const JUMP_BUFFER_TIME: float = 0.10
const DROP_THROUGH_DURATION: float = 0.32
const COMBO_WINDOW: float = 0.55
const KILL_PLANE_Y: float = -7.0
const KILL_PLANE_X: float = -18.0
const SWING_RADIUS := 0.69 # shoulder offset + upper arm + forearm to palm
const ESCAPE_RATE_CAP: float = 6.0 # max 6 inputs/s same-room fairness cap

const PLASTIC_SHADER_PATH: String = "res://shaders/plastic_toy.gdshader"
const PARTS_DIR: String = "res://assets/models/fighter_parts/"

const HAT_PATHS: Array[String] = [
	"res://assets/models/fighter_parts/hat_p1_spiky.glb",
	"res://assets/models/fighter_parts/hat_p2_conical.glb",
	"res://assets/models/fighter_parts/hat_p3_bun.glb",
	"res://assets/models/fighter_parts/hat_p4_headband.glb",
]

enum FighterState {
	IDLE,
	ATTACKING,
	BLOCKING,
	SWINGING,
	FREE_POSE,
	STUNNED,
	KO,
}

# Public contract properties (ARCHITECTURE_CONTRACTS.md §3)
@export var player_id: int = 0
@export var display_name: String = "P1"
@export var player_color: Color = Color(0.184, 0.769, 0.310)
@export var is_ai: bool = false
var team_id := -1
var club_parts := PackedInt32Array()
@export var ai_level: int = 2
@export var auto_respawn: bool = false

var health: float = MAX_HEALTH
var chi: float = 1.0
var score: int = 0
var is_alive: bool = true
var facing: float = 1.0

var state: FighterState = FighterState.IDLE
var chi_system: ChiSystem = null
var bot_controller: BotController = null

# 12 RigidBody3D parts + 11 Generic6DOFJoint3D joints
var _bodies: Dictionary = {} # String -> RigidBody3D
var _body_list: Array[RigidBody3D] = []
var _rest_offsets: Dictionary = {} # String -> Vector3
var _joints: Dictionary = {} # String -> Generic6DOFJoint3D
var _joint_specs: Array[Dictionary] = []
var _strain_ticks := 0
var _untangle_time := 0.0
var _pinned_props: Array[RigidBody3D] = []
var _visual_nodes: Dictionary = {} # String -> Node3D
var _facing_nodes: Array[Node3D] = []
var _visual_facing := 0.0
var _plastic_materials: Array[Material] = []

# Shorthand body refs
var _pelvis: RigidBody3D = null
var _torso: RigidBody3D = null
var _head: RigidBody3D = null
var _upper_arm_l: RigidBody3D = null
var _lower_arm_l: RigidBody3D = null
var _upper_arm_r: RigidBody3D = null
var _lower_arm_r: RigidBody3D = null
var _upper_leg_l: RigidBody3D = null
var _lower_leg_l: RigidBody3D = null
var _upper_leg_r: RigidBody3D = null
var _lower_leg_r: RigidBody3D = null
var _belt_sash: RigidBody3D = null

# Auxiliary VFX meshes
var _block_shield: MeshInstance3D = null
var _knockdown_sphere: MeshInstance3D = null
var _contact_cue: MeshInstance3D
var _contact_time := 0.0

# Simulation & combat state
var _gravity: float = 20.0
var _total_mass: float = 16.75
var _spawn_origin: Vector3 = Vector3(0.0, 1.3, 0.0)
var _rig_built: bool = false
var _setup_done: bool = false
var _intent_applied_this_tick: bool = false
var _last_intent: InputIntent = InputIntent.new()

var _grounded: bool = false
var _on_platform := false
var _ground_y: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _air_kick_lift_count: int = 0
var _somersault_accum: float = 0.0
var _walk_phase: float = 0.0
var _step_travel := 0.0

# Combat combos & hit tracking
var _combo_seq: Array[String] = []
var _combo_window_timer: float = 0.0
var _attack_timer: float = 0.0
var _attack_duration: float = 0.24
var _attack_hit_applied: bool = false
var _attack_name: String = ""
var _attack_is_kick: bool = false
var _attack_aim: Vector2 = Vector2.RIGHT
var _attack_damage: float = 8.0
var _attack_kb: Vector2 = Vector2(7.0, 4.0)
var _attack_knockdown: bool = false
var _attack_cooldown: float = 0.0

var _block_dir: Vector2 = Vector2.RIGHT
var _stun_timer: float = 0.0
var _invuln_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _recovery_left := 0.0
var _reaction_index := 0
var _ko_timer: float = 0.0
var _last_attacker: Node = null
var _last_hit_time: float = 0.0

# Air juggle tracking
var airborne_juggle_count: int = 0
var _grounded_reset_timer: float = 0.0

# Grab / Weapon / Ledge Swing state
var _held_weapon: WeaponBase = null
var _held_weapon_offhand: WeaponBase = null
var _grabbed_fighter: RagdollFighter = null
var _grabbed_by: RagdollFighter = null
var _grab_consumed := false
var _grab_escape_meter: float = 0.0
var _grab_escape_cooldown: float = 0.0
var _grab_immunity_timer: float = 0.0
var _grab_floor_slam_cooldown: float = 0.0

var _swing_anchor: Vector3 = Vector3.ZERO
var _swing_angle: float = -PI * 0.5
var _swing_ang_vel: float = 0.0
var _swing_chi_accum: float = 0.0
var _swing_time := 0.0
var _swing_left := false
var _swing_release_cooldown: float = 0.0
var _swing_kick_cooldown: float = 0.0
var _swing_kick_active := false


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 20.0))
	add_to_group("fighters")

	if chi_system == null:
		chi_system = ChiSystem.new()
		chi_system.name = "ChiSystem"
		add_child(chi_system)
		chi_system.bind_fighter(self)

	if bot_controller == null:
		bot_controller = BotController.new()
		bot_controller.name = "BotController"
		add_child(bot_controller)

	if not _rig_built:
		_build_ragdoll_rig()
		_build_auxiliary_vfx()

	if not _setup_done:
		_spawn_origin = Vector3(global_position.x, maxf(global_position.y, 1.3), 0.0)
		global_position = Vector3.ZERO
		global_rotation = Vector3.ZERO
		_place_all_bodies_at_rest_pose(_spawn_origin)
		_apply_player_appearance()
		chi_system.reset(1.0)
		health_changed.emit(self, health, MAX_HEALTH)
		chi_changed.emit(self, chi)
	else:
		global_position = Vector3.ZERO
		global_rotation = Vector3.ZERO
		_apply_player_appearance()
		reset_for_match(_spawn_origin)


func setup(id: int, color: Color, spawn_pos: Vector3, is_bot: bool = false, bot_level: int = 2) -> void:
	player_id = clampi(id, 0, 3)
	display_name = "P%d" % (player_id + 1)
	player_color = color
	is_ai = is_bot
	ai_level = clampi(bot_level, 0, 3)
	_spawn_origin = Vector3(spawn_pos.x, spawn_pos.y, 0.0)
	facing = 1.0 if spawn_pos.x <= 0.0 else -1.0
	score = 0
	_setup_done = true

	if not _rig_built and is_inside_tree():
		_build_ragdoll_rig()
		_build_auxiliary_vfx()

	if _rig_built:
		_apply_player_appearance()
		reset_for_match(_spawn_origin)


func reset_for_match(pos: Vector3) -> void:
	score = 0
	respawn_at(pos)


# A replacement player or bot should never inherit a charged move or a grip.
func release_controls() -> void:
	_last_intent.clear()
	_grab_consumed = false
	_jump_buffer_timer = 0.0
	_attack_timer = 0.0
	_combo_seq.clear()
	_combo_window_timer = 0.0
	_release_all_grabs_and_weapons(true)
	if chi_system != null:
		chi_system.cancel_all(true)
	if state == FighterState.SWINGING:
		_exit_ledge_swing(_torso.linear_velocity)
	elif is_alive and state != FighterState.STUNNED:
		state = FighterState.IDLE


func respawn_at(pos: Vector3) -> void:
	var target := Vector3(pos.x, pos.y, 0.0)
	_spawn_origin = target
	_release_all_grabs_and_weapons(false)
	if chi_system != null:
		chi_system.reset(1.0)

	health = MAX_HEALTH
	chi = 1.0
	is_alive = true
	state = FighterState.IDLE
	_stun_timer = 0.0
	_ko_timer = 0.0
	_invuln_timer = 1.25
	_hit_flash_timer = 0.0
	_contact_time = 0.0
	if _contact_cue != null:
		_contact_cue.hide()
	_attack_timer = 0.0
	_attack_cooldown = 0.0
	_combo_seq.clear()
	_combo_window_timer = 0.0
	airborne_juggle_count = 0
	_grab_escape_meter = 0.0
	_grab_immunity_timer = 0.0
	_grab_floor_slam_cooldown = 0.0
	_swing_release_cooldown = 0.0
	_swing_kick_cooldown = 0.0
	_last_intent.clear()
	_grab_consumed = false
	_step_travel = 0.0
	_walk_phase = 0.0
	_drop_through_timer = 0.0
	_grounded = false
	_on_platform = false
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_air_kick_lift_count = 0
	_somersault_accum = 0.0
	_last_attacker = null
	facing = 1.0 if target.x <= 0.0 else -1.0

	if _rig_built:
		_finish_untangle()
		_place_all_bodies_at_rest_pose(target)
		_set_limp(false)
	_recovery_left = 0.0

	health_changed.emit(self, health, MAX_HEALTH)
	chi_changed.emit(self, chi)


func get_focus_position() -> Vector3:
	if _torso != null and is_instance_valid(_torso):
		return _torso.global_position
	return global_position


func get_head_position() -> Vector3:
	if _head != null and is_instance_valid(_head):
		var pos := _head.global_position if Engine.is_in_physics_frame() else _head.get_global_transform_interpolated().origin
		return pos + Vector3.UP * 0.37
	return global_position + Vector3(0.0, 0.95, 0.0)


func get_ragdoll_bodies() -> Array[RigidBody3D]:
	return _body_list


func is_grounded() -> bool:
	return _grounded


func is_grabbed() -> bool:
	return _grabbed_by != null and is_instance_valid(_grabbed_by)


func is_ally(other: Node) -> bool:
	return team_id >= 0 and other != self and other is RagdollFighter and other.team_id == team_id


func is_holding_fighter() -> bool:
	return is_instance_valid(_grabbed_fighter)


func is_stunned() -> bool:
	return state == FighterState.STUNNED


func get_linear_velocity() -> Vector3:
	if _pelvis != null and is_instance_valid(_pelvis):
		return _pelvis.linear_velocity
	return Vector3.ZERO


func get_held_weapon() -> WeaponBase:
	if _held_weapon != null and is_instance_valid(_held_weapon):
		return _held_weapon
	return null


func heal(amount: float) -> void:
	if not is_alive or amount <= 0.0:
		return
	var next_hp: float = clampf(health + amount, 0.0, MAX_HEALTH)
	if not is_equal_approx(next_hp, health):
		health = next_hp
		health_changed.emit(self, health, MAX_HEALTH)


func add_chi(amount: float) -> void:
	if chi_system != null:
		chi_system.add_chi(amount)


func set_chi(value: float) -> void:
	if chi_system != null:
		chi_system.set_chi(value)


func release_weapon_reference(weapon: Node) -> void:
	if _held_weapon == weapon:
		_held_weapon = null
	if _held_weapon_offhand == weapon:
		_held_weapon_offhand = null


func apply_intent(intent: InputIntent, dt: float) -> void:
	_intent_applied_this_tick = true
	if intent != null:
		_last_intent.copy_from(intent)
	else:
		_last_intent.clear()
	_step_simulation(_last_intent, dt)


func _physics_process(delta: float) -> void:
	if not _rig_built:
		return
	if _intent_applied_this_tick:
		_intent_applied_this_tick = false
		return

	if is_ai and bot_controller != null:
		var ai_intent: InputIntent = bot_controller.compute_intent(self, delta)
		_step_simulation(ai_intent, delta)
	else:
		_last_intent.reset_edge_flags()
		_step_simulation(_last_intent, delta)


func _step_simulation(intent: InputIntent, dt: float) -> void:
	if not _rig_built or _pelvis == null or _torso == null:
		return

	_enforce_planar_z_zero()
	_update_timers(dt)
	_recovery_left = maxf(0, _recovery_left - dt)
	if not intent.grab_held and not intent.grab_pressed:
		_grab_consumed = false

	if not is_alive or state == FighterState.KO:
		_ko_timer += dt
		_tick_untangle(dt)
		_update_visual_feedback(dt)
		if auto_respawn and _ko_timer >= 3.0:
			respawn_at(_spawn_origin)
		return

	# Check kill plane (ring-out KO: Y < -7.0 or X < -18.0)
	var torso_pos: Vector3 = _torso.global_position
	if torso_pos.y < KILL_PLANE_Y or torso_pos.x < KILL_PLANE_X:
		var credit_attacker: Node = _last_attacker if (_last_hit_time <= 6.0 and is_instance_valid(_last_attacker)) else null
		_trigger_ko(credit_attacker, "ring_out")
		return

	_update_ground_and_oneway_pass(intent, dt)

	# Update Grabbed victim state if held by another fighter
	if is_grabbed():
		_jump_buffer_timer = 0.0
		_tick_while_grabbed(intent, dt)
		_drive_all_joints_to_pose(dt, 0.20)
		_update_visual_feedback(dt)
		return

	# Update Chi System (Energy Ball, Firefly, Chi Slam, Meditation)
	var hand_pos: Vector3 = _get_right_hand_tip()
	var can_use_chi: bool = (state != FighterState.STUNNED and state != FighterState.SWINGING)
	if chi_system != null:
		var was_busy := chi_system.is_busy() or chi_system.is_holding_ball()
		chi_system.tick(intent, dt, torso_pos, hand_pos, can_use_chi, false)
		# Specials take the hands only once the move actually starts. A failed
		# rescue at zero Chi must never drop a passenger.
		if not was_busy and (chi_system.is_busy() or chi_system.is_holding_ball()):
			_release_all_grabs_and_weapons(true)

	# Apply Firefly physics override
	if chi_system != null and chi_system.is_in_firefly():
		_tick_firefly_physics(dt)
		_drive_all_joints_to_pose(dt, 0.85)
		_update_visual_feedback(dt)
		return

	# Apply Meditation floating lotus override (works mid-air for Guided Meditation!)
	if chi_system != null and chi_system.is_meditating():
		_tick_meditation_physics(intent, dt)
		_drive_all_joints_to_pose(dt, 0.85)
		_update_visual_feedback(dt)
		return

	# Handle Stunned / Ragdoll tumble & floor recovery
	if state == FighterState.STUNNED:
		_stun_timer -= dt
		if _stun_timer <= 0.0 and (_grounded or _pelvis.linear_velocity.length() < 2.2):
			state = FighterState.IDLE
			_stun_timer = 0.0
		_recovery_left = RagdollTuning.RECOVERY_TIME
		_drive_all_joints_to_pose(dt, RagdollTuning.STUN_DRIVE)
		_update_visual_feedback(dt)
		return

	# Handle Ledge / Overhead Beam Swing state
	if state == FighterState.SWINGING:
		_tick_ledge_swing(intent, dt)
		_tick_held_objects(intent, dt)
		_drive_all_joints_to_pose(dt, 0.78)
		_update_visual_feedback(dt)
		return

	# Check entering Free Pose (F / L2+R2 / LT+RT)
	if intent.free_pose_held and state != FighterState.ATTACKING:
		state = FighterState.FREE_POSE
	elif state == FighterState.FREE_POSE and not intent.free_pose_held:
		state = FighterState.IDLE

	# Handle Grab / Pickup / Drop / Catch ChiBall / Catch Ledge
	_handle_grab_and_ledge_inputs(intent)
	if state == FighterState.SWINGING:
		_drive_all_joints_to_pose(dt, 0.78)
		_update_visual_feedback(dt)
		return

	# Handle Blocking (Circle / B / L held)
	if state != FighterState.ATTACKING and state != FighterState.FREE_POSE:
		if intent.block_held:
			state = FighterState.BLOCKING
			if intent.move.length() > 0.20:
				_block_dir = intent.move.normalized()
			else:
				_block_dir = Vector2(facing, 0.0)
		elif state == FighterState.BLOCKING:
			state = FighterState.IDLE

	# Handle Melee Attacks, 6 Combos, Weapon Throw, Grab Throw
	_handle_combat_inputs(intent, dt)

	# Update upright suspension, horizontal walk/run, floaty jump & air somersault
	_tick_locomotion_and_suspension(intent, dt)

	# Update held weapons & grabbed opponent
	_tick_held_objects(intent, dt)

	# Drive 11 joints toward current martial-arts pose
	var stiffness_scale: float = 0.92 if state == FighterState.ATTACKING else 0.82
	_drive_all_joints_to_pose(dt, stiffness_scale)
	_update_visual_feedback(dt)


func _update_timers(dt: float) -> void:
	_last_hit_time += dt
	if _coyote_timer > 0.0:
		_coyote_timer = maxf(0.0, _coyote_timer - dt)
	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - dt)
	if _drop_through_timer > 0.0:
		_drop_through_timer = maxf(0.0, _drop_through_timer - dt)
	if _combo_window_timer > 0.0:
		_combo_window_timer -= dt
		if _combo_window_timer <= 0.0:
			_combo_seq.clear()
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - dt)
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - dt)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
	if _grab_immunity_timer > 0.0:
		_grab_immunity_timer = maxf(0.0, _grab_immunity_timer - dt)
	if _grab_escape_cooldown > 0.0:
		_grab_escape_cooldown = maxf(0.0, _grab_escape_cooldown - dt)
	if _grab_floor_slam_cooldown > 0.0:
		_grab_floor_slam_cooldown = maxf(0.0, _grab_floor_slam_cooldown - dt)
	if _swing_release_cooldown > 0.0:
		_swing_release_cooldown = maxf(0.0, _swing_release_cooldown - dt)
	if _swing_kick_cooldown > 0.0:
		_swing_kick_cooldown = maxf(0.0, _swing_kick_cooldown - dt)


func _update_ground_and_oneway_pass(intent: InputIntent, dt: float) -> void:
	if intent.jump_pressed:
		if intent.move.y < -0.55 and _on_platform:
			_drop_through_timer = DROP_THROUGH_DURATION
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			_grounded = false
			for body in _body_list:
				body.linear_velocity.y = minf(body.linear_velocity.y, -2.5)
		else:
			_jump_buffer_timer = JUMP_BUFFER_TIME

	# Disable OneWayPlatform (bit 2) collision while ascending, dropping through, or grabbing a swing beam.
	var pass_oneway: bool = (_drop_through_timer > 0.0) or is_grabbed() \
		or (_pelvis.linear_velocity.y > 0.75 and not _grounded) \
		or (state == FighterState.SWINGING) \
		or (not _grounded and intent.grab_held)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return

	var ray_mask: int = LAYER_WORLD if pass_oneway else (LAYER_WORLD | LAYER_ONEWAY)
	var origin: Vector3 = _pelvis.global_position
	var query := PhysicsRayQueryParameters3D.create(
		origin + Vector3(0.0, 0.05, 0.0),
		origin + Vector3(0.0, -1.18, 0.0),
		ray_mask
	)
	query.exclude = _get_self_rids()
	var hit: Dictionary = space.intersect_ray(query)

	# Only arm a one-way surface when landing from above. A timer alone can
	# expire with the head still inside the platform and pin the entire rig.
	var was_on_platform := _on_platform
	_on_platform = false
	if not hit.is_empty() and (hit.collider.collision_layer & LAYER_ONEWAY):
		_on_platform = was_on_platform or origin.y - hit.position.y >= TARGET_STAND_HEIGHT - 0.06
		if not _on_platform:
			hit.clear()
	for body in _body_list:
		body.set_collision_mask_value(2, _on_platform)

	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"] as Vector3
		var dist: float = origin.y - hit_pos.y
		if dist <= 1.12 and _pelvis.linear_velocity.y <= 3.5:
			if not _grounded and _pelvis.linear_velocity.y < -2.5 and not is_grabbed() and state != FighterState.SWINGING:
				_recovery_left = RagdollTuning.RECOVERY_TIME
				sfx_event.emit("foot_tap", hit_pos)
			_grounded = true
			_ground_y = hit_pos.y
			_coyote_timer = COYOTE_TIME
			_air_kick_lift_count = 0
			_somersault_accum = 0.0
			_grounded_reset_timer += dt
			if _grounded_reset_timer >= 0.18:
				airborne_juggle_count = 0
			return

	_grounded = false
	_step_travel = 0.0
	_grounded_reset_timer = 0.0


func _tick_locomotion_and_suspension(intent: InputIntent, dt: float) -> void:
	var move_x: float = intent.move.x
	if absf(move_x) > 0.15 and state != FighterState.FREE_POSE and state != FighterState.ATTACKING:
		facing = 1.0 if move_x > 0.0 else -1.0

	var is_charging_slam: bool = (chi_system != null and chi_system.is_charging_slam())
	var max_speed: float = MOVE_SPEED
	if state == FighterState.BLOCKING or is_charging_slam:
		max_speed = BLOCK_MOVE_SPEED
	elif _held_weapon != null or _grabbed_fighter != null:
		max_speed = CARRY_MOVE_SPEED
	elif state == FighterState.FREE_POSE:
		max_speed = 2.0

	# Horizontal drive (strong on ground, responsive air control)
	var target_vx: float = move_x * max_speed if not is_charging_slam else 0.0
	var accel_gain: float = 11.0 if _grounded else 4.2
	var force_x: float = clampf((target_vx - _pelvis.linear_velocity.x) * _total_mass * accel_gain, -260.0, 260.0)
	_pelvis.apply_central_force(Vector3(force_x * 0.65, 0.0, 0.0))
	_torso.apply_central_force(Vector3(force_x * 0.35, 0.0, 0.0))

	if _grounded and absf(move_x) > 0.15 and absf(_pelvis.linear_velocity.x) > 0.7:
		_step_travel += absf(_pelvis.linear_velocity.x) * dt
		if _step_travel >= 1.45:
			_step_travel -= 1.45
			sfx_event.emit("foot_tap", Vector3(_pelvis.global_position.x, _ground_y, 0.0))
	if _grounded and absf(move_x) > 0.15 and state != FighterState.BLOCKING:
		_walk_phase += dt * absf(move_x) * 11.0
	else:
		_walk_phase = lerpf(_walk_phase, 0.0, clampf(dt * 8.0, 0.0, 1.0))

	# Clamped upright suspension spring on torso/pelvis (F = k*(h_target - h) - d*v_y + m*g)
	if _grounded and _drop_through_timer <= 0.0:
		var current_h: float = _pelvis.global_position.y - _ground_y
		var v_y: float = _pelvis.linear_velocity.y
		var k_h := RagdollTuning.SUSPENSION_STIFFNESS
		var d_h := RagdollTuning.SUSPENSION_DAMPING
		var susp_f: float = k_h * (TARGET_STAND_HEIGHT - current_h) - d_h * v_y + _total_mass * _gravity
		susp_f = clampf(susp_f, -120.0, 560.0)
		_torso.apply_central_force(Vector3(0.0, susp_f * 0.60, 0.0))
		_pelvis.apply_central_force(Vector3(0.0, susp_f * 0.40, 0.0))

	# Upright balance torque (strong when standing, relaxed when somersaulting in air)
	var doing_somersault: bool = (not _grounded and absf(intent.air_tilt) > 0.20 and state != FighterState.ATTACKING)
	if doing_somersault:
		var spin_torque: float = -intent.air_tilt * 34.0
		_torso.apply_torque(Vector3(0.0, 0.0, spin_torque))
		_pelvis.apply_torque(Vector3(0.0, 0.0, spin_torque * 0.6))
		_somersault_accum += absf(_torso.angular_velocity.z) * dt
		if _somersault_accum >= TAU * 0.85:
			_somersault_accum -= TAU * 0.85
			add_chi(0.14)
			sfx_event.emit("whoosh", _torso.global_position)
	else:
		var lean_target: float = clampf(-move_x * 0.14, -0.18, 0.18) if _grounded else 0.0
		lean_target += _wobble() * RagdollTuning.LEAN_SWAY
		var upright_k: float = RagdollTuning.STAND_STIFFNESS if _grounded else 28.0
		var upright_d: float = RagdollTuning.STAND_DAMPING if _grounded else 5.5
		var torso_err: float = wrapf(lean_target - _torso.rotation.z, -PI, PI)
		var pelvis_err: float = wrapf(lean_target * 0.5 - _pelvis.rotation.z, -PI, PI)
		_torso.apply_torque(Vector3(0.0, 0.0, clampf(torso_err * upright_k - _torso.angular_velocity.z * upright_d, -95.0, 95.0)))
		_pelvis.apply_torque(Vector3(0.0, 0.0, clampf(pelvis_err * (upright_k * 0.8) - _pelvis.angular_velocity.z * upright_d, -75.0, 75.0)))

	# Floaty martial-arts jump
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and not is_charging_slam:
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_grounded = false
		for b in _body_list:
			b.linear_velocity.y = maxf(b.linear_velocity.y, 0.0) + JUMP_VELOCITY * 0.92
		_torso.linear_velocity.y = JUMP_VELOCITY
		_pelvis.linear_velocity.y = JUMP_VELOCITY
		sfx_event.emit("whoosh", _pelvis.global_position)

	# Slight floaty martial-arts apex hang when holding Jump near peak
	if not _grounded and intent.jump_held and absf(_pelvis.linear_velocity.y) < 2.6:
		_torso.apply_central_force(Vector3(0.0, _total_mass * _gravity * 0.24, 0.0))


func _tick_firefly_physics(_dt: float) -> void:
	var dir: Vector2 = chi_system.firefly_dir
	var vel := Vector3(dir.x * ChiSystem.FIREFLY_SPEED, dir.y * ChiSystem.FIREFLY_SPEED, 0.0)
	facing = 1.0 if dir.x >= 0.0 else -1.0
	# Rotate around the chest while accelerating. Giving every part only
	# the same forward velocity damps the very rotation the pose needs.
	var body_angle := atan2(dir.y, dir.x) - PI * 0.5
	var err := angle_difference(_torso.rotation.z, body_angle)
	var spin := Vector3.BACK * clampf(err * 12.0, -10.0, 10.0)
	for body in _body_list:
		var turn := spin.cross(body.global_position - _torso.global_position)
		body.linear_velocity = body.linear_velocity.lerp(vel + turn, 0.45)
	_torso.apply_torque(Vector3.BACK * clampf(err * 55.0 - _torso.angular_velocity.z * 6.0, -70.0, 70.0))


func _tick_meditation_physics(intent: InputIntent, _dt: float) -> void:
	# Counteract gravity for floating lotus meditation + allow slow LS drift (Guided Meditation!).
	var drift_vx: float = intent.move.x * 2.4
	var target_vy: float = 0.55 if _grounded else -0.35
	for b in _body_list:
		var anti_g: float = b.mass * _gravity * 1.02
		var damp_y: float = (target_vy - b.linear_velocity.y) * b.mass * 6.0
		var drift_x: float = (drift_vx - b.linear_velocity.x) * b.mass * 3.5
		b.apply_central_force(Vector3(drift_x, anti_g + damp_y, 0.0))

	var torso_err: float = wrapf(-_torso.rotation.z, -PI, PI)
	var pelvis_err: float = wrapf(-_pelvis.rotation.z, -PI, PI)
	_torso.apply_torque(Vector3(0.0, 0.0, clampf(torso_err * 60.0 - _torso.angular_velocity.z * 8.0, -75.0, 75.0)))
	_pelvis.apply_torque(Vector3(0.0, 0.0, clampf(pelvis_err * 50.0 - _pelvis.angular_velocity.z * 8.0, -65.0, 65.0)))


# Blend directional alignment with distance. Without stick input retain the
# familiar priority of beam, incoming ball, prop, then opponent.
func _grab_score(point: Vector3, aim: Vector2, reach: float, priority: int) -> float:
	var delta := point - _torso.global_position
	var distance := delta.length()
	if distance > reach:
		return -INF
	if aim == Vector2.ZERO:
		return priority - distance / reach
	var alignment := aim.dot(Vector2(delta.x, delta.y).normalized())
	return alignment - 0.25 * distance / reach if alignment >= 0.25 else -INF


func _handle_grab_and_ledge_inputs(intent: InputIntent) -> void:
	if chi_system.is_busy() or chi_system.is_holding_ball():
		return
	if _grab_consumed or not (intent.grab_pressed or intent.grab_held):
		return
	if is_holding_fighter():
		if intent.grab_pressed:
			_release_grabbed_fighter(Vector3(facing * 2.5, 2.0, 0.0))
			_grab_consumed = true
		return

	var aim := intent.move.normalized() if intent.move.length() > 0.25 else Vector2.ZERO
	var beam := Vector3.INF
	var best := -INF
	var target: Node
	if not _grounded and _swing_release_cooldown <= 0.0 and _held_weapon_offhand == null:
		beam = _find_nearby_grab_zone()
		if beam != Vector3.INF:
			best = _grab_score(beam, aim, 1.55, 4)

	var offhand := state == FighterState.FREE_POSE and get_held_weapon() != null and _held_weapon_offhand == null
	if intent.grab_pressed and get_held_weapon() != null and not offhand:
		if best == -INF:
			_drop_held_weapons()
			_grab_consumed = true
			return
	elif intent.grab_pressed:
		for ball: ChiBall in get_tree().get_nodes_in_group("chi_balls"):
			if offhand or not ball.can_be_caught_by(self):
				continue
			var score_ball := _grab_score(ball.global_position, aim, 1.65, 3)
			if score_ball > best:
				target = ball
				best = score_ball
		for weapon: WeaponBase in get_tree().get_nodes_in_group("weapons"):
			if not weapon.can_be_grabbed_by(self):
				continue
			var score_prop := _grab_score(weapon.global_position, aim, 1.45, 2)
			if score_prop > best:
				target = weapon
				best = score_prop
		if not offhand:
			for other: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
				if other == self or is_ally(other) or not other.is_alive or other.is_grabbed() or other._grab_immunity_timer > 0.0:
					continue
				var score_other := _grab_score(other.get_focus_position(), aim, 1.15, 1)
				if score_other > best:
					target = other
					best = score_other

	# A held button can catch a beam while rising, but cannot switch after
	# picking something up, releasing it, or jumping away from a beam.
	if best == -INF:
		return
	_grab_consumed = true
	if target == null:
		_enter_ledge_swing(beam)
	elif target is ChiBall:
		chi_system.accept_caught_ball(target)
	elif target is WeaponBase:
		if target is PickupItem and target.try_consume_by(self):
			return
		if offhand:
			_held_weapon_offhand = target
			target.on_picked_up(self, _lower_arm_l)
		else:
			_held_weapon = target
			target.on_picked_up(self, _lower_arm_r)
	elif target is RagdollFighter:
		_grab_fighter(target)


func _handle_combat_inputs(intent: InputIntent, dt: float) -> void:
	# Active attack state tick
	if state == FighterState.ATTACKING:
		_attack_timer -= dt
		# Follow the extending limb through its active frames until contact.
		if not _attack_hit_applied and _attack_timer <= _attack_duration * 0.65 and _attack_timer >= _attack_duration * 0.08:
			_attack_hit_applied = _execute_melee_hit_check()
		if _attack_timer <= 0.0:
			state = FighterState.IDLE
		return

	if state == FighterState.BLOCKING or state == FighterState.FREE_POSE:
		return

	# Punch button while carrying a Chi Ball -> throw Chi Ball!
	if intent.punch_pressed and chi_system != null and chi_system.is_holding_ball():
		chi_system.throw_held_ball(intent.move, _get_right_hand_tip())
		return

	# An unsuccessful simultaneous rescue chord must not also throw.
	if intent.chi_mod_pressed and intent.punch_held and (is_holding_fighter() or get_held_weapon() != null):
		return

	# Punch button while grabbing an opponent -> throw opponent!
	if intent.punch_pressed and _grabbed_fighter != null:
		var throw_dir: Vector2 = intent.move.normalized() if intent.move.length() > 0.2 else Vector2(facing, 0.35).normalized()
		var launch := Vector3(throw_dir.x * 16.5, maxf(throw_dir.y * 16.5, 5.5), 0.0)
		_release_grabbed_fighter(launch)
		sfx_event.emit("whoosh", _torso.global_position)
		return

	# Punch button while holding a weapon -> rapid-fire Shuriken OR throw weapon!
	if intent.punch_pressed and _held_weapon != null and is_instance_valid(_held_weapon):
		var aim_dir: Vector2 = intent.move.normalized() if intent.move.length() > 0.2 else Vector2(facing, 0.15).normalized()
		if _held_weapon.use_primary_action(self, aim_dir):
			return
		var w: WeaponBase = _held_weapon
		_held_weapon = null
		w.on_thrown(self, Vector3(aim_dir.x * 17.5, aim_dir.y * 17.5 + 2.5, 0.0))
		return

	if _attack_cooldown > 0.0:
		return

	# 6-combo martial arts system (360-degree directional aim via Left Stick)
	if intent.punch_pressed:
		_start_combo_attack("P", intent.move)
	elif intent.kick_pressed:
		_start_combo_attack("K", intent.move)


func _start_combo_attack(step: String, stick_aim: Vector2) -> void:
	if _combo_window_timer <= 0.0 or _combo_seq.size() >= 3:
		_combo_seq.clear()
	_combo_seq.append(step)
	_combo_window_timer = COMBO_WINDOW

	var seq_key: String = "".join(_combo_seq)
	var aim: Vector2 = stick_aim.normalized() if stick_aim.length() > 0.22 else Vector2(facing, 0.12).normalized()
	if absf(aim.x) > 0.15:
		facing = 1.0 if aim.x > 0.0 else -1.0

	_attack_aim = aim
	_attack_hit_applied = false
	_attack_is_kick = (step == "K")
	_attack_knockdown = false
	_attack_duration = 0.22
	_attack_cooldown = 0.16

	# Match all 6 named combos from research/01-combat-controls-chi.md §2.2
	match seq_key:
		"KP":
			_attack_name = "Plastic Fist"
			_attack_damage = 13.0
			_attack_kb = Vector2(aim.x * 13.5, maxf(aim.y * 9.0, 4.5))
			_attack_duration = 0.26
			_attack_knockdown = false
		"KKP":
			_attack_name = "Plastic Ram"
			_attack_damage = 18.0
			_attack_kb = Vector2(aim.x * 18.0, maxf(aim.y * 10.0, 6.0))
			_attack_duration = 0.30
			_attack_knockdown = true
			_combo_seq.clear()
		"KKK":
			_attack_name = "Back Kick"
			_attack_damage = 17.0
			_attack_kb = Vector2(aim.x * 16.0, maxf(aim.y * 11.0, 6.5))
			_attack_duration = 0.28
			_attack_knockdown = true
			_combo_seq.clear()
		"PK":
			_attack_name = "Lob Kick"
			_attack_damage = 12.0
			_attack_kb = Vector2(aim.x * 4.5, 15.2) # High juggle launcher!
			_attack_duration = 0.26
			_attack_knockdown = false
		"PPK":
			_attack_name = "Side Kick"
			_attack_damage = 17.5
			_attack_kb = Vector2(aim.x * 18.5, maxf(aim.y * 9.5, 5.5))
			_attack_duration = 0.28
			_attack_knockdown = true
			_combo_seq.clear()
		"PPP":
			_attack_name = "Uppercut"
			_attack_damage = 16.5
			_attack_kb = Vector2(aim.x * 5.0, 14.5) # Launches opponent off their feet!
			_attack_duration = 0.28
			_attack_knockdown = true
			_combo_seq.clear()
		_:
			_attack_name = "Kick" if _attack_is_kick else "Punch"
			_attack_damage = 9.0 if _attack_is_kick else 7.5
			_attack_kb = Vector2(aim.x * (9.0 if _attack_is_kick else 7.2), maxf(aim.y * 8.5, 3.8))
			if _combo_seq.size() >= 3:
				_combo_seq.clear()

	state = FighterState.ATTACKING
	_attack_timer = _attack_duration

	# Physical lunge / limb snap impulse
	var lunge_strength: float = 5.5 if _attack_name == "Plastic Ram" else 2.2
	_torso.apply_central_impulse(Vector3(aim.x * lunge_strength, aim.y * lunge_strength * 0.5, 0.0))
	if _attack_is_kick:
		_lower_leg_r.apply_central_impulse(Vector3(aim.x * 6.5, aim.y * 6.5, 0.0))
		# Classic Air Walk technique: first 2 diagonal-up air kicks give subtle upward lift!
		if not _grounded and aim.y > 0.15 and _air_kick_lift_count < 2:
			_air_kick_lift_count += 1
			_pelvis.linear_velocity.y = maxf(_pelvis.linear_velocity.y + 4.8, 5.2)
			_torso.linear_velocity.y = maxf(_torso.linear_velocity.y + 4.8, 5.2)
	else:
		_lower_arm_r.apply_central_impulse(Vector3(aim.x * 6.0, aim.y * 6.0, 0.0))

	sfx_event.emit("whoosh", _torso.global_position)


func _execute_melee_hit_check() -> bool:
	return _strike_contact(_attack_is_kick, _attack_kb, _attack_damage, _attack_knockdown, _attack_name)


func _strike_contact(kick: bool, kb: Vector2, damage: float, knockdown: bool, tag: String) -> bool:
	var strike_origin := _lower_leg_r.to_global(Vector3(0, -0.16, 0)) if kick else _get_right_hand_tip()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.20 if kick else 0.16
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = strike_origin
	query.collision_mask = LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP
	query.exclude = _get_self_rids()
	var struck := {}
	var hit_any := false
	var impact := false
	for contact in get_world_3d().direct_space_state.intersect_shape(query):
		var rb := contact.collider as RigidBody3D
		if rb == null or rb == _held_weapon or rb == _held_weapon_offhand:
			continue
		var victim := rb.get_meta("fighter") as RagdollFighter if rb.has_meta("fighter") else null
		if victim != null and not is_ally(victim) and victim.is_alive and not struck.has(victim):
			struck[victim] = true
			var hp_before := victim.health
			victim.receive_hit(damage, Vector3(kb.x, kb.y, 0), self, knockdown, tag)
			if victim.health < hp_before:
				impact = true
				_show_contact(strike_origin, false)
			elif victim.state == FighterState.BLOCKING and victim._invuln_timer <= 0.0:
				_show_contact(strike_origin, true)
			hit_any = true
		elif rb.is_in_group("weapons") and not struck.has(rb):
			struck[rb] = true
			var imp := Vector3(kb.x * 0.7, maxf(kb.y * 0.6, 3.0), 0.0)
			rb.apply_central_impulse(imp)
			impact = true
			if rb.has_method("receive_weapon_hit"):
				rb.call("receive_weapon_hit", damage, imp, self)
			hit_any = true

	if impact:
		sfx_event.emit("kick" if kick else "punch", strike_origin)
	return hit_any


func receive_hit(damage: float, knockback: Vector3, attacker: Node, cause_knockdown: bool = false, source_tag: String = "melee") -> void:
	if not is_alive or _invuln_timer > 0.0 or is_ally(attacker):
		return

	# Check directional Block shield!
	if source_tag != "ricochet" and state == FighterState.BLOCKING and not is_stunned():
		var incoming_dir := Vector2(-knockback.x, -knockback.y)
		if attacker != null and is_instance_valid(attacker) and attacker.has_method("get_focus_position"):
			var a_pos: Vector3 = attacker.call("get_focus_position") as Vector3
			incoming_dir = Vector2(a_pos.x - _torso.global_position.x, a_pos.y - _torso.global_position.y)
		if incoming_dir.length_squared() > 0.01:
			var dot_val: float = incoming_dir.normalized().dot(_block_dir.normalized())
			# Block covers +/- 75 degrees around aimed shield direction
			if dot_val >= 0.25:
				var is_lv5_ball: bool = (source_tag == "chi_ball_lv5")
				var chip_dmg: float = damage * 0.15 if is_lv5_ball else 0.0
				if chip_dmg > 0.0:
					health = maxf(1.0, health - chip_dmg)
					health_changed.emit(self, health, MAX_HEALTH)
				_torso.apply_central_impulse(Vector3(knockback.x * 0.22, knockback.y * 0.12, 0.0))
				sfx_event.emit("block", _torso.global_position)
				return

	# Interrupt active Meditation or Slam charge on hit
	if chi_system != null:
		chi_system.on_fighter_damaged()

	# Release grab or ledge swing on heavy hit
	if state == FighterState.SWINGING and damage >= 10.0:
		_exit_ledge_swing(Vector3(knockback.x * 0.4, knockback.y * 0.4, 0.0))
	if _grabbed_fighter != null and (damage >= 10.0 or cause_knockdown or knockback.length() >= 11.5):
		_release_grabbed_fighter(Vector3.ZERO)

	var dealt := minf(health, damage)
	health -= dealt
	_hit_flash_timer = 0.14
	if attacker != null and attacker != self:
		_last_attacker = attacker
		_last_hit_time = 0.0

	# Apply ragdoll impulse cleanly across torso & pelvis
	var kb_planar := Vector3(knockback.x, knockback.y, 0.0)
	_torso.linear_velocity = Vector3(kb_planar.x, kb_planar.y, 0.0)
	_pelvis.linear_velocity = Vector3(kb_planar.x * 0.88, kb_planar.y * 0.88, 0.0)
	_torso.angular_velocity.z += clampf(-kb_planar.x * 0.7, -10.0, 10.0)

	# Air juggle tracking & bonus Chi award!
	if not _grounded and attacker != null and attacker != self and is_instance_valid(attacker):
		airborne_juggle_count += 1
		if attacker.has_signal("juggle_hit"):
			attacker.emit_signal("juggle_hit", attacker, self, airborne_juggle_count)
		else:
			juggle_hit.emit(attacker, self, airborne_juggle_count)
		if attacker.has_method("add_chi"):
			var bonus_chi: float = 0.24 * float(mini(airborne_juggle_count, 5))
			attacker.call("add_chi", bonus_chi)
	elif attacker != null and attacker != self and is_instance_valid(attacker) and attacker.has_method("add_chi"):
		var base_gain: float = 0.32 if cause_knockdown else 0.18
		attacker.call("add_chi", base_gain)

	# Trigger Stunned/Ragdoll state (~1 s recovery with green knockdown sphere)
	if cause_knockdown or damage >= 14.0 or kb_planar.length() >= 11.5:
		# A captive skips the ordinary stun clock. Break the grip before
		# tumbling, keeping the incoming impulse and attack attribution.
		if is_grabbed():
			_grabbed_by._release_grabbed_fighter(Vector3.ZERO)
		_drop_held_weapons()
		state = FighterState.STUNNED
		_stun_timer = 1.0
		_tumble(kb_planar)
	else:
		_vary_recoil(RagdollTuning.LIGHT_HIT_SCALE * kb_planar.length() / 11.5)

	damaged.emit(self, dealt, attacker)
	health_changed.emit(self, health, MAX_HEALTH)
	sfx_event.emit("plastic_clack", _torso.global_position)

	if health <= 0.0:
		_trigger_ko(attacker, source_tag)


func celebrate() -> void:
	# Results freeze the physics tree. Move only the mesh holders, in world up.
	var hops := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for body in _body_list:
		var holder: Node3D = _visual_nodes[body.name]
		var up := body.global_basis.inverse() * Vector3.UP
		hops.parallel().tween_method(_victory_arc.bind(holder, holder.position, up), 0.0, 2.0, 0.64)


func _victory_arc(time: float, holder: Node3D, rest: Vector3, up: Vector3) -> void:
	var phase := fmod(time, 1.0)
	var height := 0.36 if time < 1.0 else 0.17
	holder.position = rest + up * height * 4.0 * phase * (1.0 - phase)


func _set_limp(limp: bool) -> void:
	# Retain anatomical stops and anchors, release all pose motors.
	for body in _body_list:
		body.angular_damp = RagdollTuning.KO_DAMP if limp else RagdollTuning.angular_damping(body.name)
	for joint in _joints.values():
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, not limp)


func _tumble(launch: Vector3) -> void:
	# Rotate around the mass centre so the throw keeps its range. Spinning
	# just the torso loses nearly all of the kick to the constraint solver.
	var center := Vector3.ZERO
	for body in _body_list:
		center += body.global_position * body.mass
	center /= _total_mass
	var step := ((_reaction_index + 1) * 3) % 7
	var offset := (step - 3) / 3.0
	var direction := -signf(launch.x) if absf(launch.x) > 0.1 else facing
	var spin := direction * (RagdollTuning.TUMBLE_SPEED + RagdollTuning.TUMBLE_VARIANCE * offset)
	for body in _body_list:
		var tangent := Vector3.BACK.cross(body.global_position - center) * spin
		body.linear_velocity += tangent + Vector3.UP * 0.42
		body.angular_velocity.z = spin
	_vary_recoil(1.0)


func _vary_recoil(strength: float) -> void:
	# Golden-angle steps keep the limb response out of sync with the seven
	# tumble speeds without consuming random numbers from the match or bots.
	_reaction_index += 1
	var phase := _reaction_index * 2.39996323
	var arms := Vector3(cos(phase), sin(phase), 0) * RagdollTuning.ARM_IMPULSE * strength
	var legs := Vector3.RIGHT * sin(phase) * RagdollTuning.LEG_IMPULSE * strength
	_lower_arm_l.apply_central_impulse(arms)
	_lower_arm_r.apply_central_impulse(-arms)
	_lower_leg_l.apply_central_impulse(legs)
	_lower_leg_r.apply_central_impulse(-legs)
	_head.angular_velocity.z += cos(phase) * RagdollTuning.HEAD_SPIN_VARIANCE * strength


func _trigger_ko(attacker: Node, cause: String) -> void:
	if not is_alive:
		return
	is_alive = false
	health = 0.0
	state = FighterState.KO
	_ko_timer = 0.0
	_release_all_grabs_and_weapons(true)
	_set_limp(true)
	for body in _body_list:
		_set_body_contacts(body, false)
	if chi_system != null:
		chi_system.cancel_all(true)

	var ko_pos: Vector3 = _torso.global_position
	health_changed.emit(self, 0.0, MAX_HEALTH)
	ko_occurred.emit(self, attacker, cause)
	sfx_event.emit("gong_ko", ko_pos)
	_spawn_ko_streamer_vfx(ko_pos)

	if attacker != null and attacker != self and is_instance_valid(attacker) and attacker.has_method("add_chi"):
		attacker.call("add_chi", 1.0)


func _tick_held_objects(intent: InputIntent, dt: float) -> void:
	# Main hand weapon
	if _held_weapon != null:
		if not is_instance_valid(_held_weapon) or _held_weapon.holder != self:
			_held_weapon = null
		else:
			var swing_vec: Vector2 = intent.right_stick
			if state == FighterState.FREE_POSE and swing_vec.length_squared() < 0.04:
				swing_vec = Vector2(facing, 0.0)
			_held_weapon.apply_swing_input(swing_vec, _get_right_hand_tip(), facing, dt)

	# Offhand weapon (Free Pose dual-wielding, e.g. two sets of Nunchaku!)
	if _held_weapon_offhand != null:
		if not is_instance_valid(_held_weapon_offhand) or _held_weapon_offhand.holder != self:
			_held_weapon_offhand = null
		else:
			_held_weapon_offhand.apply_swing_input(intent.move, _get_left_hand_tip(), facing, dt)

	# Grabbed opponent fighter: spring tether + Right Stick swing/slam into floor!
	if _grabbed_fighter != null:
		if not is_instance_valid(_grabbed_fighter) or not _grabbed_fighter.is_alive:
			_grabbed_fighter = null
			return
		var anchor: Vector3 = _get_right_hand_tip()
		if intent.right_stick.length() > 0.20:
			var rs: Vector2 = intent.right_stick.normalized()
			anchor = _torso.global_position + Vector3(rs.x * 1.15, rs.y * 1.15, 0.0)
		var v_torso: RigidBody3D = _grabbed_fighter._torso
		var err: Vector3 = anchor - v_torso.global_position
		err.z = 0.0
		# Accelerate the whole puppet so its weight does not stretch the grip.
		var acceleration := err * 180.0 + (_torso.linear_velocity - v_torso.linear_velocity) * 22.0
		acceleration.y += _gravity
		for body in _grabbed_fighter._body_list:
			body.apply_central_force(acceleration.limit_length(95.0) * body.mass)

		# Slamming grabbed foe downward into floor deals floor-slam damage!
		if _grab_floor_slam_cooldown <= 0.0 and intent.right_stick.y < -0.55 and v_torso.linear_velocity.y < -5.5 and v_torso.global_position.y < _ground_y + 0.75:
			_grab_floor_slam_cooldown = 0.55
			_grabbed_fighter.receive_hit(8.5, Vector3(facing * 3.0, 5.0, 0.0), self, false, "grab_slam")
			sfx_event.emit("plastic_clack", v_torso.global_position)


# Avoid the tether pulling the captive into the carrier's own colliders.
func _set_grip_collisions(victim: RagdollFighter, enabled: bool) -> void:
	for body in _body_list:
		for other in victim._body_list:
			if enabled:
				body.remove_collision_exception_with(other)
			else:
				body.add_collision_exception_with(other)


func _grab_fighter(victim: RagdollFighter) -> void:
	if victim == null or victim == self or victim.is_grabbed() or victim._grab_immunity_timer > 0.0:
		return
	victim._release_all_grabs_and_weapons(true)
	_grabbed_fighter = victim
	victim._grabbed_by = self
	_set_grip_collisions(victim, false)
	victim.state = FighterState.IDLE
	victim.chi_system.cancel_all(true)
	victim._jump_buffer_timer = 0.0
	victim._grab_escape_meter = 0.0
	victim._grab_escape_cooldown = 0.0
	sfx_event.emit("grab", _torso.global_position)


func _release_grabbed_fighter(launch_vel: Vector3) -> void:
	if _grabbed_fighter == null:
		return
	var victim: RagdollFighter = _grabbed_fighter
	_grabbed_fighter = null
	if is_instance_valid(victim):
		_set_grip_collisions(victim, true)
		victim._grabbed_by = null
		victim._grab_escape_meter = 0.0
		victim._grab_immunity_timer = 0.55
		if launch_vel.length_squared() > 1.0:
			# Move the entire rig at release so hanging limbs don't absorb the throw.
			for body in victim._body_list:
				body.linear_velocity = launch_vel * 0.72
			victim._tumble(launch_vel)
			victim.state = FighterState.STUNNED
			victim._stun_timer = 0.75
			victim._last_attacker = self
			victim._last_hit_time = 0.0


func _tick_while_grabbed(intent: InputIntent, dt: float) -> void:
	# Same-room fairness grab escape: holding LB/I or shaking fills meter capped at 6 inputs/s!
	var step_rate: float = 1.0 / ESCAPE_RATE_CAP
	if intent.chi_mod_held or intent.shake_intensity > 0.30:
		_grab_escape_meter += 0.62 * dt
	elif (intent.chi_mod_pressed or intent.jump_pressed or intent.punch_pressed) and _grab_escape_cooldown <= 0.0:
		_grab_escape_cooldown = step_rate
		_grab_escape_meter += 0.16

	if _grab_escape_meter >= 1.0 and _grabbed_by != null and is_instance_valid(_grabbed_by):
		var pop_dir: float = signf(_torso.global_position.x - _grabbed_by.get_focus_position().x)
		if is_zero_approx(pop_dir):
			pop_dir = 1.0
		_grabbed_by._release_grabbed_fighter(Vector3(pop_dir * 6.5, 5.5, 0.0))
		state = FighterState.IDLE
		_stun_timer = 0.0
		sfx_event.emit("whoosh", _torso.global_position)


func _drop_held_weapons() -> void:
	var vel: Vector3 = _pelvis.linear_velocity + Vector3(facing * 2.0, 2.0, 0.0)
	if _held_weapon != null and is_instance_valid(_held_weapon):
		_held_weapon.on_dropped(vel)
	_held_weapon = null
	if _held_weapon_offhand != null and is_instance_valid(_held_weapon_offhand):
		_held_weapon_offhand.on_dropped(vel)
	_held_weapon_offhand = null


func _release_all_grabs_and_weapons(drop_weapons: bool) -> void:
	if _grabbed_fighter != null:
		_release_grabbed_fighter(Vector3.ZERO)
	if _grabbed_by != null and is_instance_valid(_grabbed_by):
		_grabbed_by._release_grabbed_fighter(Vector3.ZERO)
	_grabbed_by = null
	if drop_weapons:
		_drop_held_weapons()
	else:
		if _held_weapon != null and is_instance_valid(_held_weapon):
			_held_weapon.on_dropped(Vector3.ZERO)
		if _held_weapon_offhand != null and is_instance_valid(_held_weapon_offhand):
			_held_weapon_offhand.on_dropped(Vector3.ZERO)
		_held_weapon = null
		_held_weapon_offhand = null


# --- Ledge / Overhead Swing Beam Mechanics ---

func _find_nearby_grab_zone() -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return Vector3.INF
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.98
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, _head.global_position)
	query.collision_mask = LAYER_GRAB_ZONE
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_shape(query, 4)
	if hits.is_empty():
		return Vector3.INF
	var best_pos := Vector3.INF
	var best_dist: float = 999.0
	for h in hits:
		var col_obj: Variant = h.get("collider", null)
		if col_obj is Node3D:
			var p: Vector3 = (col_obj as Node3D).global_position
			p.z = 0.0
			var d: float = p.distance_to(_head.global_position)
			if d < best_dist:
				best_dist = d
				best_pos = p
	return best_pos


func _enter_ledge_swing(anchor: Vector3) -> void:
	state = FighterState.SWINGING
	_swing_time = 0.0
	_swing_kick_active = false
	_swing_left = get_held_weapon() != null
	_swing_anchor = Vector3(anchor.x, anchor.y, 0.0)
	var offset: Vector2 = Vector2(_torso.global_position.x - _swing_anchor.x, _torso.global_position.y - _swing_anchor.y)
	_swing_angle = atan2(offset.y, offset.x) if offset.length_squared() > 0.01 else -PI * 0.5
	var tangent := Vector2(-sin(_swing_angle), cos(_swing_angle))
	var v_xy := Vector2(_torso.linear_velocity.x, _torso.linear_velocity.y)
	_swing_ang_vel = clampf(v_xy.dot(tangent) / SWING_RADIUS, -8.0, 8.0)
	_swing_chi_accum = 0.0
	sfx_event.emit("grab", _swing_anchor)


func _tick_ledge_swing(intent: InputIntent, dt: float) -> void:
	var radius := SWING_RADIUS
	_swing_time += dt
	# Pendulum gravity + Left Stick swing pumping
	var grav_acc: float = -(_gravity / radius) * cos(_swing_angle) * 0.72
	var tangent := Vector2(-sin(_swing_angle), cos(_swing_angle))
	var pump_acc: float = intent.move.dot(tangent) * 14.5
	_swing_ang_vel += (grav_acc + pump_acc) * dt
	_swing_ang_vel *= clampf(1.0 - 0.35 * dt, 0.90, 1.0)
	_swing_ang_vel = clampf(_swing_ang_vel, -10.5, 10.5)
	_swing_angle = wrapf(_swing_angle + _swing_ang_vel * dt, -PI, PI)

	# Build Chi as fighter swings full arcs!
	_swing_chi_accum += absf(_swing_ang_vel) * dt
	if _swing_chi_accum >= TAU * 0.75:
		_swing_chi_accum -= TAU * 0.75
		add_chi(0.14)

	# Kick / Triangle: Swing-Kick (kick-start boost + hits nearby foes!)
	if intent.kick_pressed and _swing_kick_cooldown <= 0.0:
		_swing_kick_cooldown = 0.35
		var dir_sign: float = signf(_swing_ang_vel) if absf(_swing_ang_vel) > 0.5 else facing
		_swing_ang_vel = clampf(_swing_ang_vel + dir_sign * 4.5, -10.5, 10.5)
		_swing_kick_active = true
		sfx_event.emit("whoosh", _torso.global_position)
	if _swing_kick_active and _swing_kick_cooldown >= 0.18:
		var dir := tangent * signf(_swing_ang_vel)
		var kb := Vector2(dir.x * 15.0, maxf(dir.y * 12.0, 6.5))
		_swing_kick_active = not _strike_contact(true, kb, 14.0, true, "swing_kick")

	# Drive a common angular motion about the gripping hand. The corrective
	# translation is shared so the active joints can still bend under load.
	var radial := Vector3(cos(_swing_angle), sin(_swing_angle), 0.0)
	var target_pos := _swing_anchor + radial * radius
	var hand := _get_left_hand_tip() if _swing_left else _get_right_hand_tip()
	var catch_weight := smoothstep(0.06, 0.24, _swing_time)
	var correction := (target_pos - _torso.global_position).lerp(_swing_anchor - hand, catch_weight)
	var turn := _swing_ang_vel * dt
	for body in _body_list:
		var offset := body.global_position - _swing_anchor
		var orbit := (offset.rotated(Vector3.BACK, turn) - offset) / dt
		body.linear_velocity = body.linear_velocity.lerp(orbit + (correction * 40.0).limit_length(8.0), 0.5)
	var body_angle := _swing_angle + PI * 0.5
	for body in [_torso, _pelvis]:
		body.angular_velocity.z = _swing_ang_vel + angle_difference(body.rotation.z, body_angle) * 18.0

	# Jump (Space/Cross) or releasing Grab launches off the beam!
	if intent.jump_pressed or not intent.grab_held:
		var steer := Vector3(intent.move.x * 4.8, maxf(intent.move.y * 4.8, 3.8), 0.0)
		var tang_vel := Vector3(tangent.x, tangent.y, 0) * _swing_ang_vel * radius
		var launch := tang_vel + steer + Vector3(0.0, 3.5, 0.0)
		_exit_ledge_swing(launch)


func _exit_ledge_swing(launch_vel: Vector3) -> void:
	state = FighterState.IDLE
	_swing_release_cooldown = 0.35
	for b in _body_list:
		b.linear_velocity = Vector3(launch_vel.x, launch_vel.y, 0.0)
	sfx_event.emit("whoosh", _torso.global_position)


# --- 12-Body Active-Ragdoll Rig Builder & Procedural Pose Motor ---

# Fallen toys still tumble on the stage. They no longer obstruct active
# players or wedge a dropped weapon between two bodies until respawn.
func _set_body_contacts(body: RigidBody3D, active: bool) -> void:
	body.collision_layer = LAYER_FIGHTER_BODY if active else 0
	body.collision_mask = LAYER_WORLD | (LAYER_ONEWAY if _on_platform else 0)
	if active:
		body.collision_mask |= LAYER_WEAPON_PROP | LAYER_PROJECTILE
		# Only the cores push one another. All limbs remain physical against
		# the stage, weapons and projectiles, and queryable for melee hits.
		if body.name in [&"pelvis", &"torso", &"head"] and _untangle_time <= 0.0:
			body.collision_layer |= LAYER_FIGHTER_HITBOX
			body.collision_mask |= LAYER_FIGHTER_HITBOX


# In the locked plane a staff or a rival's head can thread between two
# joints. Briefly let the trapped pair slide past, retaining world contact,
# hurt boxes and all the spring/momentum of the original impact.
func _untangle(pivot: Vector3) -> void:
	_untangle_time = 0.25
	var probe := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.32
	probe.shape = sphere
	probe.transform.origin = pivot
	probe.collision_mask = LAYER_WEAPON_PROP | LAYER_PICKUP
	for hit in get_world_3d().direct_space_state.intersect_shape(probe):
		if hit.collider is RigidBody3D and hit.collider not in _pinned_props:
			_pinned_props.append(hit.collider)
	for body in _body_list:
		_set_body_contacts(body, true)
		for prop in _pinned_props:
			body.add_collision_exception_with(prop)


func _finish_untangle() -> void:
	_untangle_time = 0.0
	_strain_ticks = 0
	for body in _body_list:
		_set_body_contacts(body, is_alive)
		for prop in _pinned_props:
			if is_instance_valid(prop):
				body.remove_collision_exception_with(prop)
	_pinned_props.clear()


func _build_ragdoll_rig() -> void:
	_rig_built = true
	_bodies.clear()
	_body_list.clear()
	_rest_offsets.clear()
	_joints.clear()
	_joint_specs.clear()
	_visual_nodes.clear()
	_facing_nodes.clear()

	# Data-driven 12-body puppet table (exact contract dimensions in ARCHITECTURE_CONTRACTS.md §2.1)
	var body_defs: Array[Dictionary] = [
		{"name": "pelvis",      "pos": Vector3(0.0, 0.00, 0.0),   "mass": 3.0, "shape": "capsule", "r": 0.14,  "h": 0.28, "vis_z": 0.0,    "glb": "pelvis.glb",    "face_flip": true},
		{"name": "torso",       "pos": Vector3(0.0, 0.30, 0.0),   "mass": 4.5, "shape": "capsule", "r": 0.17,  "h": 0.38, "vis_z": 0.0,    "glb": "torso.glb",     "face_flip": true},
		{"name": "head",        "pos": Vector3(0.0, 0.69, 0.0),   "mass": 1.5, "shape": "sphere",  "r": 0.20,  "h": 0.40, "vis_z": 0.0,    "glb": "head.glb",      "face_flip": true},
		{"name": "upper_arm_l", "pos": Vector3(0.0, 0.28, 0.0),   "mass": 0.8, "shape": "capsule", "r": 0.065, "h": 0.28, "vis_z": -0.085, "glb": "upper_arm.glb", "face_flip": false},
		{"name": "lower_arm_l", "pos": Vector3(0.0, -0.01, 0.0),  "mass": 0.7, "shape": "capsule", "r": 0.090, "h": 0.30, "vis_z": -0.085, "glb": "lower_arm.glb", "face_flip": false},
		{"name": "upper_arm_r", "pos": Vector3(0.0, 0.28, 0.0),   "mass": 0.8, "shape": "capsule", "r": 0.065, "h": 0.28, "vis_z": 0.085,  "glb": "upper_arm.glb", "face_flip": false},
		{"name": "lower_arm_r", "pos": Vector3(0.0, -0.01, 0.0),  "mass": 0.7, "shape": "capsule", "r": 0.090, "h": 0.30, "vis_z": 0.085,  "glb": "lower_arm.glb", "face_flip": false},
		{"name": "upper_leg_l", "pos": Vector3(0.0, -0.29, 0.0),  "mass": 1.2, "shape": "capsule", "r": 0.085, "h": 0.36, "vis_z": -0.075, "glb": "upper_leg.glb", "face_flip": false},
		{"name": "lower_leg_l", "pos": Vector3(0.0, -0.66, 0.0),  "mass": 1.0, "shape": "capsule", "r": 0.092, "h": 0.38, "vis_z": -0.075, "glb": "lower_leg.glb", "face_flip": true},
		{"name": "upper_leg_r", "pos": Vector3(0.0, -0.29, 0.0),  "mass": 1.2, "shape": "capsule", "r": 0.085, "h": 0.36, "vis_z": 0.075,  "glb": "upper_leg.glb", "face_flip": false},
		{"name": "lower_leg_r", "pos": Vector3(0.0, -0.66, 0.0),  "mass": 1.0, "shape": "capsule", "r": 0.092, "h": 0.38, "vis_z": 0.075,  "glb": "lower_leg.glb", "face_flip": true},
		{"name": "belt_sash",   "pos": Vector3(-0.12, -0.06, 0.0),"mass": 0.35,"shape": "capsule", "r": 0.042, "h": 0.20, "vis_z": 0.0,    "glb": "",              "face_flip": false},
	]

	_total_mass = 0.0
	for bd in body_defs:
		var rb := RigidBody3D.new()
		var b_name: String = bd["name"] as String
		rb.name = b_name
		rb.mass = bd["mass"] as float
		_total_mass += rb.mass
		rb.linear_damp = 0.35
		rb.angular_damp = RagdollTuning.angular_damping(b_name)
		rb.can_sleep = false
		rb.continuous_cd = (b_name.begins_with("lower_") or b_name == "torso")
		# Strict 2.5D plane lock on EVERY dynamic body
		rb.axis_lock_linear_z = true
		rb.axis_lock_angular_x = true
		rb.axis_lock_angular_y = true
		_set_body_contacts(rb, true)
		rb.set_meta("fighter", self)
		rb.set_meta("part_name", b_name)

		var col := CollisionShape3D.new()
		if (bd["shape"] as String) == "sphere":
			var sp := SphereShape3D.new()
			sp.radius = bd["r"] as float
			col.shape = sp
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = bd["r"] as float
			cap.height = bd["h"] as float
			col.shape = cap
		rb.add_child(col)

		var rest_pos: Vector3 = bd["pos"] as Vector3
		rb.position = rest_pos
		add_child(rb)

		_bodies[b_name] = rb
		_body_list.append(rb)
		_rest_offsets[b_name] = rest_pos

		# Attach visual container with Z offset only on visuals (never physics!)
		var vis_holder := Node3D.new()
		vis_holder.name = "VisualHolder"
		vis_holder.position = Vector3(0.0, 0.0, bd["vis_z"] as float)
		rb.add_child(vis_holder)
		_visual_nodes[b_name] = vis_holder
		if bd["face_flip"] as bool:
			_facing_nodes.append(vis_holder)

	_pelvis = _bodies["pelvis"] as RigidBody3D
	_torso = _bodies["torso"] as RigidBody3D
	_head = _bodies["head"] as RigidBody3D
	_upper_arm_l = _bodies["upper_arm_l"] as RigidBody3D
	_lower_arm_l = _bodies["lower_arm_l"] as RigidBody3D
	_upper_arm_r = _bodies["upper_arm_r"] as RigidBody3D
	_lower_arm_r = _bodies["lower_arm_r"] as RigidBody3D
	_upper_leg_l = _bodies["upper_leg_l"] as RigidBody3D
	_lower_leg_l = _bodies["lower_leg_l"] as RigidBody3D
	_upper_leg_r = _bodies["upper_leg_r"] as RigidBody3D
	_lower_leg_r = _bodies["lower_leg_r"] as RigidBody3D
	_belt_sash = _bodies["belt_sash"] as RigidBody3D

	# Disable self-collision between all 12 bodies of the same puppet
	for i in range(_body_list.size()):
		for j in range(i + 1, _body_list.size()):
			_body_list[i].add_collision_exception_with(_body_list[j])

	# Build 11 Generic6DOFJoint3D connections strictly at Z = 0.0
	_joint_specs = [
		{"name": "waist",      "a": "pelvis",      "b": "torso",       "anchor": Vector3(0.0, 0.11, 0.0),   "limit": RagdollTuning.WAIST_LIMIT, "k": 55.0, "d": 7.0, "tau": 60.0},
		{"name": "neck",       "a": "torso",       "b": "head",        "anchor": Vector3(0.0, 0.49, 0.0),   "limit": RagdollTuning.NECK_LIMIT, "k": 28.0, "d": 4.2, "tau": 26.0},
		{"name": "shoulder_l", "a": "torso",       "b": "upper_arm_l", "anchor": Vector3(0.0, 0.42, 0.0),   "limit": RagdollTuning.SHOULDER_LIMIT, "k": 26.0, "d": 3.2, "tau": 28.0},
		{"name": "elbow_l",    "a": "upper_arm_l", "b": "lower_arm_l", "anchor": Vector3(0.0, 0.14, 0.0),   "limit": RagdollTuning.ELBOW_LIMIT, "k": 20.0, "d": 2.6, "tau": 22.0},
		{"name": "shoulder_r", "a": "torso",       "b": "upper_arm_r", "anchor": Vector3(0.0, 0.42, 0.0),   "limit": RagdollTuning.SHOULDER_LIMIT, "k": 26.0, "d": 3.2, "tau": 28.0},
		{"name": "elbow_r",    "a": "upper_arm_r", "b": "lower_arm_r", "anchor": Vector3(0.0, 0.14, 0.0),   "limit": RagdollTuning.ELBOW_LIMIT, "k": 20.0, "d": 2.6, "tau": 22.0},
		{"name": "hip_l",      "a": "pelvis",      "b": "upper_leg_l", "anchor": Vector3(0.0, -0.11, 0.0),  "limit": RagdollTuning.HIP_LIMIT, "k": 38.0, "d": 5.0, "tau": 40.0},
		{"name": "knee_l",     "a": "upper_leg_l", "b": "lower_leg_l", "anchor": Vector3(0.0, -0.47, 0.0),  "limit": RagdollTuning.KNEE_LIMIT, "k": 28.0, "d": 3.8, "tau": 30.0},
		{"name": "hip_r",      "a": "pelvis",      "b": "upper_leg_r", "anchor": Vector3(0.0, -0.11, 0.0),  "limit": RagdollTuning.HIP_LIMIT, "k": 38.0, "d": 5.0, "tau": 40.0},
		{"name": "knee_r",     "a": "upper_leg_r", "b": "lower_leg_r", "anchor": Vector3(0.0, -0.47, 0.0),  "limit": RagdollTuning.KNEE_LIMIT, "k": 28.0, "d": 3.8, "tau": 30.0},
		{"name": "sash",       "a": "pelvis",      "b": "belt_sash",   "anchor": Vector3(-0.08, -0.02, 0.0),"limit": RagdollTuning.SASH_LIMIT, "k": 5.0,  "d": 1.2, "tau": 6.0},
	]

	for js in _joint_specs:
		var joint := Generic6DOFJoint3D.new()
		var j_name: String = js["name"] as String
		joint.name = "Joint_" + j_name
		joint.position = js["anchor"] as Vector3
		joint.exclude_nodes_from_collision = true
		add_child(joint)

		var body_a: RigidBody3D = _bodies[js["a"] as String] as RigidBody3D
		var body_b: RigidBody3D = _bodies[js["b"] as String] as RigidBody3D
		joint.node_a = joint.get_path_to(body_a)
		joint.node_b = joint.get_path_to(body_b)

		# Z translation is already constrained by the bodies' planar locks.
		joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)

		joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)

		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -float(js.limit))
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, js.limit)

		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, true)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_STIFFNESS, js["k"] as float)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_DAMPING, js["d"] as float)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, js["tau"] as float)
		_joints[j_name] = joint


func _tick_untangle(dt: float) -> void:
	if _untangle_time > 0.0:
		_untangle_time -= dt
		if _untangle_time <= 0.0:
			_finish_untangle()


func _drive_all_joints_to_pose(dt: float, drive_scale: float) -> void:
	_tick_untangle(dt)
	var strained := false
	var targets: Dictionary = _compute_pose_targets()
	for js in _joint_specs:
		var j_name: String = js["name"] as String
		var joint: Generic6DOFJoint3D = _joints[j_name] as Generic6DOFJoint3D
		var body_a: RigidBody3D = _bodies[js["a"] as String] as RigidBody3D
		var body_b: RigidBody3D = _bodies[js["b"] as String] as RigidBody3D
		var target_ang: float = float(targets.get(j_name, 0.0))
		if not strained and is_alive and _untangle_time <= 0.0:
			var a := body_a.to_global(js.anchor - _rest_offsets[js.a])
			var b := body_b.to_global(js.anchor - _rest_offsets[js.b])
			if a.distance_squared_to(b) > 0.08 * 0.08:
				strained = true
				_strain_ticks += 1
				if _strain_ticks >= 4:
					_untangle((a + b) * 0.5)

		var k_val: float = (js["k"] as float) * drive_scale
		var d_val: float = (js["d"] as float) * maxf(drive_scale, 0.15)
		var tau_max: float = (js["tau"] as float) * maxf(drive_scale, 0.08)
		if state == FighterState.ATTACKING and _attack_is_kick and j_name == "hip_r":
			k_val *= 2.0
		if chi_system.is_in_firefly() and j_name in ["shoulder_r", "elbow_r", "hip_l", "knee_l"]:
			k_val *= 3.8

		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_STIFFNESS, k_val)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_DAMPING, d_val)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, tau_max)

		# Jolt's spring equilibrium uses A relative to B. Pose targets and
		# the supplemental torque below use B relative to A.
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, -target_ang)
		var pd_gain: float = 0.45
		var rel_ang: float = wrapf(body_b.rotation.z - body_a.rotation.z, -PI, PI)
		var rel_omega: float = body_b.angular_velocity.z - body_a.angular_velocity.z
		var err: float = wrapf(target_ang - rel_ang, -PI, PI)
		var torque_z: float = clampf(err * k_val * pd_gain - rel_omega * d_val * pd_gain, -tau_max, tau_max)
		body_b.apply_torque(Vector3(0.0, 0.0, torque_z))
		body_a.apply_torque(Vector3(0.0, 0.0, -torque_z * 0.5))
	if not strained:
		_strain_ticks = 0


func _wobble() -> float:
	var recovery := _recovery_left / RagdollTuning.RECOVERY_TIME
	var elapsed := RagdollTuning.RECOVERY_TIME - _recovery_left
	var sway := recovery * sin(elapsed * RagdollTuning.RECOVERY_FREQUENCY)
	if _grounded and state == FighterState.IDLE and absf(_last_intent.move.x) > 0.15:
		sway += RagdollTuning.GAIT_SWAY * sin(_walk_phase) * absf(_last_intent.move.x)
	return facing * sway


func _compute_pose_targets() -> Dictionary:
	var f: float = facing
	var t: Dictionary = {
		"waist": 0.0,
		"neck": 0.0,
		"shoulder_l": f * 1.18,
		"elbow_l": f * 1.27,
		"shoulder_r": f * 0.47,
		"elbow_r": f * 1.88,
		"hip_l": f * 0.18,
		"knee_l": -f * 0.22,
		"hip_r": -f * 0.18,
		"knee_r": -f * 0.14,
		"sash": -f * 0.45,
	}

	# Meditation floating lotus pose
	if chi_system != null and chi_system.is_meditating():
		t["shoulder_l"] = -0.35
		t["elbow_l"] = 1.25
		t["shoulder_r"] = 0.35
		t["elbow_r"] = -1.25
		t["hip_l"] = 1.20
		t["knee_l"] = -1.75
		t["hip_r"] = -1.20
		t["knee_r"] = 1.75
		return t

	# Firefly flying superhero streak pose
	if chi_system != null and chi_system.is_in_firefly():
		# Lead with one fist, fold the other elbow and let the bent
		# trailing knee follow the change in direction through the springs.
		t["shoulder_l"] = f * 1.25
		t["elbow_l"] = f * 1.40
		t["shoulder_r"] = f * 2.94
		t["elbow_r"] = f * 0.32
		t["hip_l"] = f * 0.78
		t["knee_l"] = -f * 1.12
		t["hip_r"] = -f * 0.28
		t["knee_r"] = -f * 0.18
		return t

	# Free Pose: arms directly track Left Stick & Right Stick!
	if state == FighterState.FREE_POSE:
		if _last_intent.move.length() > 0.12:
			var l_ang: float = atan2(_last_intent.move.x, -_last_intent.move.y) - _torso.rotation.z
			t["shoulder_l"] = wrapf(l_ang, -PI, PI)
			t["elbow_l"] = 0.18 * f
		if _last_intent.right_stick.length() > 0.12:
			var r_ang: float = atan2(_last_intent.right_stick.x, -_last_intent.right_stick.y) - _torso.rotation.z
			t["shoulder_r"] = wrapf(r_ang, -PI, PI)
			t["elbow_r"] = 0.18 * f
		return t

	# Swinging on overhead beam
	if state == FighterState.SWINGING:
		var grip_side := "l" if _swing_left else "r"
		t["shoulder_" + grip_side] = f * 2.94
		t["elbow_" + grip_side] = f * 0.38
		t["hip_l"] = 0.35 * f
		t["knee_l"] = -0.55 * f
		t["hip_r"] = -0.25 * f
		t["knee_r"] = -0.45 * f
		if _swing_kick_cooldown >= 0.18:
			t["hip_r"] = signf(_swing_ang_vel) * 1.25
			t["knee_r"] = 0.0
		return t

	# Directional Block guard pose
	if state == FighterState.BLOCKING:
		var blk_ang: float = atan2(_block_dir.x, -_block_dir.y) - _torso.rotation.z
		t["shoulder_l"] = wrapf(blk_ang, -PI, PI)
		t["elbow_l"] = f * 0.95
		t["shoulder_r"] = wrapf(blk_ang, -PI, PI)
		t["elbow_r"] = f * 0.75
		t["waist"] = -f * 0.12
		return t

	# Attack strike pose toward 360-degree _attack_aim
	if state == FighterState.ATTACKING:
		var base_angle := _pelvis.rotation.z if _attack_is_kick else _torso.rotation.z
		var aim_ang: float = wrapf(atan2(_attack_aim.x, -_attack_aim.y) - base_angle, -PI, PI)
		if _attack_is_kick:
			t["hip_r"] = clampf(aim_ang, -2.15, 2.15)
			t["knee_r"] = 0.08
			t["shoulder_l"] = -f * 0.65
			t["shoulder_r"] = f * 0.75
		else:
			t["shoulder_r"] = aim_ang
			t["elbow_r"] = 0.05
			t["shoulder_l"] = -f * 0.55
			t["elbow_l"] = f * 1.15
		return t

	if is_holding_fighter():
		var grip := _last_intent.right_stick if _last_intent.right_stick.length() > 0.2 else Vector2(f, 0.18)
		t["shoulder_r"] = wrapf(atan2(grip.x, -grip.y) - _torso.rotation.z, -PI, PI)
		t["elbow_r"] = 0.18 * f

	# Carrying weapon with Right Stick aim
	if _held_weapon != null and _last_intent.right_stick.length() > 0.18:
		var rs_ang: float = wrapf(atan2(_last_intent.right_stick.x, -_last_intent.right_stick.y) - _torso.rotation.z, -PI, PI)
		t["shoulder_r"] = rs_ang
		t["elbow_r"] = 0.15 * f

	# Running stride legs when grounded & moving
	if _grounded and absf(_last_intent.move.x) > 0.15:
		var stride: float = sin(_walk_phase) * 0.72
		t["hip_l"] = stride
		t["knee_l"] = -absf(cos(_walk_phase)) * 0.65 * f
		t["hip_r"] = -stride
		t["knee_r"] = -absf(sin(_walk_phase)) * 0.65 * f
	elif not _grounded:
		# Martial arts tucked air jump pose
		t["hip_l"] = f * 0.65
		t["knee_l"] = -f * 1.05
		t["hip_r"] = -f * 0.25
		t["knee_r"] = -f * 1.55

	if _grounded and state == FighterState.IDLE and not is_holding_fighter() and _held_weapon == null:
		var sway := _wobble()
		t.shoulder_l += sway * 0.56
		t.shoulder_r -= sway * 0.46
		t.neck -= sway * 0.22
		t.knee_r -= sway * 0.18
	return t


func _place_all_bodies_at_rest_pose(origin_pos: Vector3) -> void:
	for b_name in _bodies.keys():
		var rb: RigidBody3D = _bodies[b_name] as RigidBody3D
		var off: Vector3 = _rest_offsets[b_name] as Vector3
		rb.global_position = Vector3(origin_pos.x + off.x, origin_pos.y + off.y, 0.0)
		rb.global_rotation = Vector3.ZERO
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO


func _enforce_planar_z_zero() -> void:
	for rb in _body_list:
		if absf(rb.global_position.z) > 0.002:
			var p: Vector3 = rb.global_position
			p.z = 0.0
			rb.global_position = p


func _get_right_hand_tip() -> Vector3:
	if _lower_arm_r == null:
		return global_position
	var tip: Vector3 = _lower_arm_r.to_global(Vector3(0.0, -0.15, 0.0))
	tip.z = 0.0
	return tip


func _get_left_hand_tip() -> Vector3:
	if _lower_arm_l == null:
		return global_position
	var tip: Vector3 = _lower_arm_l.to_global(Vector3(0.0, -0.15, 0.0))
	tip.z = 0.0
	return tip


func _get_self_rids() -> Array[RID]:
	var rids: Array[RID] = []
	for rb in _body_list:
		rids.append(rb.get_rid())
	return rids


# --- Dynamic .glb Visual Loader & Glossy Plastic Fallbacks ---

func _apply_player_appearance() -> void:
	_plastic_materials.clear()
	const Looks := preload("res://scripts/match/club_profile.gd")
	var custom := club_parts.size() == Looks.PARTS.size()
	var dye := player_color
	if custom and team_id < 0 and club_parts[6] != 0:
		dye = Looks.COLORS[club_parts[6]]
	var gloss: float = Looks.ROUGHNESS[club_parts[8]] if custom else 0.22
	var tunic_mat: Material = _create_plastic_material(dye, gloss)
	var skin_mat: Material = _create_plastic_material(Color(0.95, 0.80, 0.65), 0.24)
	var dark_mat: Material = _create_plastic_material(Color(0.14, 0.14, 0.17), 0.28)
	_plastic_materials.append(tunic_mat)
	_plastic_materials.append(skin_mat)
	_plastic_materials.append(dark_mat)

	var part_specs: Dictionary = {
		"pelvis":      {"glb": "pelvis.glb",    "mat": dark_mat},
		"torso":       {"glb": "torso.glb",     "mat": tunic_mat},
		"head":        {"glb": "head.glb",      "mat": skin_mat},
		"upper_arm_l": {"glb": "upper_arm.glb", "mat": tunic_mat},
		"lower_arm_l": {"glb": "lower_arm.glb", "mat": skin_mat},
		"upper_arm_r": {"glb": "upper_arm.glb", "mat": tunic_mat},
		"lower_arm_r": {"glb": "lower_arm.glb", "mat": skin_mat},
		"upper_leg_l": {"glb": "upper_leg.glb", "mat": tunic_mat},
		"lower_leg_l": {"glb": "lower_leg.glb", "mat": dark_mat},
		"upper_leg_r": {"glb": "upper_leg.glb", "mat": tunic_mat},
		"lower_leg_r": {"glb": "lower_leg.glb", "mat": dark_mat},
		"belt_sash":   {"glb": "",              "mat": dark_mat},
	}

	for part_name in part_specs.keys():
		var holder: Node3D = _visual_nodes.get(part_name, null) as Node3D
		if holder == null:
			continue
		for ch in holder.get_children():
			ch.queue_free()

		var spec: Dictionary = part_specs[part_name] as Dictionary
		var glb_file: String = spec["glb"] as String
		var mat: Material = spec["mat"] as Material
		var loaded_glb: bool = false

		if not glb_file.is_empty():
			var full_path: String = PARTS_DIR + glb_file
			if ResourceLoader.exists(full_path):
				var res: Resource = load(full_path)
				if res is PackedScene:
					var inst: Node = (res as PackedScene).instantiate()
					if inst is Node3D:
						holder.add_child(inst)
						var force_tint: bool = part_name in ["torso", "upper_arm_l", "upper_arm_r", "upper_leg_l", "upper_leg_r"]
						_tint_glb_meshes(inst, mat, force_tint)
						loaded_glb = true

		if not loaded_glb:
			_build_fallback_part_mesh(part_name, holder, mat, dark_mat, skin_mat, tunic_mat)

	# Attach player-specific hat on head
	var head_holder: Node3D = _visual_nodes.get("head", null) as Node3D
	if head_holder != null and team_id >= 0:
		var band := MeshInstance3D.new()
		band.name = "TeamBand"
		var wrap := CylinderMesh.new()
		wrap.top_radius = 0.248
		wrap.bottom_radius = 0.257
		wrap.height = 0.11
		band.mesh = wrap
		# Keep the team stripe saturated even when the tunic flashes on impact.
		var stripe := StandardMaterial3D.new()
		stripe.albedo_color = player_color.darkened(0.28)
		stripe.roughness = 0.42
		stripe.metallic_specular = 0.18
		band.material_override = stripe
		band.position.y = 0.105
		head_holder.add_child(band)
		# Keep the authored enamel out of the hit-flash materials. The band
		# remains the team marker if the hat isn't available.
		var team_path := "res://assets/models/props/team_hat_%s.glb" % ("red" if team_id == 0 else "blue")
		var team_scene := load(team_path) as PackedScene if ResourceLoader.exists(team_path) else null
		if team_scene:
			var hat := team_scene.instantiate()
			hat.name = "TeamHat"
			head_holder.add_child(hat)
	elif head_holder != null and (club_parts.is_empty() or club_parts[0] < HAT_PATHS.size()):
		var hat_path: String = HAT_PATHS[player_id if club_parts.is_empty() else club_parts[0]]
		var hat_loaded: bool = false
		if ResourceLoader.exists(hat_path):
			var h_res: Resource = load(hat_path)
			if h_res is PackedScene:
				var h_inst: Node = (h_res as PackedScene).instantiate()
				if h_inst is Node3D:
					head_holder.add_child(h_inst)
					hat_loaded = true
		if not hat_loaded:
			_build_fallback_hat(player_id, head_holder, tunic_mat, dark_mat)
	if not club_parts.is_empty():
		Looks.decorate(self, club_parts)
	_orient_visuals()


func _create_plastic_material(color: Color, roughness_val: float) -> Material:
	if ResourceLoader.exists(PLASTIC_SHADER_PATH):
		var sh: Resource = load(PLASTIC_SHADER_PATH)
		if sh is Shader:
			var sm := ShaderMaterial.new()
			sm.shader = sh as Shader
			sm.set_shader_parameter("albedo_color", color)
			sm.set_shader_parameter("roughness", roughness_val)
			sm.set_shader_parameter("clearcoat", 0.88)
			sm.set_shader_parameter("rim_strength", 0.18)
			sm.set_shader_parameter("chi_glow", 0.0)
			sm.set_shader_parameter("chi_color", Color(0.35, 0.84, 1.0))
			sm.set_shader_parameter("hit_flash", 0.0)
			return sm

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness_val
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.88
	mat.clearcoat_roughness = 0.12
	return mat


func _tint_glb_meshes(node: Node, mat: Material, force_if_unnamed: bool = false) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.set_layer_mask_value(2, true) # Soft frontal fill on the figures.
		var mesh_res: Mesh = mi.mesh
		if mesh_res != null:
			var matched_player_surface: bool = false
			var surf_count: int = mesh_res.get_surface_count()
			for s in range(surf_count):
				var smat: Material = mesh_res.surface_get_material(s)
				var sname: String = smat.resource_name.to_lower() if smat != null else ""
				if sname.contains("playercolor") or sname.contains("player_color") or sname.contains("team"):
					mi.set_surface_override_material(s, mat)
					matched_player_surface = true
			if not matched_player_surface and force_if_unnamed and mi.material_override == null:
				mi.material_override = mat
	for child in node.get_children():
		_tint_glb_meshes(child, mat, force_if_unnamed)


func _build_fallback_part_mesh(part_name: String, holder: Node3D, mat: Material, dark_mat: Material, skin_mat: Material, tunic_mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.material_override = mat

	match part_name:
		"head":
			var sp := SphereMesh.new()
			sp.radius = 0.20
			sp.height = 0.40
			mi.mesh = sp
			holder.add_child(mi)
			# Crisp action-figure eyes facing +X
			for z_eye in [-0.065, 0.065]:
				var eye := MeshInstance3D.new()
				var em := SphereMesh.new()
				em.radius = 0.028
				em.height = 0.056
				eye.mesh = em
				eye.position = Vector3(0.175, 0.03, z_eye)
				eye.material_override = dark_mat
				holder.add_child(eye)
		"torso":
			var cap := CapsuleMesh.new()
			cap.radius = 0.17
			cap.height = 0.38
			mi.mesh = cap
			holder.add_child(mi)
			# Molded collar trim
			var collar := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.13
			cm.bottom_radius = 0.16
			cm.height = 0.06
			collar.mesh = cm
			collar.position = Vector3(0.0, 0.16, 0.0)
			collar.material_override = dark_mat
			holder.add_child(collar)
		"pelvis":
			var box := BoxMesh.new()
			box.size = Vector3(0.28, 0.22, 0.26)
			mi.mesh = box
			holder.add_child(mi)
		"upper_arm_l", "upper_arm_r":
			var cap := CapsuleMesh.new()
			cap.radius = 0.065
			cap.height = 0.28
			mi.mesh = cap
			holder.add_child(mi)
		"lower_arm_l", "lower_arm_r":
			var cap := CapsuleMesh.new()
			cap.radius = 0.062
			cap.height = 0.24
			mi.mesh = cap
			mi.position = Vector3(0.0, 0.02, 0.0)
			holder.add_child(mi)
			# Oversized clenched plastic fist at distal -Y end
			var fist := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.095
			fm.height = 0.19
			fist.mesh = fm
			fist.position = Vector3(0.0, -0.11, 0.0)
			fist.material_override = skin_mat
			holder.add_child(fist)
		"upper_leg_l", "upper_leg_r":
			var cap := CapsuleMesh.new()
			cap.radius = 0.085
			cap.height = 0.36
			mi.mesh = cap
			holder.add_child(mi)
		"lower_leg_l", "lower_leg_r":
			var cap := CapsuleMesh.new()
			cap.radius = 0.072
			cap.height = 0.32
			mi.mesh = cap
			mi.position = Vector3(0.0, 0.03, 0.0)
			holder.add_child(mi)
			# Oversized molded plastic foot pointing +X
			var foot := MeshInstance3D.new()
			var ft := BoxMesh.new()
			ft.size = Vector3(0.22, 0.11, 0.14)
			foot.mesh = ft
			foot.position = Vector3(0.06, -0.14, 0.0)
			foot.material_override = dark_mat
			holder.add_child(foot)
		"belt_sash":
			var cap := CapsuleMesh.new()
			cap.radius = 0.042
			cap.height = 0.20
			mi.mesh = cap
			mi.material_override = tunic_mat
			holder.add_child(mi)


func _build_fallback_hat(id: int, head_holder: Node3D, tunic_mat: Material, dark_mat: Material) -> void:
	match id:
		0: # P1: Spiky dark martial-arts hair cap
			var hair := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.21
			sp.height = 0.24
			hair.mesh = sp
			hair.position = Vector3(-0.02, 0.11, 0.0)
			hair.material_override = dark_mat
			head_holder.add_child(hair)
			for i in range(3):
				var spike := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.005
				cm.bottom_radius = 0.055
				cm.height = 0.16
				spike.mesh = cm
				spike.position = Vector3(-0.04 + float(i) * 0.06, 0.22, 0.0)
				spike.rotation = Vector3(0.0, 0.0, -0.25 + float(i) * 0.25)
				spike.material_override = dark_mat
				head_holder.add_child(spike)
		1: # P2: Woven bamboo conical hat
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02
			cm.bottom_radius = 0.36
			cm.height = 0.18
			cone.mesh = cm
			cone.position = Vector3(0.0, 0.20, 0.0)
			cone.material_override = _create_plastic_material(Color(0.84, 0.72, 0.42), 0.35)
			head_holder.add_child(cone)
		2: # P3: Top-knot bun hairpiece
			var bun := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.085
			bm.height = 0.17
			bun.mesh = bm
			bun.position = Vector3(-0.02, 0.24, 0.0)
			bun.material_override = dark_mat
			head_holder.add_child(bun)
		_: # P4: Martial-arts headband with trailing tail
			var band := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.208
			bm.bottom_radius = 0.208
			bm.height = 0.065
			band.mesh = bm
			band.position = Vector3(0.0, 0.09, 0.0)
			band.material_override = tunic_mat
			head_holder.add_child(band)
			var tail := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(0.22, 0.05, 0.025)
			tail.mesh = tm
			tail.position = Vector3(-0.26, 0.07, 0.0)
			tail.rotation = Vector3(0.0, 0.0, 0.22)
			tail.material_override = tunic_mat
			head_holder.add_child(tail)


func _build_auxiliary_vfx() -> void:
	_contact_cue = MeshInstance3D.new()
	_contact_cue.name = "MeleeContact"
	_contact_cue.mesh = TorusMesh.new()
	_contact_cue.rotation.x = PI * 0.5
	_contact_cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cue_material := StandardMaterial3D.new()
	cue_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_cue.material_override = cue_material
	_contact_cue.hide()
	add_child(_contact_cue)

	# 1. Blue crescent directional Block shield
	_block_shield = MeshInstance3D.new()
	_block_shield.name = "BlockShieldVFX"
	_block_shield.top_level = true
	# A tapered rim in the play plane reads edge-on, including before contact.
	var shield_mesh := ImmediateMesh.new()
	var shield_mat := StandardMaterial3D.new()
	shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shield_mat.vertex_color_use_as_albedo = true
	shield_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, shield_mat)
	for i in 19:
		var t := i / 18.0
		var angle := lerpf(-1.02, 1.02, t)
		var normal := Vector3(cos(angle), sin(angle), 0)
		var offset := Vector3(-0.48, 0, 0)
		shield_mesh.surface_set_color(Color("d9ffff"))
		shield_mesh.surface_add_vertex(offset + normal * 0.55)
		shield_mesh.surface_set_color(Color("1883ff"))
		shield_mesh.surface_add_vertex(offset + normal * (0.54 - 0.085 * sin(PI * t)))
	shield_mesh.surface_end()
	_block_shield.mesh = shield_mesh
	_block_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_block_shield.visible = false
	add_child(_block_shield)

	# 2. Green translucent knockdown / floor-recovery sphere
	_knockdown_sphere = MeshInstance3D.new()
	_knockdown_sphere.name = "KnockdownSphereVFX"
	_knockdown_sphere.top_level = true
	var kd_mesh := SphereMesh.new()
	kd_mesh.radius = 0.68
	kd_mesh.height = 1.36
	_knockdown_sphere.mesh = kd_mesh
	var kd_mat := StandardMaterial3D.new()
	kd_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	kd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	kd_mat.albedo_color = Color(0.32, 1.0, 0.58, 0.11)
	_knockdown_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_knockdown_sphere.material_override = kd_mat
	_knockdown_sphere.visible = false
	add_child(_knockdown_sphere)


# Turn the painted faces toward the lens while keeping the attack direction clear.
# Only move mesh holders. Physical pivots and hand tips stay on the fighting plane.
func _orient_visuals() -> void:
	_visual_facing = facing
	var yaw := 0.0 if facing > 0.0 else -PI
	for node in _facing_nodes:
		var turn := 18.0 # Point the boots toward the opponent.
		if node == _visual_nodes["head"]:
			turn = 40.0
		elif node == _visual_nodes["torso"] or node == _visual_nodes["pelvis"]:
			turn = 47.0
		node.rotation.y = yaw - facing * deg_to_rad(turn)

	for part in ["upper_arm_l", "lower_arm_l", "upper_arm_r", "lower_arm_r"]:
		var holder := _visual_nodes[part] as Node3D
		holder.rotation.y = yaw - facing * deg_to_rad(25.0)
		holder.scale = Vector3(1.12, 1.0, 1.12)
	_visual_nodes["torso"].scale.y = 1.045


# Both halves of a bent limb must share the same world-space displacement.
# A local X offset would open a gap at the elbow as the forearm turns.
func _offset_segment(part: StringName, offset: Vector3) -> void:
	var body := _bodies[part] as RigidBody3D
	var holder := _visual_nodes[part] as Node3D
	holder.position = body.global_basis.transposed() * offset


func _align_limbs() -> void:
	# Bring the arms together when they reach forward during a dash.
	var reach := 0.065 if chi_system.is_in_firefly() else 0.125
	if state in [FighterState.ATTACKING, FighterState.SWINGING] or _grabbed_fighter != null:
		reach = 0.0
	var shoulder := _torso.global_basis * Vector3(-facing * reach, 0, 0.15)
	_offset_segment(&"upper_arm_r", shoulder)
	_offset_segment(&"lower_arm_r", shoulder)
	_offset_segment(&"upper_arm_l", -shoulder)
	_offset_segment(&"lower_arm_l", -shoulder)
	var hip := _pelvis.global_basis * Vector3(-facing * 0.056, 0, 0.069)
	_offset_segment(&"upper_leg_r", hip)
	_offset_segment(&"lower_leg_r", hip)
	_offset_segment(&"upper_leg_l", -hip)
	_offset_segment(&"lower_leg_l", -hip)


# A cool ring for a guard and a warm diamond for damage. Leave the cue
# at the point of contact as the two fighters recoil.
func _show_contact(point: Vector3, guarded: bool) -> void:
	var ring := _contact_cue.mesh as TorusMesh
	ring.rings = 24 if guarded else 4
	var material := _contact_cue.material_override as StandardMaterial3D
	material.albedo_color = Color(0.35, 0.95, 1.0) if guarded else Color(1.0, 0.73, 0.20)
	_contact_cue.global_position = point + Vector3(0, 0, 0.42)
	# Seed both interpolation endpoints before revealing a new impact.
	_contact_cue.scale = Vector3.ONE * 0.14
	_contact_cue.reset_physics_interpolation()
	_contact_time = 0.12
	_contact_cue.show()


func _update_visual_feedback(dt: float) -> void:
	if _contact_time > 0.0:
		_contact_time = maxf(0.0, _contact_time - dt)
		_contact_cue.scale = Vector3.ONE * (0.26 - _contact_time)
		_contact_cue.visible = _contact_time > 0.0
	if _visual_facing != facing:
		_orient_visuals()
	_align_limbs()

	var torso_pos: Vector3 = _torso.global_position
	if _block_shield != null and is_instance_valid(_block_shield):
		var appeared := not _block_shield.visible
		_block_shield.visible = (is_alive and state == FighterState.BLOCKING)
		if _block_shield.visible:
			var b_dir: Vector2 = _block_dir.normalized() if _block_dir.length_squared() > 0.01 else Vector2(facing, 0.0)
			_block_shield.global_position = Vector3(torso_pos.x + b_dir.x * 0.54, torso_pos.y + b_dir.y * 0.54, 0.31)
			_block_shield.rotation = Vector3(0.0, 0.0, atan2(b_dir.y, b_dir.x))
			if appeared:
				_block_shield.reset_physics_interpolation()

	if _knockdown_sphere != null and is_instance_valid(_knockdown_sphere):
		_knockdown_sphere.visible = (is_alive and state == FighterState.STUNNED)
		if _knockdown_sphere.visible:
			_knockdown_sphere.global_position = torso_pos

	# Pulse the existing lacquer edge during protection, leaving the face unobscured.
	var rim := 0.18
	if is_alive and _invuln_timer > 0.0:
		rim += 0.32 * pow(sin(_invuln_timer * TAU * 2.0), 2.0)
	var flash_val: float = clampf(_hit_flash_timer / 0.14, 0.0, 1.0)
	var chi_glow_val: float = chi_system.get_chi_glow_strength() if chi_system != null else 0.0
	for m in _plastic_materials:
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			sm.set_shader_parameter("rim_strength", rim)
			sm.set_shader_parameter("hit_flash", flash_val)
			sm.set_shader_parameter("chi_glow", chi_glow_val)
		elif m is StandardMaterial3D:
			var std := m as StandardMaterial3D
			if flash_val > 0.05:
				std.emission_enabled = true
				std.emission = Color.WHITE
				std.emission_energy_multiplier = flash_val * 2.5
			elif chi_glow_val > 0.05:
				std.emission_enabled = true
				std.emission = Color(0.35, 0.84, 1.0)
				std.emission_energy_multiplier = chi_glow_val * 1.4
			else:
				std.emission_enabled = false


func _spawn_ko_streamer_vfx(pos: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var fx := Node3D.new()
	fx.name = "KOStreamerVFX"
	parent_node.add_child(fx)
	fx.global_position = Vector3(pos.x, pos.y, 0.0)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.62, 0.36, 1.0, 0.90)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.30, 1.0)
	mat.emission_energy_multiplier = 3.8

	var ribbons: Array[MeshInstance3D] = []
	for i in range(8):
		var rib := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.07, 0.05)
		rib.mesh = bm
		rib.material_override = mat
		var ang: float = float(i) * (TAU / 8.0)
		rib.rotation = Vector3(0.0, 0.0, ang)
		fx.add_child(rib)
		ribbons.append(rib)

	var tween: Tween = fx.create_tween()
	tween.set_parallel(true)
	for i in range(ribbons.size()):
		var ang: float = float(i) * (TAU / 8.0)
		var end_pos := Vector3(cos(ang) * 2.4, sin(ang) * 2.4, 0.0)
		tween.tween_property(ribbons[i], "position", end_pos, 0.55).set_ease(Tween.EASE_OUT)
		tween.tween_property(ribbons[i], "scale", Vector3(1.8, 0.1, 0.1), 0.55)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tween.chain().tween_callback(fx.queue_free)
