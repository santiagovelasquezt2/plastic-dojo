extends "res://scripts/ui/controller_panel.gd"
## Options > Credits. Centered column, white headings with a black drop shadow,
## black names, a red to yellow sky with rays from the horizon, low karst
## peaks, junk boats on water and a small logo badge top-left.
##
## Add as a child of the menu and call open(). While open it takes all key and
## pad input. Cancel returns. `closed`
## fires on every exit, `finished` only when the roll completes first.

signal closed
signal finished

enum Kind { TITLE, SECTION, ROLE, NAME, NOTE }

const ROLL_SECONDS := 75.0
const START_Y := 500.0
const CLIP_TOP := 52.0
const CLIP_BOTTOM := 628.0
const FADE := 24.0
const COLUMN_X := 640.0
const COLUMN_WIDTH := 760.0
const LOGO_CENTER := Vector2(118, 58)
const HORIZON := 620.0
const MUSIC_CONTEXT := &"credits"
const MUSIC_RETURN := &"options"
# Font height and line advance, indexed by Kind. At 720p: names every 26 px,
# 32 px below a heading, 72 px from a name to the next heading.
const SIZES := [36, 30, 24, 24, 24]
const ADVANCES := [56.0, 44.0, 32.0, 26.4, 30.0]
const GAP_BEFORE := [0.0, 88.0, 46.0, 0.0, 0.0]

## [section, [[role, [names]], ...]]
const ROLL := [
	["PLASTIC DOJO", [
		["Created By", ["Santiago Velasquez"]],
		["Game Design & Direction", ["Santiago Velasquez"]],
		["Physics, Combat & Gameplay", ["Santiago Velasquez"]],
		["Art, Stages & Action Figures", ["Santiago Velasquez"]],
		["UI, Menus & Controller Support", ["Santiago Velasquez"]],
		["Audio & Sound Design", ["Santiago Velasquez"]],
	]],
	["DOJO CAST", [
		["Masters & Fighters", [
			"Kaito", "Master Bao", "Master Fen", "Master Mei",
			"Master Goro", "Master Ren", "Master Kuro",
		]],
		["Dojo Announcer", ["The Grandmaster"]],
	]],
	["MUSIC", [
		["Original Soundtrack", [
			"Plastic Dojo Theme",
			"Glade Morning",
			"Bamboo Reeds",
			"Lantern Groove",
			"Staring Forest Mist",
			"Mountain Plucks",
			"Temple Twang",
			"Dojo Workshop",
		]],
	]],
	["BUILT WITH", [
		["Engine & Physics", ["Godot Engine", "Jolt Physics"]],
		["3D & Asset Tools", ["Blender"]],
	]],
	["SPECIAL THANKS", [
		["Playtesters & Friends", [
			"Everyone who picked up a controller",
			"and stepped into the Plastic Dojo",
		]],
	]],
]

## The host may assign its director. Otherwise open() looks for one by name.
var music: MusicDirector
## Pixels of roll travelled, in 1280 x 720 design space.
var scroll := 0.0
## Each entry is {text, kind, y}; y is the line center before scrolling.
var lines: Array[Dictionary] = []
var scroll_length := 0.0
var _playing_cue := false
var _phase := 0.0


func _ready() -> void:
	super()
	Prompts.TV.fit(self)
	_layout()
	hide()
	set_process(false)


func _layout() -> void:
	lines.clear()
	var y := 0.0
	y = _line("CREDITS", Kind.TITLE, y)
	y = _line("Plastic Dojo", Kind.NOTE, y)
	y = _line("An original action-figure martial arts brawler", Kind.NOTE, y)
	y = _line("by Santiago Velasquez", Kind.NOTE, y)
	for section in ROLL:
		y = _line(section[0], Kind.SECTION, y)
		for group in section[1]:
			if not group[0].is_empty():
				y = _line(group[0], Kind.ROLE, y)
			for person: String in group[1]:
				y = _line(person, Kind.NAME, y)
	# The roll ends when the last line has left the top of the window.
	scroll_length = START_Y + lines[-1].y - CLIP_TOP


func _line(text: String, kind: Kind, y: float) -> float:
	if not lines.is_empty():
		y += GAP_BEFORE[kind]
	lines.append({"text": text, "kind": kind, "y": y})
	return y + ADVANCES[kind]


func open() -> void:
	scroll = 0.0
	show()
	set_process(true)
	if not is_instance_valid(music):
		music = get_tree().root.find_child("MusicDirector", true, false) as MusicDirector
	# A director without a credits cue returns empty and keeps the menu bed.
	_playing_cue = music != null and music.set_context(MUSIC_CONTEXT) != &""
	queue_redraw()


func close() -> void:
	if not visible:
		return
	hide()
	set_process(false)
	if _playing_cue and is_instance_valid(music):
		music.set_context(MUSIC_RETURN)
	_playing_cue = false
	closed.emit()


func scroll_speed() -> float:
	return scroll_length / ROLL_SECONDS


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_phase = fmod(_phase + delta, TAU * 100)
	scroll = minf(scroll + scroll_speed() * delta, scroll_length)
	queue_redraw()
	if scroll >= scroll_length:
		finished.emit()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		handle(event)


func handle(event: InputEvent) -> void:
	if not event.is_echo() and pads.ui_action(event) == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		close()


## Lines inside the roll window as {text, kind, center, height, width, alpha}.
func visible_lines() -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	for line in lines:
		var y: float = START_Y + line.y - scroll
		var height: int = SIZES[line.kind]
		var half := height * .5
		if y - half < CLIP_TOP or y + half > CLIP_BOTTOM:
			continue
		var width := face.get_string_size(line.text, 0, -1, height).x
		shown.append({"text": line.text, "kind": line.kind, "center": Vector2(COLUMN_X, y),
				"height": height, "width": minf(width, COLUMN_WIDTH),
				"alpha": clampf(minf(y - half - CLIP_TOP, CLIP_BOTTOM - y - half) / FADE, 0, 1)})
	return shown


func _draw() -> void:
	_base()
	_backdrop()
	_logo()
	for line in visible_lines():
		_roll_line(line)


# White headings with a hard black shadow; plain black names.
func _roll_line(line: Dictionary) -> void:
	if line.kind == Kind.NAME:
		_text(line, Vector2.ZERO, Color.BLACK)
	else:
		_text(line, Vector2(2, 2), Color.BLACK)
		_text(line, Vector2.ZERO, Color.WHITE)


func _text(line: Dictionary, offset: Vector2, ink: Color) -> void:
	_label(line.text, line.center + offset, line.height, Color(ink, line.alpha),
			Color.TRANSPARENT, COLUMN_WIDTH, 1.0)


func _backdrop() -> void:
	_gradient([-90, 40, 210, 370, 480, 570, HORIZON], [Color("7c0410"), Color("990812"),
			Color("c81512"), Color("ee5a10"), Color("fdbc12"), Color("fff01e"),
			Color("fff86a")])
	var sun := Vector2(640, HORIZON + 40)
	for i in 13:
		var angle := PI + (i + .5) * PI / 13.0 + sin(_phase * .2) * .02
		var reach := Vector2.from_angle(angle) * 900
		draw_polygon(PackedVector2Array([sun, sun + reach.rotated(-.04), sun + reach.rotated(.04)]),
				PackedColorArray([Color("fffb8ccc"), Color("ffd94a22"), Color("ffd94a22")]))
	# Low karst range on the horizon: (center x, width, height).
	for peak in [Vector3(205, 120, 42), Vector3(270, 90, 66), Vector3(345, 130, 82),
			Vector3(410, 80, 48), Vector3(510, 110, 30), Vector3(585, 140, 58),
			Vector3(650, 90, 40), Vector3(790, 120, 52)]:
		_karst(peak.x, peak.y, peak.z, Color("ea5a12"))
	_gradient([HORIZON, 660, 720, 810], [Color("f9a21c"), Color("d5421a"), Color("7a0c10"),
			Color("3c0408")])
	for i in 22:
		var x := fposmod(i * 237.0 + _phase * (5 + i % 3 * 3), 1600) - 160
		var y := HORIZON + 8 + (i * 53) % 90
		draw_line(Vector2(x, y), Vector2(x + 30 + i % 4 * 12, y), Color("ffd03044"), 2, true)
	for boat: Vector4 in [Vector4(70, 690, 1.0, 1.1), Vector4(878, 632, .24, .8),
			Vector4(1180, 644, .45, .9), Vector4(1232, 682, .72, .7)]:
		_junk(Vector2(boat.x, boat.y + sin(_phase * boat.w + boat.x) * 2), boat.z)


# Full-width vertical gradient through the given (y, color) stops.
func _gradient(stops: Array, colors: Array) -> void:
	for i in stops.size() - 1:
		var top: float = stops[i]
		var bottom: float = stops[i + 1]
		draw_polygon(PackedVector2Array([Vector2(-160, top), Vector2(1440, top),
				Vector2(1440, bottom), Vector2(-160, bottom)]),
				PackedColorArray([colors[i], colors[i], colors[i + 1], colors[i + 1]]))


func _karst(x: float, width: float, height: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(-.6, 0), Vector2(-.38, .3), Vector2(-.3, .74), Vector2(-.14, .7),
			Vector2(-.03, 1), Vector2(.13, .92), Vector2(.2, .6), Vector2(.34, .64),
			Vector2(.42, .24), Vector2(.6, 0)]:
		points.append(Vector2(x + p.x * width, HORIZON - p.y * height))
	draw_colored_polygon(points, color)


# Black silhouette of a junk: raised stern, two battened lug sails.
func _junk(at: Vector2, factor: float) -> void:
	var ink := Color("0c0203")
	var place := Transform2D(0, Vector2.ONE * factor, 0, at)
	draw_colored_polygon(place * PackedVector2Array([Vector2(-72, -20), Vector2(-46, -10),
			Vector2(40, -10), Vector2(68, -28), Vector2(50, 8), Vector2(-50, 8)]), ink)
	for sail in [Vector3(-30, 90, 48), Vector3(22, 126, 66)]:
		var x: float = sail.x
		var tall: float = sail.y
		var wide: float = sail.z
		draw_line(place * Vector2(x, -8), place * Vector2(x, -tall - 14), ink, 3 * factor, true)
		draw_colored_polygon(place * PackedVector2Array([Vector2(x - wide * .42, -tall * .84),
				Vector2(x + wide * .12, -tall - 8), Vector2(x + wide * .46, -tall * .64),
				Vector2(x + wide * .5, -18), Vector2(x - wide * .5, -22)]), ink)


# Compact arched badge: white die-cut, black ink, red letters.
func _logo() -> void:
	var word := "PLASTIC DOJO"
	for layer in [[14, Color.WHITE], [8, Color("14080b")], [0, Color("f5062e")]]:
		for i in word.length():
			var x := (i - (word.length() - 1) * .5) * 14.0
			var point := LOGO_CENTER + Vector2(x, x * x * .0022)
			draw_set_transform(point * size / BASE, x * .0044, size / BASE)
			var at := Vector2(-face.get_string_size(word[i], 0, -1, 24).x * .5, 8)
			if layer[0] > 0:
				draw_string_outline(face, at, word[i], 0, -1, 24, layer[0], layer[1])
			else:
				draw_string(face, at, word[i], 0, -1, 24, layer[1])
	_base()
