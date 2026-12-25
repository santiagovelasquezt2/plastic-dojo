extends "res://scripts/challenges/drills/solo_drill.gd"
## W 0-112 s. Breaks without landing pay 75, 90, 105, 120 ... The step stops at
## three times the base: every late step in W is a multiple of 225. Medium
## targets (white rings) pay double and small ones triple, 675 at most.

const Targets := preload("res://scripts/challenges/solo_targets.gd")
const BASE := 75
const STEP := 15
const LIMIT := 11
const RADII := [.85, .55, .28] # W 1:18 and 1:09, against the fighter's height
const REACH := .32

var targets: Targets
var broken := [0, 0, 0]
var _tip: Vector3
var _next := 0.0
var _rng := RandomNumberGenerator.new()


static func points(chain: int, size: int) -> int:
	return (BASE + STEP * (clampi(chain, 1, LIMIT) - 1)) * (size + 1)


func begin() -> void:
	_rng.randomize()
	player.chi = 5
	targets = Targets.new()
	arena.add_child(targets)
	# S 1395 s. The first pair hangs up and to the right of the start.
	var hip := player.pelvis.global_position
	_place(hip + Vector3(1.1, 5.0, 0), 0)
	_place(hip + Vector3(2.7, 6.1, 0), 0)
	_tip = player._tip()


func _place(at: Vector3, size: int) -> void:
	targets.radius = RADII[size]
	targets.place(at, Color("8a4326") if size == 0 else Color("39505a"))
	targets.discs[-1].set_meta(&"size", size)
	arena.vfx.audio.play_event(&"target_spawn", {position = at})
	_frame()


# Reference keeps every target in the picture (S 1395 s, W 1:18).
func _frame() -> void:
	arena.camera.objectives.assign(targets.discs)


func tick(dt: float) -> void:
	if player.grounded:
		solo.combo = 0
	var tip := player._tip()
	if player.action == &"firefly" and player.frame >= 4:
		var before := targets.discs.duplicate()
		if targets.strike(_tip, tip, REACH, player._direction * 6.0):
			for disc: Node3D in before:
				if disc not in targets.discs:
					_break(int(disc.get_meta(&"size")), tip)
	_tip = tip
	# Another pair arrives when one target is left (W 1:52 -> 1:48).
	if targets.discs.size() > 1:
		_next = .5
	else:
		_next -= dt
		if _next <= 0.000001:
			for i in 2:
				_scatter()


func _break(size: int, at: Vector3) -> void:
	broken[size] += 1
	_frame()
	badge(at)
	solo.combo += 1
	player.firefly_contact(at)
	player.chi += 1 # "Each destroyed Target earns you more Chi"
	arena.vfx.audio.play_event(&"target_bare", {position = at})
	arena.vfx.audio.play_event(&"combo_ping", {position = at, step = solo.combo})
	solo._award(points(solo.combo, size))


func _scatter() -> void:
	var elapsed: float = solo.DURATIONS[solo.Mode.FIREFLY] - solo.seconds_left
	# Large only until 1:25, then mostly medium, all three sizes from 1:12.
	var size := 0 if elapsed < 35 else _rng.randi_range(0 if elapsed < 48 else 1, 1 if elapsed < 48 else 2)
	if elapsed >= 48 and _rng.randf() < .2:
		size = 0
	for attempt in 24:
		var at := Vector3(_rng.randf_range(-7.5, 7.5), _rng.randf_range(2.4, 8.0), 0)
		var free := at.distance_to(player.pelvis.global_position) > 2.0
		for disc in targets.discs:
			free = free and at.distance_to(disc.global_position) > 2.0
		if free:
			_place(at, size)
			return


func statistics() -> Dictionary:
	return {"Large Targets": broken[0], "Medium Targets": broken[1],
		"Small Targets": broken[2], "Longest Combo": solo.longest_combo}
