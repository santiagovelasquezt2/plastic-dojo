extends SceneTree
## Grab, lift, hold and throw through a simulated DualSense, frozen at the ticks of
## reference takes G and H (research/physics/fighter_grab_throw/study.md).
## Usage: --fixed-fps 60 --script res://tools/render_grab_throw.gd -- --out=/abs/dir [--dry]
const MATCH := preload("res://scenes/matches/glade_match.tscn")
# name, ticks after the latch (G 5387, 59.94 fps)
const GRAB := {0: "grab_latch", 8: "grab_drop", 17: "grab_lift", 35: "grab_hold"}
# ticks before the load is clear of the hands (H 10307, 60 fps)
const THROW := {-19: "throw_step", -7: "throw_low", -1: "throw_overlap", 7: "throw_flight"}
var out := "/tmp"
var dry := false  # numbers only, no pictures
var arena: Node
var pads: Node
var view: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _press(button: JoyButton) -> void:
	pads.simulate_button(4, button, true)
	pads.simulate_button(4, button, false)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		dry = dry or arg == "--dry"
	Engine.physics_ticks_per_second = 60
	RenderingServer.render_loop_enabled = false
	pads = root.get_node("/root/Pads")
	pads.overscan = 0
	# Two passes: the first finds the release tick, the second draws around it.
	var release := await _take(-1)
	if release < 0:
		printerr("[SAG] FAIL no latch or release")
		quit(1)
		return
	if not dry:
		await _take(release)
	quit()


## One grab and one level throw. Returns ticks from the throw press to release.
func _take(known: int) -> int:
	if arena:
		arena.queue_free()
		await process_frame
	else:
		pads.simulate_connect(4, "DualSense Wireless Controller", "guid4")
		pads.join(4, 0)
	arena = MATCH.instantiate()
	arena.player_count = 2
	arena.outfits[0] = load("res://scenes/characters/fighter_p3.tscn")
	arena.outfits[1] = load("res://scenes/characters/fighter_p4.tscn")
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
	arena.hud.hide()
	view = Camera3D.new()
	view.fov = 30
	arena.add_child(view)
	for i in 40:
		await physics_frame
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	var wait := 0
	while a.carrying != b and wait < 60:
		await physics_frame
		wait += 1
	if a.carrying != b:
		return -1
	print("[SAG] latch %d ticks after the press" % wait)
	for t in 70:
		if GRAB.has(t):
			await _shoot(a, b, GRAB[t], 141.18, known >= 0)
		await physics_frame
	pads.simulate_motion(4, JOY_AXIS_LEFT_X, 1.0)
	_press(JOY_BUTTON_X)
	var release := -1
	for t in 80:
		if known >= 0 and THROW.has(t - known):
			await _shoot(a, b, THROW[t - known], 157.65, true)
		elif known >= 0 and t == 0 and known < 19:
			await _shoot(a, b, "throw_step", 157.65, true)
		if release < 0 and a.carrying != b:
			release = t
			var v := (b.bodies.Head.linear_velocity + b.pelvis.linear_velocity) * .5
			print("[SAG] release %d ticks after the press, %.2f m/s at %.1f deg" % [t, v.length(), rad_to_deg(atan2(v.y, v.x))])
		await physics_frame
	pads.simulate_motion(4, JOY_AXIS_LEFT_X, 0)
	return release


func _shoot(a: ActiveRagdollFighter, b: ActiveRagdollFighter, label: String, px_per_m: float, draw: bool) -> void:
	var belt := a.pelvis.global_position
	var foot := Vector3(belt.x, a._ground_y, belt.z)
	var c := (b.bodies.Head.global_position + b.pelvis.global_position) * .5 - belt
	var line := "[SAG] %s foot=640,%.0f belt=%.2f m load=%.2f,%.2f m" % [label, 360 + .9 * px_per_m, belt.y - foot.y, c.x, c.y]
	for arm: int in [3, 7]:
		var palm: Vector3 = a._parts[arm + 1].to_global(Vector3.DOWN * 21 * a.PX) - a._shoulder(arm)
		line += " %s palm %.2f m %.0f deg" % ["RL"[int(arm == 7)], palm.length(), rad_to_deg(atan2(palm.y, palm.x))]
	print(line)
	if dry or not draw:
		return
	# Freeze the match, so drawing costs no ticks.
	paused = true
	view.global_position = foot + Vector3(0, .9, 360.0 / px_per_m / tan(deg_to_rad(15)))
	view.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, label], .92)
	RenderingServer.render_loop_enabled = false
	paused = false
