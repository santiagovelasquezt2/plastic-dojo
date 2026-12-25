extends SceneTree
## Play one combat move and log every limb in the convention of the reference
## studies: degrees, mirrored to face right, limbs from hanging, + to the front.
## Trunk and head: + leans back. One row per 60 Hz tick.
## --move id [--out dir --shots 0,5,9] [--width 4.2] [--who 0|1] [--flip 1]
## --prop clay_pot|gold_pot|crate for the pot moves.
## --wall D stands a wall D metres behind the hip two ticks before the throw.
## --wall_top Y ends it Y metres above the hip (a low wall).
## --rival D and --loose D put the rival or a loose pot there instead.
## A "solo" move puts both on one team, so the pot is picked up with no rival.
## --flip hands the move to the right fighter, who faces left.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const PARTS := [&"Torso", &"Head", &"UpperArmL", &"LowerArmL", &"UpperArmR", &"LowerArmR",
	&"ThighL", &"ShinL", &"ThighR", &"ShinR"]
## gap: distance to the rival. cues: [tick, fighter, move, aim]. Aim x is toward facing.
const MOVES := {
	"punch_miss": {"gap": 4.0, "ticks": 40, "cues": [[0, 0, "punch", [1, 0]]]},
	"chain": {"gap": .99, "ticks": 110, "cues": [[0, 0, "punch", [1, 0]], [9, 0, "punch", [1, 0]],
		[30, 0, "punch", [1, 0]], [52, 0, "punch", [1, 0]]]},
	"heavy_punch": {"gap": 1.2, "ticks": 50, "cues": [[0, 0, "heavy_punch", [1, 0]]]},
	"kick_miss": {"gap": 4.0, "ticks": 45, "cues": [[0, 0, "kick", [1, 0]]]},
	"heavy_kick": {"gap": .99, "ticks": 60, "cues": [[0, 0, "heavy_kick", [1, .21]]]},
	"air_punch": {"gap": 4.0, "ticks": 60, "cues": [[0, 0, "jump", [0, 0]], [18, 0, "punch", [1, 0]]]},
	"flinch": {"gap": .99, "ticks": 60, "cues": [[0, 0, "punch", [1, 0]]]},
	"heavy_hit": {"gap": 1.1, "ticks": 150, "cues": [[0, 0, "heavy_punch", [1, 0]]]},
	"launch": {"gap": .99, "ticks": 170, "cues": [[0, 0, "heavy_kick", [1, .21]]]},
	"throw": {"gap": .86, "ticks": 170, "cues": [[0, 0, "grab", [1, 0]], [60, 0, "throw", [1, .2]]]},
	"pot": {"gap": 4.0, "ticks": 90, "pot": .7, "cues": [[4, 0, "grab", [0, 0]], [38, 0, "throw", [1, 0]]]},
	"pot_solo": {"gap": 4.0, "ticks": 90, "pot": .7, "solo": true, "cues": [[4, 0, "grab", [0, 0]], [38, 0, "throw", [1, 0]]]},
	# As a player throws: the stick that aims also walks. "move" cues set the stick.
	"pot_stick": {"gap": 4.0, "ticks": 80, "pot": .7, "cues": [[4, 0, "grab", [0, 0]], [38, 0, "move", [1, 0]], [38, 0, "throw", [1, 0]]]},
	"pot_walk": {"gap": 4.0, "ticks": 80, "pot": .7, "cues": [[4, 0, "grab", [0, 0]], [26, 0, "move", [.6, 0]], [38, 0, "throw", [1, 0]]]},
	"pot_uphill": {"gap": 4.0, "ticks": 80, "pot": -.7, "cues": [[4, 0, "grab", [-1, 0]], [38, 0, "throw", [1, 0]]]},
	# Thrown while the pickup is still going: the press is stored and fires as the lift ends.
	"pot_quick": {"gap": 4.0, "ticks": 60, "pot": .7, "cues": [[4, 0, "grab", [0, 0]], [14, 0, "throw", [1, 0]]]},
	"pot_quick_turn": {"gap": 4.0, "ticks": 60, "pot": -.7, "cues": [[4, 0, "grab", [-1, 0]], [14, 0, "throw", [-1, 0]]]},
	"pot_walk_uphill": {"gap": 4.0, "ticks": 80, "pot": -.7, "cues": [[4, 0, "grab", [-1, 0]], [26, 0, "move", [.6, 0]], [38, 0, "throw", [1, 0]]]},
	"pot_turn": {"gap": 4.0, "ticks": 80, "pot": -.7, "cues": [[4, 0, "grab", [-1, 0]], [38, 0, "throw", [-1, 0]]]},
}
var arena: Node
var lens: Camera3D
var ground := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _option(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


func _run() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	var step := maxi(1, hz / 60)
	Engine.physics_ticks_per_second = hz
	seed(42)
	var play: Dictionary = MOVES[_option("--move", "punch_miss")]
	var out := _option("--out", "")
	var shots := Array(_option("--shots", "").split(",", false)).map(func(s: String) -> int: return int(s))
	var subject := int(_option("--who", "0"))
	var pads := root.get_node_or_null("Pads")
	if pads:
		pads.overscan = 0
	root.size = Vector2i(720, 720)
	arena = MATCH.instantiate()
	arena.player_count = 2
	root.add_child(arena)
	await physics_frame
	var team: Array = arena.fighters
	# Stand the pair in the open, left fighter facing right.
	var left: ActiveRagdollFighter = team[0] if team[0].facing > 0 else team[1]
	team = [left, team[1] if left == team[0] else team[0]]
	if _option("--flip", "0") == "1":
		team.reverse()
	var other: ActiveRagdollFighter = team[1]
	if play.has("solo"):
		team[0].team = 1
		other.team = 1
	var shift: float = team[0].pelvis.global_position.x + play.gap * team[0].facing - other.pelvis.global_position.x
	for part: RigidBody3D in other._parts:
		part.global_position.x += shift
	for i in 45 * step:
		await physics_frame
	var prop: WeaponProp
	if play.has("pot"):
		prop = load("res://scenes/props/%s.tscn" % _option("--prop", "clay_pot")).instantiate()
		arena.add_child(prop)
		prop.global_position = team[0].pelvis.global_position + Vector3(play.pot * team[0].facing, -.3, 0)
		for i in 20 * step:
			await physics_frame
	if out:
		RenderingServer.render_loop_enabled = false  # draw only the saved ticks
		arena.camera.set_physics_process(false)
		arena.camera.set_process(false)
		lens = Camera3D.new()
		lens.fov = 24
		root.add_child(lens)
		for layer in arena.find_children("*", "CanvasLayer", true, false):
			layer.visible = false
	var width := float(_option("--width", "3.4"))
	var wall := float(_option("--wall", "0"))
	var throw_at := -1
	var rival_from := 0.0
	for cue: Array in play.cues:
		if cue[2] == "throw":
			throw_at = cue[0]
	for t in int(play.ticks):
		if wall > 0 and t == throw_at - 2:
			_stand_wall(team[0], wall)
		if t == throw_at - 2 and float(_option("--rival", "0")) > 0:
			var there: float = team[0].pelvis.global_position.x - team[0].facing * float(_option("--rival", "0"))
			var move: float = there - other.pelvis.global_position.x
			for part: RigidBody3D in other._parts:
				part.global_position.x += move
		if t == throw_at - 2 and float(_option("--loose", "0")) > 0:
			var spare: WeaponProp = load("res://scenes/props/clay_pot.tscn").instantiate()
			arena.add_child(spare)
			spare.global_position = team[0].pelvis.global_position + Vector3(-team[0].facing * float(_option("--loose", "0")), -.3, 0)
		if t == throw_at:
			rival_from = other.pelvis.global_position.x
		for cue: Array in play.cues:
			if cue[0] == t:
				var who: ActiveRagdollFighter = team[cue[1]]
				if cue[2] == "move":
					who.set_move(cue[3][0] * who.facing)
				else:
					who.press(StringName(cue[2]), Vector2(cue[3][0] * who.facing, cue[3][1]))
		for i in step:
			await physics_frame
		for id in 2:
			_row(t, id, team[id], prop if is_instance_valid(prop) else null)
		if out and t in shots:
			var hip: Vector3 = team[subject].pelvis.global_position
			lens.current = true
			lens.global_position = hip + Vector3(0, .12, width / (2 * tan(deg_to_rad(12))))
			RenderingServer.render_loop_enabled = true
			if t == shots[0]:
				await process_frame  # the first view after the camera cut is stale
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/t%03d.jpg" % [out, t], .95)
			RenderingServer.render_loop_enabled = false
	print("[END] rival state %s hip moved %.2f" % [other._hit_state, other.pelvis.global_position.x - rival_from])
	quit()


func _stand_wall(who: ActiveRagdollFighter, gap: float) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = ActiveRagdollFighter.WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 6, 4)
	wall.add_child(shape)
	arena.add_child(wall)
	wall.global_position = who.pelvis.global_position - Vector3(who.facing * (gap + .5), 3 - float(_option("--wall_top", "3")), 0)


func _row(t: int, id: int, who: ActiveRagdollFighter, prop: WeaponProp) -> void:
	var values := PackedStringArray()
	for part: StringName in PARTS:
		values.append("%d" % roundi(wrapf(rad_to_deg(who.bodies[part].global_rotation.z) * who.facing, -180, 180)))
	var hip := who.pelvis.global_position
	# The body origin is the palm pin. The shell and hull hang off it.
	var load_at: Vector3 = (prop.get_node("Collision").global_position - hip) * Vector3(who.facing, 1, 1) if prop else Vector3.ZERO
	print("[POSE] %d,%d,%s,%.1f,%d,%.3f,%.3f,%.3f,%s,%.2f,%.2f,%d" % [t, id, who.action if who.action else &"-", who.frame,
		who.facing, hip.x, hip.y, hip.y - who._ground_y, ",".join(values), load_at.x, load_at.y,
		int(prop != null and prop.holder == who)])
