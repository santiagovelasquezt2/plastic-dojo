extends "res://tools/record_gameplay_sbs.gd"
## Run the real recorder and Jolt contacts. All expectations are in visible
## 30 fps frames, after the standard recorder warmup.
const FRAMES := {"match": 150, "whale_restaurant": 72, "pot_pair": 27, "pot_arc": 57,
	"fish_arc": 48, "fish": 30, "firefly": 26}
var hz := 60
var checks := 0
var failures := 0
var completed := 0
var events := {}
var warmup: int
var contact_height := INF
var chest := Vector3.INF # Master Bao's at the contact


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_run.call_deferred()


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[LANE5A] FAIL ", shot, " ", label, " ", value)


func _mark(event: String) -> void:
	if not events.has(event):
		events[event] = []
	events[event].append(tick)


func _expect(event: String, frames: Array) -> void:
	var actual: Array = events.get(event, []).map(func(at): return roundi(float(at - 1) * 30 / hz) - warmup)
	_check(actual.size() == frames.size(), event + " count", actual)
	for i in mini(frames.size(), actual.size()):
		_check(absi(actual[i] - frames[i]) <= 1, event + " expected f%d" % frames[i], actual)


func _burst(kind: StringName) -> bool:
	for effect in arena.vfx._bursts:
		if effect.kind == kind:
			return true
	return false


func _counts() -> Array:
	return arena.badges.tosses.map(func(badge): return badge.count)


func _knee_flex() -> float:
	var thigh: float = p2.bodies.ThighL.rotation.z
	return absf(rad_to_deg(angle_difference(thigh, p2.bodies.ShinL.rotation.z)))


func _run() -> void:
	await process_frame
	# Godot consumes --fixed-fps before the script sees the arguments.
	# The plain headless invocation defaults to the 60 Hz pass.
	var rate := roundi(1.0 / root.get_process_delta_time())
	hz = rate if rate in [60, 120] else 60
	if root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt and 60 or 120 Hz")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	await physics_frame
	for scenario in FRAMES:
		await _replay(scenario)
		arena.free()
		await physics_frame
	Motion.directed_take = &""
	_check(completed == FRAMES.size(), "completed takes", completed)
	print("[LANE5A] %s %d Hz checks=%d failures=%d" % ["FAIL" if failures else "PASS", hz, checks, failures])
	quit(int(failures > 0))


func _replay(scenario: String) -> void:
	seed(42)
	events.clear()
	warmup = 26 if scenario == "pot_pair" else 2
	_start_shot(scenario)
	var pair := shot == "pot_pair"
	if shot in ["pot_pair", "pot_arc"]:
		contact_height = INF
		prop.struck.connect(func(body, point, _speed):
			if prop._thrown and body.get_parent() == p2:
				contact_height = absf(point.y - p2.bodies.Torso.global_position.y))
		p2.damaged_by.connect(func(_source, _amount): chest = p2.bodies.Torso.global_position)
	var lens: Array[Vector3] = []
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	var ball: Array[Vector3] = []
	var spin := 0.0
	var disc := Vector3.ZERO
	for f in range(-warmup, FRAMES[shot]):
		if f >= 0:
			lens.append(arena.camera.global_position)
			a.append(p1.pelvis.global_position)
			if p2:
				b.append(p2.pelvis.global_position)
			match shot:
				"match":
					ball.append(arena.mode.prop.global_position)
					if f == 0:
						_check(a[f].x < b[f].x and lens[f].z > 10 and arena.hud.banner == "", "wide opening")
					if f in [19, 29]:
						_check(arena.hud.banner == "Go!" and p2.action == &"guard", "shield and Go", f)
					if f == 34:
						_check(b[f].x - a[f].x > 5 and p1._projectiles.size() == 1, "ranged cast")
					if f == 41:
						_check(arena.hud.scores[0] == 10 and arena.hud.scores[1] == 5 and _burst(&"return_arc"), "scored return")
					if f == 76:
						_check(ball[56].x - ball[63].x > 4 and ball[71].x - ball[63].x > 3 and ball[76].x < ball[71].x,
								"orb crosses and returns", ball[76])
					if f == 121:
						var v := p2._velocity()
						_check(p2.knocked_down and v.x > 4 and v.y > 6 and not p1.knocked_down, "P2 launched right", v)
					if f == 134:
						_check(b[f].y > b[118].y + 1.5 and lens[f].x > lens[118].x + 1.2, "right canopy follow", lens[f])
				"whale_restaurant":
					spin = maxf(spin, absf(p2.bodies.Torso.rotation.z))
					if f in [0, 5, 10, 15]:
						_check(_burst(&"hit") and not p2.knocked_down, "guard impact", f)
					if f == 34:
						var v := p2._velocity()
						_check(v.x < -1 and v.y > 2 and b[f].x < b[0].x - .8, "basin launch", v)
					if f == 52:
						_check(lens[f].x < lens[19].x - .5 and lens[f].z < 11 and lens[f].z > 8, "medium left pan", lens[f])
						_check(spin < deg_to_rad(60) and not p2.knocked_down, "upright juggle", rad_to_deg(spin))
				"pot_pair", "pot_arc":
					var hit := 8 if pair else 41
					if f == 0:
						_check(arena.hud.player_count == 1 and arena.hud.tutorial and not arena.hud.countdown, "solo strip without timer")
						if pair:
							_check(lens[f].z > 10.5, "wide pair opening", lens[f])
					if pair and f in [0, 10, 17, 23]:
						var deck := arena.stage.to_global(Vector3(-.8, 1.5, 0))
						var bloom := arena.stage.to_global(Vector3(4.2, .6, 1.32))
						var view := root.get_visible_rect().size
						var plank := arena.camera.unproject_position(deck) / view
						var flowers := arena.camera.unproject_position(bloom) / view
						_check(plank.x > 0 and plank.x < .25 and plank.y < .5
								and flowers.x > .75 and flowers.x < 1 and flowers.y > .5 and flowers.y < 1,
								"left plank and right flowers", [f, plank, flowers])
					if f == hit + 2:
						_check(_burst(&"pot_hit") and not _burst(&"hit") and contact_height < .22, "compact chest flash", contact_height)
					if pair and f == hit + 4:
						_check(_burst(&"pot_hit"), "orange-gold shatter flash persists across frames")
					if f == hit + 6:
						_check(_knee_flex() > 70 and not p2.grounded, "airborne tuck", _knee_flex())
					if f == hit + 9:
						_check(_counts() == [2 if pair else 4] and arena.badges.tosses[0].origin == chest,
								"one lesson count out of Master Bao's chest", [_counts(), chest])
						_check(p2.knocked_down and p2._curl and b[f].x > b[hit].x + .13 and b[f].y > b[hit].y,
								"lifted curl", b[f] - b[hit])
						_check(lens[f].z > 8.9 if pair else lens[f].z < lens[32].z * .86, "impact framing", lens[f])
					if pair and f == hit + 13:
						var label: MeshInstance3D = arena.badges.tosses[0].label
						var path := label.global_position - chest
						_check(label.visible and path.y > 1.4 and path.y < 1.8 and absf(path.x) < .001,
								"2x still rises straight up", path)
					if pair and f == 23:
						_check(_burst(&"recovery_ring"), "recovery orb glow visible")
				"fish_arc":
					if f == 0:
						_check(arena.stage.scene_file_path == "res://scenes/stages/lion_temple.tscn",
								"Lion Temple stage", arena.stage.scene_file_path)
					if f == 3:
						_check(p1._on_deck and p2._on_deck and maxf(a[f].x, b[f].x) < 0 and minf(a[f].y, b[f].y) > 3,
								"left deck start")
						_check(lens[f].z < 8.5 and _burst(&"throw_trail"), "close opening streak", lens[f])
					if f == 19:
						_check(arena.mode.carrier == 1 and prop.freeze and prop.global_position.distance_to(p2.hand_position()) < .25, "hand carry")
					if f in [29, 37]:
						_check(not prop.freeze and arena.mode.thrower == 1 and _burst(&"throw_trail") and prop.linear_velocity.x > 5, "free fish and trail", f)
					if f == 42:
						var hoop: Node3D = arena.mode.basket
						_check(is_equal_approx(hoop.rotation.z, PI / 2) and arena.mode.scores[1] == 17, "side hoop scored")
						# Shows a white "Score!" under the HUD panel of the scorer and
						# nothing at the hoop (P2: x 444 to 517, y 104 to
						# 139 at 1280x720 for P2, and symmetrically under P1).
						var callout: Control = arena.mode.callout
						_check(callout.visible and callout.seat == 1 and callout.get_parent() == arena.hud
								and hoop.find_children("*", "Label3D", true, false).is_empty(), "score callout on the HUD, none at the hoop")
						var box: Rect2 = callout.box()
						_check(callout.text == "Score!" and callout.ink == Color.WHITE
								and absf(box.position.x - 444) < 4 and absf(box.end.x - 517) < 4
								and absf(box.position.y - 104) < 4 and absf(box.end.y - 139) < 4,
								"white Score! callout under the P2 panel", box)
				"fish":
					if f == 14:
						_check(prop.global_position.y > a[f].y + .72 and lens[f].z > 10, "high backswing in wide shot")
					if f == 22:
						var v := p2._velocity()
						_check(v.x < -3 and v.y > 2.15 * absf(v.x) and p2._motor_strength() <= .1, "steep loose slap", v)
					if f == 23:
						_check(_knee_flex() > 60, "slap folds the trailing leg", _knee_flex())
					if f == 26:
						_check(absf(p2.bodies.Torso.angular_velocity.z) > 3 and b[f].y > b[19].y + 1.4, "tumbling ascent")
				"firefly":
					if f == 4:
						_check(not p2 and targets.discs.size() == 1 and not arena.vfx._tracked.has(p1.get_instance_id())
								and absf(p1.bodies.Torso.rotation.z) < .35, "upright before glow")
					if f == 8:
						_check(arena.vfx._tracked.has(p1.get_instance_id()) and p1._velocity().x > 14, "powered dash")
					if f == 11:
						_check(a[f].x - a[4].x > 2 and p1._velocity().length() < 1 and _burst(&"firefly_burst"), "contact hold", p1._velocity())
					if f == 15 and not targets.discs.is_empty():
						disc = targets.discs[0].global_position
					if f == 19:
						# The centre of the five separating sectors follows the launch.
						var center := Vector3.ZERO
						for shard in targets.get_children():
							center += shard.global_position
						var offset := center / 5 - disc
						_check(targets.get_child_count() == 5 and offset.x > .25 and offset.y > .15
								and offset.y < offset.x, "disc breaks up and right", offset)
					if f == 21:
						_check(target_hits == 3 and targets.discs.is_empty(), "three-hit disc")
						_check(_counts() == [3], "one 3x for the third target", _counts())
						_check(a[f].x > a[11].x + 1 and p1._velocity().y < -8 and lens[f].y < 2.2, "dive to bridge", lens[f])
		for step in hz / 30:
			_drive()
			await physics_frame
	match shot:
		"match":
			_expect("down", [119])
		"whale_restaurant":
			_expect("hit", [0, 4, 9, 14, 23, 33])
			_expect("punch", [37, 40, 44])
		"pot_pair", "pot_arc":
			_expect("contact", [8 if pair else 41])
			_check(events.get("contact") == events.get("shatter") and events.has("recovery_ring"), "fracture and recovery")
		"fish_arc":
			_expect("score", [40])
		"fish":
			_expect("hit", [19])
			_expect("down", [21])
		"firefly":
			_expect("firefly_burst", [10, 13, 16])
	completed += 1
