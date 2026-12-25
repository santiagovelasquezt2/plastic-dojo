extends SceneTree
## Cross in free flight adds nothing: in the open, beside a wall, after a hang
## and at any tick after takeoff. Also deck edges. Runs at 60 and 120 Hz,
## mirrored left and right.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var hz: int
var step: int
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[JAR] [FAIL] ", hz, " Hz ", label, " ", value)


func _wait(frames: int) -> void:
	for i in frames * step:
		await physics_frame


func _block(at: Vector3, size: Vector3, layer := Fighter.WORLD) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	block.collision_layer = layer
	block.collision_mask = 0
	root.add_child(block)
	return block


func _fighter(side: int, at := Vector3.ZERO) -> Fighter:
	var f := Fighter.new()
	f.position = at
	f.facing = side
	root.add_child(f)
	return f


## Pelvis path of a fall or a jump. `presses` are frames at which Cross goes down.
func _path(side: int, presses: Array, wall: bool, frames := 60) -> Array:
	var block: StaticBody3D = _block(Vector3(side * .47, 60, 0), Vector3(.1, 120, 1)) if wall else null
	var f := _fighter(side, Vector3.UP * 100)
	f._launch(Vector3(side * 1.5, -4, 0))
	f.set_move(side, true)
	var path := []
	for i in frames:
		if i in presses:
			f.press(&"jump")
		await _wait(1)
		path.append(f.pelvis.global_position)
	if wall:
		_check(f._wall_normal() == -side and f._velocity().y <= 0 and f._velocity().y >= -Fighter.WALL_SLIDE_SPEED - .05,
				"still sliding on the wall", f._velocity())
		block.free()
	f.free()
	return path


func _drift(a: Array, b: Array) -> float:
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst


func _air_press(side: int) -> void:
	# The first doll in a process settles the solver differently. Warm it up.
	await _path(side, [], false)
	for wall: bool in [false, true]:
		var quiet := await _path(side, [], wall)
		var pressed := await _path(side, [2, 20, 21, 40], wall)
		var drift := _drift(quiet, pressed)
		print("[JAR] air_press side=%d wall=%s drift=%.4f" % [side, wall, drift])
		_check(drift <= .01, "Cross in the air changes nothing, wall=%s" % wall, drift)


## Hanging from a ledge still jumps. The jump after the release does nothing.
func _ledge(side: int) -> void:
	var ledge := _block(Vector3(0, 2.8, 0), Vector3(3, .15, 1), Fighter.PLATFORM)
	var peaks := []
	for again: bool in [false, true]:
		var f := _fighter(side)
		await _wait(30)
		f.press(&"jump")
		await _wait(3)
		f.press(&"grab", Vector2.UP, true)
		await _wait(56)
		_check(is_instance_valid(f.grip), "hang")
		f.press(&"jump")
		await _wait(16)
		_check(not f.grip and f._velocity().y > 0, "released upwards", f._velocity())
		if again:
			f.press(&"jump")
		var peak := f.pelvis.global_position.y
		for i in 40:
			await _wait(1)
			peak = maxf(peak, f.pelvis.global_position.y)
		peaks.append(peak)
		f.free()
	_check(absf(peaks[0] - peaks[1]) <= .01, "no second jump after a hang", peaks)
	ledge.free()


## Falling just past the end of a deck stays airborne. Just inside it lands.
func _deck_edge(side: int) -> void:
	_block(Vector3(0, 2.445, 0), Vector3(3, .15, 1), Fighter.PLATFORM)
	var deck: Node = root.get_child(-1)
	for past: float in [.01, .02, -.04]:
		var f := _fighter(side, Vector3(side * (1.5 + past), 4, 0))
		var touched := false
		for i in 60 * step:
			await physics_frame
			if f.pelvis.global_position.y < 2.6:
				break
			# Sideways drift is not under test. Hold the hips on the line.
			f._push(Vector3.RIGHT * (side * (1.5 + past) - f.pelvis.global_position.x) * 5 - Vector3.RIGHT * f._velocity().x)
			touched = touched or f.grounded
		print("[JAR] deck_edge past=", past, " grounded=", touched)
		_check(touched == (past < 0), "deck edge past %.2f" % past, touched)
		f.free()
	deck.free()


## The end of the real Glade deck, slab and stage support included. Hips just
## past it must fall clear when upright. A knocked-down fighter must get up or
## fall clear, never hang there out of reach of the get-up.
func _glade_edge() -> void:
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * 1.7
	root.add_child(stage)
	await _wait(2)
	var top := 1.48 * 1.7
	for down: bool in [false, true]:
		for past: float in [.005, .015, .024]:
			var f := _fighter(1, Vector3(-.48 * 1.7 + past, top + .6, 0))
			f.knocked_down = down
			f._down_time = .3 if down else 0.0
			var phantom := false
			for i in 180 * step:
				await physics_frame
				phantom = phantom or f._on_deck
			var y := f.pelvis.global_position.y
			var up: bool = f.grounded and not f.knocked_down
			print("[JAR] glade_edge down=%s past=%.3f y=%.2f grounded=%s knocked=%s deck=%s" % [down, past, y, f.grounded, f.knocked_down, phantom])
			_check(up, "Glade edge recovers, down=%s past=%.3f" % [down, past], [y, f.grounded, f.knocked_down])
			if not down:
				_check(not phantom and y < top, "Glade edge falls clear past=%.3f" % past, [y, phantom])
			f.free()
	stage.free()
	await physics_frame


## Never set means the shader's own default.
func _bank_start(lens: ShaderMaterial) -> float:
	var value: Variant = lens.get_shader_parameter("bank_start")
	return .718 if value == null else value


## The soft foreground bank must start below the lane, or it smears a fighter who
## lands while the camera is still high. console lens heights and distances from
## qDTqTf1FLE8 ticks 0, 35, 69 and 74 prove it. The live jump first is a smoke
## check: this camera may never bring the lane low enough to tell.
func _lane_focus() -> void:
	var arena: Node = preload("res://scenes/matches/glade_match.tscn").instantiate()
	root.add_child(arena)
	current_scene = arena
	var camera: Camera3D = arena.camera
	var lens: ShaderMaterial = arena.stage.get_node("Lens/Diffusion").material
	var height := root.get_visible_rect().size.y
	await _wait(60)
	var lowest := 0.0
	arena.fighters[0].press(&"jump")
	for i in 90 * step:
		await physics_frame
		await process_frame
		var lane := camera.unproject_position(Vector3.ZERO).y / height
		lowest = maxf(lowest, lane)
		var start := _bank_start(lens)
		if start < minf(lane, 1.0) - .06:
			_check(false, "live lane stays sharp", [i, lane, start])
			break
	print("[JAR] live lane reaches %.3f of the frame height" % lowest)
	camera.set_physics_process(false)
	camera.h_offset = 0
	camera.v_offset = 0
	for shot: Vector2 in [Vector2(3.69, 17.55), Vector2(4.48, 14.61), Vector2(4.12, 14.66), Vector2(3.84, 15.39)]:
		camera.global_position = Vector3(0, shot.x, shot.y)
		await process_frame
		await process_frame
		var lane := camera.unproject_position(Vector3.ZERO).y / height
		var start := _bank_start(lens)
		_check(lane > .8 and start >= minf(lane, 1.0) - .06, "console lens keeps the lane sharp", [shot, lane, start])
	arena.free()
	await process_frame


## No tick after a running takeoff accepts a second press.
func _late_press(side: int) -> void:
	var peaks := []
	for at: int in [-1, 2, 10, 12, 13, 15, 20, 30, 45]:
		var f := _fighter(side)
		await _wait(30)
		f.set_move(side, true)
		f.press(&"jump")
		var peak := f.pelvis.global_position.y
		for i in 62:
			if i == at:
				f.press(&"jump")
			await _wait(1)
			peak = maxf(peak, f.pelvis.global_position.y)
		peaks.append(peak)
		f.free()
	print("[JAR] late_press peaks=", peaks.map(func(p): return snappedf(p, .001)))
	for peak in peaks:
		_check(absf(peak - peaks[0]) <= .01, "second press adds no height", [peak, peaks[0]])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[JAR] [FAIL] requires Jolt at 60 or 120 Hz")
		quit(1)
		return
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	_block(Vector3.DOWN * .5, Vector3(400, 1, 2))
	for side in [-1, 1]:
		await _air_press(side)
		await _ledge(side)
		await _deck_edge(side)
		await _late_press(side)
	for node in root.get_children():
		if node is StaticBody3D:
			node.free()
	await _glade_edge()
	await _lane_focus()
	print("[JAR] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))
