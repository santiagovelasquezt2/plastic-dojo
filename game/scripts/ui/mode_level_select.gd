extends Control
## Multiplayer card. The host owns scene changes after confirmation or Back.

signal back_requested
## Couch front end only: R1 opens the Quick Match card (not a console Main Menu line).
signal quick_requested
## Settings Accept hands off to Select Character (GAP-088). `setup` is match_setup().
signal select_character_requested(setup: Dictionary)
## Six-argument API for embedded hosts. Emitted right after the handoff.
signal confirmed(stage: String, mode: String, team: bool, seconds: int, score_limit: int, damage_scoring: bool)

enum Page { LEVEL, MODE, SETTINGS }

const STAGES := ["Whale Restaurant", "Lion Temple", "Glade", "Staring Forest",
		"Village", "City Park", "Windmill", "Ninja Hideout"]
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
## Objectives from research/02-modes-challenges-progression.md section 1.3.
const RULES := [
	"KO rivals or knock them off the stage.",
	"Hold the hill alone or with your team to score.",
	"Throw the fish into the basket to score.",
	"Grab the glowing ball and throw it. A hit is a KO.",
]
# Bits in menu order, from research/reference/stages.md section 1.2.
const AVAILABLE := [15, 15, 11, 15, 13, 3, 15, 7]
const CARD := preload("res://scenes/ui/multiplayer.png")
const ART := [
	preload("res://scenes/ui/previews.png"), preload("res://scenes/ui/preview_1.png"),
	preload("res://scenes/ui/preview_2.png"), preload("res://scenes/ui/preview_3.png"),
	preload("res://scenes/ui/preview_4.png"), preload("res://scenes/ui/preview_5.png"),
	preload("res://scenes/ui/preview_6.png"), preload("res://scenes/ui/preview_7.png"),
]
const ICONS := [preload("res://scenes/ui/modes_0.png"), preload("res://scenes/ui/modes_1.png")]
const BUTTONS := preload("res://scenes/ui/buttons.png")
const OPTIONS := preload("res://scenes/ui/options.png")
const SETTINGS := preload("res://scenes/ui/settings.png")
const SKY := preload("res://scenes/ui/sky.png")
const TYPE := preload("res://scenes/ui/lettering.png")
const TRIM := preload("res://scenes/ui/lens.png")
const BASE := Vector2(1280, 720)
const SCORE_LIMITS := [0, 1, 2, 3, 4, 5, 10]
const MODE_WIDTHS := [130, 161, 179, 105]
const ROW_Y := [212, 256, 299, 342, 386, 429, 472, 516]

## The standalone card retains the captured availability matrix.
@export var all_modes_on_merged_stages := false
# Party selection state. Keep the existing confirmed signal for standalone cards.
@export_range(2, 4) var player_count := 2:
	set(value): player_count = clampi(value, 2, 4)
@export var bot_seats: Array[int] = []
@export var bot_difficulty: Array[int] = [1, 1, 1, 1]
@export var custom_slots: Array[int] = []
@export var bot_seed := 1
@export var keyboard_p1 := false
const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")

const ControllerMenu := preload("res://scripts/ui/controller_menu.gd")
var controllers := ControllerMenu.new()
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
# Historical standalone cards also accept unregistered synthetic buttons.
# Real devices and every displayed prompt use the router convention.
var circle_selects := true:
	get: return pads.swap_confirm_back if pads and pads.has_pads() else circle_selects

## Observed presets from research/09c §4.3 and the four-minute Dodgeball capture.
@export var time_limits := PackedInt32Array([180, 240, 300, 900, 120])
var stage_index := 0
var mode_index := 0
var page := Page.LEVEL
var team := false
var score_limit := 0
var damage_scoring := false
## Capture the Fish only (research/09c section 4.3). The default is unobserved.
var allow_player_in_basket := true
var time_index := 0
var setting := 0
var _saved: Array
var _rays := 0.0
var _tilt := 0.0
var _turn := 0.0
var _slide := 0.0
var _bold := FontVariation.new()


func _ready() -> void:
	Prompts.TV.fit(self)
	pads.prompts_changed.connect(queue_redraw)
	add_child(controllers)
	back_requested.connect(controllers.open)
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.95
	_bold.spacing_glyph = 2
	if time_limits.is_empty():
		time_limits.append(180)


static func stage_path(stage: String) -> String:
	return "res://scenes/stages/%s.tscn" % stage.to_lower().replace(" ", "_")


func is_mode_available(stage: int, mode: int) -> bool:
	return stage >= 0 and stage < STAGES.size() and mode >= 0 and mode < MODES.size() \
			and ((AVAILABLE[stage] & (1 << mode)) != 0 or
				(all_modes_on_merged_stages and ResourceLoader.exists(stage_path(STAGES[stage]))))


func move_cursor(step: int) -> void:
	VoiceBank.cue([&"menu.arena", &"menu.mode_cycle", &"menu.cursor"][page])
	match page:
		Page.LEVEL:
			stage_index = posmod(stage_index + step, STAGES.size())
			if not is_mode_available(stage_index, mode_index):
				mode_index = 0
			_tilt = signi(step) * 1.25
		Page.MODE:
			for i in MODES.size():
				mode_index = posmod(mode_index + signi(step), MODES.size())
				if is_mode_available(stage_index, mode_index):
					break
			_turn = signi(step) * PI
		Page.SETTINGS:
			setting = posmod(setting + step, _settings_count())
	queue_redraw()


func _settings_count() -> int:
	# Row 4 is mode-specific: Damage Scoring or Allow Player In Basket.
	return 4 if MODES[mode_index] in ["Deathmatch", "Capture the Fish"] else 3


func rules_summary() -> String:
	return RULES[mode_index]


func match_setup() -> Dictionary:
	var mode: String = MODES[mode_index]
	return {stage = STAGES[stage_index], stage_index = stage_index,
			mode = mode, mode_index = mode_index, team = team,
			seconds = time_limits[time_index], score_limit = score_limit,
			damage_scoring = damage_scoring and mode == "Deathmatch",
			allow_player_in_basket = allow_player_in_basket or mode != "Capture the Fish"}


func change_setting(step: int) -> void:
	if page != Page.SETTINGS:
		return
	VoiceBank.cue(&"menu.cursor")
	match setting:
		0: team = not team
		1: time_index = posmod(time_index + step, time_limits.size())
		2:
			var index := SCORE_LIMITS.find(score_limit) + step
			score_limit = SCORE_LIMITS[clampi(index, 0, SCORE_LIMITS.size() - 1)]
		3:
			if MODES[mode_index] == "Capture the Fish":
				allow_player_in_basket = not allow_player_in_basket
			else:
				damage_scoring = not damage_scoring
	queue_redraw()


func accept() -> void:
	VoiceBank.cue(&"menu.launch" if page == Page.SETTINGS else &"menu.accept")
	match page:
		Page.LEVEL:
			page = Page.MODE
			if not is_mode_available(stage_index, mode_index):
				mode_index = 0
			_turn = PI
		Page.MODE:
			page = Page.SETTINGS
			setting = 0
			_saved = [team, time_index, score_limit, damage_scoring, allow_player_in_basket]
			_slide = 1.0
		Page.SETTINGS:
			_saved.clear()
			page = Page.MODE
			var setup := match_setup()
			select_character_requested.emit(setup)
			confirmed.emit(setup.stage, setup.mode, setup.team,
					setup.seconds, setup.score_limit, setup.damage_scoring)
	queue_redraw()


func back() -> void:
	if is_visible_in_tree():
		VoiceBank.cue(&"menu.back")
	match page:
		Page.SETTINGS:
			team = _saved[0]
			time_index = _saved[1]
			score_limit = _saved[2]
			damage_scoring = _saved[3]
			allow_player_in_basket = _saved[4]
			page = Page.MODE
		Page.MODE:
			page = Page.LEVEL
		Page.LEVEL:
			back_requested.emit()
	queue_redraw()


func _has_quick() -> bool:
	return quick_requested.get_connections().size() > 0


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var action := pads.ui_action(event)
	if event is InputEventJoypadButton and not pads.has_pads():
		action = pads.ui_action(event, circle_selects)
	if page != Page.SETTINGS and action == &"ui_next" and _has_quick():
		VoiceBank.cue(&"menu.accept")
		quick_requested.emit()
	elif page != Page.SETTINGS and action == &"ui_preset":
		VoiceBank.cue(&"menu.accept")
		controllers.open(true)
	elif page != Page.SETTINGS and event.is_pressed() and not event.is_echo() and (
			(event is InputEventJoypadButton and pads.event_action(event) in [&"pause", &"punch"]) or
			(event is InputEventKey and Router.Actions.key(event) == KEY_TAB)):
		VoiceBank.cue(&"menu.accept")
		controllers.open()
	elif action == &"ui_down":
		move_cursor(1)
	elif action == &"ui_up":
		move_cursor(-1)
	elif action == &"ui_right":
		if page == Page.SETTINGS:
			change_setting(1)
		elif page == Page.LEVEL:
			accept()
	elif action == &"ui_left":
		if page == Page.SETTINGS:
			change_setting(-1)
		elif page == Page.MODE:
			back()
	elif action == &"ui_accept":
		if page == Page.SETTINGS and event is InputEventKey and pads.seat_kinds[0].is_empty():
			pads.join_keyboard(0)
		accept()
	elif action == &"ui_cancel":
		back()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_rays = fmod(_rays + delta * 0.045, TAU)
	_tilt = move_toward(_tilt, 0, delta * 2.6)
	_turn = move_toward(_turn, 0, delta * 11.0)
	_slide = move_toward(_slide, 0, delta * 5.0)
	queue_redraw()


func _pose(origin := Vector2.ZERO, angle := 0.0) -> void:
	draw_set_transform(origin * size / BASE, angle, size / BASE)


func _stamp(texture: Texture2D, src: Rect2, x: float, y: float, tint := Color.WHITE) -> void:
	draw_texture_rect_region(texture, Rect2(Vector2(x, y), src.size), src, tint)


func _draw() -> void:
	_pose()
	draw_rect(Prompts.TV.BLEED, Color.WHITE)
	# Overdraw is hidden by the opaque card around its stepped opening.
	_pose(Vector2(640, 361), _rays - .037)
	draw_texture_rect(SKY, Rect2(-330, -330, 660, 660), false)
	_pose()
	_stamp(TRIM, Rect2(0, 324, 508, 106), 386, 376)
	_pose(Vector2(640, 482), _tilt)
	draw_texture(ART[stage_index], Vector2(-254, -300))
	_pose()
	_stamp(TRIM, Rect2(0, 0, 508, 300), 386, 182)
	if page != Page.LEVEL:
		_pose(Vector2(640, 449), _turn)
		_stamp(ICONS[mode_index >> 1], Rect2(0, 184 * (mode_index % 2), 300, 140), -150, -138)
	_pose()
	draw_texture(CARD, Vector2.ZERO)
	var level := page == Page.LEVEL
	var selected := stage_index if level else mode_index
	_stamp(OPTIONS, Rect2(0, 180, 283, 48), 69 if level else 928, ROW_Y[selected] - 5)
	for i in STAGES.size():
		_stamp(TYPE, Rect2(0, i * 44, 200, 41), 148, ROW_Y[i])
	for i in MODES.size():
		var alpha := 1.0 if is_mode_available(stage_index, i) else 0.34
		_stamp(TYPE, Rect2(210, i * 44, 180, 41), 932, ROW_Y[i], Color(1, 1, 1, alpha))
	if page == Page.MODE:
		draw_string(_bold, Vector2(340, 606), rules_summary(),
				HORIZONTAL_ALIGNMENT_CENTER, 600, Prompts.TV.BODY, Color("700015"))
	if page == Page.SETTINGS:
		_draw_settings()
	elif not controllers.visible:
		Prompts.draw(self, pads, &"main_quick" if _has_quick() else &"main", Vector2(723, 674))


func _draw_settings() -> void:
	draw_rect(Prompts.TV.BLEED, Color(1, 1, 1, .48))
	_pose(Vector2(0, -640 * _slide * _slide))
	draw_rect(Rect2(182, 94, 916, 540), Color(.25, .11, 0, .22))
	draw_texture(SETTINGS, Vector2(182, 90))
	draw_string(_bold, Vector2(232, 136), "Settings", HORIZONTAL_ALIGNMENT_LEFT, -1, Prompts.TV.BODY, Color("700015"))
	_stamp(TYPE, Rect2(210, mode_index * 44, 180, 41), 648 - MODE_WIDTHS[mode_index] * .5, 159)
	for i in _settings_count():
		var y := 258 + i * 58
		var basket: bool = i == 3 and MODES[mode_index] == "Capture the Fish"
		if basket:
			# No pre-rendered lettering exists for this row.
			draw_string_outline(_bold, Vector2(307, y + 8), "Allow Player In Basket",
					HORIZONTAL_ALIGNMENT_RIGHT, 414, Prompts.TV.BODY, 6, Color("250d03"))
			draw_string(_bold, Vector2(307, y + 8), "Allow Player In Basket",
					HORIZONTAL_ALIGNMENT_RIGHT, 414, Prompts.TV.BODY,
					Color("ff9617") if setting == i else Color.WHITE)
		else:
			_stamp(OPTIONS, Rect2(200 if setting == i else 0, i * 44, 200, 41), 507, y - 21)
		_stamp(BUTTONS, Rect2(160, 0, 132, 45), 765, y - 23)
		_stamp(BUTTONS, Rect2(89, 5, 22, 30), 740, y - 15)
		_stamp(BUTTONS, Rect2(119, 5, 22, 30), 900, y - 15)
		if i == 0 or i == 3:
			var active := team if i == 0 else (allow_player_in_basket if basket else damage_scoring)
			draw_string(_bold, Vector2(765, y + 8), "Yes" if active else "No",
					HORIZONTAL_ALIGNMENT_CENTER, 132, Prompts.TV.BODY, Color.BLACK)
		elif i == 1:
			var seconds := time_limits[time_index]
			var digits := "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
			for j in 5:
				var n := 10 if j == 2 else digits[j].to_int()
				_stamp(OPTIONS, Rect2(n * 24, 240, 18, 25), [778, 803, 826, 842, 867][j], y - 12)
		else:
			var digits := str(score_limit)
			for j in digits.length():
				_stamp(OPTIONS, Rect2(digits[j].to_int() * 24, 240, 18, 25), 866 - 22 * (digits.length() - j - 1), y - 12)
	Prompts.draw(self, pads, &"rules", Vector2(640, 591))
