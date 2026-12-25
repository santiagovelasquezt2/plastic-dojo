extends SceneTree
## Reference stage x mode availability (GAP-275): all 32 pairs, random selection
## and id normalisation.
const Matrix := preload("res://scripts/modes/stage_mode_matrix.gd")

const MODES: Array[String] = ["deathmatch", "king_of_the_hill", "capture_the_fish", "dodgeball"]
# Written out pair by pair, independently of the implementation's table.
# Columns follow MODES. Rows are in menu order.
const EXPECTED := {
	"whale_restaurant": [true, true, true, true],
	"lion_temple": [true, true, true, true],
	"glade": [true, true, false, true],
	"staring_forest": [true, true, true, true],
	"village": [true, false, true, true],
	"city_park": [true, true, false, false],
	"windmill": [true, true, true, true],
	"ninja_hideout": [true, true, true, false],
}
const STAGE_SPELLINGS := {
	"whale_restaurant": ["Whale Restaurant", "WhaleRestaurant", "WHALE_RESTAURANT", "whale-restaurant", "Whale"],
	"lion_temple": ["Lion Temple", "LionTemple", "LION_TEMPLE", " lion temple ", "temple"],
	"glade": ["Glade", "GLADE", "gLaDe"],
	"staring_forest": ["Staring Forest", "StaringForest", "STARING_FOREST", "Forest"],
	"village": ["Village", "VILLAGE"],
	"city_park": ["City Park", "CityPark", "CITY_PARK", "park"],
	"windmill": ["Windmill", "WindMill", "WINDMILL", "Wind Mill"],
	"ninja_hideout": ["Ninja Hideout", "NinjaHideout", "NINJA_HIDEOUT", "Ninja", "hideout"],
}
const MODE_SPELLINGS := {
	"deathmatch": ["Deathmatch", "DEATHMATCH", "Death Match", "DM"],
	"king_of_the_hill": ["King of the Hill", "KING_OF_THE_HILL", "KingOfTheHill", "KOTH", "koh"],
	"capture_the_fish": ["Capture the Fish", "CAPTURE_THE_FISH", "CaptureTheFish", "CTF"],
	"dodgeball": ["Dodgeball", "DODGEBALL", "Dodge Ball", "dodge-ball"],
}
const UNKNOWN := ["", " ", "arena", "test_level", "glade2", "tutorial"]

var hz := 60
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[STAGE_MODE_MATRIX] FAIL %d Hz %s" % [hz, msg])


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = hz
	_pairs()
	_lists()
	_names()
	_menu_agreement()
	_random()
	# The rules are stateless: physics ticks at this rate must not change them.
	for _i in 3:
		await physics_frame
	_pairs()
	print("[STAGE_MODE_MATRIX] %s %d Hz assertions=%d failures=%d" % [
		"PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(1 if failures else 0)


func _pairs() -> void:
	var pairs := 0
	for stage: String in EXPECTED:
		for i in MODES.size():
			pairs += 1
			_check(Matrix.is_supported(stage, MODES[i]) == EXPECTED[stage][i],
					"pair %s x %s" % [stage, MODES[i]])
	_check(pairs == 32, "pair count")


func _lists() -> void:
	_check(Matrix.STAGES == Array(EXPECTED.keys(), TYPE_STRING, &"", null), "stage ids in menu order")
	_check(Matrix.MODES == MODES, "mode ids in menu order")
	_check(Matrix.get_stages_for_mode("deathmatch") == Matrix.STAGES, "Deathmatch on all 8")
	_check(Matrix.get_faded_stages_for_mode("deathmatch").is_empty(), "Deathmatch fades none")
	var faded := {
		"king_of_the_hill": ["village"],
		"capture_the_fish": ["glade", "city_park"],
		"dodgeball": ["city_park", "ninja_hideout"],
	}
	for i in MODES.size():
		var mode := MODES[i]
		var on: Array = EXPECTED.keys().filter(func(s: String) -> bool: return EXPECTED[s][i])
		var off: Array = faded.get(mode, [])
		_check(Array(Matrix.get_stages_for_mode(mode)) == on, "stages for " + mode)
		_check(Array(Matrix.get_faded_stages_for_mode(mode)) == off, "faded stages for " + mode)
	for stage: String in EXPECTED:
		var on: Array = MODES.filter(func(m: String) -> bool: return EXPECTED[stage][MODES.find(m)])
		_check(Array(Matrix.get_modes_for_stage(stage)) == on, "modes for " + stage)
	# A caller cannot corrupt the rules through a returned list.
	Matrix.get_stages_for_mode("deathmatch").clear()
	Matrix.get_modes_for_stage("glade").clear()
	_check(Matrix.get_stages_for_mode("deathmatch").size() == 8
			and Matrix.get_modes_for_stage("glade").size() == 3, "returned lists are copies")


func _names() -> void:
	for stage: String in STAGE_SPELLINGS:
		for raw: String in STAGE_SPELLINGS[stage] + [stage]:
			_check(Matrix.canonical_stage_id(raw) == stage, "stage spelling '%s'" % raw)
			for i in MODES.size():
				_check(Matrix.is_supported(raw, MODES[i]) == EXPECTED[stage][i],
						"spelled pair %s x %s" % [raw, MODES[i]])
			_check(Matrix.get_modes_for_stage(raw) == Matrix.get_modes_for_stage(stage), "modes for " + raw)
	for mode: String in MODE_SPELLINGS:
		for raw: String in MODE_SPELLINGS[mode] + [mode]:
			_check(Matrix.canonical_mode_id(raw) == mode, "mode spelling '%s'" % raw)
			_check(Matrix.get_stages_for_mode(raw) == Matrix.get_stages_for_mode(mode), "stages for " + raw)
			_check(Matrix.get_faded_stages_for_mode(raw) == Matrix.get_faded_stages_for_mode(mode),
					"faded for " + raw)
	_check(Matrix.canonical_stage_id(&"StaringForest") == "staring_forest", "StringName node name")
	for raw: String in UNKNOWN:
		_check(Matrix.canonical_stage_id(raw) == "", "unknown stage '%s'" % raw)
		_check(Matrix.canonical_mode_id(raw) == "", "unknown mode '%s'" % raw)
		_check(not Matrix.is_supported(raw, "deathmatch"), "unknown stage is faded")
		_check(not Matrix.is_supported("glade", raw), "unknown mode is faded")
		_check(Matrix.get_modes_for_stage(raw).is_empty(), "unknown stage has no modes")
		_check(Matrix.get_stages_for_mode(raw).is_empty(), "unknown mode has no stages")
		_check(Matrix.get_faded_stages_for_mode(raw) == Matrix.STAGES, "unknown mode fades all")


## Level Select asks the matrix, in its own index order.
func _menu_agreement() -> void:
	var menu: GDScript = load("res://scripts/ui/mode_level_select.gd")
	var card: Control = menu.new()
	for stage in menu.STAGES.size():
		_check(Matrix.canonical_stage_id(menu.STAGES[stage]) == Matrix.STAGES[stage], "menu stage order")
		for mode in menu.MODES.size():
			_check(Matrix.canonical_mode_id(menu.MODES[mode]) == Matrix.MODES[mode], "menu mode order")
			_check(card.is_mode_available(stage, mode) == EXPECTED[Matrix.STAGES[stage]][mode],
					"menu agrees on %s x %s" % [menu.STAGES[stage], menu.MODES[mode]])
	card.free()


func _random() -> void:
	var rng := RandomNumberGenerator.new()
	for i in MODES.size():
		var mode := MODES[i]
		rng.seed = 275 + i
		var counts := {}
		for _draw in 8000:
			var stage := Matrix.pick_random_stage(mode, rng)
			counts[stage] = counts.get(stage, 0) + 1
		var playable := Matrix.get_stages_for_mode(mode)
		for stage: String in counts:
			_check(EXPECTED.has(stage) and EXPECTED[stage][i], "random %s gave faded '%s'" % [mode, stage])
		var fair := 8000.0 / playable.size()
		for stage in playable:
			_check(absf(counts.get(stage, 0) - fair) < fair * .15, "random %s uniform on %s" % [mode, stage])
		var other := RandomNumberGenerator.new()
		rng.seed = 99
		other.seed = 99
		for _draw in 50:
			_check(Matrix.pick_random_stage(mode, rng)
					== Matrix.pick_random_stage(MODE_SPELLINGS[mode][0], other), "seeded replay " + mode)
	var state := rng.state
	_check(Matrix.pick_random_stage("tutorial", rng) == "" and rng.state == state, "unknown mode pick")
