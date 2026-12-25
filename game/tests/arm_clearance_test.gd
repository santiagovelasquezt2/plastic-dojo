extends SceneTree
## An arm folded into the trunk ends up in front of it, judged against the
## costume's real chest meshes rather than the pass's own trunk shape.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Clearance := preload("res://scripts/matches/arm_clearance.gd")
var checks := 0
var failures := 0
var hz := 60
var fighter: ActiveRagdollFighter
var rig: Node3D
var torso: Node3D
var pass_: Clearance


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[ARM_CLEARANCE] FAIL %d Hz %s" % [hz, what])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for i in hz:
		await physics_frame
	arena.set_physics_process(false)
	for index in arena.fighters.size():
		fighter = arena.fighters[index]
		fighter.set_physics_process(false)
		fighter.knocked_down = false
		fighter.action = &""
		for node: Node3D in fighter._visuals:
			if node.name == &"Torso":
				torso = node
				rig = node.get_parent().get_parent()
		for facing in [-1, 1]:
			_folded(facing)
		_free_arm()
		_smooth()
		_behind(60)
		_behind(90)
		_turns_from_behind()
		_striking_arm()
		_lets_go()
		_swings_away()
	if &"clearance" in arena._stances[0]:
		_through_the_match(arena)
	arena.queue_free()
	await process_frame
	if failures == 0:
		print("[ARM_CLEARANCE] PASS %d checks at %d Hz" % [checks, hz])
	quit(1 if failures else 0)


# Upper arm and forearm angles in the trunk's plane. 0 hangs down.
func _pose(side: String, facing: int, upper: float, forearm: float, back := 0.0) -> void:
	fighter.facing = facing
	torso.global_basis = Basis(Vector3.UP, deg_to_rad(32 * facing))
	var mirror := -1 if side == "L" else 1
	var lean := Basis(Vector3.RIGHT, deg_to_rad(back))
	var arm := torso.get_node("UpperArm" + side) as Node3D
	arm.global_basis = torso.global_basis * lean * Basis(Vector3.BACK, deg_to_rad(upper * mirror))
	_lower(side).global_basis = torso.global_basis * lean * Basis(Vector3.BACK, deg_to_rad(forearm * mirror))


func _lower(side: String) -> Node3D:
	return torso.get_node("UpperArm%s/LowerArm%s" % [side, side]) as Node3D


func _hand(side: String) -> Node3D:
	return _lower(side).get_node("Hand" + side) as Node3D


func _step() -> void:
	pass_.apply(rig, fighter, 1.0 / hz)


# Is any chest shell between this point and the camera?
func _covered(point: Vector3) -> bool:
	for shell in torso.get_children():
		if shell is MeshInstance3D and shell.visible and shell.mesh:
			var to_shell: Transform3D = shell.global_transform.affine_inverse()
			var hit: Dictionary = shell.mesh.generate_triangle_mesh().intersect_ray(to_shell * point,
				(to_shell.basis * Vector3.BACK).normalized())
			if not hit.is_empty():
				return true
	return false


func _fist(side: String) -> Vector3:
	return _hand(side).to_global(Vector3(0, -.13, .015))


func _folded(facing: int) -> void:
	var buried := 0
	for forearm in [60, 80, 100, 120]:
		pass_ = Clearance.new()
		var label := "%s facing %d forearm %d" % [fighter.name, facing, forearm]
		var before := {}
		for i in hz / 2:
			for side in ["L", "R"]:
				_pose(side, facing, 0, forearm)
				before[side] = [_lower(side).global_position.distance_to(_lower(side).get_parent().global_position),
					_hand(side).global_position.distance_to(_lower(side).global_position), _covered(_fist(side))]
			_step()
		for side in ["L", "R"]:
			if not before[side][2]:
				continue
			buried += 1
			_check(not _covered(_fist(side)) and not _covered(_hand(side).global_position) \
				and not _covered(_lower(side).global_position.lerp(_hand(side).global_position, .6)), "%s %s fist, wrist and forearm are in front of the chest" % [label, side])
			var line := _hand(side).global_position - _lower(side).global_position
			var shown := Vector2(line.x, line.y).length() / line.length()
			# The far shoulder starts behind the chest, so that forearm has to point more toward the camera.
			var far: bool = (side == "L") == (facing > 0)
			_check(shown > (.4 if far else .6), "%s %s forearm lies across the body, %.2f of it shows" % [label, side, shown])
			var bones := [_lower(side).global_position.distance_to(_lower(side).get_parent().global_position),
				_hand(side).global_position.distance_to(_lower(side).global_position)]
			_check(absf(bones[0] - before[side][0]) < .001 and absf(bones[1] - before[side][1]) < .001, "%s %s bones keep their length" % [label, side])
		_check(_fist("L").distance_to(_fist("R")) > .13, "%s fists do not share a place, %.3f m apart" % [label, _fist("L").distance_to(_fist("R"))])
	_check(buried >= 4, "%s facing %d: %d of 8 poses start inside the chest" % [fighter.name, facing, buried])


func _free_arm() -> void:
	pass_ = Clearance.new()
	for i in 10:
		for side in ["L", "R"]:
			_pose(side, 1, -90, -90)
		var before := _hand("L").global_position
		_step()
		_check(before.is_equal_approx(_hand("L").global_position), "%s an arm held out is left alone" % fighter.name)


func _smooth() -> void:
	# A slow sweep through the whole circle, then a hand trembling at every angle.
	for upper: int in [-120, -80, -40, 0, 40]:
		pass_ = Clearance.new()
		var last := Vector3.ZERO
		var worst := 0.0
		for i in 4 * hz:
			_pose("L", 1, upper, -180 + 360.0 * i / (4 * hz))
			var bare := _hand("L").global_position
			_step()
			var added := _hand("L").global_position - bare
			if i > 0:
				worst = maxf(worst, added.distance_to(last))
			last = added
		_check(worst < 2.4 / hz, "%s slow sweep at %d adds at most %.3f m in a tick" % [fighter.name, upper, worst])
	for upper: int in [-120, -80, -40, 0, 40]:
		for edge in range(-180, 180, 12 if upper else 4):
			_trembles(upper, edge)


func _trembles(upper: int, edge: int) -> void:
	var last := Vector3.ZERO
	pass_ = Clearance.new()
	var shake := 0.0
	for i in hz / 2:
		_pose("L", 1, upper, edge + (.3 if i % 2 else -.3))
		var bare := _hand("L").global_position
		_step()
		var added := _hand("L").global_position - bare
		if i > hz / 4:
			shake = maxf(shake, added.distance_to(last))
		last = added
	_check(shake < .3 / hz, "%s trembling at %d, %d deg adds %.3f m a tick" % [fighter.name, upper, edge, shake])


# An arm carried behind the back stays there while it swings through.
func _behind(forearm: float) -> void:
	pass_ = Clearance.new()
	var ahead := -1.0
	for i in hz:
		_pose("L", 1, 40, forearm, lerpf(75, 35, minf(1, 2.0 * i / hz)))
		if i == 0:
			var start := (_fist("L") - torso.global_position) * torso.global_basis.orthonormalized()
			_check(start.z < -.1, "%s starts behind the back, z %.3f" % [fighter.name, start.z])
		var bare := _hand("L").global_position
		_step()
		ahead = maxf(ahead, _hand("L").global_position.z - bare.z)
	_check(ahead < .01, "%s arm behind the back at %d deg is not pulled through, moved %.3f forward" % [fighter.name, forearm, ahead])


# An arm carried behind the back comes round to the front when the body turns.
func _turns_from_behind() -> void:
	pass_ = Clearance.new()
	var was := fighter.facing
	for i in hz:
		var turned := i >= hz / 2
		var folded := clampf((i - hz / 2) / (hz * .1), 0, 1) # The arm lags the body.
		fighter.facing = -1 if turned else 1
		_pose("L", fighter.facing, lerpf(40, 0, folded), lerpf(60, 90, folded), lerpf(35, 0, folded))
		_step()
	fighter.facing = was
	_check(not _covered(_fist("L")) and not _covered(_hand("L").global_position), "%s arm comes to the front after a turn" % fighter.name)


# A lifted fist gives way to an arm the pass leaves alone, not the other way round.
func _striking_arm() -> void:
	pass_ = Clearance.new()
	for i in hz / 2:
		_pose("L", 1, 0, 90)
		_pose("R", 1, 95, 95)
		var bare := _hand("R").global_position
		_step()
		if absf(pass_._lift.R) < .001:
			_check(bare.distance_to(_hand("R").global_position) < .002, "%s striking arm is not pushed aside" % fighter.name)


# A knockdown releases the arm smoothly and completely.
func _lets_go() -> void:
	pass_ = Clearance.new()
	var gap := 0.0
	var worst := 0.0
	var last := Vector3.ZERO
	for i in hz:
		fighter.knocked_down = i >= hz / 2
		_pose("L", 1, 0, 90)
		var bare := _hand("L").global_position
		_step()
		var added := _hand("L").global_position - bare
		var now := added.length()
		if i == hz / 2 - 1:
			_check(now > .08, "%s lifted before the knockdown, %.3f" % [fighter.name, now])
		if i > 0:
			worst = maxf(worst, added.distance_to(last))
		last = added
		gap = now
	fighter.knocked_down = false
	_check(gap < .005 and worst < 6.0 / hz, "%s lets go in steps of at most %.3f, %.3f left" % [fighter.name, worst, gap])


# A fist thrown up beside the head must not keep the chest's lift, or it comes out through the hat.
func _swings_away() -> void:
	var hats: Array[MeshInstance3D] = []
	for node in rig.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and ("Hat" in node.name or "Brim" in node.name):
			hats.append(node)
	for upper in [-110, -130, -150]:
		pass_ = Clearance.new()
		var most := 0.0
		for i in hz:
			var up := clampf((i - hz / 2) / (hz * .15), 0, 1)
			_pose("L", 1, lerpf(0, upper, up), lerpf(90, -185, up))
			var hidden := _hidden(hats)
			var bare := _hand("L").global_position
			_step()
			if up >= 1:
				most = maxf(most, _hand("L").global_position.distance_to(bare))
			if hidden:
				_check(_hidden(hats), "%s raised fist stays inside the hat, tick %d of %d deg" % [fighter.name, i - hz / 2, upper])
		_check(most < .02, "%s raised fist keeps %.3f m of the chest's lift" % [fighter.name, most])


# Are the fist's near points behind the hat, seen from the camera?
func _hidden(hats: Array[MeshInstance3D]) -> bool:
	for offset: Vector3 in [Vector3.ZERO, Vector3.LEFT * .04, Vector3.RIGHT * .04, Vector3.UP * .04]:
		var point := _fist("L") + offset + Vector3.BACK * .06
		var behind := false
		for hat in hats:
			var to_hat := hat.global_transform.affine_inverse()
			if not hat.mesh.generate_triangle_mesh().intersect_ray(to_hat * point, (to_hat.basis * Vector3.BACK).normalized()).is_empty():
				behind = true
		if not behind:
			return false
	return true


func _through_the_match(arena: Node) -> void:
	fighter = arena.fighters[0]
	arena._stances[0].clearance = Clearance.new()
	arena._stances[0]._weight = 0.0
	pass_ = arena._stances[0].clearance
	for i in hz / 2:
		fighter._sync_visuals()
		arena._update_player(0, 1.0 / hz)
	_check(pass_._facing != 0, "the match runs the pass")
