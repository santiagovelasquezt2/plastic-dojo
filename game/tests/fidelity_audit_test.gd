extends SceneTree
## ./play.sh --headless --fixed-fps 60 --script res://tests/fidelity_audit_test.gd
## Report the running project's UI and presentation. Content gaps are advisory.
## Each [AUDIT] line carries one JSON object for comparing successive builds.

const Club := preload("res://scripts/match/club_profile.gd")
const Courses := preload("res://scripts/match/solo_drills.gd")
# research/03-characters-arenas-items.md §2, with the coach shown on the tutorial button.
const CHALLENGE_NAMES := ["Master Bao's Tutorial", "Survival", "Sharpshooter", "Capture the Fish",
	"Acrobatics", "King of the Hill", "Way of the Firefly", "Cleaning Up", "Kung Fu Juggling"]
const PROJECT_LABELS := ["Four-Way Brawl", "Brawl", "Beacon", "Kiteball", "Ricochet",
	"Pairs", "Dojo Club", "Solo Drills", "Toy Locker", "Tidal Workshop", "Sunpetal Grove",
	"Orbit Foundry", "Belt Basics", "Sky Circuit", "Catch & Cast", "Master Pip's Tutorial",
	"Jugglery", "Chi Flight", "Last Stand"]

var main: PlasticDojoMain
var safe: Rect2
var seen := {}
var screens := {}
var violations: Array[String] = []
var samples := 0
var passed := 0
var review := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	# Don't hang the headless runner if an interrupted page visit never resumes.
	if Engine.get_process_frames() < 300:
		return false
	_report("incomplete", false, {"screens": screens.keys()})
	quit(0)
	return true


func _report(topic: String, ok: bool, data: Dictionary) -> void:
	data.check = topic
	data.status = "pass" if ok else "review"
	if ok:
		passed += 1
	else:
		review += 1
	print("[AUDIT] ", JSON.stringify(data))


func _settle() -> void:
	for frame in 4:
		await process_frame


func _bounds(item: String, rect: Rect2) -> void:
	samples += 1
	if not rect.has_area() or not safe.encloses(rect):
		violations.append("%s %s" % [item, rect])


func _page(page: String, panel: Control) -> Array[String]:
	await _settle()
	var buttons: Array[String] = []
	var count := 0
	for control: Control in panel.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Button or control is Label):
			continue
		var caption: String = control.text.strip_edges()
		if caption.is_empty():
			continue
		count += 1
		var rect := control.get_global_rect()
		if control is Button:
			buttons.append(caption)
			# Include focus decoration even on buttons that start unfocused.
			var focus := control.get_theme_stylebox("focus") as StyleBoxFlat
			if focus != null:
				rect = rect.grow_individual(focus.expand_margin_left, focus.expand_margin_top,
					focus.expand_margin_right, focus.expand_margin_bottom)
				rect = rect.merge(Rect2(rect.position + focus.shadow_offset, rect.size).grow(focus.shadow_size))
		_bounds(page + "/" + caption.left(36), rect)
		for term in PROJECT_LABELS:
			if term == "Brawl" and caption != term:
				continue
			if caption.to_lower().contains(term.to_lower()) and not seen.has(term):
				seen[term] = page
	screens[page] = count
	return buttons


func _roster(topic: String, names: Array, buttons: Array[String], target: int, expected := []) -> void:
	var missing := []
	var unique := {}
	# A challenge button may have a row number before the name and a
	# medal and saved score after it. Stage buttons show the bare name.
	var titles: Array[String] = []
	for text in buttons:
		var prefix := text.get_slice(" ", 0)
		titles.append(text.trim_prefix(prefix).strip_edges() if prefix.is_valid_int() else text)
	for entry: String in names:
		if not titles.any(func(text): return text == entry or text.begins_with(entry + " ")):
			missing.append(entry)
		if not entry.strip_edges().is_empty():
			unique[entry] = true
	var ok := missing.is_empty() and unique.size() == names.size() and names.size() >= target
	var data := {"names": names, "unique": unique.size(), "target": target, "missing_from_menu": missing}
	if not expected.is_empty():
		data.unexpected = names.filter(func(entry): return entry not in expected)
		ok = ok and data.unexpected.is_empty() and names.size() == expected.size()
	_report(topic, ok, data)


func _menus() -> void:
	var title := main.title_overlay
	var start := await _page("title", title)
	title._open_party_menu()
	var party := await _page("party", title)
	title._toggle_pairs()
	var teams := await _page("teams", title)
	var modes := []
	for button in title.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.find_children("*", "Label", true, false).is_empty():
			modes.append(button.text)
	var changed := teams.filter(func(text): return text not in party)
	_report("party", modes.size() == MatchManager.PARTY.size() and modes.size() >= 4 and not changed.is_empty(),
		{"buttons": modes, "team_toggle": changed, "mode_ids": MatchManager.PARTY})
	title._leave_party_menu()
	title._open_club()
	var club := title.club
	var home := await _page("club", club)
	club.open("stage")
	_roster("stages", Club.STAGES, await _page("stages", club), 8)
	club.open("drills")
	var names := Courses.DRILLS.map(func(drill): return drill.name)
	_roster("challenges", names, await _page("challenges", club), 9, CHALLENGE_NAMES)
	club.open("locker")
	await _page("locker", club)
	club.open("home")
	club.back()
	title.controls_requested.emit()
	await _page("controls", main.pause_overlay)
	main.show_title_screen()
	_report("navigation", not start.is_empty() and not home.is_empty(), {"title": start, "club": home})


func _audio() -> void:
	var buses := []
	var limiter := false
	for i in AudioServer.bus_count:
		var bus := AudioServer.get_bus_name(i)
		buses.append(bus)
		for slot in AudioServer.get_bus_effect_count(i):
			if bus == &"Master" and AudioServer.get_bus_effect(i, slot) is AudioEffectHardLimiter:
				limiter = AudioServer.is_bus_effect_enabled(i, slot) and not AudioServer.is_bus_bypassing_effects(i)
	var routes := {}
	var missing := []
	var music := 0
	var sfx := main.sfx_manager
	for player: AudioStreamPlayer in sfx.find_children("*", "AudioStreamPlayer", true, false):
		var bus := player.bus
		routes[bus] = routes.get(bus, 0) + 1
		if bus not in buses:
			missing.append(bus)
		if sfx.music.is_ancestor_of(player) and player.stream != null:
			music += 1
	var clips := sfx._streams.size()
	_report("audio", limiter and missing.is_empty() and music >= 2 and clips == SFXManager.SFX_NAMES.size(),
		{"buses": buses, "players_by_bus": routes, "unresolved": missing, "master_limiter": limiter,
		"music_streams": music, "sfx_loaded": clips, "sfx_expected": SFXManager.SFX_NAMES.size()})


func _match(mode: String) -> int:
	main.start_game_mode(mode, 4, true)
	await _settle()
	var hud := main.game_hud
	var panels: Array = hud._snapshot.get("panels", [])
	var active: bool = hud.is_visible_in_tree() and hud._snapshot.get("pairs", false) and hud._snapshot.get("mode") == mode
	# GameHUD paints markers directly. Use the live camera and placement
	# function, reserving the full 26 px pointer radius around each tag.
	var heads: Array[Vector2] = []
	var faces: Array[Vector2] = []
	var radii: Array[float] = []
	for panel in panels:
		var fighter: RagdollFighter = panel.fighter
		var head := fighter.get_head_position()
		var face := head - Vector3.UP * 0.37
		var projected := main.camera.unproject_position(face)
		heads.append(main.camera.unproject_position(head))
		faces.append(projected)
		radii.append(projected.distance_to(main.camera.unproject_position(face + Vector3.RIGHT * 0.20)))
	var occupied: Array[Vector2] = []
	for i in panels.size():
		var tip := heads[i].round() + Vector2.UP * 8
		var center := hud._marker_center(tip, occupied, faces, radii)
		occupied.append(center)
		var id := "%s/%s" % [mode, panels[i].label]
		_bounds(id + "/marker", Rect2(center - Vector2.ONE * 26, Vector2.ONE * 52))
		_bounds(id + "/head", Rect2(heads[i], Vector2.ONE))
	var game := main.match_manager
	game.set_paused(true)
	await _page(mode + "/pause", main.pause_overlay)
	game.set_paused(false)
	if not game.fighters.is_empty():
		game.award(game.fighters[0], 1)
	game.time_remaining = 0.001
	await _page(mode + "/results", main.winner_overlay)
	main.show_title_screen()
	return occupied.size() if active else 0


func _run() -> void:
	main = preload("res://scenes/main.tscn").instantiate()
	main.profile = Club.new("user://audit_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	root.add_child(main)
	main.sfx_manager.set_muted(true)
	main.match_manager.voice_bank.set_muted(true)
	await _settle()
	var size := root.get_visible_rect().size
	safe = Rect2(size * 0.05, size * 0.90)
	_audio()
	await _menus()
	var markers := {}
	for mode in MatchManager.PARTY:
		markers[mode] = await _match(mode)
	_report("hud", markers.size() >= 4 and markers.values().all(func(count): return count == 4),
		{"team_markers": markers})
	var expected_pages := 8 + 2 * MatchManager.PARTY.size()
	_report("pages", screens.size() == expected_pages and not screens.values().has(0), {"visible_text_controls": screens})
	_report("tv_safe", violations.is_empty() and samples > 0, {"canvas": str(size), "crop_percent": 5,
		"bounds": str(safe), "samples": samples, "outside": violations.size(), "examples": violations.slice(0, 3)})
	print("[AUDIT] ", JSON.stringify({"check": "project_labels", "first_seen": seen, "count": seen.size()}))
	main.free()
	await process_frame
	print("[AUDIT] ", JSON.stringify({"check": "summary", "pass": passed, "review": review, "blocking": false}))
	quit(0)
