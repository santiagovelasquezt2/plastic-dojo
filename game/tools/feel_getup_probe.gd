extends SceneTree
## Per-tick knockdown/get-up trace for tuning against docs/feel/getup_feel.md.
## Usage: ./play.sh --headless --fixed-fps 60 --script res://tools/feel_getup_probe.gd -- [scenario]
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const SCENARIOS := ["plain", "ceramic", "sweep_prone", "staff", "launch", "hazard_back"]
var p1: Fighter
var p2: Fighter
var step := 1
var rings: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _knee(f: Fighter, side: String) -> float:
	var thigh: RigidBody3D = f.bodies["Thigh" + side]
	var shin: RigidBody3D = f.bodies["Shin" + side]
	return absf(rad_to_deg(angle_difference(thigh.rotation.z, shin.rotation.z)))


func _hip(f: Fighter, side: String) -> float:
	var thigh: RigidBody3D = f.bodies["Thigh" + side]
	return rad_to_deg(angle_difference(f.pelvis.rotation.z, thigh.rotation.z)) * f.facing


func _arm(f: Fighter, side_name: String) -> float:
	var arm: RigidBody3D = f.bodies["UpperArm" + side_name]
	return rad_to_deg(angle_difference(f.bodies.Torso.rotation.z, arm.rotation.z)) * f.facing


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	step = hz / 60
	var args := OS.get_cmdline_user_args()
	var list: Array = args if not args.is_empty() else SCENARIOS
	for s in list:
		await _scenario(s, 1)
	quit()


func _scenario(name: String, side: int) -> void:
	var lab := Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40, 1, 3)
	floor_body.position.y = -.5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	p1 = Fighter.new()
	p1.facing = side
	p1.position.x = -4 * side
	lab.add_child(p1)
	p2 = Fighter.new()
	p2.facing = -side
	lab.add_child(p2)
	for i in 30 * step:
		await physics_frame
	rings.clear()
	p2.combat_cue.connect(func(kind, _at):
		if kind == &"recovery_ring":
			rings.append(_t))
	match name:
		"plain":
			p2.receive_hit(p2, 10, Vector3(5.5 * side, 3.0, 0), false)
		"hazard_back":
			p2.receive_hit(p2, 10, Vector3(-5.5 * side, 3.0, 0), false)
		"ceramic":
			p2.receive_hit(p1, 10, Vector3(4.08 * side, 3.96, 0), false, true)
		"sweep_prone":
			p2.receive_hit(p1, 10, Vector3(5.95 * side, 2.45, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN)
		"staff":
			p2.receive_hit(p1, 10, Vector3(8.66 * side, 0, 0), false, false, Fighter.HitTier.SWEEP_KNOCKDOWN)
		"launch":
			p2.receive_hit(p1, 12, Vector3(3 * side, 6.2, 0) * Fighter.H, true, false, Fighter.HitTier.LAUNCH)
	print("== ", name)
	var free_at := -1.0
	for i in 140 * step:
		_t = (i + 1.0) / step
		await physics_frame
		if i % step != 0:
			continue
		var clip: StringName = p2._motion.clip if p2._motion else &""
		var pitch := p2.bodies.Torso.rotation_degrees.z * side
		var y := p2.pelvis.global_position.y - p2._ground_y
		print("%5.1f %-15s %5.1f kd=%d hs=%d g=%d y=%.2f pitch=%6.1f kneeL=%5.1f kneeR=%5.1f hipL=%6.1f hipR=%6.1f x=%.2f vx=%.2f tgt=%6.1f uaL=%6.1f uaR=%6.1f" % [
			_t, clip, p2._motion.tick if p2._motion else -1, int(p2.knocked_down), int(p2.in_hitstun()), int(p2.grounded), y, pitch,
			_knee(p2, "L"), _knee(p2, "R"), _hip(p2, "L"), _hip(p2, "R"), p2.pelvis.global_position.x, p2._velocity().x,
			rad_to_deg(p2._last_angles[1]) * side if p2._last_angles.size() > 1 else 0.0,
			_arm(p2, "L"), _arm(p2, "R")])
		if free_at < 0 and not p2.in_hitstun() and i > 2:
			free_at = _t
	print("rings=", rings, " control=", free_at)
	lab.free()
	await physics_frame


var _t := 0.0
