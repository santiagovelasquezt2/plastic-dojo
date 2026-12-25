extends "res://scripts/ui/controller_panel.gd"
## Options > Credits (BACKLOG GAP-001). Reference facts: a ~6:35 roll in black
## and white type over a red and yellow sunburst, junk boats and karst
## mountains on water, with the arched logo top-left (research/09c §4.3).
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
const CLIP_TOP := 96.0
const CLIP_BOTTOM := 628.0
const FADE := 48.0
const COLUMN_X := 780.0
const COLUMN_WIDTH := 640.0
const LOGO_CENTER := Vector2(238, 92)
const PROMPT_CENTER := Vector2(640, 668)
const MUSIC_CONTEXT := &"credits"
const MUSIC_RETURN := &"options"
# Font height and line advance, indexed by Kind.
const SIZES := [44, 38, 25, 30, 24]
const ADVANCES := [60.0, 64.0, 34.0, 38.0, 32.0]
const GAP_BEFORE := [0.0, 88.0, 24.0, 0.0, 0.0]

## [section, [[role, [names]], ...]]
const ROLL := [
	["CAST", [["", ["Hero", "Master Bao", "Master Fen", "Master Master Mei",
			"Master Master Mei", "Master Kaito", "Master Sin"]],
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
		["Technical Requirements", ["Chris Scott", "Jonathin Morse", "Antel Powell",
				"Daniel Carrigan", "Nathan Alschbach", "Edmund Campbell", "Sean Davis",
				"Shaun Distor", "John Elberson", "Daniel Griego", "Ryan Halvorson",
				"Matthew Morgan", "Ryan Page", "Joseph Petronaci", "Noah VerSluis"]],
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
var _held := {}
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
	_held.clear()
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
	_held.clear()
	if _playing_cue and is_instance_valid(music):
		music.set_context(MUSIC_RETURN)
	_playing_cue = false
	closed.emit()


func fast_forwarding() -> bool:
	return not _held.is_empty()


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
	_held.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()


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
			_held.erase(id)
		elif action == &"ui_down":
			_held[id] = true
		return
	if not event.is_pressed():
		_held.erase(id)
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		close()
	elif action in [&"ui_accept", &"ui_down"]:
		_held[id] = true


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
				"height": height, "width": minf(width * .8, COLUMN_WIDTH),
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


# Black type on white for headings, white type on black for people.
func _roll_line(line: Dictionary) -> void:
	var dark: bool = line.kind in [Kind.SECTION, Kind.ROLE]
	var ink := Color(INK if dark else Color.WHITE, line.alpha)
	var edge := Color(Color.WHITE if dark else INK, line.alpha)
	_label(line.text, line.center, line.height, ink, edge, COLUMN_WIDTH, .8,
			12 if line.kind <= Kind.SECTION else 9)


func _backdrop() -> void:
	var center := Vector2(640, 440)
	draw_rect(Prompts.TV.BLEED, Color("ffc21c"))
	for i in 48:
		var angle := i * TAU / 48.0 + _phase * .03
		var ray := Vector2.from_angle(angle) * 1300
		var color := Color("d9261c") if i % 2 else Color("ffc21c")
		draw_polygon(PackedVector2Array([center, center + ray,
				center + ray.rotated(TAU / 48.0 + .001)]),
				PackedColorArray([Color("fff3a0"), color, color]))
	# Karst towers: far range first. Each is a steep, round-topped pillar.
	for peak in [Vector3(-60, 190, 250), Vector3(150, 130, 330), Vector3(330, 150, 190),
			Vector3(930, 170, 220), Vector3(1100, 140, 350), Vector3(1300, 220, 270)]:
		_karst(peak.x, peak.y, peak.z, Color("7a1d22"))
	for peak in [Vector3(20, 210, 150), Vector3(250, 120, 110), Vector3(1010, 160, 130),
			Vector3(1240, 190, 180)]:
		_karst(peak.x, peak.y, peak.z, Color("47101a"))
	draw_rect(Rect2(-160, 560, 1600, 250), Color("2b0a14"))
	for i in 26:
		var x := fposmod(i * 237.0 + _phase * (6 + i % 3 * 4), 1600) - 160
		var y := 572.0 + (i * 53) % 145
		draw_line(Vector2(x, y), Vector2(x + 34 + i % 4 * 14, y), Color("ffb02055"), 3, true)
	_junk(Vector2(200, 590 + sin(_phase * 1.1) * 3), 1.0)
	_junk(Vector2(400, 566 + sin(_phase * .8 + 2) * 2), .55)
	_junk(Vector2(1150, 578 + sin(_phase * .9 + 4) * 3), .75)


func _karst(x: float, width: float, height: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(-.62, 0), Vector2(-.42, .34), Vector2(-.36, .72), Vector2(-.22, .92),
			Vector2(-.04, 1), Vector2(.14, .94), Vector2(.2, .76), Vector2(.34, .66),
			Vector2(.4, .3), Vector2(.6, 0)]:
		points.append(Vector2(x + p.x * width, 564 - p.y * height))
	draw_colored_polygon(points, color)


# Silhouette of a junk: raised stern, two battened lug sails.
func _junk(at: Vector2, factor: float) -> void:
	var ink := Color("1a0509")
	var place := Transform2D(0, Vector2.ONE * factor, 0, at)
	draw_colored_polygon(place * PackedVector2Array([Vector2(-92, -18), Vector2(-60, -10),
			Vector2(52, -10), Vector2(98, -30), Vector2(72, 14), Vector2(-64, 14)]), ink)
	for sail: Vector3 in [Vector3(-34, 92, 58), Vector3(30, 128, 76)]:
		var x := sail.x
		var tall := sail.y
		var wide := sail.z
		draw_line(place * Vector2(x, -8), place * Vector2(x, -tall - 22), ink, 4 * factor, true)
		var outline := PackedVector2Array([Vector2(x - wide * .42, -tall),
				Vector2(x + wide * .34, -tall - 14), Vector2(x + wide * .56, -tall * .62),
				Vector2(x + wide * .5, -20), Vector2(x - wide * .5, -24)])
		draw_colored_polygon(place * outline, ink)
		for i in range(1, 4):
			var y := -24 - (tall - 24) * i / 4.0
			draw_line(place * Vector2(x - wide * .48, y), place * Vector2(x + wide * .52, y + 3),
					Color("d9261c99"), 2 * factor, true)


# Blister card: white molded rim with a hang-tab slot.
func _card() -> void:
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = Color("fffef9")
	rim.set_border_width_all(14)
	rim.set_corner_radius_all(34)
	rim.shadow_size = 7
	rim.shadow_color = Color("50270344")
	draw_style_box(rim, Rect2(8, 8, 1264, 704))
	var tab := PackedVector2Array([Vector2(505, 8), Vector2(775, 8), Vector2(748, 58),
			Vector2(532, 58)])
	draw_colored_polygon(tab, Color("fffef9"))
	var slot := StyleBoxFlat.new()
	slot.bg_color = Color("47101a")
	slot.set_corner_radius_all(9)
	draw_style_box(slot, Rect2(592, 24, 96, 18))


func _logo() -> void:
	var word := "PLASTIC DOJO"
	for i in word.length():
		var x := (i - (word.length() - 1) * .5) * 25.0
		var point := LOGO_CENTER + Vector2(x, x * x * .0014)
		draw_set_transform(point * size / BASE, x * .0028, size / BASE)
		var at := Vector2(-face.get_string_size(word[i], 0, -1, 40).x * .5, 14)
		draw_string_outline(face, at, word[i], 0, -1, 40, 18, Color.WHITE)
		draw_string_outline(face, at, word[i], 0, -1, 40, 10, Color("14080b"))
	# Fill in a second pass so a neighbour's backing cannot cover a letter.
	for i in word.length():
		var x := (i - (word.length() - 1) * .5) * 25.0
		var point := LOGO_CENTER + Vector2(x, x * x * .0014)
		draw_set_transform(point * size / BASE, x * .0028, size / BASE)
		var at := Vector2(-face.get_string_size(word[i], 0, -1, 40).x * .5, 14)
		draw_string(face, at, word[i], 0, -1, 40, Color("f5062e"))
	_base()
