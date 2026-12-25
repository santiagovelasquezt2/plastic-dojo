extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const MAIN := preload("res://scenes/main.tscn")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("[GLADE_MATCH] FAIL %d Hz " % Engine.physics_ticks_per_second, reason)
		failed = true


func _run() -> void:
	# --fixed-fps sets rendering cadence, so switch the Jolt tick rate too.
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		var arena := MATCH.instantiate()
		root.add_child(arena)
		_check(arena.fighters.size() == 2 and root.get_camera_3d() == arena.camera, "match setup")
		_check(arena.hud.get_parent() is CanvasLayer and arena.hud.get_parent().layer > 0
				and arena.hud.player_count == 2, "HUD overlay")
		# HUD must composite above the stage's diffusion/bloom lens and not be filtered by it.
		var lens := arena.get_node("Glade/Lens") as CanvasLayer
		_check(lens != null and arena.hud.get_parent().layer > lens.layer
				and arena.hud.material is ShaderMaterial
				and not arena.hud.material.shader.code.contains("hint_screen_texture"),
				"HUD drawn above diffusion pass")
		for i in 2:
			var spawn := arena.get_node("Glade/SpawnP%d" % (i + 1)) as Marker3D
			_check(arena.fighters[i].global_position.is_equal_approx(spawn.global_position), "spawn")
		for tick in range(1, 61):
			await physics_frame
			for fighter in arena.fighters:
				_check_standing(fighter, arena.get_node("Glade/Floor"), tick)
			if tick == 15 or tick == 60:
				_check_framing(arena)
			if failed:
				break
		if not failed:
			print("[GLADE_MATCH] %d Hz upright for 60 ticks" % rate)
			await _check_controls(arena, rate)
		arena.free()
		if failed:
			quit(1)
			return
	await _check_entry()
	if not failed:
		print("[GLADE_MATCH] PASS")
	quit(1 if failed else 0)


func _check_standing(fighter: Fighter, floor_body: StaticBody3D, tick: int) -> void:
	var label := "%s tick %d " % [fighter.name, tick]
	for body in fighter.bodies.values():
		_check(body.global_transform.is_finite() and body.linear_velocity.is_finite()
				and body.angular_velocity.is_finite(), label + body.name)
	var hip := fighter.pelvis.global_position
	var ray := PhysicsRayQueryParameters3D.create(hip, hip + Vector3.DOWN, Fighter.WORLD)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	_check(fighter.grounded and hit.get("collider") == floor_body
			and hip.y - hit.position.y > 0.70, label + "lost floor")
	_check(fighter.bodies.Head.global_position.y > hip.y + 0.5
			and fighter.bodies.Torso.global_basis.y.y > 0.9, label + "collapsed")
	var rig := fighter.get_node("Fighter%s" % fighter.name) as Node3D
	var head := rig.get_node("Pelvis/Torso/Head") as Node3D
	if tick == 15:
		var feature := "SplitCollar" if fighter.name == &"P1" else "ConicalHat"
		var shell := rig.find_child(feature, true, false) as MeshInstance3D
		_check(shell != null and shell.material_override.get_shader_parameter("match_fill") > 0.0,
				label + "outfit and fighter lighting")
		var sun: DirectionalLight3D = floor_body.get_node("../Sun")
		var light: Vector3 = shell.material_override.get_shader_parameter(
				"sun_direction") if shell else Vector3.ZERO
		_check(light.is_equal_approx(sun.global_basis.z.normalized()), label + "rim direction")
		for side in ["L", "R"]:
			var patch := rig.get_node("ContactShadow" + side) as MeshInstance3D
			_check(patch.visible and patch.material_override.get_shader_parameter("strength") > 0.35,
					label + "missing foot shadow " + side)
	var toward := -1 if fighter.name == &"P1" else 1
	_check(head.global_transform.is_finite() and head.global_basis.z.x * toward > 0.6
			and head.global_position.distance_to(fighter.bodies.Head.global_position) < 0.23,
			label + "visual head detached or facing away")


func _check_framing(arena: Node) -> void:
	var scale := Vector2(640, 360) / root.get_visible_rect().size
	var camera: Camera3D = arena.camera
	var origin := camera.unproject_position(Vector3.ZERO) * scale
	_check(origin.distance_to(Vector2(425, 260)) < 5, "Glade [05] path projection %s" % origin)
	for i in 2:
		var fighter: Fighter = arena.fighters[i]
		var rig := fighter.get_node("Fighter%s" % fighter.name) as Node3D
		var hips := rig.get_node("Pelvis") as Node3D
		var torso := hips.get_node("Torso") as Node3D
		var lead := "R" if i == 0 else "L"
		var hand := torso.find_child("Hand" + lead, true, false) as Node3D
		var foot := hips.find_child("Foot" + lead, true, false) as Node3D
		_check(hips.global_basis.z.x * fighter.facing > 0.7
				and torso.global_basis.z.x * fighter.facing > 0.8
				and hand.global_position.y > torso.global_position.y + 0.15
				and (hand.global_position.x - torso.global_position.x) * fighter.facing > 0.22
				and foot.global_position.z < -0.06, fighter.name + " angled guard")
		var head: Vector3 = fighter.bodies.Head.global_position
		var marker: Vector2 = arena.hud._markers.get(i + 1, Vector2.INF) * scale
		var projected := camera.unproject_position(head) * scale
		_check(absf(marker.x - (534 if i == 0 else 87)) < 6
				and absf(marker.x - projected.x) < 3 and marker.y < projected.y - 20,
				"player %d pointer %s head %s" % [i + 1, marker, projected])
		_check(arena.hud.health[i] == 1 and arena.hud.chi[i] == 1, "opening HUD")


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check_controls(arena: Node, rate: int) -> void:
	var opening: Vector3 = arena.camera.global_position
	_tap(KEY_F)
	_tap(KEY_K)
	await physics_frame
	_check(arena.fighters[0].action == &"punch" and arena.fighters[1].action == &"kick",
			"independent keyboard attacks")
	_tap(KEY_B)
	_check(arena.bot_enabled, "enable bot")
	for tick in range(rate * 4):
		await physics_frame
		if tick == rate / 8:
			for fighter in arena.fighters:
				var hips := fighter.get_node("Fighter%s/Pelvis" % fighter.name) as Node3D
				_check(absf(hips.global_basis.z.x) < 0.001, fighter.name + " guard released")
		if arena.fighters[0].health < 100:
			break
	_check(arena.fighters[0].health < 100 and arena.fighters[1].chi + arena.fighters[1].taunt_charge >= 1.3 - 1e-4, "bot hit")
	_check(arena.camera.global_position.x > opening.x + 1.0, "camera follows advancing bot")
	_check(is_equal_approx(arena.hud.health[0], arena.fighters[0].health / 100.0)
			and is_equal_approx(arena.hud.chi[1], arena.fighters[1].chi + arena.fighters[1].taunt_charge), "live HUD")
	_tap(KEY_B)
	_check(not arena.bot_enabled, "disable bot")
	arena.fighters[0].health = 0
	await physics_frame
	_check(arena.hud.scores[1] == 1 and arena.hud.banner != "KO", "KO scores without a banner")
	# Only P1 returns, about 3 s later, at another mark (duel B 4601-4781). P2 and
	# the camera play on.
	var survivor: Fighter = arena.fighters[1]
	for tick in range(rate * 4):
		await physics_frame
		if arena.fighters[0].health > 0:
			break
	_check(arena.hud.health[0] == 1 and arena.hud.scores[1] == 1, "respawn")
	_check(arena.fighters[1] == survivor, "the other fighter is not replaced")
	_check(absf(arena.fighters[0].pelvis.global_position.x - arena._spawn_point(0).x) > 1.0, "returns at another mark")
	_check(range(1, 4).any(func(k): return absf(arena.fighters[0].pelvis.global_position.x - arena._spawn_point(k).x) < .3),
			"the return is on a mark")
	_check(arena.fighters[0].chi == 1 and arena.hud.chi[0] == 1, "one orb after the return")
	for tick in range(rate / 2):
		await physics_frame
	_check(arena.fighters[0].grounded and arena.fighters[0].health == 100, "standing after the return")
	for tick in range(rate * 3 / 2):
		await physics_frame
	var scale := Vector2(640, 360) / root.get_visible_rect().size
	for i in 2:
		var fighter: Fighter = arena.fighters[i]
		_check(fighter.grounded and fighter.pelvis.global_position.y > 0.5, fighter.name + " stands after the refill")
		var projected: Vector2 = arena.camera.unproject_position(fighter.bodies.Head.global_position) * scale
		var marker: Vector2 = arena.hud._markers.get(i + 1, Vector2.INF) * scale
		_check(Rect2(0, 0, 640, 360).has_point(projected), "%s in the picture %s" % [fighter.name, projected])
		_check(absf(marker.x - projected.x) < 3 and marker.y < projected.y - 20,
				"player %d pointer after refill %s head %s" % [i + 1, marker, projected])


func _check_entry() -> void:
	var main := MAIN.instantiate()
	root.add_child(main)
	await process_frame
	_check(main.menu.visible and main.menu.STAGES[main.menu.stage_index] == "Glade", "boot menu")
	for step in 3:
		_tap(KEY_ENTER)
	await physics_frame
	_check(not main.menu.visible and main.has_node("GladeMatch"), "confirm Glade")
	_tap(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(main.menu.visible and not main.has_node("GladeMatch"), "return to menu")
	main.free()
