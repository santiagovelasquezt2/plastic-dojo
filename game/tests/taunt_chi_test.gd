extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Shadow := preload("res://scenes/characters/contact_shadow.gd")
const Targets := preload("res://scripts/challenges/solo_targets.gd")
const KEYS := {
	&"lightning_ball": [KEY_Z, KEY_SEMICOLON], &"slam": [KEY_Y, KEY_SLASH], &"firefly": [KEY_T, KEY_O],
	&"meditate": [KEY_X, KEY_COMMA], &"taunt": [KEY_Q, KEY_P],
}
const BUTTONS := {
	&"lightning_ball": JOY_BUTTON_LEFT_SHOULDER, &"slam": JOY_BUTTON_RIGHT_STICK,
	&"firefly": JOY_BUTTON_LEFT_STICK, &"meditate": JOY_BUTTON_DPAD_DOWN, &"taunt": JOY_BUTTON_DPAD_UP,
}
var checks := 0
var failed := 0
var step := 1


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, data = null) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("[FAIL] ", label, " ", data)


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		step = hz / 60
		checks = 0
		await physics_frame
		await _bindings()
		await _winner()
		await _teams()
		await _guard_to_slam()
		await _gestures()
		await _lightning()
		await _air_dash()
		await _lesson_lens()
		_effects()
		print("[TAUNT_CHI] %d Hz %d assertions" % [hz, checks])
	if failed == 0:
		print("[TAUNT_CHI] PASS")
	quit(1 if failed else 0)


func _key(code: int, pressed := true) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = pressed
	return key


func _button(index: int, device: int, pressed := true) -> InputEventJoypadButton:
	var button := InputEventJoypadButton.new()
	button.button_index = index
	button.device = device
	button.pressed = pressed
	return button


func _bindings() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	var pads = arena.pads
	for i in 2:
		pads.simulate_connect(i, "Xbox")
		pads.join(i, i)
	var solo := SOLO.instantiate()
	root.add_child(solo)
	for move in KEYS:
		var key: int = {&"lightning_ball": KEY_Q, &"taunt": KEY_Z, &"firefly": KEY_E, &"slam": KEY_C, &"meditate": KEY_M}.get(move, KEYS[move][0])
		_check(solo.command(_key(key)) == move, "solo keyboard", move)
		_check(solo.command(_button(BUTTONS[move], 0)) == move, "solo pad", move)
		for pad in [false, true]:
			arena._spawn_pair()
			await physics_frame
			var button: int = {&"firefly": JOY_BUTTON_LEFT_SHOULDER, &"taunt": JOY_BUTTON_LEFT_STICK,
				&"lightning_ball": JOY_BUTTON_LEFT_SHOULDER, &"slam": JOY_BUTTON_B, &"meditate": JOY_BUTTON_LEFT_STICK}[move]
			for i in 2:
				var f: Fighter = arena.fighters[i]
				f.health = 40
				f.chi = 3
				if pad:
					var modified: bool = move in [&"slam", &"lightning_ball", &"meditate"]
					if modified:
						pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, true)
					pads.simulate_button(i, button, true)
					if modified:
						pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, false)
					if move not in arena.Actions.HELD:
						pads.simulate_button(i, button, false)
				else:
					arena._unhandled_input(_key(KEYS[move][i]))
			await physics_frame
			for f: Fighter in arena.fighters:
				_check(f.action == move, "match dispatch", [f.name, move, pad, f.action])
				_check(f._hold == (move in arena.Actions.HELD), "hold", move)
			if move in arena.Actions.HELD:
				for i in 2:
					arena._unhandled_input(_key(KEY_R if i == 0 else KEY_I, false))
					_check(arena.fighters[i]._hold, "unrelated release", move)
					if pad:
						pads.simulate_button(i, button, false)
					else:
						arena._unhandled_input(_key(KEYS[move][i], false))
				await physics_frame
				for f: Fighter in arena.fighters:
					_check(not f._hold, "release", move)
	arena._spawn_pair()
	arena._unhandled_input(_key(KEY_Z))
	await physics_frame
	pads.simulate_button(0, JOY_BUTTON_LEFT_SHOULDER, true)
	pads.simulate_button(0, JOY_BUTTON_LEFT_SHOULDER, false)
	await physics_frame
	_check(arena.fighters[0].action == &"lightning_ball" and arena.fighters[0]._hold, "ordinary L1 during keyboard charge")
	arena._unhandled_input(_key(KEY_Z, false))
	await physics_frame
	_check(not arena.fighters[0]._hold, "keyboard charge release")
	arena._spawn_pair()
	arena.mode_name = "King of the Hill"
	await physics_frame
	for code in [KEY_E, KEY_U]:
		arena._unhandled_input(_key(code))
	await physics_frame
	_check(arena.fighters[0].action == &"" and arena.fighters[1].action == &"", "hill pose reserved")
	for code in [KEY_Y, KEY_SEMICOLON]:
		arena._unhandled_input(_key(code))
	await physics_frame
	_check(arena.fighters[0].action == &"slam" and arena.fighters[1].action == &"lightning_ball", "hill aliases")
	arena.free()
	solo.free()
	for i in 2:
		pads.leave(i)
		pads.simulate_disconnect(i)


func _winner() -> void:
	for i in 2:
		var arena := MATCH.instantiate()
		arena.score_limit = 1
		root.add_child(arena)
		await physics_frame
		var f: Fighter = arena.fighters[i]
		f.press(&"guard")
		await physics_frame
		arena.fighters[1 - i].health = 0
		await physics_frame
		for j in 30 * step:
			_check(not f.can_process() and not arena._rays, "freeze", j)
			await physics_frame
		_check(arena.hud.result == i + 1 and arena._rays != null, "live reveal", i)
		_check(arena.hud._aperture != null, "winner vignette")
		var shift_range := Vector2(INF, -INF)
		for j in 120 * step:
			await physics_frame
			var shift: float = arena._stances[i]._pelvis.global_position.x - f.pelvis.global_position.x
			shift_range.x = minf(shift_range.x, shift)
			shift_range.y = maxf(shift_range.y, shift)
			_check(f.action == &"victory" and f._hold, "winner loop", [i, j])
			var phase: float = arena._rays.get_shader_parameter("phase")
			_check(absf(phase - deg_to_rad(78) * (j + 1) / (60 * step)) < .001, "ray phase", j)
			_check(absf(arena.camera.unproject_position(f.pelvis.global_position).x - root.get_visible_rect().size.x * .5) < 24, "centred winner")
		_check(shift_range.x < -.05 and shift_range.y > .05, "transfer weight", shift_range)
		arena.free()


func _gestures() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for move in [&"taunt", &"meditate", &"slam"]:
		arena._spawn_pair()
		for i in 16 * step:
			await physics_frame
		for fighter: Fighter in arena.fighters:
			fighter.health = 48
			fighter.chi = 5
			fighter.press(move, Vector2.ZERO, true)
		var previous := {}
		var length := 55 if move == &"taunt" else (79 if move == &"slam" else 124)
		for tick in length * step:
			await physics_frame
			var frame := (tick + 1.0) / step
			for seat in 2:
				var f: Fighter = arena.fighters[seat]
				var stance = arena._stances[seat]
				if move == &"taunt" and frame < 8:
					for leg in stance._legs:
						var rotation: Quaternion = leg.shin.global_basis.get_rotation_quaternion()
						if previous.has(leg):
							_check(rad_to_deg(rotation.angle_to(previous[leg])) < 55, "planted turn", frame)
						previous[leg] = rotation
				if move == &"meditate":
					var pulses := int(frame > 64) + int(frame > 122)
					_check(f.health == 48 + pulses * 20 and f.chi == 5 - pulses, "pulse timing", frame)
					if frame >= 50:
						var lift: float = f.pelvis.global_position.y - f._ground_y
						_check(lift > 1.45 and lift < 1.95, "hover height", [frame, lift])
				if frame < 10 or (move == &"slam" and frame > 60):
					continue
				_check(stance._torso.global_basis.z.z > .99, "frontal chest", [move, frame])
				for leg in stance._legs:
					var side := signf(leg.hip_socket.x)
					var sole: Vector3 = leg.foot.to_global(Shadow.SOLE)
					var elbow: Vector3 = (leg.lower.global_position - leg.upper.global_position).normalized()
					if move == &"taunt":
						_check(absf(sole.y - f._ground_y) < .07, "taunt sole", [frame, sole.y, f._ground_y])
						if frame >= 17 and frame <= 24:
							_check(side * elbow.x > .78, "taunt opens arms", frame)
							if side > 0:
								_check(elbow.y > .25, "taunt reach", frame)
					elif move == &"meditate" and frame >= 25:
						var knee: Vector3 = leg.shin.global_position - leg.thigh.global_position
						# Was .3 m on a thigh built .3298 m long, 8% past the physics knee. Same share of the true thigh.
						_check(side * knee.x > .91 * knee.length() and absf(knee.y) < .13, "lotus thigh", [frame, knee])
						_check(side * leg.shin.rotation_degrees.z < -120, "folded shin", frame)
						_check(side * (sole.x - leg.shin.global_position.x) < -.18, "inward shoe", frame)
					elif move == &"slam" and frame >= 51 and frame <= 54:
						_check(elbow.y > .84, "overhead palms", [frame, elbow.y])
						_check(arena.vfx._tracked.has(f.bodies[leg.lower.name].get_instance_id()), "palm glow", frame)
		if move == &"meditate":
			for f: Fighter in arena.fighters:
				f.release_action()
			for i in 42 * step:
				await physics_frame
			for f: Fighter in arena.fighters:
				_check(f.action == &"" and f.grounded and f.chi == 3, "lotus landing")
	arena.free()


func _lightning() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for instant in [false, true]:
		arena._spawn_pair()
		var targets := Targets.new()
		arena.add_child(targets)
		var f: Fighter = arena.fighters[0]
		f.chi = 4
		var path: Array[Vector3] = []
		var flashes: Array[Vector3] = []
		f.combat_cue.connect(func(kind, point):
			if kind == &"lightning_explosion":
				flashes.append(point))
		f.moving_cue.connect(func(kind, point, source):
			if kind == &"lightning_ball":
				if path.is_empty():
					var aim: Vector3 = source.velocity.normalized()
					var at: Vector3 = point if instant else point + aim * 1.6
					targets.place(at)
					targets.place(at + aim * .1)
					_check(absf(source.velocity.length() - 16.43) < .01, "lightning launch")
				path.append(point))
		f.moving_cue.connect(targets.strike_ball.bind(f))
		f.press(&"lightning_ball", Vector2(1, .4), true)
		for i in 40 * step:
			await physics_frame
			_check(path.is_empty(), "no early release", i)
			if i > 20 * step:
				_check(f.frame == 18 and arena.vfx._tracked.has(f.get_instance_id()), "held orb", i)
				for leg in arena._stances[0]._legs:
					var forearm: Vector3 = leg.lower.global_basis * Vector3.DOWN
					_check(leg.hip_socket.x * forearm.x < 0, "cupped grip", i)
		f.release_action()
		for i in 22 * step:
			await physics_frame
		_check(path.size() == 1 if instant else path.size() > 3, "flight to disc", path)
		for i in range(2, path.size()):
			var dv := (path[i] - path[i - 1] * 2 + path[i - 2]) * (60 * step) ** 2
			_check(dv.distance_to(Vector3.DOWN * 17.8) < .05, "orb arc", dv)
		_check(flashes.size() == 1 and flashes[0] == path.back(), "single flash at impact")
		_check(f._projectiles.is_empty() and targets.discs.size() == 1, "spent at first disc")
		targets.free()
	arena.free()


func _air_dash() -> void:
	var arena := MATCH.instantiate()
	arena.get_node("Glade/SpawnP1").position = Vector3(-1.45, 3.47, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(-2.8, .10, 0)
	root.add_child(arena)
	var f: Fighter = arena.fighters[0]
	f._launch(Vector3.DOWN * 4.3)
	for i in 14 * step:
		await physics_frame
	f.press(&"firefly", Vector2.RIGHT)
	for i in 10 * step:
		await physics_frame
	var start := f.pelvis.global_position
	var contact := f._tip()
	f.firefly_contact(contact)
	f.firefly_contact(contact)
	_check(f._coast_tick == 0 and f._velocity().x > 8, "airborne momentum")
	var bursts := 0
	for effect in arena.vfx._bursts:
		if effect.kind == &"firefly_burst":
			bursts += 1
			_check(effect.origin == contact, "burst at hand")
	_check(bursts == 1, "single burst")
	for i in 60 * step:
		await physics_frame
		if i > step and i < 23 * step:
			var travel := f.pelvis.global_position - start
			_check(travel.x > .065 * i / step and travel.y < 0, "through contact", [i, travel])
			_check(f._coast_tick > 0, "coast survives recovery", i)
	_check(f._coast_tick < 0 and f.grounded and f.pelvis.global_position.y < 1.3, "Firefly landing")
	for direction in [Vector3.LEFT, Vector3.UP, Vector3(1, -1, 0)]:
		arena.vfx.clear()
		arena.vfx.track(&"firefly", Vector3.ZERO, f)
		arena.vfx.track(&"firefly", direction, f)
		arena.vfx.trigger(&"firefly_burst", direction)
		var trail := Vector2.from_angle(arena.vfx._bursts.back().angle)
		_check(trail.dot(Vector2(direction.x, direction.y).normalized()) > .999, "trailing rings")
	arena.free()


class DrawProbe extends CombatVFX:
	var stamps := []

	func _stamp(mask: int, offset: Vector2, size: Vector2, tint: Color, opacity: float,
			_angle := 0.0, depth := .14) -> void:
		stamps.append([mask, offset, size, tint, opacity, depth])


func _effects() -> void:
	var probe := DrawProbe.new()
	# Inspect the same procedural pixels as the renderer, including the
	# direction of the hemisphere and its width at several bearings.
	var atlas := probe._make_atlas()
	var cell := CombatVFX.CELL
	for i in range(1, 18):
		var axis := Vector2.from_angle(PI * i / 18)
		var thickness := 0
		for radius in range(15, cell):
			var d := Vector2i((axis * radius).round())
			var top := atlas.get_pixel(cell + d.x, 5 * cell + d.y)
			var bottom := atlas.get_pixel(cell + d.x, 5 * cell - d.y)
			if top.a > .56:
				thickness += 1
			if radius in [34, 69, 83]:
				_check(top.b > .95 and top.r < .20 and top.a > .25, "cobalt dome", [i, radius, top])
				_check(bottom.a < .01, "below floor clear", [i, radius])
		_check(thickness >= 18 and thickness < 36, "broad shock front", [i, thickness])
	var wave := probe._spawn(&"slam", Vector3.ZERO)
	var charge := CombatVFX.Effect.new(&"charge", Vector3.ZERO, 1)
	var last_width := 0.0
	var last_orb := INF
	for tick in 21 * step:
		var frame := tick / float(step)
		wave.frame = frame
		probe.stamps.clear()
		probe._draw_burst(wave)
		var dome: Array = probe.stamps[0]
		_check(dome[0] == CombatVFX.DOME and dome[2].x > last_width, "expanding hemisphere")
		_check(dome[2].y > .9 * dome[2].x, "round shock front")
		if frame >= 7 and frame <= 11:
			_check(dome[4] > .95, "solid shock front")
		if frame <= 1:
			_check(dome[4] == 0 and probe.stamps[-1][4] < .45, "floor flash precedes wave")
		last_width = dome[2].x
		probe.stamps.clear()
		charge.frame = frame
		probe._draw_source(charge)
		var diameter: float = probe.stamps[0][2].x
		_check(diameter <= last_orb, "contracting charge")
		if frame <= 4 or frame >= 15:
			_check(diameter > 1.3 if frame <= 4 else diameter < .72, "charge scale")
		last_orb = diameter
	var flash := CombatVFX.Effect.new(&"firefly_burst", Vector3.ZERO, 1)
	for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2(.6, .8), Vector2.DOWN]:
		flash.angle = axis.angle()
		var last_dist := 0.0
		for tick in range(5 * step, 21 * step):
			flash.frame = tick / float(step)
			probe.stamps.clear()
			probe._draw_burst(flash)
			var rings := 0
			var farthest := 0.0
			var flecks := 0
			for stamp in probe.stamps:
				var dist: float = -stamp[1].dot(axis)
				if stamp[0] == CombatVFX.RIM and stamp[4] > 0:
					rings += 1
					farthest = maxf(farthest, dist)
					_check(absf(axis.cross(stamp[1])) < .001, "ring on incoming line")
				if stamp[0] == CombatVFX.BEAD and stamp[3].b > stamp[3].r and dist > 1.5 and stamp[4] > .1:
					flecks += 1
			_check(rings == 2 and farthest > last_dist, "two receding Firefly rings")
			if flash.frame >= 15:
				_check(flecks >= 9 and farthest > 1.45, "spark trail beyond fading core")
			last_dist = farthest
	probe.free()


func _lesson_lens() -> void:
	var overview := Vector3(-.23, 3.45, 13.3)
	for move in [&"meditate", &"slam", &"firefly", &"lightning_ball"]:
		var solo := SOLO.instantiate()
		root.add_child(solo)
		var air: bool = move == &"firefly"
		if air:
			solo.get_node("Glade/SpawnP1").position = Vector3(-1.23, 3.47, 0)
		solo.setup("glade")
		solo.hud.tutorial = true
		solo.camera.global_position = overview
		var f: Fighter = solo.player
		f.health = 42
		f.chi = 4
		if air:
			f._launch(Vector3.DOWN * 4.3)
		for i in 14 * step:
			await physics_frame
			solo.tick()
		f.press(move, Vector2.RIGHT, move in solo.Actions.HELD)
		var previous := overview
		for i in 160 * step:
			await physics_frame
			solo.tick()
			var frame := i / float(step)
			var lens: Vector3 = solo.camera.global_position
			_check(lens.distance_to(previous) * step < .85, "smooth lesson camera", [move, frame, previous, lens])
			_check(lens.z >= 6.96 and lens.z < 13.31, "lesson depth", [move, frame, lens])
			if air and i == 8 * step:
				f.firefly_contact(f._tip())
			if air and frame >= 34 and frame <= 39:
				var offset := f.pelvis.global_position - lens
				_check(offset.x > 1.1 and offset.x < 1.85, "fighter crosses right before lens catches up", offset)
				_check(offset.y < -1.1 and offset.y >= -1.29, "glide above the foreground blur", offset)
			if air and frame >= 52 and frame <= 60:
				_check(absf(lens.x - f.pelvis.global_position.x) < .32, "center after landing")
				_check(lens.y < 1.6, "hold low recovery view")
			if i == 50 * step:
				match move:
					&"meditate":
						_check(lens.y > f._ground_y + 1.54 and lens.z < 7.2, "lotus camera rise", lens)
					&"firefly":
						_check(lens.x > 1 and lens.y < 2.5, "track Firefly landing", lens)
					&"lightning_ball":
						_check(lens.x > f.pelvis.global_position.x + 2 and lens.z > 9, "lead charge", lens)
					&"slam":
						_check(absf(lens.z - 7.13) < .01, "slam framing", lens)
			if move == &"lightning_ball":
				if i == 51 * step:
					f.set_aim(Vector2.LEFT)
				if i == 71 * step:
					_check(lens.x < f.pelvis.global_position.x - 2, "reverse the lead", lens)
			if move == &"slam" and i == 70 * step:
				_check(lens.z > 7.50, "slam impact pullback", lens)
			if i == 72 * step:
				f.release_action()
			previous = lens
		_check(solo.camera.global_position.is_equal_approx(overview), "restore tutorial overview", move)
		solo.free()


func _teams() -> void:
	for side in 2:
		var arena := MATCH.instantiate()
		arena.player_count = 4
		arena.team = true
		arena.score_limit = 1
		root.add_child(arena)
		var pads = arena.pads
		for i in [2, 3]:
			pads.simulate_connect(i, "Xbox")
			pads.join(i, i)
			pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, true)
			pads.simulate_button(i, JOY_BUTTON_LEFT_SHOULDER, true)
			pads.simulate_button(i, JOY_BUTTON_RIGHT_STICK, false)
		await physics_frame
		for i in [2, 3]:
			_check(arena.fighters[i].action == &"lightning_ball" and arena.fighters[i]._hold, "four-seat charge", i)
			pads.simulate_button(i, JOY_BUTTON_LEFT_SHOULDER, false)
		await physics_frame
		for i in [2, 3]:
			_check(not arena.fighters[i]._hold, "four-seat release", i)
		arena.mode.scores[side + 2] = 1
		for tick in 45 * step:
			await physics_frame
		_check(arena.mode.winners == [side + 1, side + 3] and arena.hud.result == side + 1, "team result")
		for tick in 35 * step:
			await physics_frame
			for i in [side, side + 2]:
				var f: Fighter = arena.fighters[i]
				_check(f.action == &"victory" and f._hold, "both teammates celebrate", i)
				_check(arena._stances[i]._frontal > .99, "both teammates face forward", i)
				var at: Vector2 = arena.camera.unproject_position(f.pelvis.global_position)
				_check(root.get_visible_rect().has_point(at), "teammate in frame", [i, at])
		arena.free()
		for i in [2, 3]:
			pads.leave(i)
			pads.simulate_disconnect(i)


func _guard_to_slam() -> void:
	var arena := MATCH.instantiate()
	root.add_child(arena)
	for release in [false, true]:
		arena._spawn_pair()
		var f: Fighter = arena.fighters[0]
		f.chi = 3
		arena._unhandled_input(_key(KEY_R))
		for i in 10 * step:
			await physics_frame
		var direction := f._direction
		_check(f._blocking(direction), "initial guard")
		arena._unhandled_input(_key(KEY_Y))
		for i in 64 * step:
			await physics_frame
			var frame := (i + 1.0) / step
			if release and i == 9 * step:
				arena._unhandled_input(_key(KEY_R, false))
				continue
			var defended: bool = frame < 27 and (not release or i < 9 * step)
			_check(f.action == &"slam", "guard to slam", frame)
			_check(f._blocking(direction) == defended and not f._blocking(-direction), "shield cone", frame)
			_check(f._guard_age > 6, "no second parry", frame)
			_check(f._phase_started == (frame > 60), "guarded impact clock", frame)
			_check(f.chi == (2 if frame <= 48 else 1), "guarded charge cost", frame)
			if frame > 35:
				_check(arena._stances[0]._frontal > .999, "turn into the gather", frame)
	arena.free()
