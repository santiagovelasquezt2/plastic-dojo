extends SceneTree
## 60 Hz vs 120 Hz physics parity for ActiveRagdollFighter (fp1224 W2-A).
##
## Runs identical scripted inputs at both physics rates in-process (fresh
## arena per scenario, inputs latched on 60 Hz frame boundaries, samples taken
## at the end of every 60 Hz frame) and compares the pelvis x/y trajectory and
## the joint angles agree. 120 Hz is the tuned reference rate.
##
##   ./play.sh --headless --fixed-fps 60 --script res://tools/physics_rate_parity_probe.gd
##   ./play.sh --headless --fixed-fps 120 --script res://tools/physics_rate_parity_probe.gd
##
## Optional user args (after `--`): `--dump=PATH` writes the 120 Hz samples,
## `--ref=PATH` prints 120 Hz drift against such a dump (tuning aid only),
## `--only=walk,jab` runs a subset so shards can run side by side.

const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")

const NODE_NAMES: Array[StringName] = [
	&"Pelvis", &"Torso", &"Head",
	&"UpperArmR", &"LowerArmR", &"ThighR", &"ShinR",
	&"UpperArmL", &"LowerArmL", &"ThighL", &"ShinL",
]
const PARENTS: Array[int] = [-1, 0, 1, 1, 3, 0, 5, 1, 7, 0, 9]
const SETTLE_F60 := 30

# Scenario -> [frames at 60 Hz, max pelvis |dx| m, max pelvis |dy| m, max joint RMS deg].
# Limits are physical: the residual after the rate-independent servo laws is
# the Jolt contact/joint solver itself (one solver pass per tick at either
# rate), which shows as foot-contact timing of at most one 120 Hz tick at walk
# speed (~0.03 m) plus the pelvis bob it causes. The previous cross-rate
# ceiling in fullbody_physics_regression_test is 0.15 m for driven motion.
const SCENARIOS := {
	"walk": [130, 0.040, 0.020, 5.0],
	"run_turn": [160, 0.060, 0.030, 7.0],
	"jab": [50, 0.020, 0.015, 5.0],
	"heavy": [60, 0.030, 0.020, 6.0],
	"kick": [90, 0.040, 0.030, 7.0],
	"jump": [180, 0.060, 0.060, 7.0],
	"grab_throw": [150, 0.060, 0.060, 8.0],
}
const ORDER := ["walk", "run_turn", "jab", "heavy", "kick", "jump", "grab_throw"]

var failures := 0
var arena: Node3D
var a: ActiveRagdollFighter
var b: ActiveRagdollFighter


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[RATE_PARITY] FAIL ", label)


func _setup(with_b: bool, b_dx := 0.86) -> void:
	if is_instance_valid(arena):
		arena.free()
	seed(42)
	Motion.directed_take = &""
	arena = Node3D.new()
	root.add_child(arena)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 1, 6)
	collider.shape = shape
	floor_body.add_child(collider)
	floor_body.position = Vector3(0, -0.5, 0)
	arena.add_child(floor_body)
	a = FighterScene.instantiate()
	a.facing = 1
	arena.add_child(a)
	b = null
	if with_b:
		b = FighterScene.instantiate()
		b.position = Vector3(b_dx, 0, 0)
		b.facing = -1
		arena.add_child(b)


func _inputs(scenario: String, f: int) -> void:
	match scenario:
		"walk":
			if f == 0:
				a.set_move(1.0, false)
			elif f == 90:
				a.set_move(0.0, false)
		"run_turn":
			if f == 0:
				a.set_move(1.0, true)
			elif f == 60:
				a.set_move(-1.0, true)
			elif f == 120:
				a.set_move(0.0, false)
		"jab":
			if f == 0:
				a.press(&"punch", Vector2.RIGHT)
		"heavy":
			if f == 0:
				a.press(&"heavy_punch", Vector2.RIGHT)
		"kick":
			if f == 0:
				a.press(&"kick", Vector2.RIGHT)
			elif f == 40:
				a.press(&"heavy_kick", Vector2.RIGHT)
		"jump":
			if f == 0:
				a.press(&"jump")
			elif f == 80:
				a.set_move(1.0, true)
			elif f == 100:
				a.press(&"jump")
			elif f == 128:
				a.set_move(0.0, false)
		"grab_throw":
			if f == 0:
				a.press(&"grab")
			elif f == 60:
				a.press(&"throw", Vector2(1.0, 0.25))


func _sample(f: ActiveRagdollFighter) -> PackedFloat32Array:
	# [pelvis x, pelvis y, 10 local joint angles in degrees]
	var out := PackedFloat32Array()
	var pelvis_body := f.bodies[&"Pelvis"]
	out.append(pelvis_body.global_position.x)
	out.append(pelvis_body.global_position.y)
	for i in range(1, NODE_NAMES.size()):
		var body := f.bodies[NODE_NAMES[i]]
		var parent := f.bodies[NODE_NAMES[PARENTS[i]]]
		out.append(rad_to_deg(parent.global_basis.x.signed_angle_to(body.global_basis.x, Vector3.BACK)))
	return out


func _play(scenario: String, hz: int) -> Dictionary:
	Engine.physics_ticks_per_second = hz
	await physics_frame
	var step := hz / 60
	var with_b: bool = scenario == "grab_throw"
	_setup(with_b)
	for i in SETTLE_F60 * step:
		await physics_frame
	var frames: int = SCENARIOS[scenario][0]
	var sa: Array[PackedFloat32Array] = []
	var sb: Array[PackedFloat32Array] = []
	var finite := true
	var grabbed := false
	for f in frames:
		_inputs(scenario, f)
		for s in step:
			await physics_frame
		sa.append(_sample(a))
		if with_b:
			sb.append(_sample(b))
			grabbed = grabbed or a.carrying == b
		for part: RigidBody3D in a.bodies.values():
			finite = finite and part.global_transform.is_finite() and part.linear_velocity.is_finite()
	arena.free()
	arena = null
	return {"a": sa, "b": sb, "finite": finite, "grabbed": grabbed}


static func _diff(x: Array, y: Array) -> Dictionary:
	var dx := 0.0
	var dy := 0.0
	var sq := PackedFloat64Array()
	sq.resize(10)
	sq.fill(0.0)
	for f in x.size():
		var p: PackedFloat32Array = x[f]
		var q: PackedFloat32Array = y[f]
		dx = maxf(dx, absf(p[0] - q[0]))
		dy = maxf(dy, absf(p[1] - q[1]))
		for j in 10:
			var d := angle_difference(deg_to_rad(p[2 + j]), deg_to_rad(q[2 + j]))
			sq[j] += rad_to_deg(d) ** 2
	var rms := 0.0
	var worst := ""
	for j in 10:
		var r := sqrt(sq[j] / maxf(1, x.size()))
		if r > rms:
			rms = r
			worst = String(NODE_NAMES[j + 1])
	return {"dx": dx, "dy": dy, "rms": rms, "worst": worst}


func _user_arg(key: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return ""


func _run() -> void:
	await process_frame
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt backend")
	var launch_hz := Engine.physics_ticks_per_second
	var dump_path := _user_arg("--dump")
	var ref_path := _user_arg("--ref")
	var ref: Dictionary = {}
	if ref_path != "" and FileAccess.file_exists(ref_path):
		ref = bytes_to_var(FileAccess.get_file_as_bytes(ref_path))
	var dump := {}
	var worst_dx := 0.0
	var only := _user_arg("--only")
	for scenario: String in ORDER:
		if only != "" and not only.split(",").has(scenario):
			continue
		var lo: Dictionary = await _play(scenario, 60)
		var hi: Dictionary = await _play(scenario, 120)
		dump[scenario] = hi
		var lim: Array = SCENARIOS[scenario]
		_check(lo.finite and hi.finite, "%s finite" % scenario)
		var d := _diff(lo.a, hi.a)
		worst_dx = maxf(worst_dx, d.dx)
		_check(d.dx <= lim[1], "%s pelvis dx=%.4fm <= %.3fm" % [scenario, d.dx, lim[1]])
		_check(d.dy <= lim[2], "%s pelvis dy=%.4fm <= %.3fm" % [scenario, d.dy, lim[2]])
		_check(d.rms <= lim[3], "%s joint rms=%.2fdeg (%s) <= %.1fdeg" % [scenario, d.rms, d.worst, lim[3]])
		var line := "[RATE_PARITY] %-10s 60v120 dx=%.4fm dy=%.4fm joint_rms=%.2fdeg (%s)" % [scenario, d.dx, d.dy, d.rms, d.worst]
		if scenario == "grab_throw":
			_check(lo.grabbed and hi.grabbed, "grab_throw grabbed at both rates (60=%s 120=%s)" % [lo.grabbed, hi.grabbed])
			var db := _diff(lo.b, hi.b)
			_check(db.dx <= lim[1] * 2 and db.dy <= lim[2] * 2,
				"grab_throw thrown pelvis dx=%.4fm dy=%.4fm <= %.3f/%.3f" % [db.dx, db.dy, lim[1] * 2, lim[2] * 2])
			line += " thrown dx=%.4fm dy=%.4fm" % [db.dx, db.dy]
		if ref.has(scenario):
			var r := _diff(ref[scenario].a, hi.a)
			line += " | 120drift dx=%.4fm dy=%.4fm rms=%.2fdeg" % [r.dx, r.dy, r.rms]
		print(line)
	if dump_path != "":
		var file := FileAccess.open(dump_path, FileAccess.WRITE)
		file.store_buffer(var_to_bytes(dump))
		file.close()
	Engine.physics_ticks_per_second = launch_hz
	if failures > 0:
		printerr("[RATE_PARITY] FAIL (%d failures) worst_dx=%.4fm" % [failures, worst_dx])
		quit(1)
	else:
		print("[RATE_PARITY] PASS worst_dx=%.4fm" % worst_dx)
		quit(0)
