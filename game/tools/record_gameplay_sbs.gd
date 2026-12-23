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
		printerr("Unknown shot ", shot)
		quit(1)
		return
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	if shot in ["staff", "clay_pot", "recovery"]:
		_equip("staff" if shot == "staff" else "clay_pot")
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
