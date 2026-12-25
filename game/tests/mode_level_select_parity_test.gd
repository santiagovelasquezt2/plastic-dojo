extends SceneTree
## Mode/Level card parity (GAP-088, 090, 299). Drives the card with pad events.

const Menu := preload("res://scripts/ui/mode_level_select.gd")
const MENU_SCENE := preload("res://scenes/ui/mode_level_select.tscn")
const STAGES := ["Whale Restaurant", "Lion Temple", "Glade", "Staring Forest",
		"Village", "City Park", "Windmill", "Ninja Hideout"]
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
# research/reference/stages.md section 1.2.
const ALLOWED := [[0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 3], [0, 1, 2, 3],
		[0, 2, 3], [0, 1], [0, 1, 2, 3], [0, 1, 2]]

var _checks := 0
var _failures := 0
var _log: Array = []
var _menu: Menu


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool, reason: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		printerr("[MODE_LEVEL] FAIL ", reason)


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await physics_frame
	await process_frame


func _down() -> void:
	await _tap(JOY_BUTTON_DPAD_DOWN)


func _accept() -> void:
	await _tap(JOY_BUTTON_B) # Circle selects.


func _back() -> void:
	await _tap(JOY_BUTTON_A) # Cross backs out.


func _run() -> void:
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	print("[MODE_LEVEL] Physics %d Hz" % Engine.physics_ticks_per_second)
	_menu = MENU_SCENE.instantiate()
	root.add_child(_menu)
	_menu.select_character_requested.connect(func(setup): _log.append(["handoff", setup]))
	_menu.confirmed.connect(func(stage, mode, team, seconds, limit, damage):
		_log.append(["confirmed", [stage, mode, team, seconds, limit, damage]]))
	await process_frame
	await _names_and_matrix()
	await _rules()
	await _handoff()
	_menu.free()
	await process_frame
	if _failures == 0:
		print("[MODE_LEVEL] PASS %d checks" % _checks)
	quit(int(_failures > 0))


func _names_and_matrix() -> void:
	_expect(Menu.STAGES == STAGES, "reference stage names and order")
	_expect(Menu.MODES == MODES, "mode names and order")
	for i in STAGES.size():
		_expect(_menu.stage_index == i, "stage carousel %s" % STAGES[i])
		_expect(ResourceLoader.exists(Menu.stage_path(_menu.match_setup().stage)), "scene for %s" % STAGES[i])
		await _accept()
		_expect(_menu.page == Menu.Page.MODE, "mode page")
		var seen := []
		for _n in ALLOWED[i].size():
			seen.append(_menu.mode_index)
			await _down()
		_expect(seen == ALLOWED[i] and _menu.mode_index == 0, "modes on %s %s" % [STAGES[i], seen])
		await _back()
		await _down()
	_expect(_menu.stage_index == 0, "stage wrap")
	var summaries := {}
	await _accept()
	for i in MODES.size():
		_expect(not _menu.rules_summary().is_empty(), "summary %s" % MODES[i])
		summaries[_menu.rules_summary()] = true
		await _down()
	_expect(summaries.size() == MODES.size(), "each mode has its own summary")
	await _back()
	# A mode that the stage does not offer must not survive Level accept.
	_menu.stage_index = STAGES.find("Glade")
	_menu.mode_index = MODES.find("Capture the Fish")
	await _accept()
	_expect(_menu.match_setup().mode == "Deathmatch", "Glade rejects Capture the Fish")
	await _back()
	_menu.stage_index = 0


## Open the sheet for one mode from the Level page (Whale offers all four).
func _open(mode: int) -> void:
	await _accept()
	while _menu.mode_index != mode:
		await _down()
	await _accept()
	_expect(_menu.page == Menu.Page.SETTINGS and _menu.setting == 0, "settings %s" % MODES[mode])


func _close() -> void:
	await _back()
	await _back()


func _rules() -> void:
	for mode in MODES.size():
		await _open(mode)
		var rows := 4 if mode in [0, 2] else 3
		for _n in rows:
			await _down()
		_expect(_menu.setting == 0, "%s has %d rows" % [MODES[mode], rows])
		var before := _menu.match_setup()
		_expect(not before.team and before.seconds == 180 and before.score_limit == 0
				and not before.damage_scoring and before.allow_player_in_basket, "defaults")
		# Team/FFA both ways.
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		_expect(_menu.match_setup().team, "%s team" % MODES[mode])
		await _tap(JOY_BUTTON_DPAD_LEFT)
		_expect(not _menu.match_setup().team, "%s free for all" % MODES[mode])
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		await _down()
		var times := []
		for _n in 5:
			times.append(_menu.match_setup().seconds)
			await _tap(JOY_BUTTON_DPAD_RIGHT)
		_expect(times == [180, 240, 300, 900, 120], "time presets %s" % [times])
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		await _down()
		await _tap(JOY_BUTTON_DPAD_LEFT)
		_expect(_menu.match_setup().score_limit == 0, "score floor")
		var limits := [0]
		for _n in 7:
			await _tap(JOY_BUTTON_DPAD_RIGHT)
			limits.append(_menu.match_setup().score_limit)
		_expect(limits == [0, 1, 2, 3, 4, 5, 10, 10], "score limits %s" % [limits])
		if rows == 4:
			await _down()
			await _tap(JOY_BUTTON_DPAD_RIGHT)
		var changed := _menu.match_setup()
		_expect(changed.damage_scoring == (mode == 0), "%s damage scoring" % MODES[mode])
		_expect(changed.allow_player_in_basket == (mode != 2), "%s basket" % MODES[mode])
		await _back()
		_expect(_menu.page == Menu.Page.MODE, "cancel closes sheet")
		var after := _menu.match_setup()
		_expect(not after.team and after.seconds == 180 and after.score_limit == 0
				and not after.damage_scoring and after.allow_player_in_basket, "cancel restores")
		await _back()


func _handoff() -> void:
	_log.clear()
	await _open(0)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_expect(_log.is_empty(), "no handoff before Accept")
	await _accept()
	_expect(_log.size() == 2 and _log[0][0] == "handoff" and _log[1][0] == "confirmed",
			"one handoff, then the host signal")
	if _log.size() == 2:
		_expect(_log[0][1] == {stage = "Whale Restaurant", stage_index = 0, mode = "Deathmatch",
				mode_index = 0, team = true, seconds = 180, score_limit = 0,
				damage_scoring = false, allow_player_in_basket = true}, "handoff payload %s" % [_log[0][1]])
		_expect(_log[1][1] == ["Whale Restaurant", "Deathmatch", true, 180, 0, false], "host payload")
	_expect(_menu.page == Menu.Page.MODE, "sheet retracts to Mode")
	await _close()
