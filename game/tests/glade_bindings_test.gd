extends SceneTree

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")

var checks := 0
var failures := 0


# Headless runs have no attached pads. Supply stick values at the aim boundary
# while keeping keyboard polling, input dispatch and fighter ticks live.
class StickMatch extends "res://assets/stages/glade/spawn_costumes.gd":
	var sticks := [Vector2.ZERO, Vector2.ZERO]

	func _aim(i: int) -> Vector2:
		return (super._aim(i) + sticks[i]).limit_length()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[GLADE_BINDINGS] FAIL %d Hz " % Engine.physics_ticks_per_second, reason)


func _run() -> void:
	for rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
		await physics_frame
		checks = 0
		var arena := MATCH.instantiate()
		var outfits: Array[PackedScene] = arena.outfits
		arena.set_script(StickMatch)
		arena.outfits = outfits
		root.add_child(arena)
		await _movement(arena)
		await _attacks(arena)
		await _guard_and_jump(arena)
		arena.free()
		print("[GLADE_BINDINGS] %d Hz %d/%d checks passed" % [rate, checks - failures, checks])
		if failures:
			quit(1)
			return
	print("[GLADE_BINDINGS] PASS")
	quit()


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _gaits(arena: StickMatch, p1: StringName, p2: StringName, label: String) -> void:
	# The match polls after the fighters, which consume movement on the next tick.
	await physics_frame
	await physics_frame
	_check(arena.fighters[0]._gait == p1, label + " P1")
	_check(arena.fighters[1]._gait == p2, label + " P2")


func _movement(arena: StickMatch) -> void:
	arena.sticks = [Vector2(-0.85, 0), Vector2(0.86, 0)]
	await _gaits(arena, Motion.WALK, Motion.RUN, "stick threshold")
	arena.sticks = [Vector2.LEFT, Vector2(0.5, 0)]
	await _gaits(arena, Motion.RUN, Motion.WALK, "reverse stick speeds")
	arena.sticks = [Vector2.ZERO, Vector2.ZERO]
	_key(KEY_A, true)
	_key(KEY_RIGHT, true)
	await _gaits(arena, Motion.WALK, Motion.WALK, "keyboard walk")
	_key(KEY_SHIFT, true)
	await _gaits(arena, Motion.RUN, Motion.WALK, "P1 sprint")
	_key(KEY_SHIFT, false)
	_key(KEY_PERIOD, true)
	await _gaits(arena, Motion.WALK, Motion.RUN, "P2 sprint")
	_key(KEY_PERIOD, false)
	_key(KEY_A, false)
	_key(KEY_RIGHT, false)


func _attack_pair(arena: StickMatch, key1: Key, key2: Key, p1: StringName, p2: StringName) -> void:
	for key in [key1, key2]:
		_key(key, true)
		_key(key, false)
	await physics_frame
	_check(arena.fighters[0].action == p1, "P1 expected %s" % p1)
	_check(arena.fighters[1].action == p2, "P2 expected %s" % p2)
	arena._spawn_pair()


func _attacks(arena: StickMatch) -> void:
	await _attack_pair(arena, KEY_F, KEY_K, &"punch", &"kick")
	await _attack_pair(arena, KEY_G, KEY_J, &"kick", &"punch")
	await _attack_pair(arena, KEY_C, KEY_M, &"heavy_punch", &"heavy_kick")
	await _attack_pair(arena, KEY_V, KEY_N, &"heavy_kick", &"heavy_punch")
	arena.sticks = [Vector2(0, 0.55), Vector2(0, -1)]
	await _attack_pair(arena, KEY_F, KEY_K, &"punch", &"kick")
	arena.sticks = [Vector2(0, 0.56), Vector2(0, 1)]
	await _attack_pair(arena, KEY_F, KEY_K, &"heavy_punch", &"heavy_kick")
	arena.fighters[0].holding_prop = true
	await _attack_pair(arena, KEY_F, KEY_L, &"throw", &"grab")


func _guard_and_jump(arena: StickMatch) -> void:
	arena.sticks = [Vector2(0, 1), Vector2.ZERO]
	_key(KEY_R, true)
	_key(KEY_UP, true)
	await physics_frame
	_check(arena.fighters[0].action == &"guard" and arena.fighters[0]._hold, "up + guard")
	_check(arena.fighters[1]._jump_clock >= 0, "Up still jumps")
	_key(KEY_R, false)
	_key(KEY_UP, false)
	_check(not arena.fighters[0]._hold, "release guard")
