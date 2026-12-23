extends SceneTree
## Walk, run, brake and turn-around feel against docs/feel/walk_legs.md.
## Every case drives a fresh fighter on flat ground with the stick only and
## samples the Jolt bodies once per 60 Hz frame. Reference values come from
## rACwTMDssIE (T), qDTqTf1FLE8 (V2) and 4FBm7_KmQbI (S); see the doc.
const Fighter = preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Scene = preload("res://scenes/combat/ragdoll_fighter.tscn")
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
const H := 1.70
const GROUND := 0.03
# [frames, axis, run]
const PLANS := {
	"walk": [[30, 0.0, false], [150, 1.0, false], [45, 0.0, false]],
	"run": [[30, 0.0, false], [150, 1.0, true], [45, 0.0, false]],
	"turn": [[30, 0.0, false], [70, 1.0, true], [80, -1.0, true], [45, 0.0, false]],
	"walkturn": [[30, 0.0, false], [70, 1.0, false], [70, -1.0, false], [45, 0.0, false]],
	"footsies": [[30, 0.0, false], [18, 1.0, false], [14, 0.0, false], [16, -1.0, false],
		[14, 0.0, false], [20, 1.0, false], [30, 0.0, false]],
}

var hz := 60
var step := 1
var checks := 0
var failures := 0
var floor_body: StaticBody3D


class Sample:
	var axis: float
	var run: bool
	var pelvis: Vector3
	var vx: float
	var soles: Array[Vector3] = []
	var knees: Array[float] = []
	var thighs: Array[float] = []
	var torso: float
	var head: float
	var facing: int
	var clip: StringName
	var tick: float
	var plants: Array[bool] = []
	var ankles: Array[float] = []

	func key() -> String:
		return "%s|%s|%s|%s|%s|%d|%s" % [pelvis, soles, knees, thighs, torso, facing, ankles]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, actual = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 60:
			printerr("[FEEL_WALK] FAIL %d Hz %s got %s" % [hz, label, actual])


func _run() -> void:
	await process_frame
	var native := roundi(1.0 / root.get_process_delta_time())
	if native not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[FEEL_WALK] FAIL requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	floor_body = StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 5)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var traces := {}
	# Native rate first, then the other rate for cross-rate parity.
	for rate in [native, 180 - native]:
		hz = rate
		step = hz / 60
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var by_rate := {}
		for id in PLANS:
			by_rate[id] = await _trace(id)
		traces[hz] = by_rate
		var native_rate := rate == native
		_walk(by_rate.walk, native_rate)
		_run_cycle(by_rate.run, native_rate)
		_brake(by_rate.walk, false, native_rate)
		_brake(by_rate.run, true, native_rate)
		_turn(by_rate.turn, true)
		_turn(by_rate.walkturn, false)
		_footsies(by_rate.footsies)
		_continuity(by_rate)
		if native_rate:
			# Byte-identical replay at the native rate.
			for id in ["walk", "turn", "walkturn"]:
				var again: Array = await _trace(id)
				var same := again.size() == by_rate[id].size()
				for i in mini(again.size(), by_rate[id].size()):
					same = same and again[i].key() == by_rate[id][i].key()
				_check(same, id + " deterministic replay")
	_parity(traces[60], traces[120])
	Engine.physics_ticks_per_second = native
	print("[FEEL_WALK] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", native, checks, failures])
	quit(int(failures > 0))


func _trace(id: String) -> Array:
	var f: Fighter = Scene.instantiate()
	root.add_child(f)
	for i in 49 * step:
		await physics_frame
	var out: Array = []
	for seg in PLANS[id]:
		f.set_move(seg[1], seg[2])
		for i in int(seg[0]) * step:
			await physics_frame
			if i % step:
				continue
			var s := Sample.new()
			s.axis = seg[1]
			s.run = seg[2]
			s.pelvis = f.pelvis.global_position
			s.vx = f.pelvis.linear_velocity.x
			for side in ["L", "R"]:
				var shin: RigidBody3D = f.bodies["Shin" + side]
				var thigh: RigidBody3D = f.bodies["Thigh" + side]
				s.soles.append(shin.to_global(Vector3.DOWN * 53.5 * Fighter.PX))
				# Positive flexion folds the shin behind the facing direction.
				s.knees.append(-rad_to_deg(angle_difference(thigh.rotation.z, shin.rotation.z)) * f.facing)
				s.thighs.append(rad_to_deg(thigh.rotation.z) * f.facing)
				s.ankles.append(f.ankle_pitch(side == "L"))
			s.torso = f.bodies.Torso.rotation_degrees.z * f.facing
			s.head = f.bodies.Head.rotation_degrees.z * f.facing
			s.facing = f.facing
			s.clip = f._motion.clip
			s.tick = f._motion.tick
			s.plants = [f._plants.has(10), f._plants.has(6)]
			out.append(s)
	f.free()
	await physics_frame
	return out


# Contact events: touchdown index, lift index, sole x at touchdown and lift.
func _stances(trace: Array, side: int, lo: int, hi: int) -> Array:
	var out := []
	var down := false
	var start := -1
	for i in range(lo, hi):
		var on: bool = trace[i].soles[side].y < GROUND
		if on and not down:
			start = i
		if not on and down and start >= 0:
			out.append([start, i, trace[start].soles[side].x, trace[i - 1].soles[side].x])
		down = on
	return out
