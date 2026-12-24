extends SceneTree
## Play a pad script on a simulated DualSense and log the body per tick:
## --script file.json --out dir
## {"prop": "clay_pot", "at": [-.75, .2], "facing": 1, "ticks": 80, "shots": [0, 9],
##  "pad": [[tick, "button", id, 1], [tick, "axis", id, value]]}
const MATCH := preload("res://scenes/matches/glade_match.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _option(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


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
	for tick in 60:
		await physics_frame
	var who: ActiveRagdollFighter = arena.fighters[0]
	var prop: WeaponProp = null
	if play.has("prop"):
		prop = load("res://scenes/props/%s.tscn" % play.prop).instantiate()
		arena.add_child(prop)
		prop.global_position = who.pelvis.global_position + Vector3(play.at[0], play.at[1], 0)
		for tick in 20:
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
		await physics_frame
		var hip := who.pelvis.global_position
		var spot: Vector2 = arena.camera.unproject_position(hip)
		var trunk: Vector3 = who.bodies.Head.global_position - hip
		var hand := func(part: String) -> Vector3: return who.bodies[part].global_position - hip
		var held := prop != null and prop.holder == who
		var load_at := prop.global_position - hip if prop else Vector3.ZERO
		print("[PAD] %d %s held=%d hip=%.2f lean=%.0f armL=%.2f,%.2f armR=%.2f,%.2f load=%.2f,%.2f px=%.0f,%.0f,%.1f" % [
			i, who.action, int(held), hip.y, rad_to_deg(atan2(trunk.x, trunk.y)),
			hand.call("LowerArmL").x, hand.call("LowerArmL").y, hand.call("LowerArmR").x, hand.call("LowerArmR").y,
			load_at.x, load_at.y, spot.x, spot.y, arena.camera.unproject_position(hip + Vector3.UP).distance_to(spot)])
		if shots.any(func(shot: float) -> bool: return int(shot) == i):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/ours_%03d.jpg" % [out, i], .95)
	quit()
