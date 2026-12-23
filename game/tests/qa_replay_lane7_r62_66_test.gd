extends "res://tools/record_replay_qa.gd"
## Lane 7 regression test covering Reviews 63-66 (qa_044..047) and Wave 2B Batch 2 lows (qa_041, qa_043).
## Run at 60 Hz and 120 Hz via ./play.sh --headless --fixed-fps <rate> --script res://tests/qa_replay_lane7_r62_66_test.gd

const TARGETS := [41, 43, 44, 45, 46, 47]
var checks := 0
var failures := 0
var times := {}


func _check(ok: bool, label: String, value = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[LANE7] FAIL ", shot, " t=", float(tick) / maxi(steps, 1), " ", label, " ", value)


func _mark(event: String, detail := "") -> void:
	super(event, detail)
	var key := event + (" " + detail.get_slice(" ", 0) if detail else "")
	if not times.has(key):
		times[key] = []
	times[key].append(float(tick) / steps)


func _screen(p: Vector3) -> Vector2:
	return arena.camera.unproject_position(p) / root.get_visible_rect().size


func _has_burst(kind: StringName) -> bool:
	for effect in arena.vfx._bursts:
		if effect.kind == kind:
			return true
	return false


func _setup() -> void:
	await process_frame
	var hz := 120 if is_equal_approx(root.get_process_delta_time(), 1.0 / 120) else 60
	if root.world_3d.direct_space_state.get_class() != "JoltPhysicsDirectSpaceState3D":
		printerr("[LANE7] Requires Jolt")
		quit(1)
		return
	Engine.physics_ticks_per_second = hz
	if not _load_catalog():
		printerr("[LANE7] Failed to load catalog")
		quit(1)
		return
	await physics_frame
	for id in TARGETS:
		var name: String = catalog.find_key(id)
		_check(not name.is_empty(), "catalog entry qa_%03d" % id)
		await _run_shot(id, name, hz)
		if is_instance_valid(arena):
			arena.free()
		await physics_frame
	print("[LANE7] %s %d Hz checks=%d failures=%d" % [
		"FAIL" if failures else "PASS", hz, checks, failures])
	quit(int(failures > 0))


func _run_shot(id: int, name: String, hz: int) -> void:
	times.clear()
	_check(_start_shot(name), "start")
	var substeps := hz / 60
	var open_cam := arena.camera.global_position
	var max_cam := open_cam
	var p1_y_max := -INF
	var p2_y_max := -INF
	var p2_y_start := arena.fighters[1].pelvis.global_position.y
	var p2_y_at_hit := 0.0
	var p2_air_ticks := 0
	var p1_air_ticks := 0
	var p1_hit_flash_seen := false
	var p2_hit_flash_seen := false
	var fire_trail_ticks := 0
	var throw_v0 := Vector3.ZERO
	var kick_starburst_y := -INF
	var p2_torso_at_kick := INF
	var block_x_samples := {}
	var block_pushbacks := []
	var f80_flash_seen := false
	var max_z := 0.0

	match id:
		44:
			_check(open_cam.y < 2.2 * H, "opening camera framed on windmill base", open_cam)
			var p1_uv := _screen(arena.fighters[0].pelvis.global_position)
			_check(p1_uv.x > .08 and p1_uv.x < .92 and p1_uv.y > .1 and p1_uv.y < .95,
					"opening P1 visible on ground", p1_uv)
			_check(_has_burst(&"slam") and _has_burst(&"dive_burst"), "opening blue ground burst")
		45:
			_check(arena.hud.compact_strip and arena.hud.hide_timer and arena.hud.player_count == 1,
					"compact replay HUD mode")
			_check(is_equal_approx(arena.fighters[0].chi, 5.0), "5 filled chi orbs", arena.fighters[0].chi)
			_check(arena.vfx.tight_kicks, "tight rising kick starburst enabled")
			var daisy := arena.stage.to_global(Vector3(4.2, .6, 1.32))
			var daisy_uv := _screen(daisy)
			_check(daisy_uv.x > .62 and daisy_uv.x < .98 and daisy_uv.y > .40 and daisy_uv.y < .98,
					"foreground purple daisies framed on right", daisy_uv)
		46:
			_check(arena.hud.compact_strip and arena.hud.survival_bar and arena.hud.survival_counter == 187
					and arena.hud.enemy_health > .9, "Survival HUD with top bar and enemy HP bar")
			_check(arena.vfx.guard_scale < .75, "tightened blue block crescent", arena.vfx.guard_scale)
			var paper: ShaderMaterial = arena.stage.get_node("Scenery/paper").material_override
			var wlight: OmniLight3D = arena.stage.get_node("WindowLight")
			var lit_win := arena.stage.get_node_or_null("LitRightWindow") as Node3D
			_check(paper.get_shader_parameter("boost") > 1.2 and wlight.light_energy > 1.2 and lit_win != null,
					"City Park right-foreground window lit")
			if lit_win:
				var win_uv := _screen(lit_win.global_position)
				_check(win_uv.x > .55 and win_uv.x < .99 and win_uv.y > .20 and win_uv.y < .90,
						"lit window visible in frame", win_uv)
		47:
			_check(arena.hud.compact_strip and arena.hud.hide_timer and arena.hud.player_count == 1,
					"Tutorial HUD hides Player 1, 0, and timer")
			_check(is_equal_approx(arena.fighters[0].chi, 5.0), "5/5 filled blue chi orbs", arena.fighters[0].chi)
			var diff_mat: ShaderMaterial = arena.stage.get_node("Lens/Diffusion").material
			_check(diff_mat.get_shader_parameter("sky_bloom") > 1.2, "brightened Glade sky bloom")

	for step_i in 180 * substeps:
		_drive()
		await physics_frame
		var t := float(tick) / steps
		var a := arena.fighters[0]
		var b := arena.fighters[1]
		var cam := arena.camera.global_position
		max_cam = max_cam.max(cam)
		max_z = maxf(max_z, cam.z)
		match id:
			41:
				if times.has("weapon_hit staff") and times["weapon_hit staff"].size() == 1 and p2_y_at_hit == 0.0:
					p2_y_at_hit = b.pelvis.global_position.y
					p2_hit_flash_seen = p2_hit_flash_seen or _has_burst(&"park_hit")
				if p2_y_at_hit > 0.0:
					if t - times["weapon_hit staff"][0] <= 24.5:
						p2_y_max = maxf(p2_y_max, b.pelvis.global_position.y)
					if not b.grounded and step_i % substeps == 0:
						p2_air_ticks += 1
			43:
				if times.has("hit P1") and _has_burst(&"hit"):
					p1_hit_flash_seen = true
				if times.has("down P1"):
					p1_y_max = maxf(p1_y_max, a.pelvis.global_position.y)
					if not a.grounded and step_i % substeps == 0:
						p1_air_ticks += 1
			44:
				if arena.mode.thrower == 0:
					if throw_v0 == Vector3.ZERO and arena.mode.prop.linear_velocity.length() > 1.0:
						throw_v0 = arena.mode.prop.linear_velocity
					if _has_burst(&"fire_trail") and step_i % substeps == 0:
						fire_trail_ticks += 1
			45:
				if times.has("heavy_kick P1") and kick_starburst_y == -INF:
					for effect in arena.vfx._bursts:
						if effect.kind == &"kick" and effect.heavy:
							kick_starburst_y = effect.origin.y
							p2_torso_at_kick = b.bodies.Torso.global_position.y
			46:
				if times.has("block P2"):
					for bt in times["block P2"]:
						if not block_x_samples.has(bt):
							block_x_samples[bt] = b.pelvis.global_position.x
						elif absf(t - (bt + 12.0)) < 0.6 and block_pushbacks.size() < times["block P2"].size():
							block_pushbacks.append(b.pelvis.global_position.x - block_x_samples[bt])
				if t >= 158.0 and t <= 165.0 and _has_burst(&"park_hit"):
					f80_flash_seen = true

	match id:
		41:
			var wh: Array = times.get("weapon_hit staff", [])
			_check(p2_y_start > 2.5 * H and p2_y_at_hit > 0.0 and p2_y_at_hit < 1.3 * H,
					"P2 zipline descent onto dock", [p2_y_start, p2_y_at_hit])
			_check(wh.size() >= 2 and absf(wh[0] - 70.0) <= 2.0, "first staff hit at tick 70±2", wh)
			_check(wh.size() >= 2 and wh[1] >= 170.0 and wh[1] <= 180.0, "second staff hit near f=88", wh)
			_check(p2_hit_flash_seen, "orange impact flash on staff hit")
			_check(p2_y_max - p2_y_at_hit >= 2.5, "P2 launched >=2.5m within 24 ticks", p2_y_max - p2_y_at_hit)
			_check(p2_air_ticks >= 60, "P2 airborne >=60 ticks after staff hit", p2_air_ticks)
			_check(max_cam.x > open_cam.x + .5 * H, "camera pans with launched P2", [open_cam.x, max_cam.x])
		43:
			var down_t: Array = times.get("down P1", [])
			var ring_t: Array = times.get("recovery_ring P1", [])
			var rise_t: Array = times.get("rise P1", [])
			_check(times.has("hit P1") and not times.has("hit P2"), "P2 attacks P1 (victim identity fixed)")
			_check(p1_hit_flash_seen, "impact flashes on light hits")
			_check(down_t.size() >= 1 and absf(down_t[0] - 70.0) <= 2.0, "heavy_kick launch at tick 70±2", down_t)
			_check(p1_y_max >= 2.0 * H, "P1 apex >=2.0*H", p1_y_max / H)
			_check(p1_air_ticks >= 85, "P1 long floaty tumble airtime", p1_air_ticks)
			_check(ring_t.size() >= 1 and rise_t.size() >= 1 and ring_t[0] < rise_t[0],
					"recovery_ring fires mid-air before landing", [ring_t, rise_t])
			_check(max_cam.y > open_cam.y + 1.0 * H, "camera tracks vertically with airborne P1", [open_cam.y, max_cam.y])
		44:
			var bt: Array = times.get("ball_throw P1", [])
			_check(times.has("ball_pickup P1") and times.has("jump P1") and bt.size() >= 1,
					"ball_pickup + jump + ball_throw", times.keys())
			var pitch := rad_to_deg(atan2(throw_v0.y, absf(throw_v0.x)))
			_check(throw_v0.x < 0 and pitch >= 45.0, "steep diagonal throw across windmill blades", [throw_v0, pitch])
			_check(fire_trail_ticks >= 5, "thick golden-orange fire_trail emitted across blades", fire_trail_ticks)
		45:
			_check(kick_starburst_y >= p2_torso_at_kick,
					"rising kick starburst at upper chest (not knees/ground)", [kick_starburst_y, p2_torso_at_kick])
		46:
			_check(block_pushbacks.size() >= 2, "two blocked strikes sampled", block_pushbacks)
			for pb in block_pushbacks:
				_check(pb >= .35 * H, "visible guard pushback >= 0.35*H", pb / H)
			var hits: Array = times.get("hit P2", [])
			_check(hits.size() >= 1 and absf(hits[-1] - 160.0) <= 2.0, "final kick hits at f=80 (tick 160±2)", hits)
			_check(f80_flash_seen, "f=80 warm impact flash spawned")
			_check(arena.hud.survival_counter == 188 and arena.hud.enemy_health < 1.0,
					"Survival counter and enemy HP update on hit", [arena.hud.survival_counter, arena.hud.enemy_health])
			_check(arena.fighters[1].knocked_down, "final kick launches P2")
		47:
			_check(max_z < 8.5 * H, "closer Glade framing through carry jump", max_z / H)
			for cue in ["grab", "lift", "jump", "throw"]:
				_check(observed.has(cue), "preserved cue " + cue)
