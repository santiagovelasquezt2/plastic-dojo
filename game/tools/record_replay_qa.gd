extends SceneTree
## Wave 2B. Run with --fixed-fps 60 (or 120) --script res://tools/record_replay_qa.gd
## -- <shot_name>. Movie duration is controlled by --quit-after.
const CATALOG := "/workspace/plastic-dojo-rebuild/logs/qa/catalog.json"
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const H := ActiveRagdollFighter.H

# Stable render keys predate the video audit. Only the numeric ID selects a
# timeline. Positions are sole coordinates in stage-local fighter heights.
const CITY := [Vector2(-.45, 0), Vector2(.07, 0)]
const SHED := [Vector2(2.1, -.19), Vector2(2.62, -.19), Vector2(4.25, 1.03), Vector2(4.78, .96)]
const SETUPS := {
	38: ["ninja_hideout", [Vector2(.85, .07), Vector2(-.65, -.03)]],
	39: ["ninja_hideout", [Vector2(-3.65, 1.92), Vector2(-1.65, 3.88)]],
	40: ["ninja_hideout", [Vector2(.88, .08), Vector2(1.4, .12)]],
	41: ["whale_restaurant", [Vector2(-2.6, 0), Vector2(-1.04, 0)]],
	42: ["whale_restaurant", [Vector2(-1.47, 2.64), Vector2(-3.42, 0)]],
	43: ["whale_restaurant", [Vector2(.5, 0), Vector2(-.02, 0)]],
	44: ["windmill", [Vector2(1.94, -.18), Vector2(3.35, 3.65)]],
	45: ["glade", [Vector2(2.92, .2), Vector2(2.4, .18)]],
	46: ["city_park", [Vector2(.22, 0), Vector2(1.5, 0)]],
	47: ["glade", [Vector2(2.5, .18), Vector2(3.02, .2)]],
	48: ["glade", [Vector2(1.68, 2.43), Vector2(3.05, .2)]],
	49: ["glade", [Vector2(-.75, .02), Vector2(.68, .08)]],
	50: ["city_park", [Vector2(1.65, 0), Vector2(-1.35, 0)]],
	51: ["city_park", CITY],
	52: ["city_park", [Vector2(1.35, 0), Vector2(1.87, 0)]],
	53: ["glade", [Vector2(.45, .05), Vector2(2.4, .18)]],
	54: ["city_park", [Vector2(.35, 0), Vector2(1.75, 0)]],
	55: ["windmill", [Vector2(-3.8, .02), Vector2(-3.28, 0), Vector2(2.6, -.19), Vector2(4.2, 1.03)]],
	56: ["windmill", [Vector2(-3.8, .02), Vector2(5.35, -.18), Vector2(-4.4, .04), Vector2(5.88, 3.5)]],
	57: ["windmill", [Vector2(4.88, -.19), Vector2(-4.5, .04), Vector2(-3.95, .03), Vector2(4.36, -.19)]],
	58: ["windmill", SHED],
	59: ["windmill", [Vector2(2.75, -.19), Vector2(3.92, 1.08), Vector2(1.26, -.18), Vector2(2.01, -.19)]],
	60: ["windmill", [Vector2(4.65, -.19), Vector2(5.44, -.19), Vector2(3, 1), Vector2(3.5, -.19)]],
	61: ["windmill", [Vector2(1.75, -.18), Vector2(2.27, -.19), Vector2(-1.4, -.09), Vector2(-.7, -.12)]],
	62: ["city_park", [Vector2(-2.45, 0), Vector2(.23, 0)]],
	63: ["city_park", [Vector2(-.77, 0), Vector2(-1.29, 0)]],
	64: ["city_park", [Vector2(-2.8, 0), Vector2(.15, 0)]],
	65: ["glade", [Vector2(-.96, .03), Vector2(.38, .04), Vector2(1.6, 2.42), Vector2(2.16, 2.49)]],
	66: ["glade", [Vector2(1.5, .17), Vector2(-1.85, .05), Vector2(2.04, .18), Vector2(-2.37, .09)]],
	67: ["glade", [Vector2(.62, .07), Vector2(.1, .01), Vector2(-2.7, .15), Vector2(-1.6, 1.54)]],
	68: ["whale_restaurant", [Vector2(-1.4, 0), Vector2(3.6, 0), Vector2(-4.64, 0), Vector2(.75, 0)]],
	69: ["whale_restaurant", [Vector2(3.65, 0), Vector2(-3.3, 0), Vector2(-4.6, 0), Vector2(-1.55, 0)]],
	70: ["whale_restaurant", [Vector2(2.45, 0), Vector2(3.94, 0), Vector2(-6.75, 3.58), Vector2(4.41, 1.9)]],
	71: ["whale_restaurant", [Vector2(-1.35, 0), Vector2(3.5, 0), Vector2(-3.86, 0), Vector2(-2.48, 0)]],
	72: ["glade", [Vector2(2.45, .18), Vector2(-2.65, .14), Vector2(1.65, 2.42), Vector2(.94, 2.34)]],
	73: ["glade", [Vector2(1.2, .14), Vector2(2.85, .19), Vector2(.48, .05), Vector2(-1.4, 1.52)]],
	74: ["glade", [Vector2(-1.75, .05), Vector2(1.45, .17), Vector2(2.85, .19), Vector2(-1.45, 1.52)]],
	75: ["glade", [Vector2(-2.55, .12), Vector2(2.5, .18), Vector2(-3.15, .22), Vector2(1.4, 2.4)]],
}

var catalog := {}
var arena: Arena
var shot: String
var number: int
var tick: int
var steps: int
var observed := {}
var down := {}
var references := {}
var ball_vx := 0.0
var lineup: ActiveRagdollFighter


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_setup.call_deferred()


func _setup() -> void:
	await process_frame
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	var args := OS.get_cmdline_user_args()
	if not _load_catalog() or args.size() != 1 or not _start_shot(args[0]):
		printerr("Expected one Wave 2B shot_name after --, got ", args)
		quit(1)
		return
	physics_frame.connect(_drive)


func _load_catalog() -> bool:
	var entries = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not entries is Array:
		return false
	catalog.clear()
	references.clear()
	for entry in entries:
		if entry.wave == "Wave 2B":
			var id := int(entry.id.get_slice("_", 1))
			if not SETUPS.has(id) or catalog.has(entry.shot_name) or id in catalog.values():
				return false
			var setup: Array = SETUPS[id]
			var count: int = setup[1].size()
			if entry.stage.to_snake_case() != setup[0] or entry.get("player_count") != count \
					or entry.get("mode", "") not in Arena.MODES and entry.get("mode", "") not in ["Tutorial", "Survival"] \
					or entry.fighters != "%dP %s" % [count, entry.mode]:
				printerr("Wave 2B reference mismatch: ", entry.id)
				return false
			references[id] = entry
			catalog[entry.shot_name] = id
	return catalog.size() == SETUPS.size()


func _start_shot(name: String) -> bool:
	if not catalog.has(name):
		return false
	shot = name
	number = catalog[name]
	var setup: Array = SETUPS[number]
	steps = Engine.physics_ticks_per_second / 60
	tick = 0
	down.clear()
	observed.clear()
	ball_vx = 0
	seed(42)
	var entry: Dictionary = references[number]
	arena = MATCH.instantiate()
	arena.player_count = int(entry.player_count)
	# Use the duel rules for the two-actor lesson and Survival takes. Only
	# the learner has a HUD in these clips. The second actor is scripted.
	if entry.mode == "Tutorial":
		arena.outfits = arena.outfits.duplicate()
		arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
	elif entry.mode != "Survival":
		arena.mode_name = entry.mode
	arena.select_stage(load("res://scenes/stages/%s.tscn" % setup[0]))
	# Glade rewrites its outside seats in _ready. Stage.ready fires after
	# that change and before the match creates its fighters and camera.
	arena.stage.ready.connect(_place.bind(setup[1]), CONNECT_ONE_SHOT)
	root.add_child(arena)
	current_scene = arena
	if entry.mode in ["Tutorial", "Survival"]:
		arena.hud.player_count = 1
		arena.hud.countdown = entry.mode == "Survival"
	arena.camera.hold_opening = false
	_mark("start", "%s %dP %s %dHz" % [setup[0], arena.player_count, entry.mode, steps * 60])
	_watch_lineup()
	var first := arena.fighters[0]
	match number:
		40:
			_loose("clay_pot", Vector3(-.15, .24, 0) * H)
			_loose("gold_pot", Vector3(4.6, 2.89, 0) * H)
		41, 49:
			_loose("staff", first.position + Vector3(.72, .18, 0))
		53:
			_loose("clay_pot", first.position + Vector3(1.08, .37, 0))
		66:
			arena.fighters[3].health = 7
		42:
			_loose("staff", Vector3(-4.45, .18, 0) * H)
		50:
			arena.fighters[1].chi = 3
		52, 61:
			arena.fighters[1].health = 12 if number == 52 else 21
		59:
			arena.fighters[3].chi = 3
		60:
			first.health = 40
			first.chi = 3
	if arena.mode_name == "Dodgeball":
		var thrower := arena.fighters[_ball_seat()]
		var dir := -1 if number in [68, 69, 72, 73] else 1
		arena.mode.origin = thrower.position + Vector3(.52 * dir, .31, 0)
		arena.mode.reset_prop()
	return true


func _watch_lineup() -> void:
	down.clear()
	lineup = arena.fighters[0]
	for i in arena.player_count:
		var player := arena.fighters[i]
		arena._stances[i].release()
		player.combat_cue.connect(_cue.bind(player))
		player.impact.connect(_impact.bind(player))
		player.prop_thrown.connect(_ball_throw.bind(player))


func _place(points: Array) -> void:
	var center := Vector2.ZERO
	for i in points.size():
		var pos: Vector2 = points[i]
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = Vector3(pos.x, pos.y, 0) * H
		center += pos
	center /= points.size()
	arena.stage.get_node("Camera3D").global_position = Vector3(center.x, center.y + .93, 5.6) * H


func _loose(kind: String, at: Vector3) -> void:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	item.position = at
	arena.add_child(item)
	item.picked_up.connect(func(who): _mark("pickup", "%s %s" % [who.name, kind]))
	item.released.connect(func(_v): _mark("throw" if item._thrown else "drop", kind))
	item.shattered.connect(func(_at, _force): _mark("shatter", kind))
	item.combat_cue.connect(func(cue, _at):
		if cue == &"hit":
			_mark("weapon_hit", kind))


func _mark(event: String, detail := "") -> void:
	observed[event] = true
	print("[SBS] %s %.1f %s" % [shot, float(tick) / steps, event], " " + detail if detail else "")


func _once(event: String, detail := "") -> void:
	if not observed.has(event):
		_mark(event, detail)


func _cue(kind: StringName, _point: Vector3, player: ActiveRagdollFighter) -> void:
	if kind not in [&"whoosh", &"dust", &"plastic_clack", &"hit"]:
		_mark(kind, player.name)


func _impact(_ko: bool, player: ActiveRagdollFighter) -> void:
	_mark("hit", "%s hp %d" % [player.name, player.health])


func _ball_throw(_direction: Vector3, player: ActiveRagdollFighter) -> void:
	_mark("ball_throw", player.name)


# Observe actual game state, not requested inputs. Respawns replace the entire
# lineup, so sample live seats rather than retaining references across a KO.
func _observe() -> void:
	if not is_instance_valid(lineup):
		_mark("respawn")
		_watch_lineup()
		if number == 66:
			_loose("clay_pot", arena.fighters[1].position + Vector3(1.08, .37, 0))
	for actor in arena.fighters:
		if actor.knocked_down != down.get(actor.name, false):
			down[actor.name] = actor.knocked_down
			_mark("down" if actor.knocked_down else "rise", actor.name)
		if actor._throw_flight:
			_once("throw", actor.name)
		if actor.carrying and actor.action == &"":
			_once("lift", actor.name)
		if actor._weapon_clock >= 0 and actor.held_prop:
			_once("swing", actor.held_prop.kind)
		if actor._jumping:
			_once("jump", actor.name)
		if actor._extra_jump:
			_once("double_jump", actor.name)
		if actor._air_take >= 0 and actor.action != &"":
			_once("air_" + String(actor.action), actor.name)
		if not actor._projectiles.is_empty():
			_once("lightning_ball", actor.name)
		if actor.action in [&"heavy_kick", &"heavy_punch", &"meditate"]:
			_once(actor.action, actor.name)
	if arena.mode_name == "Dodgeball":
		if arena.mode.carrier >= 0:
			_once("ball_pickup", arena.fighters[arena.mode.carrier].name)
		elif arena.mode.thrower >= 0:
			var vx: float = arena.mode.prop.linear_velocity.x
			if ball_vx * vx < 0:
				_once("redirect" if observed.has("block") else "wall_bounce")
			ball_vx = vx
	elif arena.mode_name == "King of the Hill" and arena.mode.holder >= 0:
		_once("hill", arena.fighters[arena.mode.holder].name)


# Timelines use 60 Hz frames. Keep sticks live on both 120 Hz substeps,
# dispatch each button edge only once, before the fighter physics pass.
func _at(frame: int, seat: int, move: StringName, aim := Vector2.RIGHT, hold := false) -> void:
	if tick != frame * steps:
		return
	var actor := arena.fighters[seat]
	match move:
		&"release":
			actor.release_action()
		&"swing":
			actor.swing_prop(aim, hold)
		_:
			if not arena.mode.handle_input(seat, move, aim):
				actor.press(move, aim, hold)


func _close(i: int, j: int, gap := .85) -> void:
	var actor := arena.fighters[i]
	var dx := arena.fighters[j].pelvis.global_position.x - actor.pelvis.global_position.x
	actor.set_move(signf(dx) if absf(dx) > gap else 0.0, true)


func _drive() -> void:
	_observe()
	var f := tick / steps
	if f < 180 and arena._reset_delay == 0 and arena.mode.winner < 0:
		if arena.mode_name == "Dodgeball":
			_dodgeball(f)
		else:
			_brawl(f)
	tick += 1


func _trade(left: int, right: int, start: int) -> void:
	_close(left, right)
	_close(right, left)
	_at(start, left, &"punch")
	_at(start + 32, right, &"kick", Vector2.LEFT)
	_at(start + 61, left, &"kick")
	_at(start + 93, right, &"punch", Vector2.LEFT)
	_at(start + 121, left, &"punch")


func _brawl(f: int) -> void:
	var a := arena.fighters[0]
	match number:
		38:
			_close(0, 1)
			_at(5, 1, &"guard")
			_at(26, 0, &"punch", Vector2.LEFT)
			_at(58, 0, &"kick", Vector2.LEFT)
			_at(85, 1, &"release")
			_at(100, 0, &"punch", Vector2.LEFT)
			_at(124, 0, &"heavy_punch", Vector2.LEFT)
		39:
			# Left cliff to the lower balcony, then back over the left edge.
			a.set_move(.72 if f >= 25 and f < 59 else 0.0, true)
			_at(30, 0, &"jump")
			if f >= 67 and f < 94:
				_close(0, 1)
			_at(89, 0, &"grab")
			_at(120, 0, &"throw", Vector2(-1, -.16))
		40, 47:
			_at(3, 0, &"grab")
			var dir := 1 if number == 40 else -1
			a.set_move(dir if f >= 25 and f < (85 if number == 40 else 54) else 0.0, true)
			_at(34, 0, &"jump")
			if number == 40:
				_at(43, 0, &"double_jump")
				_at(78, 0, &"throw", Vector2(1, -.24))
			else:
				_at(125, 0, &"throw", Vector2(-.32, 1))
		41, 49, 53:
			_at(1 if number == 53 else 6, 0, &"grab", Vector2(1, -.86))
			if number == 41:
				if f >= 32 and f < 65:
					_close(0, 1, 1.25)
				_at(45, 0, &"swing", Vector2.UP, true)
				_at(80, 0, &"swing")
				_at(143, 1, &"jump")
			elif number == 49:
				_at(106, 0, &"grab")
				if f > 117:
					_close(0, 1)
			else:
				_at(67, 0, &"throw", Vector2(1, .08))
		42:
			a.set_move(-1 if f >= 14 and f < 32 else 0, true)
			if f > 52 and f < 130:
				_close(0, 1)
			elif f >= 130:
				a.set_move(0)
			_at(76, 0, &"punch", Vector2.LEFT)
			_at(103, 0, &"punch", Vector2.LEFT)
			_at(129, 0, &"heavy_punch", Vector2.LEFT)
		43, 45:
			if f < 74:
				_close(0, 1)
			else:
				a.set_move(0)
			_at(12, 0, &"kick" if number == 43 else &"punch", Vector2.LEFT)
			_at(43, 0, &"punch" if number == 43 else &"kick", Vector2.LEFT)
			_at(73, 0, &"heavy_kick", Vector2.LEFT)
		46:
			_close(0, 1)
			_at(6, 1, &"guard", Vector2.LEFT)
			_at(50, 0, &"kick")
			_at(83, 0, &"punch")
			_at(117, 1, &"release")
			_at(141, 0, &"kick")
		48:
			a.set_move(.55 if f >= 14 and f < 52 else 0.0, true)
			_at(22, 0, &"jump")
			_at(39, 0, &"kick", Vector2(.48, -1))
			if f > 102:
				_close(0, 1)
			_at(123, 0, &"heavy_punch")
		50:
			_at(6, 1, &"lightning_ball", Vector2(1, .18), true)
			_at(51, 1, &"release")
			_at(157, 0, &"jump")
			if f >= 120:
				_close(1, 0)
		51, 52, 58:
			if number == 58:
				_trade(2, 3, 60)
				_at(4, 0, &"guard")
				_at(41, 0, &"release")
			_at(62 if number == 52 else (48 if number == 58 else 22), 0,
					&"heavy_kick" if number == 52 else &"heavy_punch")
			if f >= 95 and number != 52:
				_close(1, 0)
				_at(149, 1, &"punch", Vector2.LEFT)
		54:
			a.set_move(.75 if f < 34 else 0.0, true)
			_at(6, 0, &"jump")
			_at(8, 1, &"jump")
			_at(29, 0, &"kick")
			if f > 70:
				_close(0, 1)
			_at(108, 0, &"punch")
			_at(141, 0, &"kick")
		55, 65:
			_trade(0, 1, 12)
			_trade(2, 3, 27)
		56:
			_trade(2, 0, 15)
			_at(15, 3, &"jump", Vector2.DOWN)
			_at(68, 1, &"jump")
			_at(71, 3, &"jump")
			_at(97, 1, &"kick")
			_at(124, 3, &"kick", Vector2.LEFT)
		57:
			_trade(1, 2, 36)
			_at(4, 3, &"grab")
			_at(41, 3, &"throw", Vector2(-.58, 1))
			if f > 112:
				_close(3, 0)
		59:
			_at(6, 3, &"slam")
			if f > 100:
				_close(0, 3)
				_close(1, 3)
			_at(142, 0, &"punch")
		60:
			_at(5, 0, &"meditate", Vector2.ZERO, true)
			_at(35, 2, &"jump")
			arena.fighters[2].set_move(-.75 if f >= 32 and f < 87 else 0.0, true)
			_at(118, 0, &"release")
			_at(143, 1, &"punch", Vector2.LEFT)
		61, 67:
			_close(0, 1)
			var aim := Vector2.RIGHT if number == 61 else Vector2.LEFT
			_at(8, 0, &"punch", aim)
			_at(21, 0, &"punch", aim)
			_at(41, 0, &"kick", aim)
			_at(92, 0, &"heavy_kick", aim)
			if number == 61:
				_trade(2, 3, 17)
			else:
				_at(43, 3, &"jump")
				_at(62, 2, &"jump")
		62:
			_close(0, 1)
			_at(49, 0, &"kick")
			_at(79, 0, &"punch")
			_at(107, 0, &"kick")
			_at(138, 1, &"kick", Vector2.LEFT)
		63:
			_at(10, 0, &"grab", Vector2.LEFT)
			_at(47, 0, &"throw", Vector2(-.36, 1))
			_at(101, 0, &"jump")
		64:
			a.set_move(1 if f < 32 else 0, true)
			if f > 62:
				_close(0, 1)
			_at(5, 0, &"jump")
			_at(44, 0, &"kick")
			_at(73, 1, &"punch", Vector2.LEFT)
			_at(101, 0, &"kick")
			_at(133, 1, &"kick", Vector2.LEFT)
		66:
			_trade(0, 2, 8)
			_at(4, 1, &"kick", Vector2.LEFT)
			_at(88, 1, &"grab", Vector2(1, -.86))


func _ball_seat() -> int:
	return 1 if number in [68, 73, 75] else 0


func _dodgeball(f: int) -> void:
	var seat := _ball_seat()
	var thrower := arena.fighters[seat]
	match number:
		44:
			_at(74, seat, &"grab", Vector2.DOWN)
			thrower.set_move(1 if f >= 82 and f < 118 else 0, true)
			_at(96, seat, &"jump")
			_at(108, seat, &"throw", Vector2(-1.05, 1))
		68, 69, 72:
			var target := 1 - seat
			var pickup := 63 if number == 72 else (78 if number == 69 else 8)
			_at(pickup, seat, &"grab", Vector2.DOWN)
			_at(pickup + 14, seat, &"throw", Vector2.LEFT)
			if number == 68:
				_at(4, 3, &"jump")
				_at(12, 0, &"jump")
			else:
				_at(pickup + 12, target, &"guard")
				_at(pickup + 72, target, &"release")
				_at(91 if number == 69 else 49, 3, &"jump")
				_at(pickup + 46, seat, &"guard", Vector2.LEFT)
		70, 71, 74:
			_at(22, seat, &"grab", Vector2.DOWN)
			_at(83 if number == 70 else 48, seat, &"throw", Vector2(1, .04))
			_at(13, 2, &"jump")
			_at(44, 3, &"jump")
		73:
			_at(6, seat, &"grab", Vector2.DOWN)
			_at(25, seat, &"jump")
			_at(46, seat, &"throw", Vector2(-1, .14))
			_trade(2, 0, 22)
		75:
			_at(6, seat, &"grab", Vector2.DOWN)
			_at(37, seat, &"throw", Vector2(1, 1.1))
			_at(25, 3, &"jump")
			_at(123, 0, &"jump")
