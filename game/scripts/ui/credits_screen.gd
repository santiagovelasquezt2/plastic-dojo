extends "res://scripts/ui/controller_panel.gd"
## Options > Credits (BACKLOG GAP-001). Layout and colors follow still frames
## of the reference roll (video ZY6Std_lk_c, 6:35): a centered column, white
## headings with a black drop shadow, black names, a red to yellow sky with
## rays from the horizon, low karst peaks, junk boats on water and a small logo
## badge top-left. The blister-card rim is this build's theme, not reference.
## Names and music cues: research/04 §3 and §5, research/09c §3.1.
##
## Add as a child of the menu and call open(). While open it takes all key and
## pad input. Hold confirm or Down to fast-forward. Cancel returns. `closed`
## fires on every exit, `finished` only when the roll completes first.

signal closed
signal finished

enum Kind { TITLE, SECTION, ROLE, NAME, NOTE }

const ROLL_SECONDS := 395.0
const FAST_FORWARD := 6.0
const START_Y := 500.0
const CLIP_TOP := 52.0
const CLIP_BOTTOM := 628.0
const FADE := 24.0
const COLUMN_X := 640.0
const COLUMN_WIDTH := 760.0
const LOGO_CENTER := Vector2(118, 58)
const HORIZON := 620.0
const PROMPT_CENTER := Vector2(640, 668)
const MUSIC_CONTEXT := &"credits"
const MUSIC_RETURN := &"options"
# Font height and line advance, indexed by Kind. Reference spacing at 720p: names
# every 26 px, 32 px below a heading, 72 px from a name to the next heading.
const SIZES := [36, 30, 24, 24, 24]
const ADVANCES := [56.0, 44.0, 32.0, 26.4, 30.0]
const GAP_BEFORE := [0.0, 88.0, 46.0, 0.0, 0.0]

## [section, [[role, [names]], ...]]
const ROLL := [
	["CAST", [["", ["Hero", "Bao", "Hip", "Master Mei", "Master Mei",
			"Kaito", "Sin"]],
		["Kaito", ["Santiago Velasquez"]]]],
	["Plastic Dojo", [
		["Producer", ["Mattias Nygren"]],
		["Game Design", ["Björn Sunesson"]],
		["Art Director", ["Per Bergman"]],
		["Artists", ["Felix Eliasson", "Christer Johansson", "Henrik Larsson",
				"Patrik Lindkvist", "Marcus Ottvall"]],
		["Lead Gameplay Programmer", ["Nikolaos Theologou"]],
		["Gameplay Programmers", ["Carl Carenvall", "Magnus Giritzlehner", "Mattias Ottvall"]],
		["AI Programmer", ["Mattias Ivarsson"]],
		["Network Programmer", ["Ingmar Olsson"]],
		["Lead Engine Programmer", ["Andreas Johnsson"]],
		["Engine Programmers", ["Sebastian Karlsson", "Pixie Johan Anderson"]],
		["Additional Programming", ["David Simonsson"]],
		["Audio Director", ["Gustav Landbecker"]],
	]],
	["MUSIC", [
		["Music Production", ["SharpNine Music", "SiFu", "Sonix Music"]],
		["SharpNine", ["Plastic Dojo", "Kung Fu Theme", "City Park",
				"Master Fen’s Fishy Theme", "Master Master Mei’s Temple Tune",
				"Ninja Hideout Theme", "Master Bao’s Kung Fu Remix"]],
		["SiFu", ["Master Bao’s Theme", "Sharp Shooter Theme"]],
		["Credits Music", ["Peter W"]],
	]],
	["publisher WORLDWIDE STUDIOS", [
		["President", ["Shuhei Yoshida"]],
		["Senior Vice President", ["Michael Denny"]],
		["Director, XDev Studio Europe", ["John Rostron"]],
		["Executive Producer", ["Peter Smith"]],
		["Senior Producer", ["Phil Gaskell"]],
		["Associate Producer", ["Thomas O’Connor"]],
		["External Development", ["Angela Kaston", "Joanne Richardson"]],
		["Creative Director", ["Eric Matthews"]],
		["Art Director", ["Sam Coates"]],
		["Usability", ["David Tisserand"]],
		["Creative Services Manager", ["Dan Bardino"]],
		["Audiovisual Manager", ["Tim Roe"]],
		["Project Manager", ["Petra Cattanach"]],
		["Sound Design", ["Ash Sargant", "Stephen O’Callaghan"]],
		["Video Editing", ["Michael Bowyer", "Arran Green", "Andy Robinson"]],
	]],
	["publisher QUALITY ASSURANCE", [
		["Head of First Party QA", ["David Parkinson"]],
		["QA Coordinator", ["Sara Shaw"]],
		["Planning Coordinator", ["Shaun Leach"]],
		["Test Manager", ["Gareth Spencer"]],
		["Localisation Test Manager", ["Nadine Martin"]],
		["Functional Test Supervisor", ["Fraser McLachlan"]],
		["Lead Tester", ["Jenny Newby"]],
		["Testers", ["Andrew Conlan", "Peter Fell", "Sean Moran", "Rachael Sumner"]],
		["Technical Requirements Supervisor", ["Paul French"]],
		["Technical Requirements Leads", ["David Hill", "John Hale"]],
		["Localisation", ["Vanessa Shallcross", "Sandra Raue", "Kristie Wang"]],
		["Localisation Test Supervisors", ["Alberto Pérez", "Pauline Brisoux"]],
		["Localisation Test Lead", ["Katharina Scharpf"]],
		["Localisation Testers", ["Gianni Bianchini", "Rosa Crespo", "Benoît Provôt"]],
		["QA Support", ["Anthony Gill", "Neil Moran", "Andrew Ormandy"]],
		["Technical QA", ["Christian Hopley", "Barry Fearns", "Michael Bishop"]],
		["Online QA", ["Michael Kennedy", "Nick Wilkie"]],
		["Format QA and Submissions", ["Geoff Rens", "Dave Bennett"]],
	]],
	["publisher MARKETING", [
		["Heads of Marketing", ["Simon Rutter", "Mark Hardy"]],
		["Software Manager", ["Toby Morrish"]],
		["Public Relations", ["Araceli Perez", "Thelma Badu"]],
		["Product Manager", ["Cristina Guiliano"]],
		["Release Manager", ["Robert Walker"]],
	]],
	["publisher SANTA MONICA", [
		["Producer", ["Josh Miller"]],
		["Managing Producer", ["Petro Piaseckyj"]],
		["International Software Development", ["Barbara House"]],
		["Product Development", ["Allan Becker", "Scott Rohde"]],
		["Global Platform Vice President", ["Charles Connoy"]],
		["Operations Manager", ["Ken Miyaki"]],
		["Integration", ["David Cottrell", "Mohammed Khan", "Baylor Triplett"]],
		["Development Managers", ["Sree Santhosh", "Russ Patterson", "Mark Jacob"]],
		["Senior Engineers", ["Simon Dawson", "Rolando Simeon"]],
		["Database", ["Ed O’Leary"]],
		["QA Directors", ["Ritchard Markelz", "Jeff Wilkerson"]],
		["Test Management", ["Tim Vanlaw", "Andrew Vecchio Moore", "Sean D. Valencia"]],
		["Test Leads", ["Ian Jones", "Guillermo Garcia"]],
		["Lab Technician", ["Vince Loughney"]],
		["Game Analysts", ["Robert Boggs", "Joshua Ellington", "Ben Fisher", "Eric Malaver",
				"Michael McDonald", "Jorge Rivera", "David Santos", "Shaun Sweeney"]],
		["Network Testing", ["J. Cruz Garcia", "Paul J. Flannigan", "Greg Hicks",
				"Robby Cheverton", "Will Cao", "Esau Garcia"]],
		["Technical Requirements Lead", ["Chris Scott"]],
		["Sr. Quality Assurance Tester, TRC Test Team", ["Johnathin Morse"]],
		["Quality Assurance Testers, TRC Test Team", ["Daniel Carrigan", "Antel Powell"]],
		["Contingent Game Test Analysts, TRC Test Team", ["Sean Davis", "Joseph Petronaci",
				"Shaun Distor", "Ryan Page", "John Elberson", "Dan Griego", "Matt Morgan",
				"Nathan Alschbach", "Noah Versluis", "Ryan Halvorson", "Edmund Campbell"]],
		["QA Support", ["Christian Davis", "Chris Cromwell", "Derek Baurmann", "Andre Curtis",
				"Daniel Armendariz", "Michael J. Brown", "Brandon Fenton", "Tad Goddard",
				"Edward O’Neill", "Joseph Schmedding", "Dave Smith"]],
		["Program and Release", ["Jim Wallace", "Matt Harper", "Eric Ippolito",
				"Justin Flores", "Ronald Pascucci"]],
		["DevSuite Web Services", ["John Hirai"]],
		["Infrastructure", ["Adam Harris", "Monique Fraser", "Derrell Jenkins",
				"Steven Kirk", "Tom Perrine", "David Thach"]],
		["Marketing", ["Scott A. Steinberg", "Chip Blundell", "Stephanie Yoshimoto",
				"Asad Qizilbash", "Brian Chou", "Brian Dunn"]],
		["PlayStation Network", ["Susan Nourai Panico", "Eric Lempel", "Grace Chen",
				"Rommel Hernandez", "Jen Woldman", "Nick Colberg", "Christopher Cabcabin",
				"Noel Silvia", "James Riordan", "Richard Daniels"]],
	]],
	["JAPAN STUDIO", [
		["Supervisor", ["Yasuhide Kobayashi"]],
		["Vice President", ["YeonKyung Kim"]],
		["Producer", ["Jonah Masaru Nagai"]],
		["Associate Producer", ["Reiko Sekine"]],
		["Logo Design", ["Hironori Komiya", "Yasuko Nii", "Sei Kokubu"]],
		["QA", ["Tatsuo Shinozaki", "Takahito Endou", "Takanori Honda", "Kahori Ito",
				"Haruyuki Kinoshita", "Yusuke Yoshii"]],
	]],
	["publisher JAPAN AND ASIA", [
		["Supervisors", ["Shawn Layden", "Seigi Sasaki"]],
		["Marketing", ["Taku Nishijima", "Kazuhiro Noya"]],
		["PlayStation Store", ["Kiyomi Funatsu", "Katsuhiro Miki", "Yoshichika Koike"]],
		["Executive Producer, Asia", ["Katsuhiko Kanazawa"]],
		["Chinese Localisation", ["Yuen-Yuen Chen", "Shao-Chu Chou", "Hakuki Lin",
				"Ming-Lung Liou", "Sheng-Jung Yu"]],
		["Korean Production", ["Yong-Hyuk Charles Chang", "Tammy Kim"]],
		["Korean QA", ["Ki-Bong Kim", "Tae-Min Kim", "Jae-Sang Cho", "Boas Kim",
				"Byoung-Joon Kim"]],
		["Manufacturing", ["Yoshinori Akiyama", "Takashi Fujii"]],
		["Graphic Design", ["Seung-Yeon Lee", "Jin-Hee Park"]],
		["Korean Marketing", ["Seung-Jun Ha", "Chul-Yoon Jung", "Yoon-Hee Kang"]],
		["Korean Public Relations", ["Seo-Yun Park"]],
	]],
	["SPECIAL THANKS", [
		["Plastic Dojo", ["Marcus Bengtsson", "Freddie Hogblad", "Oskar Johansson",
				"Richard Nevén", "Maria Nilsson", "Erik Sjöblom", "Frida Tinglöf",
				"Patrik Vörén", "Pete", "Phil", "Tom", "GamePort",
				"Näringslivsstiftelsen", "and all testers"]],
		["publisher", ["Jim Bass", "Sally Buchanan", "Peter Dille", "Rob Dyer", "Kaz Hirai",
				"Ian Jackson", "Glenn Nash", "Phil Rosenberg", "Riley R. Russell III",
				"Jack Tretton", "Shuhei Yoshida"]],
		["Friends and Colleagues", ["Jon Anning", "Sam Bennett", "Lee Clare", "Leo Cubbin",
				"Phil Gaskell", "Stephen Griffiths", "Santiago Velasquez", "Scott Johnson",
				"Robert Karp", "Jon Kay", "Ray Khalastchi", "Mike Kavallierou",
				"Simon Livesey", "John McLaughlin", "Paul Miller", "Mark O’Connor",
				"Matthew Knight", "Jean-Paul Roberts", "Tim Roe", "Naomi Summerscales",
				"Stuart Tilley", "Lee Travers"]],
	]],
]

## The host may assign its director. Otherwise open() looks for one by name.
var music: MusicDirector
## Pixels of roll travelled, in 1280 x 720 design space.
var scroll := 0.0
## Each entry is {text, kind, y}; y is the line center before scrolling.
var lines: Array[Dictionary] = []
var scroll_length := 0.0
var _fast_holds := {}
var _playing_cue := false
var _phase := 0.0


func _ready() -> void:
	super()
	Prompts.TV.fit(self)
	_layout()
	hide()
	set_process(false)
	pads.seat_disconnected.connect(_release_all.unbind(1))
	Input.joy_connection_changed.connect(_release_all.unbind(2))


func _layout() -> void:
	lines.clear()
	var y := 0.0
	y = _line("CREDITS", Kind.TITLE, y)
	y = _line("The original Plastic Dojo: Plastic Dojo", Kind.NOTE, y)
	y = _line("console, 2009", Kind.NOTE, y)
	y = _line("Plastic Dojo is an unofficial fan recreation", Kind.NOTE, y)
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
	_fast_holds.clear()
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
	_fast_holds.clear()
	if _playing_cue and is_instance_valid(music):
		music.set_context(MUSIC_RETURN)
	_playing_cue = false
	closed.emit()


func fast_forwarding() -> bool:
	return not _fast_holds.is_empty()


func scroll_speed() -> float:
	return scroll_length / ROLL_SECONDS * (FAST_FORWARD if fast_forwarding() else 1.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_phase = fmod(_phase + delta, TAU * 100)
	scroll = minf(scroll + scroll_speed() * delta, scroll_length)
	queue_redraw()
	if scroll >= scroll_length:
		finished.emit()
		close()


func _release_all() -> void:
	_fast_holds.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fast_holds.clear()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		handle(event)


func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	var action := pads.ui_action(event)
	var id := Vector3i(0, event.device, 0)
	if event is InputEventKey:
		id = Vector3i(1, event.device, Router.Actions.key(event))
	elif event is InputEventJoypadButton:
		id = Vector3i(2, event.device, event.button_index)
	elif event is InputEventJoypadMotion:
		# Sticks report one navigation edge. Release is the return to center.
		if event.axis != JOY_AXIS_LEFT_Y:
			return
		id = Vector3i(3, event.device, event.axis)
		if event.axis_value < Router.Actions.MENU_RELEASE:
			_fast_holds.erase(id)
		elif action == &"ui_down":
			_fast_holds[id] = true
		return
	if not event.is_pressed():
		_fast_holds.erase(id)
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		close()
	elif action in [&"ui_accept", &"ui_down"]:
		_fast_holds[id] = true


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


func prompt_items() -> Array:
	return [[Prompts.button(pads, "confirm"), "Hold: Fast Forward"],
			[Prompts.button(pads, "cancel"), "Back"]]


func _draw() -> void:
	_base()
	_backdrop()
	_card()
	_logo()
	for line in visible_lines():
		_roll_line(line)
	var items := prompt_items()
	var rect := Prompts.TV.prompt_rect(pads.prompt_kind, items, PROMPT_CENTER, 800)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("ffce22")
	plate.border_color = CREAM
	plate.set_border_width_all(4)
	plate.set_corner_radius_all(26)
	draw_style_box(plate, rect.grow_individual(22, 7, 22, 7))
	Prompts.TV.prompt(self, pads.prompt_kind, items, PROMPT_CENTER, 800)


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


# Blister card: thin white molded rim with a shallow hang tab.
func _card() -> void:
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = Color("fffef9")
	rim.set_border_width_all(9)
	rim.set_corner_radius_all(30)
	rim.shadow_size = 5
	rim.shadow_color = Color("30000044")
	draw_style_box(rim, Rect2(6, 6, 1268, 708))
	draw_colored_polygon(PackedVector2Array([Vector2(548, 8), Vector2(732, 8),
			Vector2(714, 40), Vector2(566, 40)]), Color("fffef9"))
	var slot := StyleBoxFlat.new()
	slot.bg_color = Color("5a0610")
	slot.set_corner_radius_all(6)
	draw_style_box(slot, Rect2(604, 18, 72, 12))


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
