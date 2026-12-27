extends SceneTree
## Play one standing jump in Glade for compare/fp1224/jump-air-gravity, framed
## like the reference standing jump take. Frame WARMUP is source 2685. Real key events.
## make_jump_air_sbs.py pairs the capture with the source, reference on the left.

const WARMUP := 24
# Reference lens per tick: x from the takeoff spot, height over the floor, distance
# (m) at a 35 degree lens. research/motion/jump_arc/keyposes.json.
const LENS := [[0, 2.8904, 3.6909, 17.5539], [3, 2.9192, 3.6858, 17.5309], [6, 2.9438, 3.6757, 17.5235], [7, 2.9497, 3.6806, 17.4943], [10, 2.9654, 3.7458, 17.2886], [14, 2.9806, 3.9187, 16.7928], [18, 2.9875, 4.11, 16.1934], [23, 2.984, 4.2739, 15.6078], [28, 2.9766, 4.389, 15.1109], [30, 2.9749, 4.4221, 14.9653], [32, 2.9723, 4.4493, 14.8149], [35, 2.9694, 4.4791, 14.6129], [36, 2.9689, 4.4884, 14.5683], [41, 2.9746, 4.499, 14.4066], [46, 2.9729, 4.5091, 14.2264], [52, 2.9724, 4.5102, 14.0474], [59, 2.9715, 4.4748, 13.9584], [65, 2.9713, 4.3033, 14.2825], [68, 2.9622, 4.1786, 14.5246], [69, 2.962, 4.1216, 14.6636], [70, 2.9629, 4.0652, 14.7981], [72, 2.9622, 3.9475, 15.1103], [74, 2.9611, 3.8417, 15.3946], [77, 2.9601, 3.7193, 15.7133], [80, 2.9577, 3.628, 15.9688], [82, 2.9558, 3.589, 16.0912]]
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOTS := {
	# Clear of the trunk and both decks.
	"jump": {"x": -4.75, "face": 1,
		"keys": [[WARMUP, WARMUP + 3, KEY_W, false]]},
}
var arena: Node
var p1: ActiveRagdollFighter
var shot: Dictionary
var tick := 0
var held := {}
var lens_x := 0.0
var floor_y := 0.0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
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
	lens_x = shot.x
	floor_y = p1._ground_y
	_place_lens()
	arena.camera.reset_physics_interpolation()
	physics_frame.connect(_drive)


func _place_lens() -> void:
	var at := clampf(tick / 2.0 - WARMUP, 0, LENS[-1][0])
	var next := 1
	while LENS[next][0] < at:
		next += 1
	var a: Array = LENS[next - 1]
	var b: Array = LENS[next]
	var w: float = (at - a[0]) / (b[0] - a[0])
	var cam: Camera3D = arena.camera
	cam.fov = 35
	cam.global_position = Vector3(lens_x + lerpf(a[1], b[1], w), floor_y + lerpf(a[2], b[2], w), lerpf(a[3], b[3], w))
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
	if f < WARMUP:
		floor_y = p1._ground_y  # known only after the first floor probe
	_place_lens()
	if tick % 2 == 0:
		var at_px: Vector2 = arena.camera.unproject_position(p1.pelvis.global_position) * 1280.0 / root.get_visible_rect().size.x
		print("[JUMP] %d y=%.3f x=%.3f grounded=%s px=%.0f py=%.0f" % [f - WARMUP, p1.pelvis.global_position.y - floor_y, p1.pelvis.global_position.x, p1.grounded,
			at_px.x, at_px.y])
	tick += 1
