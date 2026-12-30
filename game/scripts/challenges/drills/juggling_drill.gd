extends "res://scripts/challenges/drills/solo_drill.gd"
## J 0-90 s. Keep the frog off the ground. The payout of each hit in a chain is
## read from the score counter; landing starts it again. Firefly does not score.

const LADDER := [25, 50, 100, 250, 500, 700, 800, 1000, 1300, 1500, 1750, 2000,
	2500, 3000, 3500, 4500]
const FROG := preload("res://scenes/characters/frog.tscn")
const CHI_SECONDS := .5 # estimate: the orbs are full again a second after a ball

var frog: Fighter
var _chi_wait := 0.0


static func points(chain: int) -> int:
	return LADDER[clampi(chain, 1, LADDER.size()) - 1]


func begin() -> void:
	player.chi = 5
	_enter(arena.stage.get_node("SpawnP2").global_position)


func _enter(at: Vector3) -> void:
	frog = arena.spawn_enemy(1, at, 0, FROG)
	arena.hud.enemy_seats = 0
	arena.hud.enemy_health = 0.0 # J shows no bar over the frog
	frog.damaged_by.connect(_hit)


func _hit(source: Fighter, _amount: int) -> void:
	if source != player or player.action == &"firefly" or not frog.aloft():
		return
	solo.combo += 1
	arena.show_multiplier(solo.combo, frog)
	solo._award(points(solo.combo))


func tick(dt: float) -> void:
	if frog.pelvis.global_position.y <= arena.fall_line:
		_enter(arena.stage.get_node("SpawnP2").global_position)
	frog.health = 100
	if solo.combo and not frog.aloft() and not frog.held_by:
		solo.combo = 0
		arena.show_multiplier(0, frog) # As his feet touch down.
	_chi_wait += dt
	if player.chi >= 5 or player.action == &"lightning_ball":
		_chi_wait = 0
	elif _chi_wait >= CHI_SECONDS - .000001:
		_chi_wait = 0
		player.chi += 1


func statistics() -> Dictionary:
	return {"Longest Combo": solo.longest_combo}
