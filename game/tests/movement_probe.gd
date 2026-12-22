extends SceneTree
## Run after import with --headless --fixed-fps 120 --script res://tests/movement_probe.gd.
## Feed real fighters through MatchManager. No controller, AI or random prop drops.

const ARENA := preload("res://scenes/arena/lantern_cliff_courtyard.tscn")
const HZ := 120
const REACH_MARGIN_M := 0.20 # Allow one head radius beyond physical contact.


class InputTape:
	extends Node

	var p1 := InputIntent.new()
	var p2 := InputIntent.new()

	func get_intent(slot: int) -> InputIntent:
		return p1 if slot == 0 else p2


var tape := InputTape.new()
var manager := MatchManager.new()
var player: RagdollFighter
var target: RagdollFighter
var failures := 0
var checks := 0
var hits := 0
var blocks := 0
var knockouts: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_dt: float) -> bool:
	if Engine.get_physics_frames() > HZ * 90:
		printerr("[MOVE] FAIL probe timed out")
		quit(2)
		return true
	return false


func _run() -> void:
	seed(1)
	root.add_child(ARENA.instantiate())
	var entities := Node3D.new()
	root.add_child(entities)
	root.add_child(tape)
	root.add_child(manager)
	manager.configure(entities, null, null, tape)
	manager.start_match("sandbox", 2)
	manager._drop_timer = INF
	player = manager.fighters[0] as RagdollFighter
	target = manager.fighters[1] as RagdollFighter
	target.is_ai = false
	target.damaged.connect(func(_f, _hp, _attacker): hits += 1)
	target.sfx_event.connect(func(event, _position):
		if event == "block":
			blocks += 1
	)
	player.ko_occurred.connect(func(_f, _attacker, cause): knockouts.append(cause))
	_check(Engine.physics_ticks_per_second == HZ, "120 Hz physics")
	await physics_frame
	await _walk_and_stop()
	await _jump()
	await _platform(-5.8)
	await _platform(5.8)
	for kind in ["punch", "kick"]:
		await _strike(kind, 0.8, false)
		await _strike(kind, 0.8, true)
		await _strike(kind, 1.6, false)
		await _strike(kind, 2.4, false)
	await _recovery()
	await _ring_out()
	print("[MOVE] %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[MOVE] FAIL %s" % label)


func _wait_ticks(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _place(x: float, target_x: float = 9.5) -> void:
	tape.p1.clear()
	tape.p2.clear()
	player.reset_for_match(Vector3(x, 1.3, 0.0))
	target.reset_for_match(Vector3(target_x, 1.3, 0.0))
	await _wait_ticks(2 * HZ) # Let both fighters land and exhaust spawn protection.
	_check(player.is_grounded() and target.is_grounded(), "settled at %.1f, %.1f" % [x, target_x])


func _walk_and_stop() -> void:
	await _place(-3.0)
	var start := player.get_focus_position()
	await _wait_ticks(HZ)
	var idle_drift := player.get_focus_position().distance_to(start)
	_check(idle_drift < 0.10, "idle drift under 0.10 m in one second")
	tape.p1.move = Vector2.RIGHT
	await _wait_ticks(HZ)
	var release := player.get_focus_position().x
	var speed := player.get_linear_velocity().x
	tape.p1.clear()
	await _wait_ticks(HZ)
	var stop := player.get_focus_position().x - release
	print("[MOVE] idle=%.4f m, run=%.3f m, final speed=%.3f m/s, coast=%.3f m" % [
		idle_drift, release - start.x, speed, stop])
	_check(release - start.x > 2.0 and speed > 2.0, "run right")
	_check(absf(player.get_linear_velocity().x) < 0.5 and absf(stop) < 1.5, "stop after release")


func _jump() -> void:
	await _place(0.0)
	var base := player.get_focus_position().y
	var peak := base
	var landed := -1
	var airborne := false
	tape.p1.jump_pressed = true
	for tick in range(1, 3 * HZ + 1):
		await physics_frame
		peak = maxf(peak, player.get_focus_position().y)
		if not player.is_grounded():
			airborne = true
		elif airborne and landed < 0:
			landed = tick
	print("[MOVE] tap jump rise=%.3f m, first grounded tick=%d" % [peak - base, landed])
	_check(peak - base > 1.0 and landed > 0, "take off and land")
	_check(_on_floor(base), "recover on deck after jump")


func _on_floor(torso_y: float) -> bool:
	return player.is_alive and player.is_grounded() and not player.is_stunned() \
		and absf(player.get_focus_position().y - torso_y) < 0.25


func _platform(x: float) -> void:
	await _place(x)
	var base := player.get_focus_position().y
	tape.p1.jump_pressed = true
	tape.p1.jump_held = true
	await _wait_ticks(HZ)
	tape.p1.clear()
	await _wait_ticks(HZ)
	var top := player.get_focus_position().y
	_check(_on_floor(base + 2.6), "reach platform at x=%.1f" % x)
	tape.p1.move = Vector2(0, -1) # InputIntent uses positive Y for up.
	tape.p1.jump_pressed = true
	await physics_frame
	tape.p1.clear()
	await _wait_ticks(3 * HZ - 1)
	print("[MOVE] x=%.1f, deck y=%.3f, platform y=%.3f, after drop y=%.3f, grounded=%s" % [
		x, base, top, player.get_focus_position().y, player.is_grounded()])
	_check(_on_floor(base), "drop through platform at x=%.1f and land on deck" % x)


# Bound the empty space between the two complete rigs along X. A positive gap
# rules out physical contact. Overlapping projections alone do not prove a hit.
func _edge(fighter: RagdollFighter, direction: float) -> float:
	var farthest := -INF
	for body in fighter.get_ragdoll_bodies():
		for child in body.get_children():
			if not child is CollisionShape3D or child.disabled:
				continue
			var shape: Shape3D = child.shape
			var radius: float
			if shape is CapsuleShape3D:
				var half_segment: float = shape.height * 0.5 - shape.radius
				radius = shape.radius + absf(child.global_basis.y.x) * half_segment
			elif shape is SphereShape3D:
				radius = shape.radius
			else:
				_check(false, "unexpected body collider for reach check")
				return INF
			farthest = maxf(farthest, direction * child.global_position.x + radius)
	return farthest * direction


func _strike(kind: String, distance: float, guard: bool) -> void:
	await _place(-distance * 0.5, distance * 0.5)
	hits = 0
	blocks = 0
	tape.p2.block_held = guard
	await _wait_ticks(12)
	var initial_hp := target.health
	var initial_chi := player.chi
	var gap := INF
	tape.p1.punch_pressed = kind == "punch"
	tape.p1.kick_pressed = kind == "kick"
	for i in 60:
		if hits == 0:
			gap = minf(gap, _edge(target, -1.0) - _edge(player, 1.0))
		await physics_frame
	var lost := initial_hp - target.health
	var label := "%s %.1f m guard=%s" % [kind, distance, guard]
	print("[MOVE] %s hits=%d blocks=%d lost=%.2f HP min gap before damage=%.3f m" % [
		label, hits, blocks, lost, maxf(gap, 0.0)])
	if guard:
		_check(blocks == 1 and hits == 0 and is_zero_approx(lost), label + " intercept")
	elif distance < 1.0:
		_check(hits == 1 and lost > 0.0 and player.chi > initial_chi, label + " single hit and Chi gain")
	elif distance > 2.0:
		_check(hits == 0 and is_zero_approx(lost), label + " miss")
	_check(is_finite(gap) and (lost <= 0.0 or gap <= REACH_MARGIN_M), label + " physical reach")


func _recovery() -> void:
	await _place(0.0)
	var base := player.get_focus_position().y
	player.receive_hit(18.0, Vector3(8.0, 6.0, 0.0), target, true)
	_check(player.is_stunned(), "knockdown starts stun")
	var stunned := 0
	for i in 3 * HZ:
		if player.is_stunned():
			stunned += 1
		await physics_frame
	print("[MOVE] knockdown stun=%d ticks, final y=%.3f" % [stunned, player.get_focus_position().y])
	_check(stunned > 0 and _on_floor(base), "recover upright after knockdown")


func _ring_out() -> void:
	await _place(-9.0)
	knockouts.clear()
	tape.p1.move = Vector2.LEFT
	for i in 3 * HZ:
		await physics_frame
		if not player.is_alive:
			break
	tape.p1.clear()
	_check(not player.is_alive and player.health == 0.0 and knockouts == ["ring_out"], "one ring out")
	var delay := 0
	while not player.is_alive and delay < 5 * HZ:
		await physics_frame
		delay += 1
	var spawn := player.get_focus_position()
	print("[MOVE] respawn delay=%d ticks, torso=%s, HP=%.2f, Chi=%.2f" % [delay, spawn, player.health, player.chi])
	_check(absf(delay - MatchManager.RESPAWN_DELAY_SEC * HZ) <= 2, "respawn on time")
	_check(player.is_alive and player.health == RagdollFighter.MAX_HEALTH and player.chi == ChiSystem.START_CHI, "respawn resources")
	_check(absf(spawn.x - MatchManager.SPAWN_POSITIONS[0].x) < 0.1, "respawn at P1 spawn")
	await _wait_ticks(2 * HZ)
	_check(player.is_alive and player.is_grounded() and knockouts.size() == 1, "respawn remains stable")
