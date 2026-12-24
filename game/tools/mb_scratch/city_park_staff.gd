extends SceneTree
const H := 1.70
var stage: Node3D
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	Engine.physics_ticks_per_second = int(args[0])
	stage = load("res://scenes/stages/city_park.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await physics_frame
	for case in [[4.3, 4.53, 0.0], [4.3, 3.6, 0.0], [-5.2, 4.72, 0.0], [-4.7, 4.49, 0.0], [3.5, 3.2, 0.0], [-3.6, 2.8, 0.0], [-1.0,2.0,0.0]]:
		var p: WeaponProp = load("res://scenes/props/staff.tscn").instantiate()
		p.position = Vector3(case[0] * H, case[1] * H, 0)
		root.add_child(p)
		var minrel := 99.0
		for t in 200:
			await physics_frame
		var l: Vector3 = stage.to_local(p.global_position)
		print("staff hz=%s start=%s end_local=%s rot_deg=%.1f" % [args[0], case, l, rad_to_deg(p.rotation.z)])
		p.free()
	quit()
