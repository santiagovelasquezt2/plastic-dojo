extends SceneTree
## Challenge cameras (docs/fp1224/camera.md). Reference Survival and Acrobatics
## track the player; Sharpshooter holds its wide shot. Walk P1 to both stage
## ends and verify the live fighters and the lit Acrobatics lip stay framed,
## the lens moves without snaps, and nothing errors (Survival bot included).

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Game := preload("res://scripts/challenges/solo_challenges.gd")

var hz := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			printerr("[CAMERA_CHALLENGES] FAIL %d Hz %s (%s)" % [hz, label, str(detail)])


func _frac(cam: Camera3D, p: Vector3) -> Vector2:
	return cam.unproject_position(p) / cam.get_viewport().get_visible_rect().size


func _framed(cam: Camera3D, p: Vector3, inset := 0.0) -> bool:
	var f := _frac(cam, p)
	return not cam.is_position_behind(p) and Rect2(inset, inset, 1 - 2 * inset, 1 - 2 * inset).has_point(f)


func _outside(stage: Node3D, p: Vector3) -> bool:
	var offset := p - stage.global_position
	return absf(offset.x) > stage.kill_x or offset.y < stage.kill_y


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz != 60 and hz != 120:
		hz = 60
	Engine.physics_ticks_per_second = hz
	await physics_frame
	for row in [Game.Mode.SURVIVAL, Game.Mode.ACROBATICS, Game.Mode.SHARPSHOOTER]:
		await _challenge(row)
	if failures == 0:
		print("[CAMERA_CHALLENGES] PASS %d Hz %d checks" % [hz, checks])
	else:
		printerr("[CAMERA_CHALLENGES] FAILED %d Hz %d/%d checks" % [hz, failures, checks])
	quit(1 if failures > 0 else 0)


func _challenge(row: int) -> void:
	var solo := SOLO.instantiate()
	solo.start_mode = row
	root.add_child(solo)
	await physics_frame
	var arena = solo.arena
	var cam: Camera3D = arena.camera
	var tracked: bool = row != Game.Mode.SHARPSHOOTER
	_check(cam.has_method("set_fighters") == tracked, "row %d tracker attached" % row, cam.get_script())
	var start := cam.global_position
	var previous := start
	var moved := 0.0
	var max_step := 0.0
	var steps := roundi(10.0 * hz)
	for i in steps:
		if not solo.active:
			break
		var dir := -1 if i < steps / 2 else 1
		arena.player.set_move(dir)
		await physics_frame
		var p := cam.global_position
		_check(p.is_finite(), "row %d finite lens" % row, p)
		max_step = maxf(max_step, (p - previous).length() * hz / 60.0)
		moved = maxf(moved, (p - start).length())
		previous = p
		if not tracked:
			continue
		for f in arena.fighters:
			if f.health <= 0 or _outside(arena.stage, f.pelvis.global_position):
				continue
			_check(_framed(cam, f.pelvis.global_position, 0.02), "row %d %s pelvis framed t%d" % [row, f.name, i],
					_frac(cam, f.pelvis.global_position))
			_check(_framed(cam, f.bodies.Head.global_position), "row %d %s head framed t%d" % [row, f.name, i],
					_frac(cam, f.bodies.Head.global_position))
		if row == Game.Mode.ACROBATICS and solo._lip_world.size() == 2 and i > hz:
			for q: Vector3 in solo._lip_world:
				_check(_framed(cam, q), "row %d lit lip framed t%d" % [row, i], _frac(cam, q))
	if tracked:
		_check(moved > 1.0, "row %d lens tracks the player" % row, moved)
		# One 60 Hz frame of travel; a cut would be metres.
		_check(max_step < 0.6, "row %d no lens snaps" % row, max_step)
	else:
		_check(moved < 0.001, "row %d holds the wide shot" % row, moved)
	solo.queue_free()
	await physics_frame
	await physics_frame
