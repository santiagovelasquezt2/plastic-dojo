class_name BotController
extends Node
## Fair AI sparring bot emitting standard InputIntent structs every physics tick (zero cheating).
## Difficulty levels: 0=Dummy, 1=Easy, 2=Medium, 3=Hard (includes left-cliff Firefly recovery!).

const PICKUP_DISTANCE := 1.25
const APPROACH_TOLERANCE := 0.15
const CLIFF_DANGER_X: float = -8.6
const DECK_SAFE_X: float = -4.5

var _decision_timer: float = 0.0
var _combo_queue: Array[String] = []
var _combo_step_timer: float = 0.0
var _charge_ball_timer: float = 0.0
var _slam_charge_timer: float = 0.0
var _meditate_timer: float = 0.0
var _block_timer: float = 0.0
var _jump_cooldown: float = 0.0
var _firefly_trigger_phase: int = 0 # 0=idle, 1=hold attack, 2=tap chi_mod
var _firefly_aim: Vector2 = Vector2.RIGHT
var _firefly_cooldown: float = 0.0
var _target_node: Node = null
var _swing_phase := 0.0
var _grab_cooldown := 0.0
var _anchor := Vector3.ZERO
var _stationary := 0.0
var _sidestep := 0.0
var _step_dir := 0.0
var _lip_time := 0.0


func compute_intent(fighter: Node, dt: float) -> InputIntent:
	var intent := InputIntent.new()
	if fighter == null or not is_instance_valid(fighter):
		return intent
	if not bool(fighter.get("is_alive")):
		_reset_substates()
		return intent

	var level: int = int(fighter.get("ai_level")) if "ai_level" in fighter else 2
	if level <= 0:
		_reset_substates()
		return intent

	_tick_timers(dt)

	var my_pos: Vector3 = fighter.call("get_focus_position") as Vector3 if fighter.has_method("get_focus_position") else Vector3.ZERO
	var my_vel: Vector3 = fighter.call("get_linear_velocity") as Vector3 if fighter.has_method("get_linear_velocity") else Vector3.ZERO
	var my_hp: float = float(fighter.get("health")) if "health" in fighter else 100.0
	var my_chi: float = float(fighter.get("chi")) if "chi" in fighter else 0.0
	var grounded: bool = bool(fighter.call("is_grounded")) if fighter.has_method("is_grounded") else true
	var grabbed: bool = bool(fighter.call("is_grabbed")) if fighter.has_method("is_grabbed") else false
	var chi_sys: Node = fighter.get("chi_system") as Node if "chi_system" in fighter else null

	# 1. Escape grab cleanly using the same fair Chi-mod input as humans!
	if grabbed:
		_reset_footwork()
		_combo_queue.clear()
		if level >= 2:
			intent.chi_mod_held = true
		elif randf() < 0.35:
			intent.chi_mod_pressed = true
		return intent

	if fighter.is_stunned():
		_reset_substates()
		return intent

	if fighter.is_holding_fighter():
		_reset_footwork()
		# Let the tether pull the victim in, then throw towards the open edge.
		intent.move = Vector2(-0.97, 0.24)
		intent.right_stick = Vector2(0.0, -1.0)
		intent.punch_pressed = _combo_step_timer <= 0.0
		return intent

	# 2. Steer active Firefly cleanly toward target or back onto the deck!
	if chi_sys != null and chi_sys.has_method("is_in_firefly") and bool(chi_sys.call("is_in_firefly")):
		if my_pos.x < -9.8 and my_pos.y < 0.8:
			intent.move = Vector2(0, 1)
		elif my_pos.x < -7.5:
			intent.move = Vector2(0.85, 0.55).normalized()
		elif _target_node != null and is_instance_valid(_target_node) and _target_node.has_method("get_focus_position"):
			var tp: Vector3 = _target_node.call("get_focus_position") as Vector3
			intent.move = Vector2(tp.x - my_pos.x, tp.y - my_pos.y).normalized()
		else:
			intent.move = _firefly_aim
		return intent

	# 3. Complete two-tick Firefly trigger (hold attack -> tap chi_mod)
	if _firefly_trigger_phase == 1:
		intent.move = _firefly_aim
		intent.punch_held = true
		intent.chi_mod_pressed = true
		intent.chi_mod_held = true
		_firefly_trigger_phase = 0
		_firefly_cooldown = 1.2 if level >= 3 else 2.2
		return intent

	# 4. Left-cliff danger & recovery!
	# Steering into the end of the deck can wedge an arm beneath the lip.
	# Pull free before trying to climb, or fall clear if out of Chi.
	if grounded or my_pos.x > -9.5 or my_pos.y > 0.45:
		_lip_time = 0.0
	elif _lip_time >= 0.4 or absf(my_vel.y) < 0.5:
		_lip_time += dt
		if _lip_time >= 0.4:
			intent.move = Vector2.LEFT
			if _lip_time >= 0.6 and level >= 2 and my_chi >= 1.0 and _firefly_cooldown <= 0.0:
				_lip_time = 0.0
				_firefly_aim = Vector2(0, 1)
				intent.punch_held = true
				_firefly_trigger_phase = 1
			return intent
	else:
		_lip_time = 0.0
	if my_pos.x < CLIFF_DANGER_X:
		# Hard bot uses upward-right Firefly to rescue from the left cliff!
		if level >= 3 and not grounded and (my_pos.y < 0.6 or my_vel.y < -1.5) and my_chi >= 1.0 and _firefly_cooldown <= 0.0:
			_firefly_aim = Vector2(0.74, 0.68).normalized()
			intent.move = _firefly_aim
			intent.punch_held = true
			_firefly_trigger_phase = 1
			return intent

		# Always steer hard right away from the drop; jump / Air-Walk kick back if falling!
		intent.move = Vector2(1.0, 0.65).normalized()
		if grounded and _jump_cooldown <= 0.0:
			intent.jump_pressed = true
			intent.jump_held = true
			_jump_cooldown = 0.45
		elif not grounded and level >= 2 and my_vel.y < -1.0 and _combo_step_timer <= 0.0:
			intent.kick_pressed = true
			_combo_step_timer = 0.24
		return intent

	# 5. Continue active Meditation until healed or interrupted / enemy closes in
	if _meditate_timer > 0.0:
		var nearest_foe: Node = _find_nearest_enemy(fighter, my_pos)
		var foe_dist: float = 99.0
		if nearest_foe != null:
			var fp: Vector3 = nearest_foe.call("get_focus_position") as Vector3
			foe_dist = Vector2(fp.x - my_pos.x, fp.y - my_pos.y).length()
		if my_hp >= 92.0 or my_chi < 0.15 or foe_dist < 2.6:
			_meditate_timer = 0.0
		else:
			intent.meditate_held = true
			intent.move = Vector2(0.4 if my_pos.x < 0.0 else -0.4, 0.0)
			return intent

	# 6. Continue active Chi Slam charge -> release!
	if _slam_charge_timer > 0.0:
		intent.block_held = true
		_slam_charge_timer -= dt
		if _slam_charge_timer <= 0.0:
			intent.chi_mod_released = true
		else:
			intent.chi_mod_held = true
		return intent

	# 7. Continue charging or throw held Chi Ball!
	if chi_sys != null and chi_sys.has_method("is_holding_ball") and bool(chi_sys.call("is_holding_ball")):
		if _charge_ball_timer > 0.0 and my_chi >= 1.0:
			_charge_ball_timer -= dt
			intent.chi_mod_held = true
			return intent
		# Aim and throw the Chi Ball at nearest enemy!
		var foe: Node = _find_nearest_enemy(fighter, my_pos)
		if foe != null:
			var fp: Vector3 = foe.call("get_focus_position") as Vector3
			intent.move = Vector2(fp.x - my_pos.x, fp.y - my_pos.y + 0.25).normalized()
		else:
			intent.move = Vector2(float(fighter.get("facing")), 0.1).normalized()
		intent.punch_pressed = true
		return intent

	# 8. Hard/Medium bot catches incoming enemy Chi Balls!
	if level >= 2:
		var incoming_ball: ChiBall = _find_incoming_chi_ball(fighter, my_pos)
		if incoming_ball != null:
			if level >= 3 and fighter.get_held_weapon() == null and incoming_ball.global_position.distance_to(my_pos) < 1.35 and randf() < 0.72:
				intent.grab_pressed = true
				return intent
			var b_dir := Vector2(incoming_ball.global_position.x - my_pos.x, incoming_ball.global_position.y - my_pos.y).normalized()
			intent.move = b_dir
			intent.block_held = true
			return intent

	# 9. Active block hold
	if _block_timer > 0.0:
		intent.block_held = true
		if _target_node != null and is_instance_valid(_target_node) and _target_node.has_method("get_focus_position"):
			var tp: Vector3 = _target_node.call("get_focus_position") as Vector3
			intent.move = Vector2(tp.x - my_pos.x, tp.y - my_pos.y).normalized()
		return intent

	# 10. Periodic strategic decision refresh
	var deciding := _decision_timer <= 0.0
	if deciding:
		_decision_timer = _get_reaction_interval(level)
		_target_node = _find_nearest_enemy(fighter, my_pos)

	if _reposition_if_stalled(intent, my_pos, grounded, dt):
		return intent

	# 11. Opportunistic pickup / weapon grab (Medium & Hard)
	var held_weapon: WeaponBase = fighter.call("get_held_weapon") as WeaponBase if fighter.has_method("get_held_weapon") else null
	if level >= 2 and held_weapon == null and _grab_cooldown <= 0.0:
		var desired_item: WeaponBase = _find_useful_item(fighter, my_pos, my_hp, my_chi)
		if desired_item != null:
			var dx: float = desired_item.global_position.x - my_pos.x
			var dy: float = desired_item.global_position.y - my_pos.y
			var dist: float = Vector2(dx, dy).length()
			intent.move = Vector2(signf(dx) if absf(dx) > APPROACH_TOLERANCE else 0.0, 0.0)
			if dy > 1.1 and grounded and _jump_cooldown <= 0.0:
				intent.jump_pressed = true
				intent.jump_held = true
				_jump_cooldown = 0.55
			if dist < PICKUP_DISTANCE:
				intent.move = Vector2(dx, dy).normalized()
				intent.grab_pressed = true
				_grab_cooldown = 0.4
			return intent

	if _target_node == null or not is_instance_valid(_target_node) or not bool(_target_node.get("is_alive")):
		# Patrol gently near center deck
		var home_dx: float = DECK_SAFE_X * -0.2 - my_pos.x
		if absf(home_dx) > 1.2:
			intent.move = Vector2(signf(home_dx) * 0.6, 0.0)
		return intent

	var enemy_pos: Vector3 = _target_node.call("get_focus_position") as Vector3
	var enemy_grounded: bool = bool(_target_node.call("is_grounded")) if _target_node.has_method("is_grounded") else true
	var delta_xy := Vector2(enemy_pos.x - my_pos.x, enemy_pos.y - my_pos.y)
	var dist_xy: float = delta_xy.length()
	var dir_to_enemy: Vector2 = delta_xy.normalized() if dist_xy > 0.01 else Vector2.RIGHT

	# Hard bot Meditates when injured, has Chi, and has safe distance!
	if level >= 3 and my_hp < 48.0 and my_chi >= 2.0 and dist_xy > 5.0 and my_pos.x > -5.5:
		_meditate_timer = 2.4
		intent.meditate_held = true
		return intent

	# 12. Movement & platform navigation
	if dist_xy > 0.90:
		intent.move.x = signf(delta_xy.x) if absf(delta_xy.x) > 0.25 else 0.0

	# Jump up to reach higher platforms or airborne juggle target
	if delta_xy.y > 1.05 and grounded and _jump_cooldown <= 0.0:
		intent.jump_pressed = true
		intent.jump_held = true
		_jump_cooldown = 0.50
	# Drop through one-way platform if enemy is well below us
	elif delta_xy.y < -1.6 and my_pos.y > 2.0 and grounded and _jump_cooldown <= 0.0:
		intent.move = Vector2(0.0, -1.0)
		intent.jump_pressed = true
		_jump_cooldown = 0.55

	# 13. Use held weapon (swing with RS or fire Shuriken with LS+J)
	if held_weapon != null and is_instance_valid(held_weapon):
		if held_weapon.weapon_kind == "shuriken":
			if dist_xy < 8.5 and _combo_step_timer <= 0.0:
				intent.move = dir_to_enemy
				intent.punch_pressed = true
				_combo_step_timer = 0.22 if level >= 3 else 0.36
				return intent
		elif dist_xy < 6.0 and (held_weapon is ContainerProp or held_weapon is PickupItem or (deciding and dist_xy > 2.4 and randf() < 0.24)):
			intent.move = dir_to_enemy
			intent.punch_pressed = true
			_grab_cooldown = 0.6
			return intent
		elif dist_xy < 2.2:
			var swing_ang: float = atan2(dir_to_enemy.y, dir_to_enemy.x) + sin(_swing_phase) * 1.1
			intent.right_stick = Vector2(cos(swing_ang), sin(swing_ang))
			return intent
		return intent

	# 14. Execute queued melee combo steps
	if dist_xy > 1.65:
		_combo_queue.clear()
	if not _combo_queue.is_empty() and _combo_step_timer <= 0.0 and dist_xy < 1.25:
		var next_step: String = _combo_queue.pop_front() as String
		intent.move = dir_to_enemy
		if next_step == "P":
			intent.punch_pressed = true
		else:
			intent.kick_pressed = true
		_combo_step_timer = 0.28
		return intent

	# 15. Chi offense decisions (Medium & Hard)
	if level >= 2 and my_chi >= 1.0 and deciding:
		# Chi Slam when surrounded or foe is close
		if dist_xy < 2.4 and randf() < 0.22:
			intent.block_held = true
			intent.chi_mod_pressed = true
			intent.chi_mod_held = true
			_slam_charge_timer = 0.55 if level >= 3 else 0.30
			return intent

		# Firefly gap-closer at mid-range
		if dist_xy > 3.2 and dist_xy < 7.5 and _firefly_cooldown <= 0.0 and randf() < 0.22:
			_firefly_aim = dir_to_enemy
			intent.move = _firefly_aim
			intent.punch_held = true
			_firefly_trigger_phase = 1
			return intent

		# Lightning Ball at medium/long range
		if dist_xy > 3.8 and dist_xy < 10.5 and randf() < 0.18:
			intent.chi_mod_held = true
			var desired_extra: float = 0.62 if (level >= 3 and my_chi >= 3.0) else 0.32
			_charge_ball_timer = desired_extra
			return intent

	# 16. Close-range combat (combos, air juggles, occasional block)
	if dist_xy <= 1.18 and _combo_step_timer <= 0.0:
		if level >= 2 and _grab_cooldown <= 0.0 and dist_xy < 1.05 and randf() < 0.18:
			intent.grab_pressed = true
			_grab_cooldown = 2.5
			_combo_step_timer = 0.32
			return intent
		if not enemy_grounded and level >= 2:
			# Air juggle follow-up!
			intent.move = Vector2(dir_to_enemy.x, maxf(dir_to_enemy.y, 0.55)).normalized()
			intent.kick_pressed = true
			_combo_step_timer = 0.28
			return intent

		if level >= 2 and randf() < (0.06 if level >= 3 else 0.03):
			_block_timer = 0.35
			intent.block_held = true
			intent.move = dir_to_enemy
			return intent

		_queue_combo_for_level(level)
		var first: String = _combo_queue.pop_front()
		intent.move = dir_to_enemy
		intent.punch_pressed = first == "P"
		intent.kick_pressed = first == "K"
		_combo_step_timer = 0.28 if level >= 2 else 0.46

	return intent


func _reset_footwork() -> void:
	_lip_time = 0.0
	_stationary = 0.0
	_sidestep = 0.0


# Two weapon users can swing indefinitely just inside the pursuit threshold.
# Break the deadlock with a short hop, using the same movement inputs as P1.
func _reposition_if_stalled(intent: InputIntent, pos: Vector3, grounded: bool, dt: float) -> bool:
	if not is_instance_valid(_target_node) or not _target_node.is_alive:
		_reset_footwork()
		return false
	if pos.distance_squared_to(_anchor) >= 0.04:
		_anchor = pos
		_stationary = 0.0
	_stationary += dt
	if _stationary >= 3.0:
		var dx: float = _target_node.get_focus_position().x - pos.x
		_step_dir = signf(dx) if absf(dx) > 1.8 else (-1.0 if dx >= 0 else 1.0)
		if absf(pos.x) > 6.0:
			_step_dir = -signf(pos.x)
		_stationary = 0.0
		_sidestep = 0.35
		_grab_cooldown = maxf(_grab_cooldown, 0.75)
		_combo_queue.clear()
		intent.jump_pressed = grounded
		intent.jump_held = grounded
	if _sidestep <= 0.0:
		return false
	_sidestep -= dt
	intent.move.x = _step_dir
	return true


func _queue_combo_for_level(level: int) -> void:
	_combo_queue.clear()
	if level == 1:
		_combo_queue.append("P" if randf() < 0.6 else "K")
		return
	var roll: float = randf()
	if roll < 0.24:
		_combo_queue = ["P", "K"] # Lob Kick launcher -> juggle setup
	elif roll < 0.44:
		_combo_queue = ["P", "P", "P"] # Uppercut
	elif roll < 0.64:
		_combo_queue = ["K", "P"] # Plastic Fist
	elif roll < 0.80:
		_combo_queue = ["K", "K", "P"] # Plastic Ram
	elif roll < 0.90:
		_combo_queue = ["P", "P", "K"] # Side Kick
	else:
		_combo_queue = ["K", "K", "K"] # Back Kick


func _get_reaction_interval(level: int) -> float:
	match level:
		1:
			return 0.45
		2:
			return 0.22
		_:
			return 0.10


func _tick_timers(dt: float) -> void:
	_swing_phase = fmod(_swing_phase + 14.0 * dt, TAU)
	_grab_cooldown = maxf(0.0, _grab_cooldown - dt)
	_decision_timer = maxf(0.0, _decision_timer - dt)
	_combo_step_timer = maxf(0.0, _combo_step_timer - dt)
	_block_timer = maxf(0.0, _block_timer - dt)
	_jump_cooldown = maxf(0.0, _jump_cooldown - dt)
	_firefly_cooldown = maxf(0.0, _firefly_cooldown - dt)
	_meditate_timer = maxf(0.0, _meditate_timer - dt)


func _reset_substates() -> void:
	_reset_footwork()
	_target_node = null
	_decision_timer = 0.0
	_combo_step_timer = 0.0
	_combo_queue.clear()
	_charge_ball_timer = 0.0
	_slam_charge_timer = 0.0
	_meditate_timer = 0.0
	_block_timer = 0.0
	_firefly_trigger_phase = 0


func _find_nearest_enemy(self_fighter: Node, my_pos: Vector3) -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var best: Node = null
	var best_d: float = 999.0
	for node in tree.get_nodes_in_group("fighters"):
		if node == self_fighter or not is_instance_valid(node):
			continue
		if self_fighter is RagdollFighter and self_fighter.is_ally(node):
			continue
		if not bool(node.get("is_alive")):
			continue
		if not node.has_method("get_focus_position"):
			continue
		var p: Vector3 = node.call("get_focus_position") as Vector3
		var d: float = Vector2(p.x - my_pos.x, p.y - my_pos.y).length()
		if d < best_d:
			best_d = d
			best = node
	return best


func _find_incoming_chi_ball(self_fighter: Node, my_pos: Vector3) -> ChiBall:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("chi_balls"):
		if node is ChiBall and is_instance_valid(node):
			var ball := node as ChiBall
			if self_fighter is RagdollFighter and is_instance_valid(ball.owner_fighter) and self_fighter.is_ally(ball.owner_fighter):
				continue
			if not ball.can_be_caught_by(self_fighter):
				continue
			var diff := Vector2(my_pos.x - ball.global_position.x, my_pos.y - ball.global_position.y)
			var dist: float = diff.length()
			if dist < 2.2:
				var vel := Vector2(ball.linear_velocity.x, ball.linear_velocity.y)
				if vel.length_squared() > 1.0 and vel.normalized().dot(diff.normalized()) > 0.45:
					return ball
	return null


func _find_useful_item(self_fighter: Node, my_pos: Vector3, my_hp: float, my_chi: float) -> WeaponBase:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var best: WeaponBase = null
	var best_score: float = 0.0
	for node in tree.get_nodes_in_group("weapons"):
		if not (node is WeaponBase) or not is_instance_valid(node):
			continue
		var w := node as WeaponBase
		if not w.can_be_grabbed_by(self_fighter):
			continue
		if w.global_position.x < CLIFF_DANGER_X + 0.5:
			continue
		var d: float = Vector2(w.global_position.x - my_pos.x, w.global_position.y - my_pos.y).length()
		# Jump for higher loot, but never stop above an unreachable item.
		# Even at the edge of the steering dead zone a grab must be possible.
		var below := my_pos.y - w.global_position.y
		if below > 0 and below * below + APPROACH_TOLERANCE * APPROACH_TOLERANCE >= PICKUP_DISTANCE * PICKUP_DISTANCE:
			continue
		# Avoid camping under loot on another platform.
		if d > 3.5 or absf(w.global_position.y - my_pos.y) > 1.45:
			continue
		var priority: float = 0.0
		if w.weapon_kind == "chi_idol" and my_chi < 4.5:
			priority = 10.0 - d
		elif w.weapon_kind == "noodle_box" and my_hp < 75.0:
			priority = 9.0 - d
		elif w.weapon_kind in ["staff", "nunchaku", "shuriken"]:
			priority = 5.0 - d
		elif w is ContainerProp:
			priority = 3.0 - d
		if priority > best_score:
			best_score = priority
			best = w
	return best
