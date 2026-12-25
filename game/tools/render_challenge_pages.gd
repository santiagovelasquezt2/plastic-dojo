extends SceneTree
## Stills of the Survival result pages, to set beside 4FBm7_KmQbI 531-535 and
## 629-631 s. Usage: -- <directory> [none|bronze|gold]

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")

var out := "user://pages"
var args_only := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	if args.size() > 1:
		args_only = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(label: String, wait := 1.5) -> void:
	for i in ceili(60 * wait):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .92)


func _run() -> void:
	root.get_node("Pads").overscan = 0 # The film shows the whole frame.
	# Same scores as the film: 930 without a fist, 2463 for Bronze, then a Gold.
	for run: Array in [["none", 930], ["bronze", 2463], ["gold", 12500]]:
		if args_only != "" and run[0] != args_only:
			continue
		var solo := SOLO.instantiate()
		solo.save_path = ""
		root.add_child(solo)
		solo.start_challenge(1)
		for i in 30:
			await physics_frame
		solo._award(run[1])
		if run[1] > 930:
			await _shot(run[0] + "_card", .8)
		solo.arena.player.health = 0
		await _shot(run[0] + "_results")
		var hud = solo.arena.hud
		hud.page = hud.Page.STATISTICS
		await _shot(run[0] + "_statistics")
		hud.page = hud.Page.AGAIN
		await _shot(run[0] + "_again", .4)
		solo.free()
		await process_frame
	quit()
