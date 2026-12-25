extends RefCounted
## Reference console stage x mode availability (GAP-275). A faded pair cannot be
## confirmed in Level Select and random stage selection never picks it.
## Source: multiplayer Level screen capture cOZJkHw1MEw 00:19-00:28, as
## recorded in docs/BACKLOG.md.
##
## Every id argument accepts a canonical id, a menu label ("Whale Restaurant"),
## a stage node name (&"WhaleRestaurant") or an alias, in any case. Every id
## returned is canonical. An unknown id supports nothing.

## Menu order.
const STAGES: Array[String] = ["whale_restaurant", "lion_temple", "glade", "staring_forest",
		"village", "city_park", "windmill", "ninja_hideout"]
## Menu order.
const MODES: Array[String] = ["deathmatch", "king_of_the_hill", "capture_the_fish", "dodgeball"]

## The faded modes of each stage. All other pairs are playable.
const FADED := {
	"whale_restaurant": [],
	"lion_temple": [],
	"glade": ["capture_the_fish"],
	"staring_forest": [],
	"village": ["king_of_the_hill"],
	"city_park": ["capture_the_fish", "dodgeball"],
	"windmill": [],
	"ninja_hideout": ["dodgeball"],
}

# Keys are in _key() form. Canonical ids, labels and node names need no entry.
const STAGE_ALIASES := {
	"whale": "whale_restaurant", "temple": "lion_temple", "forest": "staring_forest",
	"park": "city_park", "ninja": "ninja_hideout", "hideout": "ninja_hideout",
}
const MODE_ALIASES := {
	"dm": "deathmatch", "koth": "king_of_the_hill", "koh": "king_of_the_hill",
	"ctf": "capture_the_fish",
}


## Returns "" for an unknown stage.
static func canonical_stage_id(raw: String) -> String:
	return _canonical(raw, STAGES, STAGE_ALIASES)


## Returns "" for an unknown mode.
static func canonical_mode_id(raw: String) -> String:
	return _canonical(raw, MODES, MODE_ALIASES)


static func is_supported(stage_id: String, mode_id: String) -> bool:
	var stage := canonical_stage_id(stage_id)
	var mode := canonical_mode_id(mode_id)
	return stage != "" and mode != "" and mode not in FADED[stage]


static func get_stages_for_mode(mode_id: String) -> Array[String]:
	return STAGES.filter(func(stage: String) -> bool: return is_supported(stage, mode_id))


static func get_modes_for_stage(stage_id: String) -> Array[String]:
	return MODES.filter(func(mode: String) -> bool: return is_supported(stage_id, mode))


## The stages to draw faded: the complement of get_stages_for_mode().
static func get_faded_stages_for_mode(mode_id: String) -> Array[String]:
	return STAGES.filter(func(stage: String) -> bool: return not is_supported(stage, mode_id))


## Uniform over the playable stages. Returns "" for an unknown mode, and then
## does not advance rng.
static func pick_random_stage(mode_id: String, rng: RandomNumberGenerator) -> String:
	var playable := get_stages_for_mode(mode_id)
	if playable.is_empty():
		return ""
	return playable[rng.randi_range(0, playable.size() - 1)]


static func _key(raw: String) -> String:
	return raw.to_lower().replace(" ", "").replace("_", "").replace("-", "")


static func _canonical(raw: String, ids: Array[String], aliases: Dictionary) -> String:
	var key := _key(raw)
	for id in ids:
		if _key(id) == key:
			return id
	return aliases.get(key, "")
