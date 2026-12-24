extends SceneTree
## Play one standing jump in Glade for compare/fp1224/jump-air-gravity, framed
## like console qDTqTf1FLE8 2685-2767. Frame WARMUP is source 2685. Real key events.
## make_jump_air_sbs.py pairs the capture with the source, reference on the left.

const WARMUP := 24
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOTS := {
	"jump": {"x": -0.62, "face": 1, "distance": 15.2, "ground": .83, "lens": 1.5,
		"keys": [[WARMUP, WARMUP + 3, KEY_W, false], [WARMUP + 34, WARMUP + 62, KEY_D, false]]},
}
var arena: Node
var p1: ActiveRagdollFighter
var shot: Dictionary
var tick := 0
var held := {}
var lens_x := 0.0
var floor_y := 0.0


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 120
	seed(42)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or not SHOTS.has(args[0]):
		printerr("Expected one of ", SHOTS.keys())
		quit(1)
		return
	shot = SHOTS[args[0]].duplicate()
	if args.size() == 2:
		shot.x = float(args[1])  # try another spot for background contrast
	arena = MATCH.instantiate()
	arena.get_node("Glade/SpawnP1").position = Vector3(shot.x / 1.7, .03, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(3.5, .03, 0)
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p1.facing = shot.face
	var p2: ActiveRagdollFighter = arena.fighters[1]
	p2.hide()
	p2.set_physics_process(false)
	for part in p2._parts:
		part.freeze = true
		part.collision_layer = 0
		part.collision_mask = 0
	p2.global_position = Vector3(0, 0, -40)
	arena.hud.player_count = 1
	for stance in arena._stances:
		stance.release()
	arena.camera.set_physics_process(false)
	arena.camera.h_offset = 0
	arena.camera.v_offset = 0
	lens_x = shot.lens
	floor_y = p1._ground_y
	_place_lens()
	arena.camera.reset_physics_interpolation()
	physics_frame.connect(_drive)


func _place_lens() -> void:
	var cam: Camera3D = arena.camera
	var d: float = shot.distance
	var half := d * tan(deg_to_rad(cam.fov * .5))
	cam.global_position = Vector3(lens_x, floor_y + (shot.ground - .5) * 2 * half, d)
	cam.global_rotation = Vector3.ZERO


func _key(code: Key, down: bool) -> void:
	if held.get(code, false) == down:
		return
	held[code] = down
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _drive() -> void:
	var f := tick / 2
	var want := {KEY_W: false, KEY_D: false, KEY_SHIFT: false}
	for row in shot["keys"]:
		if f >= row[0] and f < row[1]:
			want[row[2]] = true
			want[KEY_SHIFT] = want[KEY_SHIFT] or row[3]
	for code in want:
		_key(code, want[code])
	_place_lens()
	if tick % 2 == 0:
		print("[JUMP] %d y=%.3f x=%.3f grounded=%s" % [f - WARMUP, p1.pelvis.global_position.y, p1.pelvis.global_position.x, p1.grounded])
	tick += 1
