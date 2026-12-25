extends SceneTree
## Stick-driven holds and Free Pose at the scale and phase of reference frames.
## Sticks come from the measured offset of the held body (controls-truth.md 4).
## Input goes through a simulated DualSense and the match, as in play.
## Usage: --fixed-fps 60 --script res://tools/render_stick_moments.gd -- --out=/abs/dir
const MATCH := preload("res://scenes/matches/glade_match.tscn")
# name, settle ticks, left stick, right stick
const HOLD := [
	["hold_over", 48, Vector2.ZERO, Vector2(0, .62)],
	["hold_left_low", 24, Vector2.ZERO, Vector2(-.65, -.49)],
	["hold_under", 30, Vector2.ZERO, Vector2(0, -.59)],
	["hold_right", 40, Vector2.ZERO, Vector2(.72, .04)],
]
const POSE := [
	["pose_up", 50, Vector2(-.92, .39), Vector2(.83, .56)],
	["pose_side_up", 40, Vector2(-.96, -.27), Vector2(.83, .56)],
	["pose_down", 40, Vector2(-.12, -.99), Vector2(.12, -.99)],
	["pose_spread", 40, Vector2(-.85, -.50), Vector2(1, .05)],
]
var out := "/tmp"
var trace := false  # --trace logs the arms every 4 ticks
var arena: Node
var pads: Node
var outfits := ["res://scenes/characters/fighter_p3.tscn", "res://scenes/characters/fighter_p4.tscn"]
var view: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		trace = trace or arg == "--trace"
	Engine.physics_ticks_per_second = 60
	# Software drawing is slow. Only the captured frames are drawn.
	RenderingServer.render_loop_enabled = false
	pads = root.get_node("/root/Pads")
	pads.overscan = 0
	pads.simulate_connect(4, "DualSense Wireless Controller", "guid4")
	pads.join(4, 0)
	arena = MATCH.instantiate()
	arena.player_count = 2
	# No hats: a brim hides the arms this sheet is about.
	arena.outfits[0] = load(outfits[0])
	arena.outfits[1] = load(outfits[1])
	root.add_child(arena)
	await physics_frame
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	for i in 2:
		var at := Vector3(-3.5 + i * .86, 1.2, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.4, ActiveRagdollFighter.WORLD))
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = hit.position
	arena._spawn_pair()
	var a: ActiveRagdollFighter = arena.fighters[0]
	var b: ActiveRagdollFighter = arena.fighters[1]
	a.facing = 1
	b.facing = -1
	view = Camera3D.new()
	view.fov = 30
	root.add_child(view)
	arena.hud.hide()
	for i in 40:
		await physics_frame
	pads.simulate_button(4, JOY_BUTTON_RIGHT_SHOULDER, true)
	pads.simulate_button(4, JOY_BUTTON_RIGHT_SHOULDER, false)
	for i in 75:
		await physics_frame
	if a.carrying != b:
		printerr("[SAG] FAIL no hold")
		quit(1)
		return
	for shot: Array in HOLD:
		await _shoot(a, shot, 150.0, false)
	pads.simulate_motion(4, JOY_AXIS_RIGHT_X, 0)
	pads.simulate_motion(4, JOY_AXIS_RIGHT_Y, 0)
	a._drop()
	for part: RigidBody3D in b.bodies.values():
		part.global_position.x += 5
	for i in 60:
		await physics_frame
	if not is_instance_valid(a):
		printerr("[SAG] FAIL the match reset")
		quit(1)
		return
	for shot: Array in POSE:
		await _shoot(a, shot, 196.0, true)
	quit()


# px_per_m is the scale of the reference frame at 720 lines.
func _shoot(a: ActiveRagdollFighter, shot: Array, px_per_m: float, posing: bool) -> void:
	for axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		pads.simulate_motion(4, axis, 1.0 if posing else 0.0)
	for k in 2:
		var stick: Vector2 = shot[2 + k]
		pads.simulate_motion(4, k * 2, stick.x)
		pads.simulate_motion(4, k * 2 + 1, -stick.y)
	for i in int(shot[1]):
		await physics_frame
		if posing and trace and i % 4 == 0:
			_arms(a, "%s t%d" % [shot[0], i])
	var belt := a.pelvis.global_position
	var foot := Vector3(belt.x, a._ground_y, belt.z)
	view.global_position = foot + Vector3(0, .9, 360.0 / px_per_m / tan(deg_to_rad(15)))
	view.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, shot[0]], .92)
	RenderingServer.render_loop_enabled = false
	var at := Vector2(640, 360 + .9 * px_per_m)
	var load := Vector2.ZERO
	if is_instance_valid(a.carrying):
		var c := (a.carrying.bodies.Head.global_position + a.carrying.pelvis.global_position) * .5 - belt
		load = Vector2(c.x, c.y) / a.H
	if posing:
		_arms(a, shot[0])
	print("[SAG] %s foot=%.0f,%.0f belt_H=%.3f load_H=%.2f,%.2f" % [shot[0], at.x, at.y, (belt.y - foot.y) / a.H, load.x, load.y])


# Arm angles against their goals, and the palm from the shoulder.
func _arms(a: ActiveRagdollFighter, label: String) -> void:
	for arm: int in [3, 7]:
		var palm: Vector3 = a._parts[arm + 1].to_global(Vector3.DOWN * 21 * a.PX) - a._shoulder(arm)
		print("[ARM] %s %s upper %.0f/%.0f fore %.0f/%.0f palm %.2f m at %.0f deg" % [label, "RL"[int(arm == 7)],
				a._parts[arm].rotation_degrees.z, rad_to_deg(a._last_angles[arm]), a._parts[arm + 1].rotation_degrees.z,
				rad_to_deg(a._last_angles[arm + 1]), palm.length(), rad_to_deg(atan2(palm.y, palm.x))])
