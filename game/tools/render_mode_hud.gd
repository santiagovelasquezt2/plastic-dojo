extends SceneTree
## One frame per mode at the moment of a reference reference frame, for the HUD checklist.
## --fixed-fps 60 --resolution 1280x720 -- <output directory> [shot ...]

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Menu := preload("res://scripts/ui/mode_level_select.gd")
## health %, chi, score and clock are read off the reference frame.
const VERSUS := {
	fish_goal = {mode = "Capture the Fish", stage = "Windmill", hp = [38, 38], chi = [1, .6], score = [0, 0], clock = 79},
	hill_versus = {mode = "King of the Hill", stage = "Lion Temple", hp = [100, 22], chi = [1, 1.4], score = [0, 17], clock = 68},
	dodgeball = {mode = "Dodgeball", stage = "Whale Restaurant", hp = [100, 36, 74, 100], chi = [1, 3, 5, 1], score = [350, 95, 160, 80], clock = 63},
	deathmatch = {mode = "Deathmatch", stage = "Glade", hp = [48, 37, 12, 5], chi = [4, 3.6, 5, 5], score = [17, 4, 7, 5], clock = 35},
}
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var words := OS.get_cmdline_user_args()
	out = words[0]
	DirAccess.make_dir_recursive_absolute(out)
	Engine.physics_ticks_per_second = 60
	root.get_node("Pads").overscan = 0 # the footage has no safe-area inset
	for shot: String in VERSUS:
		if words.size() == 1 or shot in words:
			await _versus(shot, VERSUS[shot])
	for shot in ["fish_challenge", "hill_challenge"]:
		if words.size() == 1 or shot in words:
			await _challenge(shot)
	quit()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _shot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), .92)
	print("[HUD] ", label)


func _shift(fighter: Node, to: Vector3) -> void:
	var by: Vector3 = to - fighter.pelvis.global_position
	for part: RigidBody3D in fighter.bodies.values():
		part.global_position += by
		part.linear_velocity = Vector3.ZERO


func _versus(label: String, want: Dictionary) -> void:
	var arena := MATCH.instantiate()
	arena.mode_name = want.mode
	arena.player_count = want.hp.size()
	arena.seconds = want.clock + 1
	if want.stage != "Glade":
		arena.select_stage(load(Menu.stage_path(want.stage)))
	root.add_child(arena)
	for i in want.hp.size():
		arena.fighters[i].health = want.hp[i]
		arena.fighters[i].chi = floori(want.chi[i])
		arena.mode.scores[i] = want.score[i]
	await _ticks(70)
	var mode = arena.mode
	if label == "fish_goal":
		mode.thrower = 1
		mode.previous = mode.basket.to_global(Vector3.UP * .2)
		mode.prop.global_position = mode.basket.to_global(Vector3.DOWN * .2)
		mode.in_flight(1.0 / 60)
		await _ticks(1)
		for i in 4:
			await _ticks(2)
			await _shot("%s_roll%d" % [label, i])
		await _ticks(12)
	elif label == "hill_versus":
		_shift(arena.fighters[1], mode.zone.global_position + Vector3(.7, .85, 0))
		await _ticks(110)
	await _shot(label)
	arena.free()
	await process_frame


func _challenge(label: String) -> void:
	var solo = SOLO.instantiate()
	solo.save_path = ""
	root.add_child(solo)
	await process_frame
	solo.start_challenge(3 if label == "fish_challenge" else 5)
	var arena = solo.arena
	if label == "fish_challenge":
		await _ticks(90)
		await _shot(label)
		solo._award(500)
		arena.hud.call_score()
		await _ticks(20)
		await _shot(label + "_goal")
	else:
		_shift(arena.player, arena.mode.zone.global_position + Vector3(.5, .85, 0))
		await _ticks(100)
		for i in 5:
			await _ticks(11)
			await _shot("%s_%d" % [label, i])
	solo.free()
	await process_frame
