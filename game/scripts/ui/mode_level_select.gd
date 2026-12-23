extends Control
## Multiplayer card. The host owns scene changes after confirmation or Back.

signal back_requested
signal confirmed(stage: String, mode: String, team: bool, seconds: int, score_limit: int, damage_scoring: bool)

enum Page { LEVEL, MODE, SETTINGS }

const STAGES := ["Whale Restaurant", "Lion Temple", "Glade", "Staring Forest",
		"Village", "City Park", "Windmill", "Ninja Hideout"]
const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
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

# Unconnected standalone cards retain their captured convention. Connected
# pads follow input.cfg unless the host explicitly overrides the card.
var _override_confirm := false
@export var circle_selects := true:
	get:
		if not _override_confirm and pads and pads.has_pads():
			return pads.swap_confirm_back
		return circle_selects
	set(value):
		_override_confirm = true
		circle_selects = value
		queue_redraw()
## Observed presets from research/09c §4.3 and the four-minute Dodgeball capture.
@export var time_limits := PackedInt32Array([180, 240, 300, 900, 120])
var stage_index := 0
var mode_index := 0
var page := Page.LEVEL
var team := false
var score_limit := 0
var damage_scoring := false
var time_index := 0
var setting := 0
var _saved: Array
var _rays := 0.0
var _tilt := 0.0
var _turn := 0.0
var _slide := 0.0
var _bold := FontVariation.new()


func _ready() -> void:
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
	$AudioBank.play(&"menu_click")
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
	return 4 if MODES[mode_index] == "Deathmatch" else 3


func change_setting(step: int) -> void:
	if page != Page.SETTINGS:
		return
	$AudioBank.play(&"menu_click")
	match setting:
		0: team = not team
		1: time_index = posmod(time_index + step, time_limits.size())
		2:
			var index := SCORE_LIMITS.find(score_limit) + step
			score_limit = SCORE_LIMITS[clampi(index, 0, SCORE_LIMITS.size() - 1)]
		3: damage_scoring = not damage_scoring
	queue_redraw()


func accept() -> void:
	match page:
		Page.LEVEL:
			page = Page.MODE
			_turn = PI
		Page.MODE:
			page = Page.SETTINGS
			setting = 0
			_saved = [team, time_index, score_limit, damage_scoring]
			_slide = 1.0
		Page.SETTINGS:
			_saved.clear()
			page = Page.MODE
			confirmed.emit(STAGES[stage_index], MODES[mode_index], team,
					time_limits[time_index], score_limit, damage_scoring and mode_index == 0)
	queue_redraw()


func back() -> void:
	match page:
		Page.SETTINGS:
			team = _saved[0]
			time_index = _saved[1]
			score_limit = _saved[2]
			damage_scoring = _saved[3]
			page = Page.MODE
		Page.MODE:
			page = Page.LEVEL
		Page.LEVEL:
			back_requested.emit()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var action := pads.ui_action(event, circle_selects)
	if action == &"ui_down":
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
	_prompts(792, 927, 674, "Back", "Select")
	if page == Page.SETTINGS:
		_draw_settings()


func _prompts(x1: int, x2: int, y: int, cancel: String, select: String) -> void:
	var start := 0 if circle_selects else 40
	_stamp(BUTTONS, Rect2(start, 0, 40, 40), x1 - 20, y - 20)
	_stamp(BUTTONS, Rect2(40 - start, 0, 40, 40), x2 - 20, y - 20)
	draw_string(_bold, Vector2(x1 + 30, y + 8), cancel, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("130100"))
	draw_string(_bold, Vector2(x2 + 28, y + 8), select, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("130100"))


func _draw_settings() -> void:
	draw_rect(Rect2(Vector2.ZERO, BASE), Color(1, 1, 1, .48))
	_pose(Vector2(0, -640 * _slide * _slide))
	draw_rect(Rect2(182, 94, 916, 540), Color(.25, .11, 0, .22))
	draw_texture(SETTINGS, Vector2(182, 90))
	draw_string(_bold, Vector2(232, 136), "Settings", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("700015"))
	_stamp(TYPE, Rect2(210, mode_index * 44, 180, 41), 648 - MODE_WIDTHS[mode_index] * .5, 159)
	for i in _settings_count():
		var y := 258 + i * 58
		_stamp(OPTIONS, Rect2(200 if setting == i else 0, i * 44, 200, 41), 507, y - 21)
		_stamp(BUTTONS, Rect2(160, 0, 132, 45), 765, y - 23)
		_stamp(BUTTONS, Rect2(89, 5, 22, 30), 740, y - 15)
		_stamp(BUTTONS, Rect2(119, 5, 22, 30), 900, y - 15)
		if i == 0 or i == 3:
			var active := team if i == 0 else damage_scoring
			draw_string(_bold, Vector2(765, y + 8), "Yes" if active else "No",
					HORIZONTAL_ALIGNMENT_CENTER, 132, 23, Color.BLACK)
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
	_prompts(542, 701, 591, "Cancel", "Accept")
