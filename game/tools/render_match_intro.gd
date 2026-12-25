extends SceneTree
## Stills of the introductions at the reference moments of 4Rph (Glade) and cOZ
## (Windmill). --fixed-fps 60 --resolution 1280x720 -- <output directory> <stage>

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
const TIMES := [1.0, 2.0, 3.0, 5.0, 5.9, 7.2, 9.0, 9.8, 11.0, 11.7]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var words := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(words[0])
	Engine.physics_ticks_per_second = 60
	root.get_node("Pads").overscan = 0
	var arena := MATCH.instantiate()
	if words[1] != "Glade":
		arena.select_stage(load(Menu.stage_path(words[1])))
	arena.player_count = 4
	arena.bot_seats.assign([1, 2, 3])
	arena.seconds = 60 if words[1] == "Glade" else 180
	arena.introduce = true
	# The clips are filmed with a pad, so the hint must show one.
	var pads := root.get_node("Pads")
	pads.simulate_connect(0, "DualSense Wireless Controller", "030000004c050000e60c000011810000", 0x054c, 0x0ce6, "unit-0")
	pads.join(0, 0)
	root.add_child(arena)
	var tick := 0
	for time: float in TIMES:
		# Drawing only the last few frames before a shot saves most of the time.
		while tick < roundi(time * 60):
			RenderingServer.render_loop_enabled = tick > roundi(time * 60) - 4
			await physics_frame
			tick += 1
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(words[0].path_join("%s_%04.1f.jpg" % [words[1], time]), .92)
	quit()
