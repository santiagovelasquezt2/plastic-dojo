extends "res://scripts/challenges/drills/solo_drill.gd"
## Opponents, hit points and knockouts shared by Fish, Hill and Cleaning Up.
## Reference pays 3 a hit (C 160-300 s, 1645 -> 1648 -> 1651) and 100 a knockout.

const HIT_POINTS := 3
const KO_POINTS := 100
const RETURN_DELAY := 1.5 # C 7:53 -> 7:51, first knockout to the next arrivals

var defeated := 0
var _waiting: Array[float] = [] # seconds until slot i + 1 is filled again
var _down: Array[bool] = []


## How many opponents may be on stage now.
func crowd() -> int:
	return 1


## Bot level, 0 to 3. Reference opponents get tougher as the run goes on.
func level() -> int:
	return clampi(floori(defeated / 5.0), 0, 3)


func knocked_out(_slot: int) -> void:
	solo._award(KO_POINTS)


func tick(dt: float) -> void:
	for i in _down.size():
		if not _down[i] and arena.fighters[i + 1].health <= 0:
			_down[i] = true
			_waiting[i] = RETURN_DELAY
			defeated += 1
			knocked_out(i + 1)
	for slot in range(1, mini(crowd(), 3) + 1):
		if slot > _down.size():
			_waiting.append(0.0)
			_down.append(false)
			_enter(slot)
		elif _down[slot - 1]:
			_waiting[slot - 1] -= dt
			if _waiting[slot - 1] <= 0.000001:
				_enter(slot)
	arena.spar_all(dt)


func _enter(slot: int) -> void:
	if arena.mode and &"carrier" in arena.mode and arena.mode.carrier == slot:
		arena.mode._release(Vector3.ZERO, -1)
	var enemy: Fighter = arena.spawn_enemy(slot, _doorway(), level())
	_down[slot - 1] = false
	enemy.grant_spawn_shield()
	enemy.damaged_by.connect(func(source: Fighter, _amount: int) -> void:
		if source == player:
			solo._award(HIT_POINTS))
	if arena.mode and &"prop" in arena.mode:
		enemy.prop_thrown.connect(arena.mode._throw.bind(slot))


## The stage spawn point with the most room around it.
func _doorway() -> Vector3:
	var best := Vector3.ZERO
	var room := -1.0
	for i in 4:
		var marker: Node3D = arena.stage.get_node_or_null("SpawnP%d" % (i + 1))
		if not marker:
			continue
		var nearest := INF
		for fighter: Fighter in arena.fighters:
			if fighter.health > 0:
				nearest = minf(nearest, fighter.pelvis.global_position.distance_to(marker.global_position))
		if nearest > room:
			room = nearest
			best = marker.global_position
	return best


## Run a party mode's rules without its clock, limits or respawns.
func host(mode: Node, title: String) -> void:
	arena.mode_name = title
	arena.mode = mode
	arena.add_child(mode)
	if mode.has_signal(&"hill_taken"):
		mode.hill_taken.connect(func(seat: int) -> void: arena.hud.hill_holder = seat)
	mode.setup(arena.stage, arena.fighters, 0, 0)
	mode.scores.resize(4)
	if &"objectives" in arena.camera:
		arena.camera.objectives = mode.focus


func statistics() -> Dictionary:
	return {"Enemies Defeated": defeated}
