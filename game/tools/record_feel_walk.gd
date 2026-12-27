extends SceneTree
## Play the Glade match from the keyboard for compare/feel/walk_legs. Each shot
## mirrors one reference locomotion take: inputs are real key events (A/D, Shift),
## and the lens follows P1 at the take's measured framing. Times are 60 Hz
## frames. make_feel_walk_sbs.py pairs each capture with the source clip.
## xvfb-run -a ./play.sh --rendering-driver opengl3 --resolution 640x360 \
##   --fixed-fps 60 --write-movie out.avi --quit-after N \
##   --script res://tools/record_feel_walk.gd -- brake_turn

const MATCH := preload("res://scenes/matches/glade_match.tscn")
# Spawn x, facing, lens distance (m), ground row (fraction from top),
# horizontal lead (m) and per-frame key plan [from, to, key, shift].
const SHOTS := {
	# T 2236–2296. Approach left, short braking stride, plant.
	"walk_stop": {"x": -1.2, "face": -1, "distance": 10.5, "ground": .72, "lead": -.35,
		"keys": [[4, 44, KEY_A, false]]},
	# T 7326–7410. Step in, run right, brake, turn round and run left.
	"brake_turn": {"x": 1.5, "face": 1, "distance": 8.6, "ground": .74, "lead": .2,
		"keys": [[6, 26, KEY_D, true], [26, 100, KEY_A, true]]},
	# V2 11380–11440. Sustained leftward run in the tutorial glade.
	"run_loop": {"x": 2.4, "face": -1, "distance": 10.8, "ground": .74, "lead": -.3,
		"keys": [[0, 60, KEY_A, true]]},
	# S 28262–28310. Rightward run after a strike.
	"sprint": {"x": 0.6, "face": 1, "distance": 12.5, "ground": .78, "lead": .4,
		"keys": [[0, 48, KEY_D, true]]},
	# Walk reversal in place: footsies.
	"walk_turn": {"x": -.4, "face": 1, "distance": 9.0, "ground": .74, "lead": 0.0,
		"keys": [[4, 26, KEY_D, false], [26, 50, KEY_A, false]]},
}
var arena: Node
var p1: ActiveRagdollFighter
var shot: Dictionary
var tick := 0
var held := {}
var lens_x := 0.0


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
	lens_x = p1.pelvis.global_position.x + shot.lead
	_place_lens(1.0)
	arena.camera.reset_physics_interpolation()
	physics_frame.connect(_drive)


func _place_lens(follow: float) -> void:
	var cam: Camera3D = arena.camera
	var d: float = shot.distance
	var half := d * tan(deg_to_rad(cam.fov * .5))
	lens_x = lerpf(lens_x, p1.pelvis.global_position.x + shot.lead, follow)
	var ground := p1._ground_y
	cam.global_position = Vector3(lens_x, ground + (shot.ground - .5) * 2 * half, d)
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
	var want := {KEY_A: false, KEY_D: false, KEY_SHIFT: false}
	for row in shot["keys"]:
		if f >= row[0] and f < row[1]:
			want[row[2]] = true
			want[KEY_SHIFT] = want[KEY_SHIFT] or row[3]
	for code in want:
		_key(code, want[code])
	# Trail the belt like the reference lens: about 0.2 s behind on a sprint.
	_place_lens(1.0 - exp(-1.0 / 120 / .22))
	if tick % 2 == 0:
		print("[FEEL] %d x=%.3f vx=%.2f clip=%s tick=%.1f face=%d" % [f, p1.pelvis.global_position.x,
			p1.pelvis.linear_velocity.x, p1._motion.clip if p1._motion else &"", p1._motion.tick if p1._motion else 0.0, p1.facing])
	tick += 1
