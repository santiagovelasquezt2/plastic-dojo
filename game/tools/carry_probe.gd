extends SceneTree
## Carry telemetry (lane body-hybrid-v1): grab, walk while carrying, report hand-to-anchor
## gaps, carrier speed, captive head/belt layout. GR-1/GR-2 check.
##   ./play.sh --headless --fixed-fps 120 --script res://tools/carry_probe.gd
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var lab: Node3D
var a: Fighter
var b: Fighter

func _initialize() -> void:
	_run.call_deferred()

func _tip(f: Fighter, left: bool) -> Vector3:
	var n: RigidBody3D = f.bodies.LowerArmL if left else f.bodies.LowerArmR
	return n.to_global(Vector3.DOWN * 37 * f.PX)

func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	var step := hz / 60
	seed(618)
	await physics_frame
	var side := 1
	lab = Node3D.new()
	root.add_child(lab)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(90, 1, 5)
	floor_body.position = Vector3.DOWN * .5
	floor_body.add_child(shape)
	lab.add_child(floor_body)
	a = Fighter.new(); b = Fighter.new()
	a.facing = side; b.facing = -side
	b.position.x = .86 * side
	lab.add_child(a); lab.add_child(b)
	for i in 30 * step: await physics_frame
	a.press(&"grab", Vector2(side, 0))
	var x0 := 0.0
	var worst := 0.0
	var hold_mode := OS.get_cmdline_user_args().has('--hold')
	var sweep_mode := OS.get_cmdline_user_args().has('--sweep')
	var jump_mode := OS.get_cmdline_user_args().has("--jump")
	for i in 290 * step:
		if i == 60 * step and not hold_mode:
			a.set_move(side)
			x0 = a.pelvis.global_position.x
		if jump_mode and i == 90 * step:
			a.press(&"jump")
		if jump_mode and i == 98 * step:
			a.set_move(0)
		if hold_mode:
			if i == 65 * step: a.set_move(side)
			if i == 90 * step: a.press(&"jump")
			if i == 98 * step: a.set_move(0)
		var kick_at := 190 if hold_mode else 120
		if sweep_mode and i == kick_at * step:
			a.set_move(0)
			a.press(&"kick")
		if sweep_mode and i >= kick_at * step and i % (3 * step) == 0 and i < (kick_at + 80) * step:
			print("[SWEEP] t=%d clr=%.2f headY=%.2f swing=%.1f pins=%d clk=%.0f" % [i / step - kick_at, minf(b.pelvis.global_position.y, b.bodies.Head.global_position.y) - a.bodies.Head.global_position.y, b.bodies.Head.global_position.y, a._held_swing, a._carry_pins.size(), a._grab_clock])
		if i == 200 * step and not jump_mode:
			a.set_move(0)
		await physics_frame
		if i % (10 * step) == 0 and a.carrying:
			var head := b.bodies.Head.global_position
			var belt := b.pelvis.global_position
			var hl := _tip(a, true); var hr := _tip(a, false)
			var dh := minf(hl.distance_to(head), hr.distance_to(head))
			var db := minf(hl.distance_to(belt), hr.distance_to(belt))
			print("[CARRY] y=%.2f gr=%s t=%3d carr_x=%.2f vx=%.2f head-hand=%.2f belt-hand=%.2f axis=%s clr=%.2f" % [a.pelvis.global_position.y, a.grounded, i / step, a.pelvis.global_position.x, a.pelvis.linear_velocity.x * side, dh, db, (head - belt), minf(b.pelvis.global_position.y, head.y) - a.bodies.Head.global_position.y])
	var dt := (200 - 60) / 60.0
	print("[CARRY] avg speed m/s=%.2f carrying=%s" % [(a.pelvis.global_position.x - x0) * side / dt, a.carrying != null])
	quit()
