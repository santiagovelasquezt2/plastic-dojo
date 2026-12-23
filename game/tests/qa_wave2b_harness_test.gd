extends "res://tools/record_replay_qa.gd"
## ./play.sh --headless --fixed-fps 60 --script res://tests/qa_wave2b_harness_test.gd
## Repeat with 120. Append -- --all for full-length coverage of every cut.

# Stop the short runs after the last expected *confirmed* cue.
const SMOKE := {65: 80, 45: 65, 47: 158, 40: 115, 53: 111, 70: 121, 60: 80, 63: 80}
const EXPECT := {
	38: ["block", "punch", "heavy_punch", "hit"],
	39: ["jump", "grab", "throw"],
	40: ["grab", "jump", "throw", "shatter"],
	41: ["pickup", "swing", "weapon_hit"],
	42: ["punch", "heavy_punch", "down"],
	43: ["kick", "heavy_kick", "down", "rise"],
	44: ["ball_pickup", "jump", "ball_throw"],
	45: ["punch", "kick"],
	46: ["kick", "block"],
	47: ["grab", "lift", "jump", "throw"],
	48: ["jump", "air_dive"],
	49: ["pickup", "drop"],
	50: ["lightning_ball", "down", "rise", "jump"],
	51: ["heavy_punch", "down", "rise"],
	52: ["heavy_kick", "ko"],
	53: ["pickup", "throw", "shatter"],
	54: ["jump", "air_kick", "kick"],
	55: ["punch", "kick"],
	56: ["jump", "air_kick"],
	57: ["grab", "lift", "throw"],
	58: ["heavy_punch", "down"],
	59: ["chi_charge", "slam", "down"],
	60: ["meditate", "chi_pulse", "jump"],
	61: ["punch", "kick", "ko"],
	62: ["hill", "kick", "punch"],
	63: ["hill", "grab", "throw"],
	64: ["hill", "jump", "kick"],
	65: ["punch", "kick"],
	66: ["kick", "ko", "pickup"],
	67: ["punch", "kick", "down"],
	68: ["ball_pickup", "ball_throw"],
	69: ["jump", "ball_pickup", "ball_throw", "redirect"],
	70: ["ball_pickup", "ball_throw", "ko"],
	71: ["ball_throw", "ko"],
	72: ["ball_throw", "redirect"],
	73: ["jump", "ball_throw"],
	74: ["ball_throw", "ko", "down"],
	75: ["ball_throw", "wall_bounce"],
}
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[W2B] FAIL ", shot, " ", label)


func _setup() -> void:
	await process_frame
	var hz := roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	if not _load_catalog() or catalog.size() != 38:
		printerr("[W2B] FAIL expected exactly 38 Wave 2B shot names")
		quit(1)
		return
	for id in range(38, 76):
		var key = catalog.find_key(id)
		_check(key != null and key != "" and EXPECT.has(id), "missing qa_%03d" % id)
		var setup: Array = SETUPS[id]
		_check(references[id].events == EXPECT[id], "catalog cues qa_%03d" % id)
		_check(ResourceLoader.exists("res://scenes/stages/%s.tscn" % setup[0]), "stage qa_%03d" % id)
		_check(setup[1].size() in [2, 4], "roster qa_%03d" % id)
	_check(not _start_shot("invalid_shot"), "accepted an unknown name")
	var full := "--all" in OS.get_cmdline_user_args()
	var runs := 0
	await physics_frame
	for name in catalog:
		var id: int = catalog[name]
		if not full and not SMOKE.has(id):
			continue
		var started := _start_shot(name)
		_check(started, "start")
		if started:
			_check(arena.fighters.size() == SETUPS[id][1].size(), "fighter count")
			_check(arena.stage.scene_file_path == "res://scenes/stages/%s.tscn" % SETUPS[id][0], "stage")
			if id == 65:
				_check(arena.fighters.size() == 4 and arena.mode_name == "Deathmatch", "4P match")
			var frames: int = 180 if full else SMOKE[id]
			for i in frames * (hz / 60):
				_drive()
				await physics_frame
			_check(tick == frames * (hz / 60), "incomplete timeline")
			for cue in EXPECT[id]:
				_check(observed.has(cue), "missing " + cue)
			for fighter in arena.fighters:
				_check(fighter.pelvis.global_position.is_finite(), "non-finite pelvis")
			runs += 1
		if is_instance_valid(arena):
			arena.free()
		await physics_frame
	_check(runs == (38 if full else SMOKE.size()), "incomplete suite")
	print("[W2B] %s %d Hz resolved=%d ran=%d checks=%d failures=%d" % [
			"FAIL" if failures else "PASS", hz, catalog.size(), runs, checks, failures])
	quit(int(failures > 0))
