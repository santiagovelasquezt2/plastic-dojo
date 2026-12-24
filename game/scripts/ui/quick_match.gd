extends "res://scripts/ui/controller_panel.gd"

signal play
signal cancelled
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const Profiles := preload("res://scripts/ai/bot_profiles.gd")
const LABELS := ["Opponents", "Difficulty", "Stage", "Game Mode"]
var settings_path := Router.SETTINGS
var count := 1
var difficulty := 1
var stage := -1
var mode := 0
var seed_value := 1


func _ready() -> void:
	super()
	hide()


func open() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	count = clampi(int(config.get_value("quick", "bots", 1)), 1, 3)
	difficulty = clampi(int(config.get_value("quick", "difficulty", 1)), 0, Profiles.NAMES.size() - 1)
	stage = Menu.STAGES.find(config.get_value("quick", "stage", "Random"))
	mode = 0
	cursor = 0
	show()
	queue_redraw()


func resolve_stage() -> int:
	if stage >= 0:
		return stage
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.randi_range(0, Menu.STAGES.size() - 1)


func _remember() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("quick", "bots", count)
	config.set_value("quick", "difficulty", difficulty)
	config.set_value("quick", "stage", "Random" if stage < 0 else Menu.STAGES[stage])
	if config.save(settings_path) != OK:
		push_warning("Cannot save Quick Match preferences")


func handle(event: InputEvent) -> void:
	var action := pads.ui_action(event)
	if action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		hide()
		cancelled.emit()
	elif action == &"ui_accept":
		VoiceBank.cue(&"menu.launch")
		_remember()
		hide()
		play.emit()
		seed_value += 1
	elif action in [&"ui_left", &"ui_right"]:
		VoiceBank.cue([&"menu.cursor", &"menu.cursor", &"menu.arena", &"menu.mode_cycle"][cursor])
		var step := -1 if action == &"ui_left" else 1
		match cursor:
			0: count = 1 + posmod(count - 1 + step, 3)
			1: difficulty = posmod(difficulty + step, Profiles.NAMES.size())
			2: stage = posmod(stage + 1 + step, Menu.STAGES.size() + 1) - 1
			3: mode = posmod(mode + step, Menu.MODES.size())
		queue_redraw()
	elif not _move(action, LABELS.size()):
		return
	get_viewport().set_input_as_handled()


func _draw() -> void:
	_panel(Rect2(50, 59, 1180, 602))
	_heading("Quick Match", 128)
	var selected := resolve_stage()
	draw_texture_rect(Menu.SKY, Rect2(116, 208, 508, 300), false)
	draw_texture(Menu.ART[selected], Vector2(116, 208))
	draw_texture_rect_region(Menu.TRIM, Rect2(116, 208, 508, 300), Rect2(0, 0, 508, 300))
	_label(Menu.STAGES[selected], Vector2(370, 484), 36, CREAM, INK)
	var values := ["%d CPU" % count, Profiles.NAMES[difficulty],
			"Random" if stage < 0 else Menu.STAGES[stage], Menu.MODES[mode]]
	for i in LABELS.size():
		var y := 236 + 80 * i
		var active := cursor == i
		_label(LABELS[i], Vector2(758, y), 29, ORANGE if active else Color.WHITE, INK, 175)
		_well(Rect2(881, y - 29, 244, 58), active)
		_label(values[i], Vector2(1003, y), 30, Color.WHITE if active else INK,
				BERRY if active else Color.TRANSPARENT, 221)
		if active:
			for side in [-1, 1]:
				var point := Vector2(1003 + 144 * side, y)
				draw_colored_polygon(PackedVector2Array([point + Vector2(-10 * side, -15),
						point + Vector2(10 * side, 0), point + Vector2(-10 * side, 15)]), BERRY)
	Prompts.draw(self, pads, &"quick", Vector2(640, 618))
