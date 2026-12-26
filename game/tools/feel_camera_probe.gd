extends SceneTree
## Log the live ArenaCamera through bot matches so its statistics can be
## compared with feel_camera_measure.py traces of the console footage.
## Usage: play.sh --headless --fixed-fps 60 --script res://tools/feel_camera_probe.gd -- OUT.json [seconds]
const MATCH := preload("res://scenes/matches/glade_match.tscn")

var rows := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else OS.get_temp_dir().path_join("feel_camera_probe.json")
	var seconds := int(args[1]) if args.size() > 1 else 40
	Engine.physics_ticks_per_second = 60
	await physics_frame
	var result := {}
	for setup in [["glade", 2, 3], ["glade", 2, 11], ["village", 2, 5], ["glade", 4, 7]]:
		result["%s_%dp_%d" % setup] = await _match(setup[0], setup[1], setup[2], seconds)
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	print("[PROBE] wrote ", out)
	quit()


func _match(stage: String, count: int, bot_seed: int, seconds: int) -> Array:
	var arena := MATCH.instantiate()
	if stage != "glade":
		arena.select_stage(load("res://scenes/stages/%s.tscn" % stage))
	arena.player_count = count
	arena.mode_name = "Deathmatch"
	arena.seconds = seconds + 5
	arena.bot_seed = bot_seed
	var seats := []
	var levels := []
	for i in count:
		seats.append(i)
		levels.append(3)
	arena.bot_seats.assign(seats)
	arena.bot_difficulty.assign(levels)
	root.add_child(arena)
	var camera: Camera3D = arena.camera
	var size := root.get_visible_rect().size
	var trace := []
	for tick in 60 * seconds:
		await physics_frame
		var low := Vector2.INF
		var high := -Vector2.INF
		var belts := []
		for fighter: ActiveRagdollFighter in arena.fighters:
			if fighter.health <= 0:
				continue
			for part: Node3D in [fighter.pelvis, fighter.bodies.Head]:
				var p := camera.unproject_position(part.global_position) / size
				low = low.min(p)
				high = high.max(p)
			belts.append([snappedf(fighter.pelvis.global_position.x, .001),
					snappedf(fighter.pelvis.global_position.y, .001), int(fighter.grounded), int(fighter.knocked_down)])
		var c := camera.global_position
		trace.append({"t": tick, "c": [snappedf(c.x, .0001), snappedf(c.y, .0001), snappedf(c.z, .0001)],
				"box": [snappedf(low.x, .0001), snappedf(1 - high.x, .0001), snappedf(low.y, .0001), snappedf(1 - high.y, .0001)],
				"f": belts})
	arena.free()
	await physics_frame
	return trace
