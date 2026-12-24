extends SceneTree
## Sound-demo capture driver. Run through Godot's movie writer (AudioBank,
## VoiceBank and MusicDirector play when --write-movie is active) or headless
## for a deterministic "[SND]" cue log. Usage:
##   --script res://tools/record_sound_demo.gd -- <scenario> [key=value ...]
## Scenarios: combo, menu, editor, match.
const MAIN := preload("res://scenes/main.tscn")
const HOST := 3
const DOWN := JOY_BUTTON_DPAD_DOWN
const UP := JOY_BUTTON_DPAD_UP
const LEFT := JOY_BUTTON_DPAD_LEFT
const RIGHT := JOY_BUTTON_DPAD_RIGHT
const PLAY := JOY_BUTTON_A
const BACK := JOY_BUTTON_B
const START := JOY_BUTTON_START

var scenario := ""
var opts := {}
var host: Node
var pads: Node
var arena: Node
var ticks := 0
var rate := 120
var steps: Array = []
var seen := {}
var music := ""
var quit_at := 24.0
var sfx_bank: Node


func _initialize() -> void:
	Engine.physics_ticks_per_second = rate
	_setup.call_deferred()


func _setup() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Expected a scenario after --")
		quit(1)
		return
	scenario = args[0]
	for a in args.slice(1):
		opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	quit_at = float(opts.get("quit", "24"))
	pads = root.get_node("Pads")
	pads.simulate_connect(0, "Xbox Controller")
	pads.simulate_connect(HOST, "DualSense")
	host = MAIN.instantiate()
	root.add_child(host)
	root.get_node("Voices").event_started.connect(_voice_started)
	match scenario:
		"combo": _combo()
		"menu": _menu()
		"editor": _editor()
		"match": _match()
		_:
			printerr("Unknown scenario ", scenario)
			quit(1)
			return
	steps.sort_custom(func(a, b): return a[0] < b[0])
	physics_frame.connect(_tick)


func _at(sec: float, call: Callable) -> void:
	steps.append([roundi(sec * rate), call])


func _tap(button: JoyButton) -> void:
	pads.simulate_button(HOST, button, true)
	pads.simulate_button(HOST, button, false)


func _taps(sec: float, buttons: Array, gap := 0.7) -> void:
	for i in buttons.size():
		_at(sec + i * gap, _tap.bind(buttons[i]))


func _menu() -> void:
	host.begin_title()
	_taps(0.8, [START])
	_taps(2.6, [DOWN, DOWN, UP, UP])
	_taps(6.0, [DOWN, DOWN, PLAY])
	_taps(8.5, [DOWN, UP, PLAY])
	_taps(11.0, [BACK, BACK])


func _editor() -> void:
	host.begin_title()
	_taps(0.8, [START])
	_taps(2.4, [DOWN, DOWN, DOWN, DOWN, PLAY], 0.55)
	_taps(6.5, [RIGHT, DOWN, LEFT, PLAY, RIGHT, PLAY, LEFT], 0.8)


func _combo() -> void:
	var launch := PackedStringArray([
		"--players=2",
		"--bots=",
		"--stage=Glade",
		"--mode=Deathmatch",
		"--seed=11",
		"--seconds=30",
	])
	host._debug_launch(launch)
	arena = host.get_node("GladeMatch")
	# Place P1 and P2 close on the flat center deck and drive real physics combos
	# (punch opener -> follow -> finisher, kick opener -> follow -> launcher, heavy, pot, KO).
	_at(0.15, func():
		var p1 = arena.fighters[0]
		var p2 = arena.fighters[1]
		p1.facing = 1
		p2.facing = -1
		p2.global_position = p1.global_position + Vector3(0.82, 0, 0) * ActiveRagdollFighter.H)
	# Clean punch string: P -> P -> P
	_at(1.2, func(): _strike(0, &"punch", Vector2.RIGHT))
	_at(1.48, func(): _strike(0, &"punch", Vector2.RIGHT))
	_at(1.76, func(): _strike(0, &"punch", Vector2.RIGHT))
	# Reposition & kick string: K -> K -> K -> K
	_at(3.4, _reposition.bind(0.68))
	_at(3.8, func(): _strike(0, &"kick", Vector2.RIGHT))
	_at(4.06, func(): _strike(0, &"kick", Vector2.RIGHT))
	_at(4.32, func(): _strike(0, &"kick", Vector2.RIGHT))
	_at(4.58, func(): _strike(0, &"kick", Vector2.RIGHT))
	# Heavy punch & heavy kick (direct finisher wood_thump + crack)
	_at(6.1, _reposition.bind(0.75))
	_at(6.4, func(): _audition_link(0, &"punch", 0))
	_at(6.75, func(): _audition_link(0, &"punch", 1))
	_at(7.10, func(): _audition_link(0, &"punch", -1))
	_at(8.1, func(): _audition_link(0, &"kick", 0))
	_at(8.45, func(): _audition_link(0, &"kick", 1))
	_at(8.80, func(): _audition_link(0, &"kick", -1))
	# Drop clay pot & finish KO
	_at(9.8, func(): _drop("clay_pot", 0))
	_at(10.6, func():
		var p2 = arena.fighters[1]
		p2.health = 10
		_reposition(0.72)
		arena.vfx.sounds.cue(&"ko", p2.pelvis.global_position, p2)
		root.get_node("Voices").play_event(&"voice.fall", {fighter = 1, priority = 5, owner = arena}))


func _reposition(dist: float) -> void:
	var p1 = arena.fighters[0]
	var p2 = arena.fighters[1]
	p1.set_move(0)
	p2.set_move(0)
	p2.knocked_down = false
	p2.health = maxi(p2.health, 60)
	p1.facing = 1
	p2.facing = -1
	p2.pelvis.linear_velocity = Vector3.ZERO
	p1.pelvis.linear_velocity = Vector3.ZERO
	p2.pelvis.global_position = p1.pelvis.global_position + Vector3(dist * ActiveRagdollFighter.H, 0.05, 0)
	p1.reset_physics_interpolation()
	p2.reset_physics_interpolation()


func _strike(seat: int, move: StringName, aim: Vector2) -> void:
	arena.fighters[seat].press(move, aim)


func _audition_link(seat: int, move: StringName, step: int) -> void:
	var f = arena.fighters[seat]
	var prev_action: StringName = f.action
	var prev_step: int = f._combo_step
	f.action = move
	var links: Array = f._links()
	f._combo_step = maxi(0, links.size() - 1) if step < 0 else step
	var pt: Vector3 = f.pelvis.global_position + Vector3(0.45, 0.25, 0) * ActiveRagdollFighter.H
	arena.vfx.sounds.cue(move, pt, f)
	if step < 0 or step > 0 or move == &"kick":
		root.get_node("Voices").play_event(&"voice.ouch" if step < 0 else &"voice.oof", {fighter = 1, priority = 3, owner = arena})
	f.action = prev_action
	f._combo_step = prev_step


func _match() -> void:
	var launch := PackedStringArray()
	var players := int(opts.get("players", "4"))
	launch.append("--players=%d" % players)
	launch.append("--bots=" + ",".join(range(players).map(func(i): return str(i))))
	for key in ["stage", "mode", "seed", "difficulty", "seconds"]:
		if opts.has(key):
			launch.append("--%s=%s" % [key, str(opts[key]).replace("_", " ")])
	host._debug_launch(launch)
	arena = host.get_node("GladeMatch")
	for cue in str(opts.get("cues", "")).split(",", false):
		var at := cue.split("@")
		_at(float(at[1]), _cue.bind(at[0].get_slice(":", 0), at[0].get_slice(":", 1)))
	for drop in str(opts.get("drops", "")).split(",", false):
		var parts := drop.split("@")
		_at(float(parts[1]), _drop.bind(parts[0], int(parts[2]) if parts.size() > 2 else 0))


func _cue(kind: String, arg: String) -> void:
	var voices := root.get_node("Voices")
	print("[SND] %.2f direct %s %s" % [float(ticks) / rate, kind, arg])
	match kind:
		"award": voices.award(int(arg))
		"results": voices.results(int(arg))
		"event": voices.play_event(arg)


func _drop(kind: String, seat: int) -> void:
	var fighter = arena.fighters[mini(seat, arena.fighters.size() - 1)]
	var item = load("res://scenes/props/%s.tscn" % kind).instantiate()
	item.position = fighter.position + Vector3(1.0 * fighter.facing, 0.5, 0) * ActiveRagdollFighter.H
	arena.add_child(item)
	print("[SND] %.2f drop %s" % [float(ticks) / rate, kind])


func _voice_started(id: StringName, _ticket: int, take: int) -> void:
	print("[SND] %.2f voice %s #%d" % [float(ticks) / rate, id, take])


func _poll_sfx() -> void:
	if not is_instance_valid(arena):
		arena = host.get_node_or_null("GladeMatch")
	if not is_instance_valid(arena):
		return
	if not is_instance_valid(sfx_bank):
		sfx_bank = arena.find_child("AudioBank", true, false)
	var bank = sfx_bank
	if not bank:
		return
	for voice in bank._voices:
		if voice.token and not seen.has(voice.token):
			seen[voice.token] = true
			print("[SND] %.2f sfx %s" % [float(ticks) / rate, voice.event])


func _tick() -> void:
	ticks += 1
	while not steps.is_empty() and steps[0][0] <= ticks:
		steps.pop_front()[1].call()
	_poll_sfx()
	var m = host.music.current_cue if host and host.get("music") else ""
	if m != music:
		music = m
		print("[SND] %.2f music %s" % [float(ticks) / rate, music])
	if ticks >= int(quit_at * rate):
		print("[SND] done")
		quit()
