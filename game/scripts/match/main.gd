class_name PlasticDojoMain
extends Node3D

@onready var entities_root: Node3D = $Entities
@onready var camera: EntityFrameCamera = $EntityFrameCamera
@onready var sfx_manager: SFXManager = $SFXManager
@onready var match_manager: MatchManager = $MatchManager
@onready var game_hud: GameHUD = $UILayer/GameHUD
@onready var title_overlay: TitleOverlay = $UILayer/TitleOverlay
@onready var pause_overlay: PauseOverlay = $UILayer/PauseOverlay
@onready var winner_overlay: WinnerOverlay = $UILayer/WinnerOverlay


const Club := preload("res://scripts/match/club_profile.gd")
var profile := Club.new()
var active_stage := 0


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	game_hud.set_camera(camera)
	match_manager.configure(entities_root, camera, sfx_manager)

	match_manager.club = profile
	title_overlay.club.profile = profile
	title_overlay.club.volume.connect(sfx_manager.music.set_volume)
	sfx_manager.music.set_volume(profile.music / 3.0)
	title_overlay.club.course.connect(func(index: int):
		match_manager.drill_index = index
		start_game_mode("drill")
	)
	_connect_signals()
	show_title_screen()


func _connect_signals() -> void:
	title_overlay.party_requested.connect(func(mode: String, pairs: bool) -> void:
		match_manager.teams = title_overlay.teams.duplicate()
		start_game_mode(mode, 4, pairs)
	)
	title_overlay.play_match_requested.connect(func() -> void:
		start_game_mode("deathmatch", 2)
	)
	title_overlay.sandbox_requested.connect(func() -> void:
		start_game_mode("sandbox", 2)
	)
	title_overlay.local_mp_requested.connect(func() -> void:
		start_game_mode("local_mp", 4)
	)
	title_overlay.four_way_requested.connect(func() -> void:
		start_game_mode("four_way", 4)
	)
	title_overlay.controls_requested.connect(func() -> void:
		title_overlay.visible = false
		pause_overlay.open_controls_only()
	)
	pause_overlay.controls_closed.connect(func() -> void:
		if match_manager.state == MatchManager.MatchState.MENU:
			title_overlay.visible = true
			title_overlay.focus_default()
		else:
			match_manager.set_paused(false)
	)
	title_overlay.fullscreen_requested.connect(func() -> void:
		match_manager.toggle_fullscreen()
	)
	title_overlay.quit_requested.connect(func() -> void:
		get_tree().quit()
	)
	title_overlay.button_clicked.connect(_play_menu_click)

	pause_overlay.resume_requested.connect(func() -> void:
		match_manager.set_paused(false)
	)
	pause_overlay.restart_requested.connect(func() -> void:
		pause_overlay.close_overlay()
		match_manager.restart_match()
	)
	pause_overlay.main_menu_requested.connect(func() -> void:
		show_title_screen()
	)
	pause_overlay.ai_difficulty_cycled.connect(func() -> void:
		var lvl := match_manager.cycle_ai_difficulty()
		pause_overlay.update_toggles(lvl, match_manager.damage_scoring)
	)
	pause_overlay.damage_scoring_toggled.connect(func() -> void:
		match_manager.set_damage_scoring(not match_manager.damage_scoring)
		pause_overlay.update_toggles(match_manager.ai_difficulty, match_manager.damage_scoring)
	)
	pause_overlay.button_clicked.connect(_play_menu_click)

	winner_overlay.rematch_requested.connect(func() -> void:
		winner_overlay.visible = false
		match_manager.restart_match()
	)
	winner_overlay.main_menu_requested.connect(func() -> void:
		show_title_screen()
	)
	winner_overlay.button_clicked.connect(_play_menu_click)

	match_manager.match_started.connect(func(_mode: String) -> void: game_hud.show())
	match_manager.hud_snapshot_updated.connect(game_hud.apply_snapshot)
	match_manager.combo_popup.connect(game_hud.add_combo_popup)
	match_manager.status_message.connect(game_hud.show_status)
	match_manager.pause_toggled.connect(_on_pause_toggled)
	match_manager.match_ended.connect(_on_match_ended)


func start_game_mode(mode: String, player_count: int = 2, pairs := false) -> void:
	if profile.stage != active_stage:
		var old := get_node("Arena")
		remove_child(old)
		old.queue_free()
		var arena := preload("res://scenes/arena/lantern_cliff_courtyard.tscn").instantiate()
		arena.name = "Arena"
		add_child(arena)
		active_stage = profile.stage
		if active_stage > 0:
			var scenery := preload("res://scripts/match/stage_variants.gd").new()
			arena.add_child(scenery)
			scenery.configure(active_stage)
			match_manager.match_started.connect(scenery.reset_motion.unbind(1))
	match_manager.selecting_pad = title_overlay.selecting_pad
	title_overlay.visible = false
	pause_overlay.close_overlay()
	winner_overlay.visible = false
	match_manager.start_match(mode, player_count, false, pairs)


func show_title_screen() -> void:
	match_manager.return_to_menu()
	pause_overlay.close_overlay()
	winner_overlay.visible = false
	game_hud.visible = false
	title_overlay.visible = true
	title_overlay.focus_default()


func open_pause_controls_for_review() -> void:
	match_manager.set_paused(true)
	pause_overlay.open_controls_only()


func _on_pause_toggled(is_paused: bool) -> void:
	game_hud.visible = not is_paused
	if is_paused:
		pause_overlay.open_pause(match_manager.ai_difficulty, match_manager.damage_scoring, match_manager.current_mode)
	else:
		pause_overlay.close_overlay()


func _on_match_ended(winner_id: int, rankings: Array) -> void:
	pause_overlay.close_overlay()
	if match_manager.current_mode == "drill":
		var drill: Dictionary = match_manager.rules.DRILLS[match_manager.drill_index]
		var points: int = match_manager.fighters[0].score
		var old_rank: int = profile.highest_rank()
		profile.best[drill.name] = maxi(points, profile.best.get(drill.name, 0))
		var saved := profile.save() == OK
		var medal := Club.medal(drill, points)
		winner_overlay.show_results(0, [{"name": drill.name, "rank": 1, "score": points}], "drill")
		winner_overlay._banner_label.text = "Best   %d" % profile.best[drill.name] if medal.is_empty() else medal + " medal"
		if saved and old_rank == 0 and profile.highest_rank() > 0:
			winner_overlay._banner_label.text += "    Gold leaf unlocked"
		if saved and profile.highest_rank() > old_rank:
			var toast := Label.new()
			toast.name = "PartUnlock"
			toast.text = "Unlocked   " + " • ".join(Club.REWARDS.slice(old_rank, profile.highest_rank()))
			toast.add_theme_font_size_override("font_size", 28)
			toast.add_theme_color_override("font_color", Color("ffdc85"))
			toast.add_theme_constant_override("outline_size", 9)
			winner_overlay.add_child(toast)
			toast.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			toast.position -= Vector2(110, 75)
			winner_overlay.visibility_changed.connect(toast.queue_free, CONNECT_ONE_SHOT)
			toast.create_tween().tween_callback(toast.queue_free).set_delay(4)
		if not saved:
			winner_overlay._banner_label.text = "Score not saved"
	else:
		winner_overlay.show_results(winner_id, rankings, match_manager.current_mode)


func _play_menu_click() -> void:
	sfx_manager.play_sfx("menu_click")
