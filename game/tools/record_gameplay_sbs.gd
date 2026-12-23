extends SceneTree
## Drive the live match before each Jolt tick. Times below are in 60 Hz frames.
## make_sbs_videos.py supplies the scenario and owns the recording duration.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOWCASE := ["glade", "village", "staring_forest", "city_park", "ninja_hideout"]
const Arena := preload("res://scripts/matches/glade_match.gd")
var arena: Arena
var shot: String
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var tick := 0
var down := false
var observed := {}
var move_shot := false


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 120
	seed(42)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected one scenario after --")
		quit(1)
		return
	shot = args[0]
	arena = MATCH.instantiate()
	if shot in SHOWCASE or shot in ["windmill", "lion_temple", "whale_restaurant"]:
		arena.select_stage(load("res://scenes/stages/%s.tscn" % shot))
	elif shot in ["staff", "clay_pot", "recovery"]:
		arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	elif shot == "match":
		arena.mode_name = "Dodgeball"
	elif shot != "combo":
		move_shot = _stage_move()
		if not move_shot:
			printerr("Unknown shot ", shot)
			quit(1)
			return
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	if move_shot:
		arena.camera.set_physics_process(false)
	if shot in ["staff", "clay_pot", "recovery"]:
		_equip("staff" if shot == "staff" else "clay_pot")
	match shot:
		"lightning_ball", "slam", "firefly":
			p1.chi = 2
		"meditate":
			p1.health = 80
		"nunchaku", "fish":
			_equip(shot)
		"crate_carry":
			_equip("crate")
		"pot_carry":
			_equip("clay_pot")
	if shot == "whale_restaurant":
		arena.stage.water_entered.connect(_water)
		# Stay with the dock edge when the match camera drops the falling fighter.
		arena.camera.set_physics_process(false)
		arena.camera.global_position = Vector3(5, 2.5, 15)
		arena.camera.look_at(Vector3(-4.6, .4, 0))
		arena.camera.reset_physics_interpolation()
	if shot in SHOWCASE or shot in ["windmill", "lion_temple"]:
		# Keep the stage camera wide enough to see the moving scenery.
		arena.camera.set_physics_process(false)
		if shot == "glade":
			arena.camera.global_position = Vector3(-.5, 3.4, 16)
			arena.camera.reset_physics_interpolation()
	for fighter in [p1, p2]:
		fighter.combat_cue.connect(_cue)
		fighter.impact.connect(_impact.bind(fighter))
	physics_frame.connect(_drive)


# Glade spawn coordinates are in fighter heights. Lock the lens before the
# match initializes so short takes don't spend their first beat panning.
func _stage_move() -> bool:
	var a := Vector2(-.5, .02)
	var b := Vector2(.5, .055)
	var lens := Vector3(0, .87, 4.25)
	match shot:
		"air_punch", "air_kick":
			a = Vector2(-.44, .02)
			b = Vector2(.07, .01)
			lens = Vector3(0, 1.8, 7.5)
		"wall_jump":
			a = Vector2(1.8, .18)
			b = Vector2(.5, .055)
			lens = Vector3(2, 2.95, 11.75)
		"double_jump":
			a = Vector2(-.3, .01)
			b = Vector2(-1.67, .03)
			lens = Vector3(0, 1.95, 8.3)
		"lightning_ball":
			a = Vector2(-1.45, 1.52)
			b = Vector2(.85, 2.33)
			lens = Vector3(-.15, 2.5, 5.6)
		"crate_carry":
			a = Vector2(.7, .08)
			b = Vector2(-1.9, .05)
			lens = Vector3(0, 1.8, 7.6)
		"slam":
			a = Vector2(-.4, .02)
			b = Vector2(.43, .05)
			lens = Vector3(0, 1.05, 5.2)
		"firefly":
			a = Vector2(-.95, 2.55)
			b = Vector2(.95, 2.34)
			lens = Vector3(.75, 2.65, 6.2)
		"pot_carry":
			b = Vector2(.85, .09)
			lens = Vector3(-.25, .95, 4.6)
		"fish":
			b = Vector2(.65, .07)
		"nunchaku":
			a = Vector2(-1, .03)
			b = Vector2(.72, .08)
		"grab_hold":
			b = Vector2(.02, .005)
		"wall_slam":
			a = Vector2(2.4, .18)
			b = Vector2(2.92, .19)
			lens = Vector3(2.25, 1.23, 5.25)
		"meditate", "taunt", "victory":
			a = Vector2(-.2, .01)
			b = Vector2(1.5, .17)
			lens = Vector3(.1, .83, 3.8)
		_:
			return false
	arena.get_node("Glade/SpawnP1").position = Vector3(a.x, a.y, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(b.x, b.y, 0)
	var camera := arena.get_node("Glade/Camera3D") as Camera3D
	camera.position = lens
	return true


func _equip(kind: String) -> void:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	arena.add_child(item)
	item.shattered.connect(func(_at, _impulse): _mark("shatter"))
	item.released.connect(func(_v): _mark("throw"))
	if not item.pickup(p1):
		printerr("Could not equip ", kind)
		quit(1)


func _mark(event: String) -> void:
	print("[SBS] ", shot, " ", tick / 2.0, " ", event)


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind in [&"punch", &"kick", &"grab", &"hit"]:
		_mark(kind)
	elif kind in [&"chi_charge", &"slam", &"chi_pulse", &"lightning_explosion", &"firefly_burst"]:
		_mark(kind)


# Sample confirmed gameplay state on the following physics tick. A rejected
# input must never satisfy a shot's event check.
func _once(event: String) -> void:
	if not observed.has(event):
		observed[event] = true
		_mark(event)


func _drive_move(f: int, edge: bool) -> void:
	match shot:
		"air_punch", "air_kick":
			if edge and f == 5:
				p1.press(&"jump")
				p2.press(&"jump")
			if edge and f == 27:
				p1.press(&"punch" if shot == "air_punch" else &"kick", Vector2.RIGHT)
			if p1._air_take >= 0 and not p1.grounded:
				_once("air_" + String(p1.action))
		"wall_jump":
			p1.set_move(1.0 if p1._jump_take < 0 else -1.0, true)
			if edge and f == 8:
				p1.press(&"jump")
			if edge and f == 32:
				p1.press(&"wall_jump")
			if p1._jump_take == 0 and p1.pelvis.linear_velocity.x < 0:
				_once("wall_jump")
		"double_jump":
			if edge and f == 18:
				p1.press(&"jump")
			if edge and f == 82:
				p1.press(&"double_jump")
			if p1._extra_jump and p1.pelvis.linear_velocity.y > 0:
				_once("double_jump")
		"lightning_ball":
			if edge and f == 6:
				p1.press(&"lightning_ball", Vector2(1, .6), true)
			if edge and f == 53:
				p1.release_action()
			if not p1._projectiles.is_empty():
				_once("lightning_ball")
		"slam":
			if edge and f == 8:
				p1.press(&"slam")
		"firefly":
			if edge and f == 5:
				p1.press(&"firefly", Vector2.RIGHT)
			if p1.action == &"firefly" and not p1.grounded and p1.frame >= 12:
				_once("firefly")
		"meditate", "taunt", "victory":
			if edge and f == 5:
				p1.press(shot, Vector2.ZERO, shot == "victory")
			if p1.action == shot and p1.frame >= 12:
				_once(shot)
		"grab_hold", "wall_slam":
			if edge and f == (12 if shot == "grab_hold" else 6):
				p1.press(&"grab", Vector2.RIGHT)
			if p1.carrying == p2 and p2.held_by == p1 and p1.action == &"":
				_once("hold")
			if shot == "wall_slam" and edge and f == 30:
				p1.press(&"throw", Vector2.RIGHT)
			if p2._thrown_timer > 0:
				_once("throw")
			if p2._wall_slammed:
				_once("wall_slam")
		"nunchaku", "fish":
			if shot == "fish":
				p1.set_move(1.0 if f >= 18 and f < 33 else 0.0, true)
				if edge and f == 22:
					p1.swing_prop(Vector2.DOWN)
				if edge and f == 30:
					p1.swing_prop(Vector2(1, -.6))
			else:
				p1.set_move(1.0 if f >= 40 and f < 53 else 0.0, true)
				if edge and f >= 16 and f < 56:
					p1.swing_prop(Vector2.RIGHT.rotated(PI - (f - 16) * .22))
			if p1.held_prop and p1._weapon_clock > 0 and absf(p1.held_prop.angular_velocity.z) > 5:
				_once(p1.held_prop.kind)
		"pot_carry", "crate_carry":
			if shot == "pot_carry":
				p1.set_move(-.6 if f < 36 else (1.0 if f < 56 else 0.0))
				if edge and f == 48:
					p1.press(&"throw", Vector2(1, .2))
			else:
				p1.set_move(-1.0 if f < 58 else 0.0)
				if edge and f == 6:
					p1.press(&"jump")
				if p1.held_prop and p1.grounded and p1.pelvis.global_position.y > 2.5:
					_once("deck")
			if p1.held_prop and p1._carry_clock >= 20 and absf(p1.pelvis.linear_velocity.x) > .5:
				_once(p1.held_prop.kind)


func _impact(_ko: bool, fighter: ActiveRagdollFighter) -> void:
	_mark("%s hp %d" % [fighter.name, fighter.health])


func _water(body: Node3D) -> void:
	if body.name == "Pelvis":
		_mark("water")


func _drive() -> void:
	if not is_instance_valid(p1) or not is_instance_valid(p2):
		return
	if p2.knocked_down != down:
		down = p2.knocked_down
		_mark("down" if down else "rise")
	var f := tick >> 1
	var edge := tick % 2 == 0
	if move_shot:
		_drive_move(f, edge)
		tick += 1
		return
	var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
	var toward := signf(gap) if absf(gap) > .65 else 0.0
	match shot:
		"match":
			p1.set_move(toward if f > 26 else 0.0)
			p2.set_move(-toward if f > 22 else 0.0)
			if edge and f in [82, 160, 238]:
				p1.press(&"kick", Vector2(signf(gap), 0))
			if edge and f in [113, 193, 260]:
				p2.press(&"punch", Vector2(-signf(gap), 0))
		"combo":
			p1.set_move(toward, true)
			p2.set_move(-toward if f < 35 else 0.0)
			if edge and f in [40, 59, 79, 147, 178, 197, 222]:
				p1.press(&"kick" if f in [147, 222] else &"punch", Vector2(signf(gap), 0))
		"recovery":
			p1.set_move(1.0 if f > 80 and gap > 2.7 else 0.0)
			p2.set_move(-1.0 if f > 90 and gap > 2.9 else 0.0)
			if edge and f == 112:
				_equip("clay_pot")
			if edge and f in [44, 148]:
				p1.press(&"throw", Vector2(1, -.1))
		"staff":
			p1.set_move(1.0 if gap > 1.45 and f < 34 else 0.0)
			if edge and f == 12:
				p1.swing_prop(Vector2.UP, true)
			if edge and f == 72:
				p1.swing_prop(Vector2.RIGHT)
			if edge and f == 102:
				p1.press(&"throw", Vector2(1, -.08))
		"clay_pot":
			if edge and f == 66:
				p1.press(&"throw", Vector2(1, -.15))
		"whale_restaurant":
			p1.set_move(-1.0)
			p2.set_move(-1.0 if f < 87 else 0.0)
		_:
			p1.set_move(toward)
			p2.set_move(-toward)
			if edge and f == 19:
				p1.press(&"jump")
	tick += 1
