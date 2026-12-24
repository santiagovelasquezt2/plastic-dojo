extends "res://tools/record_replay_qa.gd"
## ./play.sh --headless --fixed-fps 60 --script res://tests/qa_wave2b_harness_test.gd
## Repeat with 120. Append -- --all for full-length coverage of every cut.

# Play the judged cuts through the fall or get-up, even in the short suite.
const SMOKE := {
	38: 180, 39: 180, 40: 180, 65: 180,
	41: 180, 43: 180, 44: 180, 46: 180,
	45: 65, 47: 158, 53: 111, 70: 121, 60: 80, 63: 80,
}
const EXPECT := {
	38: ["block", "punch", "heavy_punch", "hit"],
	39: ["jump", "grab", "throw"],
	40: ["grab", "jump", "throw", "shatter"],
	41: ["pickup", "swing", "weapon_hit"],
	42: ["punch", "heavy_punch", "down"],
	43: ["kick", "heavy_kick", "down", "rise"],
	44: ["ball_pickup", "jump", "ball_throw"],
	45: ["punch", "kick"],
	46: ["kick", "block"],
	47: ["grab", "lift", "jump", "throw"],
	48: ["jump", "air_dive"],
	49: ["pickup", "drop"],
	50: ["lightning_ball", "down", "rise", "jump"],
	51: ["heavy_punch", "down", "rise"],
	52: ["heavy_kick", "ko"],
	53: ["pickup", "throw", "shatter"],
	54: ["jump", "air_kick", "kick"],
	55: ["punch", "kick"],
	56: ["jump", "air_kick"],
	57: ["grab", "lift", "throw"],
	58: ["heavy_punch", "down"],
	59: ["chi_charge", "slam", "down"],
	60: ["meditate", "chi_pulse", "jump"],
	61: ["punch", "kick", "ko"],
	62: ["hill", "kick", "punch"],
	63: ["hill", "grab", "throw"],
	64: ["hill", "jump", "kick"],
	65: ["punch", "kick"],
	66: ["kick", "ko", "pickup"],
	67: ["punch", "kick", "down"],
	68: ["ball_pickup", "ball_throw"],
	69: ["jump", "ball_pickup", "ball_throw", "redirect"],
	70: ["ball_pickup", "ball_throw", "ko"],
	71: ["ball_throw", "ko"],
	72: ["ball_throw", "redirect"],
	73: ["jump", "ball_throw"],
	74: ["ball_throw", "ko", "down"],
	75: ["ball_throw", "wall_bounce"],
}
var checks := 0
var failures := 0
var times := {}
var opening: Vector3
var contact: Vector3
var apex: Vector3
var first_deck: float
var previous_x: float


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[W2B] FAIL ", shot, " t=", float(tick) / maxi(steps, 1), " ", label)


func _setup() -> void:
	await process_frame
	# Godot consumes --fixed-fps. Default to 60 Hz for an ordinary
	# headless invocation, independent of the host's render cadence.
	var hz := 120 if is_equal_approx(root.get_process_delta_time(), 1.0 / 120) else 60
	if root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("Requires Jolt")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	if not _load_catalog() or catalog.size() != 38:
		printerr("[W2B] FAIL expected exactly 38 Wave 2B shot names")
		quit(1)
		return
	for id in range(38, 76):
		var key = catalog.find_key(id)
		_check(key != null and key != "" and EXPECT.has(id), "missing qa_%03d" % id)
		var setup: Array = SETUPS[id]
		_check(references[id].events == EXPECT[id], "catalog cues qa_%03d" % id)
		_check(ResourceLoader.exists("res://scenes/stages/%s.tscn" % setup[0]), "stage qa_%03d" % id)
		_check(setup[1].size() in [2, 4], "roster qa_%03d" % id)
	_check(not _start_shot("invalid_shot"), "accepted an unknown name")
	var full := "--all" in OS.get_cmdline_user_args()
	var runs := 0
	await physics_frame
	for name in catalog:
		var id: int = catalog[name]
		if not full and not SMOKE.has(id):
			continue
		times.clear()
		var started := _start_shot(name)
		_check(started, "start")
		if started:
			_check(arena.fighters.size() == SETUPS[id][1].size(), "fighter count")
			_check(arena.stage.scene_file_path == "res://scenes/stages/%s.tscn" % SETUPS[id][0], "stage")
			if id == 65:
				_check(arena.fighters.size() == 4 and arena.mode_name == "Deathmatch", "4P match")
			var frames: int = 180 if full else SMOKE[id]
			var judged := id in [38, 39, 40, 65]
			if judged:
				opening = arena.camera.global_position
				previous_x = opening.x
				first_deck = -1
				_sample()
			for i in frames * (hz / 60):
				_drive()
				await physics_frame
				if judged:
					_sample()
			if judged:
				_verify_events()
			_check(tick == frames * (hz / 60), "incomplete timeline")
			for cue in EXPECT[id]:
				_check(observed.has(cue), "missing " + cue)
			for fighter in arena.fighters:
				_check(fighter.pelvis.global_position.is_finite(), "non-finite pelvis")
			runs += 1
		if is_instance_valid(arena):
			arena.free()
		await physics_frame
	_check(runs == (38 if full else SMOKE.size()), "incomplete suite")
	print("[W2B] %s %d Hz resolved=%d ran=%d checks=%d failures=%d" % [
			"FAIL" if failures else "PASS", hz, catalog.size(), runs, checks, failures])
	quit(int(failures > 0))


# Capture confirmed contacts, including repeated hits on the same seat.
# Keep fractional 60 Hz ticks so a 120 Hz substep cannot hide a late cue.
func _mark(event: String, detail := "") -> void:
	super(event, detail)
	var key := event + " " + detail.get_slice(" ", 0)
	if not times.has(key):
		times[key] = []
	times[key].append(float(tick) / steps)


func _expect(key: String, at: float, tolerance := 2.0, index := 0) -> void:
	var actual: Array = times.get(key, [])
	_check(actual.size() > index and absf(actual[index] - at) <= tolerance,
			"%s expected near %s, got %s" % [key, at, actual])


func _verify_events() -> void:
	_check(not observed.has("respawn"), "unexpected full-lineup reset")
	match number:
		38:
			_expect("block P2", 28)
			_expect("block P2", 64, 2, 1)
			_expect("hit P2", 94)
			_expect("hit P2", 119, 2, 1)
			_check(not observed.has("recovery_ring") and not observed.has("ko"), "counter became a ring-out")
		39:
			_expect("jump P1", 35)
			_expect("grab P1", 70)
			_expect("throw P2", 141)
			_expect("ledge_fall P2", 166, 4)
			_check(first_deck >= 148 and first_deck <= 156, "first deck contact at %s" % first_deck)
		40:
			_expect("grab P1", 21)
			_expect("lift P1", 31)
			_expect("throw P2", 99)
			_expect("shatter gold_pot", 106, 3)
			_expect("recovery_ring P2", 130, 6)
			_check(not observed.has("double_jump") and not observed.has("down"), "extra hop or down")
		65:
			_expect("ko P2", 15)
			_expect("hit P4", 34)
			_expect("ko P4", 72)
			_expect("hit P2", 94, 2, 1)
			# Reference-timed 0.16 s dwell + flat skid bleed rises ~29 ticks after
			# heavy_kick (94 -> 123; ring fires at clip tick 3 / 127) vs old 140.
			_expect("rise P2", 123, 6, 1)
	if number in [39, 40]:
		_check(not observed.has("wall_slam") and not observed.has("smoke"), "unwarranted wall impact")
		_check(times.get("hit P2", []).size() == 1 and arena.fighters[1].health == 86, "extra throw damage")


func _screen(p: Vector3) -> Vector2:
	return arena.camera.unproject_position(p) / root.get_visible_rect().size


func _has_burst(kind: StringName, point: Vector3) -> bool:
	for effect in arena.vfx._bursts:
		if effect.kind == kind and effect.origin.distance_to(point) < H:
			return true
	return false


func _sample() -> void:
	var time := float(tick) / steps
	var a := arena.fighters[0]
	var b := arena.fighters[1]
	var p := a.pelvis.global_position
	var q := b.pelvis.global_position
	var scale_y := _screen(p).y - _screen(p + Vector3.UP * H).y
	var camera := arena.camera.global_position
	for fighter in arena.fighters:
		for part in [fighter.pelvis, fighter.bodies.Head]:
			var uv := _screen(part.global_position)
			_check(uv.x >= .1 and uv.x <= .9 and uv.y >= .1 and uv.y <= .9,
					"%s cropped at %s" % [fighter.name, uv])
	match number:
		38:
			_check(scale_y < .18, "tight bridge camera")
			if time >= 21 and time <= 79:
				var guard: CombatVFX.Effect = arena.vfx._tracked.get(b.get_instance_id())
				var right := a.bodies.Torso.global_position.x
				var left := b.bodies.Torso.global_position.x
				_check(right - left > .35 * H and b.facing == 1 and guard != null
						and guard.origin.x > left and guard.origin.x < right and absf(guard.angle) < .05,
						"guard outside the contact gap")
			if time == 117:
				contact = q
				apex = q
			if time >= 118 and q.y > apex.y:
				apex = q
			if time == 98:
				_check(_has_burst(&"hit", q), "jab flash")
			if time == 144:
				_check(b.knocked_down and b._curl and b._motor_strength() <= .2, "missing airborne curl")
			if time == 178:
				_check(apex.y - contact.y >= 2.5 * H and absf(apex.x - contact.x) <= 3 * H, "flat launch")
				_check(b.grounded and b._on_deck and q.x < -3.2 * H and b.health >= 90, "missed left landing")
		39:
			# v1 closed to 3.75–5.4 H in depth. Keep the stairs and the
			# lower right building in view even at the tightest point.
			_check(scale_y <= .17 and is_zero_approx(arena.camera.global_rotation.z)
					and _screen(Vector3(2.1, 2.65, 0) * H).x < .97, "tight or tilted balcony camera")
			if time == 34:
				_check(a.grounded and p.x > -3.5 * H, "approach on lower rock")
			if time >= 36 and time <= 55:
				_check(a._jumping and not a.grounded, "shortened jump")
			if time >= 59 and time <= 69:
				_check(a._on_deck and a.grounded and absf(a.bodies.Torso.rotation_degrees.z) <= 15,
						"late landing or grab lunge")
			if time == 118:
				_check(a.carrying == b and _has_burst(&"hit", q), "missing lift flash")
			if time == 130:
				_check(b.held_by == a and q.y - p.y < .75 * H, "overextended lift")
			if b._throw_flight and b.grounded and b._on_deck and first_deck < 0:
				first_deck = time
			if time == 160:
				_check(b.grounded and b._on_deck and q.y >= 3.92 * H and q.x >= -3.236 * H
						and b._velocity().x < -1, "missed lip slide")
			if time == 178:
				_check(not b.grounded and q.y < 3.9 * H and _has_burst(&"mist", q), "missing trailing fall")
		40:
			if time >= 62 and time <= 95:
				_check(a.grounded and a._on_deck and a.carrying == b and p.y > 2.8 * H, "late carry landing")
			if time == 101:
				_check(b._velocity().y > 0 and b._velocity().x > 0, "flat release")
			if time >= 100:
				_check(b._throw_flight and not b.grounded and not b._wall_slammed
						and b._hit_state == ActiveRagdollFighter.HitTier.LAUNCH, "lost airborne tumble")
			if time == 106:
				_check(q.x > 5.85 * H and q.y > 4 * H, "did not clear right railing")
			if time == 130:
				_check(q.x > 5.85 * H and _has_burst(&"recovery_ring", q), "missing airborne ring")
			if time == 178:
				_check(q.y < H and camera.x > opening.x + 2 * H and camera.z > opening.z * 1.2, "lost fall")
		65:
			var c := arena.fighters[2]
			var d := arena.fighters[3]
			var r := c.pelvis.global_position
			var s := d.pelvis.global_position
			_check(scale_y > .05 and scale_y < .075 and camera.x <= previous_x, "wide left pan")
			previous_x = camera.x
			_check(r.y > maxf(p.y, q.y) + 3 * H and r.x > maxf(p.x, q.x) + H, "ground pileup")
			if time == 0:
				_check(p.x < q.x and q.x < 0 and r.x > 0 and r.x < s.x
						and p.distance_to(q) < .65 * H and r.distance_to(s) < .65 * H, "opening pairs")
				_check(absf(_screen(p).y - _screen(r).y - .35) < .04, "branch screen height")
			if time == 26:
				_check(arena.mode.score_for(0) == 1 and arena.hud.scores == PackedInt32Array([1, 0, 0, 0]),
						"missing P1 lead")
			if time == 36:
				_check(c._on_deck and d._on_deck and _has_burst(&"punch", s), "upper strike")
				_check(_has_burst(&"hit", s), "upper flash")
			if time == 72:
				_check(c._on_deck and arena.mode.score_for(2) == 1 and _has_burst(&"kick", s), "upper KO")
			if time == 92:
				contact = q
			if time == 96:
				_check(_has_burst(&"kick", q) and b.knocked_down, "ground burst")
			if time == 116:
				_check(c.grounded and c._on_deck and not c.knocked_down and not d._on_deck
						and s.y < r.y - H, "P3 did not hold the branch alone")
				_check(b.knocked_down and b.grounded and q.y < .35 * H and q.x - contact.x >= 1.5
						and absf(b.bodies.Torso.global_basis.y.x) > .9, "missing horizontal knockdown")
			if time == 178:
				_check(camera.x < opening.x - H and not b.knocked_down and p.distance_to(q) > H, "late pileup")
				for fighter in arena.fighters:
					_check(not fighter._visuals.is_empty(), "stuck in hitstop")
