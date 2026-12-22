class_name ChiSystem
extends Node
## Manages the 5-orb Chi meter and all 4 signature Chi moves for a RagdollFighter:
## 1. Energy/Lightning Ball (Lv.1-5, fixed 300 ms/orb charge clock, carryable, throwable, stealable)
## 2. Firefly (hold attack + tap Chi/jolt, 1 orb, steered glowing dash, cliff rescue)
## 3. Chi Slam (hold block + hold Chi/jolt up, release for expanding radial shockwave 18..35 dmg)
## 4. Meditation (hold O/R3 or invert DualSense, 0.5 s startup, floating lotus + blue halo, 18% HP/orb)

const MAX_CHI: float = 5.0
const START_CHI: float = 1.0

# Same-room fairness clocks (identical across Keyboard, DualSense motion, and Xbox buttons)
const BALL_CHARGE_STEP_TIME: float = 0.30
const FIREFLY_COST: float = 1.0
const FIREFLY_SPEED: float = 16.0
const FIREFLY_DURATION: float = 0.65
const FIREFLY_DAMAGE: float = 17.0
const FIREFLY_KNOCKBACK: float = 15.5

const SLAM_COST: float = 1.0
const SLAM_MIN_CHARGE: float = 0.15
const SLAM_MAX_CHARGE: float = 1.40
const SLAM_MIN_DAMAGE: float = 18.0
const SLAM_MAX_DAMAGE: float = 35.0
const SLAM_MIN_RADIUS: float = 2.6
const SLAM_MAX_RADIUS: float = 4.6

const MEDITATE_STARTUP_DELAY: float = 0.50
const MEDITATE_HEAL_PER_ORB: float = 18.0
const MEDITATE_ORB_RATE: float = 0.65 # orbs consumed per second while actively healing

const CHI_BALL_SCENE_PATH: String = "res://scenes/weapons/chi_ball.tscn"

enum ChiState {
	IDLE,
	CHARGING_BALL,
	HOLDING_BALL,
	FIREFLY,
	CHARGING_SLAM,
	MEDITATING,
}

var chi_orbs: float = START_CHI
var state: ChiState = ChiState.IDLE

var active_ball: ChiBall = null
var ball_level: int = 0
var _ball_charge_timer: float = 0.0

var firefly_dir: Vector2 = Vector2.RIGHT
var firefly_timer: float = 0.0
var _firefly_prop_ids: Dictionary = {}

var slam_charge_time: float = 0.0
var _slam_from_motion: bool = false

var meditate_timer: float = 0.0
var meditate_healing_active: bool = false

var _fighter: Node = null
var _meditate_halo: MeshInstance3D = null
var _firefly_light: OmniLight3D = null
var _firefly_trail: MeshInstance3D
var _trail_path: Array[Vector3] = []
const TRAIL_SAMPLES := 24  # Last 0.2 seconds at 120 Hz.
var _slam_glow: MeshInstance3D = null


func bind_fighter(fighter: Node) -> void:
	_fighter = fighter
	chi_orbs = START_CHI
	state = ChiState.IDLE
	_ensure_vfx_nodes()


func reset(start_orbs: float = START_CHI) -> void:
	cancel_all(true)
	set_chi(start_orbs)


func get_chi() -> float:
	return chi_orbs


func set_chi(value: float) -> void:
	var clamped: float = clampf(value, 0.0, MAX_CHI)
	if not is_equal_approx(clamped, chi_orbs):
		chi_orbs = clamped
		if _fighter != null and is_instance_valid(_fighter):
			_fighter.set("chi", chi_orbs)
			if _fighter.has_signal("chi_changed"):
				_fighter.emit_signal("chi_changed", _fighter, chi_orbs)
	elif _fighter != null and is_instance_valid(_fighter):
		_fighter.set("chi", chi_orbs)


func add_chi(delta_orbs: float) -> void:
	set_chi(chi_orbs + delta_orbs)


func spend_chi(cost: float) -> bool:
	if chi_orbs + 0.001 < cost:
		return false
	set_chi(chi_orbs - cost)
	return true


func is_busy() -> bool:
	return state == ChiState.FIREFLY or state == ChiState.CHARGING_SLAM or state == ChiState.MEDITATING


func is_meditating() -> bool:
	return state == ChiState.MEDITATING


func is_in_firefly() -> bool:
	return state == ChiState.FIREFLY


func is_charging_slam() -> bool:
	return state == ChiState.CHARGING_SLAM


func is_holding_ball() -> bool:
	return (state == ChiState.HOLDING_BALL or state == ChiState.CHARGING_BALL) and active_ball != null and is_instance_valid(active_ball)


func get_chi_glow_strength() -> float:
	match state:
		ChiState.FIREFLY:
			return 1.0
		ChiState.CHARGING_SLAM:
			return clampf(0.45 + slam_charge_time * 0.5, 0.45, 1.0)
		ChiState.CHARGING_BALL:
			return clampf(0.35 + float(ball_level) * 0.14, 0.35, 1.0)
		ChiState.MEDITATING:
			return 0.85 if meditate_healing_active else 0.45
		ChiState.HOLDING_BALL:
			return 0.30
		_:
			return 0.0


func accept_caught_ball(ball: ChiBall) -> void:
	if not is_instance_valid(ball) or not ball.can_be_caught_by(_fighter):
		return
	if active_ball != null and is_instance_valid(active_ball) and active_ball != ball:
		active_ball.queue_free()
	active_ball = ball
	ball_level = ball.level
	state = ChiState.HOLDING_BALL
	ball.catch_by(_fighter)
	_emit_sfx("grab", ball.global_position)


func throw_held_ball(aim_dir: Vector2, hand_pos: Vector3) -> bool:
	if not is_holding_ball():
		return false
	var dir: Vector2 = aim_dir
	if dir.length_squared() < 0.04:
		var facing_val: float = float(_fighter.get("facing")) if (_fighter != null and "facing" in _fighter) else 1.0
		dir = Vector2(facing_val, 0.12).normalized()
	else:
		dir = dir.normalized()
	var ball: ChiBall = active_ball
	active_ball = null
	ball_level = 0
	state = ChiState.IDLE
	ball.launch(_fighter, dir, hand_pos + Vector3(dir.x * 0.42, dir.y * 0.42, 0.0))
	_emit_sfx("lightning_throw", hand_pos)
	return true


func on_fighter_damaged() -> void:
	# Interrupt Meditation and Slam charge cleanly when struck.
	if state == ChiState.MEDITATING:
		_stop_meditation()
	elif state == ChiState.CHARGING_SLAM:
		_cancel_slam()
	elif state == ChiState.CHARGING_BALL:
		# Keep already-formed ball in hand or release cleanly if level 0.
		if active_ball != null and is_instance_valid(active_ball):
			state = ChiState.HOLDING_BALL
		else:
			state = ChiState.IDLE


func cancel_all(destroy_ball: bool = false) -> void:
	if destroy_ball and active_ball != null and is_instance_valid(active_ball):
		active_ball.queue_free()
		active_ball = null
		ball_level = 0
	state = ChiState.IDLE
	firefly_timer = 0.0
	slam_charge_time = 0.0
	meditate_timer = 0.0
	meditate_healing_active = false
	_firefly_prop_ids.clear()
	_update_vfx(Vector3.ZERO, 0.0)


func tick(intent: InputIntent, dt: float, torso_pos: Vector3, hand_pos: Vector3, can_act: bool, is_grabbed: bool) -> void:
	if _fighter == null or not is_instance_valid(_fighter):
		return

	# Always keep held/charging Chi Ball synced to the fighter's hand.
	if active_ball != null and is_instance_valid(active_ball):
		if active_ball.ball_state == ChiBall.BallState.CHARGING:
			active_ball.follow_hand(hand_pos)
		else:
			active_ball = null
			if state == ChiState.CHARGING_BALL or state == ChiState.HOLDING_BALL:
				state = ChiState.IDLE
	elif state == ChiState.CHARGING_BALL or state == ChiState.HOLDING_BALL:
		state = ChiState.IDLE

	if not can_act or is_grabbed:
		if state == ChiState.MEDITATING:
			_stop_meditation()
		elif state == ChiState.CHARGING_SLAM:
			_cancel_slam()
		elif state == ChiState.FIREFLY:
			_stop_firefly()
		_update_vfx(torso_pos, dt)
		return

	match state:
		ChiState.FIREFLY:
			_tick_firefly(intent, dt, torso_pos)
		ChiState.CHARGING_SLAM:
			_tick_slam_charge(intent, dt, torso_pos)
		ChiState.MEDITATING:
			_tick_meditation(intent, dt, torso_pos)
		ChiState.CHARGING_BALL:
			_tick_ball_charge(intent, dt, hand_pos)
		ChiState.HOLDING_BALL:
			_tick_holding_ball(intent, dt, hand_pos)
		ChiState.IDLE:
			_check_chi_triggers(intent, torso_pos, hand_pos)

	_update_vfx(torso_pos, dt)


func _check_chi_triggers(intent: InputIntent, torso_pos: Vector3, hand_pos: Vector3) -> void:
	# 1. Meditation (hold O / R3 / DualSense upside-down)
	var hp: float = float(_fighter.get("health")) if "health" in _fighter else 100.0
	if intent.meditate_held and chi_orbs > 0.05 and hp < 99.5:
		_start_meditation(torso_pos)
		return

	# 2. Chi Slam (hold Block + press Chi mod or jolt up)
	if intent.block_held and (intent.chi_mod_pressed or intent.jolt_dir.y > 0.55):
		if spend_chi(SLAM_COST):
			state = ChiState.CHARGING_SLAM
			slam_charge_time = 0.0
			_slam_from_motion = (not intent.chi_mod_held and intent.jolt_dir.y > 0.55)
			_emit_sfx("chi_charge", torso_pos)
			return

	# 3. Firefly (hold Punch or Kick + tap Chi mod or jolt)
	if (intent.punch_held or intent.kick_held) and (intent.chi_mod_pressed or intent.jolt_dir.length() > 0.45):
		if spend_chi(FIREFLY_COST):
			_start_firefly(intent, torso_pos)
			return

	# 4. Energy / Lightning Ball (no face buttons held + hold Chi mod OR shake)
	var no_face_held: bool = not intent.punch_held and not intent.kick_held and not intent.block_held
	var wants_ball: bool = no_face_held and (intent.chi_mod_held or intent.shake_intensity > 0.35)
	if wants_ball and chi_orbs >= 1.0:
		_start_ball_charge(hand_pos)


func _start_ball_charge(hand_pos: Vector3) -> void:
	if not spend_chi(1.0):
		return
	var ball: ChiBall = _instantiate_chi_ball()
	if ball == null:
		return
	ball.set_level(1)
	var world_parent: Node = _fighter.get_parent()
	if world_parent != null:
		world_parent.add_child(ball)
	ball.attach_to_hand(_fighter, hand_pos)
	active_ball = ball
	ball_level = 1
	_ball_charge_timer = 0.0
	state = ChiState.CHARGING_BALL
	_emit_sfx("chi_charge", hand_pos)


func _tick_ball_charge(intent: InputIntent, dt: float, hand_pos: Vector3) -> void:
	if active_ball == null or not is_instance_valid(active_ball):
		state = ChiState.IDLE
		return
	# The fighter consumes punch once in its combat handler, after Chi ticks.
	if intent.punch_pressed:
		return

	var still_charging: bool = (intent.chi_mod_held or intent.shake_intensity > 0.28) \
		and not intent.block_held and not intent.kick_held
	if not still_charging:
		state = ChiState.HOLDING_BALL
		return

	if ball_level < 5 and chi_orbs >= 1.0:
		# Fixed 300 ms/orb charge clock for strict same-room fairness.
		_ball_charge_timer += dt
		if _ball_charge_timer >= BALL_CHARGE_STEP_TIME:
			_ball_charge_timer -= BALL_CHARGE_STEP_TIME
			if spend_chi(1.0):
				ball_level += 1
				active_ball.set_level(ball_level)
				_emit_sfx("chi_charge", hand_pos)


func _tick_holding_ball(intent: InputIntent, _dt: float, hand_pos: Vector3) -> void:
	if active_ball == null or not is_instance_valid(active_ball):
		state = ChiState.IDLE
		return
	# Resume charging a carried ball if player holds Chi / shakes again.
	var no_face_held: bool = not intent.punch_held and not intent.kick_held and not intent.block_held
	if no_face_held and (intent.chi_mod_held or intent.shake_intensity > 0.35) and ball_level < 5 and chi_orbs >= 1.0:
		_ball_charge_timer = 0.0
		state = ChiState.CHARGING_BALL
		return


func _start_firefly(intent: InputIntent, torso_pos: Vector3) -> void:
	state = ChiState.FIREFLY
	firefly_timer = FIREFLY_DURATION
	_firefly_prop_ids.clear()
	if intent.move.length() > 0.20:
		firefly_dir = intent.move.normalized()
	elif torso_pos.x < -9.2:
		# Helpful cliff rescue default if stick neutral off the left edge.
		firefly_dir = Vector2(0.7, 0.72).normalized()
	else:
		var facing_val: float = float(_fighter.get("facing")) if "facing" in _fighter else 1.0
		firefly_dir = Vector2(facing_val, 0.25).normalized()
	_emit_sfx("firefly_dash", torso_pos)


func _tick_firefly(intent: InputIntent, dt: float, torso_pos: Vector3) -> void:
	firefly_timer -= dt
	# Steer continuously with Left Stick until impact ("human guided missile").
	if intent.move.length() > 0.18:
		var desired: Vector2 = intent.move.normalized()
		firefly_dir = firefly_dir.lerp(desired, clampf(dt * 9.5, 0.0, 1.0)).normalized()

	# Allow air-kick cancel (classic community technique).
	if intent.kick_pressed and firefly_timer < FIREFLY_DURATION - 0.12:
		_stop_firefly()
		return

	# Check body impact against other fighters & breakable containers.
	var tree: SceneTree = get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("fighters"):
			var target := node as RagdollFighter
			if target == null or target == _fighter or target.is_ally(_fighter) or not target.is_alive or target._invuln_timer > 0.0:
				continue
			var f_pos := target.get_focus_position()
			var dist_xy: float = Vector2(f_pos.x - torso_pos.x, f_pos.y - torso_pos.y).length()
			# A rescue moving away from a released passenger must not hit
			# them behind the launching shoulder.
			var ahead := Vector2(f_pos.x - torso_pos.x, f_pos.y - torso_pos.y).dot(firefly_dir)
			if dist_xy <= 0.92 and ahead >= -0.10:
				var kb := Vector3(firefly_dir.x * FIREFLY_KNOCKBACK, maxf(firefly_dir.y * FIREFLY_KNOCKBACK, 7.0), 0.0)
				var hp_before := target.health
				target.receive_hit(FIREFLY_DAMAGE, kb, _fighter, true, "firefly")
				# A guard stops the dash and already plays its own contact sound.
				if target.health < hp_before:
					_emit_sfx("kick", f_pos)
				if _fighter is RagdollFighter:
					_fighter._show_contact(torso_pos.lerp(f_pos, 0.5), target.health == hp_before)
				_stop_firefly()
				return

		for prop in tree.get_nodes_in_group("weapons"):
			var rb := prop as WeaponBase
			if rb == null or rb.holder == _fighter or rb.is_queued_for_deletion():
				continue
			var id := rb.get_instance_id()
			var dist_xy: float = Vector2(rb.global_position.x - torso_pos.x, rb.global_position.y - torso_pos.y).length()
			var ahead := Vector2(rb.global_position.x - torso_pos.x, rb.global_position.y - torso_pos.y).dot(firefly_dir)
			if dist_xy <= 0.85 and ahead >= -0.10 and not _firefly_prop_ids.has(id):
				_firefly_prop_ids[id] = true
				rb.receive_weapon_hit(FIREFLY_DAMAGE, Vector3(firefly_dir.x, firefly_dir.y, 0.0) * 14.0, _fighter)

	if firefly_timer <= 0.0:
		_stop_firefly()


func _stop_firefly() -> void:
	state = ChiState.IDLE
	firefly_timer = 0.0
	_firefly_prop_ids.clear()


func _tick_slam_charge(intent: InputIntent, dt: float, torso_pos: Vector3) -> void:
	if not intent.block_held:
		_cancel_slam()
		return

	slam_charge_time += dt
	var release_now: bool = false
	if slam_charge_time >= SLAM_MAX_CHARGE:
		release_now = true
	elif slam_charge_time >= SLAM_MIN_CHARGE:
		if _slam_from_motion and intent.jolt_dir.y < -0.55:
			release_now = true
		elif not _slam_from_motion and (intent.chi_mod_released or not intent.chi_mod_held):
			release_now = true

	if release_now:
		_release_slam(torso_pos)


func _cancel_slam() -> void:
	state = ChiState.IDLE
	slam_charge_time = 0.0
	_slam_from_motion = false


func _release_slam(torso_pos: Vector3) -> void:
	var charge_ratio: float = clampf((slam_charge_time - SLAM_MIN_CHARGE) / (SLAM_MAX_CHARGE - SLAM_MIN_CHARGE), 0.0, 1.0)
	var dmg: float = lerpf(SLAM_MIN_DAMAGE, SLAM_MAX_DAMAGE, charge_ratio)
	var radius: float = lerpf(SLAM_MIN_RADIUS, SLAM_MAX_RADIUS, charge_ratio)
	var launch_spd: float = lerpf(13.5, 22.5, charge_ratio)

	state = ChiState.IDLE
	slam_charge_time = 0.0
	_slam_from_motion = false

	_emit_sfx("slam_boom", torso_pos)
	_spawn_slam_shockwave_vfx(torso_pos, radius)

	var tree: SceneTree = get_tree()
	if tree == null:
		return

	for node in tree.get_nodes_in_group("fighters"):
		if node == _fighter or not is_instance_valid(node):
			continue
		if not node.has_method("get_focus_position"):
			continue
		var f_pos: Vector3 = node.call("get_focus_position") as Vector3
		var diff := Vector3(f_pos.x - torso_pos.x, f_pos.y - torso_pos.y, 0.0)
		var dist: float = diff.length()
		if dist > radius:
			continue
		var falloff: float = clampf(1.0 - (dist / (radius + 0.5)) * 0.35, 0.55, 1.0)
		var dir: Vector3 = diff.normalized() if dist > 0.01 else Vector3(1.0, 0.8, 0.0).normalized()
		var kb := Vector3(dir.x * launch_spd * falloff, maxf(dir.y * launch_spd * falloff, 8.5), 0.0)
		if node.has_method("receive_hit"):
			node.call("receive_hit", dmg * falloff, kb, _fighter, true, "chi_slam")

	for prop in tree.get_nodes_in_group("weapons"):
		if not is_instance_valid(prop) or not (prop is RigidBody3D):
			continue
		var rb := prop as RigidBody3D
		var diff := Vector3(rb.global_position.x - torso_pos.x, rb.global_position.y - torso_pos.y, 0.0)
		var dist: float = diff.length()
		if dist <= radius:
			var dir: Vector3 = diff.normalized() if dist > 0.01 else Vector3(0.0, 1.0, 0.0)
			rb.apply_central_impulse(dir * (launch_spd * 0.6) + Vector3(0.0, 5.0, 0.0))
			if prop.has_method("receive_weapon_hit"):
				prop.call("receive_weapon_hit", dmg, dir * launch_spd, _fighter)


func _start_meditation(torso_pos: Vector3) -> void:
	state = ChiState.MEDITATING
	meditate_timer = 0.0
	meditate_healing_active = false
	_emit_sfx("meditate_chime", torso_pos)


func _tick_meditation(intent: InputIntent, dt: float, _torso_pos: Vector3) -> void:
	var hp: float = float(_fighter.get("health")) if "health" in _fighter else 100.0
	if not intent.meditate_held or chi_orbs <= 0.01 or hp >= 99.9:
		_stop_meditation()
		return

	meditate_timer += dt
	if meditate_timer >= MEDITATE_STARTUP_DELAY:
		meditate_healing_active = true
		var orb_delta: float = minf(chi_orbs, MEDITATE_ORB_RATE * dt)
		set_chi(chi_orbs - orb_delta)
		var heal_delta: float = orb_delta * MEDITATE_HEAL_PER_ORB
		if _fighter.has_method("heal"):
			_fighter.call("heal", heal_delta)


func _stop_meditation() -> void:
	state = ChiState.IDLE
	meditate_timer = 0.0
	meditate_healing_active = false


func _instantiate_chi_ball() -> ChiBall:
	if ResourceLoader.exists(CHI_BALL_SCENE_PATH):
		var packed: Resource = load(CHI_BALL_SCENE_PATH)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is ChiBall:
				return inst as ChiBall
	return ChiBall.new()


func _ensure_vfx_nodes() -> void:
	if _fighter == null or not is_instance_valid(_fighter):
		return
	if _meditate_halo == null:
		_meditate_halo = MeshInstance3D.new()
		_meditate_halo.name = "MeditateHaloVFX"
		_meditate_halo.top_level = true
		var torus := TorusMesh.new()
		torus.inner_radius = 0.42
		torus.outer_radius = 0.50
		_meditate_halo.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.32, 0.80, 1.0, 0.72)
		mat.emission_enabled = true
		mat.emission = Color(0.38, 0.86, 1.0)
		mat.emission_energy_multiplier = 3.2
		_meditate_halo.material_override = mat
		_meditate_halo.visible = false
		_fighter.add_child(_meditate_halo)

	if _firefly_light == null:
		_firefly_light = OmniLight3D.new()
		_firefly_light.name = "FireflyStreakLight"
		_firefly_light.top_level = true
		_firefly_light.light_color = Color(0.50, 0.82, 1.0)
		_firefly_light.light_energy = 2.6
		_firefly_light.omni_range = 3.0
		_firefly_light.visible = false
		_fighter.add_child(_firefly_light)

		_firefly_trail = MeshInstance3D.new()
		_firefly_trail.name = "FireflyTrail"
		_firefly_trail.mesh = ImmediateMesh.new()
		_firefly_trail.top_level = true
		_firefly_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var streak := ShaderMaterial.new()
		streak.shader = preload("res://shaders/firefly.gdshader")
		_firefly_trail.material_override = streak
		_firefly_trail.visible = false
		_fighter.add_child(_firefly_trail)

	if _slam_glow == null:
		_slam_glow = MeshInstance3D.new()
		_slam_glow.name = "SlamChargeGlowVFX"
		_slam_glow.top_level = true
		# A tilted hoop tightens around the waist. Leave the face and fists clear.
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.385
		hoop.outer_radius = 0.435
		_slam_glow.mesh = hoop
		_slam_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_slam_glow.rotation.x = 0.33
		var s_mat := StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.albedo_color = Color(0.26, 0.91, 1.0)
		_slam_glow.material_override = s_mat
		_slam_glow.visible = false
		_fighter.add_child(_slam_glow)


func _update_vfx(torso_pos: Vector3, dt: float) -> void:
	if _meditate_halo != null and is_instance_valid(_meditate_halo):
		_meditate_halo.visible = (state == ChiState.MEDITATING)
		if _meditate_halo.visible:
			_meditate_halo.global_position = Vector3(torso_pos.x, torso_pos.y + 0.12, 0.0)
			_meditate_halo.rotation.z += dt * 3.0
			var sc: float = 1.15 if meditate_healing_active else 0.85
			_meditate_halo.scale = Vector3.ONE * sc

	if _firefly_light != null and is_instance_valid(_firefly_light):
		_firefly_light.visible = (state == ChiState.FIREFLY)
		if _firefly_light.visible:
			_firefly_light.global_position = torso_pos - Vector3(0, 0, 0.65)
			_update_firefly_trail(torso_pos)
		elif _firefly_trail.visible:
			_firefly_trail.visible = false
			_trail_path.clear()

	if _slam_glow != null and is_instance_valid(_slam_glow):
		var appeared := not _slam_glow.visible
		_slam_glow.visible = (state == ChiState.CHARGING_SLAM)
		if _slam_glow.visible:
			_slam_glow.global_position = torso_pos
			var ratio: float = clampf(slam_charge_time / SLAM_MAX_CHARGE, 0.0, 1.0)
			_slam_glow.scale = Vector3.ONE * (1.7 - 0.63 * ratio)
			_slam_glow.rotation.z = 0.2 * sin(slam_charge_time * 14.0)
			if appeared:
				_slam_glow.reset_physics_interpolation()


# Trace the actual turn of the dash. The streaks sit behind the figure.
func _update_firefly_trail(pos: Vector3) -> void:
	_trail_path.push_front(pos - Vector3(0, 0, 0.34))
	if _trail_path.size() > TRAIL_SAMPLES:
		_trail_path.pop_back()
	_firefly_trail.visible = true
	var mesh := _firefly_trail.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if _trail_path.size() < 2:
		return
	_draw_streak(mesh, 0.0, 0.18)
	_draw_streak(mesh, 0.33, 0.024)
	_draw_streak(mesh, -0.35, 0.018)


func _draw_streak(mesh: ImmediateMesh, spread: float, half_width: float) -> void:
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := _trail_path.size() - 1
	for i in _trail_path.size():
		var t := float(i) / last
		var tangent := _trail_path[maxi(0, i - 1)] - _trail_path[mini(last, i + 1)]
		var normal := Vector3(-tangent.y, tangent.x, 0).normalized()
		var bend := 0.02 * sin(t * 12.0 + firefly_timer * 27.0)
		var center := _trail_path[i] + normal * (spread * sin(t * 2.8 + 0.72) + bend)
		var width := normal * half_width * (1.0 - t)
		mesh.surface_set_uv(Vector2(t, 0))
		mesh.surface_add_vertex(center - width)
		mesh.surface_set_uv(Vector2(t, 1))
		mesh.surface_add_vertex(center + width)
	mesh.surface_end()


func _spawn_slam_shockwave_vfx(pos: Vector3, radius: float) -> void:
	if _fighter == null or _fighter.get_parent() == null:
		return
	var fx := Node3D.new()
	fx.name = "ChiSlamShockwaveVFX"
	_fighter.get_parent().add_child(fx)
	fx.global_position = Vector3(pos.x, pos.y, 0.0)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.325
	torus.outer_radius = 0.36
	ring.mesh = torus
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.90, 1.0, 0.88)
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.86, 1.0)
	mat.emission_energy_multiplier = 1.15
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = mat
	fx.add_child(ring)

	var wave_sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.30
	sm.height = 0.60
	wave_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave_sphere.mesh = sm
	var s_mat := mat.duplicate() as StandardMaterial3D
	s_mat.albedo_color.a = 0.10
	s_mat.emission_energy_multiplier = 0.48
	s_mat.cull_mode = BaseMaterial3D.CULL_BACK
	wave_sphere.material_override = s_mat
	fx.add_child(wave_sphere)

	var target_scale: float = maxf(2.5, radius * 2.8)
	var tween: Tween = fx.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * target_scale, 0.34).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tween.tween_property(wave_sphere, "scale", Vector3.ONE * (target_scale * 0.95), 0.32).set_ease(Tween.EASE_OUT)
	tween.tween_property(s_mat, "albedo_color:a", 0.0, 0.32)
	tween.chain().tween_callback(fx.queue_free)


func _emit_sfx(event_name: String, world_pos: Vector3) -> void:
	if _fighter != null and is_instance_valid(_fighter) and _fighter.has_signal("sfx_event"):
		_fighter.emit_signal("sfx_event", event_name, world_pos)
