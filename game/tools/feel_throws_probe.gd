extends SceneTree
## Print the airborne state of a voluntary jump and a thrown fighter, every
## 60 Hz frame. ./play.sh --headless --fixed-fps 120 --script res://tools/feel_throws_probe.gd -- <case>
## Cases: jump_steer, jump_reverse, toss_still, toss_steer, toss_tech (mashing jump), lateral_still, lateral_tech.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")

var step := 2
var lab: Node3D
var a: Fighter
var b: Fighter
var cues: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	var case: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "jump_steer"
	await physics_frame
	if case.begins_with("jump"):
		await _jump(case)
	else:
		await _throw(case)
	quit(0)


func _wait(ticks: int) -> void:
	for i in ticks * step:
		await physics_frame


func _lab() -> void:
	lab = Node3D.new()
	root.add_child(lab)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(90, 1, 5)
	body.position = Vector3.DOWN * .5
	body.add_child(shape)
	lab.add_child(body)


func _row(f: int, who: Fighter) -> void:
	var v := who._velocity()
	var torso := who.bodies.Torso.rotation_degrees.z
	var feet := (who.bodies.ShinL.global_position + who.bodies.ShinR.global_position) * .5
	var spread := (who.bodies.LowerArmL.global_position - who.bodies.ShinR.global_position).length()
	print("%3d x=%6.2f y=%5.2f vx=%6.2f vy=%6.2f torso=%7.1f head-feet=%5.2f spread=%4.2f kd=%d gr=%d air=%s auth=%.2f lean=%.1f %s" % [
		f, who.pelvis.global_position.x, who.pelvis.global_position.y, v.x, v.y, torso,
		who.bodies.Head.global_position.y - feet.y, spread, int(who.knocked_down), int(who.grounded),
		who.air_control_state() if who.has_method("air_control_state") else "-",
		who.air_steer_authority() if who.has_method("air_steer_authority") else -1.0,
		who.air_lean_degrees() if who.has_method("air_lean_degrees") else 0.0, cues])
	cues.clear()


func _jump(case: String) -> void:
	_lab()
	a = Fighter.new()
	lab.add_child(a)
	a.combat_cue.connect(func(id, _p): cues.append(id))
	await _wait(40)
	if case == "jump_reverse":
		a.set_move(1, true)
		await _wait(20)
	a.press(&"jump")
	for f in 80:
		if case == "jump_steer" and f == 8:
			a.set_move(1)
		if case == "jump_reverse" and f == 10:
			a.set_move(-1, true)
		await _wait(1)
		_row(f, a)


func _throw(case: String) -> void:
	_lab()
	a = Fighter.new()
	b = Fighter.new()
	b.facing = -1
	b.position.x = .86
	lab.add_child(a)
	lab.add_child(b)
	b.combat_cue.connect(func(id, _p): cues.append(id))
	await _wait(30)
	a.press(&"grab")
	await _wait(60)
	var aim := Vector2(0, 1) if case.begins_with("toss") else Vector2(1, .38)
	a.press(&"throw", aim)
	await _wait(18)
	if case.ends_with("steer") or case.ends_with("tech"):
		b.set_move(-1)
	for f in 160:
		# A masher taps jump every six frames from release.
		if case.ends_with("tech") and f % 6 == 0:
			b.press(&"jump")
		await _wait(1)
		_row(f, b)
