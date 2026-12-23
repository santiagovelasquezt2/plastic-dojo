extends SceneTree

const OPTIONS := [
	"--scene", "--out", "--width", "--height", "--frames",
	"--camera-pos", "--camera-target", "--fov",
]


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var options := _parse_args(OS.get_cmdline_user_args())
	if options.is_empty():
		_fail("Expected --scene res://scene.tscn --out /path/to/shot.png and valid options")
		return
	var size := Vector2i(options["--width"], options["--height"])
	root.size = size
	var scene := load(options["--scene"]) as PackedScene
	if scene == null or not scene.can_instantiate():
		_fail("Cannot load scene " + options["--scene"])
		return
	var instance := scene.instantiate()
	root.add_child(instance)
	current_scene = instance
	if not _configure_camera(options):
		_fail("Camera position and target coincide")
		return
	if DisplayServer.get_name() == "headless":
		_fail("The headless display has no renderer. Use xvfb-run with --rendering-driver opengl3")
		return

	for frame in range(options["--frames"]):
		await RenderingServer.frame_post_draw
	_save_shot(root.get_texture().get_image(), size, options["--out"])


func _save_shot(shot: Image, size: Vector2i, path: String) -> void:
	if shot == null or shot.is_empty() or shot.get_size() != size:
		_fail("Could not read a %dx%d viewport" % [size.x, size.y])
		return
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error == OK:
		error = shot.save_png(path)
	if error != OK:
		_fail("Cannot write %s (%s)" % [path, error_string(error)])
		return
	print("[SHOT] Saved %dx%d to %s" % [size.x, size.y, path])
	quit()


func _configure_camera(options: Dictionary) -> bool:
	if not (options.has("--camera-pos") or options.has("--camera-target") or options.has("--fov")):
		return true
	var camera := root.get_camera_3d()
	if camera == null:
		camera = Camera3D.new()
		camera.position = Vector3(0, 0, 5)
		root.add_child(camera)
		camera.make_current()
	if options.has("--camera-pos"):
		camera.global_position = options["--camera-pos"]
	if options.has("--camera-target"):
		var target: Vector3 = options["--camera-target"]
		var direction := camera.global_position.direction_to(target)
		if direction.is_zero_approx():
			return false
		var up := Vector3.FORWARD if absf(direction.y) > 0.99999 else Vector3.UP
		camera.look_at(target, up)
	if options.has("--fov"):
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = options["--fov"]
	camera.reset_physics_interpolation()
	return true


func _parse_args(args: PackedStringArray) -> Dictionary:
	var options := {"--width": 1280, "--height": 720, "--frames": 15}
	if args.size() % 2 != 0:
		return {}
	for i in range(0, args.size(), 2):
		var key := args[i]
		var value := args[i + 1]
		if key not in OPTIONS or value.is_empty() or value.begins_with("--"):
			return {}
		match key:
			"--width", "--height", "--frames":
				if not value.is_valid_int() or value.to_int() < 1:
					return {}
				options[key] = value.to_int()
			"--camera-pos", "--camera-target":
				var xyz := value.split(",")
				if xyz.size() != 3:
					return {}
				var vector := Vector3.ZERO
				for axis in 3:
					if not xyz[axis].is_valid_float():
						return {}
					vector[axis] = xyz[axis].to_float()
				if not vector.is_finite():
					return {}
				options[key] = vector
			"--fov":
				var fov := value.to_float()
				if not value.is_valid_float() or fov < 1.0 or fov > 179.0:
					return {}
				options[key] = fov
			"--out":
				var path := ProjectSettings.globalize_path(value)
				if path.is_relative_path():
					path = ProjectSettings.globalize_path("res://").path_join(path)
				options[key] = path
			"--scene":
				options[key] = value
	if not options.has("--scene") or not options.has("--out"):
		return {}
	return options


func _fail(message: String) -> void:
	printerr("[SHOT] FAIL ", message)
	quit(1)
