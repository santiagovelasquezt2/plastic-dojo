extends SceneTree
## godot --headless --path game --fixed-fps 60 --script res://tests/club_menu_test.gd
## Exercise the full menu and match wiring with an isolated, disposable profile.

const Club := preload("res://scripts/match/club_profile.gd")
const Scene := preload("res://scenes/main.tscn")
var main: PlasticDojoMain
var save_path := "user://test_club_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_dt: float) -> bool:
	if Engine.get_physics_frames() < 1500:
		return false
	printerr("[CLUB] Timeout")
	_cleanup()
	quit(2)
	return true


func _cleanup() -> void:
	if FileAccess.file_exists(save_path):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path)) == OK, "remove disposable profile")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[CLUB] FAIL ", label, " focus=", root.gui_get_focus_owner())


func _frames() -> void:
	for i in 4:
		await process_frame


func _step(count: int) -> void:
	for i in count:
		await physics_frame


func _send(code: int, down: bool, pad := false) -> void:
	var event: InputEvent
	if pad:
		event = InputEventJoypadButton.new()
		event.device = 2
		event.button_index = code
	else:
		event = InputEventKey.new()
		event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: int, pad := false) -> void:
	_send(code, true, pad)
	_send(code, false, pad)


func _choose(prefix: String, pad := false) -> void:
	for i in 16:
		var focused := root.gui_get_focus_owner() as Button
		if focused != null and focused.text.begins_with(prefix):
			if pad:
				_tap(JOY_BUTTON_A, true)
			else:
				_tap(KEY_ENTER)
			await _frames()
			return
		if pad:
			_tap(JOY_BUTTON_DPAD_DOWN, true)
		else:
			_tap(KEY_DOWN)
	_check(false, "missing choice " + prefix)


func _safe(page: Control) -> void:
	var size := root.get_visible_rect().size
	var crop := Rect2(size * 0.05, size * 0.90)
	_check(page.is_visible_in_tree() and crop.encloses(page.get_global_rect()), "panel safe " + str(page.get_global_rect()))
	for child in page.find_children("*", "Control", true, false):
		if not child.is_visible_in_tree():
			continue
		if child is Label or child is Button or child is SubViewportContainer:
			var rect: Rect2 = child.get_global_rect()
			if child is Button:
				rect = rect.grow_individual(12, 0, 12, 5)
			_check(crop.encloses(rect), "5% safe area " + str(rect))


func _launch() -> void:
	main = Scene.instantiate()
	# Inject before _ready connects autosaves or reads stage and music.
	main.profile = Club.new(save_path)
	root.add_child(main)
	main.sfx_manager.set_muted(true)
	await _frames()


func _run() -> void:
	if FileAccess.file_exists(save_path):
		printerr("[CLUB] Profile path collision")
		quit(2)
		return
	await _launch()
	var club := main.title_overlay.club
	if main.profile.path != save_path or club.profile != main.profile or main.match_manager.club != main.profile:
		printerr("[CLUB] Isolated profile was not installed")
		main.free()
		quit(2)
		return
	await _choose("Challenges & More", true)
	_safe(club)
	await _choose("Stage", true)
	_safe(club)
	await _choose("Windmill", true)
	_check(main.profile.stage == 1 and main.active_stage == 0, "defer stage until match")
	await _choose("Music")
	_check(main.profile.music == 3 and main.sfx_manager.music._volume == 1, "full volume")
	await _choose("Music", true)
	_check(main.profile.music == 0 and main.sfx_manager.music._volume == 0, "music off")
	await _choose("Customize Fighter", true)
	_safe(club)
	_check(club.preview.size.x > 0 and club.preview.size.y > 0, "nonempty preview")
	_check(not club._gold(), "new profile starts locked")
	for i in 4:
		await _choose("Lenses", true)
	_check(main.profile.slots[0][1] == 0, "gold finish cannot be equipped early")
	await _choose("Slot", true)
	await _choose("Headgear", true)
	await _choose("Gloves")
	await _choose("Wear this design")
	var design := PackedInt32Array([2, 0, 0, 1, 0, 0, 0, 0, 0])
	_check(main.profile.look(0) == design and club.mannequin.club_parts == design, "preview and P1 equip")
	await _choose("Player 1", true)
	await _choose("Boots", true)
	await _choose("Wear this design", true)
	var bot_design := PackedInt32Array([0, 0, 0, 0, 0, 1, 0, 0, 0])
	_check(main.profile.look(1) == bot_design and main.profile.look(0) == design, "second seat has independent outfit")
	_tap(JOY_BUTTON_B, true)
	await _frames()
	_check(club.preview == null, "preview removed")
	_tap(KEY_ESCAPE)
	await _frames()
	_check(not club.visible and get_nodes_in_group("fighters").is_empty(), "return to title")
	main.free()
	await _frames()
	await _launch()
	club = main.title_overlay.club
	_check(main.profile.stage == 1 and main.profile.music == 0 and main.sfx_manager.music._volume == 0, "preferences survive reload")
	_check(main.profile.selected[0] == 1 and main.profile.look(0) == design, "preset survives reload")
	await _choose("Challenges & More")
	await _choose("Customize Fighter", true)
	_check(club.slot == 1, "locker opens on equipped design")
	_tap(KEY_ESCAPE)
	await _frames()
	_tap(KEY_ESCAPE)
	await _frames()
	await _choose("Play Match")
	var mgr := main.match_manager
	_check(mgr.state == MatchManager.MatchState.PLAYING and main.active_stage == 1, "selected stage loads")
	_check(main.get_node("Arena").get_children().any(func(node): return node.get_script() == preload("res://scripts/match/stage_variants.gd")), "stage variant present")
	if mgr.fighters.size() >= 2:
		var player := mgr.fighters[0] as RagdollFighter
		_check(player.club_parts == design and mgr.fighters[1].is_ai and mgr.fighters[1].club_parts == bot_design, "styles assigned to P1 and CPU")
		_check(player.find_children("ClubTrim", "MeshInstance3D", true, false).size() == 2, "both gloves on live rig")
	_tap(KEY_ESCAPE)
	await _frames()
	await _choose("Main Menu", true)
	await _choose("Challenges & More")
	await _choose("Challenges", true)
	_safe(club)
	await _choose("1   Master Bao's Tutorial")
	_check(mgr.current_mode == "drill" and mgr.state == MatchManager.MatchState.PLAYING, "drill launched")
	await _step(55)
	_send(KEY_D, true)
	await _step(28)
	_send(KEY_D, false)
	_tap(KEY_SPACE)
	await _step(12)
	_send(KEY_L, true)
	await _step(8)
	_send(KEY_L, false)
	_check(mgr.fighters.size() > 0 and mgr.fighters[0].score == 3, "earn bronze via walk, jump, guard")
	# Only shorten the clock. Let normal match completion award and save the result.
	mgr.time_remaining = 0.001
	await _frames()
	var banner := main.winner_overlay._banner_label.text
	_check(main.winner_overlay.visible and banner.contains("Bronze") and banner.contains("Gold leaf unlocked"), "unlock banner")
	var toast := main.winner_overlay.get_node("PartUnlock") as Label
	_check(toast.text.contains("Gold leaf") and toast.global_position.x > 960 and toast.global_position.y > 540, "unlock toast")
	_safe(main.winner_overlay._banner_label.get_parent().get_parent().get_parent())
	_check(club._gold() and Club.new(save_path).best.get("Master Bao's Tutorial") == 3, "best saved")
	await _choose("Rematch", true)
	mgr.time_remaining = 0.001
	await _frames()
	_check(Club.new(save_path).best.get("Master Bao's Tutorial") == 3, "lower score preserves best")
	_tap(JOY_BUTTON_DPAD_RIGHT, true)
	await _choose("Main Menu", true)
	await _choose("Challenges & More", true)
	await _choose("Customize Fighter")
	var edited: int = club.slot
	for i in 4:
		await _choose("Lenses")
	_check(Club.new(save_path).slots[edited][1] == 4, "earned finish available and saved")
	_safe(club)
	await _choose("Apply preset")
	_check(club.mannequin.club_parts == PackedInt32Array(Club.OUTFITS[0]), "preset preview")
	_test_progression()
	await _test_sculpted_parts()
	main.free()
	await _frames()
	_cleanup()
	print("[CLUB] checks=", checks, " failures=", failures, " banner=", banner)
	quit(int(failures > 0))


func _test_progression() -> void:
	var courses = preload("res://scripts/match/solo_drills.gd").DRILLS
	var profile := Club.new(save_path)
	profile.best["Belt Basics"] = 4
	profile.best["Master Pip's Tutorial"] = 6
	profile.best["Jugglery"] = 1
	profile.best["Kung Fu Juggling"] = 3
	_check(profile.save() == OK, "save legacy scores")
	profile = Club.new(save_path)
	_check(profile.best.get("Master Bao's Tutorial") == 6 and profile.highest_rank() == 2, "keep legacy tutorial medal")
	_check(profile.best.get("Kung Fu Juggling") == 3, "higher juggling score survives migration")
	profile.best["Catch & Cast"] = 27
	profile.best["Cleaning Up"] = 9
	profile.best["Chi Flight"] = 5
	profile.best["Way of the Firefly"] = 9
	profile.best["Last Stand"] = 2
	_check(profile.save() == OK, "save mixed challenge titles")
	profile = Club.new(save_path)
	_check(profile.best.get("Cleaning Up") == 27 and profile.highest_rank() == 4, "retain legacy Plastic medal")
	_check(profile.best.get("Way of the Firefly") == 9, "retain higher current score")
	_check(profile.best.get("Survival") == 2, "migrate legacy score without a current score")
	for old in ["Catch & Cast", "Chi Flight", "Last Stand"]:
		_check(not profile.best.has(old), "remove legacy key " + old)
	_check(profile.save() == OK and Club.new(save_path).best == profile.best, "migrated scores survive reload")
	for rank in range(1, 5):
		var medal: String = Club.MEDALS[rank]
		for course in courses:
			var threshold: int = course[medal.to_lower()]
			_check(Club.medal(course, threshold - 1) == Club.MEDALS[rank - 1], "below " + medal)
			_check(Club.medal(course, threshold) == medal, "earned " + medal)
			profile.best[course.name] = threshold
		_check(profile.save() == OK, "save " + medal)
		profile = Club.new(save_path)
		var hats := 3 + rank + int(rank == 4) # Plastic also unlocks the beard.
		_check(profile.highest_rank() == rank and Club.choice_count(0, rank) == hats, "unlock " + medal)
		_check(Club.choice_count(2, rank) == 5 + int(rank >= 2), "shoulder pads at Silver")
		_check(Club.choice_count(7, rank) == 5 + int(rank >= 3), "back scroll at Gold")
		for course in courses:
			_check(Club.medal(course, profile.best[course.name]) == medal, "reload " + medal)

	for i in 5:
		profile.slots[i] = PackedInt32Array([i + 2, 4, 1, 2, 3, 4, i, 1, i % 3])
	var manager := main.match_manager
	for i in 5:
		profile.selected[0] = i
		_check(profile.save() == OK, "save slot")
		manager.club = Club.new(save_path)
		manager.start_match("drill", 2)
		var live: RagdollFighter = manager.fighters[0]
		_check(live.club_parts == profile.slots[i] and manager.club.selected[0] == i, "live slot %d" % i)
		_check(live.get_ragdoll_bodies().size() == manager.fighters[1].get_ragdoll_bodies().size(), "same rig")
		if i >= 2:
			_check(live._visual_nodes.head.get_child_count() >= 5, "procedural headgear")
		manager.return_to_menu()


func _models(holder: Node3D) -> Array[String]:
	var paths: Array[String] = []
	for child in holder.get_children():
		if child.scene_file_path.begins_with("res://assets/models/custom/"):
			_check(child.is_visible_in_tree() and child.transform.is_equal_approx(Transform3D.IDENTITY), "visible at socket")
			paths.append(child.scene_file_path.get_file())
	return paths


func _test_sculpted_parts() -> void:
	var club := main.title_overlay.club
	var manager := main.match_manager
	club.profile.best["Master Bao's Tutorial"] = 13
	club.profile.selected[0] = club.slot
	club.profile.slots[club.slot] = PackedInt32Array([3, 0, 4, 0, 0, 0, 0, 4, 0])
	club.open("locker")
	await _choose("Collar")
	_check(club.actions[4].text.ends_with("Shoulder pads"), "pads in locker")
	await _choose("Sash")
	_check(club.actions[9].text.ends_with("Back scroll"), "scroll in locker")
	var accessories := ["acc_shoulder_pads.glb", "acc_back_scroll.glb"]
	for hat in ["hat_chef", "hat_dragon_crown", "hat_ninja_hood", "hat_master_beard"]:
		await _choose("Headgear", true)
		var preview: RagdollFighter = club.mannequin
		_check(_models(preview._visual_nodes.head) == [hat + ".glb"], "preview " + hat)
		_check(_models(preview._visual_nodes.torso) == accessories, "preview both accessories")
		manager.club = Club.new(save_path)
		manager.start_match("deathmatch", 2)
		await _frames()
		var live: RagdollFighter = manager.fighters[0]
		_check(_models(live._visual_nodes.head) == [hat + ".glb"], "reload live " + hat)
		_check(_models(live._visual_nodes.torso) == accessories, "reload both accessories")
		manager.return_to_menu()
	await _choose("Headgear")
	_check(_models(club.mannequin._visual_nodes.head).is_empty(), "stock hat clears sculpt")
