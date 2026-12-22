extends SceneTree

const ARENA_PATH := "res://scenes/arena/lantern_cliff_courtyard.tscn"
const FIGHTER_SCENE_PATHS: Array[String] = [
	"res://scenes/fighter/ragdoll_fighter.tscn",
	"res://scenes/fighter/fighter.tscn",
]
const FIGHTER_SCRIPT_PATH := "res://scripts/physics/ragdoll_fighter.gd"
const INTENT_SCRIPT_PATH := "res://scripts/input/input_intent.gd"

const PROP_PATHS: Dictionary = {
	"nunchaku": "res://scenes/weapons/nunchaku.tscn",
	"staff": "res://scenes/weapons/staff.tscn",
	"clay_pot": "res://scenes/weapons/clay_pot.tscn",
}

const TOTAL_TICKS := 2400
const MAX_Z_DRIFT_M := 0.05
const FIXED_DT := 1.0 / 120.0

var _world: Node3D = null
var _fighters: Array[Node] = []
var _props: Array[Node] = []
var _intent_script: Script = null
var _tick: int = 0
var _max_z_drift: float = 0.0
var _nan_failures: int = 0
var _errors: Array[String] = []


func _initialize() -> void:
	_world = Node3D.new()
	_world.name = "SoakTestWorld"
	root.add_child(_world)

	if ResourceLoader.exists(INTENT_SCRIPT_PATH):
		_intent_script = load(INTENT_SCRIPT_PATH) as Script

	var arena_packed := load(ARENA_PATH) as PackedScene
	if arena_packed == null:
		_errors.append("Failed to load arena scene: %s" % ARENA_PATH)
		_finish_and_exit()
		return
	var arena := arena_packed.instantiate()
	_world.add_child(arena)

	var spawns: Array[Vector3] = [Vector3(-3.2, 1.3, 0.0), Vector3(3.2, 1.3, 0.0)]
	var colors: Array[Color] = [Color(0.184, 0.769, 0.310), Color(0.180, 0.525, 0.961)]
	for i in range(2):
		var f := _spawn_fighter(i, colors[i], spawns[i])
		if f != null:
			_fighters.append(f)

	_spawn_prop("nunchaku", Vector3(-1.4, 2.2, 0.0))
	_spawn_prop("staff", Vector3(0.0, 2.5, 0.0))
	_spawn_prop("clay_pot", Vector3(1.6, 2.0, 0.0))

	print("[SOAK] Initialized: fighters=%d props=%d target_ticks=%d" % [_fighters.size(), _props.size(), TOTAL_TICKS])


func _physics_process(_delta: float) -> bool:
	if _tick >= TOTAL_TICKS:
		_finish_and_exit()
		return true

	_drive_scripted_combat(_tick)
	_audit_physics_state()
	_tick += 1

	if _tick >= TOTAL_TICKS:
		_finish_and_exit()
		return true
	return false


func _spawn_fighter(slot_id: int, color: Color, spawn_pos: Vector3) -> Node:
	var f: Node = null
	for path in FIGHTER_SCENE_PATHS:
		if ResourceLoader.exists(path):
			var packed := load(path) as PackedScene
			if packed != null:
				f = packed.instantiate()
				break
	if f == null and ResourceLoader.exists(FIGHTER_SCRIPT_PATH):
		var sc := load(FIGHTER_SCRIPT_PATH) as Script
		if sc != null:
			f = sc.new()
	if f == null:
		_errors.append("Could not instantiate RagdollFighter for slot %d" % slot_id)
		return null

	f.name = "SoakFighter_%d" % slot_id
	_world.add_child(f)
	if f.has_method("setup"):
		f.call("setup", slot_id, color, spawn_pos, false, 0)
	elif f is Node3D:
		(f as Node3D).position = spawn_pos
	return f


func _spawn_prop(kind: String, pos: Vector3) -> void:
	var path: String = String(PROP_PATHS.get(kind, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		print("[SOAK] Note: optional prop scene missing (%s)" % path)
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var node := packed.instantiate()
	if node == null:
		return
	# The identity test world has not entered the tree during _initialize().
	if node is Node3D:
		(node as Node3D).position = pos
	_world.add_child(node)
	_props.append(node)


func _drive_scripted_combat(tick: int) -> void:
	if _intent_script == null:
		return

	var phase: int = (tick / 120) % 8
	for i in range(_fighters.size()):
		var f := _fighters[i]
		if not is_instance_valid(f):
			continue
		if "is_alive" in f and not bool(f.get("is_alive")):
			if f.has_method("respawn_at"):
				f.call("respawn_at", Vector3(-3.0 if i == 0 else 3.0, 1.5, 0.0))
			continue

		var intent: Variant = _intent_script.new()
		var dir_x: float = 1.0 if i == 0 else -1.0
		if phase == 3 or phase == 7:
			dir_x = -dir_x

		intent.set("move", Vector2(dir_x, 0.0))
		intent.set("right_stick", Vector2(cos(float(tick) * 0.08), sin(float(tick) * 0.08)))
		intent.set("jump_pressed", (tick % 180) == (i * 45 + 10))
		intent.set("jump_held", (tick % 180) >= (i * 45 + 10) and (tick % 180) <= (i * 45 + 24))
		intent.set("punch_pressed", (tick % 60) == (i * 20 + 5))
		intent.set("punch_held", (tick % 60) == (i * 20 + 5))
		intent.set("kick_pressed", (tick % 90) == (i * 30 + 15))
		intent.set("kick_held", (tick % 90) == (i * 30 + 15))
		intent.set("grab_pressed", (tick % 240) == 60)
		intent.set("grab_held", (tick % 240) >= 60 and (tick % 240) <= 105)

		var chi_window := (tick % 360) >= 240 and (tick % 360) <= 300
		intent.set("chi_mod_held", chi_window)
		intent.set("chi_mod_pressed", (tick % 360) == 240)
		intent.set("chi_mod_released", (tick % 360) == 300)

		if f.has_method("apply_intent"):
			f.call("apply_intent", intent, FIXED_DT)


func _audit_physics_state() -> void:
	var bodies: Array[RigidBody3D] = []
	_collect_rigid_bodies(_world, bodies)
	for rb in bodies:
		var xf := rb.global_transform
		if not xf.is_finite() or not rb.linear_velocity.is_finite() or not rb.angular_velocity.is_finite():
			_nan_failures += 1
			if _errors.size() < 10:
				_errors.append("NaN/Inf transform or velocity on %s at tick %d" % [rb.get_path(), _tick])
			continue
		var z_abs := absf(xf.origin.z)
		if z_abs > _max_z_drift:
			_max_z_drift = z_abs


func _collect_rigid_bodies(node: Node, out: Array[RigidBody3D]) -> void:
	if node is RigidBody3D:
		out.append(node as RigidBody3D)
	for child in node.get_children():
		_collect_rigid_bodies(child, out)


func _finish_and_exit() -> void:
	if _max_z_drift >= MAX_Z_DRIFT_M:
		_errors.append("Max |Z| drift %.4f m exceeded limit %.4f m" % [_max_z_drift, MAX_Z_DRIFT_M])

	for i in range(_fighters.size()):
		var f := _fighters[i]
		if not is_instance_valid(f):
			_errors.append("Fighter %d became invalid" % i)
			continue
		if f.has_method("get_focus_position"):
			var p: Vector3 = f.call("get_focus_position")
			if not p.is_finite():
				_errors.append("Fighter %d focus position non-finite" % i)

	print("[SOAK] Completed %d ticks | max |Z| drift=%.5f m | NaNs=%d | errors=%d" % [
		_tick, _max_z_drift, _nan_failures, _errors.size()
	])

	if _errors.is_empty():
		print("[SOAK] PASS")
		quit(0)
	else:
		for err in _errors:
			printerr("[SOAK] FAIL: %s" % err)
		quit(1)
