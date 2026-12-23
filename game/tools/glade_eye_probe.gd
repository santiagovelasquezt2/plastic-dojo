extends SceneTree
## Log the Glade SURFACE shader's eye_height input during a bot match.
const MAIN := preload("res://scenes/main.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var host := MAIN.instantiate()
	root.add_child(host)
	host._debug_launch(PackedStringArray(["--players=4", "--bots=0,1,2,3",
		"--stage=Glade", "--difficulty=2,2,2,2", "--seed=7"]))
	var arena := host.get_node("GladeMatch")
	var lo := 99.0
	var hi := -99.0
	var samples := PackedFloat32Array()
	for tick in 120 * 40:
		await physics_frame
		var cam := root.get_viewport().get_camera_3d()
		var scenery := arena.get_node_or_null("Stage/Scenery") as Node3D
		if scenery == null:
			scenery = arena.find_child("Scenery", true, false) as Node3D
		if cam == null or scenery == null:
			continue
		var eye := (cam.global_position.y - scenery.global_position.y) / scenery.global_basis.y.length()
		lo = minf(lo, eye)
		hi = maxf(hi, eye)
		samples.append(eye)
		if tick % 240 == 0:
			print("[EYE] t=%.1f eye=%.3f blend=%.3f" % [tick / 120.0, eye, 1.0 - smoothstep(0.73, 1.48, eye)])
	samples.sort()
	print("[EYE] min=%.3f max=%.3f median=%.3f p10=%.3f p90=%.3f" % [lo, hi, samples[samples.size() / 2], samples[samples.size() / 10], samples[samples.size() * 9 / 10]])
	quit()
