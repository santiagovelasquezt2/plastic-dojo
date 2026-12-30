extends "res://tools/record_gameplay_sbs.gd"
## Exercise the recorder itself, including its pre-roll, in a live Jolt world.
## Compare 30 fps presentation frames, retaining physics ticks for simultaneity.
const DURATIONS := {
	"air_punch": 32, "fish": 30, "fish_arc": 48, "pot_arc": 57, "pot_pair": 27,
	"staff_slide": 75, "grip_lift": 39, "wall_rebound": 111, "bank_slide": 90,
	"whale_restaurant": 72, "lion_temple": 75, "windmill": 72,
}
var hz: int
var checks := 0
var failures := 0
var completed := 0
var preroll: int
var events := {}
var a: Array[Vector3] = []
var b: Array[Vector3] = []
var lens: Array[Vector3] = []
var chest := Vector3.INF # The player's at the last broken target


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120] or root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and --fixed-fps 60 or 120")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame
	for scenario in DURATIONS:
		await _replay(scenario)
		arena.free()
		await physics_frame
	_check(completed == DURATIONS.size(), "completed replays", completed)
	Motion.directed_take = &""
	print("[HAZARDS_THROWS] %s %d Hz checks=%d failures=%d" %
			["FAIL" if failures else "PASS", hz, checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("[HAZARDS_THROWS] FAIL ", shot, " ", label, " ", value)


func _mark(event: String) -> void:
	if event == "target":
		chest = p1.bodies.Torso.global_position
	if not events.has(event):
		events[event] = []
	events[event].append(tick)


func _frame(event: String, index := 0) -> int:
	if events.get(event, []).size() <= index:
		return -1000
	# _drive increments tick before the fighter and contact callbacks.
	return roundi(float(events[event][index] - 1) * 30 / hz) - preroll


func _expect(event: String, at: int, tolerance := 1, index := 0) -> void:
	var actual := _frame(event, index)
	_check(absi(actual - at) <= tolerance, event + " expected f%d" % at, actual)


func _visible(point: Vector3, margin := .06) -> bool:
	var xy := arena.camera.unproject_position(point) / root.get_visible_rect().size
	return minf(xy.x, xy.y) >= margin and maxf(xy.x, xy.y) <= 1 - margin


func _replay(scenario: String) -> void:
	seed(42)
	events.clear()
	a.clear()
	b.clear()
	lens.clear()
	preroll = 26 if scenario == "pot_pair" else 2
	_start_shot(scenario)
	var last_velocity := Vector3.INF
	var flight_samples := 0
	var first_angle := 0.0
	for f in range(-preroll, DURATIONS[shot]):
		if shot == "windmill":
			_adopt_respawn()
		if f >= 0:
			a.append(p1.pelvis.global_position)
			lens.append(arena.camera.global_position)
			if p2:
				b.append(p2.pelvis.global_position)
			match shot:
				"air_punch":
					_check(not p2 and arena.fighters.size() == 1 and lens[f] == lens[0] and lens[f].z > 17,
							"single player, fixed wide shot", f)
					if f == 0:
						_check(not p1.grounded and p1._velocity().y > 0 and targets.discs.size() >= 2, "canopy ascent")
					if f == 20:
						_check(arena.badges.tosses.size() == 1 and arena.badges.tosses[0].count == 3
								and arena.badges.tosses[0].origin == chest, "canopy combo", chest)
					if f == 24:
						_check(not p1.grounded and a[f].y >= a[16].y - .25, "post-hit hang", a[f])
				"fish":
					_check(lens[f] == lens[0] and _visible(a[f]) and _visible(b[f]), "fixed safe frame", f)
					if f in range(8, 16):
						_check(p1.held_prop.global_position.x - b[f].x > .52 and p2.health == 100, "clear windup", f)
					if f >= 19:
						_check(b[f].y - b[19].y <= 1.5 * ActiveRagdollFighter.H, "bounded launch", b[f])
				"fish_arc":
					if arena.mode.thrower == 1:
						var velocity := prop.linear_velocity
						if last_velocity.is_finite():
							var delta := velocity - last_velocity
							_check(absf(delta.x) < .01 and absf(delta.y + 21.79 / 30) < .015,
									"ballistic velocity change", delta)
						last_velocity = velocity
						flight_samples += 1
				"pot_pair", "pot_arc":
					_check(_visible(b[f], .10), "victim in frame", f)
				"staff_slide":
					_check(not p2.knocked_down and absf(b[f].x - b[0].x) < .15, "planted flinch", b[f])
					if f == 46:
						_check(p2._hit_state == ActiveRagdollFighter.HitTier.LIGHT, "staff light stagger")
				"grip_lift":
					if f >= 17:
						var height := b[f].y - p1.bodies.Head.global_position.y
						var tilt := p2.bodies.Head.global_position.y - b[f].y
						_check(p1.carrying == p2 and p2.held_by == p1 and height > .15 and absf(tilt) < .08,
								"rigid overhead carry", [f, height, tilt])
						var rear: Vector3 = p1.bodies.LowerArmR.to_global(Vector3.DOWN * 40 * p1.PX)
						_check(minf(rear.y, p1.hand_position().y) > b[f].y - .37, "hands supporting load", f)
				"wall_rebound":
					_check(_visible(a[f]) and _visible(b[f]), "shared throw framing", f)
					if f == 36:
						_check(b[f].y > p1.bodies.Head.global_position.y + .5 and p2._velocity().x > 6, "high release")
					if f == 46:
						_check(p2._wall_slammed and p2._velocity().x < -2, "wall reversal", p2._velocity())
				"lion_temple":
					if f == 0:
						_check(not p1.grounded and p2._on_deck and arena.mode.scores[1] == 10
								and absf(arena.mode.remaining - 108) < 1, "mid-round ledges")
					if f == 34:
						_check(p1._on_deck and p2._on_deck and a[f].distance_to(b[f]) < 1.3, "dash closes on shelf")
					if f in [34, 54, 65]:
						var front := lens[f].z - arena.camera.near
						_check(front > 1 and front < 4 and _visible(b[f]), "foreground clears shelf", front)
					if f == 54:
						var screen_x := arena.camera.unproject_position(a[f]).x / root.get_visible_rect().size.x
						_check(screen_x > .08 and screen_x < .25, "left shelf framing", screen_x)
					if f == 57:
						_check(p1.knocked_down and p1._velocity().x < -5, "left launch", p1._velocity())
				"windmill":
					if f == 0:
						first_angle = arena.stage._angle
						_check(arena.fighters.size() == 4 and p1.health < 50 and absf(arena.mode.remaining - 145) < 1,
								"four-player opening")
					# cOZJkHw1MEw 107.0 s + f: KO'd to f23, at the hub by f25,
					# on the mill deck from f43 to f45.
					if f == 18:
						_check(p2.health == 0 and b[f].y < 2, "KO'd on the ground", b[f])
					if f == 27:
						_check(p2.health == 100 and not p2._on_deck and b[f].y > 8, "respawn at the hub", b[f])
					if f in [46, 64]:
						_check(p2._on_deck and b[f].y > 6 and arena.stage._angle > first_angle + .7, "moving mill", f)
		for i in hz / 30:
			_drive()
			await physics_frame
	match shot:
		"air_punch":
			_expect("target", 16)
			_check(target_hits == 1 and targets.discs.size() == 2, "one shattered disc")
			_check(p1._on_deck and p1._ground_y > 3.8, "upper branch landing", p1._ground_y)
		"fish":
			_expect("hit", 19)
			_check(events.get("hit", []).size() == 1 and p2.health == 90 and _frame("down") - _frame("hit") in [2, 3],
					"one fish hit then launch", events)
			_check(b[29].x < b[19].x - 1 and b[29].y > b[19].y + 1.4 and p2._motor_strength() <= .2,
					"leftward tumble", b[29] - b[19])
			_check(p2.bodies.Head.global_position.y < b[29].y and p2._velocity().y < 0, "rotating past apex")
		"fish_arc":
			_expect("grab", 11)
			_expect("throw", 27)
			_expect("score", 40)
			_check(flight_samples >= 12 and arena.mode.scores[1] == 17 and arena.mode.thrower == -1,
					"one basket crossing", flight_samples)
		"pot_arc", "pot_pair":
			var pair := shot == "pot_pair"
			var contact := 8 if pair else 41
			_expect("throw", 3 if pair else 34)
			_expect("contact", contact, 0 if pair else 1)
			_check(events.get("contact", []).size() == 1 and events.contact == events.get("P2 hp 90")
					and events.contact == events.get("shatter") and events.contact == events.get("hit")
					and not is_instance_valid(prop), "same-tick contact, damage and fracture", events)
			_check(absf(b[-1].x - b[contact].x) < .8 and lens[-1].x > lens[0].x + .35, "compact recoil with pan")
			if pair:
				_expect("down", 12)
				_expect("rise", 24, 2)
				_check(is_instance_valid(second_pot) and p1.held_prop == second_pot, "next pot lifted")
		"staff_slide":
			_expect("hit", 44, 2)
			_check(p2.health == 90 and not events.has("down") and _frame("settle") > _frame("hit")
					and absf(prop.global_position.x - b[-1].x) < .35, "staff rests by feet", prop.global_position)
		"grip_lift":
			_expect("latch", 10, 0)
			_expect("hold", 17, 0)
			_check(a[34].y > a[30].y + .5 and lens[38].y > lens[30].y + 1, "jump and lift tracking")
		"wall_rebound":
			_expect("throw", 24)
			_expect("wall_slam", 44)
			_expect("ring", 58)
			_check(events.get("ring", []).size() == 1, "one airborne recovery cue")
			_expect("floor", 67, 3)
			_expect("rise", 88, 3)
			_check(lens[44].x > lens[24].x + 3 and lens[66].y < lens[44].y - 1.5
					and lens[30].z < lens[23].z, "camera follows launch and fall")
			_check(a[-1].x > a[80].x + 2 and a[-1].y < 1.5, "chase down from branch")
		"bank_slide":
			_expect("floor", 23)
			_expect("rise", 62, 2)
			_check(b[29].y > b[23].y + .15, "upward rebound", b[29].y - b[23].y)
			_check(b[47].x > b[23].x + 2 and b[47].distance_to(b[55]) < .18, "slide to rest", b[47] - b[23])
			_check(b[70].y > 1.5 and b[70].x < b[60].x, "airborne recovery", b[70])
		"whale_restaurant":
			for i in 3:
				_expect("punch", [37, 40, 44][i], 1, i)
			_check(not events.has("water") and p2.health == 88 and b[41].y > 1.15, "dock juggle")
			_check(lens[0].z > lens[19].z * 1.4 and lens[56].z > lens[47].z * 1.4, "dock zoom")
		"lion_temple":
			_expect("dash", 10)
			_expect("kick", 54)
			_expect("P1 hp 0", 65, 2)
			_check(a[54].x - a[65].x > 2.5 and p2._on_deck, "ring-out leaves attacker on shelf")
		"windmill":
			_expect("respawn", 24, 2)
			_expect("deck", 44, 3)
			_expect("punch", 28)
			_expect("punch", 46, 1, 1)
			_expect("block", 63, 2) # f58 target, light stun runs slightly longer
			_check(p1.health == 24 and arena.fighters[3].health == 100 and p2.chi == 1
					and not events.has("lightning_explosion") and lens[28].z > lens[48].z * 1.2, "mill fight and zoom",
					[p1.health, arena.fighters[3].health, p2.chi, lens[28].z, lens[48].z])
	print("[HAZARDS_THROWS] ", shot, " events (30 fps) ", events.keys().map(func(k): return "%s@%d" % [k, _frame(k)]))
	completed += 1
