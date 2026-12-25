extends SceneTree
## Clipping audit takes. Plays one fighter (or a pair) through scripted inputs on a flat floor with the
## live match rig, then either dumps every shell's world transform per 60 Hz tick (headless) or
## photographs chosen ticks. clip_audit.py turns the dump into penetration depths.
##   ./play.sh --headless --fixed-fps 60 --script res://tools/clip_probe.gd -- dump <outdir> <who> [take,...]
##   xvfb-run ... ./play.sh --rendering-driver opengl3 --fixed-fps 60 --script res://tools/clip_probe.gd \
##       -- shot <outdir> <who> <take> <tick,tick,...> [yaw] [frame height m] [fps override]
## <who> = duel (P1's Glade costume with the wide hat) p1 p2 p3 p4 bao.  CLIP_HZ=60|120 sets the physics rate. CLIP_FIX=1 adds arm_clearance.gd.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Clearance := preload("res://scripts/matches/arm_clearance.gd")
const CHARS := {
	"duel": "res://scenes/characters/fighter_p1.tscn", "p1": "res://scenes/characters/fighter_p1.tscn",
	"p2": "res://scenes/characters/fighter_p2.tscn", "p3": "res://scenes/characters/fighter_p3.tscn",
	"p4": "res://scenes/characters/fighter_p4.tscn", "bao": "res://scenes/characters/master_bao.tscn",
}
# take: [ticks, prop, rival distance in metres (0 = none)]
const TAKES := {
	"ready": [60, "", 0.], "idle": [120, "", 0.], "walk": [120, "", 0.], "sprint": [110, "", 0.],
	"reversal": [130, "", 0.], "stop": [120, "", 0.], "jump": [100, "", 0.], "run_jump": [110, "", 0.],
	"punch": [60, "", 0.], "kick": [60, "", 0.], "heavy_punch": [70, "", 0.], "heavy_kick": [70, "", 0.],
	"combo": [120, "", 0.], "guard": [60, "", 0.], "grab": [60, "", 0.], "firefly": [110, "", 0.],
	"slam": [120, "", 0.], "lightning_ball": [80, "", 0.], "meditate": [200, "", 0.],
	"taunt": [80, "", 0.], "victory": [140, "", 0.], "hit": [130, "", 0.], "launch": [220, "", 0.],
	"staff_hold": [90, "staff", 0.], "staff_spin": [90, "staff", 0.], "staff_run": [120, "staff", 0.],
	"staff_throw": [60, "staff", 0.], "nunchaku": [100, "nunchaku", 0.], "fish": [100, "fish", 0.],
	"pot": [120, "clay_pot", 0.], "pot_throw": [70, "clay_pot", 0.], "crate": [100, "crate", 0.],
	"shuriken": [60, "shuriken", 0.],
	"vs_face": [120, "", 1.2], "vs_push": [150, "", 1.6], "vs_punch": [80, "", .95], "vs_kick": [80, "", .95],
	"vs_carry": [130, "", .9], "vs_overhead": [130, "", .9], "vs_throw": [150, "", .9], "vs_land": [130, "", 1.2],
}

var arena: Node
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var prop: WeaponProp
var take: String
var who: String
var tick := 0
var ratio := 2
var recorder: Recorder
var ready_to_drive := false
# CLIP_FIX=1 adds the arm clearance pass after the match's own visual pass.
var fix := OS.get_environment("CLIP_FIX") == "1"
var clearances := {}


class Recorder extends Node:
	var probe: Object
	func _physics_process(dt: float) -> void:
		probe._clear(dt)
		probe._record()


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	Engine.physics_ticks_per_second = 60 if OS.get_environment("CLIP_HZ") == "60" else 120
	ratio = Engine.physics_ticks_per_second / 60
	physics_frame.connect(_drive)
	recorder = Recorder.new()
	recorder.probe = self
	recorder.process_physics_priority = 100
	_run.call_deferred()


func _run() -> void:
	root.add_child(recorder)
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: see the header")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	who = args[2]
	_studio()
	if args[0] == "dump":
		for name in (args[3].split(",") if args.size() > 3 else PackedStringArray(TAKES.keys())):
			await _dump(name, args[1])
	else:
		await _photograph(args)
	print("[CLIP] DONE")
	quit()


# ---------------------------------------------------------------- staging

func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.62, .6, .5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.8, .78, .74)
	env.ambient_light_energy = .7
	var cam := Camera3D.new()
	cam.name = "Lens"
	cam.environment = env
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	for angles in [Vector3(-40, -30, 0), Vector3(-25, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = angles
		sun.light_energy = .8
		root.add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = ActiveRagdollFighter.WORLD
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 6)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = -.5
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = PlaneMesh.new()
	mesh.mesh.size = Vector2(80, 3)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(.42, .36, .26)
	mesh.material_override = paint
	floor_body.add_child(mesh)
	root.add_child(floor_body)


func _spawn(name: String) -> void:
	ready_to_drive = false
	clearances.clear()
	seed(42)
	take = name
	tick = 0
	prop = null
	var plan: Array = TAKES[take]
	arena = MATCH.instantiate()
	arena.outfits = arena.outfits.duplicate()
	var outfit: PackedScene = load(CHARS[who])
	if who == "p1":
		# The Glade duel wardrobe is applied by node name. Rename to keep the roster jacket.
		var node := outfit.instantiate()
		node.name = "Raw"
		outfit = PackedScene.new()
		outfit.pack(node)
		node.free()
	arena.outfits[0] = outfit
	var gap: float = plan[2] if plan[2] > 0 else 6.0
	arena.get_node("Glade/SpawnP1").position = Vector3(-3.0 / 1.7, .03, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3((-3.0 + gap) / 1.7, .03, 0)
	for body in arena.get_node("Glade").find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0
	arena.get_node("Glade").visible = false
	arena.get_node("Glade/Lens").visible = false
	arena.get_node("Overlay").visible = false
	arena.get_node("CombatVFX").visible = false
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	if plan[2] == 0.:
		p2.hide()
		p2.set_physics_process(false)
		for part in p2._parts:
			part.freeze = true
			part.collision_layer = 0
			part.collision_mask = 0
		p2.remove_from_group(&"ragdoll_fighters")
	arena.camera.set_physics_process(false)
	root.get_node("Lens").make_current()
	if take != "ready":
		for stance in arena._stances:
			stance.release()
	# Land and settle before the first input.
	for i in (2 if take == "ready" else 60) * ratio:
		await physics_frame
	if plan[1] != "":
		prop = load("res://scenes/props/%s.tscn" % plan[1]).instantiate()
		arena.add_child(prop)
		if not prop.pickup(p1):
			printerr("[CLIP] pickup failed ", plan[1])
	tick = 0
	ready_to_drive = true


# ---------------------------------------------------------------- inputs, in 60 Hz ticks

func _drive() -> void:
	if not ready_to_drive or not is_instance_valid(p1):
		return
	var f := tick / ratio
	var edge := tick % ratio == 0
	p1.health = 100
	p1.chi = 5
	p2.health = 100
	match take:
		"walk": p1.set_move(1. if f >= 10 else 0.)
		"sprint": p1.set_move(1. if f >= 10 else 0., true)
		"stop": p1.set_move(1. if f >= 5 and f < 60 else 0., true)
		"reversal": p1.set_move((1. if f < 60 else -1.) if f >= 5 else 0., true)
		"jump": if edge and f == 5: p1.press(&"jump")
		"run_jump":
			p1.set_move(1., true)
			if edge and f == 40: p1.press(&"jump")
		"punch", "kick", "heavy_punch", "heavy_kick", "grab", "firefly", "lightning_ball":
			if edge and f == 5: p1.press(StringName(take), Vector2.RIGHT)
		"combo":
			if edge and f in [5, 20, 35, 60, 75, 90]: p1.press(&"punch" if f < 50 else &"kick", Vector2.RIGHT)
		"guard", "meditate", "victory":
			if edge and f == 5: p1.press(StringName(take), Vector2.RIGHT if take == "guard" else Vector2.ZERO, true)
		"slam", "taunt": if edge and f == 5: p1.press(StringName(take))
		"hit": if edge and f in [5, 60]: p1.receive_hit(p2, 5 if f == 5 else 12, Vector3(-3 if f == 5 else -5, 1, 0))
		"launch": if edge and f == 5: p1.receive_hit(p2, 25, Vector3(-7, 8, 0))
		"staff_hold": if edge and f == 45: p1.set_move(0)
		"staff_spin": if edge and f == 5: p1.swing_prop(Vector2.UP, true)
		"staff_run": p1.set_move(1. if f < 60 else -1., true)
		"nunchaku", "fish":
			if edge and f in [5, 50]: p1.swing_prop(Vector2.RIGHT if f == 5 else Vector2.UP, f == 50)
		"pot", "crate": p1.set_move(1. if f >= 20 and f < 70 else (-1. if f >= 70 else 0.))
		"staff_throw", "pot_throw", "shuriken": if edge and f == 15: p1.press(&"throw", Vector2(1, .1))
		"vs_push": p1.set_move(1. if f >= 5 else 0.)
		"vs_punch": if edge and f == 5: p1.press(&"heavy_punch", Vector2.RIGHT)
		"vs_kick": if edge and f == 5: p1.press(&"heavy_kick", Vector2.RIGHT)
		"vs_carry", "vs_overhead", "vs_throw":
			if edge and f == 5: p1.press(&"grab", Vector2.RIGHT, take == "vs_overhead")
			if take == "vs_carry": p1.set_move(1. if f > 70 else 0.)
			if edge and f == 75 and take == "vs_throw": p1.press(&"throw", Vector2(1, .4))
		"vs_land":
			p1.set_move(1. if f < 45 else 0.)
			if edge and f == 5: p1.press(&"jump")


func _clear(dt: float) -> void:
	# A frozen scene never resets the arms, so the lift would pile up in the photograph.
	if not fix or not is_instance_valid(arena) or arena.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	for fighter: ActiveRagdollFighter in [p1, p2]:
		if not is_instance_valid(fighter):
			continue
		if not clearances.has(fighter):
			clearances[fighter] = Clearance.new()
		var pelvis := fighter.find_child("Pelvis", true, false)
		for node in fighter._visuals:
			if is_instance_valid(node) and node.name == &"Torso":
				pelvis = node.get_parent()
		clearances[fighter].apply(pelvis.get_parent(), fighter, dt)


func _record() -> void:
	if not ready_to_drive:
		return
	tick += 1


# ---------------------------------------------------------------- dump

func _shells(owner: Node3D, actor: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for part: MeshInstance3D in owner.find_children("*", "MeshInstance3D", true, false):
		var id := String(part.name)
		if not part.is_visible_in_tree() or part.mesh == null or id.begins_with("ContactShadow") or part.mesh is QuadMesh:
			continue
		var driver := part.get_parent()
		while driver != owner and not _is_driver(String(driver.name)):
			driver = driver.get_parent()
		found.append({"node": part, "actor": actor, "name": id,
			"driver": String(driver.name) if driver != owner else "Prop"})
	return found


func _is_driver(id: String) -> bool:
	return id in ["Pelvis", "Torso", "Head"] or id.trim_suffix("L").trim_suffix("R") in ["UpperArm", "LowerArm", "Hand", "Thigh", "Shin", "Foot"]


func _dump(name: String, out: String) -> void:
	await _spawn(name)
	var shells := _shells(p1, "p1")
	if TAKES[name][2] > 0:
		shells += _shells(p2, "p2")
	if prop:
		shells += _shells(prop, "prop")
	var meta := {"who": who, "take": name, "hz": Engine.physics_ticks_per_second, "shells": [], "ticks": []}
	var stem := out.path_join("%s_%s" % [who, name])
	var geometry := FileAccess.open(stem + ".tri", FileAccess.WRITE)
	for s in shells:
		var faces: PackedVector3Array = s.node.mesh.get_faces()
		meta.shells.append({"actor": s.actor, "name": s.name, "driver": s.driver, "verts": faces.size()})
		geometry.store_buffer(faces.to_byte_array())
	geometry.close()
	var poses := FileAccess.open(stem + ".pose", FileAccess.WRITE)
	var last := -1
	var length: int = TAKES[name][0]
	while tick / ratio < length:
		await physics_frame
		# physics_frame opens the next step, so this reads the finished one.
		if tick % ratio != 0 or tick / ratio == last or tick == 0:
			continue
		last = tick / ratio
		if not is_instance_valid(p1):
			printerr("[CLIP] fighter freed at ", last)
			break
		meta.ticks.append({"f": last, "clip": String(p1._motion.clip) if p1._motion else "", "action": String(p1.action),
			"frame": p1.frame, "facing": p1.facing, "grounded": p1.grounded, "down": p1.knocked_down,
			"px": p1.pelvis.global_position.x, "p2x": p2.pelvis.global_position.x,
			"carry": is_instance_valid(p1.carrying)})
		var row := PackedFloat32Array()
		for s in shells:
			if not is_instance_valid(s.node):
				row.append_array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -99, 0])
				continue
			var t: Transform3D = s.node.global_transform
			for v in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
				row.append_array([v.x, v.y, v.z])
		poses.store_buffer(row.to_byte_array())
	poses.close()
	var file := FileAccess.open(stem + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta))
	file.close()
	print("[CLIP] %s %s ticks=%d shells=%d" % [who, name, meta.ticks.size(), shells.size()])
	ready_to_drive = false
	arena.free()
	await process_frame


# ---------------------------------------------------------------- photographs

func _photograph(args: PackedStringArray) -> void:
	await _spawn(args[3])
	var yaw := float(args[5]) if args.size() > 5 else 0.0
	var height := float(args[6]) if args.size() > 6 else 2.4
	var lens := root.get_node("Lens") as Camera3D
	lens.fov = arena.camera.fov
	for want in args[4].split(","):
		while tick / ratio < int(want) or tick % ratio != 0:
			await physics_frame
		ready_to_drive = false
		arena.process_mode = Node.PROCESS_MODE_DISABLED
		arena.reset_physics_interpolation()
		var at := p1.pelvis.global_position + Vector3(0, .12, 0)
		if TAKES[take][2] > 0:
			at = (at + p2.pelvis.global_position + Vector3(0, .12, 0)) * .5
		var away := height * .5 / tan(deg_to_rad(lens.fov * .5))
		lens.global_position = at + Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw))) * away
		lens.look_at(at)
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[1].path_join("%s_%s_f%03d_y%d.png" % [who, take, int(want), int(yaw)]))
		arena.process_mode = Node.PROCESS_MODE_INHERIT
		ready_to_drive = true
	ready_to_drive = false
