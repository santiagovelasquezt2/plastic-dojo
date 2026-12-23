extends SceneTree
## Wave 2B. Run with --fixed-fps 60 (or 120) --script res://tools/record_replay_qa.gd
## -- <shot_name>. Movie duration is controlled by --quit-after.
const CATALOG := "/workspace/plastic-dojo-rebuild/logs/qa/catalog.json"
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const H := ActiveRagdollFighter.H

# Catalog number -> arena and sole positions in fighter heights, in seat order.
# Named scenarios take precedence over menu frames and unrelated footage in
# the source cuts. Multi-Stage and Dodgeball Arena aren't physical stages.
const DUEL := [Vector2(-.45, .02), Vector2(.07, .01)]
const CROWD := [Vector2(-.5, .02), Vector2(.02, .01), Vector2(-2.7, .15), Vector2(2.6, .18)]
const COURT := [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(-3.7, 0), Vector2(3.7, 0)]
const SETUPS := {
	38: ["glade", [Vector2(-1.45, .04), Vector2(1.45, .17), Vector2(-3.2, .24), Vector2(3.15, .21)]],
	39: ["glade", [Vector2(-1.25, .03), Vector2(-.73, .02), Vector2(1.45, .17), Vector2(2.53, .18)]],
	40: ["glade", [Vector2(-1.5, .03), Vector2(.85, 2.33), Vector2(-3, .2), Vector2(2.8, .19)]],
	41: ["glade", [Vector2(-.95, .03), Vector2(.6, .07), Vector2(-2.6, .13), Vector2(2.8, .19)]],
	42: ["glade", [Vector2(-.1, .01), Vector2(.52, .06), Vector2(-1.15, .03), Vector2(1.28, .15)]],
	43: ["glade", CROWD],
	44: ["glade", [Vector2(1.2, .14), Vector2(1.72, .17), Vector2(-1.5, .04), Vector2(-.5, .02)]],
	45: ["glade", DUEL],
	46: ["glade", DUEL],
	47: ["glade", DUEL],
	48: ["glade", [Vector2(-1.7, .04), Vector2(.95, .11)]],
	49: ["village", [Vector2(-.75, .07), Vector2(.4, .09)]],
	50: ["city_park", [Vector2(-2.4, 0), Vector2(1.65, 0)]],
	51: ["lion_temple", [Vector2(-1, 0), Vector2(-.48, 0)]],
	52: ["ninja_hideout", [Vector2(1.43, .11), Vector2(1.95, .12)]],
	53: ["whale_restaurant", [Vector2(-1.1, 0), Vector2(.85, 0)]],
	54: ["ninja_hideout", [Vector2(-1.1, -.05), Vector2(.1, .03)]],
	55: ["windmill", [Vector2(-3.8, .02), Vector2(-3.28, 0), Vector2(2.6, -.19), Vector2(4.2, 1.03)]],
	56: ["windmill", [Vector2(5.5, .77), Vector2(3.1, -.17), Vector2(-4.6, .04), Vector2(-1, 3.49)]],
	57: ["windmill", [Vector2(-.95, 3.49), Vector2(-.43, 3.48), Vector2(2.1, -.19), Vector2(4.2, -.19)]],
	58: ["windmill", [Vector2(1.5, -.17), Vector2(2.02, -.18), Vector2(-4, .03), Vector2(-2.5, -.03)]],
	59: ["staring_forest", [Vector2(-3.5, .64), Vector2(-2.98, .5)]],
	60: ["staring_forest", [Vector2(.1, 2.87), Vector2(2.9, .12)]],
	61: ["staring_forest", [Vector2(-.28, 0), Vector2(.24, 0)]],
	62: ["city_park", [Vector2(-2.95, 0), Vector2(.23, 0)]],
	63: ["city_park", [Vector2(-.37, 0), Vector2(.15, 0)]],
	64: ["city_park", [Vector2(-3.36, 0), Vector2(.88, 0)]],
	65: ["glade", [Vector2(-2.3, .09), Vector2(2.3, .18), Vector2(-.8, .03), Vector2(.8, .09)]],
	66: ["glade", [Vector2(-1.67, .03), Vector2(1.15, .13), Vector2(-3.25, .25), Vector2(3.1, .2)]],
	67: ["glade", CROWD],
	68: ["whale_restaurant", COURT],
	69: ["whale_restaurant", COURT],
	# The dock is open at both ends. Use the walled court for a live bank KO.
	70: ["glade", [Vector2(2, .18), Vector2(-.3, .01), Vector2(-2.7, .15), Vector2(-1.3, 1.52)]],
	71: ["whale_restaurant", COURT],
	72: ["glade", [Vector2(-2.65, .14), Vector2(2.45, .18)]],
	73: ["glade", [Vector2(-1.45, .04), Vector2(1.55, .18), Vector2(-3, .2), Vector2(3, .2)]],
	74: ["glade", [Vector2(-1.75, .05), Vector2(1.45, .17), Vector2(-2.85, .17), Vector2(3, .2)]],
	75: ["glade", [Vector2(-2.5, .1), Vector2(.3, .04), Vector2(2.55, .18), Vector2(1.4, 2.4)]],
}

var catalog := {}
var arena: Arena
var shot: String
var number: int
var tick: int
var steps: int
var observed := {}
var down := {}
var weapon: WeaponProp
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
	for entry in entries:
		if entry.wave == "Wave 2B":
			var id := int(entry.id.get_slice("_", 1))
			if not SETUPS.has(id) or catalog.has(entry.shot_name) or id in catalog.values():
				return false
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
	weapon = null
	ball_vx = 0
	seed(42)
	arena = MATCH.instantiate()
	arena.player_count = setup[1].size()
	if number >= 68:
		arena.mode_name = "Dodgeball"
	elif number in [62, 63, 64]:
		arena.mode_name = "King of the Hill"
	elif number == 61:
		arena.score_limit = 1
	arena.select_stage(load("res://scenes/stages/%s.tscn" % setup[0]))
	# Glade rewrites its outside seats in _ready. Stage.ready fires after
	# that change and before the match creates its fighters and camera.
	arena.stage.ready.connect(_place.bind(setup[1]), CONNECT_ONE_SHOT)
	root.add_child(arena)
	current_scene = arena
	arena.camera.hold_opening = false
	_mark("start", "%s %dP %s %dHz" % [setup[0], arena.player_count, arena.mode_name, steps * 60])
	_watch_lineup()
	var first := arena.fighters[0]
	match number:
		40:
			_loose("crate", Vector3(0, .43, 0))
		41:
			weapon = _loose("staff", first.position + Vector3(.72, .18, 0))
			if not _loose("fish", Vector3.ZERO).pickup(arena.fighters[1]):
				return false
		42, 50, 54:
			first.chi = 3
		49, 53, 66:
			weapon = _loose("clay_pot" if number == 53 else "staff", first.position)
			if not weapon.pickup(first):
				return false
		52:
			arena.fighters[1].health = 12
		60:
			first.health = 40
			first.chi = 3
		61:
			arena.fighters[1].health = 21
		68, 69, 70, 71, 72, 73, 74, 75:
			var dir := -1 if number == 75 else 1
			arena.mode.origin = first.position + Vector3(.52 * dir, .31, 0)
			arena.mode.reset_prop()
			if number == 69:
				# Start on a loose, bouncing pass. Only unarmed balls are catchable.
				arena.mode.prop.linear_velocity = Vector3(10, 4, 0)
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


func _loose(kind: String, at: Vector3) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	item.position = at
	arena.add_child(item)
	item.picked_up.connect(func(who): _mark("pickup", "%s %s" % [who.name, kind]))
	item.released.connect(func(_v): _mark("throw" if item._thrown else "drop", kind))
	item.shattered.connect(func(_at, _force): _mark("shatter", kind))
	item.combat_cue.connect(func(cue, _at):
		if cue == &"hit":
			_mark("weapon_hit", kind))
	return item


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
	var a := arena.fighters[0]
	var jumper := arena.fighters[1] if number in [50, 54, 69] else a
	if jumper._jumping:
		_once("jump", jumper.name)
	if a._extra_jump:
		_once("double_jump")
	if a._jump_take == 0:
		_once("wall_jump")
	if a.grip:
		_once("ledge")
	if a._jump_take == 2:
		_once("climb")
	if a._air_take >= 0 and a.action != &"":
		_once("air_" + String(a.action))
	if not a._projectiles.is_empty():
		_once("lightning_ball")
	if a.action in [&"heavy_kick", &"heavy_punch", &"firefly", &"meditate"]:
		_once(a.action)
	if number >= 68:
		if arena.mode.carrier >= 0:
			_once("ball_pickup", arena.fighters[arena.mode.carrier].name)
		elif arena.mode.thrower >= 0:
			var vx: float = arena.mode.prop.linear_velocity.x
			if ball_vx * vx < 0:
				_once("redirect" if observed.has("block") else "wall_bounce")
			ball_vx = vx
	elif number == 66 and observed.has("throw") and is_instance_valid(weapon) and weapon.linear_velocity.x < -1:
		_once("rebound")
	elif number in [62, 63, 64] and arena.mode.holder >= 0:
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
		if number >= 68:
			_dodgeball(f)
		else:
			_brawl(f)
			if arena.player_count == 4:
				_wings(f)
	tick += 1


func _wings(f: int) -> void:
	# Keep the supporting pair out of the launch path until contact.
	if number == 42:
		return
	if number == 65:
		_close(2, 3)
		_close(3, 2)
		_at(12, 2, &"punch")
		_at(15, 3, &"kick", Vector2.LEFT)
	elif number in [39, 44, 55, 56, 57, 58]:
		if f >= (44 if number == 39 else 8):
			_close(2, 3)
			_close(3, 2)
		_at(67, 3, &"kick", Vector2.LEFT)
		_at(99, 2, &"punch")
	else:
		if f >= (12 if number == 38 else 65):
			_close(2, 0)
			_close(3, 1)
		_at(73, 2, &"punch")
		_at(87, 3, &"kick", Vector2.LEFT)
	_at(127, 2, &"kick")
	_at(149, 3, &"punch", Vector2.LEFT)


func _brawl(f: int) -> void:
	var a := arena.fighters[0]
	var b := arena.fighters[1]
	match number:
		38, 65:
			_close(0, 1 if number == 38 else 2)
			_close(1, 0 if number == 38 else 3)
			_at(22, 0, &"punch")
			_at(24, 1, &"punch", Vector2.LEFT)
			_at(53, 1, &"kick" if number == 65 else &"punch", Vector2.LEFT)
			_at(78, 0, &"punch")
			_at(110, 1, &"punch", Vector2.LEFT)
			_at(138, 0, &"kick")
		39, 44, 47, 57, 63:
			_at(10, 0, &"grab")
			if number == 47:
				a.set_move(.65 if f >= 38 and f < 59 else 0.0)
				_at(65, 0, &"throw", Vector2(1, .7))
			else:
				_at(47, 0, &"throw", Vector2(1, -.3 if number == 57 else .38))
			if f > 106 and number in [39, 63]:
				_close(0, 1)
		40:
			a.set_move(1 if f < 34 else 0, true)
			_at(5, 0, &"jump")
			_at(27, 0, &"kick")
			_at(103, 1, &"jump")
			_at(128, 1, &"kick", Vector2.LEFT)
		41:
			_at(6, 0, &"grab", Vector2(1, -.86))
			if f >= 32 and f < 53:
				_close(0, 1, 1.25)
			_at(36, 0, &"swing", Vector2.UP, true)
			_at(46, 1, &"swing", Vector2.DOWN)
			_at(58, 1, &"swing", Vector2(-1, -.3))
			_at(88, 0, &"swing")
		42:
			_at(8, 0, &"slam")
			if f > 114:
				_close(1, 0)
				_close(2, 0)
		43, 51, 52, 58, 59:
			if number == 58:
				_at(4, 0, &"guard")
				_at(41, 0, &"release")
				_at(48, 0, &"heavy_punch")
			else:
				_at(22, 0, &"heavy_kick" if number in [43, 52] else &"heavy_punch")
			if f >= 95 and number != 52:
				_close(1, 0)
				_at(149, 1, &"punch", Vector2.LEFT)
		45, 55:
			_close(0, 1)
			_close(1, 0)
			_at(12, 0, &"punch")
			_at(44, 1, &"kick", Vector2.LEFT)
			_at(73, 0, &"kick")
			_at(105, 1, &"punch", Vector2.LEFT)
			_at(133, 0, &"punch")
		46:
			_at(6, 1, &"guard", Vector2.LEFT)
			_at(21, 0, &"punch")
			_at(52, 0, &"kick")
			_at(78, 1, &"release")
			if f > 83:
				_close(1, 0)
			_at(105, 1, &"punch", Vector2.LEFT)
		48, 64:
			a.set_move(1 if f < (45 if number == 48 else 62) else 0, true)
			_at(9, 0, &"jump")
			_at(39, 0, &"double_jump")
			if number == 48:
				_at(49, 0, &"kick", Vector2(.48, -1))
			else:
				_at(109, 1, &"kick", Vector2.LEFT)
		49:
			_at(14, 0, &"swing", Vector2.UP, true)
			_at(55, 0, &"swing")
			if f >= 57:
				_close(1, 0)
				_close(0, 1)
			_at(92, 1, &"heavy_kick", Vector2.LEFT)
			_at(126, 1, &"heavy_punch", Vector2.LEFT)
			_at(158, 1, &"punch", Vector2.LEFT)
		50:
			_at(6, 0, &"lightning_ball", Vector2(1, .18), true)
			_at(51, 0, &"release")
			_at(52, 1, &"jump")
			b.set_move(-.65 if f >= 55 and f < 96 else 0.0)
			_at(111, 1, &"kick", Vector2.LEFT)
		53, 66:
			_at(39 if number == 53 else 26, 0, &"throw", Vector2(1, .08))
			if f > 86:
				_close(1, 0)
				_at(131, 1, &"kick", Vector2.LEFT)
		54:
			_at(17, 1, &"jump")
			_at(14, 0, &"firefly", Vector2(1, .5))
		56:
			a.set_move(1 if f < 31 else (-1 if f < 66 else 0), true)
			_at(7, 0, &"jump")
			_at(31, 0, &"wall_jump")
			_at(39, 0, &"grab", Vector2(0, 1), true)
			_at(80, 0, &"jump")
			_at(88, 0, &"release")
		60:
			_at(5, 0, &"meditate", Vector2.ZERO, true)
			_at(35, 1, &"jump")
			_at(66, 1, &"double_jump")
			b.set_move(-.75 if f >= 32 and f < 87 else 0.0, true)
			_at(135, 0, &"release")
			_at(150, 1, &"punch", Vector2.LEFT)
		61, 67:
			_close(0, 1)
			_at(18, 0, &"punch")
			_at(31, 0, &"punch")
			_at(51, 0, &"kick")
			_at(101, 0, &"heavy_kick")
		62:
			_close(0, 1)
			_at(39, 0, &"kick")
			_at(71, 1, &"punch", Vector2.LEFT)
			_at(105, 0, &"kick")
			_at(139, 1, &"kick", Vector2.LEFT)


func _dodgeball(f: int) -> void:
	# Armed balls cannot be grabbed. Guard returns one in flight. A pickup
	# after a dodge must wait until the ball loses speed and disarms.
	if number != 69:
		_at(6, 0, &"grab", Vector2.DOWN)
	match number:
		68:
			_at(17, 0, &"throw")
		69:
			_at(6, 1, &"jump")
			_at(53, 3, &"grab", Vector2.DOWN)
			_at(84, 3, &"throw", Vector2.LEFT)
			_at(80, 1, &"guard")
			_at(121, 1, &"release")
		70, 75:
			var side := 1 if number == 70 else -1
			_at(31, 0, &"throw", Vector2(side, .09 if number == 70 else .45))
		71:
			arena.fighters[0].set_move(-.4 if f >= 18 and f < 43 else 0.0)
			_at(79, 0, &"throw", Vector2(1, .04))
		72:
			_at(21, 0, &"throw")
			_at(23, 1, &"guard", Vector2.LEFT)
			_at(55, 0, &"guard")
			_at(69, 1, &"release")
			_at(96, 0, &"release")
			_at(114, 1, &"grab", Vector2.DOWN)
			_at(131, 1, &"throw", Vector2.LEFT)
		73:
			_at(15, 0, &"jump")
			_at(41, 0, &"throw", Vector2(1, -.77))
		74:
			_at(45, 0, &"throw")
	if arena.player_count == 4 and number not in [70, 75]:
		_at(15, 2, &"jump")
		arena.fighters[2].set_move(.5 if f < 61 else 0.0)
		if number != 69:
			arena.fighters[3].set_move(-.6 if f < 52 else 0.0)
