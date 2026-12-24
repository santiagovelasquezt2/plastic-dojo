extends SceneTree
## Exercise the live rigid bodies and swept tip in both directions. The clock
## below is in frames of the 60 Hz move table, including at half steps.
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const FX := preload("res://scripts/vfx/combat_vfx.gd")
var step: int
var checks := 0
var failures := 0
var cues := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 24:
			printerr("[FAIL] ", label, " ", value)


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


func _cue(kind: StringName, point: Vector3) -> void:
	if not cues.has(kind):
		cues[kind] = []
	cues[kind].append(point)


func _check_links(f: Fighter) -> void:
	for i in f._parts.size():
		var part := f._parts[i]
		_check(part.global_transform.is_finite() and part.linear_velocity.is_finite(), part.name)
		if i in [6, 10]:
			var knee := rad_to_deg(angle_difference(f._parts[i-1].rotation.z, part.rotation.z)) * f.facing
			_check(knee >= -140.1 and knee <= 8.1, "knee stop", knee)


func _strike(side: int, move: StringName) -> void:
	var kick := move == &"kick"
	var f := _fighter(side)
	var b := _fighter(-side, Vector3.RIGHT * 1.33 * side)
	cues.clear()
	f.combat_cue.connect(_cue)
	await _wait(28)
	f.press(&"jump")
	b.press(&"jump")
	await _wait(17)
	var start := f.pelvis.position
	f.press(move, Vector2.RIGHT * side)
	var minimum := INF
	var reach := 0.0
	var pitch := 0.0
	var tuck := 0.0
	var arm := 180.0
	for i in 24:
		await _wait(1)
		_check_links(f)
		if f.action != move or not f._phase_started:
			continue
		var torso := rad_to_deg(f.bodies.Torso.rotation.z) * side
		var rel := (f._tip() - f.pelvis.global_position).x * side
		var j := 5 if side > 0 else 9
		if f.frame <= (11 if kick else 13):
			minimum = minf(minimum, (b.pelvis.global_position.x - f.pelvis.global_position.x) * side)
			reach = maxf(reach, rel)
			tuck = maxf(tuck, absf(rad_to_deg(angle_difference(f._parts[j].rotation.z, f._parts[j+1].rotation.z))))
			if rel > .76:
				var elbow := 8 if side > 0 else 4
				arm = minf(arm, absf(rad_to_deg(angle_difference(f._parts[elbow-1].rotation.z, f._parts[elbow].rotation.z))))
		pitch = maxf(pitch, torso if kick else -torso)
	_check(reach > .66, "extension", reach)
	_check(minimum >= .88, "separation", minimum)
	_check(pitch >= (30 if kick else 59), "trunk", pitch)
	_check(tuck >= 65 if kick else arm < 28, "fold or extension", [tuck, arm])
	_check(b.health == (92 if kick else 94) and f.chi == 1 and is_equal_approx(f.taunt_charge, 0.30), "one live hit", [side, move, b.health])
	_check((f.pelvis.position.x - start.x) * side > .22, "forward carry", f.pelvis.position)
	_check(cues.get(&"air_hit", []).size() == 1, "single tip burst", cues)
	_check(f.action == &"", "window ends")
	f.free()
	b.free()


func _double(side: int) -> void:
	var f := _fighter(side)
	cues.clear()
	f.combat_cue.connect(_cue)
	await _wait(30)
	f.press(&"jump")
	await _wait(9)
	f.press(&"jump")
	await _wait(3)
	_check(not f._extra_jump, "debounce")
	await _wait(10)
	_check(f._velocity().y > 0, "still ascending")
	f.set_move(side, true)
	f.press(&"jump")
	await _wait(2)
	_check(f._extra_jump and f._velocity().y > 10, "second push from jump button", f._velocity())
	f.press(&"double_jump")
	var start := f.pelvis.position
	var pitch := 0.0
	for i in 42:
		await _wait(1)
		_check_links(f)
		pitch = maxf(pitch, rad_to_deg(f.bodies.Torso.rotation.z) * side)
	_check(pitch > 86, "back layout", pitch)
	_check((f.pelvis.position.x - start.x) * side > 2.8, "cross toward bridge", f.pelvis.position)
	_check(cues.get(&"air_step", []).size() == 1, "one impulse only", cues)
	await _wait(45)
	_check(not f._extra_jump and f.grounded, "ground rearms jump")
	f.free()


func _running_jump(side: int) -> void:
	var f := _fighter(side)
	await _wait(24)
	f.set_move(side, true)
	await _wait(16)
	f.press(&"jump")
	for i in 19:
		await _wait(1)
		_check_links(f)
		if i >= 7:
			var neck := angle_difference(f.bodies.Torso.rotation.z, f.bodies.Head.rotation.z)
			_check(absf(neck) < deg_to_rad(24), "neck follows collar", rad_to_deg(neck))
	var v := f._velocity()
	f.press(&"jump")
	await _wait(1)
	_check(f._bridge_jump and v.y > 0 and f._velocity().y > v.y, "running rise", [v, f._velocity()])
	_check(f._velocity().x * side > 5, "lateral push")
	await _wait(19)
	_check(absf(f.bodies.Torso.rotation.z) > 1.4, "layout on descent", f.bodies.Torso.rotation.z)
	f.free()


func _bridge(side: int) -> void:
	# Step up by the Glade's plank height, with a running second press
	# 14 ticks after leaving the lower deck. Measure contact, not the pose clock.
	var ledge := _block(Vector3(side * 4.25, 1.44, 0), Vector3(3.2, .12, 1), Fighter.PLATFORM)
	var f := _fighter(side, Vector3.LEFT * side * 1.4)
	await _wait(24)
	f.set_move(side, true)
	await _wait(16)
	f.press(&"jump")
	await _wait(14)
	f.press(&"jump")
	var landed := -1
	var layout := 0.0
	for i in 38:
		await _wait(1)
		_check_links(f)
		layout = maxf(layout, rad_to_deg(f.bodies.Torso.rotation.z) * side)
		if f.grounded and f._on_deck and landed < 0:
			landed = i + 1
	_check(layout >= 74 and layout < 105, "horizontal crossing", layout)
	_check(landed >= 24 and landed <= 33, "plant on right planks", landed)
	f.free()
	ledge.free()


func _wall(side: int) -> void:
	var wall := _block(Vector3(side * .47, 4, 0), Vector3(.1, 8, 1))
	var f := _fighter(side, Vector3.UP * 3.7)
	cues.clear()
	f.combat_cue.connect(_cue)
	f._launch(Vector3.DOWN * 4)
	await _wait(2)
	f.press(&"jump")
	await _wait(7)
	_check(f._wall_brace > 0 and f.facing == -side and not f._extra_jump, "face away")
	var start := f.pelvis.position
	for i in 14:
		await _wait(1)
		_check_links(f)
		_check(f._wall_brace > 0 and f._velocity().y >= -8, "braked slide", f._velocity())
		_check(absf(f.pelvis.global_position.x - .42 * side) < .37, "wall gap", f.pelvis.global_position)
	_check(f.pelvis.position.y < start.y - .7, "slide downward")
	_check(absf(f.bodies.Torso.rotation.z) < .33, "guard upright", f.bodies.Torso.rotation.z)
	var compression := 0.0
	var pressed := 0
	for i in 14:
		await _wait(1)
		compression = maxf(compression, -side * rad_to_deg(f.bodies.Torso.rotation.z))
		pressed += 1
		if cues.has(&"wall_dust"):
			break
	_check(pressed >= 9, "stay through the lower trunk", pressed)
	_check(compression > 10, "shoulders roll before release", compression)
	_check(cues.get(&"wall_dust", []).size() == 1, "dust on push", cues)
	if cues.has(&"wall_dust"):
		_check(absf(cues.wall_dust[0].x - side * .42) < .02, "dust on bark", cues.wall_dust)
	await _wait(2)
	var v := f._velocity()
	_check(v.x * side < -6.0 and v.y > 2 and v.y < absf(v.x), "low diagonal", v)
	var peak := f.pelvis.position.y
	for i in 55:
		await _wait(1)
		peak = maxf(peak, f.pelvis.position.y)
	_check(peak < start.y and f.grounded, "recover below approach", peak)
	f.set_move(side)
	await _wait(8)
	_check(f.facing == side and f._jump_take == -1, "release wall facing")
	f.free()
	wall.free()


func _pin(side: int) -> void:
	var deck := _block(Vector3.UP * 2.8, Vector3(3, .15, 1), Fighter.PLATFORM)
	var f := _fighter(side)
	cues.clear()
	f.combat_cue.connect(_cue)
	await _wait(30)
	f.press(&"jump")
	await _wait(3)
	f.press(&"grab", Vector2(0, 1), true)
	await _wait(40)
	_check(is_instance_valid(f.grip), "pin made")
	if f.grip:
		var pivot := f.grip.global_position
		f.set_move(side, true)
		var inverted := false
		var returned := false
		var launch := false
		for i in 220:
			await _wait(1)
			_check_links(f)
			_check(f.grip != null and f.hand_position().distance_to(pivot) < .27, "loaded wrist", f.hand_position().distance_to(pivot))
			var radius := f.pelvis.global_position - pivot
			if radius.y > .5:
				inverted = true
			if inverted and radius.y < -.6:
				returned = true
			if returned and radius.x * side > .6 and radius.y >= -.2:
				launch = true
				break
		_check(inverted and returned and launch, "one revolution plus upswing", side)
		_check(cues.get(&"swing_wake", []).size() > 20, "blue wake on moving shoe")
		var samples: int = cues.get(&"swing_wake", []).size()
		f.press(&"jump")
		await _wait(3)
		_check(f.grip == null and f._jump_take == 2 and f._velocity().y > 9, "release", f._velocity())
		_check(cues.get(&"swing_wake", []).size() == samples, "wake ends at release")
	f.free()
	deck.free()


func _dive(side: int) -> void:
	var f := _fighter(side)
	f.combat_cue.connect(_cue)
	cues.clear()
	await _wait(24)
	f.press(&"jump")
	await _wait(13)
	f.press(&"kick", Vector2(0, -1))
	var pitch := 0.0
	for i in 85:
		await _wait(1)
		_check_links(f)
		if i in range(38, 50):
			pitch = maxf(pitch, -rad_to_deg(f.bodies.Torso.rotation.z) * side)
	_check(pitch > 65, "dive pitch", pitch)
	_check(cues.get(&"dive_band", []).size() >= 38, "blue leading glove")
	_check(cues.get(&"dive_burst", []).size() == 1, "single deck burst")
	_check(f.grounded and f.action == &"", "dive recovery")
	f.free()


func _effects() -> void:
	var fx: FX = preload("res://scenes/vfx/combat_vfx.tscn").instantiate()
	root.add_child(fx)
	fx.set_physics_process(false)
	# A descending foot can be at floor height. In both cases, the
	# second cue must replace the regular burst before it draws a frame.
	for move in [&"punch", &"kick"]:
		for height in [0.0, .1, .4, 2.4]:
			var at := Vector3(-1.2, height, 0)
			fx.trigger(move, at)
			fx.trigger(&"air_hit", at)
			for i in FX.LENGTH[&"air_hit"] * step:
				fx.advance(1.0 / (step * 60))
				var box := fx.mesh.get_aabb()
				_check(fx._bursts.size() == 1 and fx.mesh.get_surface_count() == 1, "single chip spray", move)
				_check(box.size.x > .01 and box.size.x < .5 * FX.H and box.size.y < .5 * FX.H, "clear contact", box)
				_check((box.get_center() - at).slide(Vector3.BACK).length() < .12, "spray at tip", box)
			fx.advance(1.0 / (step * 60))
			_check(fx.mesh.get_surface_count() == 0, "no delayed shock", move)
	for kind in [&"air_hit", &"wall_dust", &"air_step", &"dive_burst", &"dive_band", &"swing_wake", &"disc_chips"]:
		var point := Vector3(1.8, 2.4, 0)
		if kind == &"air_hit":
			fx.trigger(&"kick", point)
		fx.trigger(kind, point)
		_check(fx._bursts.size() == 1, "no lingering orb", kind)
		for i in FX.LENGTH[kind] * step:
			fx.advance(1.0 / (step * 60))
			_check(fx._bursts.size() == 1 and fx._bursts[0].kind == kind and fx._bursts[0].origin == point, "burst location", kind)
			if kind == &"dive_burst" and i == 16 * step:
				_check(fx.mesh.get_aabb().size.x > 2.5 * FX.H, "blue wave spreads beyond the glove")
			if kind == &"disc_chips" and i > 8 * step:
				_check(fx.mesh.get_aabb().size.x > .45 * FX.H, "sectors shed blue chips")
		fx.advance(1.0 / (step * 60))
		_check(fx._bursts.is_empty(), "burst ends", kind)
	fx.free()


func _deck_view() -> void:
	var solo := preload("res://scenes/challenges/solo_arena.tscn").instantiate()
	root.add_child(solo)
	solo.get_node("Glade/SpawnP1").position = Vector3(-1.92, 1.59, 0)
	solo.setup("glade")
	solo.hud.tutorial = true
	var f: Fighter = solo.player
	var lens: ShaderMaterial = solo.stage.get_node("Lens/Diffusion").material
	for i in 16:
		solo.camera.position = Vector3(.24, 1.0 + i * .13, 7.35)
		solo.tick(1.0 / (step * 60))
		var start: float = lens.get_shader_parameter("bank_start")
		_check(start >= .7179 and start <= 1.0, "lane focus", start)
		if i >= 11:
			_check(start > .94, "keep the instructor sharp", start)
		solo.hud._layout_markers()
		_check(solo.hud._marker_layout.has(1), "tutorial marker")
		await _wait(1)
	f.press(&"jump", Vector2(0, -1))
	await _wait(6)
	f.press(&"grab", Vector2(0, 1), true)
	await _wait(25)
	solo.tick(1.0 / (step * 60))
	_check(f.grip != null and solo.hud.lip.size() == 2, "lit next platform")
	if not solo.hud.lip.is_empty():
		_check(solo.hud.lip[1].x > solo.hud.lip[0].x, "screen-space deck width")
	f.press(&"jump")
	await _wait(2)
	solo.tick(1.0 / (step * 60))
	_check(solo.hud.lip.is_empty(), "release clears the deck")
	f.press(&"punch", Vector2.RIGHT)
	await _wait(6)
	_check(f._air_strike(), "airborne strike after release")
	solo.break_air_target(f._tip(), 3)
	for i in 39 * step:
		_check(solo.hud.combo == 3, "count stays with the target break")
		solo.tick(1.0 / (step * 60))
	_check(solo.hud.combo == 0, "count expires")
	solo.free()


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FAIL] requires Jolt at 60 or 120 Hz")
		quit(1)
		return
	step = hz / 60
	Engine.physics_ticks_per_second = hz
	var floor_body := _block(Vector3.DOWN * .5, Vector3(50, 1, 2))
	for side in [-1, 1]:
		await _strike(side, &"punch")
		await _strike(side, &"kick")
		await _double(side)
		await _running_jump(side)
		await _bridge(side)
		await _wall(side)
		await _pin(side)
		await _dive(side)
	_effects()
	floor_body.free()
	await _deck_view()
	print("[MO6_AERIAL] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))
