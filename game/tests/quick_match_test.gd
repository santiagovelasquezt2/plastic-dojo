extends SceneTree
## Drive Quick Match through the viewport, then run the actual GladeMatch
## host and its BotBrains. Use a short clock in the exhaustive matrix and
## full physics frames for the default, lobby, rematch and ownership probes.
const MAIN := preload("res://scenes/main.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const DOWN := JOY_BUTTON_DPAD_DOWN
const UP := JOY_BUTTON_DPAD_UP
const RIGHT := JOY_BUTTON_DPAD_RIGHT
const LEFT := JOY_BUTTON_DPAD_LEFT
const PLAY := JOY_BUTTON_A
const BACK := JOY_BUTTON_B
const START := JOY_BUTTON_START
const HOST := 3
const QUICK := JOY_BUTTON_RIGHT_SHOULDER # R1 on the Multiplayer page
var pads: Front.Router
var host: Node
var title: Front.Title
var cases := 0
var failures := 0
var rounds := 0
# Build workers can reuse a PID after a timed-out run with a saved round.
var scratch := DirAccess.create_temp("dojo-quick-")
var path := scratch.get_current_dir().path_join("input.cfg")


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures < 25:
			printerr("[QUICK] FAIL ", what)


func _tap(button: JoyButton, device := HOST) -> void:
	pads.simulate_button(device, button, true)
	pads.simulate_button(device, button, false)


## The Main Menu keeps the 5 console lines, so Quick Match is not one of them.
## The couch front end offers it from the Multiplayer page (R1).
func _open_quick(device := HOST) -> void:
	_check(title.visible and title.cursor == Front.Title.Item.MULTIPLAYER and not title.quick.visible,
			"Main Menu on MULTIPLAYER")
	_tap(PLAY, device)
	_check(host.menu.visible and not title.visible and host.menu.page == Menu.Page.LEVEL, "Multiplayer page")
	_tap(QUICK, device)
	_check(title.visible and title.quick.visible and not host.menu.visible, "R1 opens Quick Match")


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	pads = root.get_node("Pads")
	pads.swap_confirm_back = false
	pads.simulate_connect(0, "Xbox Controller")
	pads.simulate_connect(HOST, "DualSense")
	host = MAIN.instantiate()
	root.add_child(host)
	host.begin_title()
	title = host.front.title
	title.quick.settings_path = path
	_tap(START)
	_check(pads.seat_device(0) == HOST and title.cursor == 0, "any-pad P1")
	var seen := {}
	for seed_value in range(1, 81):
		title.quick.seed_value = seed_value
		var stage := title.quick.resolve_stage()
		_check(stage == title.quick.resolve_stage() and stage in range(Menu.STAGES.size()), "repeatable random")
		seen[stage] = true
	_check(seen.size() == Menu.STAGES.size(), "random visits every stage")
	_open_quick()
	_tap(BACK)
	_check(not title.quick.visible and host.menu.visible and not title.visible, "Back returns to Multiplayer")
	_tap(QUICK)
	_check(title.quick.visible, "reopen Quick Match")
	_tap(PLAY)
	var arena: Arena = host.get_node("GladeMatch")
	_check(arena.player_count == 2 and arena.bot_seats == [1] and arena.bot_difficulty[1] == 1
			and arena.mode_name == "Deathmatch" and arena.bot_seed == 80, "two-press defaults")
	await _rematch(arena, HOST)
	await _party()
	await _matrix()
	_check(rounds == 480, "3 lineups x 5 tiers x 8 stages x 4 modes")
	host.free()
	for seat in 4:
		pads.leave(seat)
		pads.simulate_disconnect(seat)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	await process_frame
	if failures == 0:
		print("[QUICK] PASS %d cases" % cases)
	else:
		printerr("[QUICK] FAIL %d of %d" % [failures, cases])
	quit(int(failures > 0))


func _rematch(arena: Arena, device: int) -> void:
	var original := [arena.seat_config, arena.mode_name, arena.stage.scene_file_path,
			arena.team, arena.bot_seed, arena.seconds, arena.score_limit, arena.damage_scoring]
	var devices := []
	for seat in arena.player_count:
		devices.append(pads.seat_device(seat))
	var guest: int = devices[1]
	if guest >= 0:
		pads.simulate_button(guest, RIGHT, true)
		pads.simulate_motion(guest, JOY_AXIS_LEFT_Y, .8)
		_check(not pads.get_move(1).is_zero_approx(), "guest holds input")
	arena.mode.remaining = 1.1
	var acted := {}
	for tick in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		for seat in arena._brains:
			var brain = arena._brains[seat]
			if brain.move != 0 or brain.button != &"" or brain.pose:
				acted[seat] = true
		if arena.hud.result >= 0:
			break
	_check(arena.hud.result >= 0 and not arena.is_physics_processing(), "result waits for selection")
	for seat in arena.bot_seats:
		_check(acted.has(seat), "live bot acted %d" % seat)
	if guest >= 0:
		pads.simulate_button(guest, RIGHT, false)
		pads.simulate_motion(guest, JOY_AXIS_LEFT_Y, 0)
		_tap(DOWN, guest)
		_check(pads.get_move(1).is_zero_approx() and arena.hud.controller.cursor == 0,
				"guest releases clear without taking over results")
	_tap(PLAY, device)
	for frame in 3:
		await process_frame
	var again: Arena = host.get_node_or_null("GladeMatch")
	_check(again != null and not is_instance_valid(arena), "fresh rematch")
	if not again:
		return
	_check(original == [again.seat_config, again.mode_name, again.stage.scene_file_path,
			again.team, again.bot_seed, again.seconds, again.score_limit, again.damage_scoring], "rematch configuration")
	for seat in devices.size():
		_check(devices[seat] == pads.seat_device(seat), "rematch owner %d" % seat)
	_tap(START, device)
	_tap(BACK, device)
	await process_frame
	await process_frame
	_check(title.visible and not paused and not host.has_node("GladeMatch"), "pause exit")


## Players lives on the Multiplayer page (Triangle), not on the Main Menu.
func _open_players(device := HOST) -> void:
	_check(title.visible and title.cursor == Front.Title.Item.MULTIPLAYER, "Main Menu on MULTIPLAYER")
	_tap(PLAY, device)
	_check(host.menu.visible and not title.visible, "Multiplayer page")
	_tap(JOY_BUTTON_Y, device)


func _party() -> void:
	_open_players()
	var panel = host.menu.controllers
	_check(panel.players and panel.levels == [1, 1, 1, 1], "lobby defaults")
	_tap(PLAY)
	var duel: Arena = host.get_node("GladeMatch")
	_check(duel.player_count == 4 and duel.bot_seats == [1, 2, 3], "one press to fill")
	await _rematch(duel, HOST)
	_open_players()
	for seat in range(1, 4):
		_check(panel.cursor == seat, "select CPU")
		for i in 5:
			_tap(RIGHT)
			_check(panel.levels[seat] == (i + 2) % 5, "cycle all tiers")
		for i in seat:
			_tap(RIGHT)
		_tap(DOWN)
	_check(panel.levels == [1, 2, 3, 4], "individual levels")
	for device in [1, 2]:
		pads.simulate_connect(device, "Xbox Controller")
	for device in 3:
		_tap(DOWN, device)
		_check(pads.seat_device(device + 1) < 0, "navigation never joins")
		_tap(START if device % 2 else PLAY, device)
		_check(pads.seat_device(device + 1) == device, "replace CPU")
		_tap(PLAY, device)
		_check(panel.players, "guest cannot start")
	_tap(BACK, 1)
	_check(pads.seat_device(2) < 0 and panel.levels[2] == 3, "leaving restores CPU tier")
	_tap(START, 1)
	_check(pads.seat_device(2) == 1, "fill first gap")
	_tap(BACK, 1)
	_tap(BACK, 2)
	_tap(START)
	var party: Arena = host.get_node("GladeMatch")
	_check(party.bot_seats == [2, 3] and party.bot_difficulty == [1, 2, 3, 4], "mixed roster")
	await _rematch(party, HOST)
	_open_players()
	_check(panel.players, "lobby reopened")
	_tap(BACK)
	_check(panel.owner_seat == 1 and pads.seat_device(0) < 0, "host can leave")
	_check(pads.join_keyboard(0), "keyboard guest takes vacant P1")
	_tap(JOY_BUTTON_Y, 0)
	_check(not panel.visible and host.menu.visible and host.menu.page == Menu.Page.LEVEL, "Done returns to Multiplayer")
	_tap(QUICK, 0)
	_check(title.quick.visible, "guest host opens Quick Match")
	_tap(PLAY, 0)
	var borrowed: Arena = host.get_node("GladeMatch")
	_check(pads.seat_device(0) == 0 and not borrowed.keyboard_p1 and borrowed.bot_seats == [1],
			"new host gets Quick Match P1")
	await _rematch(borrowed, 0)
	_check(pads.seat_device(1) == 0 and panel.owner_seat == 1, "restore guest's seat")
	_check(0 in pads.keyboard_seats, "restore keyboard guest after rematch")
	_tap(BACK, 0)
	_tap(START)
	_check(title.cursor == Front.Title.Item.MULTIPLAYER and pads.seat_device(0) == HOST, "return to Main Menu")


func _matrix() -> void:
	var quick := title.quick
	var previous := [1, 1, -1]
	for stage in Menu.STAGES.size():
		# Retain the PackedScene between trials so meshes stay in cache.
		var level := load(Menu.stage_path(Menu.STAGES[stage]))
		for game in Menu.MODES.size():
			for count in range(1, 4):
				for tier in 5:
					_open_quick()
					_check(quick.visible and previous == [quick.count, quick.difficulty, quick.stage], "remember settings")
					for i in posmod(count - quick.count, 3):
						_tap(RIGHT)
					_tap(DOWN)
					for i in posmod(tier - quick.difficulty, 5):
						_tap(RIGHT)
					_tap(DOWN)
					for i in posmod(stage - quick.stage, Menu.STAGES.size() + 1):
						_tap(RIGHT)
					_tap(DOWN)
					for i in game:
						_tap(RIGHT)
					var seed_value := quick.seed_value
					_tap(PLAY)
					previous = [count, tier, stage]
					var arena: Arena = host.get_node("GladeMatch")
					var label := "%dP %s %s %d" % [count + 1, Menu.STAGES[stage], Menu.MODES[game], tier]
					_check(arena.mode_name == Menu.MODES[game] and arena.stage.scene_file_path == level.resource_path, label)
					_check(arena.bot_seats == range(1, count + 1) and arena.player_count == count + 1
							and arena.bot_seed == seed_value and pads.seat_device(0) == HOST, label + " lineup")
					# Allow each tier's reaction queue to drain at the real
					# Jolt rate. Only fast-forward the winner camera hold.
					arena.mode.remaining = Arena.Brain.Profiles.LEVELS[tier].reaction * 1.12 + .17
					var acted := {}
					for tick in Engine.physics_ticks_per_second:
						await physics_frame
						for seat in arena._brains:
							var brain = arena._brains[seat]
							if brain.move != 0 or brain.button != &"" or brain.pose:
								acted[seat] = true
						if arena.mode.winner >= 0:
							arena._physics_process(1.0)
							break
					_check(arena.mode.winner >= 0 and arena.hud.result >= 0, label + " timeout")
					for seat in range(1, count + 1):
						_check(acted.has(seat) and arena._brains[seat].difficulty == tier, label + " bot %d" % seat)
					_tap(BACK)
					await process_frame
					await process_frame
					_check(title.visible, "return home")
					rounds += 1
		print("[QUICK] ", Menu.STAGES[stage], " complete")
		await process_frame
