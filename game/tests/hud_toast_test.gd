extends SceneTree
## Verifies MasterBaoQuips, UnlockToast lifecycle, GameHUD Chi-full pulse &
## toast/ticker API, PauseOverlay proverb display & focus, and SunburstBackdrop.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("[HUD_TOAST] FAIL: ", label)


func _run() -> void:
	_test_master_bao_quips()
	await _test_unlock_toast_lifecycle()
	await _test_game_hud_chi_toast_and_ticker()
	await _test_pause_overlay_proverbs()
	await _test_sunburst_backdrop()

	if _failures > 0:
		printerr("[FAIL] hud_toast_test checks=%d failures=%d" % [_checks, _failures])
		quit(1)
		return
	print("[PASS] hud_toast_test checks=%d" % _checks)
	quit(0)


func _test_master_bao_quips() -> void:
	MasterBaoQuips.reset_rotation()
	var required := [
		"ko_streak",
		"self_ringout",
		"fish_steal",
		"dodgeball_bonk",
		"chi_slam",
		"pause_wisdom",
		"medal_unlock",
	]
	var categories := MasterBaoQuips.get_categories()
	var global_seen := {}
	for cat in required:
		_check(categories.has(cat), "category listed: " + cat)
		_check(MasterBaoQuips.has_category(cat), "has_category: " + cat)
		var bank := MasterBaoQuips.get_quips(cat)
		_check(bank.size() >= 5, "at least 5 quips in " + cat)
		for line in bank:
			var clean := line.strip_edges()
			_check(not clean.is_empty(), "non-empty quip in " + cat)
			_check(not global_seen.has(clean), "unique quip across banks: " + clean)
			global_seen[clean] = true

		# Deterministic index selection wraps cleanly.
		var first := MasterBaoQuips.pick(cat, 0)
		var wrapped := MasterBaoQuips.pick(cat, bank.size())
		_check(first == wrapped and not first.is_empty(), "pick wraps cleanly for " + cat)

		# Rotation delivers consecutive distinct quips.
		var q1 := MasterBaoQuips.pick_next(cat)
		var q2 := MasterBaoQuips.pick_next(cat)
		_check(q1 != q2, "pick_next rotates without immediate repeat in " + cat)

	var formatted := MasterBaoQuips.format_callout("chi_slam", "P1", 0)
	_check(formatted.begins_with("P1 — ") and formatted.length() > 10, "format_callout prefixes subject")

	var fallback := MasterBaoQuips.pick("nonexistent_category")
	_check(not fallback.is_empty(), "unknown category falls back cleanly")


func _test_unlock_toast_lifecycle() -> void:
	var toast := UnlockToast.new()
	toast.enter_duration = 0.12
	toast.hold_duration = 0.20
	toast.exit_duration = 0.12
	root.add_child(toast)
	toast.set_anchors_preset(Control.PRESET_TOP_LEFT)
	toast.size = Vector2(1920, 1080)
	await process_frame

	_check(toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "toast never blocks mouse input")
	_check(not toast.is_showing() and toast.get_queue_size() == 0, "toast starts idle")

	var shown_titles: Array[String] = []
	var dismissed_titles: Array[String] = []
	var emptied_state := [0]
	toast.toast_shown.connect(func(title: String, _sub: String) -> void: shown_titles.append(title))
	toast.toast_dismissed.connect(func(title: String) -> void: dismissed_titles.append(title))
	toast.queue_emptied.connect(func() -> void: emptied_state[0] += 1)

	var item1 := "UNLOCKED: Plastic Medal — Golden Dragon Helm"
	var item2 := "UNLOCKED: Gold Medal — Crimson Dojo Sash"
	var item3 := "UNLOCKED: Bronze Medal — Painted Bamboo Staff"

	toast.enqueue(item1, "Freshly molded glory for your shelf.")
	toast.enqueue(item2, "Master Bao stamps this with approval.")
	toast.enqueue(item3, "Ready in Customize Fighter.")

	_check(toast.is_showing(), "toast immediately begins showing item 1")
	_check(toast.get_current_title() == item1, "active title is item 1")
	_check(toast.get_queue_size() == 2, "two remaining items queued")

	# Advance into HOLDING state and verify bottom-right TV-safe placement.
	for i in 12:
		toast._process(0.016)
	_check(toast.get_state() == UnlockToast.State.HOLDING, "toast enters HOLDING state")
	var safe := Rect2(toast.size * 0.05, toast.size * 0.90)
	var rest := toast.get_rest_rect()
	_check(safe.encloses(rest), "toast rest rect inside 5% TV-safe area: " + str(rest))
	_check(rest.position.x > toast.size.x * 0.5 and rest.position.y > toast.size.y * 0.5, "toast positioned in bottom-right quadrant")

	# Step through all three queued unlocks until queue empties.
	var guard := 0
	while toast.is_showing() and guard < 240:
		toast._process(0.02)
		guard += 1

	_check(not toast.is_showing(), "toast auto-dismissed all queued items")
	_check(shown_titles == [item1, item2, item3], "toasts shown in FIFO order")
	_check(dismissed_titles == [item1, item2, item3], "toasts dismissed in FIFO order")
	_check(emptied_state[0] == 1, "queue_emptied emitted once after drain")

	# Test manual dismiss_current and clear_queue.
	toast.show_unlock("Plastic Medal — Jade Lotus Mask", "Equip it now.")
	toast.show_unlock("Silver Medal — Cloud Boots", "Extra springy.")
	_check(toast.is_showing() and toast.get_queue_size() == 1, "second batch queued")
	toast.dismiss_current()
	_check(toast.get_state() == UnlockToast.State.EXITING, "dismiss_current transitions to EXITING")
	toast.clear_queue()
	_check(not toast.is_showing() and toast.get_queue_size() == 0, "clear_queue resets toast cleanly")

	toast.free()
	await process_frame


func _test_game_hud_chi_toast_and_ticker() -> void:
	var hud := GameHUD.new()
	root.add_child(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(1920, 1080)
	await process_frame

	# Hosted UnlockToast API.
	hud.show_unlock_toast("UNLOCKED: Plastic Medal — Golden Dragon Helm", "Master Bao nods proudly.")
	var hosted := hud.get_unlock_toast()
	_check(hosted != null and hosted.is_showing(), "GameHUD hosts active UnlockToast")
	_check(hosted.get_current_title().contains("Golden Dragon Helm"), "GameHUD forwards unlock title")
	hosted.clear_queue()

	# Chi-full pulse feedback.
	var panels := [
		{
			"player_id": 0,
			"label": "P1",
			"is_ai": false,
			"color": Color("ff5844"),
			"hp": 100.0,
			"max_hp": 100.0,
			"chi": 5.0,
			"score": 2,
			"is_leader": true,
			"is_alive": true,
			"head_pos": Vector3(-2, 1.5, 0),
		},
		{
			"player_id": 1,
			"label": "P2",
			"is_ai": true,
			"color": Color("4aa3ff"),
			"hp": 72.0,
			"max_hp": 100.0,
			"chi": 2.4,
			"score": 1,
			"is_leader": false,
			"is_alive": true,
			"head_pos": Vector3(2, 1.5, 0),
		},
	]
	hud.apply_snapshot({
		"active": true,
		"mode": "beacon",
		"pairs": true,
		"time_remaining": 12.0,
		"panels": panels,
	})

	_check(hud.is_fighter_chi_full(0), "P1 detected as full Chi")
	_check(not hud.is_fighter_chi_full(1), "P2 not full Chi")
	_check(hud.get_chi_pulse_strength(1) == 0.0, "non-full fighter has zero pulse strength")

	var min_pulse := 10.0
	var max_pulse := -10.0
	for i in 40:
		hud._process(0.025)
		var strength := hud.get_chi_pulse_strength(0)
		min_pulse = minf(min_pulse, strength)
		max_pulse = maxf(max_pulse, strength)
	_check(min_pulse >= 0.34 and max_pulse <= 1.01 and (max_pulse - min_pulse) > 0.3, "full-Chi pulse oscillates visibly")

	# Mode readability helper.
	_check(hud.get_mode_display_name("beacon", true) == "King of the Hill  •  Teams", "paired beacon mode label")
	_check(hud.get_mode_display_name("kiteball", false) == "Capture the Fish", "kiteball mode label")
	_check(hud.get_mode_display_name("ricochet", false) == "Dodgeball", "ricochet mode label")

	# Humorous Master Bao KO ticker layout & auto-expiry.
	hud.show_ko_ticker("chi_slam", "P1", 1.0)
	_check(hud.get_ko_ticker_text().begins_with("P1 — "), "KO ticker populated from MasterBaoQuips")
	var safe := Rect2(hud.size * 0.05, hud.size * 0.90)
	var ticker_rect := hud.get_ko_ticker_rect()
	_check(safe.encloses(ticker_rect), "KO ticker stays inside 5% TV-safe area: " + str(ticker_rect))

	var time_w := hud._font.get_string_size("00:12", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	var timer_rect := Rect2(roundf((hud.size.x - time_w) * 0.5) - 22.0, hud.size.y * 0.95 - 70.0, time_w + 44.0, 60.0)
	_check(not ticker_rect.intersects(timer_rect), "KO ticker never overlaps bottom center timer")

	hud.show_unlock_toast("UNLOCKED: Silver Medal — Sky Ribbon", "Looking sharp.")
	var toast_rest := hud.get_unlock_toast().get_rest_rect()
	_check(not ticker_rect.intersects(toast_rest), "KO ticker never overlaps bottom-right UnlockToast")
	hud.get_unlock_toast().clear_queue()

	# Wait for ticker to auto-expire.
	for i in 60:
		hud._process(0.02)
	_check(hud.get_ko_ticker_text().is_empty(), "KO ticker auto-expires cleanly")

	# Live KO transition auto-triggers Master Bao ticker.
	var ko_panels: Array = panels.duplicate(true)
	ko_panels[0]["score"] = 3
	ko_panels[1]["is_alive"] = false
	hud.apply_snapshot({
		"active": true,
		"mode": "deathmatch",
		"pairs": false,
		"time_remaining": 45.0,
		"panels": ko_panels,
	})
	_check(not hud.get_ko_ticker_text().is_empty(), "KO transition triggers Master Bao ticker")

	# Verify overhead marker framing remains intact with ticker active.
	var occupied: Array[Vector2] = []
	for id in 4:
		var center := hud._marker_center(Vector2(hud.size.x * 0.5, hud.size.y * 0.5), occupied)
		_check(safe.grow(-26).has_point(center), "overhead marker stays inside TV safe zone")
		occupied.append(center)

	hud.free()
	await process_frame


func _test_pause_overlay_proverbs() -> void:
	MasterBaoQuips.reset_rotation()
	var pause := PauseOverlay.new()
	root.add_child(pause)
	pause.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pause.size = Vector2(1920, 1080)
	await process_frame

	pause.open_pause(2, false, "deathmatch")
	for i in 3:
		await process_frame
	var proverb1 := pause.get_proverb_text()
	var wisdom_bank := MasterBaoQuips.get_quips("pause_wisdom")
	_check(not proverb1.is_empty() and wisdom_bank.has(proverb1), "pause displays valid Master Bao proverb")
	_check(pause._resume_btn.has_focus(), "Resume grabs controller focus on open_pause")

	# Verify 5% TV-safe area for all visible controls in PauseOverlay.
	var safe := Rect2(pause.size * 0.05, pause.size * 0.90)
	for child in pause.find_children("*", "Control", true, false):
		if child.is_visible_in_tree() and (child is Button or child is Label or child is PanelContainer):
			_check(safe.encloses(child.get_global_rect()), "pause control inside safe area: %s %s" % [child.name, child.get_global_rect()])

	# Re-opening pause rotates to a new proverb.
	pause.close_overlay()
	pause.open_pause(1, true, "drill")
	for i in 3:
		await process_frame
	var proverb2 := pause.get_proverb_text()
	_check(not proverb2.is_empty() and proverb2 != proverb1, "pause rotates Master Bao proverb on reopen")
	_check(not pause._ai_btn.visible and not pause._scoring_btn.visible, "drill mode hides AI and scoring buttons")

	# Focus chain wraps cleanly across visible buttons in drill mode.
	var next_from_controls := pause._controls_btn.get_node_or_null(pause._controls_btn.focus_neighbor_bottom)
	_check(next_from_controls == pause._restart_btn, "focus chain skips hidden buttons cleanly")
	var wrap_from_main := pause._main_btn.get_node_or_null(pause._main_btn.focus_neighbor_bottom)
	_check(wrap_from_main == pause._resume_btn, "focus chain wraps from Main Menu back to Resume")

	# Standalone controls screen also fits within TV-safe area.
	pause.open_controls_only()
	for i in 3:
		await process_frame
	_check(pause._back_btn.has_focus(), "Back grabs focus on controls view")
	for child in pause.find_children("*", "Control", true, false):
		if child.is_visible_in_tree() and (child is Button or child is Label or child is PanelContainer):
			_check(safe.encloses(child.get_global_rect()), "controls view inside safe area: %s %s" % [child.name, child.get_global_rect()])

	pause.free()
	await process_frame


func _test_sunburst_backdrop() -> void:
	var burst := SunburstBackdrop.new()
	root.add_child(burst)
	burst.size = Vector2(1920, 1080)
	await process_frame
	var start_angle := burst.get_angle()
	burst._process(0.25)
	await process_frame
	_check(burst.get_angle() > start_angle, "SunburstBackdrop rotates smoothly")
	_check(burst.mouse_filter == Control.MOUSE_FILTER_IGNORE, "SunburstBackdrop ignores mouse input")
	burst.free()
	await process_frame
