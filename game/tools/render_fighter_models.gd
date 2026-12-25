extends SceneTree
## Model sheets for all five fighters in one process, about a minute in total.
## ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##   --script res://tools/render_fighter_models.gd -- <outdir> [who,who] [turn,bend,match]
## turn  : selector finish, 0/45/90/180/-45/-70 degrees, orthographic selector ruler (1 px = 1 build unit x3)
## bend  : match finish, limbs folded about the PHYSICS pivots, the way a match folds them
## match : match finish turnaround at rest
## GLBs are parsed from disk, so a rebuilt model needs no re-import.

const CHARS := {
	"p1": "res://assets/characters/fighter_p1.glb",
	"p2": "res://assets/characters/fighter_p2.glb",
	"duel": "res://assets/characters/fighter_p2_duel.glb",
	"p3": "res://assets/characters/fighter_p3.glb",
	"p4": "res://assets/characters/fighter_p4.glb",
	"bao": "res://assets/characters/master_bao/master_bao.glb",
}
const RIG := preload("res://scenes/characters/fighter_p1.gd")
const YAWS := [0, 45, 90, 180, -45, -70]
const PX := 1.70 / 335.0
const CELL := Vector2i(720, 1350)
# Shoulder, elbow, hip, knee from active_ragdoll_fighter.gd: x, ruler y.
const PIVOT := {
	"UpperArm": Vector2(44, 185), "LowerArm": Vector2(50, 222),
	"Thigh": Vector2(16, 253), "Shin": Vector2(21, 313),
}

var out: String
var camera: Camera3D
var studio: SubViewport # The virtual display is shorter than one cell.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("usage (with a renderer): -- <outdir> [who,..] [mode,..]")
		quit(1)
		return
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var who: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(CHARS.keys())
	var modes: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(["turn", "bend"])
	_studio()
	for id in who:
		for mode in modes:
			await _sheet(id, mode)
	quit()


func _studio() -> void:
	studio = SubViewport.new()
	studio.size = CELL
	studio.own_world_3d = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, .82, .03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.8, .78, .75)
	env.ambient_light_energy = .7
	camera = Camera3D.new()
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 450 * PX
	studio.add_child(camera)
	camera.make_current()
	for angles: Vector3 in [Vector3(-40, 35, 0), Vector3(-25, -150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = angles
		sun.light_energy = .8
		studio.add_child(sun)


func _load(id: String, selector: bool) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(CHARS[id]), state)
	assert(error == OK)
	var rig := document.generate_scene(state) as Node3D
	rig.set_script(RIG)
	rig.set("selector_finish", selector)
	rig.set("match_fill", 0.0 if selector else .35)
	return rig


func _sheet(id: String, mode: String) -> void:
	var rig := _load(id, mode == "turn")
	studio.add_child(rig)
	await process_frame
	if mode == "bend":
		_bend(rig)
	var sheet := Image.create_empty(CELL.x * YAWS.size(), CELL.y, false, Image.FORMAT_RGB8)
	for i in YAWS.size():
		# 7 degrees of downward pitch, as in the selector capture notes.
		var direction := Vector3(0, sin(deg_to_rad(7)), cos(deg_to_rad(7))).rotated(Vector3.UP, deg_to_rad(YAWS[i]))
		var target := Vector3(0, (420 - 225) * PX, 0)
		camera.look_at_from_position(target + direction * 6, target)
		for frame in 3:
			await RenderingServer.frame_post_draw
		var shot := studio.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, 0))
	sheet.save_png(out.path_join("%s_%s.png" % [mode, id]))
	print("[MODELS] ", mode, " ", id)
	rig.free()


## Every shell is rigidly bound to its body, so a limb folds about the physics
## anchor whatever the mesh pivot says. The bodies only turn about Z. Rotate in
## fighter space, child first. The left limbs fold hard, the right ones mildly.
func _bend(rig: Node3D) -> void:
	for side: String in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var hard := side == "L"
		var arm := rig.get_node("Pelvis/Torso/UpperArm" + side) as Node3D
		var thigh := rig.get_node("Pelvis/Thigh" + side) as Node3D
		_turn(rig, arm.get_node("LowerArm" + side), _anchor("LowerArm", s), (95.0 if hard else 50.0) * s)
		_turn(rig, arm, _anchor("UpperArm", s), (50.0 if hard else 70.0) * s)
		_turn(rig, thigh.get_node("Shin" + side), _anchor("Shin", s), (-90.0 if hard else -45.0) * s)
		_turn(rig, thigh, _anchor("Thigh", s), (65.0 if hard else 35.0) * s)


func _anchor(id: String, s: float) -> Vector3:
	return Vector3(PIVOT[id].x * s, 420 - PIVOT[id].y, 0) * PX


func _turn(rig: Node3D, node: Node3D, anchor: Vector3, degrees: float) -> void:
	var turn := Transform3D(Basis(Vector3.BACK, deg_to_rad(degrees)), Vector3.ZERO)
	turn.origin = anchor - turn.basis * anchor
	node.global_transform = rig.global_transform * turn * rig.global_transform.affine_inverse() * node.global_transform
