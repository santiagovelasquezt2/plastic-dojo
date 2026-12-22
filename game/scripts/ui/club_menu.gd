extends PanelContainer
## Secondary pages keep quick match and four-way start one press away.
const Club := preload("res://scripts/match/club_profile.gd")
const Courses := preload("res://scripts/match/solo_drills.gd")
signal course(index: int)
signal closed
signal volume(level: float)
signal fullscreen
signal click
var profile: RefCounted
var page := ""
var preset := 0
var seat := 0
var slot := 0
var column := VBoxContainer.new()
var actions: Array[Button] = []
var preview: SubViewportContainer
var mannequin: RagdollFighter


func _ready() -> void:
	var card := StyleBoxFlat.new()
	card.bg_color = Color("25182afa")
	card.border_color = Color("ffde83")
	card.set_border_width_all(4)
	card.set_corner_radius_all(24)
	card.set_content_margin_all(28)
	add_theme_stylebox_override("panel", card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	add_child(row)
	column.add_theme_constant_override("separation", 11)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	hide()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		click.emit()
		back()


func back() -> void:
	if page == "home":
		hide()
		closed.emit()
	else:
		open("home")


func _label(text: String, size := 26) -> Label:
	var line := Label.new()
	line.text = text
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_color", Color("ffdc85"))
	line.add_theme_font_size_override("font_size", size)
	column.add_child(line)
	return line


func _choice(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(580, 44 if page == "locker" else 61)
	button.text = text
	button.add_theme_font_size_override("font_size", 23 if page == "locker" else 27)
	TitleOverlay.style_button(button)
	column.add_child(button)
	actions.append(button)
	button.pressed.connect(func():
		click.emit()
		callback.call()
	)
	return button


func open(next := "home", focus := 0) -> void:
	if next == "locker" and page != "locker":
		slot = _preferred_slot()
	if preview != null and next != "locker":
		preview.get_parent().remove_child(preview)
		preview.queue_free()
		preview = null
		mannequin = null
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	actions.clear()
	page = next
	column.add_theme_constant_override("separation", 7 if next == "locker" else 11)
	match page:
		"home":
			_label("Dojo Menu", 40)
			var first_visit: bool = not profile.best.has(Courses.DRILLS[0].name)
			_choice("Challenges    Start tutorial" if first_visit else "Challenges", func(): open("drills"))
			_choice("Stage    " + Club.STAGES[profile.stage], func(): open("stage", profile.stage))
			_choice("Customize Fighter", func(): open("locker"))
			_choice("Music    " + ["Off", "Soft", "Medium", "Full"][profile.music], _music)
			_choice("Fullscreen", func(): fullscreen.emit())
		"stage":
			_label("Choose a stage", 38)
			for index in Club.STAGES.size():
				_choice(Club.STAGES[index], _select_stage.bind(index))
			_label("Applies to your next round", 22)
		"drills":
			_label("Challenges     60 seconds", 36)
			var detail := _label("", 24)
			var targets := _label("", 23)
			for i in Courses.DRILLS.size():
				var drill: Dictionary = Courses.DRILLS[i]
				var best: int = profile.best.get(drill.name, 0)
				var entry := _choice("%d   %s     %s   %d" % [i + 1, drill.name, Club.medal(drill, best), best], _play.bind(i))
				var describe := func():
					detail.text = drill.hint
					targets.text = "Bronze %d     Silver %d     Gold %d     Plastic %d" % [drill.bronze, drill.silver, drill.gold, drill.plastic]
				entry.focus_entered.connect(describe)
				entry.mouse_entered.connect(describe)
		"locker":
			_label("Customize Fighter", 36)
			_choice("Player %d" % (seat + 1), _next_seat)
			var wearers := ""
			for i in profile.selected.size():
				if i != seat and profile.selected[i] == slot:
					wearers += "  P%d" % (i + 1)
			_choice("Slot %d of 5" % (slot + 1) + wearers, _next_slot)
			for i in Club.PARTS.size():
				var id: int = profile.slots[slot][i]
				var paint: String = Club.HATS[id] if i == 0 else Club.TRIMS[id]
				if i == 8:
					paint = Club.FINISH[id]
				_choice(Club.PARTS[i] + "    " + paint, _paint.bind(i))
			_choice("Wear this design" if profile.selected[seat] != slot else "Wearing    Reset to original", _equip)
			_choice("Apply preset    " + Club.PRESETS[preset], _preset)
			var rank: int = profile.highest_rank()
			_label("All parts unlocked" if rank == 4 else "%s medal unlocks %s" % [Club.MEDALS[rank + 1], Club.REWARDS[rank]], 22)
			_show_toy()
	_choice("Back", back)
	for i in actions.size():
		actions[i].focus_neighbor_top = actions[i].get_path_to(actions[i - 1])
		actions[i].focus_neighbor_bottom = actions[i].get_path_to(actions[(i + 1) % actions.size()])
	show()
	actions[focus].grab_focus()


func _play(index: int) -> void:
	hide()
	course.emit(index)


func _save() -> void:
	if profile.save() != OK:
		_label("Could not save locally", 22)


func _music() -> void:
	profile.music = (profile.music + 1) % 4
	volume.emit(profile.music / 3.0)
	open("home", 3)
	_save()


func _select_stage(index: int) -> void:
	profile.stage = index
	open("home", 1)
	_save()


func _gold() -> bool:
	for drill in Courses.DRILLS:
		if profile.best.get(drill.name, 0) >= drill.bronze:
			return true
	return false


func _preferred_slot() -> int:
	if profile.selected[seat] >= 0:
		return profile.selected[seat]
	for i in profile.slots.size():
		if not profile.selected.has(i):
			return i
	return 0


func _next_seat() -> void:
	seat = (seat + 1) % 4
	slot = _preferred_slot()
	open("locker")


func _next_slot() -> void:
	slot = (slot + 1) % 5
	open("locker", 1)


func _paint(index: int) -> void:
	var count := Club.choice_count(index, profile.highest_rank())
	profile.slots[slot][index] = (profile.slots[slot][index] + 1) % count
	open("locker", 2 + index)
	_save()


func _preset() -> void:
	profile.slots[slot] = PackedInt32Array(Club.OUTFITS[preset])
	preset = (preset + 1) % Club.PRESETS.size()
	open("locker", 3 + Club.PARTS.size())
	_save()


func _equip() -> void:
	profile.selected[seat] = -1 if profile.selected[seat] == slot else slot
	open("locker", 2 + Club.PARTS.size())
	_save()


func _show_toy() -> void:
	if preview == null:
		preview = SubViewportContainer.new()
		preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		column.get_parent().add_child(preview)
		var screen := SubViewport.new()
		screen.size = Vector2i(424, 670)
		screen.transparent_bg = true
		screen.world_3d = World3D.new()
		preview.add_child(screen)
		screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var camera := Camera3D.new()
		camera.position = Vector3(0, 1.12, 3.6)
		camera.fov = 38
		screen.add_child(camera)
		camera.current = true
		camera.environment = Environment.new()
		camera.environment.background_mode = Environment.BG_COLOR
		camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		camera.environment.ambient_light_energy = 0.45
		camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		screen.world_3d.environment = camera.environment
		for side in [-1, 1]:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = Vector3(-26, 46 * side, 0)
			sun.light_energy = 1.7 if side > 0 else 0.85
			screen.add_child(sun)
		var floor_body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		collider.shape = WorldBoundaryShape3D.new()
		floor_body.add_child(collider)
		screen.add_child(floor_body)
		mannequin = RagdollFighter.new()
		mannequin.setup(seat, MatchManager.PLAYER_COLORS[seat], Vector3(0, 0.88, 0))
		screen.add_child(mannequin)
		mannequin.remove_from_group("fighters")
	mannequin.club_parts = profile.slots[slot]
	mannequin.player_color = MatchManager.PLAYER_COLORS[seat]
	mannequin._apply_player_appearance()
