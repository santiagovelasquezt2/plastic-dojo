extends RefCounted
## Objective geometry for the eight reference stages (GAP-278).
##
## Units: stage-local fighter heights, +Y up, Z = 0 is the fighting plane.
## Match world position = value * H. This is the unit of the mode GOALS and
## DECKS tables. Staring Forest is authored in metres and resets its scale, so
## its values here are its node coordinates divided by H.
##
## Each stage has:
##   fish_spawn, dodgeball_spawn: Vector3
##   baskets: {position (rim centre), team (-1 = shared), slot,
##             height_clearance (drop from the rim to the walkable surface
##             below it, or to the y = 0 lane over an open drop),
##             tilt (rotation.z of the rim, PI / 2 = side goal)}
##   koth_hills: {center (on the deck surface), half_extents (x = half strip,
##                y = hip tolerance, z = deck half depth), tilt (deck slope),
##                elevated_platform_name (collision node that carries it)}
##   reference: {fish, hill, dodgeball}: false where reference dims the mode. Those
##   stages still carry usable geometry, so no caller needs a default.
##
## Reference sources: research/09c-content-completeness.md (stage table) and
## research/spec/stages_all.md (plate measurements). "Inferred" marks a
## position that no capture shows.

const H := 1.70
## Opening radius of goal_basket.gd (1.1 m).
const BASKET_RADIUS := 1.1 / H
## king_of_the_hill_mode.gd accepts the hips within 0.25 m of standing height.
const HILL_TOLERANCE := 0.25 / H

const STAGES := {
	# Dim CTF in reference. Hill on the high right branch. The basket keeps the
	# existing match placement above that branch.
	&"Glade": {
		"reference": {"fish": false, "hill": true, "dodgeball": true},
		"fish_spawn": Vector3(0, 0.65, 0),
		"baskets": [{"position": Vector3(1.46, 3.04, 0), "team": -1, "slot": 0,
			"height_clearance": 0.64, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(1.46, 2.40, 0),
			"half_extents": Vector3(1.01, HILL_TOLERANCE, 0.63),
			"tilt": 0.11829, "elevated_platform_name": &"UpperDeck"}],
		"dodgeball_spawn": Vector3(0, 0.65, 0),
	},
	# ItGUEhym2Q0: hill on the hanging beam. The CTF basket is Inferred: it
	# hangs over the left rock ledge, with the fish on the right ledge.
	&"StaringForest": {
		"reference": {"fish": true, "hill": true, "dodgeball": true},
		"fish_spawn": Vector3(5.6, 2.35, 0),
		"baskets": [{"position": Vector3(-6.1, 3.65, 0), "team": -1, "slot": 0,
			"height_clearance": 0.96, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(-0.378, 2.867, 0),
			"half_extents": Vector3(1.53, HILL_TOLERANCE, 0.36),
			"tilt": 0.0, "elevated_platform_name": &"Beam"}],
		"dodgeball_spawn": Vector3(0, 0.65, 0),
	},
	# 2jKRaqpi5BQ: side basket out of the right trunk. Hill is dim in reference.
	&"Village": {
		"reference": {"fish": true, "hill": false, "dodgeball": true},
		"fish_spawn": Vector3(0, 0.73, 0),
		"baskets": [{"position": Vector3(5.7, 2.7, 0), "team": -1, "slot": 0,
			"height_clearance": 2.42, "tilt": PI / 2}],
		"koth_hills": [{"center": Vector3(0, 0.08, 0),
			"half_extents": Vector3(1.5, HILL_TOLERANCE, 1.0),
			"tilt": 0.02, "elevated_platform_name": &"Floor"}],
		"dodgeball_spawn": Vector3(0, 0.73, 0),
	},
	# ML4cwbS-XUo: bowl high on the mill, in the sail sweep. The hill position
	# is from qGP-nHIt2RE (central shelf).
	&"Windmill": {
		"reference": {"fish": true, "hill": true, "dodgeball": true},
		"fish_spawn": Vector3(4.9, 4.0, 0),
		"baskets": [{"position": Vector3(-1.6, 4.2, 0), "team": -1, "slot": 0,
			"height_clearance": 0.69, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(-0.987, 3.49, 0),
			"half_extents": Vector3(1.39, HILL_TOLERANCE, 0.52),
			"tilt": -0.018, "elevated_platform_name": &"MillDeck"}],
		"dodgeball_spawn": Vector3(0, 0.5, 0),
	},
	# Low bowl at the far left of the dock. Hill on the balcony over the wheel.
	# Fish on the upper right slats (W1).
	&"WhaleRestaurant": {
		"reference": {"fish": true, "hill": true, "dodgeball": true},
		"fish_spawn": Vector3(4.6, 4.95, 0),
		"baskets": [{"position": Vector3(-183.0 / 38, 21.0 / 38, 0), "team": -1, "slot": 0,
			"height_clearance": 0.553, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(1.0 / 38, 100.0 / 38, 0),
			"half_extents": Vector3(1.63, HILL_TOLERANCE, 0.36),
			"tilt": 0.0, "elevated_platform_name": &"Balcony"}],
		"dodgeball_spawn": Vector3(0, 0.65, 0),
	},
	# Side basket high on the right, fish below it. Hill on the stone bridge.
	# The ball starts on the bridge, clear of the pendulum (Inferred).
	&"LionTemple": {
		"reference": {"fish": true, "hill": true, "dodgeball": true},
		"fish_spawn": Vector3(4.2, 0.6, 0),
		"baskets": [{"position": Vector3(5.1, 4.6, 0), "team": -1, "slot": 0,
			"height_clearance": 4.6, "tilt": PI / 2}],
		"koth_hills": [{"center": Vector3(0, 155.0 / 46.25, 0),
			"half_extents": Vector3(88.0 / 46.25, HILL_TOLERANCE, 0.65),
			"tilt": 0.0, "elevated_platform_name": &"Bridge"}],
		"dodgeball_spawn": Vector3(0, 3.85, 0),
	},
	# 15XpiA3d4AU: net out over the left abyss, fish by the right tower.
	# qrnCbBZ-pWc t=1830: hill on the left end of the upper right balcony.
	# Dodgeball is dim in reference.
	&"NinjaHideout": {
		"reference": {"fish": true, "hill": true, "dodgeball": false},
		"fish_spawn": Vector3(3.8, 3.1, 0),
		"baskets": [{"position": Vector3(-6.3, 3.1, 0), "team": -1, "slot": 0,
			"height_clearance": 3.1, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(2.147, 180.0 / 34, 0),
			"half_extents": Vector3(1.23, HILL_TOLERANCE, 0.45),
			"tilt": 0.0, "elevated_platform_name": &"UpperRight"}],
		"dodgeball_spawn": Vector3(0, 0.65, 0),
	},
	# Hill is the lit central lane, between the two benches. CTF and Dodgeball
	# are dim in reference. That basket is Inferred, over the left house roof.
	&"CityPark": {
		"reference": {"fish": false, "hill": true, "dodgeball": false},
		"fish_spawn": Vector3(0, 0.65, 0),
		"baskets": [{"position": Vector3(-4.7, 4.0, 0), "team": -1, "slot": 0,
			"height_clearance": 1.51, "tilt": 0.0}],
		"koth_hills": [{"center": Vector3(-0.492, 0, 0),
			"half_extents": Vector3(2.9, HILL_TOLERANCE, 1.0),
			"tilt": 0.0, "elevated_platform_name": &"Floor"}],
		"dodgeball_spawn": Vector3(-0.49, 0.65, 0),
	},
}


static func stage_ids() -> Array:
	return STAGES.keys()


static func has_stage(stage_id: StringName) -> bool:
	return STAGES.has(stage_id)


## A private copy, safe for the caller to edit. Empty for an unknown stage.
static func objectives(stage_id: StringName) -> Dictionary:
	return (STAGES[stage_id] as Dictionary).duplicate(true) if STAGES.has(stage_id) else {}


static func world_position(value: Vector3) -> Vector3:
	return value * H


## bounds_aabb is in registry units. Its X and Z are the arena limits and its
## bottom face is the floor. It has no ceiling rule. Returns one message for
## each fault, and an empty array when the stage is valid.
static func validate_against_stage_bounds(stage_id: StringName, bounds_aabb: AABB) -> Array[String]:
	if not STAGES.has(stage_id):
		return ["%s: unknown stage" % stage_id]
	return validate_entry(stage_id, STAGES[stage_id], bounds_aabb)


## The same rules for a caller's own entry, for example an edited copy.
static func validate_entry(stage_id: StringName, entry: Dictionary, bounds_aabb: AABB) -> Array[String]:
	var errors: Array[String] = []
	if not (bounds_aabb.position.is_finite() and bounds_aabb.size.is_finite() and bounds_aabb.has_volume()):
		return ["%s: bounds are not a finite volume" % stage_id]
	var baskets: Array = entry.get("baskets", [])
	var hills: Array = entry.get("koth_hills", [])
	if baskets.is_empty():
		errors.append("%s: no basket" % stage_id)
	if hills.is_empty():
		errors.append("%s: no hill" % stage_id)
	# [label, box]. Spawns are points with a small extent.
	var boxes := []
	for key in ["fish_spawn", "dodgeball_spawn"]:
		if not entry.has(key):
			errors.append("%s: no %s" % [stage_id, key])
			continue
		boxes.append([key, _box(entry[key], Vector3.ONE * 0.1)])
	for i in baskets.size():
		var basket: Dictionary = baskets[i]
		var label := "basket %d" % i
		var clearance: float = basket.height_clearance
		if not is_finite(clearance) or clearance <= 0:
			errors.append("%s: %s height_clearance must be positive" % [stage_id, label])
		var side := absf(sin(basket.tilt)) > 0.5
		var half := Vector3(0.1, BASKET_RADIUS, BASKET_RADIUS) if side \
				else Vector3(BASKET_RADIUS, 0.1, BASKET_RADIUS)
		boxes.append([label, _box(basket.position, half)])
	for i in hills.size():
		var hill: Dictionary = hills[i]
		var half: Vector3 = hill.half_extents
		if not half.is_finite() or half.x <= 0 or half.y <= 0 or half.z <= 0:
			errors.append("%s: hill %d half_extents must be positive" % [stage_id, i])
			continue
		boxes.append(["hill %d" % i, _box(hill.center, half)])
	var low := bounds_aabb.position
	var high := bounds_aabb.end
	for item in boxes:
		var box: AABB = item[1]
		if not (box.position.is_finite() and box.size.is_finite()):
			errors.append("%s: %s is not finite" % [stage_id, item[0]])
			continue
		if box.position.x < low.x or box.end.x > high.x or box.position.z < low.z or box.end.z > high.z:
			errors.append("%s: %s leaves the arena in X or Z" % [stage_id, item[0]])
		# A hill's lower tolerance may pass under its own deck.
		if box.get_center().y < low.y:
			errors.append("%s: %s is below the floor" % [stage_id, item[0]])
	# The fish and ball never share a round, so their spawns may coincide.
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if str(boxes[i][0]).ends_with("spawn") and str(boxes[j][0]).ends_with("spawn"):
				continue
			if (boxes[i][1] as AABB).intersects(boxes[j][1]):
				errors.append("%s: %s overlaps %s" % [stage_id, boxes[i][0], boxes[j][0]])
	return errors


static func _box(center: Vector3, half: Vector3) -> AABB:
	return AABB(center - half, half * 2)
