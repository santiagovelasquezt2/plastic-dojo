extends SceneTree
## Play a pad script on a simulated DualSense and log the body per tick:
## --script file.json --out dir
## {"prop": "clay_pot", "at": [-.75, .2], "facing": 1, "ticks": 80, "shots": [0, 9],
##  "pad": [[tick, "button", id, 1], [tick, "axis", id, value]]}
## "held": true starts with the prop in the hands. "from": x moves the start.
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _option(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## Distance between the two wrists, metres.
func _hand_gap(who: ActiveRagdollFighter) -> float:
	var wrists: Array[Vector3] = []
	for part in ["LowerArmL", "LowerArmR"]:
		wrists.append(who.bodies[part].to_global(Vector3(0, -31.75 * ActiveRagdollFighter.PX, 0)))
	return wrists[0].distance_to(wrists[1])


func _run() -> void:
	var play: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_option("--script", "")))
	var out := _option("--out", "/tmp")
	var pads := root.get_node("/root/Pads")
	# The project runs 120 Hz physics. Scripts and tracks are 60 Hz.
	Engine.physics_ticks_per_second = 60
	pads.overscan = 0
	root.size = Vector2i(1280, 720)
	pads.simulate_connect(4, "DualSense Wireless Controller", "guid4")
	pads.join(4, 0)
	var arena := MATCH.instantiate()
	arena.player_count = 2
	root.add_child(arena)
	RenderingServer.render_loop_enabled = false # Software drawing is slow. Draw kept ticks only.
	for tick in 60:
		await physics_frame
	var who: ActiveRagdollFighter = arena.fighters[0]
	if play.has("from"):
		var shift := Vector3(float(play.from) - who.pelvis.global_position.x, .1, 0)
		for body: RigidBody3D in who.bodies.values():
			body.global_position += shift
		who._idle_x = who.pelvis.global_position.x # Or the stance walks back to the spawn.
		for tick in 60:
			await physics_frame
	var prop: WeaponProp = null
	if play.has("prop"):
		prop = load("res://scenes/props/%s.tscn" % play.prop).instantiate()
		arena.add_child(prop)
		prop.global_position = who.pelvis.global_position + Vector3(play.at[0], play.at[1], 0)
		if play.get("held", false) and not prop.pickup(who):
			printerr("[PAD] FAIL no grip")
			quit(1)
			return
		for tick in 40 if play.get("held", false) else 20:
			await physics_frame
	var shots: Array = play.get("shots", [])
	for i in int(play.ticks):
		for cue: Array in play.pad:
			if int(cue[0]) != i:
				continue
			if cue[1] == "button":
				pads.simulate_button(4, int(cue[2]), bool(cue[3]))
			else:
				pads.simulate_motion(4, int(cue[2]), float(cue[3]))
		RenderingServer.render_loop_enabled = shots.any(func(shot: float) -> bool: return int(shot) == i)
		await physics_frame
		var hip := who.pelvis.global_position
		var spot: Vector2 = arena.camera.unproject_position(hip)
		var trunk: Vector3 = who.bodies.Head.global_position - hip
		var hand := func(part: String) -> Vector3: return who.bodies[part].global_position - hip
		var held := prop != null and prop.holder == who
		var load_at := prop.global_position - hip if prop else Vector3.ZERO
		print("[PAD] %d %s held=%d hip=%.2f lean=%.0f armL=%.2f,%.2f armR=%.2f,%.2f load=%.2f,%.2f roll=%.1f gap=%.2f x=%.2f vx=%.2f air=%d px=%.0f,%.0f,%.1f" % [
			i, who.action, int(held), hip.y, rad_to_deg(atan2(trunk.x, trunk.y)),
			hand.call("LowerArmL").x, hand.call("LowerArmL").y, hand.call("LowerArmR").x, hand.call("LowerArmR").y,
			load_at.x, load_at.y, rad_to_deg(prop.rotation.z) if prop else 0.0, _hand_gap(who), hip.x, who.pelvis.linear_velocity.x, int(not who.grounded), spot.x, spot.y, arena.camera.unproject_position(hip + Vector3.UP).distance_to(spot)])
		if shots.any(func(shot: float) -> bool: return int(shot) == i):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/ours_%03d.jpg" % [out, i], .95)
	quit()
