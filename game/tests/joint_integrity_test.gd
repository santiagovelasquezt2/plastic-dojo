extends SceneTree
## A knocked-down fighter stays in one piece. Reference bodies never part at a
## joint (rACwTMDssIE 3792-3867, 6732-6822). Each case launches a knockdown on
## plain boxes and watches every joint, stop and limb end.

const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")
## Steady separation a player could see: more than 5 cm, in 60 Hz ticks.
const OPEN_M := 0.05
const MAX_OPEN_F60 := 15.0
const MAX_GAP_M := 0.20
const MAX_PAST_DEG := 5.0

var failures := 0
var checks := 0
var hz := 60
var arena: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[JOINT_INTEGRITY] FAIL %d Hz %s %s" % [hz, label, detail])


func _run() -> void:
	await process_frame
	for rate: int in [60, 120]:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await _case("mirrored slide", [], Vector3.ZERO, Vector3(-6, 1, 0), -1)
		await _case("mirrored wall", [Rect2(-4, 0, 1, 12)], Vector3(0, 1.5, 0), Vector3(-14, 2, 0), -1)
		await _case("floor drop", [], Vector3(0, 4, 0), Vector3(0, -10, 0))
		await _case("slide", [], Vector3.ZERO, Vector3(6, 1, 0))
		await _case("wall", [Rect2(3, 0, 1, 12)], Vector3(0, 1.5, 0), Vector3(14, 2, 0))
		await _case("inside corner", [Rect2(3, 0, 1, 12)], Vector3(1, 3, 0), Vector3(14, -14, 0))
		await _case("ledge", [Rect2(-4, 0, 4, 3)], Vector3(0, 3.6, 0), Vector3(0, -1, 0))
		await _case("ceiling", [Rect2(-6, 5, 12, 1)], Vector3(0, 0.5, 0), Vector3(0, 20, 0))
	print("[JOINT_INTEGRITY] %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(int(failures > 0))


func _fighter(at: Vector3, facing := 1) -> ActiveRagdollFighter:
	var fighter: ActiveRagdollFighter = FighterScene.instantiate()
	fighter.position = at
	fighter.facing = facing
	arena.add_child(fighter)
	return fighter


func _case(label: String, extra: Array, at: Vector3, velocity: Vector3, facing := 1) -> void:
	seed(42)
	arena = Node3D.new()
	root.add_child(arena)
	for box: Rect2 in [Rect2(-200, -1, 400, 1)] + extra:
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x, box.size.y, 6)
		collider.shape = shape
		body.add_child(collider)
		body.position = Vector3(box.get_center().x, box.get_center().y, 0)
		arena.add_child(body)
	var attacker := _fighter(Vector3(150, 0, 0))
	var f := _fighter(at, facing)
	for i in (hz if at.y <= 0 else 1):
		await physics_frame
	f.receive_hit(attacker, 1, velocity, false, false, ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN)
	var mean := Vector3.ZERO
	for part: RigidBody3D in f._parts:
		mean += part.linear_velocity * part.mass / f._mass
	for part: RigidBody3D in f._parts:
		part.linear_velocity += velocity - mean
	var worst := 0.0
	var joint := &""
	var open_ticks := 0
	var past := 0.0
	for tick in 4 * hz:
		await physics_frame
		var gap := 0.0
		for i in range(1, f._parts.size()):
			var child: RigidBody3D = f._parts[i]
			var parent: RigidBody3D = f._parts[f._parents[i]]
			var open := (child.global_transform * (f._anchors[i] - f._rest[i])).distance_to(
					parent.global_transform * (f._anchors[i] - f._rest[f._parents[i]]))
			if open > worst:
				worst = open
				joint = child.name
			gap = maxf(gap, open)
			var bend := parent.global_basis.x.signed_angle_to(child.global_basis.x, Vector3.BACK)
			# Knees fold one way only: 7.99 degrees forward, the full limit back.
			var over: float = absf(bend) - child.limit
			if child.knee:
				over = maxf(bend * f.facing - deg_to_rad(7.99), -bend * f.facing - child.limit)
			past = maxf(past, rad_to_deg(over))
		open_ticks += int(gap > OPEN_M)
	var open_f60 := open_ticks * 60.0 / hz
	print("[JOINT_INTEGRITY] %d Hz %s worst=%.3f %s open=%.1f past=%.1f" % [hz, label, worst, joint, open_f60, past])
	_check(worst < MAX_GAP_M, label + " joint gap", [joint, worst])
	_check(open_f60 <= MAX_OPEN_F60, label + " joint stays open", open_f60)
	_check(past < MAX_PAST_DEG, label + " joint stop", past)
	_check(f.grounded and not f.knocked_down, label + " stands again")
	arena.free()
