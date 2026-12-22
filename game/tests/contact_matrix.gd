extends SceneTree
## godot --headless --path game --fixed-fps 120 --script res://tests/contact_matrix.gd
## Real ragdolls and active attack frames. No AI, random drops or presentation timing.

const DT := 1.0 / 120.0
const GAP_LIMIT := 0.20 # Same allowance as movement_probe, measured on the attacking limb.
var a := RagdollFighter.new()
var b := RagdollFighter.new()
var c := RagdollFighter.new()
var p := InputIntent.new()
var q := InputIntent.new()
var checks := 0
var failures := 0
var hits := [0, 0, 0]
var blocks := 0
var frame := 0
var contact_tick := -1
var largest_gap := 0.0
var case_name := ""


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_dt: float) -> bool:
	if Engine.get_physics_frames() < 120 * 90:
		return false
	printerr("[CONTACT] timeout ", case_name)
	quit(2)
	return true


func _run() -> void:
	seed(204)
	root.add_child(preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate())
	for i in 3:
		var fighter: RagdollFighter = [a, b, c][i]
		fighter.setup(i, Color.WHITE, Vector3(i * 3, 1.3, 0))
		root.add_child(fighter)
		fighter.damaged.connect(_record_hit)
		fighter.sfx_event.connect(_record_sound)
	await physics_frame
	for kick in [false, true]:
		await _strike("close", kick, 0.45)
		await _strike("guard", kick, 0.80)
		await _strike("late guard", kick, 0.80)
		await _strike("approach", kick, 1.60)
		await _strike("retreat", kick, 1.20)
		await _strike("diagonal", kick, 0.70)
		await _strike("diagonal miss", kick, 1.90)
		await _strike("two victims", kick, 0.75)
	await _counter()
	await _interruption()
	await _overhead_crossing()
	for blocked in [true, false]:
		a._show_contact(a.get_focus_position(), blocked)
		_check(is_equal_approx(a._contact_cue.scale.x, 0.14), "initial contact radius")
		_check(a._contact_cue.mesh.rings == (24 if blocked else 4), "distinct block and hit shapes")
		await _step(16)
		_check(not a._contact_cue.visible, "short impact lifetime")
	print("[CONTACT] %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[CONTACT] FAIL ", case_name, " ", label)


func _step(count := 1) -> void:
	for i in count:
		frame += 1
		a.apply_intent(p, DT)
		b.apply_intent(q, DT)
		p.reset_edge_flags()
		q.reset_edge_flags()
		await physics_frame


func _place(distance: float, twin := false) -> void:
	p.clear()
	q.clear()
	a.reset_for_match(Vector3(-distance * 0.5, 1.3, 0))
	b.reset_for_match(Vector3(distance * 0.5, 1.3, 0))
	# Superimpose two independent targets to exercise per-victim contact
	# deduplication in one query without a pileup separating the fixture.
	c.reset_for_match(Vector3(distance * 0.5 if twin else 8.8, 1.3, 0))
	if twin:
		for first in b.get_ragdoll_bodies():
			for second in c.get_ragdoll_bodies():
				first.add_collision_exception_with(second)
	await _step(190)
	_check(a.is_grounded() and b.is_grounded() and c.is_grounded(), "settled")
	hits.fill(0)
	blocks = 0
	frame = -1
	contact_tick = -1
	largest_gap = 0.0


func _strike(kind: String, kick: bool, distance: float) -> void:
	case_name = ("%s " % ("kick" if kick else "punch")) + kind
	var twin := kind == "two victims"
	await _place(distance, twin)
	if kind == "guard":
		q.block_held = true
	if kind == "approach":
		q.move = Vector2.LEFT
	if kind == "retreat":
		q.move = Vector2.RIGHT
	await _step(14)
	if kind == "guard":
		_check(b._block_shield.visible and b._block_shield.global_position.x < b.get_focus_position().x, "guard visible before strike")
	var start := b.get_focus_position().x - a.get_focus_position().x
	var before := a.chi
	frame = -1
	p.kick_pressed = kick
	p.punch_pressed = not kick
	if kind.begins_with("diagonal"):
		p.move = Vector2(1, 1).normalized()
	await _step(6)
	p.clear()
	_check(hits[1] == 0 and blocks == 0, "no impact in windup")
	if kind == "late guard":
		q.block_held = true
	await _step(48)
	var gain := a.chi - before
	print("[CONTACT] %s separation=%.3f hits=%s blocks=%d tick=%d limb gap=%.3f gain=%.2f" % [
		case_name, start, hits, blocks, contact_tick, largest_gap, gain])
	var guarded := kind in ["guard", "late guard"]
	var miss := kind in ["retreat", "diagonal miss"]
	var expected := 0 if guarded or miss else 1
	_check(hits == [0, expected, int(twin)], "damage count per victim")
	_check(blocks == int(guarded), "guard count")
	_check(is_equal_approx(gain, 0.18 * (expected + int(twin))), "grounded Chi award")
	_check(largest_gap <= GAP_LIMIT, "damage beyond reach")
	_check(contact_tick == -1 if miss else contact_tick in range(10, 25), "active timing")
	_check(a.state != RagdollFighter.FighterState.ATTACKING, "recovered")
	if twin:
		for first in b.get_ragdoll_bodies():
			for second in c.get_ragdoll_bodies():
				first.remove_collision_exception_with(second)


func _counter() -> void:
	case_name = "guard then counter"
	await _place(0.7)
	q.block_held = true
	await _step(10)
	p.punch_pressed = true
	await _step(16)
	q.block_held = false
	q.punch_pressed = true
	await _step(45)
	print("[CONTACT] counter hits=%s blocks=%d meters=(%.2f, %.2f)" % [hits, blocks, a.chi, b.chi])
	_check(blocks == 1 and hits == [1, 0, 0], "counter lands once")
	_check(is_equal_approx(a.chi, 1.0) and b.chi > 1, "counter alone earns Chi")


func _interruption() -> void:
	case_name = "knockdown during windup"
	await _place(0.65)
	p.kick_pressed = true
	await _step(5)
	a.receive_hit(18, Vector3(-4, 6, 0), b, true)
	_check(a.is_stunned(), "entered stun")
	await _step(230)
	_check(hits == [1, 0, 0], "interrupted kick never activates")
	_check(a.is_grounded() and not a.is_stunned(), "upright recovery")
	a.reset_for_match(Vector3(-2, 1.3, 0))
	_check(a.health == 100 and a.chi == 1 and a.airborne_juggle_count == 0, "respawn clears damage and juggle")
	await _step(190)
	p.punch_pressed = true
	await _step()
	_check(a._attack_name == "Punch", "first input after reset starts a new combo")


func _overhead_crossing() -> void:
	case_name = "moving overhead crossing"
	await _place(2.0)
	q.move = Vector2.LEFT
	q.jump_pressed = true
	q.jump_held = true
	await _step(58)
	p.kick_pressed = true
	p.move = Vector2(1, 1).normalized()
	var side := b.get_focus_position().x - a.get_focus_position().x
	var min_height := INF
	for i in 32:
		if absf(b.get_focus_position().x - a.get_focus_position().x) < 0.5:
			min_height = minf(min_height, b.get_focus_position().y - a.get_focus_position().y)
		await _step()
		p.clear()
	var end := b.get_focus_position().x - a.get_focus_position().x
	print("[CONTACT] overhead crossing dx=%.3f to %.3f, height=%.3f hits=%s" % [side, end, min_height, hits])
	_check(side > 0 and end < 0 and is_finite(min_height) and min_height > 2.0, "passes over the attack")
	_check(hits == [0, 0, 0] and a.chi == 1.0, "no hit or meter across vertical gap")


func _record_sound(event: String, _pos: Vector3) -> void:
	if event == "block":
		blocks += 1
		contact_tick = frame


func _record_hit(victim: RagdollFighter, _damage: float, attacker: Node) -> void:
	hits[victim.player_id] += 1
	contact_tick = frame
	if attacker != a:
		return
	# Independently measure collider separation at the damage callback.
	# A capsule is a line segment thickened by its end radius.
	var limb := a._lower_leg_r if a._attack_is_kick else a._lower_arm_r
	var origin := limb.get_child(0) as CollisionShape3D
	var reach := _half_axis(origin)
	var best := INF
	for body in victim.get_ragdoll_bodies():
		var target := body.get_child(0) as CollisionShape3D
		var axis := _half_axis(target)
		var closest := Geometry3D.get_closest_points_between_segments(
			origin.global_position - reach, origin.global_position + reach,
			target.global_position - axis, target.global_position + axis)
		var gap: float = closest[0].distance_to(closest[1]) - origin.shape.radius - target.shape.radius
		best = minf(best, gap)
	largest_gap = maxf(largest_gap, best)


func _half_axis(collider: CollisionShape3D) -> Vector3:
	var shape := collider.shape as CapsuleShape3D
	if shape == null:
		return Vector3.ZERO
	return collider.global_basis.y * (shape.height * 0.5 - shape.radius)
