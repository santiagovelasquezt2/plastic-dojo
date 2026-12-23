extends "res://scripts/ui/controller_panel.gd"
## Plastic Dojo blister-card cover. Render the project rigs once in a
## separate studio. The animated ink and sunburst stay in canvas space.
signal selected(index: int)
signal claimed(seat: int)
signal reset

const Quick := preload("res://scripts/ui/quick_match.gd")
const Settings := preload("res://scripts/ui/controller_settings.gd")
const FIGURES := [preload("res://scenes/characters/fighter_p1.tscn"),
		preload("res://scenes/characters/master_bao.tscn"), preload("res://scenes/characters/fighter_p2.tscn")]
enum Item { QUICK, PLAYERS, MULTIPLAYER, CHALLENGES, EDITOR, SETTINGS }
const CHOICES := ["QUICK MATCH", "PLAYERS", "MULTIPLAYER", "CHALLENGES", "CHARACTER EDITOR", "SETTINGS"]
var waiting := true
var quick := Quick.new()
var settings := Settings.new()
var figures: SubViewport
var phase := 0.0
var logo := FontVariation.new()


func _ready() -> void:
	super()
	Prompts.TV.fit(self)
	logo.base_font = face.base_font
	logo.variation_embolden = 1.65
	logo.variation_transform = Transform2D(Vector2(1, 0), Vector2(-.12, 1), Vector2.ZERO)
	if DisplayServer.get_name() != "headless":
		_studio()
	add_child(quick)
	add_child(settings)


func _studio() -> void:
	figures = SubViewport.new()
	figures.size = Vector2i(1920, 1080)
	figures.transparent_bg = true
	figures.own_world_3d = true
	figures.msaa_3d = Viewport.MSAA_2X
	figures.render_target_update_mode = SubViewport.UPDATE_ONCE
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.875
	camera.position = Vector3(0, 1.15, 6)
	figures.add_child(camera)
	for light in [Vector3(-34, -30, 1.22), Vector3(-14, 47, .48), Vector3(-22, -146, 1.47)]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = Vector3(light.x, light.y, 0)
		lamp.light_energy = light.z
		lamp.light_color = Color("ffebcd") if light.y < 0 else Color("c6dcff")
		figures.add_child(lamp)
	for i in 3:
		var model: Node3D = FIGURES[i].instantiate()
		if i != 1:
			model.combat_stance = true
			model.match_fill = .8
		model.position = [Vector3(-1.03, -.10, 0), Vector3(0, -.28, -.9), Vector3(1.02, -.10, 0)][i]
		model.rotation_degrees = [Vector3(0, 29, -5), Vector3(0, 0, 0), Vector3(0, -32, 5)][i]
		if i == 1:
			model.scale = Vector3.ONE * 1.04
			_salute(model)
		figures.add_child(model)
	add_child(figures)


func _salute(model: Node3D) -> void:
	# Turn the existing shoulder, elbow and wrist pivots in model space.
	for side in ["L", "R"]:
		var direction := 1.0 if side == "L" else -1.0
		var upper: Node3D = model.find_child("UpperArm" + side)
		var lower: Node3D = upper.get_node("LowerArm" + side)
		var hand: Node3D = lower.get_node("Hand" + side)
		var elbow := Vector3(.062 * direction, -.085, .051).normalized()
		var wrist := Vector3(-.10 * direction, -.01, .254).normalized()
		upper.basis = Basis(Quaternion(lower.position.normalized(), elbow))
		var forearm := Basis(Quaternion(hand.position.normalized(), wrist))
		lower.basis = upper.basis.inverse() * forearm
		hand.basis = forearm.inverse() * Basis(Vector3.FORWARD, direction * 1.50)


func _process(delta: float) -> void:
	if is_visible_in_tree() and not quick.visible and not settings.visible:
		phase = fmod(phase + delta, TAU * 20)
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	if settings.visible:
		settings.handle(event)
		return
	if quick.visible:
		quick.handle(event)
		return
	var action := pads.ui_action(event)
	var start: bool = event is InputEventJoypadButton and event.pressed and pads.event_action(event) == &"pause"
	if waiting:
		if action != &"ui_accept" and not start:
			return
		var seat := -1
		if event is InputEventJoypadButton:
			seat = pads.join(event.device)
		elif event is InputEventKey and pads.join_keyboard(0):
			seat = 0
		if seat < 0:
			return
		get_node("/root/Voices").ready_voice(seat)
		waiting = false
		cursor = 0
		claimed.emit(seat)
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		waiting = true
		reset.emit()
	elif action == &"ui_accept" or start:
		VoiceBank.cue(&"menu.accept")
		match cursor:
			Item.QUICK: quick.open()
			Item.SETTINGS: settings.open()
			_: selected.emit(cursor)
	elif not _move(action, CHOICES.size()):
		return
	get_viewport().set_input_as_handled()


func _cover() -> void:
	_base()
	var center := Vector2(640, 400)
	draw_rect(Prompts.TV.BLEED, Color("ffbb16"))
	for i in 64:
		var angle := i * TAU / 64.0 + phase * .05
		var ray := Vector2.from_angle(angle) * 1060
		var inner := Color("fff6ad")
		var outer := Color("f89812") if i % 2 else Color("ffd934")
		draw_polygon(PackedVector2Array([center, center + ray, center + ray.rotated(TAU / 64.0 + .001)]),
				PackedColorArray([inner, outer, outer]))
	if figures:
		draw_texture_rect(figures.get_texture(), Prompts.TV.BLEED, false)
	# Molded bevel and stepped hanger at the top of the package.
	var edge := PackedVector2Array([Vector2(-170, 201), Vector2(355, 18), Vector2(525, 18),
			Vector2(548, 2), Vector2(732, 2), Vector2(755, 18), Vector2(925, 18), Vector2(1450, 201)])
	var cap := edge.duplicate()
	cap.append_array(PackedVector2Array([Vector2(1450, -100), Vector2(-170, -100)]))
	draw_colored_polygon(cap, Color("fffef9"))
	draw_polyline(edge, Color("50270355"), 25, true)
	draw_polyline(edge, Color("dfdeda"), 17, true)
	draw_polyline(edge, Color.WHITE, 11, true)


func _wordmark() -> void:
	# Two bent edges form the die-cut ink backing. Give narrow letters
	# their own advances so the I doesn't turn into a solid block.
	var backing := PackedVector2Array()
	for sign_y in [-1, 1]:
		for i in 43:
			var x: int = (21 - i) * 16 * sign_y
			var p := Vector2(640 + x, 102 + x * x * .00056)
			backing.append(p + Vector2(0, sign_y * 66).rotated(x * .00104))
	backing.append(backing[0])
	var shadow := Transform2D(0, Vector2(0, 9)) * backing
	draw_polyline(shadow, Color("692f0066"), 24, true)
	draw_polyline(backing, Color.WHITE, 24, true)
	draw_polyline(backing, Color("14080b"), 10, true)
	draw_colored_polygon(backing.slice(0, -1), Color("14080b"))
	var word := "PLASTICDOJO"
	var advances := [-309, -251, -193, -136, -77, -34, 10, 103, 161, 221, 279]
	for i in word.length():
		var x: int = advances[i]
		var y := 102 + x * x * .00056
		var h := 117 + (i * 19) % 21
		var width := logo.get_string_size(word[i], 0, -1, h).x
		var point := Vector2(651 + x, y)
		var stretch := (24.0 if word[i] == "I" else 56.0) / width
		draw_set_transform(point * size / BASE, x * .00104, size / BASE * Vector2(stretch, 1))
		var origin := Vector2(-width * .5, h * .35)
		draw_string(logo, origin + Vector2(0, 5), word[i], 0, -1, h, Color("840321"))
		draw_string(logo, origin, word[i], 0, -1, h, Color("f5062e"))
	_base()


func _draw() -> void:
	_cover()
	_wordmark()
	if waiting:
		var pulse := sin(phase * 3)
		_label("PRESS START", Vector2(640, 543 + 3 * pulse), 51, CREAM, INK, 500, .8, 15)
		var items := [[Prompts.button(pads, "confirm"), "Play"]]
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(32)
		box.set_border_width_all(4)
		box.border_color = CREAM
		box.bg_color = Color("ffce22")
		box.shadow_size = 6
		box.shadow_offset = Vector2(0, 4)
		draw_style_box(box, Rect2(532, 582, 216, 63))
		Prompts.TV.prompt(self, pads.prompt_kind, items, Vector2(640, 613), 190)
	else:
		for i in CHOICES.size():
			var active := i == cursor
			var y := 416 + 46 * i
			_label(CHOICES[i], Vector2(640, y), 44 if active else 36,
					ORANGE if active else CREAM, INK, 482, .74, 13)
