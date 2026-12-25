extends SceneTree
## A forearm folded into the trunk comes out in front of it, with its bone lengths, bodies and free arms untouched.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Clearance := preload("res://scripts/matches/arm_clearance.gd")
var checks := 0
var failures := 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[ARM_CLEARANCE] FAIL ", what)


func _run() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for i in 4:
		await physics_frame
	var fighter: ActiveRagdollFighter = arena.fighters[0]
	fighter.set_physics_process(false)
	arena.set_physics_process(false)
	var rig: Node3D
	for node: Node3D in fighter._visuals:
		if node.name == &"Pelvis":
			rig = node.get_parent()
	var torso := rig.get_node("Pelvis/Torso") as Node3D
	for facing in [-1, 1]:
		for hz in [60, 120]:
			for roll in [70, 100, 125]:
				_pose(torso, "L", -roll, facing)
				_pose(torso, "R", roll, facing)
				_fold_case(rig, torso, fighter, hz, "facing %d, %d Hz, forearm %d deg" % [facing, hz, roll])
	_pose(torso, "L", 90, 1, 90)
	_pose(torso, "R", -90, 1, -90)
	var before := _hands(torso)
	var pass_ := Clearance.new()
	for i in 20:
		pass_.apply(rig, fighter, 1 / 60.0)
	_check(before == _hands(torso), "arms held out to the side are left alone")
	arena.queue_free()
	await process_frame
	if failures == 0:
		print("[ARM_CLEARANCE] PASS %d checks" % checks)
	quit(1 if failures else 0)


# Upper arm down, forearm rolled across the body in the trunk's own plane.
func _pose(torso: Node3D, side: String, forearm: float, facing: int, upper := 0.0) -> void:
	torso.global_basis = Basis(Vector3.UP, deg_to_rad(32 * facing))
	var arm := torso.get_node("UpperArm" + side) as Node3D
	arm.global_basis = torso.global_basis * Basis(Vector3.BACK, deg_to_rad(upper))
	(arm.get_node("LowerArm" + side) as Node3D).global_basis = torso.global_basis * Basis(Vector3.BACK, deg_to_rad(forearm))


func _hands(torso: Node3D) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for side in ["L", "R"]:
		found.append((torso.get_node("UpperArm%s/LowerArm%s/Hand%s" % [side, side, side]) as Node3D).global_position)
	return found


func _fold_case(rig: Node3D, torso: Node3D, fighter: ActiveRagdollFighter, hz: int, label: String) -> void:
	var pass_ := Clearance.new()
	var arms := {}
	var bodies: Array[Transform3D] = []
	for body in fighter._parts:
		bodies.append(body.global_transform)
	var buried := 0.0
	for side: String in ["L", "R"]:
		var upper := torso.get_node("UpperArm" + side) as Node3D
		var lower := upper.get_node("LowerArm" + side) as Node3D
		arms[side] = [upper, lower, lower.get_node("Hand" + side), upper.transform, lower.transform]
		buried = maxf(buried, pass_._needed(torso, lower, arms[side][2]))
	_check(buried > .1, label + ": starts buried (%.3f m)" % buried)
	# The game restores the planar pose before every pass.
	for i in ceili(hz * .1):
		for arm: Array in arms.values():
			arm[0].transform = arm[3]
			arm[1].transform = arm[4]
		pass_.apply(rig, fighter, 1.0 / hz)
	for side: String in arms:
		var arm: Array = arms[side]
		var left: float = pass_._needed(torso, arm[1], arm[2])
		_check(left < .02, label + ", %s: clear of the trunk within 0.1 s (%.3f m left)" % [side, left])
		_check(arm[1].position.is_equal_approx(arm[4].origin) and arm[0].position.is_equal_approx(arm[3].origin)
			and arm[0].global_basis.determinant() > .98 and arm[0].global_basis.determinant() < 1.02,
			label + ", %s: bones keep their sockets and length" % side)
	var still := true
	for i in bodies.size():
		still = still and bodies[i] == fighter._parts[i].global_transform
	_check(still, label + ": physics bodies do not move")
