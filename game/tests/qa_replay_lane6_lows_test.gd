extends "res://tools/record_gameplay_sbs.gd"
## Replay the public shots on Jolt. All sampling and assertions below are
## in visible 30 fps frames, including the two different preroll lengths.
const LENGTHS := {"city_park": 45, "glade": 45, "staff": 78, "staff_duel": 78,
	"plank_jumps": 49, "trunk_slide": 36, "whale_restaurant": 72,
	"nunchaku": 35, "shuriken": 36, "clay_pot": 72}
var hz := 60
var checks := 0
var failures := 0
var completed := 0
var events := {}
var warmup := 2
var contact := Vector3.ZERO
var chest := Vector3.INF # The player's at the last broken target


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, detail: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[LANE6] FAIL ", shot, " ", detail, " ", value)


func _mark(event: String) -> void:
	if event in ["target", "ground_target"]:
		chest = p1.bodies.Torso.global_position
	if not events.has(event):
		events[event] = []
	events[event].append(tick)


func _expect(event: String, frame: int) -> void:
	var ticks: Array = events.get(event, [])
	var actual := float(ticks[0]) * 30.0 / hz - warmup if ticks else -100.
	_check(ticks.size() == 1 and absf(actual - frame) <= 1, event + " at f%d" % frame, actual)


func _burst(kind: StringName) -> bool:
	for effect in arena.vfx._bursts:
		if effect.kind == kind:
			return true
	return false


func _run() -> void:
	await process_frame
	var rate := roundi(1 / root.get_process_delta_time())
	hz = rate if rate in [60, 120] else 60
	_check(root.world_3d.direct_space_state.get_class() == "JoltPhysicsDirectSpaceState3D", "Jolt")
	Engine.physics_ticks_per_second = hz
	await physics_frame
	for scenario in LENGTHS:
		await _replay(scenario)
		arena.free()
		await physics_frame
	Motion.directed_take = &""
	_check(completed == LENGTHS.size(), "completed shots", completed)
	print("[LANE6] %s %d Hz checks=%d failures=%d" % ["FAIL" if failures else "PASS", hz, checks, failures])
	quit(int(failures > 0))


func _replay(scenario: String) -> void:
	seed(42)
	events.clear()
	warmup = 10 if scenario in ["trunk_slide", "plank_jumps"] else 2
	_start_shot(scenario)
	if shot == "nunchaku":
		p1.combat_cue.connect(func(kind, point):
			if kind == &"hit":
				contact = point)
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	var lens: Array[Vector3] = []
	var pitch: Array[float] = []
	var floor_frame := -1
	var apex := 0
	var first_air := -1
	for f in range(-warmup, LENGTHS[shot]):
		if f >= 0:
			a.append(p1.pelvis.global_position)
			lens.append(arena.camera.global_position)
			if p2:
				b.append(p2.pelvis.global_position)
				pitch.append(p2.bodies.Torso.rotation_degrees.z)
			if not p1.grounded and first_air < 0:
				first_air = f
			if p1.grounded and first_air >= 0 and floor_frame < 0:
				floor_frame = f
			if floor_frame < 0 and a[f].y > a[apex].y:
				apex = f
			if f == 0 and shot in ["staff", "staff_duel", "clay_pot", "plank_jumps", "trunk_slide", "glade"]:
				_check(arena.hud is SoloHud and arena.hud.player_count == 1 and arena.hud.tutorial
						and not arena.hud.countdown, "single tutorial strip")
			match shot:
				"city_park":
					if f == 7:
						_check(not p2.grounded and p2.health == 94 and p2._motor_strength() <= .15
								and b[f].y >= b[4].y + .25 and _burst(&"park_hit"), "loose launch", b[f])
					if f in range(11, 29):
						_check(p2.knocked_down and p2.action == &"" and b[f].y < .35, "down f%d" % f, b[f])
					if f == 14:
						p2.press(&"kick", Vector2.LEFT)
					if f == 28:
						_check(b[11].x - b[4].x > .8 and not p2.direction_track.pose.is_empty()
								and _burst(&"down_guard"), "knockback and prone guard")
					if f == 35:
						_check(lens[f].x > lens[0].x + 1 and _burst(&"park_flash"), "tracking flash")
					if f == 44:
						_check(p2.held_by == p1 and b[f].y > a[f].y + .6, "P1 lifts P2", b[f])
				"glade":
					if f == 0:
						_check(arena.fighters.size() == 2 and targets.discs.size() == 5, "instructor and five discs")
					if f == 24 or f == 39:
						var shards := targets.find_children("*", "RigidBody3D", false, false)
						_check(shards.size() == 5 and targets.discs.size() == 4, "one broken wooden disc")
						for chip: RigidBody3D in shards:
							if f == 24:
								_check(chip.global_position.y > 1.12 and chip.linear_velocity.x < -2,
										"up and left", chip.global_position)
							else:
								# Prototype-grounded wood shards (bounce=0.40, gravity_scale=1.0)
								# remain in a bounded bounce over the left slope at 0.77 s.
								_check(chip.global_position.x < -4.12 and chip.global_position.y > 0.35
										and chip.global_position.y < 1.8 and chip.linear_velocity.length() < 6.5,
										"bounded bouncing fragments", [chip.global_position, chip.linear_velocity])
						var badge = arena.badges.tosses.back()
						_check(arena.badges.tosses.size() == 1 and badge.count == 1 and badge.origin == chest
								and badge.age > (.4 if f == 39 else .05), "one 1x out of the puncher's chest")
						_check(badge.label.global_position.y > chest.y + (1.5 if f == 39 else .5)
								and absf(badge.label.global_position.x - chest.x) < .001,
								"rising 1x", badge.label.global_position - chest)
					if f == 31:
						_check(_burst(&"target_break") and a[0].x - a[f].x > 2.4, "follow-up sparks and travel")
				"staff", "staff_duel":
					if f == 11:
						_check(not p2 and arena.fighters.size() == 1 and prop.continuous_cd, "solo staff and CCD")
						var model := prop.get_node("Model") as Node3D
						_check(model.scale.x == 1 and model.scale.y < .9 and model.scale.y == model.scale.z,
								"slim staff with full reach", model.scale)
						_check(absf(prop.rotation_degrees.z) < 14 and prop.get_node("Collision").global_position.y < .83,
								"knee-height sweep", prop.rotation_degrees.z)
					if f == 28:
						_check(absf(prop.rotation_degrees.z) > 15 and lens[f].y > lens[0].y + 1, "diagonal and rising camera")
					if f == 50:
						var badge = arena.badges.tosses.back()
						_check(p1._on_deck and badge and badge.count == 6 and badge.origin == chest
								and p1.held_prop == prop and _burst(&"staff_break"),
								"platform combo", badge.count if badge else 0)
					if f == 58 and shot == "staff":
						_check(not prop._thrown and not prop.holder and events.has("flat"), "first contact ends flight")
					if f == 69 and shot == "staff_duel":
						_check(p1.held_prop == prop, "extended hold")
					if f == LENGTHS[shot] - 1:
						_check(not prop._thrown and not prop.holder and targets.discs.is_empty()
								and events.has("flat"), "cast stops on deck")
				"plank_jumps":
					if f == 7:
						_check(not p2 and p1.grounded and p1.bodies.Torso.rotation_degrees.z < -23, "solo crouch")
					if f in range(15, 31):
						_check(absf(p1.bodies.Torso.rotation_degrees.z) < 78 and absf(lens[f].z - lens[f - 1].z) < .09,
								"controlled pitch and zoom", f)
					if f == 28:
						_check(not p1.grounded and a[f].y < a[21].y and p1.bodies.Torso.rotation_degrees.z < -45, "dive")
					if f == 35:
						_check(p1.grounded and p1._on_deck and a[f].x > 1, "right walkway reset")
					if f == 45:
						_check(not p1.grounded and a[f].y > a[38].y + 1.2 and lens[f].z < lens[0].z, "second launch")
				"trunk_slide":
					if f in range(9, 26):
						_check(a[f].y < a[f-1].y - .01, "no hover", f)
					if f == 21:
						_check(not p1.grounded and p1._wall_normal() < 0 and p1._velocity().y >= -6.5, "physical slide")
					if f == 34:
						_check(p1.grounded and p1._wall_normal(1.0) < 0 and absf(a[f].x - a[25].x) < .5
								and lens[f].z < .91 * lens[0].z and _burst(&"dust"), "lands at the trunk")
				"whale_restaurant":
					if f == 28:
						_check(p2.action != &"guard" and a[14].x - a[f].x > 2 and lens[0].z > 29, "unguarded approach")
					if f == 42:
						_check(not p2.grounded and b[f].y - b[33].y > p2.H and b[f].x < b[33].x, "left apex", b[f])
					if f == 52:
						_check(p2.grounded and p2.health == 88 and arena.hud.enemy_health > 0, "damaging juggle and landing")
					if f == 71:
						_check(a[f].x - b[f].x > 1.65 and lens[f].z > 28, "wide separated reset")
				"nunchaku":
					if f in [4, 12]:
						_check(absf(prop.angular_velocity.z) > 12 and _burst(&"whip_trail"), "pinned spin", f)
					if f == 22:
						_check(p2.health == 94 and absf(contact.y - b[f].y) < .65 and contact.y > b[f].y,
								"upper body hit", contact)
						_check(absf(pitch[f] - pitch[19]) >= 20 and absf(a[f].x - a[0].x) <= .15
								and absf(b[f].x - b[19].x) <= .15, "immediate planted recoil", pitch[f])
						_check(absf(arena.camera.rotation_degrees.z) > 13 and arena.camera.fov < 33, "roll and push")
					if f == 31:
						_check(absf(arena.camera.rotation.z) < .01 and p2.held_prop != null, "level and armed")
				"shuriken":
					if f == 1:
						_check(not p2 and arena.hud is SoloHud and not arena.hud.tutorial and arena.hud.player_count == 1
								and arena.hud.seconds_left > 0 and not arena.hud.thresholds.is_empty()
								and arena.hud.scores[0] == 1100, "Sharpshooter progress, score and timer")
					if f == 27:
						_check(arena.hud.scores[0] == 2020 and targets.discs.is_empty() and _burst(&"wood_dust")
								and targets.find_children("*", "RigidBody3D", false, false).size() == 5, "scored physical break")
				"clay_pot":
					if f == 10:
						_check(a[f].y < a[0].y * .75 and p1.hand_position().y < .48, "low reach")
					if f == 28:
						var load_center: Vector3 = prop.get_node("Collision").global_position
						_check(prop.holder == p1 and load_center.x > a[f].x + .32 and load_center.y > a[f].y,
								"carry ahead of chest", load_center)
					if f == 43:
						_check(_burst(&"pot_hit") and p2.health == 90 and p2.in_hitstun(), "ceramic flash and stagger")
					if f in [43, 52, 71]:
						var count := 0
						var rebound_x := 0
						var forward_x := 0
						var lively := 0
						for child in arena.get_children():
							if child is WeaponProp.Debris:
								for shard: RigidBody3D in child.find_children("*", "RigidBody3D", false, false):
									count += 1
									if f == 43:
										if shard.linear_velocity.x < -0.5:
											rebound_x += 1
										elif shard.linear_velocity.x > 0.0:
											forward_x += 1
										_check(shard.global_position.y > 0.0 and shard.linear_velocity.length() < 9.0,
												"bounded ceramic burst", [shard.global_position, shard.linear_velocity])
									elif f == 52:
										if shard.linear_velocity.length() > 0.5:
											lively += 1
										_check(shard.global_position.y > 0.0 and shard.global_position.y < 1.6
												and shard.linear_velocity.length() < 8.0,
												"bouncing ceramic", [shard.global_position, shard.linear_velocity])
									else:
										_check(shard.global_position.y > -0.05 and shard.global_position.y < 0.60
												and shard.linear_velocity.length() < 4.0,
												"settling ceramic", [shard.global_position, shard.linear_velocity])
						if f == 43:
							# pot_pair/pot_arc shatter fans curved shells both
							# back toward the thrower and forward past the victim.
							_check(rebound_x >= 1 and forward_x >= 1,
									"radial rebound debris", [rebound_x, forward_x])
						elif f == 52:
							_check(lively >= 3, "ceramic bounces past 0.33 s", lively)
						_check(count == 6, "six ceramic shards", count)
					if f == 52:
						_check(b[f].x - b[41].x > .85 and lens[f].z < .9 * lens[32].z,
								"recoil and camera push", b[f])
		for step in hz / 30:
			_drive()
			await physics_frame
	match shot:
		"city_park":
			_expect("punch", 5)
			_expect("block", 26)
			_expect("grab", 41)
		"glade":
			_expect("target", 16)
		"staff", "staff_duel":
			_expect("throw", 55 if shot == "staff" else 73)
			_check(first_air in range(14, 17) and apex in range(25, 32) and a[apex].y - a[0].y > 1.2 * p1.H
					and floor_frame in range(38, 42), "platform arc", [first_air, apex, floor_frame])
		"plank_jumps":
			_check(first_air in range(8, 11) and apex in range(16, 22) and floor_frame in range(31, 36)
					and a[apex].y - a[0].y > 1.5 * p1.H and a[apex].y - a[0].y < 2 * p1.H,
					"two-deck arc", [first_air, apex, floor_frame])
		"trunk_slide":
			_expect("slide", 18)
			_expect("land", 27)
			_check(floor_frame in range(26, 29), "first support", floor_frame)
		"whale_restaurant":
			_expect("launch", 33)
		"nunchaku":
			_expect("hit", 21)
		"clay_pot":
			_expect("pickup", 12)
			_expect("throw", 38)
			_expect("hit", 42)
			_check(events.get("hit") == events.get("shatter"), "same tick break")
	completed += 1
