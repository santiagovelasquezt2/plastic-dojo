extends SceneTree
## Boots main.tscn and checks that the live menus draw the rendered badges and
## follow the active device. Every texture is built by a draw call, so the cache
## records what each screen asked for. With a display and `-- --shots=/dir` it
## also saves each screen.

const MAIN := preload("res://scenes/main.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Renderer := Prompts.Renderer
const MODELS := {&"playstation": "DualSense Wireless Controller", &"xbox": "Xbox Wireless Controller",
	&"generic": "USB Pad"}
const IDS := {&"playstation": 0, &"xbox": 1, &"generic": 2}

var pads: Router
var host: Node
var cases := 0
var failures := 0
var shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 25:
			printerr("[MENUBADGE] FAIL ", reason)


func _clear() -> void:
	for i in 4:
		pads.leave(i)
		pads.simulate_disconnect(i)
	pads.swap_confirm_back = false


func _use(kind: StringName) -> void:
	if kind == &"keyboard":
		var event := InputEventKey.new()
		event.keycode = KEY_SHIFT
		event.physical_keycode = KEY_SHIFT
		event.pressed = true
		root.push_input(event)
		event.pressed = false
		root.push_input(event)
	else:
		pads.simulate_button(IDS[kind], JOY_BUTTON_LEFT_STICK, true)
		pads.simulate_button(IDS[kind], JOY_BUTTON_LEFT_STICK, false)


func _settle() -> void:
	for i in 3:
		await physics_frame
		await process_frame


# Cache keys of the badges that one repaint of the whole menu asks for.
func _repaint(menu: CanvasItem) -> Array:
	await _settle()
	Renderer.clear_cache()
	menu.queue_redraw()
	await _settle()
	return Renderer.cached_keys()


func _has(keys: Array, family: StringName, button: StringName) -> bool:
	return keys.any(func(key: String) -> bool: return key.begins_with("%s/%s/" % [family, button]))


func _cap(keys: Array, caption: String) -> bool:
	return keys.any(func(key: String) -> bool: return key.begins_with("key/%s/" % caption))


func _shot(name: String) -> void:
	if shots and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	var started := Time.get_ticks_msec()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			shots = argument.trim_prefix("--shots=")
	pads = root.get_node("Pads")
	await process_frame
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	print("[MENUBADGE] Physics %d Hz" % Engine.physics_ticks_per_second)
	_clear()
	var before := root.get_child_count()
	host = MAIN.instantiate()
	root.add_child(host)
	await _settle()
	for kind: StringName in IDS:
		pads.simulate_connect(IDS[kind], MODELS[kind])

	await _main_menu()
	await _options()
	await _players()
	await _couch()
	_slots()

	host.free()
	_clear()
	Renderer.clear_cache()
	await _settle()
	_check(root.get_child_count() == before, "main scene left nodes")
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "orphan nodes")
	_check(Time.get_ticks_msec() - started < 25000, "time budget")
	if not failures:
		print("[MENUBADGE] PASS %d cases" % cases)
	quit(1 if failures else 0)


# The first screen of the booted game, switched live between devices.
func _main_menu() -> void:
	_check(host.menu.is_visible_in_tree(), "main menu visible")
	for kind: StringName in [&"keyboard", &"playstation", &"xbox", &"keyboard", &"playstation"]:
		_use(kind)
		_check(pads.prompt_kind == kind, "live device %s" % kind)
		# No forced repaint: the switch alone must redraw the footer.
		Renderer.clear_cache()
		await _settle()
		var keys := Renderer.cached_keys()
		if kind == &"keyboard":
			_check(_cap(keys, "ENTER") and _cap(keys, "ESC"), "main keyboard %s" % [keys])
			_check(not _has(keys, &"playstation", &"south") and not _has(keys, &"xbox", &"south"), "main stale pad")
		else:
			for button in [&"south", &"east", &"west", &"north"]:
				_check(_has(keys, kind, button), "main %s %s %s" % [kind, button, keys])
		await _shot("main_%s" % kind)
	_use(&"generic")
	var generic: Array = await _repaint(host.menu)
	_check(generic.is_empty(), "generic pad keeps numbered buttons %s" % [generic])


func _options() -> void:
	var menu: CanvasItem = host.menu.controllers
	menu.open()
	for kind: StringName in [&"playstation", &"xbox", &"keyboard"]:
		_use(kind)
		var keys: Array = await _repaint(menu)
		if kind == &"keyboard":
			_check(_cap(keys, "ENTER") and _cap(keys, "ESC"), "options keyboard %s" % [keys])
		else:
			_check(_has(keys, kind, &"south") and _has(keys, kind, &"east"), "options %s" % kind)
		await _shot("options_%s" % kind)
	_use(&"playstation")
	pads.swap_confirm_back = true
	var swapped := Prompts.row(pads, &"select")
	_check(swapped[0][0] == &"east" and swapped[1][0] == &"south", "swapped row")
	_check((await _repaint(menu)).size() == 2, "swapped badges")
	pads.swap_confirm_back = false


func _players() -> void:
	var menu: CanvasItem = host.menu.controllers
	menu.open(true)
	for kind: StringName in [&"playstation", &"xbox", &"keyboard"]:
		_use(kind)
		var keys: Array = await _repaint(menu)
		if kind == &"keyboard":
			_check(_cap(keys, "ENTER") and _cap(keys, "TAB"), "players keyboard %s" % [keys])
			# The 46 unit "Press" badge in an empty well.
			_check("key/ENTER/92" in keys, "empty well keycap %s" % [keys])
		else:
			_check("%s/south/92/0" % kind in keys, "empty well %s %s" % [kind, keys])
			_check(_has(keys, kind, &"start"), "players %s Done" % kind)
		await _shot("players_%s" % kind)
	menu.players = false
	menu.hide()
	pads.auto_join = true


func _couch() -> void:
	var menu: CanvasItem = host.menu.controllers
	menu.couch = true
	menu.owner_seat = -1
	menu.open(true)
	for kind: StringName in [&"playstation", &"xbox", &"keyboard"]:
		_use(kind)
		var keys: Array = await _repaint(menu)
		# The CPU / None toggle sits under the selected empty seat.
		if kind == &"keyboard":
			_check(_cap(keys, "R"), "couch keyboard toggle %s" % [keys])
		else:
			_check(_has(keys, kind, &"west"), "couch %s toggle %s" % [kind, keys])
		await _shot("couch_%s" % kind)
	menu.players = false
	menu.couch = false
	menu.hide()
	pads.auto_join = true


# Every footer token is either a badge that fits its slot or a shared glyph.
func _slots() -> void:
	for kind: StringName in [&"playstation", &"xbox", &"keyboard", &"generic", &"switch"]:
		pads.prompt_kind = kind
		for screen: StringName in Prompts.ROWS:
			for item in Prompts.row(pads, screen):
				var texture := Prompts.badge(kind, item[0], 41)
				var tag := "%s %s %s" % [kind, screen, item[0]]
				if kind in [&"generic", &"switch"]:
					_check(texture == null, tag + " shared glyph")
				elif kind == &"keyboard" or item[0] in Renderer.BUTTONS:
					_check(texture != null, tag + " badge")
