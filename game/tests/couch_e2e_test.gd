extends SceneTree
## End-to-end couch flow test driving the real main.tscn scene with simulated
## controller events only (DualSense + Xbox, Bluetooth + USB, hot-plug).
## Run with -- --windowed --review under xvfb-run + opengl3 to capture
## compare/controllers/e2e_*.png.

const MAIN := preload("res://scenes/main.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Front := preload("res://scripts/ui/title_screen_flow.gd")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const TV := preload("res://scripts/ui/tv_layout.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Glyphs := Prompts.Glyphs
const Lobby := preload("res://scripts/ui/controller_lobby.gd")
const Profiles := preload("res://scripts/ai/bot_profiles.gd")
const Router := Prompts.Router

const OUT := "res://../compare/controllers/e2e_"
const DOWN := JOY_BUTTON_DPAD_DOWN
const UP := JOY_BUTTON_DPAD_UP
const RIGHT := JOY_BUTTON_DPAD_RIGHT
const LEFT := JOY_BUTTON_DPAD_LEFT
const SOUTH := JOY_BUTTON_A
const EAST := JOY_BUTTON_B
const WEST := JOY_BUTTON_X
const NORTH := JOY_BUTTON_Y
const START := JOY_BUTTON_START
const L1 := JOY_BUTTON_LEFT_SHOULDER
const R1 := JOY_BUTTON_RIGHT_SHOULDER

# Family, Bluetooth name, USB name, SDL little-endian VID+PID hex, face labels
# [south, east, west, north], start label.
const PS5 := [&"playstation", "PS5 Controller", "DualSense Wireless Controller",
		"4c050000e60c", ["Cross", "Circle", "Square", "Triangle"], "Options"]
const XBOX := [&"xbox", "Xbox Wireless Controller", "Xbox Series X Controller",
		"5e040000130b", ["A", "B", "X", "Y"], "Menu"]
const FAMILIES := [PS5, XBOX]

var rng := RandomNumberGenerator.new()
var pads: Router
var host: Node
var title: Front.Title
var menu: Menu
var panel: Control
var cases := 0
var failures := 0
var review := false
var context := ""
var scratch := DirAccess.create_temp("dojo-couch-e2e-")
var cfg_path := scratch.get_current_dir().path_join("input.cfg")


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("[E2E] FAIL [", context, "] ", what)


func _guid(model: Array, usb: int) -> String:
	return ("03000000" if usb else "05000000") + str(model[3]) + "000000010000"


func _connect(id: int, model: Array, usb: int, serial := "") -> void:
	pads.simulate_connect(id, model[1 + usb], _guid(model, usb), 0, 0, serial)


func _disconnect(id: int) -> void:
	pads.simulate_disconnect(id)


func _tap(id: int, button: JoyButton) -> void:
	pads.simulate_button(id, button, true)
	pads.simulate_button(id, button, false)


func _confirm_btn() -> JoyButton:
	return EAST if pads.swap_confirm_back else SOUTH


func _cancel_btn() -> JoyButton:
	return SOUTH if pads.swap_confirm_back else EAST


func _confirm(id: int) -> void:
	_tap(id, _confirm_btn())


## Pad-driven Quick Match: Main Menu MULTIPLAYER -> confirm -> R1 on the page.
func _open_quick(id: int) -> void:
	_check(title.visible and title.cursor == Front.Title.Item.MULTIPLAYER, "Main Menu on MULTIPLAYER")
	_confirm(id)
	_check(host.menu.visible and not title.visible, "Multiplayer page before R1")
	_tap(id, R1)


func _cancel(id: int) -> void:
	_tap(id, _cancel_btn())


func _stick_tap(id: int, axis: JoyAxis, value: float) -> void:
	pads.simulate_motion(id, axis, value)
	pads.simulate_motion(id, axis, 0.0)


func _clear_pads() -> void:
	for seat in 4:
		pads.leave(seat)
	for id in 12:
		pads.simulate_disconnect(id)
	pads.swap_confirm_back = false
	pads.match_hints = false
	pads.rumble_enabled = true
	pads.rumble_intensity = 1.0
	pads.deadzone = 0
	pads.overscan = 2


func _assert_no_keyboard(tag: String) -> void:
	_check(pads.keyboard_seats.is_empty(), tag + " no keyboard seats")
	if pads.has_pads() and pads._received_input:
		_check(pads.prompt_kind != &"keyboard", tag + " pad prompt kind (not keyboard)")


func _assert_seat_glyphs(seat: int, model: Array, expected_device: int, tag: String) -> void:
	var family: StringName = model[0]
	var faces: Array = model[4]
	var confirm_label: String = faces[1 if pads.swap_confirm_back else 0]
	var cancel_label: String = faces[0 if pads.swap_confirm_back else 1]
	_check(pads.seat_device(seat) == expected_device, "%s P%d device=%d (got %d)" % [tag, seat + 1, expected_device, pads.seat_device(seat)])
	_check(pads.remembered_kind(seat) == family, "%s P%d remembered kind %s" % [tag, seat + 1, family])
	_check(Prompts.kind_for(pads, seat) == family, "%s P%d prompt kind %s" % [tag, seat + 1, family])
	if expected_device >= 0:
		_check(pads.seat_kinds[seat] == family, "%s P%d seat_kinds %s" % [tag, seat + 1, family])
	_check(Glyphs.label(family, Prompts.button(pads, &"confirm", seat)) == confirm_label,
			"%s P%d confirm glyph %s" % [tag, seat + 1, confirm_label])
	_check(Glyphs.label(family, Prompts.button(pads, &"cancel", seat)) == cancel_label,
			"%s P%d cancel glyph %s" % [tag, seat + 1, cancel_label])
	# Combat Jump/Guard never swap with swap_confirm_back.
	var combat := Prompts.row(pads, &"combat", seat)
	_check(Glyphs.label(family, combat[0][0]) == faces[0] and Glyphs.label(family, combat[1][0]) == faces[1],
			"%s P%d combat glyphs %s/%s" % [tag, seat + 1, faces[0], faces[1]])
	_check(Glyphs.label(family, Prompts.button(pads, &"pause", seat)) == model[5],
			"%s P%d pause glyph %s" % [tag, seat + 1, model[5]])


func _assert_shared_glyphs(model: Array, screen: StringName, tag: String) -> void:
	var family: StringName = model[0]
	var faces: Array = model[4]
	var confirm_label: String = faces[1 if pads.swap_confirm_back else 0]
	var cancel_label: String = faces[0 if pads.swap_confirm_back else 1]
	_check(pads.prompt_kind == family, "%s shared prompt_kind=%s (got %s)" % [tag, family, pads.prompt_kind])
	var row := Prompts.row(pads, screen)
	_check(not row.is_empty(), "%s shared row %s non-empty" % [tag, screen])
	for entry in row:
		_check(Glyphs.label(family, entry[0]) != "?", "%s valid glyph for %s" % [tag, entry[1]])
	_check(Glyphs.label(family, Prompts.button(pads, &"confirm")) == confirm_label,
			"%s shared confirm=%s" % [tag, confirm_label])
	_check(Glyphs.label(family, Prompts.button(pads, &"cancel")) == cancel_label,
			"%s shared cancel=%s" % [tag, cancel_label])


func _boot_main(graphical := false) -> void:
	if graphical:
		change_scene_to_packed(MAIN)
		await scene_changed
		host = current_scene
		_check(host.front != null, "graphical launch opens title flow")
	else:
		host = MAIN.instantiate()
		root.add_child(host)
		host.begin_title()
	title = host.front.title
	menu = host.menu
	panel = menu.controllers
	title.settings.settings_path = cfg_path
	title.quick.settings_path = cfg_path
	panel.settings.settings_path = cfg_path
	await process_frame


func _teardown_main() -> void:
	if is_instance_valid(host):
		host.free()
	host = null
	title = null
	menu = null
	panel = null
	_clear_pads()
	await process_frame


func _run_human_combat_step(arena: Arena, device_by_seat: Dictionary, ticks: int) -> Dictionary:
	# Drive every human seat with seeded simulated pad inputs and confirm each
	# fighter responds (releases ready stance / moves / executes actions).
	var moved := {}
	var start_pos := {}
	for seat in device_by_seat:
		start_pos[seat] = arena.fighters[seat].pelvis.global_position
	var buttons := [SOUTH, WEST, NORTH, EAST, R1]
	for t in ticks:
		for seat in device_by_seat:
			var dev: int = device_by_seat[seat]
			if t % 12 == 0:
				var dir := 1.0 if ((t / 12 + seat) % 2 == 0) else -1.0
				pads.simulate_motion(dev, JOY_AXIS_LEFT_X, dir * 0.92)
			elif t % 12 == 7:
				pads.simulate_motion(dev, JOY_AXIS_LEFT_X, 0.0)
			if t % 16 == (seat * 4) % 16:
				var btn: JoyButton = buttons[rng.randi_range(0, buttons.size() - 1)]
				pads.simulate_button(dev, btn, true)
			elif t % 16 == (seat * 4 + 4) % 16:
				for btn in buttons:
					pads.simulate_button(dev, btn, false)
			if arena.mode_name == "King of the Hill" and t % 20 == 2:
				pads.simulate_motion(dev, JOY_AXIS_TRIGGER_LEFT, 0.85)
				pads.simulate_motion(dev, JOY_AXIS_LEFT_Y, -0.8)
			elif arena.mode_name == "King of the Hill" and t % 20 == 10:
				pads.simulate_motion(dev, JOY_AXIS_TRIGGER_LEFT, 0.0)
				pads.simulate_motion(dev, JOY_AXIS_LEFT_Y, 0.0)
		await physics_frame
		for seat in device_by_seat:
			var f = arena.fighters[seat]
			if arena._stances[seat].released or f.pelvis.global_position.distance_to(start_pos[seat]) > 0.05 or f.action != &"":
				moved[seat] = true
	# Release all held simulated controls cleanly.
	for seat in device_by_seat:
		var dev: int = device_by_seat[seat]
		pads.simulate_motion(dev, JOY_AXIS_LEFT_X, 0.0)
		pads.simulate_motion(dev, JOY_AXIS_LEFT_Y, 0.0)
		pads.simulate_motion(dev, JOY_AXIS_TRIGGER_LEFT, 0.0)
		for btn in buttons:
			pads.simulate_button(dev, btn, false)
	return moved


func _finish_to_results(arena: Arena, fast_hold := false) -> Dictionary:
	var acted := {}
	arena.mode.remaining = 0.35
	var max_ticks := Engine.physics_ticks_per_second * 4
	for tick in max_ticks:
		await physics_frame
		for seat in arena._brains:
			var brain = arena._brains[seat]
			if brain.move != 0 or brain.button != &"" or brain.pose:
				acted[seat] = true
		if fast_hold and arena.mode.winner >= 0 and arena.hud.result < 0:
			arena._physics_process(1.0)
		if arena.hud.result >= 0:
			break
	return acted


func _wait_for_rematch(old_arena: Arena) -> Arena:
	for _frame in 6:
		await process_frame
		var next := host.get_node_or_null("GladeMatch") as Arena
		if next != null and next != old_arena and not is_instance_valid(old_arena):
			return next
	return host.get_node_or_null("GladeMatch") as Arena


## Reference puts the 4-well Select Character card between the Rules card and the
## match (BACKLOG GAP-050; I1-dojo-menus-014..019). Each joined human confirms
## into a fighting stance, then PRESS START launches. When the Players lobby
## already chose CPUs for P2-P4, Select Character carries those wells over.
func _select_characters(device_by_seat: Dictionary, expected_ai: Array[int], tag: String) -> void:
	var selector = host.selector
	_check(selector != null and selector.is_visible_in_tree() and not menu.visible,
			tag + " Select Character open after Rules")
	if selector == null:
		return
	_check(selector.ai == expected_ai, tag + " Select Character keeps lobby CPUs %s" % [expected_ai])
	for seat in device_by_seat:
		_check(selector.human(seat) and not selector.locked[seat], tag + " P%d well joined" % (seat + 1))
		_check(not selector.can_start(), tag + " PRESS START hidden while P%d browses" % (seat + 1))
		_confirm(device_by_seat[seat])
		_check(selector.locked[seat], tag + " P%d locked in" % (seat + 1))
	_check(selector.can_start(), tag + " PRESS START shown")
	_tap(device_by_seat[0], START)
	for _frame in Engine.physics_ticks_per_second:
		await process_frame
		if host.selector == null:
			break
	_check(host.selector == null, tag + " Select Character closed on Start")


func _wait_for_menu() -> void:
	for _frame in 4:
		await process_frame
		if title.visible and not host.has_node("GladeMatch"):
			return


func _shot(label: String) -> void:
	if not review:
		return
	for _frame in 4:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_check(img != null, "capture " + label)
	if img:
		if img.get_width() > 1280 or img.get_height() > 720:
			img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		_check(img.save_png(OUT + label + ".png") == OK, "save " + label)


func _run() -> void:
	await process_frame
	Engine.physics_ticks_per_second = roundi(1.0 / root.get_process_delta_time())
	rng.seed = 20261223
	pads = root.get_node("Pads")
	_clear_pads()
	review = "--review" in OS.get_cmdline_user_args()
	if review:
		await _run_review()
	else:
		await _flow_quick_match_and_settings()
		await _flow_lobby_ps5_xbox_and_claim()
		await _flow_select_character_defaults()
		await _flow_multiplayer_all_modes()
		await _flow_seeded_quick_match_matrix()
		await _flow_host_handoff_and_title_reset()
		await _flow_seeded_couch_sessions()
	_clear_pads()
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	await process_frame
	if failures == 0:
		print("[E2E] PASS %d cases" % cases)
	else:
		printerr("[E2E] FAIL %d of %d cases" % [failures, cases])
	quit(int(failures > 0))


## Flow 1: Complete Quick Match end-to-end journey for both PS5-lead and Xbox-lead
## across BT/USB variants, mid-match hot-plug join, combat inputs, mid-match
## disconnect + transport-switch reconnect, results + Details, Rematch keeping
## seats/difficulty, Back to menu, Settings overscan adjust (0..10%), and back.
func _flow_quick_match_and_settings() -> void:
	for lead_idx in 2:
		var lead_model: Array = FAMILIES[lead_idx]
		var guest_model: Array = FAMILIES[1 - lead_idx]
		var lead_usb := lead_idx # 0=BT, 1=USB
		var guest_usb := 1 - lead_usb
		var lead_id := 2 + lead_idx * 2 # non-zero device IDs (2, 4)
		var guest_id := 5 - lead_idx * 2 # (5, 3)
		var lead_serial := "lead_%d" % lead_idx
		var guest_serial := "guest_%d" % lead_idx
		context = "quick_e2e_%s" % lead_model[0]

		# Boot to Title with zero pads first, then hot-plug lead pad on Title.
		await _boot_main()
		_check(title.visible and title.waiting and not menu.visible, "boot to title waiting")
		_check(host.front.menu_owner == -1 and Lobby.human_seats().is_empty(), "no owner at boot")
		_assert_no_keyboard("boot")

		# Hot-plug lead pad while on Title screen.
		_connect(lead_id, lead_model, lead_usb, lead_serial)
		_check(pads.pad_count() == 1 and pads.prompt_kind == lead_model[0], "title hotplug updates glyph family")
		_tap(lead_id, DOWN)
		_check(title.waiting and pads.seat_device(0) == -1, "dpad on title does not join")

		# Lead pad presses Start and joins seat 0 -> Main menu.
		_tap(lead_id, START)
		_check(title.visible and not title.waiting and title.cursor == 0, "Start joins -> main menu on Quick Match")
		_check(host.front.menu_owner == 0 and Lobby.human_seats() == [0], "seat 0 owned by lead")
		_assert_seat_glyphs(0, lead_model, lead_id, "main_menu")
		_assert_shared_glyphs(lead_model, &"select", "main_menu")
		_assert_no_keyboard("main_menu")

		# Connect guest pad on Main menu: guest must not navigate or steal seats.
		_connect(guest_id, guest_model, guest_usb, guest_serial)
		_tap(guest_id, DOWN)
		_confirm(guest_id)
		_check(title.visible and not title.quick.visible and title.cursor == 0 and pads.seat_device(1) == -1,
				"guest blocked on main menu")

		# Open Quick Match -> configure 3 bots (4 fighters) + Master Bao / Expert.
		# Quick Match is R1 on the Multiplayer page (not a Main Menu line).
		var target_bots := 3 if lead_idx == 0 else 2
		var target_diff := Profiles.Tier.MASTER_BAO if lead_idx == 0 else Profiles.Tier.EXPERT
		var target_mode := lead_idx # Deathmatch / King of the Hill
		_open_quick(lead_id)
		_check(title.quick.visible and title.quick.cursor == 0, "Quick Match opened")
		_assert_shared_glyphs(lead_model, &"quick", "quick_open")
		for _i in posmod(target_bots - title.quick.count, 3):
			_tap(lead_id, RIGHT)
		_tap(lead_id, DOWN)
		for _i in posmod(target_diff - title.quick.difficulty, Profiles.NAMES.size()):
			_tap(lead_id, RIGHT)
		_tap(lead_id, DOWN)
		# Keep Random stage on first run, explicit Windmill on second.
		var target_stage := -1 if lead_idx == 0 else Menu.STAGES.find("Windmill")
		for _i in posmod(target_stage - title.quick.stage, Menu.STAGES.size() + 1):
			_tap(lead_id, RIGHT)
		_tap(lead_id, DOWN)
		for _i in posmod(target_mode - title.quick.mode, Menu.MODES.size()):
			_tap(lead_id, RIGHT)
		_check(title.quick.count == target_bots and title.quick.difficulty == target_diff
				and title.quick.stage == target_stage and title.quick.mode == target_mode, "Quick Match selections")
		var expected_stage_idx := title.quick.resolve_stage()
		var expected_seed := title.quick.seed_value
		_confirm(lead_id)

		# Match starts.
		var arena := host.get_node_or_null("GladeMatch") as Arena
		_check(arena != null and not title.visible and pads.auto_join, "Quick Match launched")
		if arena:
			_check(arena.player_count == target_bots + 1, "fighter count matches")
			_check(arena.bot_seats == range(1, target_bots + 1), "initial CPU seats")
			_check(arena.bot_difficulty[1] == target_diff and arena.bot_difficulty[target_bots] == target_diff,
					"CPU difficulty matches")
			_check(arena.mode_name == Menu.MODES[target_mode], "mode matches")
			_check(arena.stage.scene_file_path == Menu.stage_path(Menu.STAGES[expected_stage_idx]), "stage matches")
			_check(arena.bot_seed == expected_seed, "seeded quick match")
			_assert_seat_glyphs(0, lead_model, lead_id, "quick_match_start")
			_assert_no_keyboard("quick_match_start")

			# Second pad joins mid-match and replaces CPU seat 1!
			_tap(guest_id, START if lead_idx == 0 else _confirm_btn())
			_check(pads.seat_device(1) == guest_id and 1 not in arena.bot_seats, "second pad replaces CPU mid-match")
			_assert_seat_glyphs(0, lead_model, lead_id, "after_p2_join")
			_assert_seat_glyphs(1, guest_model, guest_id, "after_p2_join")

			# Drive both human seats with simulated inputs during live physics.
			var moved := await _run_human_combat_step(arena, {0: lead_id, 1: guest_id}, 24)
			_check(moved.get(0, false) and moved.get(1, false), "both human seats respond to simulated pad inputs")

			# Mid-match disconnect of P2 -> pauses -> reconnect on switched bus & new ID -> resumes!
			var overlay = arena.hud.controller
			var rem_before := arena.mode.remaining
			_disconnect(guest_id)
			_check(paused and overlay.visible and overlay.missing == 1 and pads.disconnected(1),
					"P2 disconnect pauses with disconnect card")
			_check(pads.remembered_kind(1) == guest_model[0], "disconnected seat keeps glyph kind")
			var guest_re_id := guest_id + 3
			_connect(guest_re_id, guest_model, 1 - guest_usb, guest_serial)
			_check(not paused and not overlay.visible and pads.seat_device(1) == guest_re_id,
					"P2 reconnect on switched bus resumes")
			_check(is_equal_approx(arena.mode.remaining, rem_before), "timer stayed frozen during pause")
			_assert_seat_glyphs(0, lead_model, lead_id, "post_p2_reconnect")
			_assert_seat_glyphs(1, guest_model, guest_re_id, "post_p2_reconnect")

			# Mid-match disconnect of P1 (host) -> pauses -> reconnect on switched bus & new ID -> resumes!
			_disconnect(lead_id)
			_check(paused and overlay.visible and overlay.missing == 0 and pads.disconnected(0),
					"P1 disconnect pauses")
			var lead_re_id := lead_id + 4
			_connect(lead_re_id, lead_model, 1 - lead_usb, lead_serial)
			_check(not paused and not overlay.visible and pads.seat_device(0) == lead_re_id,
					"P1 reconnect on switched bus resumes")
			_assert_seat_glyphs(0, lead_model, lead_re_id, "post_p1_reconnect")

			# Finish match -> Results -> Details -> Rematch.
			var acted := await _finish_to_results(arena, false)
			_check(arena.hud.result >= 0 and overlay.visible and overlay.offer_rematch and not arena.is_physics_processing(),
					"results screen shown")
			for seat in arena.bot_seats:
				_check(acted.has(seat), "remaining CPU seat %d acted" % seat)
			# Host controls Results; guest cannot move cursor.
			_tap(guest_re_id, DOWN)
			_check(overlay.cursor == 0, "guest cannot navigate results")
			_tap(lead_re_id, NORTH)
			_check(overlay.details, "host opens Details")
			_cancel(lead_re_id)
			_check(not overlay.details and overlay.visible, "host closes Details")
			_assert_shared_glyphs(lead_model, &"again", "results_footer")

			# Rematch keeps seats, human/CPU split, difficulty, mode, stage.
			var snap_seats := arena.seat_config
			var snap_mode := arena.mode_name
			var snap_stage := arena.stage.scene_file_path
			_confirm(lead_re_id)
			var rematch_arena := await _wait_for_rematch(arena)
			_check(rematch_arena != null and not is_instance_valid(arena), "rematch launched fresh arena")
			if rematch_arena:
				_check(rematch_arena.seat_config == snap_seats, "rematch keeps seats & difficulty")
				_check(rematch_arena.mode_name == snap_mode and rematch_arena.stage.scene_file_path == snap_stage,
						"rematch keeps mode & stage")
				_assert_seat_glyphs(0, lead_model, lead_re_id, "rematch")
				_assert_seat_glyphs(1, guest_model, guest_re_id, "rematch")
				var moved2 := await _run_human_combat_step(rematch_arena, {0: lead_re_id, 1: guest_re_id}, 14)
				_check(moved2.get(0, false) and moved2.get(1, false), "rematch human inputs work")

				# Finish rematch -> Back to menu.
				await _finish_to_results(rematch_arena, true)
				_check(rematch_arena.hud.result >= 0 and rematch_arena.hud.controller.visible, "rematch results")
				_tap(lead_re_id, DOWN)
				_check(rematch_arena.hud.controller.cursor == 1, "select Back to menu")
				_confirm(lead_re_id)
				await _wait_for_menu()
				_check(title.visible and not title.waiting and not host.has_node("GladeMatch") and not paused,
						"returned to main menu")

			# Settings -> Adjust Screen (overscan 0%..10%) -> back to Main menu.
			# The Main Menu has 5 console lines; from cursor 0 UP wraps to the last
			# line, OPTIONS, which opens the settings panel.
			_tap(lead_re_id, UP) # wraps from 0 -> 4 (OPTIONS)
			_check(title.cursor == Front.Title.Item.OPTIONS, "cursor on OPTIONS")
			_confirm(lead_re_id)
			_check(title.settings.visible and not title.settings.pattern, "settings opened")
			_assert_shared_glyphs(lead_model, &"settings", "settings_footer")
			for _i in 4:
				_tap(lead_re_id, DOWN)
			_check(title.settings.cursor == title.settings.Row.OVERSCAN, "cursor on Adjust Screen")
			_confirm(lead_re_id)
			_check(title.settings.pattern, "Adjust Screen pattern opened")
			for step in 5:
				_stick_tap(lead_re_id, JOY_AXIS_LEFT_X, 0.9)
				var expected_step := (3 + step) % 5
				_check(pads.overscan == expected_step, "overscan step=%d" % expected_step)
				_check(title.scale.is_equal_approx(TV.factor(expected_step)), "live TV scale matches overscan")
				var check_cfg := ConfigFile.new()
				_check(check_cfg.load(cfg_path) == OK and int(check_cfg.get_value("input", "overscan_step", -1)) == expected_step,
						"overscan saved to config")
			_cancel(lead_re_id)
			_check(not title.settings.pattern and title.settings.visible, "pattern closed back to settings")
			_cancel(lead_re_id)
			_check(not title.settings.visible and title.visible and not title.waiting, "settings closed back to main menu")
			_assert_no_keyboard("after_settings")

		await _teardown_main()


## Flow 2: Players lobby with PS5 + Xbox + CPUs (second pad joins in lobby replacing
## CPU, per-seat difficulties incl. Expert & Master Bao, Play -> 4-fighter match ->
## manual pause -> identical-pad disconnect mid-match with CLAIM PROMPT -> claim &
## reconnect resumes -> Results -> Rematch -> Back to menu).
func _flow_lobby_ps5_xbox_and_claim() -> void:
	for variant in 2:
		# Variant 0: P1=PS5 #1 (anon), P2=Xbox (joins in lobby), P3=PS5 #2 (joins in lobby, anon) -> identical PS5 claim!
		# Variant 1: P1=Xbox #1 (anon), P2=PS5 (joins in lobby), P3=Xbox #2 (joins in lobby, anon) -> identical Xbox claim!
		var dup_model: Array = FAMILIES[variant]
		var other_model: Array = FAMILIES[1 - variant]
		context = "lobby_claim_%s" % dup_model[0]
		await _boot_main()

		# Connect P1 (dup_model, BT) on device 1 and press Start on Title.
		_connect(1, dup_model, 0)
		_tap(1, START)
		_check(title.visible and not title.waiting and host.front.menu_owner == 0, "host joined title")
		_assert_seat_glyphs(0, dup_model, 1, "lobby_title")

		# The Main Menu has only the 5 console lines; the Players lobby is opened
		# from the Multiplayer flow (MULTIPLAYER -> preset button).
		_check(title.cursor == Front.Title.Item.MULTIPLAYER, "MULTIPLAYER highlighted")
		_confirm(1)
		_check(menu.visible and not title.visible, "Multiplayer menu open")
		_tap(1, NORTH) # Y -> Players (preset)
		_check(panel.visible and panel.players and panel.owner_seat == 0 and not pads.auto_join, "Players lobby open")
		_check(panel.cursor == 1, "cursor highlights first CPU slot")
		_assert_shared_glyphs(dup_model, &"party", "lobby_open")

		# Hot-plug second pad (opposite family, USB) in lobby -> joins & replaces CPU seat 1!
		_connect(2, other_model, 1, "other_unit")
		_tap(2, DOWN)
		_check(pads.seat_device(1) == -1, "navigation on new pad does not join lobby")
		_tap(2, START)
		_check(pads.seat_device(1) == 2 and Lobby.human_seats() == [0, 1], "second pad joined seat 1 in lobby")
		_check(panel.cursor == 2, "lobby cursor moved past joined P2 to CPU seat 2")
		_assert_seat_glyphs(0, dup_model, 1, "lobby_2p")
		_assert_seat_glyphs(1, other_model, 2, "lobby_2p")

		# Host sets CPU seat 2 to Expert (3) and CPU seat 3 to Master Bao (4).
		for _i in 2:
			_tap(1, RIGHT) # 1 (Normal) -> 2 (Hard) -> 3 (Expert)
		_tap(1, DOWN)
		_check(panel.cursor == 3, "lobby cursor on CPU seat 3")
		for _i in 3:
			_tap(1, RIGHT) # 1 -> 2 -> 3 -> 4 (Master Bao)
		_check(panel.levels == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO], "lobby CPU tiers set")

		# Hot-plug third pad (identical anonymous dup_model on same BT transport) -> joins seat 2!
		_connect(3, dup_model, 0)
		_confirm(3)
		_check(pads.seat_device(2) == 3 and Lobby.human_seats() == [0, 1, 2], "third pad joined seat 2")
		_check(panel.cursor == 3 and panel.levels[2] == Profiles.Tier.EXPERT, "CPU tier remembered under human seat")
		_assert_seat_glyphs(0, dup_model, 1, "lobby_3p")
		_assert_seat_glyphs(1, other_model, 2, "lobby_3p")
		_assert_seat_glyphs(2, dup_model, 3, "lobby_3p")

		# Guest cannot launch from lobby.
		_confirm(2)
		_check(panel.players and not host.has_node("GladeMatch"), "guest cannot start from lobby")

		# Host starts 4-fighter match from lobby!
		_confirm(1)
		var arena := host.get_node_or_null("GladeMatch") as Arena
		_check(arena != null and not panel.visible, "4P match launched from lobby")
		if arena:
			_check(arena.player_count == 4 and arena.bot_seats == [3], "3 humans + 1 Master Bao CPU")
			_check(arena.bot_difficulty == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO],
					"match inherits per-seat difficulties")
			_assert_no_keyboard("lobby_match")

			# Drive all 3 human seats with simulated inputs!
			var moved := await _run_human_combat_step(arena, {0: 1, 1: 2, 2: 3}, 20)
			_check(moved.get(0, false) and moved.get(1, false) and moved.get(2, false),
					"all 3 human fighters respond in 4P match")

			# Manual pause by P2 (other_model) -> verify Pause/Options -> Resume.
			var overlay = arena.hud.controller
			_tap(2, START)
			_check(paused and overlay.visible and overlay.missing == -1, "P2 manual pause")
			_tap(2, START)
			_check(not paused and not overlay.visible, "P2 resumes manual pause")

			# IDENTICAL-PAD DISCONNECT MID-MATCH -> PAUSES WITH CLAIM PROMPT -> RECONNECT RESUMES!
			_disconnect(1) # P1 (dup_model) disconnects
			_disconnect(3) # P3 (dup_model) disconnects
			_check(paused and overlay.visible and overlay.missing == 0 and pads.claim_seat == -1,
					"both identical pads missing -> paused waiting")
			_check(pads.disconnected(0) and pads.disconnected(2) and not pads.disconnected(1),
					"P1 & P3 disconnected while P2 stays seated")

			# First identical pad returns on new device ID 6 (BT) -> CLAIM PROMPT opens!
			_connect(6, dup_model, 0)
			_check(paused and overlay.visible, "still paused during claim prompt")
			_check(pads.claim_seat == 0 and pads.claim_seats() == [0, 2], "claim prompt lists P1 and P3")
			_check(overlay.missing == 0, "overlay tracks highlighted claim seat 0")
			_check(Prompts.claim_text(pads).begins_with("Player 1,"), "claim text names Player 1")
			var claim_controls := Prompts.claim_controls(pads)
			_check(claim_controls.size() == 3, "claim controls show D-pad cycle + Cancel")
			_check(Glyphs.label(dup_model[0], claim_controls.back()[0]) == dup_model[4][1],
					"claim cancel glyph matches family")

			# Cycle highlight to P3 using D-pad Right, then claim P3 with South button!
			_tap(6, RIGHT)
			_check(pads.claim_seat == 2 and overlay.missing == 2, "D-pad Right cycles claim to Player 3")
			_check(Prompts.claim_text(pads).begins_with("Player 3,"), "claim text updates to Player 3")
			_tap(6, SOUTH)
			_check(pads.seat_device(2) == 6 and not pads.is_claimant(6), "first returning pad claimed seat 2")
			_check(not pads.is_pressed(2, &"jump"), "claim press does not leak jump action")
			_check(paused and overlay.visible and overlay.missing == 0 and pads.claim_seat == -1,
					"still paused waiting for P1")

			# Second identical pad returns on device ID 7 (USB) -> must still claim P1 explicitly!
			_connect(7, dup_model, 1)
			_check(paused and pads.claim_seat == 0 and overlay.missing == 0,
					"last ambiguous pad triggers explicit P1 claim prompt")
			# Test Cancel + Try again on claim prompt!
			_cancel(7)
			_check(pads.claim_cancelled and paused and pads.disconnected(0), "cancel pauses claim without freeing seat")
			_confirm(7)
			_check(not pads.claim_cancelled and pads.claim_seat == 0, "confirm reopens claim prompt")
			# Now claim P1!
			_tap(7, WEST)
			_check(not paused and not overlay.visible and pads.claim_seat == -1, "final claim resumes match")
			_check(not pads.is_pressed(0, &"punch"), "claim press does not leak punch action")
			_assert_seat_glyphs(0, dup_model, 7, "post_claim")
			_assert_seat_glyphs(1, other_model, 2, "post_claim")
			_assert_seat_glyphs(2, dup_model, 6, "post_claim")

			# Finish match -> Results -> Rematch keeps seats & tiers -> Back to menu!
			var acted := await _finish_to_results(arena, true)
			_check(arena.hud.result >= 0 and overlay.visible and acted.has(3), "Master Bao CPU acted & results open")
			_confirm(7) # P1 (device 7) confirms Rematch!
			var again := await _wait_for_rematch(arena)
			_check(again != null and again.player_count == 4 and again.bot_seats == [3]
					and again.bot_difficulty == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO],
					"rematch after claim preserves seats & Master Bao tier")
			_assert_seat_glyphs(0, dup_model, 7, "post_claim_rematch")
			_assert_seat_glyphs(1, other_model, 2, "post_claim_rematch")
			_assert_seat_glyphs(2, dup_model, 6, "post_claim_rematch")
			await _finish_to_results(again, true)
			_cancel(7) # Back to menu
			await _wait_for_menu()
			_check(title.visible and not title.waiting and not host.has_node("GladeMatch"), "back to main menu")

		await _teardown_main()


## Flow 2b: Without visiting the Players lobby, Select Character starts AI Setup
## at None (I1-dojo-menus-019), keeps PRESS START hidden with one locked human,
## and Back returns cleanly to the Rules sheet.
func _flow_select_character_defaults() -> void:
	context = "select_character_defaults"
	await _boot_main()
	_connect(0, PS5, 0, "sel_ps5")
	_tap(0, START)
	for _i in posmod(Front.Title.Item.MULTIPLAYER - title.cursor, Front.Title.CHOICES.size()):
		_tap(0, DOWN)
	_confirm(0) # Main Menu -> Multiplayer (no Players lobby -> front.party == false)
	_check(not host.front.party, "Multiplayer without lobby keeps party=false")
	_confirm(0) # Stage -> Mode
	_confirm(0) # Mode -> Rules
	_confirm(0) # Rules -> Select Character
	var selector = host.selector
	_check(selector != null and selector.is_visible_in_tree() and not menu.visible,
			"Select Character open without lobby")
	if selector != null:
		_check(selector.ai == [-1, -1, -1, -1], "AI Setup defaults to None without lobby")
		_check(not selector.can_start(), "PRESS START hidden while sole human browses")
		_confirm(0)
		_check(selector.locked[0] and not selector.can_start(), "PRESS START hidden with only 1 combatant")
		_tap(0, NORTH)
		_check(selector.ai_open and selector._rows == [1, 2, 3] and selector._draft == [-1, -1, -1, -1],
				"Dummy AI modal lists P2-P4 as None")
		_cancel(0)
		_check(not selector.ai_open, "Dummy AI modal closed on Cancel")
		# Verify swap_confirm_back (Circle/B confirms, Cross/A cancels) on Select Character.
		pads.swap_confirm_back = true
		_cancel(0) # Cross/A unlocks P1
		_check(not selector.locked[0], "swapped Back unlocks confirmed player")
		_confirm(0) # Circle/B re-locks P1
		_check(selector.locked[0], "swapped Confirm locks player")
		pads.swap_confirm_back = false
		# Joining P2 + adding two CPUs then disconnecting must block PRESS START
		# (neither a disconnected human nor 0 connected humans may launch).
		_connect(1, XBOX, 1, "sel_xbox")
		_confirm(1) # joins P2
		_check(selector.human(1) and not selector.locked[1] and not selector.can_start(),
				"P2 joining blocks PRESS START while browsing")
		_tap(0, NORTH) # _rows == [2, 3], cursor starts on P3
		_tap(0, RIGHT) # P3 -> Easy
		_tap(0, DOWN) # row P4
		_tap(0, RIGHT) # P4 -> Easy
		_confirm(0)
		_check(selector.ai == [-1, -1, 0, 0] and not selector.can_start(),
				"carried/added CPUs do not override browsing P2")
		_confirm(1)
		_check(selector.locked[1] and selector.can_start(), "all connected humans locked enables PRESS START")
		_disconnect(1)
		_check(not selector.locked[1] and not selector.can_start(),
				"disconnected P2 blocks PRESS START even with CPUs")
		_disconnect(0)
		_check(not selector.can_start(), "0 connected humans blocks PRESS START even with 2 CPUs")
		_connect(0, PS5, 0, "sel_ps5")
		_connect(1, XBOX, 1, "sel_xbox")
		_check(not selector.locked[0] and not selector.locked[1] and not selector.can_start(),
				"reconnected humans must re-confirm")
		_cancel(1) # P2 leaves well
		_cancel(0)
		for _frame in Engine.physics_ticks_per_second:
			await process_frame
			if host.selector == null:
				break
		_check(host.selector == null and menu.visible and menu.page == Menu.Page.SETTINGS,
				"Back from Select Character returns to Rules sheet")
	await _teardown_main()


## Flow 3: Multiplayer menu flow across ALL FOUR MODES (Deathmatch, King of the Hill,
## Capture the Fish, Dodgeball), opening Players lobby from Multiplayer, toggling
## rules (Teams, Time, Score Limit, Damage Scoring), running matches + mid-match
## hot-plug disconnect/reconnect + Rematch + Back to menu.
func _flow_multiplayer_all_modes() -> void:
	context = "multiplayer_all_modes"
	await _boot_main()

	# P1 = PS5 (BT, id 0), P2 = Xbox (USB, id 1).
	_connect(0, PS5, 0, "mp_ps5")
	_connect(1, XBOX, 1, "mp_xbox")
	_tap(0, START)
	_check(title.visible and not title.waiting and host.front.menu_owner == 0, "mp host joined")
	_assert_seat_glyphs(0, PS5, 0, "mp_start")

	# Pick different stages for each of the 4 modes.
	var mode_stages := ["Glade", "Lion Temple", "Windmill", "Village"]
	for mode_idx in Menu.MODES.size():
		var mode_name: String = Menu.MODES[mode_idx]
		var stage_name: String = mode_stages[mode_idx]
		var stage_idx := Menu.STAGES.find(stage_name)
		context = "multiplayer_%s_%s" % [mode_name, stage_name]

		# Navigate from Main menu to MULTIPLAYER (index 2).
		var want_item := Front.Title.Item.MULTIPLAYER
		for _i in posmod(want_item - title.cursor, Front.Title.CHOICES.size()):
			_tap(0, DOWN)
		_confirm(0)
		_check(menu.visible and menu.page == Menu.Page.LEVEL and not title.visible, "Multiplayer Level page open")
		_assert_shared_glyphs(PS5, &"main", "mp_level")

		# On the first mode, open Players lobby from Multiplayer, join Xbox P2, set CPU tiers, Done!
		if mode_idx == 0:
			_tap(0, NORTH) # Triangle -> Players
			_check(panel.visible and panel.players, "Players opened from Multiplayer")
			_confirm(1) # Xbox joins P2!
			_check(pads.seat_device(1) == 1 and Lobby.human_seats() == [0, 1], "Xbox joined P2 in Multiplayer lobby")
			_assert_seat_glyphs(0, PS5, 0, "mp_lobby")
			_assert_seat_glyphs(1, XBOX, 1, "mp_lobby")
			# Set P3 to Expert (3), P4 to Master Bao (4).
			for _i in 2:
				_tap(0, RIGHT)
			_tap(0, DOWN)
			for _i in 3:
				_tap(0, RIGHT)
			_check(panel.levels == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO], "mp lobby tiers")
			_tap(0, NORTH) # Done -> back to Multiplayer stage select!
			_check(menu.visible and not panel.visible and host.front.party, "Done returns to Multiplayer")

		# Select target stage on Page.LEVEL.
		for _i in posmod(stage_idx - menu.stage_index, Menu.STAGES.size()):
			_tap(0, DOWN)
		_check(menu.stage_index == stage_idx, "selected stage " + stage_name)
		_confirm(0)
		_check(menu.page == Menu.Page.MODE, "advanced to Mode page")

		# Select target mode on Page.MODE.
		for _i in posmod(mode_idx - menu.mode_index, Menu.MODES.size()):
			_tap(0, DOWN)
		_check(menu.mode_index == mode_idx, "selected mode " + mode_name)
		_confirm(0)
		_check(menu.page == Menu.Page.SETTINGS, "advanced to Rules page")
		_assert_shared_glyphs(PS5, &"rules", "mp_rules")

		# Toggle Teams on for even modes (Deathmatch, Capture the Fish), off for odd (KOTH, Dodgeball).
		var want_team := (mode_idx % 2 == 0)
		if menu.team != want_team:
			_tap(0, RIGHT)
		# Cycle Score Limit on row 2.
		_tap(0, DOWN) # row 1: Time Limit
		_tap(0, DOWN) # row 2: Score Limit
		if mode_idx == 0:
			_tap(0, DOWN) # row 3: Damage Scoring (Deathmatch only)
			_tap(0, RIGHT)
		var expected_damage := (mode_idx == 0 and menu.damage_scoring)
		_check(menu.team == want_team, "rules team=%s" % want_team)
		_confirm(0)
		if mode_idx == 0 and host.selector != null:
			var sel = host.selector
			_tap(0, NORTH)
			_check(sel.ai_open and sel._rows == [2, 3]
					and sel._draft == [-1, -1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO],
					"Dummy AI modal shows carried lobby tiers")
			_cancel(0)
			_check(not sel.ai_open, "Dummy AI modal closed on Cancel")
		await _select_characters({0: 0, 1: 1},
				[-1, -1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO], "mp")

		# Verify match launched with exact mode, stage, 4 fighters, PS5 + Xbox + Expert + Master Bao!
		var arena := host.get_node_or_null("GladeMatch") as Arena
		_check(arena != null and not menu.visible, "match launched from Multiplayer")
		if arena:
			if stage_name == "Windmill":
				# The CPUs read the sail contacts. This case was timed before
				# they moved onto the drawn sails (cOZJkHw1MEw M1, about
				# 107 s). 38.7 degrees keeps that contact timing.
				arena.stage.opening_degrees = 38.7
			_check(arena.mode_name == mode_name, "arena mode=" + mode_name)
			_check(arena.stage.scene_file_path == Menu.stage_path(stage_name), "arena stage=" + stage_name)
			_check(arena.player_count == 4 and arena.bot_seats == [2, 3], "4P lineup PS5+Xbox+2CPU")
			_check(arena.bot_difficulty == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO], "tiers intact")
			_check(arena.team == want_team and arena.damage_scoring == expected_damage, "rules applied")
			if want_team:
				_check(arena.mode.teams == [0, 1, 0, 1], "2v2 team assignment")
			_assert_seat_glyphs(0, PS5, 0, "mp_match")
			_assert_seat_glyphs(1, XBOX, 1, "mp_match")
			_assert_no_keyboard("mp_match")

			# Drive both PS5 and Xbox seats in this mode!
			var moved := await _run_human_combat_step(arena, {0: 0, 1: 1}, 18)
			_check(moved.get(0, false) and moved.get(1, false), "human inputs active in " + mode_name)

			# Mid-match disconnect + BT<->USB reconnect on alternating seats!
			var drop_seat := mode_idx % 2
			var drop_model: Array = PS5 if drop_seat == 0 else XBOX
			var drop_serial := "mp_ps5" if drop_seat == 0 else "mp_xbox"
			_disconnect(drop_seat)
			_check(paused and arena.hud.controller.missing == drop_seat, "disconnect pauses " + mode_name)
			_connect(drop_seat, drop_model, (mode_idx + 1) % 2, drop_serial)
			_check(not paused and pads.seat_device(drop_seat) == drop_seat, "reconnect resumes " + mode_name)

			# Finish -> Results -> Rematch (verify mode/rules/seats kept!) -> Back to menu.
			var acted := await _finish_to_results(arena, true)
			_check(acted.has(2) and acted.has(3), "carried CPUs act in " + mode_name)
			_check(arena.hud.result >= 0 and arena.hud.controller.visible, "results in " + mode_name)
			_confirm(0)
			var again := await _wait_for_rematch(arena)
			_check(again != null and again.mode_name == mode_name and again.team == want_team
					and again.bot_seats == [2, 3]
					and again.bot_difficulty == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO],
					"rematch keeps " + mode_name + " config")
			await _finish_to_results(again, true)
			_cancel(0)
			await _wait_for_menu()
			_check(title.visible and not menu.visible and menu.page == Menu.Page.LEVEL,
					"back to main menu with clean Multiplayer page")

	await _teardown_main()


## Flow 4: Seeded Quick Match matrix covering 1-3 bots, all 5 difficulties (Easy
## through Master Bao), all 4 modes, BT/USB PS5 & Xbox hosts, swap confirm/back,
## mid-match join, disconnect/reconnect, and Quick Match config memory.
func _flow_seeded_quick_match_matrix() -> void:
	# 15 seeded end-to-end trials covering every bot count (1..3), every tier
	# (0..4 incl. Expert & Master Bao), all 4 modes, PS5/Xbox BT/USB hosts,
	# and swap_confirm_back toggled.
	await _boot_main()
	var host_id := 0
	var guest_id := 1
	_connect(host_id, PS5, 0, "mx_ps5")
	_connect(guest_id, XBOX, 1, "mx_xbox")
	_tap(host_id, START)

	var trial := 0
	for tier in Profiles.NAMES.size(): # 0 Easy, 1 Normal, 2 Hard, 3 Expert, 4 Master Bao
		for bots in range(1, 4): # 1, 2, 3 CPUs
			var swap := (trial % 5 == 4)
			var mode_idx := trial % Menu.MODES.size()
			var stage_idx := -1 if (trial % 3 == 0) else rng.randi_range(0, Menu.STAGES.size() - 1)
			context = "seeded_qm_t%d_b%d_m%d" % [tier, bots, mode_idx]

			# Toggle swap_confirm_back via Settings when needed (pure pad navigation!).
			if pads.swap_confirm_back != swap:
				for _i in posmod(Front.Title.Item.OPTIONS - title.cursor, Front.Title.CHOICES.size()):
					_tap(host_id, DOWN)
				_confirm(host_id)
				_check(title.settings.visible and title.settings.cursor == 0, "open settings for swap")
				_tap(host_id, RIGHT)
				_check(pads.swap_confirm_back == swap, "toggled swap_confirm_back=%s" % swap)
				_cancel(host_id)
				_check(not title.settings.visible and title.visible, "closed settings")

			# Return the cursor to MULTIPLAYER; Quick Match is R1 on that page.
			for _i in posmod(Front.Title.Item.MULTIPLAYER - title.cursor, Front.Title.CHOICES.size()):
				_tap(host_id, DOWN)
			_open_quick(host_id)
			_check(title.quick.visible, "opened Quick Match")
			_assert_seat_glyphs(0, PS5, host_id, "qm_open")
			_assert_shared_glyphs(PS5, &"quick", "qm_open")

			for _i in posmod(bots - title.quick.count, 3):
				_tap(host_id, RIGHT)
			_tap(host_id, DOWN)
			for _i in posmod(tier - title.quick.difficulty, Profiles.NAMES.size()):
				_tap(host_id, RIGHT)
			_tap(host_id, DOWN)
			for _i in posmod(stage_idx - title.quick.stage, Menu.STAGES.size() + 1):
				_tap(host_id, RIGHT)
			_tap(host_id, DOWN)
			for _i in posmod(mode_idx - title.quick.mode, Menu.MODES.size()):
				_tap(host_id, RIGHT)
			var expected_stage := title.quick.resolve_stage()
			_confirm(host_id)

			var arena := host.get_node_or_null("GladeMatch") as Arena
			_check(arena != null, "seeded Quick Match started")
			if arena:
				_check(arena.player_count == bots + 1 and arena.bot_seats == range(1, bots + 1),
						"Quick Match seats")
				_check(arena.bot_difficulty[1] == tier and arena.mode_name == Menu.MODES[mode_idx],
						"Quick Match tier & mode")
				_check(arena.stage.scene_file_path == Menu.stage_path(Menu.STAGES[expected_stage]),
						"Quick Match stage")

				# On every 3rd trial, Xbox guest joins mid-match and plays!
				var joined_p2 := false
				if trial % 3 == 1:
					_confirm(guest_id)
					joined_p2 = true
					_check(pads.seat_device(1) == guest_id and 1 not in arena.bot_seats, "P2 joined Quick Match")
					_assert_seat_glyphs(1, XBOX, guest_id, "qm_p2")

				# Brief live simulation + seeded disconnect/reconnect on even trials.
				var active_humans := {0: host_id}
				if joined_p2:
					active_humans[1] = guest_id
				var moved := await _run_human_combat_step(arena, active_humans, 10)
				_check(moved.get(0, false), "P1 moved")
				if trial % 2 == 0:
					_disconnect(host_id)
					_check(paused and arena.hud.controller.missing == 0, "seeded disconnect paused")
					_connect(host_id, PS5, trial % 2, "mx_ps5")
					_check(not paused and pads.seat_device(0) == host_id, "seeded reconnect resumed")

				await _finish_to_results(arena, true)
				_check(arena.hud.result >= 0 and arena.hud.controller.visible, "seeded results")
				_cancel(host_id)
				await _wait_for_menu()
				_check(title.visible and not host.has_node("GladeMatch"), "returned to menu")
				if joined_p2:
					# Leave P2 via Players lobby so subsequent Quick Match trials start fresh with P1 only.
					# Main Menu has only 5 console items; Players lobby is inside Multiplayer.
					_confirm(host_id) # MULTIPLAYER
					_tap(host_id, NORTH) # Players lobby
					_cancel(guest_id)
					_tap(host_id, NORTH) # Done
					# Back out to title.
					if menu.visible and not title.visible:
						_cancel(host_id) # back to title from Multiplayer level
					_check(title.visible and pads.seat_device(1) == -1, "P2 left cleanly via lobby")
			trial += 1

	await _teardown_main()


## Flow 5: Host disconnect -> CPU handoff mid-match -> remaining human seamlessly
## owns Results & Main Menu -> Back to Press Start -> other pad family takes host!
func _flow_host_handoff_and_title_reset() -> void:
	context = "host_handoff_and_reset"
	await _boot_main()

	_connect(0, PS5, 0, "hh_ps5")
	_connect(1, XBOX, 1, "hh_xbox")
	_tap(0, START)
	_check(host.front.menu_owner == 0 and pads.seat_device(0) == 0, "PS5 is initial host")

	# Open Multiplayer -> Players (Y) -> Xbox joins seat 1 -> Start 4P match.
	_confirm(0)
	_tap(0, NORTH)
	_confirm(1)
	_check(Lobby.human_seats() == [0, 1], "PS5 + Xbox joined")
	_confirm(0)
	var arena := host.get_node_or_null("GladeMatch") as Arena
	_check(arena != null, "handoff match launched")
	if arena:
		var overlay = arena.hud.controller
		# PS5 (host, seat 0) disconnects mid-match!
		_disconnect(0)
		_check(paused and overlay.visible and overlay.missing == 0, "host disconnect pauses")
		# Xbox (seat 1) chooses "Continue with CPU" (cursor 0).
		_confirm(1)
		_check(not paused and not overlay.visible and 0 in arena.bot_seats and Lobby.human_seats() == [1],
				"Xbox handed P1 to CPU and resumed")
		_assert_seat_glyphs(1, XBOX, 1, "post_cpu_handoff")

		# Finish match -> Results: Xbox must immediately control Results with D-pad!
		await _finish_to_results(arena, true)
		_check(arena.hud.result >= 0 and overlay.visible and overlay.cursor == 0, "results open after handoff")
		_tap(1, DOWN)
		_check(overlay.cursor == 1, "remaining human P2 moves Results cursor immediately")
		_confirm(1)
		await _wait_for_menu()
		_check(title.visible and not title.waiting and host.front.menu_owner == 1,
				"remaining human P2 owns Main Menu after handoff")
		_tap(1, DOWN)
		_check(title.cursor == 1, "P2 navigates Main Menu immediately (MULTIPLAYER -> CHALLENGES)")
		_assert_shared_glyphs(XBOX, &"select", "xbox_took_over_menu")

		# Also verify Pause -> Disconnect -> Quit to Menu hands host cleanly to remaining human!
		_tap(1, UP) # back to MULTIPLAYER
		_confirm(1) # Multiplayer
		_tap(1, NORTH) # Open Players
		_connect(0, PS5, 1, "hh_ps5")
		_confirm(0) # PS5 joins seat 0 (first free seat)
		_check(Lobby.human_seats() == [0, 1] and host.front.menu_owner == 1, "Xbox stays host when PS5 joins P1")
		_confirm(1) # Start 4P match from Players
		var arena2 := host.get_node_or_null("GladeMatch") as Arena
		_check(arena2 != null, "second handoff match launched")
		if arena2:
			# Xbox (host, seat 1) disconnects mid-match; PS5 (seat 0) chooses "Quit to Menu"!
			_disconnect(1)
			_check(paused and arena2.hud.controller.missing == 1, "Xbox host disconnect pauses")
			_tap(0, DOWN) # cursor -> Quit to Menu
			_confirm(0)
			await _wait_for_menu()
			_check(title.visible and not title.waiting and not paused and host.front.menu_owner == 0,
					"PS5 seamlessly owns Main Menu after host quit while disconnected")
			_tap(0, DOWN)
			_check(title.cursor == 1, "PS5 navigates Main Menu immediately after quit handoff")

		# Back from Main Menu releases seats and returns to Press Start.
		_cancel(0)
		_check(title.visible and title.waiting and host.front.menu_owner == -1 and Lobby.human_seats().is_empty(),
				"Back resets to Press Start")

		# Reconnect Xbox and let Xbox press Start to claim seat 0 cleanly.
		_connect(1, XBOX, 0, "hh_xbox")
		_tap(1, START)
		_check(not title.waiting and pads.seat_device(0) == 1 and host.front.menu_owner == 0,
				"Xbox claims seat 0 from Press Start")
		_assert_seat_glyphs(0, XBOX, 1, "xbox_host")
		_assert_shared_glyphs(XBOX, &"quick", "xbox_host")

		# Pause -> Controller Settings -> Adjust Screen during live match + 4-pad full couch!
		_confirm(1) # Multiplayer
		_tap(1, NORTH) # Players
		_connect(2, PS5, 0, "p3_ps5")
		_connect(3, XBOX, 1, "p4_xbox")
		_confirm(0) # PS5 -> seat 1
		_tap(2, START) # PS5 -> seat 2
		_confirm(3) # Xbox -> seat 3
		_check(Lobby.human_seats() == [0, 1, 2, 3], "all 4 seats filled with mixed PS5+Xbox pads")
		_assert_seat_glyphs(0, XBOX, 1, "4p_full_lobby")
		_assert_seat_glyphs(1, PS5, 0, "4p_full_lobby")
		_assert_seat_glyphs(2, PS5, 2, "4p_full_lobby")
		_assert_seat_glyphs(3, XBOX, 3, "4p_full_lobby")
		_confirm(1)
		var full_arena := host.get_node_or_null("GladeMatch") as Arena
		_check(full_arena != null and full_arena.player_count == 4 and full_arena.bot_seats.is_empty(),
				"4-human mixed PS5+Xbox match launched")
		if full_arena:
			var full_ov = full_arena.hud.controller
			full_ov.settings.settings_path = cfg_path
			_tap(0, START) # PS5 P2 opens Pause/Options
			_check(paused and full_ov.visible and full_ov.missing == -1, "P2 paused 4-human match")
			_tap(0, DOWN) # 4 console items: Resume, Controls, Record, End Session
			_confirm(0) # Controls -> Controller Settings
			_check(full_ov.settings.visible, "Controller Settings opened from Pause")
			for _i in 4:
				_tap(0, DOWN) # Adjust Screen
			_tap(0, RIGHT) # step overscan 2 -> 3
			_check(pads.overscan == 3 and full_arena.hud.scale.is_equal_approx(TV.factor(3)),
					"HUD scales live from Pause overscan adjust")
			_tap(0, LEFT) # restore 3 -> 2
			_cancel(0) # close Settings
			_tap(0, START) # resume
			_check(not paused and not full_ov.visible, "4-human match resumed")
			var moved4 := await _run_human_combat_step(full_arena, {0: 1, 1: 0, 2: 2, 3: 3}, 12)
			_check(moved4.size() == 4, "all 4 human fighters respond independently")
			await _finish_to_results(full_arena, true)
			_cancel(1)
			await _wait_for_menu()
			_check(title.visible and not host.has_node("GladeMatch"), "4-human match returned to menu")

	await _teardown_main()


## Flow 6: Seeded randomized end-to-end couch sessions exercising full cycles across
## random device IDs, PS5/Xbox BT/USB combinations, Quick Match vs Players vs Multiplayer,
## all 4 modes, all 8 stages, all 5 difficulties, hot-plug disconnects & reconnects,
## Rematch, and overscan settings.
func _flow_seeded_couch_sessions() -> void:
	for session in 16:
		context = "seeded_session_%02d" % session
		await _boot_main()
		var p1_model: Array = FAMILIES[rng.randi_range(0, 1)]
		var p2_model: Array = FAMILIES[1 - FAMILIES.find(p1_model)]
		var p1_usb := rng.randi_range(0, 1)
		var p2_usb := rng.randi_range(0, 1)
		var p1_id := rng.randi_range(0, 3)
		var p2_id := rng.randi_range(4, 7)
		var p1_sn := "s%d_p1" % session
		var p2_sn := "s%d_p2" % session
		var mode_idx := session % Menu.MODES.size()
		var stage_idx := session % Menu.STAGES.size()
		var tier := (session + 2) % Profiles.NAMES.size() # heavily covers Hard/Expert/Master Bao + Easy/Normal
		var bots := 1 + (session % 3)

		_connect(p1_id, p1_model, p1_usb, p1_sn)
		_tap(p1_id, START if session % 2 == 0 else _confirm_btn())
		_check(title.visible and not title.waiting and host.front.menu_owner == 0, "joined title")
		_assert_seat_glyphs(0, p1_model, p1_id, "s_title")

		var entry := session % 3 # 0: Quick Match, 1: Players Lobby, 2: Multiplayer
		var expected_humans := [0]
		if entry == 0:
			_open_quick(p1_id)
			for _i in posmod(bots - title.quick.count, 3):
				_tap(p1_id, RIGHT)
			_tap(p1_id, DOWN)
			for _i in posmod(tier - title.quick.difficulty, Profiles.NAMES.size()):
				_tap(p1_id, RIGHT)
			_tap(p1_id, DOWN)
			var q_stage := -1 if session % 4 == 0 else stage_idx
			for _i in posmod(q_stage - title.quick.stage, Menu.STAGES.size() + 1):
				_tap(p1_id, RIGHT)
			_tap(p1_id, DOWN)
			for _i in posmod(mode_idx - title.quick.mode, Menu.MODES.size()):
				_tap(p1_id, RIGHT)
			_confirm(p1_id)
		elif entry == 1:
			_confirm(p1_id) # Multiplayer
			_tap(p1_id, NORTH) # Players
			_connect(p2_id, p2_model, p2_usb, p2_sn)
			_tap(p2_id, START)
			expected_humans = [0, 1]
			_assert_seat_glyphs(1, p2_model, p2_id, "s_lobby")
			for _i in posmod(tier - panel.levels[2], Profiles.NAMES.size()):
				_tap(p1_id, RIGHT)
			_confirm(p1_id)
		else:
			_confirm(p1_id) # Multiplayer
			_tap(p1_id, NORTH) # Players from Multiplayer
			_connect(p2_id, p2_model, p2_usb, p2_sn)
			_confirm(p2_id)
			expected_humans = [0, 1]
			_assert_seat_glyphs(1, p2_model, p2_id, "s_mp_lobby")
			_tap(p1_id, NORTH) # Done -> Multiplayer
			for _i in posmod(stage_idx - menu.stage_index, Menu.STAGES.size()):
				_tap(p1_id, DOWN)
			_confirm(p1_id)
			for _i in posmod(mode_idx - menu.mode_index, Menu.MODES.size()):
				_tap(p1_id, DOWN)
			_confirm(p1_id)
			# Rules confirm opens Select Character: lock both humans, then Start.
			_confirm(p1_id)
			await _select_characters({0: p1_id, 1: p2_id}, [-1, -1, panel.levels[2], panel.levels[3]], "s_mp")

		var arena := host.get_node_or_null("GladeMatch") as Arena
		_check(arena != null and not title.visible, "session match started")
		if arena:
			if entry == 0:
				# Hot-plug P2 mid-match during Quick Match!
				_connect(p2_id, p2_model, p2_usb, p2_sn)
				_confirm(p2_id)
				expected_humans = [0, 1]
				_check(pads.seat_device(1) == p2_id and 1 not in arena.bot_seats, "P2 hot-joined Quick Match")
				_assert_seat_glyphs(1, p2_model, p2_id, "s_hotjoin")
			var active_map := {0: p1_id, 1: p2_id}
			var moved := await _run_human_combat_step(arena, active_map, 8)
			_check(moved.get(0, false) and moved.get(1, false), "both seats active")

			# Disconnect random human seat mid-match, reconnect on flipped bus & new ID!
			var drop_seat := rng.randi_range(0, 1)
			var drop_id := p1_id if drop_seat == 0 else p2_id
			var drop_model: Array = p1_model if drop_seat == 0 else p2_model
			var drop_usb := p1_usb if drop_seat == 0 else p2_usb
			var drop_sn := p1_sn if drop_seat == 0 else p2_sn
			var new_id := 8 + drop_seat
			_disconnect(drop_id)
			_check(paused and arena.hud.controller.missing == drop_seat, "session disconnect paused")
			_connect(new_id, drop_model, 1 - drop_usb, drop_sn)
			_check(not paused and pads.seat_device(drop_seat) == new_id, "session reconnect resumed")
			if drop_seat == 0:
				p1_id = new_id
			else:
				p2_id = new_id
			_assert_seat_glyphs(0, p1_model, p1_id, "s_post_reconn")
			_assert_seat_glyphs(1, p2_model, p2_id, "s_post_reconn")

			await _finish_to_results(arena, true)
			_check(arena.hud.result >= 0 and arena.hud.controller.visible, "session results")
			if session % 2 == 0:
				var before_cfg := arena.seat_config
				_confirm(p1_id) # Rematch
				var again := await _wait_for_rematch(arena)
				_check(again != null and again.seat_config == before_cfg, "session rematch keeps seats/tiers")
				await _finish_to_results(again, true)
				_cancel(p1_id)
			else:
				_cancel(p1_id)
			await _wait_for_menu()
			_check(title.visible and not host.has_node("GladeMatch"), "session back to menu")
			_assert_no_keyboard("session_end")

		await _teardown_main()


## Graphical review capture: renders real OpenGL screenshots of the complete couch
## E2E flow into compare/controllers/e2e_*.png.
func _run_review() -> void:
	context = "review_shots"
	if DisplayServer.get_name() == "headless":
		_check(false, "review requires graphical renderer")
		return

	# Connect PS5 (BT) and Xbox (USB) before booting graphical main scene.
	_connect(0, PS5, 0, "rev_ps5")
	_connect(1, XBOX, 1, "rev_xbox")
	await _boot_main(true)
	pads.overscan = 2
	pads.match_hints = true

	# 1. Title screen (PS5 prompt).
	_check(title.visible and title.waiting, "review title")
	await _shot("title")

	# 2. Main menu after PS5 presses Start.
	_tap(0, START)
	_check(title.visible and not title.waiting and host.front.menu_owner == 0, "review main menu")
	await _shot("main_menu")

	# 3. Quick Match setup (3 CPU, Master Bao, Windmill).
	_confirm(0)
	_tap(0, RIGHT)
	_tap(0, RIGHT) # 3 CPU
	_tap(0, DOWN)
	for _i in 3:
		_tap(0, RIGHT) # Normal -> Hard -> Expert -> Master Bao
	_tap(0, DOWN)
	var windmill_idx := Menu.STAGES.find("Windmill")
	for _i in posmod(windmill_idx - title.quick.stage, Menu.STAGES.size() + 1):
		_tap(0, RIGHT)
	_check(title.quick.visible and title.quick.count == 3 and title.quick.difficulty == Profiles.Tier.MASTER_BAO,
			"review quick match")
	await _shot("quick_match")
	_cancel(0)

	# 4. Players lobby with PS5 (Host) + Xbox (joined!) + Expert CPU + Master Bao CPU.
	_tap(0, DOWN)
	_confirm(0)
	_tap(1, START) # Xbox joins P2!
	for _i in 2:
		_tap(0, RIGHT) # P3 -> Expert
	_tap(0, DOWN)
	for _i in 3:
		_tap(0, RIGHT) # P4 -> Master Bao
	_check(panel.players and Lobby.human_seats() == [0, 1]
			and panel.levels == [1, 1, Profiles.Tier.EXPERT, Profiles.Tier.MASTER_BAO], "review lobby")
	await _shot("lobby")

	# 5. In-match HUD with 4 fighters (PS5 P1 + Xbox P2 + 2 CPUs, match hints ON for glyph verification).
	_confirm(0)
	var arena := host.get_node_or_null("GladeMatch") as Arena
	_check(arena != null and arena.player_count == 4, "review 4P match")
	if arena:
		# Advance past "Go!" banner (~1.1s) with live inputs so fighters are in action
		# while opening hints (< 4s) and 4-fighter HUD are both crystal clear.
		await _run_human_combat_step(arena, {0: 0, 1: 1}, roundi(1.35 * Engine.physics_ticks_per_second))
		await _shot("in_match_hud")

		# 6. Pause / Claim overlay: reconnect flow with identical DualSense pair!
		# Swap P1 & P3 to anonymous DualSense pads? Even better: P3 (CPU) gets joined
		# by a second anonymous PS5, or let's disconnect P1 (make an anonymous pair):
		# First leave P1, join anonymous PS5 #1 at P1 and anonymous PS5 #2 at P3, then
		# disconnect both and reconnect one so the live claim card draws over the 4P match!
		_disconnect(0)
		pads.leave(0)
		_connect(4, PS5, 0) # anonymous PS5 #1 (BT)
		_connect(5, PS5, 0) # anonymous PS5 #2 (BT)
		pads.join(4, 0)
		pads.join(5, 2)
		arena.bot_seats.erase(2)
		_disconnect(4)
		_disconnect(5)
		_connect(6, PS5, 0) # returning PS5 triggers claim prompt for P1 & P3!
		_check(paused and arena.hud.controller.visible and pads.claim_seat == 0, "review claim overlay")
		await _shot("pause_claim")

		# Claim both seats to resume and finish cleanly to Results!
		_tap(6, SOUTH) # claim P1
		_connect(7, PS5, 0)
		_tap(7, SOUTH) # claim P3
		_check(not paused, "review resumed after claim")

		# 7. Results screen!
		arena.mode.scores[0] = 5 # ensure a clear WINNER! spotlight for P1
		await _finish_to_results(arena, false)
		_check(arena.hud.result == 1 and arena.hud.controller.visible, "review results")
		await _shot("results")

	await _teardown_main()
