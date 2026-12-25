extends "res://scripts/modes/mode_base.gd"

const HILL := preload("res://scenes/modes/hill_zone.tscn")
# Deck centre and width in stage heights, measured from the collision strips.
# Village has no recorded hill. Use the central part of its ground lane.
const DECKS := {
	&"Glade": Vector3(1.46, 2.40, 2.02),
	&"LionTemple": Vector3(0, 155.0 / 46.25, 176.0 / 46.25),
	&"WhaleRestaurant": Vector3(1.0 / 38, 100.0 / 38, 124.0 / 38),
	&"Windmill": Vector3(-38.5 / 39, 138.0 / 39, 109.0 / 39),
	&"Village": Vector3(0, 0.08, 3.0),
	# 1ueveCIqD-Q 29 and 38.4 s: the strip runs from house wall to house wall,
	# 1.18 times the gap between the eaves (515 against 435 px).
	&"CityPark": Vector3(-0.492, 0, 6.766),
	# gYKXwta95RE 633 s and ItGUEhym2Q0: the hanging beam in front of the stone
	# face. The strip runs the whole beam.
	&"StaringForest": Vector3(-0.378, 2.867, 3.06),
	# qrnCbBZ-pWc 1830 s and 7e9uzJ1p0DY 120 s: left end of the upper balcony of
	# the right tower.
	&"NinjaHideout": Vector3(2.147, 180.0 / 34, 2.46),
}
# 1ueveCIqD-Q frames 1356-1417: the score goes 52 to 57 in 2.04 s, one point
# each 0.4 s. Frames 1108-1174, in a Free Pose: 32 to 43 in 2.2 s, one point
# each 0.2 s.
@export var points_per_second := 2.5
@export var pose_multiplier := 2.0
var zone: Node3D
var holder := -1
var _fraction := 0.0


func build() -> void:
	var deck: Vector3 = DECKS.get(stage.name, Vector3(0, 0, 3))
	zone = HILL.instantiate()
	zone.width = deck.z * H
	if stage.name == &"LionTemple":
		zone.front = 1.6 # the corner blocks reach 0.91 heights forward
		(stage.get_node(^"Lens/Diffusion") as ColorRect).material.set_shader_parameter(&"hill", 1.0)
	zone.worn = stage.name == &"CityPark"
	zone.position = Vector3(deck.x, deck.y, 0) * H
	if stage.name == &"Glade":
		zone.rotation.z = atan2(0.24, 2.02)
	add_child(zone)
	focus.append(zone)


# Reference (1ueveCIqD-Q) follows the fighters and lets the hill leave the frame.
func camera_targets() -> Array[Node3D]:
	return []


func respawn() -> void:
	super()
	_set_holder(-1)


func _set_holder(index: int) -> void:
	if holder != index:
		if teams.is_empty() or holder < 0 or index < 0 or teams[holder] != teams[index]:
			_fraction = 0
		holder = index
		zone.set_holder(index)


func knockout(attacker: int, victim: int) -> void:
	if attacker >= 0 and attacker != victim:
		var steal := floori(scores[victim] / 5.0)
		scores[victim] -= steal
		scores[attacker] += steal


func play(dt: float) -> void:
	var occupant := -1
	for i in fighters.size():
		var fighter := fighters[i]
		if fighter.health <= 0 or not fighter.grounded or fighter.knocked_down or fighter.held_by:
			continue
		var hip := zone.to_local(fighter.pelvis.global_position)
		if absf(hip.x) <= zone.width * 0.5 and absf(hip.y - 0.795) < 0.25:
			if occupant != -1:
				if not teams.is_empty() and teams[occupant] == teams[i]:
					if fighter.free_pose:
						occupant = i
					continue
				_set_holder(-1)
				return
			occupant = i
	_set_holder(occupant)
	if holder != -1:
		var posing := fighters[holder].free_pose
		_fraction += dt * points_per_second * (pose_multiplier if posing else 1.0)
		var whole := floori(_fraction + 0.000001)
		scores[holder] += whole
		_fraction -= whole
		# A gold crown for each point, posing or not: 1ueveCIqD-Q 45.2-47.2 s
		# (52 to 57 in a fight, one crown each 0.4 s) and 36-39 s (a pose).
		for point in whole:
			zone.spawn_crown(fighters[holder].bodies.Head.global_position + Vector3.UP * 0.25)
