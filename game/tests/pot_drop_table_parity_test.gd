extends SceneTree
## Pot drop rolls, health and Chi pickup motion, grants and expiry. Positions
## and event times are checked against fixed numbers, so passing at both 60 and
## 120 Hz proves parity.
const Table := preload("res://scripts/props/pot_drop_table.gd")
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const ROLLS := 40000
var hz := 0
var checks := 0
var failures := 0


class Dummy:
	extends RefCounted
	var health := 50
	var chi := 1
	var knocked_down := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[POTDROP] [FAIL] ", hz, " Hz ", label, " ", value)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _step(pickup: Table.Pickup, ticks: int) -> void:
	for i in ticks:
		await physics_frame
		pickup.tick(root.get_physics_process_delta_time())


func _make(drop: StringName, origin := Vector3(0, 1, 0), floor_y := 0.0, amount := -1) -> Table.Pickup:
	var pot := Table.PotType.HEALTH if drop == Table.HEALTH else Table.PotType.CHI_STATUE
	var rolled := Table.roll_drop(pot, _rng(1))
	if amount >= 0:
		rolled.amount = amount
	return Table.make_pickup(rolled, origin, _rng(7), floor_y)


func _typed_rolls() -> void:
	var rng := _rng(11)
	var state := rng.state
	var nothing := true
	for i in 1000:
		nothing = nothing and Table.roll_drop(Table.PotType.EMPTY, rng,
				{"weights": {Table.HEALTH: 1.0}}).is_empty()
	_check(nothing, "empty pot yields nothing")
	_check(rng.state == state, "empty pot leaves the seed stream alone")
	for i in 200:
		var health := Table.roll_drop(Table.PotType.HEALTH, rng)
		var chi := Table.roll_drop(Table.PotType.CHI_STATUE, rng)
		var weapon := Table.roll_drop(Table.PotType.WEAPON, rng)
		if health.drop != Table.HEALTH or health.amount != 20 or chi.drop != Table.CHI_STATUE \
				or chi.amount != 5 or weapon.drop != Table.WEAPON or not Table.WEAPONS.has(weapon.item):
			_check(false, "typed pot contents", [health, chi, weapon])
			return
	_check(true, "typed pot contents")
	_check(Table.roll_drop(Table.PotType.WEAPON, rng, {"weapons": [&"fish"]}).item == &"fish",
			"context weapon list")
	_check(Table.roll_drop(Table.PotType.WEAPON, rng, {"weapons": []}).is_empty(), "no weapons")
	_check(Table.roll_drop(Table.PotType.HEALTH, rng, {"heal_amount": 35}).amount == 35, "heal override")
	_check(Table.make_pickup({}, Vector3.ZERO, rng) == null, "no pickup for nothing")
	_check(Table.make_pickup(Table.roll_drop(Table.PotType.WEAPON, rng), Vector3.ZERO, rng) == null,
			"weapons are spawned by the caller")
	_check(_make(Table.HEALTH) is Table.HealthPickup, "health class")
	_check(_make(Table.CHI_STATUE) is Table.ChiStatuePickup, "statue class")


func _series(seed_value: int) -> Array:
	var rng := _rng(seed_value)
	var out := []
	for i in 100:
		out.append(Table.roll_drop(Table.PotType.RANDOM, rng))
	return out


func _distribution(label: String, context: Dictionary, expected: Dictionary) -> void:
	var rng := _rng(20071026)
	var counts := {}
	var items := {}
	for i in ROLLS:
		var drop := Table.roll_drop(Table.PotType.RANDOM, rng, context)
		var outcome: StringName = drop.get("drop", Table.NONE)
		counts[outcome] = counts.get(outcome, 0) + 1
		if outcome == Table.WEAPON:
			items[drop.item] = items.get(drop.item, 0) + 1
	for outcome: StringName in Table.OUTCOMES:
		var p: float = expected.get(outcome, 0.0)
		var share: float = counts.get(outcome, 0) / float(ROLLS)
		var bound := 4.0 * sqrt(p * (1.0 - p) / ROLLS)
		_check(absf(share - p) <= bound, "%s share of %s" % [label, outcome], [share, p, bound])
	if label == "default":
		var total: int = counts.get(Table.WEAPON, 0)
		for weapon: StringName in Table.WEAPONS:
			_check(absf(items.get(weapon, 0) / float(total) - .5) < .02, "weapon split " + weapon, items)


func _random_rolls() -> void:
	_check(_series(5) == _series(5), "same seed, same drops")
	_check(_series(5) != _series(6), "different seed, different drops")
	_distribution("default", {}, {Table.HEALTH: .45, Table.CHI_STATUE: .15, Table.WEAPON: .40})
	_distribution("custom", {"weights": {Table.NONE: 1, Table.HEALTH: 3, Table.CHI_STATUE: -5}},
			{Table.NONE: .25, Table.HEALTH: .75})
	_distribution("unarmed", {"weapons": []}, {Table.HEALTH: .75, Table.CHI_STATUE: .25})
	_check(Table.roll_drop(Table.PotType.RANDOM, _rng(1), {"weights": {}}).is_empty(), "zero weights")


## Pot mouth 1 m up, floor at 0, drift .5 m/s. Rest centre .15, so the drop is
## .85 m: sqrt(3.6^2 + 40 * .85) = 6.85274, landing at .52264 s, hop .20558 s.
func _motion() -> void:
	var p := Table.HealthPickup.new()
	p.amount = 20
	p.launch(Vector3(2, 1, .3), .5, 0.0)
	_check(absf(p.settle_time() - .728219) < .00001, "settle time", p.settle_time())
	_check(p.position().is_equal_approx(Vector3(2, 1, .3)) and p.pop_scale() < .31, "starts at the pot")
	await _step(p, hz / 10)
	_check(p.position().distance_to(Vector3(2.05, 1.26, .3)) < .0001, "rising at .1 s", p.position())
	_check(p.bob_offset() == 0.0 and not p.is_settled(), "no bob in flight")
	await _step(p, hz / 10)
	_check(p.position().distance_to(Vector3(2.1, 1.32, .3)) < .0001, "apex region at .2 s", p.position())
	_check(absf(p.pop_scale() - 1.0) < .0001, "full size at .2 s", p.pop_scale())
	await _step(p, hz * 4 / 10)
	_check(absf(p.position().x - 2.26132) < .0001 and p.position().y > .15, "bouncing at .6 s", p.position())
	var lowest := p.position().y
	for i in hz:
		await _step(p, 1)
		lowest = minf(lowest, p.visual_position().y)
	_check(p.is_settled() and p.position().distance_to(Vector3(2.26132, .15, .3)) < .0001,
			"rest point", p.position())
	_check(lowest >= .15 - .00001, "never below rest", lowest)
	var high := 0.0
	for i in hz * 12 / 10:
		await _step(p, 1)
		high = maxf(high, p.bob_offset())
	_check(absf(high - .06) < .001, "bob height", high)

	var low: Table.Pickup = _make(Table.CHI_STATUE, Vector3(0, -3, 0), 0.0)
	_check(absf(low.position().y - .18) < .00001, "break below rest height is lifted to it", low.position())
	var pit: Table.Pickup = _make(Table.HEALTH, Vector3(0, 1, 0), -INF)
	await _step(pit, hz)
	_check(not pit.is_settled() and absf(pit.position().y + 5.4) < .001, "no floor, keeps falling",
			pit.position())
	_check(absf(pit.position().x) <= .8, "bounded drift", pit.position())


func _grace_and_lifetime() -> void:
	var p: Table.Pickup = _make(Table.HEALTH)
	var dummy := Dummy.new()
	var events := {"expired": 0}
	p.expired.connect(func(): events.expired += 1)
	await _step(p, hz * 4 / 10 - 1)
	_check(p.is_invulnerable() and not p.hit(), "unhittable during the pop")
	_check(p.try_collect(dummy, p.position()) == 0 and dummy.health == 50, "uncollectable during the pop")
	await _step(p, 1)
	_check(not p.is_invulnerable(), "grace ends at .4 s", p.age)

	_check(p.is_blink_visible(), "solid early")
	await _step(p, hz * 66 / 10 - 1)
	_check(p.is_blink_visible(), "solid before 7 s", p.age)
	var changes: Array[int] = [0, 0]
	var seen := p.is_blink_visible()
	for i in 3 * hz - 1:
		await _step(p, 1)
		if p.is_blink_visible() != seen:
			seen = not seen
			changes[int(p.time_left() <= 1.0)] += 1
	# 4 Hz for two seconds, 8 Hz for one: two changes per cycle.
	_check(absi(changes[0] - 16) <= 1 and absi(changes[1] - 15) <= 1, "blink rates", changes)
	_check(not p.gone and events.expired == 0, "alive one tick before 10 s", p.age)
	await _step(p, 2)
	_check(p.gone and events.expired == 1 and not p.is_blink_visible(), "expires at 10 s", p.age)
	await _step(p, hz)
	_check(events.expired == 1 and p.try_collect(dummy, p.position()) == 0 and not p.hit(),
			"expired pickup is inert")

	var struck: Table.Pickup = _make(Table.CHI_STATUE)
	await _step(struck, hz / 2)
	_check(struck.hit() and struck.gone and struck.try_collect(dummy, struck.position()) == 0,
			"hittable after the pop")


func _ready_pickup(drop: StringName, amount := -1) -> Table.Pickup:
	var p := _make(drop, Vector3(0, 1, 0), 0.0, amount)
	p.tick(1.0)
	return p


func _grants() -> void:
	for case: Array in [[50, 70, 20], [80, 100, 20], [95, 100, 5], [99, 100, 1], [1, 21, 20]]:
		var dummy := Dummy.new()
		dummy.health = case[0]
		var p := _ready_pickup(Table.HEALTH)
		var got := p.try_collect(dummy, p.position())
		_check(dummy.health == case[1] and got == case[2] and p.gone, "heal clamp", [case, dummy.health, got])
	for chi in 5:
		var dummy := Dummy.new()
		dummy.chi = chi
		var p := _ready_pickup(Table.CHI_STATUE)
		_check(p.try_collect(dummy, p.position()) == 5 - chi and dummy.chi == 5, "full Chi", [chi, dummy.chi])
	var huge := Dummy.new()
	var big := _ready_pickup(Table.HEALTH, 9999)
	_check(big.try_collect(huge, big.position()) == 50 and huge.health == 100, "oversize heal", huge.health)

	var full := Dummy.new()
	full.health = 100
	full.chi = 5
	for drop: StringName in [Table.HEALTH, Table.CHI_STATUE]:
		var p := _ready_pickup(drop)
		_check(p.try_collect(full, p.position()) == 0 and not p.gone, "left for others when full " + drop)
		var down := Dummy.new()
		down.knocked_down = true
		var dead := Dummy.new()
		dead.health = 0
		_check(p.try_collect(down, p.position()) == 0 and p.try_collect(dead, p.position()) == 0
				and not p.gone, "downed or dead cannot collect " + drop)

	var p := _ready_pickup(Table.HEALTH)
	var at := p.position()
	var dummy := Dummy.new()
	_check(p.in_reach(at + Vector3(.54, 0, 0)) and not p.in_reach(at + Vector3(.56, 0, 0)), "side radius")
	_check(p.in_reach(at + Vector3.UP * .9), "reached by the feet of a standing fighter")
	_check(not p.in_reach(at + Vector3.UP * 2.0) and not p.in_reach(at + Vector3.DOWN * 1.3), "vertical")
	_check(p.try_collect(dummy, at + Vector3(2, 0, 0)) == 0 and not p.gone, "out of reach")
	var events: Array = []
	p.collected.connect(func(who, granted): events.append([who, granted]))
	p.try_collect(dummy, at)
	_check(p.try_collect(dummy, at) == 0 and events == [[dummy, 20]] and dummy.health == 70,
			"collected once", events)

	var glow := _ready_pickup(Table.CHI_STATUE) as Table.ChiStatuePickup
	for i in 20:
		glow.tick(.05)
		var color := glow.glow_color()
		if color.g < .77 or color.g < color.b or color.r < .54 or glow.glow_energy() <= 0:
			_check(false, "golden green glow", color)
	_check(true, "golden green glow")


## The real fighter's health and Chi setters accept the grants.
func _fighter() -> void:
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	root.add_child(fighter)
	await physics_frame
	fighter.health = 90
	fighter.chi = 0
	var at := fighter.pelvis.global_position
	var floor_y := at.y - .9
	for drop: StringName in [Table.HEALTH, Table.CHI_STATUE]:
		var p := _make(drop, at, floor_y)
		p.launch(at, 0.0, floor_y)
		p.tick(1.0)
		p.try_collect(fighter, at)
		_check(p.gone, "fighter collects " + drop)
	_check(fighter.health == 100 and fighter.chi == 5, "fighter clamps", [fighter.health, fighter.chi])
	fighter.queue_free()
	await process_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		printerr("[POTDROP] [FAIL] requires --fixed-fps 60 or 120, got ", hz)
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_typed_rolls()
	_random_rolls()
	await _motion()
	await _grace_and_lifetime()
	_grants()
	await _fighter()
	print("[POTDROP] %s %d Hz checks=%d failures=%d" % ["PASS" if failures == 0 else "[FAIL]", hz, checks, failures])
	quit(int(failures > 0))
