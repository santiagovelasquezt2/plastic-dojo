extends SceneTree
## godot --headless --path game --fixed-fps 120 --script res://tests/edge_cases.gd
## Repeat with --fixed-fps 60. Append -- --trace for per-tick motion samples.

const HZ := 120
const MID := 2.6
const BASE := 1.15
const DOWN_INPUT := Vector2(0, -1) # Combat plane is Y-up.
var a := RagdollFighter.new()
var b := RagdollFighter.new()
var p := InputIntent.new()
var q := InputIntent.new()
var checks := 0
var failures := 0
var tick := 0
var trace := false
var invalid_ticks := 0
var peak_depth := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	if Engine.get_physics_frames() < HZ * 120:
		return false
	printerr("[EDGE] simulation timeout at tick ", tick)
	quit(2)
	return true


func _run() -> void:
	seed(721)
	trace = OS.get_cmdline_user_args().has("--trace")
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	a.setup(0, Color.GREEN, Vector3(-5.8, 1.3, 0))
	b.setup(1, Color.BLUE, Vector3(5.8, 1.3, 0))
	root.add_child(a)
	root.add_child(b)
	await physics_frame
	_check(Engine.physics_ticks_per_second == HZ, "simulation rate")
	await _opposite_platforms()
	await _drop_under_attack()
	await _drop_carrying()
	for scene in [preload("res://scenes/weapons/staff.tscn"), preload("res://scenes/weapons/nunchaku.tscn")]:
		await _drop_weapon(scene)
		await _clear_release(scene)
	await _side_entry()
	await _reversal()
	await _late_jump()
	await _wall_pressure()
	for kick in [false, true]:
		await _rear_attack(kick, false)
		await _rear_attack(kick, true)
	_check(invalid_ticks == 0, "all limbs finite, deck mask enabled every tick")
	_check(peak_depth < 0.005, "limb depth drift")
	print("[EDGE] ticks=%d depth=%.5f invalid=%d checks=%d failures=%d" % [tick, peak_depth, invalid_ticks, checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[EDGE] FAIL t=%d %s P1=%s P2=%s" % [tick, label, a.get_focus_position(), b.get_focus_position()])


func _step(n := 1) -> void:
	for i in n:
		tick += 1
		a.apply_intent(p, 1.0 / HZ)
		b.apply_intent(q, 1.0 / HZ)
		await physics_frame
		for f in [a, b]:
			var com := Vector3.ZERO
			var mass := 0.0
			for body: RigidBody3D in f.get_ragdoll_bodies():
				if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.get_collision_mask_value(1):
					invalid_ticks += 1
				peak_depth = maxf(peak_depth, absf(body.global_position.z))
				if trace:
					com += body.global_position * body.mass
					mass += body.mass
			if trace:
				var intent := p if f == a else q
				print("[SAMPLE] t=%d P%d move=%s jump=%s hold=%s com=%s v=%s grounded=%s support=%s" % [
					tick, f.player_id + 1, intent.move, intent.jump_pressed, intent.jump_held, com / mass, f.get_linear_velocity(),
					f.is_grounded(), "%.2f" % f._ground_y if f.is_grounded() else "air"])
		p.reset_edge_flags()
		q.reset_edge_flags()


func _place(x1: float, x2: float, surface := 0.0) -> void:
	p.clear()
	q.clear()
	a.reset_for_match(Vector3(x1, surface + 1.3, 0))
	b.reset_for_match(Vector3(x2, surface + 1.3, 0))
	await _step(2 * HZ)
	_check(_standing(a, surface) and _standing(b, surface), "settle both at %.2f" % surface)


func _standing(f: RagdollFighter, surface: float) -> bool:
	return f.is_alive and f.is_grounded() and not f.is_stunned() and absf(f.get_focus_position().y - surface - BASE) < 0.24


func _drop(intent: InputIntent) -> void:
	intent.move = DOWN_INPUT
	intent.jump_pressed = true


func _opposite_platforms() -> void:
	await _place(-5.8, 5.8)
	for cycle in 2:
		p.jump_pressed = true
		q.jump_pressed = true
		p.jump_held = true
		q.jump_held = true
		q.move = DOWN_INPUT
		var landed := [-1, -1]
		for i in range(1, 2 * HZ + 1):
			await _step()
			for f in [a, b]:
				if f.is_grounded() and f._ground_y > 2.5 and landed[f.player_id] == -1:
					landed[f.player_id] = i
		_check(_standing(a, MID) and _standing(b, MID), "simultaneous ascent through platforms")
		_check(landed[0] > 0 and landed[1] > 0 and absi(landed[0] - landed[1]) <= 4, "symmetric landings")
		p.clear()
		q.clear()
		_drop(p)
		_drop(q)
		await _step()
		p.clear()
		var early_contact := false
		for i in 85:
			await _step()
			for f in [a, b]:
				for body in f.get_ragdoll_bodies():
					early_contact = early_contact or body.get_collision_mask_value(2)
		q.clear()
		await _step(HZ)
		print("[EDGE] cycle=%d landing ticks=%s deck=(%.3f, %.3f)" % [cycle, landed, a.get_focus_position().y, b.get_focus_position().y])
		_check(not early_contact, "every body ignores platform during descent")
		_check(_standing(a, 0) and _standing(b, 0), "one-tick and held Down drops")


func _drop_under_attack() -> void:
	await _place(-1.0, 1.0, 5.0)
	_drop(p)
	await _step(14)
	p.clear()
	a.receive_hit(12.0, Vector3(0, 4, 0), b, true)
	_check(a.is_stunned(), "hit applied during high drop")
	await _step(3 * HZ)
	print("[EDGE] hit mid-drop torso=%.3f neighbor=%.3f" % [a.get_focus_position().y, b.get_focus_position().y])
	_check(_standing(a, 0) and _standing(b, 5.0), "recover below bridge without moving neighbor")


func _drop_carrying() -> void:
	await _place(-6.0, -5.25, MID)
	p.grab_pressed = true
	await _step(36)
	_check(a.is_holding_fighter() and b.is_grabbed(), "grip on elevated platform")
	_drop(p)
	await _step()
	p.clear()
	await _step(2 * HZ)
	var gap := a._get_right_hand_tip().distance_to(b.get_focus_position())
	print("[EDGE] carry-drop torso=(%.3f, %.3f) hand gap=%.3f" % [a.get_focus_position().y, b.get_focus_position().y, gap])
	_check(_standing(a, 0) and b.is_grabbed() and b.get_focus_position().y < 2.0 and gap < 0.60, "passenger clears platform")
	p.grab_pressed = true
	await _step(2 * HZ)
	_check(_standing(a, 0) and _standing(b, 0), "release after drop")


func _drop_weapon(scene: PackedScene) -> void:
	await _place(-6.7, 5.0, MID)
	var weapon := scene.instantiate() as WeaponBase
	weapon.position = a.get_focus_position() + Vector3(0.8, 0.2, 0)
	root.add_child(weapon)
	await _step(2)
	p.grab_pressed = true
	await _step(60)
	_check(a.get_held_weapon() == weapon, "pick up " + weapon.weapon_kind)
	_drop(p)
	await _step()
	p.clear()
	await _step(2 * HZ)
	var gap := a._get_right_hand_tip().distance_to(weapon.global_position)
	print("[EDGE] %s after drop y=%.3f grip gap=%.3f" % [weapon.weapon_kind, weapon.global_position.y, gap])
	_check(_standing(a, 0) and weapon.holder == a and gap < 0.5, "carry through platform " + weapon.weapon_kind)
	if weapon is NunchakuWeapon:
		_check(weapon.handle_b.global_position.y < 2.4, "both handles clear platform")
	p.jump_pressed = true
	p.jump_held = true
	await _step(HZ)
	p.clear()
	await _step(HZ)
	gap = a._get_right_hand_tip().distance_to(weapon.global_position)
	print("[EDGE] %s after ascent y=%.3f grip gap=%.3f" % [weapon.weapon_kind, weapon.global_position.y, gap])
	_check(_standing(a, MID) and weapon.holder == a and gap < 0.5, "ascending with " + weapon.weapon_kind)
	if weapon is NunchakuWeapon:
		_check(weapon.handle_b.global_position.y > MID, "both handles clear platform ascending")
	_drop(p)
	await _step()
	p.clear()
	for i in HZ:
		if weapon.global_position.y < MID - 0.04:
			break
		await _step()
	var release_height := weapon.global_position.y
	_check(release_height > MID - 0.25 and release_height < MID, "weapon center inside platform on release")
	p.grab_pressed = true
	await _step()
	var collision_in_slab := weapon.get_collision_mask_value(2) and weapon.global_position.y > MID - 0.25 and weapon.global_position.y < MID
	await _step(2 * HZ)
	print("[EDGE] %s released at y=%.3f collision inside slab=%s final y=%.3f" % [weapon.weapon_kind, release_height, collision_in_slab, weapon.global_position.y])
	_check(not collision_in_slab and weapon.global_position.y < 2.0, "release continues downward " + weapon.weapon_kind)
	_check(weapon.holder == null and weapon.get_collision_mask_value(2), "restore weapon collisions")
	if weapon is NunchakuWeapon:
		_check(weapon.handle_b.get_collision_mask_value(2) and weapon.handle_b.position.y < 2.0, "second handle clears and rearms")
	weapon.queue_free()
	await _step()


func _side_entry() -> void:
	await _place(-3.25, 3.25)
	p.move = Vector2.LEFT
	q.move = Vector2.RIGHT
	p.jump_pressed = true
	q.jump_pressed = true
	p.jump_held = true
	q.jump_held = true
	await _step(54)
	p.clear()
	q.clear()
	await _step(2 * HZ)
	print("[EDGE] inward edges landed P1=%s P2=%s" % [a.get_focus_position(), b.get_focus_position()])
	_check(_standing(a, MID) and _standing(b, MID), "land moving through side of platform")


func _clear_release(scene: PackedScene) -> void:
	# Isolate ordinary releases from fighter contact. Two props start a metre
	# clear of support, one over the deck and one over the one-way surface.
	await _place(-9.0, 9.5)
	var dropped := scene.instantiate() as WeaponBase
	var thrown := scene.instantiate() as WeaponBase
	dropped.position = Vector3(0, 2.0, 0)
	thrown.position = Vector3(5.8, MID + 2.0, 0)
	for weapon in [dropped, thrown]:
		root.add_child(weapon)
		weapon.on_picked_up(a, a._lower_arm_r)
	await _step(2)
	dropped.on_dropped(Vector3.ZERO)
	thrown.on_thrown(a, Vector3(0, -2, 0))
	await _step()
	_check(dropped.get_collision_mask_value(2) and thrown.get_collision_mask_value(2), "rearm clear releases immediately")
	await _step(2 * HZ)
	print("[EDGE] %s deck drop y=%.3f platform throw y=%.3f" % [dropped.weapon_kind, dropped.global_position.y, thrown.global_position.y])
	_check(absf(dropped.global_position.y) < 0.25, "ordinary deck drop " + dropped.weapon_kind)
	_check(absf(thrown.global_position.y - MID) < 0.25, "ordinary platform throw " + thrown.weapon_kind)
	dropped.queue_free()
	thrown.queue_free()
	await _step()


func _reversal() -> void:
	await _place(-3.0, 8.0)
	p.move = Vector2.RIGHT
	await _step(HZ)
	var start := a.get_focus_position().x
	var speed := a.get_linear_velocity().x
	var overshoot := 0.0
	var turnaround := -1
	p.move = Vector2.LEFT
	for i in range(1, HZ + 1):
		await _step()
		overshoot = maxf(overshoot, a.get_focus_position().x - start)
		if turnaround < 0 and a.get_linear_velocity().x < 0:
			turnaround = i
	print("[EDGE] reversal v=%.3f to %.3f, zero at %d ticks, overshoot %.3f m" % [speed, a.get_linear_velocity().x, turnaround, overshoot])
	_check(speed > 3 and a.get_linear_velocity().x < -3 and a.facing < 0, "full-speed reverse")
	_check(turnaround in range(1, 49) and overshoot < 1.5, "reverse within 0.4 s")


func _late_jump() -> void:
	await _place(-5.0, 5.0, MID)
	p.move = Vector2.RIGHT
	q.move = Vector2.LEFT
	for i in HZ:
		await _step()
		if not a.is_grounded():
			break
	_check(not a.is_grounded(), "leave platform edge")
	await _step(4)
	p.jump_pressed = true
	await _step(10)
	var vy := a.get_linear_velocity().y
	p.clear()
	q.clear()
	print("[EDGE] jump 4 ticks past edge vy=%.3f" % vy)
	_check(vy > 3, "coyote jump")
	await _step(3 * HZ)
	_check(_standing(b, 0), "walk off opposite edge onto deck")
	_check(_standing(a, 5.0) or _standing(a, 0), "recover from late jump")


func _wall_pressure() -> void:
	await _place(9.5, -8.0)
	p.move = Vector2.RIGHT
	await _step(2 * HZ)
	var x := a.get_focus_position().x
	p.move = Vector2.LEFT
	await _step(HZ)
	print("[EDGE] wall x=%.3f retreat=%.3f" % [x, x - a.get_focus_position().x])
	_check(x > 10.6 and x < 11.5 and x - a.get_focus_position().x > 2.0 and _standing(a, 0), "wall contains and releases")


func _rear_attack(kick: bool, behind_attacker: bool) -> void:
	# Both spawn on the left, so both face right. One orientation tests
	# a guard facing away from contact, the other a target behind the attack.
	await _place(-2.0, -2.72 if behind_attacker else -1.28)
	q.block_held = not behind_attacker
	await _step(12)
	_check((b.state == RagdollFighter.FighterState.BLOCKING) == q.block_held and b.facing > 0 and a.facing > 0, "rear attack setup")
	p.kick_pressed = kick
	p.punch_pressed = not kick
	await _step(60)
	print("[EDGE] kick=%s target behind attacker=%s loss=%.2f" % [kick, behind_attacker, 100 - b.health])
	_check(b.health == 100 if behind_attacker else b.health < 100, "rear target or rear guard")
