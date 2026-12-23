extends SceneTree
## Fixed 15 fps, 120 Hz Jolt. The opening placements are controlled like
## bot_equipment_test. P1 must obtain the physical grip through its own input.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Gear := preload("res://scripts/ai/bot_pickups.gd")
const SHOTS := [
	["glade", -3.5, &"staff"],
	["village", -4.3, &"gold_pot"],
	["windmill", 7.0, &"gold_pot"],
	["whale_restaurant", -3.5, &"crate"],
	["lion_temple", -7.25, &"fish"],
	["staring_forest", 3.35, &"shuriken"],
	["city_park", -3.5, &"clay_pot"],
	["ninja_hideout", -3.5, &"nunchaku"],
]
const TILE := Vector2i(960, 540)
const GUTTER := Vector2i(8, 8)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sheet := Image.create_empty(2 * TILE.x + GUTTER.x, 4 * TILE.y + 3 * GUTTER.y, false, Image.FORMAT_RGB8)
	sheet.fill(Color("191919"))
	var failures := 0
	for i in SHOTS.size():
		var shot: Array = SHOTS[i]
		var frame := await _capture(shot[0], shot[1], shot[2])
		if not frame:
			printerr("[BOTEQ] FAIL no grip in ", shot[0])
			failures += 1
			continue
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, TILE), Vector2i(i % 2, i / 2) * (TILE + GUTTER))
	if not failures:
		var path := ProjectSettings.globalize_path("res://../compare/bot_ai/equipment.jpg")
		if sheet.save_jpg(path, .96) != OK:
			failures += 1
		print("[BOTEQ] ", path)
	quit(1 if failures else 0)


func _capture(stage: String, x: float, kind: StringName) -> Image:
	var arena := MATCH.instantiate()
	arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.bot_seed = 2
	arena.bot_difficulty[0] = 2
	root.add_child(arena)
	await physics_frame
	var side := -signf(x)
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for i in 2:
		var at := Vector3(x + i * side * 3.5, 1.2, 0)
		var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.4, ActiveRagdollFighter.WORLD))
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = floor_hit.position
	arena._spawn_pair()
	for tick in 24:
		await physics_frame
	arena.bot_seats.assign([0])
	var f: ActiveRagdollFighter = arena.fighters[0]
	var item: WeaponProp = Gear.ITEMS[kind].instantiate()
	item.position = f.position + Vector3(.5 * side, .3, 0)
	arena.add_child(item)
	var result: Image
	for draw in 32:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(item):
			break
		if item.holder != f:
			continue
		var melee := kind in [&"staff", &"nunchaku", &"fish"]
		if (melee and f._weapon_clock >= 7) or (not melee and f.action == &"throw"):
			result = root.get_texture().get_image()
			print("[BOTEQ] ", stage, " P1 ", kind, " ", arena._brains[0].state, " ", f.action, " ", f.frame)
			break
	arena.free()
	return result
