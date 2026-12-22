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


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	game_hud.set_camera(camera)
	match_manager.configure(entities_root, camera, sfx_manager)

	_connect_signals()
	show_title_screen()


func _connect_signals() -> void:
	title_overlay.party_requested.connect(func(mode: String, pairs: bool) -> void:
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
		pause_overlay.open_pause(match_manager.ai_difficulty, match_manager.damage_scoring)
	else:
		pause_overlay.close_overlay()


func _on_match_ended(winner_id: int, rankings: Array) -> void:
	pause_overlay.close_overlay()
	winner_overlay.show_results(winner_id, rankings)


func _play_menu_click() -> void:
	sfx_manager.play_sfx("menu_click")
