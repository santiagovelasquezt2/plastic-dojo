extends SceneTree
## Record reference-vs-ours combo takes in Glade for compare/feel_walk_combo/combo.
## Usage:
##   xvfb-run -a ./play.sh --rendering-driver opengl3 --resolution 640x360 \
##     --fixed-fps 60 --write-movie out.avi --quit-after N \
##     --script res://tools/record_feel_combo.gd -- <shot>
## Shots: uppercut, plastic_fist, plastic_ram, back_kick, lob_kick, side_kick, mash_break
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOTS := {
	"uppercut": {seq = [&"punch", &"punch", &"punch"], gap = 0.84, aim = Vector2.RIGHT},
	"side_kick": {seq = [&"punch", &"punch", &"kick"], gap = 0.84, aim = Vector2.RIGHT},
	"lob_kick": {seq = [&"punch", &"kick"], gap = 0.84, aim = Vector2.RIGHT},
	"plastic_fist": {seq = [&"kick", &"punch"], gap = 0.84, aim = Vector2.RIGHT},
	"plastic_ram": {seq = [&"kick", &"kick", &"punch"], gap = 0.84, aim = Vector2.RIGHT},
	"back_kick": {seq = [&"kick", &"kick", &"kick"], gap = 0.84, aim = Vector2.RIGHT},
	"mash_break": {seq = [&"punch"], gap = 0.84, aim = Vector2.RIGHT, mash = 3},
}

var arena: Node
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var shot_name := ""
var spec := {}
var tick := 0
var step_idx := 0
var sent_next := false
var started := false
var lens_pos := Vector3.ZERO
var named_log: Array[String] = []


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 120
	seed(42)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not SHOTS.has(args[0]):
		printerr("Expected one of ", SHOTS.keys())
		quit(1)
		return
	shot_name = args[0]
	spec = SHOTS[shot_name]
	arena = MATCH.instantiate()
	var gap: float = spec.gap
	arena.get_node("Glade/SpawnP1").position = Vector3(-0.35 / 1.7, 0.03, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3((-0.35 + gap) / 1.7, 0.03, 0)
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	p1.facing = 1
	p2.facing = -1
	p1.combo_named.connect(func(n: String, _p: Vector3): named_log.append(n); print("[COMBO_NAME] f=%d %s" % [tick / 2, n]))
	for stance in arena._stances:
		stance.release()
	arena.camera.set_physics_process(false)
	arena.camera.h_offset = 0
	arena.camera.v_offset = 0
	lens_pos = Vector3(0.15, 1.02, 5.2)
	_place_lens(1.0)
	arena.camera.reset_physics_interpolation()
	physics_frame.connect(_drive)


func _place_lens(alpha: float) -> void:
	var cam: Camera3D = arena.camera
	var mid := (p1.pelvis.global_position + p2.pelvis.global_position) * 0.5
	var spread := absf(p2.pelvis.global_position.x - p1.pelvis.global_position.x)
	var rise := maxf(0.0, p2.pelvis.global_position.y - p1._ground_y - 0.85)
	var target := Vector3(mid.x + 0.1, maxf(0.95, 0.95 + rise * 0.45), clampf(5.1 + maxf(rise * 1.15, spread * 0.55), 5.1, 8.8))
	lens_pos = lens_pos.lerp(target, alpha)
	cam.global_position = lens_pos
	cam.global_rotation = Vector3.ZERO


func _drive() -> void:
	var f := tick / 2
	var edge := tick % 2 == 0
	var seq: Array = spec.seq
	var aim: Vector2 = spec.aim
	if edge and f == 12 and not started:
		started = true
		p1.press(seq[0], aim)
	elif edge and started:
		if spec.has("mash"):
			var interval: int = spec.mash
			if f > 12 and (f - 12) % interval == 0 and f <= 66:
				p1.press(&"punch", aim)
		else:
			if not p2.knocked_down:
				var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
				p1.set_move(1.0 if gap > 0.80 else 0.0, false)
			else:
				p1.set_move(0.0, false)
			if p1._combo_step == step_idx and not sent_next and step_idx + 1 < seq.size():
				var node := p1._combo_node()
				var next_btn: StringName = seq[step_idx + 1]
				var cancel := node.edge_for(next_btn) if node else null
				if cancel != null and p1.frame >= cancel.link_end - 3.0:
					p1.press(next_btn, aim)
					sent_next = true
			elif p1._combo_step > step_idx:
				step_idx = p1._combo_step
				sent_next = false
	if edge:
		var lv := p2._velocity()
		print("[COMBO] %s f=%d id=%s step=%d p2hp=%d kd=%s v=(%.2f,%.2f) broke=%s" % [
			shot_name, f, p1._combo_id, p1._combo_step, p2.health, p2.knocked_down, lv.x, lv.y, p1._combo_broken])
	_place_lens(1.0 - exp(-1.0 / 120 / 0.16))
	tick += 1
