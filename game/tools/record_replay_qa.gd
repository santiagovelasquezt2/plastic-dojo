extends SceneTree
## Wave 2B. Run with --fixed-fps 60 (or 120) --script res://tools/record_replay_qa.gd
## -- <shot_name>. Movie duration is controlled by --quit-after.
const DEFAULT_CATALOG := "res://../logs/qa/catalog.json"
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const H := ActiveRagdollFighter.H
# The branch is 2.4 stage units above the roots. In the wide opening that
# spans about a third of the picture, with a fighter occupying only 1/16.
const GLADE_SCALE := 2.2

# Stable render keys predate the video audit. Only the numeric ID selects a
# timeline. Positions are sole coordinates in stage-local fighter heights.
const CITY := [Vector2(-.45, 0), Vector2(.07, 0)]
const SHED := [Vector2(2.1, -.19), Vector2(2.62, -.19), Vector2(4.25, 1.03), Vector2(4.78, .96)]
const SETUPS := {
	38: ["ninja_hideout", [Vector2(.12, 0), Vector2(-.55, -.03)]],
	39: ["ninja_hideout", [Vector2(-4.05, 1.92), Vector2(-1.72, 3.88)]],
	40: ["ninja_hideout", [Vector2(1.74, .12), Vector2(2.26, .12)]],
	41: ["whale_restaurant", [Vector2(-2.6, 0), Vector2(-3.3, 2.85)]],
	42: ["whale_restaurant", [Vector2(-1.47, 2.64), Vector2(-3.42, 0)]],
	43: ["whale_restaurant", [Vector2(-.22, 0), Vector2(.42, 0)]],
	44: ["windmill", [Vector2(1.94, -.18), Vector2(-.35, 3.52)]],
	45: ["glade", [Vector2(2.92, .2), Vector2(2.4, .18)]],
	46: ["city_park", [Vector2(-1.15, 0), Vector2(.15, 0)]],
	47: ["glade", [Vector2(2.5, .18), Vector2(3.02, .2)]],
	48: ["glade", [Vector2(1.68, 2.43), Vector2(3.05, .2)]],
	49: ["glade", [Vector2(-.75, .02), Vector2(.68, .08)]],
	50: ["city_park", [Vector2(1.65, 0), Vector2(-1.35, 0)]],
	51: ["city_park", CITY],
	52: ["city_park", [Vector2(1.35, 0), Vector2(1.87, 0)]],
	53: ["glade", [Vector2(.45, .05), Vector2(2.4, .18)]],
	54: ["city_park", [Vector2(.35, 0), Vector2(1.75, 0)]],
	55: ["windmill", [Vector2(-3.8, .02), Vector2(-3.28, 0), Vector2(2.6, -.19), Vector2(4.2, 1.03)]],
	56: ["windmill", [Vector2(-3.8, .02), Vector2(5.35, -.18), Vector2(-4.4, .04), Vector2(5.88, 3.5)]],
	57: ["windmill", [Vector2(4.88, -.19), Vector2(-4.5, .04), Vector2(-3.95, .03), Vector2(4.36, -.19)]],
	58: ["windmill", SHED],
	59: ["windmill", [Vector2(2.75, -.19), Vector2(3.92, 1.08), Vector2(1.26, -.18), Vector2(2.01, -.19)]],
	60: ["windmill", [Vector2(4.65, -.19), Vector2(5.44, -.19), Vector2(3, 1), Vector2(3.5, -.19)]],
	61: ["windmill", [Vector2(1.75, -.18), Vector2(2.27, -.19), Vector2(-1.4, -.09), Vector2(-.7, -.12)]],
	62: ["city_park", [Vector2(-2.45, 0), Vector2(.23, 0)]],
	63: ["city_park", [Vector2(-.77, 0), Vector2(-1.29, 0)]],
	64: ["city_park", [Vector2(-2.8, 0), Vector2(.15, 0)]],
	65: ["glade", [Vector2(-1.86, .05), Vector2(-1.34, .05), Vector2(3.55, 5.33), Vector2(4.07, 5.38)]],
	66: ["glade", [Vector2(1.5, .17), Vector2(-1.85, .05), Vector2(2.04, .18), Vector2(-2.37, .09)]],
	67: ["glade", [Vector2(.62, .07), Vector2(.1, .01), Vector2(-2.7, .15), Vector2(-1.6, 1.54)]],
	68: ["whale_restaurant", [Vector2(-1.4, 0), Vector2(3.6, 0), Vector2(-4.64, 0), Vector2(.75, 0)]],
	69: ["whale_restaurant", [Vector2(3.65, 0), Vector2(-3.3, 0), Vector2(-4.6, 0), Vector2(-1.55, 0)]],
	70: ["whale_restaurant", [Vector2(2.45, 0), Vector2(3.94, 0), Vector2(-6.75, 3.58), Vector2(4.41, 1.9)]],
	71: ["whale_restaurant", [Vector2(-1.35, 0), Vector2(3.5, 0), Vector2(-3.86, 0), Vector2(-2.48, 0)]],
	72: ["glade", [Vector2(2.45, .18), Vector2(-2.65, .14), Vector2(1.65, 2.42), Vector2(.94, 2.34)]],
	73: ["glade", [Vector2(1.2, .14), Vector2(2.85, .19), Vector2(.48, .05), Vector2(-1.4, 1.52)]],
	74: ["glade", [Vector2(-1.75, .05), Vector2(1.45, .17), Vector2(2.85, .19), Vector2(-1.45, 1.52)]],
	75: ["glade", [Vector2(-2.55, .12), Vector2(2.5, .18), Vector2(-3.15, .22), Vector2(1.4, 2.4)]],
}

var catalog := {}
var arena: Arena
var shot: String
var number: int
var tick: int
var steps: int
var observed := {}
var down := {}
var references := {}
var ball_vx := 0.0
var ball_prev := Vector3.INF
var ball_slowed := false
var staff_hits := 0
var launch_applied := false
var block_pause := 0
var block_slide := 0
var lineup: ActiveRagdollFighter
var balcony_pot: WeaponProp


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_setup.call_deferred()


func _setup() -> void:
	await process_frame
	var rate := roundi(1.0 / root.get_process_delta_time())
	if rate in [60, 120]:
		Engine.physics_ticks_per_second = rate
	var args := OS.get_cmdline_user_args()
	if not _load_catalog() or args.size() != 1 or not _start_shot(args[0]):
		printerr("Expected one Wave 2B shot_name after --, got ", args)
		quit(1)
		return
	physics_frame.connect(_drive)


func _load_catalog() -> bool:
	var catalog_path := OS.get_environment("QA_CATALOG")
	if catalog_path.is_empty():
		catalog_path = ProjectSettings.globalize_path(DEFAULT_CATALOG).simplify_path()
	var entries = JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
	if not entries is Array:
		return false
	catalog.clear()
	references.clear()
	for entry in entries:
		if entry.wave == "Wave 2B":
			var id := int(entry.id.get_slice("_", 1))
			if not SETUPS.has(id) or catalog.has(entry.shot_name) or id in catalog.values():
				return false
			var setup: Array = SETUPS[id]
			var count: int = setup[1].size()
			if entry.stage.to_snake_case() != setup[0] or entry.get("player_count") != count \
					or entry.get("mode", "") not in Arena.MODES and entry.get("mode", "") not in ["Tutorial", "Survival"] \
					or entry.fighters != "%dP %s" % [count, entry.mode]:
				printerr("Wave 2B reference mismatch: ", entry.id)
				return false
			references[id] = entry
			catalog[entry.shot_name] = id
	return catalog.size() == SETUPS.size()


func _start_shot(name: String) -> bool:
	if not catalog.has(name):
		return false
	shot = name
	number = catalog[name]
	var setup: Array = SETUPS[number]
	steps = Engine.physics_ticks_per_second / 60
	tick = 0
	down.clear()
	observed.clear()
	ball_vx = 0
	ball_prev = Vector3.INF
	ball_slowed = false
	staff_hits = 0
	launch_applied = false
	block_pause = 0
	block_slide = 0
	seed(42)
	var entry: Dictionary = references[number]
	arena = MATCH.instantiate()
	arena.player_count = int(entry.player_count)
	# Use the duel rules for the two-actor lesson and Survival takes. Only
	# the learner has a HUD in these clips. The second actor is scripted.
	if entry.mode == "Tutorial":
		arena.outfits = arena.outfits.duplicate()
		arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
	elif entry.mode != "Survival":
		arena.mode_name = entry.mode
	arena.select_stage(load("res://scenes/stages/%s.tscn" % setup[0]))
	if number in [55, 57, 58, 59, 60, 61]:
		# A sail touches a fighter in these Windmill takes. They were timed
		# when the sail contacts led the drawn sails by 38.7 degrees: the
		# contacts were the mirror image of the sails (M1, cOZJkHw1MEw at
		# about 107 s). The contacts are now on the drawn sails. Hold the
		# rotor at that phase, so that each take keeps its contact timing.
		# At the opening pose a sail end crosses P3's head in take 60 at
		# frame 11, before its jump at frame 35.
		arena.stage.opening_degrees = 38.7
	if number == 65:
		arena.stage.scale *= GLADE_SCALE
		arena.stage.kill_x *= GLADE_SCALE
	# Glade rewrites its outside seats in _ready. Stage.ready fires after
	# that change and before the match creates its fighters and camera.
	arena.stage.ready.connect(_place.bind(setup[1]), CONNECT_ONE_SHOT)
	root.add_child(arena)
	current_scene = arena
	if entry.mode in ["Tutorial", "Survival"]:
		arena.hud.player_count = 1
		arena.hud.countdown = entry.mode == "Survival"
	arena.camera.hold_opening = false
	if number in [38, 39, 40, 41, 43, 44, 45, 46, 47, 65]:
		arena.camera.set_physics_process(false)
		_frame_replay(0)
		arena.camera.reset_physics_interpolation()
	_mark("start", "%s %dP %s %dHz" % [setup[0], arena.player_count, entry.mode, steps * 60])
	_watch_lineup()
	var first := arena.fighters[0]
	match number:
		38:
			# The bridge exchange only chips the defender's life bar.
			var defender := arena.fighters[1]
			defender.damaged_by.connect(func(_source, amount): defender.health += roundi(amount * 2.0 / 3))
		39, 40:
			first.overhead_grab = true
			first.audio_cue.connect(_balcony_release)
			if number == 40:
				_loose("clay_pot", Vector3(-.15, .24, 0) * H)
				balcony_pot = _loose("gold_pot", Vector3(5.7, 2.89, 0) * H)
		65:
			var fog: Environment = arena.stage.get_node("WorldEnvironment").environment
			fog.fog_depth_begin *= GLADE_SCALE
			fog.fog_depth_end *= GLADE_SCALE
			arena.fighters[1].health = 6
			arena.fighters[3].health = 14
			for i in 4:
				arena.fighters[i].facing = 1 if i % 2 == 0 else -1
				arena.fighters[i].chi = 0
		41:
			_loose("staff", first.position + Vector3(.72, .18, 0))
			var entry_foe := arena.fighters[1]
			entry_foe.facing = -1
			for part in entry_foe._parts:
				part.gravity_scale = 0.0
				part.linear_velocity = Vector3(8.6, -7.2, 0)
		43:
			first.facing = 1
			arena.fighters[1].facing = -1
		44:
			arena.mode.scores = PackedInt32Array([10, 5])
			arena.fighters[1].chi = 5
		45:
			arena.hud.compact_strip = true
			arena.hud.hide_timer = true
			first.chi = 5
			arena.vfx.tight_kicks = true
		46:
			arena.hud.compact_strip = true
			arena.hud.survival_bar = true
			arena.hud.survival_fill = .14
			arena.hud.survival_counter = 187
			arena.hud.enemy_health = 1.0
			arena.mode.remaining = 569.5
			first.chi = 4.2
			arena.vfx.guard_scale = .62
			_light_city_park_window()
		47:
			arena.hud.compact_strip = true
			arena.hud.hide_timer = true
			first.chi = 5
			var diffusion := arena.stage.get_node("Lens/Diffusion") as CanvasItem
			diffusion.material = diffusion.material.duplicate()
			diffusion.material.set_shader_parameter("sky_bloom", 1.48)
			var env: Environment = arena.stage.get_node("WorldEnvironment").environment
			env.fog_light_energy = 1.15
			arena.stage.get_node("Sun").light_energy = 1.85
		49:
			_loose("staff", first.position + Vector3(.72, .18, 0))
		53:
			_loose("clay_pot", first.position + Vector3(1.08, .37, 0))
		66:
			arena.fighters[3].health = 7
		42:
			_loose("staff", Vector3(-4.45, .18, 0) * H)
		50:
			arena.fighters[1].chi = 3
		52, 61:
			arena.fighters[1].health = 12 if number == 52 else 21
		59:
			arena.fighters[3].chi = 3
		60:
			first.health = 40
			first.chi = 3
	if arena.mode_name == "Dodgeball":
		var thrower := arena.fighters[_ball_seat()]
		var dir := -1 if number in [68, 69, 72, 73] else 1
		var offset := Vector3(-.32, .25, 0) if number == 44 else Vector3(.52 * dir, .31, 0)
		arena.mode.origin = thrower.position + offset
		arena.mode.reset_prop()
		if number == 44:
			# Seed the bright blue chi/dodgeball burst on the ground for the opening frame.
			var burst_pos: Vector3 = arena.mode.origin
			var dome: CombatVFX.Effect = arena.vfx._spawn(&"slam", burst_pos)
			dome.frame = 3.0
			var bloom: CombatVFX.Effect = arena.vfx._spawn(&"dive_burst", burst_pos)
			bloom.frame = 4.0
			arena.vfx.lightning_arc(burst_pos, burst_pos + Vector3(.2, .9, 0))
			arena.mode.prop.trail.material_override.albedo_color = Color("ff9e2c")
			arena.mode.prop.trail.scale = Vector3(2.2, 1.6, 1)
	return true


func _light_city_park_window() -> void:
	var paper := arena.stage.get_node_or_null("Scenery/paper") as MeshInstance3D
	if paper and paper.material_override is ShaderMaterial:
		paper.material_override.set_shader_parameter("boost", 1.65)
	var window_light := arena.stage.get_node_or_null("WindowLight") as OmniLight3D
	if window_light:
		window_light.light_energy = 1.85
	var pane := MeshInstance3D.new()
	pane.name = "LitRightWindow"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.30, 0.62)
	pane.mesh = quad
	pane.position = Vector3(3.365, 1.00, 0.945)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("fff5d1")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pane.material_override = mat
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.stage.add_child(pane)
	var spill := MeshInstance3D.new()
	spill.name = "LitRightWindowHalo"
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(0.95, 1.35)
	spill.mesh = halo_quad
	spill.position = Vector3(3.365, 1.00, 0.96)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(.5, .5)
	grad.fill_to = Vector2(1.0, .5)
	grad.gradient = Gradient.new()
	grad.gradient.colors = PackedColorArray([Color("ffe7a0", .65), Color("ffcf70", .0)])
	halo_mat.albedo_texture = grad
	spill.material_override = halo_mat
	spill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.stage.add_child(spill)


func _watch_lineup() -> void:
	down.clear()
	lineup = arena.fighters[0]
	for i in arena.player_count:
		var player := arena.fighters[i]
		arena._stances[i].release()
		player.combat_cue.connect(_cue.bind(player))
		player.impact.connect(_impact.bind(player))
		player.prop_thrown.connect(_ball_throw.bind(player))


func _place(points: Array) -> void:
	var center := Vector2.ZERO
	for i in points.size():
		var pos: Vector2 = points[i]
		arena.stage.get_node("SpawnP%d" % (i + 1)).global_position = Vector3(pos.x, pos.y, 0) * H
		center += pos
	center /= points.size()
	arena.stage.get_node("Camera3D").global_position = Vector3(center.x, center.y + .93, 5.6) * H


func _loose(kind: String, at: Vector3) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	item.position = at
	arena.add_child(item)
	item.picked_up.connect(func(who): _mark("pickup", "%s %s" % [who.name, kind]))
	item.released.connect(func(_v): _mark("throw" if item._thrown else "drop", kind))
	item.shattered.connect(func(_at, _force): _mark("shatter", kind))
	item.combat_cue.connect(func(cue, at):
		if cue == &"hit":
			_mark("weapon_hit", kind)
			if number == 41 and kind == "staff":
				_on_staff_impact(at))
	return item


func _mark(event: String, detail := "") -> void:
	observed[event] = true
	print("[SBS] %s %.1f %s" % [shot, float(tick) / steps, event], " " + detail if detail else "")


func _once(event: String, detail := "") -> void:
	if not observed.has(event):
		_mark(event, detail)


func _on_staff_impact(point: Vector3) -> void:
	staff_hits += 1
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	arena.vfx.trigger(&"park_hit", p2.bodies.Torso.global_position.lerp(point, .35))
	arena.vfx.trigger(&"hit", point)
	_hold_contact(p1)
	if staff_hits == 1:
		p2.health = maxi(p2.health - 18, 20)
		p2._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
		p2.knocked_down = true
		p2.grounded = false
		p2._hit_clock = 73
		p2._curl = true
		p2._caught_sole = true
		p2._drop_time = 1.4
		p2._launch_follow = Vector3.ZERO
		p2._launch(Vector3(1.65, 10.2, 0))
		p2._tumble(-5.2)
		for part in p2._parts:
			part.gravity_scale = 17.0 / p2._world_gravity


func _cue(kind: StringName, point: Vector3, player: ActiveRagdollFighter) -> void:
	if number == 38 and kind == &"block":
		player._push(Vector3.LEFT * 2.45)
	if number == 46 and kind == &"block":
		player._push(Vector3.RIGHT * 6.5)
		arena.fighters[0]._push(Vector3.LEFT * 2.1)
		block_pause = 10
		block_slide = 8
	if number == 46 and kind == &"kick" and player == arena.fighters[0] and tick >= 145 * steps:
		var contact_pt := point.lerp(arena.fighters[1].bodies.Torso.global_position, .5)
		arena.vfx.trigger(&"park_hit", contact_pt)
		arena.vfx.trigger(&"hit", contact_pt)
		arena.hud.survival_counter = 188
		arena.hud.survival_fill = .16
	if number == 45 and kind == &"kick" and player.action == &"heavy_kick":
		var chest := arena.fighters[1].bodies.Torso.global_position + Vector3(0, .22, 0)
		for i in range(arena.vfx._bursts.size() - 1, -1, -1):
			var effect: CombatVFX.Effect = arena.vfx._bursts[i]
			if effect.kind == &"kick":
				effect.origin = chest
				break
	if number == 43 and kind in [&"punch", &"kick"] and player == arena.fighters[1]:
		var hit_pt := arena.fighters[0].bodies.Torso.global_position.lerp(point, .35)
		arena.vfx._spawn(&"park_hit" if player.action == &"heavy_kick" else &"hit", hit_pt)
	if number == 39 and kind == &"grab":
		# Turn into the lift, so the held rig doesn't flip at release.
		player.facing = -1
	if number == 65 and kind == &"ko" and player == arena.fighters[3]:
		player._push(Vector3.RIGHT * 3.1)
	if number == 65 and kind in [&"punch", &"kick"]:
		_hold_contact(player)
		_hold_contact(arena.fighters[3 if player == arena.fighters[2] else 1])
		if player == arena.fighters[2]:
			arena.vfx._spawn(&"hit", point)
	elif number == 38 and kind == &"punch" and player.action == &"punch":
		arena.vfx._spawn(&"hit", point)
	if kind not in [&"whoosh", &"dust", &"plastic_clack", &"hit"]:
		_mark(kind, player.name)


func _hold_contact(player: ActiveRagdollFighter) -> void:
	# Hold the pair's visual poses for two 60 Hz ticks. The camera, Jolt
	# and the other pair keep moving, preserving both outgoing impulses.
	player._sync_visuals()
	var bindings := player._visuals.duplicate()
	player._visuals.clear()
	for i in 2 * steps + 1:
		await physics_frame
	if is_instance_valid(player):
		player._visuals.assign(bindings)


func _impact(_ko: bool, player: ActiveRagdollFighter) -> void:
	_mark("hit", "%s hp %d" % [player.name, player.health])


func _ball_throw(_direction: Vector3, player: ActiveRagdollFighter) -> void:
	_mark("ball_throw", player.name)


# Observe actual game state, not requested inputs. Respawns replace the entire
# lineup, so sample live seats rather than retaining references across a KO.
func _observe() -> void:
	if not is_instance_valid(lineup):
		_mark("respawn")
		_watch_lineup()
		if number == 66:
			_loose("clay_pot", arena.fighters[1].position + Vector3(1.08, .37, 0))
	for actor in arena.fighters:
		# LAUNCH uses the same passive joints as a prone throw, but the
		# airborne throw has no down/slide beat until it finds support.
		var airborne := actor._throw_flight and actor._hit_state == ActiveRagdollFighter.HitTier.LAUNCH and not actor.grounded
		var prone := actor.knocked_down and not airborne
		if prone != down.get(actor.name, false):
			down[actor.name] = prone
			_mark("down" if prone else "rise", actor.name)
		if actor._throw_flight:
			_once("throw", actor.name)
		if actor.carrying and actor.action == &"":
			_once("lift", actor.name)
		if actor._weapon_clock >= 0 and actor.held_prop:
			_once("swing", actor.held_prop.kind)
		if actor._jumping:
			_once("jump", actor.name)
		if actor._air_take >= 0 and actor.action != &"":
			_once("air_" + String(actor.action), actor.name)
		if not actor._projectiles.is_empty():
			_once("lightning_ball", actor.name)
		if actor.action in [&"heavy_kick", &"heavy_punch", &"meditate"]:
			_once(actor.action, actor.name)
	if arena.mode_name == "Dodgeball":
		if arena.mode.carrier >= 0:
			_once("ball_pickup", arena.fighters[arena.mode.carrier].name)
		elif arena.mode.thrower >= 0:
			var vx: float = arena.mode.prop.linear_velocity.x
			if ball_vx * vx < 0:
				_once("redirect" if observed.has("block") else "wall_bounce")
			ball_vx = vx
	elif arena.mode_name == "King of the Hill" and arena.mode.holder >= 0:
		_once("hill", arena.fighters[arena.mode.holder].name)


# Timelines use 60 Hz frames. Keep sticks live on both 120 Hz substeps,
# dispatch each button edge only once, before the fighter physics pass.
func _at(frame: int, seat: int, move: StringName, aim := Vector2.RIGHT, hold := false) -> void:
	if tick != frame * steps:
		return
	var actor := arena.fighters[seat]
	match move:
		&"release":
			actor.release_action()
		&"swing":
			actor.swing_prop(aim, hold)
		_:
			if not arena.mode.handle_input(seat, move, aim):
				actor.press(move, aim, hold)


func _close(i: int, j: int, gap := .85) -> void:
	var actor := arena.fighters[i]
	var dx := arena.fighters[j].pelvis.global_position.x - actor.pelvis.global_position.x
	actor.set_move(signf(dx) if absf(dx) > gap else 0.0, true)


func _drive() -> void:
	_observe()
	var f := tick / steps
	if number in [38, 39, 40, 41, 43, 44, 45, 46, 47, 65]:
		_frame_replay(float(tick) / steps)
	if number == 46:
		arena.hud.enemy_health = arena.fighters[1].health / 100.0
	if number == 65 and arena._respawn_ticks.count(0) < arena._respawn_ticks.size():
		# The cut stays on the other exchange through each individual KO.
		# Deathmatch has awarded the point. Hide the banner and keep P2 in.
		arena.hud.banner = ""
		if arena.fighters[1].health == 0:
			arena.fighters[1].health = 100
	if f < 180 and arena._reset_delay == 0 and arena.mode.winner < 0:
		if arena.mode_name == "Dodgeball":
			_dodgeball(f)
		else:
			_brawl(f)
	tick += 1


# Lens height and optical centre in fighter heights at the Z=0 play plane.
func _frame_replay(time: float) -> void:
	var center: Vector2
	var height: float
	var target := arena.fighters[1].pelvis.global_position / H
	match number:
		38:
			var follow := smoothstep(116, 159, time)
			center = Vector2(-.12, 1.48).lerp(Vector2(target.x * .45, 2.05), follow)
			height = 6.6
		39:
			var lift := smoothstep(34, 76, time)
			center = Vector2(-2.15, lerpf(3.55, 4.45, lift))
			center += (Vector2(target.x, target.y) - center) * .28 * smoothstep(138, 180, time)
			height = 6.1
		40:
			var lift := smoothstep(29, 69, time)
			var follow := smoothstep(88, 136, time)
			center = Vector2(2.05, 1.7).lerp(Vector2(4.1, 3.67), lift)
			center += (Vector2(target.x, target.y) - center) * .42 * follow
			height = 6.5 + 2.0 * follow
		41:
			var a_pos := arena.fighters[0].pelvis.global_position / H
			var b_pos := target
			var launch := smoothstep(68, 108, time) * (1.0 - smoothstep(144, 174, time))
			var open_center := Vector2(-2.05, 1.85)
			var track_center := Vector2(lerpf(a_pos.x, b_pos.x, .72), clampf(b_pos.y + .2, 1.4, 4.6))
			var end_center := Vector2((a_pos.x + b_pos.x) * .5, 1.55)
			center = open_center.lerp(track_center, launch)
			if time > 144:
				center = center.lerp(end_center, smoothstep(144, 174, time))
			height = lerpf(6.1, 5.4, launch)
		43:
			var v_pos := arena.fighters[0].pelvis.global_position / H
			var a_pos := target
			var air := smoothstep(68, 102, time)
			var dock_center := Vector2((v_pos.x + a_pos.x) * .5, 1.05)
			var sky_center := Vector2(lerpf(a_pos.x, v_pos.x, .78), maxf(1.25, v_pos.y + .15))
			center = dock_center.lerp(sky_center, air)
			height = lerpf(4.5, 5.2, air)
		44:
			var lift := smoothstep(54, 124, time)
			center = Vector2(1.15, 1.35).lerp(Vector2(.55, 3.85), lift)
			height = lerpf(5.4, 10.0, lift)
		45:
			var kick_follow := smoothstep(82, 132, time)
			center = Vector2(2.82, .92).lerp(Vector2(1.45, 2.05), kick_follow)
			height = lerpf(4.15, 5.4, kick_follow)
		46:
			var finish := smoothstep(158, 178, time)
			var p2_pos := target
			center = Vector2(.75, 1.52).lerp(Vector2(maxf(.75, p2_pos.x - .1), maxf(1.52, p2_pos.y + .45)), finish)
			height = lerpf(6.0, 6.4, finish)
		47:
			var p1_pos := arena.fighters[0].pelvis.global_position / H
			var hop := smoothstep(26, 72, time) * (1.0 - smoothstep(92, 130, time))
			center = Vector2(lerpf(2.58, clampf(p1_pos.x, 1.9, 2.85), .55),
					clampf(p1_pos.y + .45, 1.0, 3.05))
			height = lerpf(4.25, 4.65, hop)
		65:
			center = Vector2(1.4 - 1.2 * time / 180, 4.4)
			height = 15.8
	var depth := height / (2 * tan(deg_to_rad(arena.camera.fov / 2)))
	arena.camera.global_position = Vector3(center.x, center.y, depth) * H


func _balcony_release(kind: StringName, _at: Vector3) -> void:
	if kind != &"throw_release":
		return
	var b := arena.fighters[1]
	if number == 39:
		b._pressed_throw = false
		for link in b._parts:
			link.linear_velocity = Vector3(-7.45, -6.0, 0)
	else:
		b._hit_state = ActiveRagdollFighter.HitTier.LAUNCH
		b._hit_clock = 73
		b._tumble(-13)
		for link in b._parts:
			link.gravity_scale = 16.5 / b._world_gravity


func _trade(left: int, right: int, start: int) -> void:
	_close(left, right)
	_close(right, left)
	_at(start, left, &"punch")
	_at(start + 32, right, &"kick", Vector2.LEFT)
	_at(start + 61, left, &"kick")
	_at(start + 93, right, &"punch", Vector2.LEFT)
	_at(start + 121, left, &"punch")


func _brawl(f: int) -> void:
	var a := arena.fighters[0]
	var b := arena.fighters[1]
	match number:
		38:
			_at(12, 1, &"guard", Vector2.RIGHT)
			_at(21, 0, &"punch", Vector2.LEFT)
			_at(56, 0, &"kick", Vector2.LEFT)
			_at(80, 1, &"release")
			if f >= 82 and f < 89:
				_close(0, 1, .89)
			# Let the kick link expire before the fresh jab at either rate.
			_at(89, 0, &"punch", Vector2.LEFT)
			_at(113, 0, &"heavy_punch", Vector2.LEFT)
			if b.knocked_down and not b._curl:
				b._launch_follow = Vector3.ZERO
				b._curl = true
				b._caught_sole = true
				b._launch(Vector3(-5.25, 16.2, 0))
				for link in b._parts:
					link.gravity_scale = 28.0 / b._world_gravity
		39:
			# Left cliff to the lower balcony, then back over the left edge.
			if f >= 14 and f < 56:
				a.set_move(.64, true)
			elif f >= 88 and f < 118:
				a.set_move(.59, true)
			_at(34, 0, &"jump")
			# Hold the upright reach through this short hop. The running
			# jump's mid-air tuck would overlap the pickup on the deck.
			if a._jumping:
				a._jump_clock = minf(a._jump_clock, 22)
			if tick == 56 * steps and a._jumping:
				a._push(Vector3.DOWN * 2.8)
			_at(57, 0, &"grab")
			if tick == 116 * steps and a.carrying:
				a.combat_cue.emit(&"hit", b.pelvis.global_position)
			_at(120, 0, &"throw", Vector2(-1, -.82))
			if b._throw_flight and not b.grounded and b.pelvis.global_position.x < -3.24 * H:
				_once("ledge_fall", b.name)
				if tick % (steps * 2) == 0:
					var cloud: CombatVFX.Effect = arena.vfx._spawn(&"mist", b.bodies.Torso.global_position)
					cloud.angle = f * .5
					cloud.last_sample = f
		40:
			_at(8, 0, &"grab")
			if f >= 31 and f < 78:
				a.set_move(1, true)
			_at(34, 0, &"jump")
			if tick == 35 * steps and a._jumping:
				a._launch(Vector3(12.8, 20.8, 0))
			if a._jumping:
				a._push(Vector3.DOWN * (12.0 / (60 * steps)))
			_at(78, 0, &"throw", Vector2(1, .58))
			if b._throw_flight and not b.grounded:
				var vx := b._velocity().x
				b._push(Vector3.LEFT * vx * (1 - exp(-5.8 / (60 * steps))))
				if is_instance_valid(balcony_pot) and b.pelvis.global_position.x >= balcony_pot.global_position.x:
					balcony_pot.apply_central_impulse(Vector3(2.8, -5.1, 0))
					balcony_pot = null
				if f >= 129 and b.pelvis.global_position.x > 5.85 * H and not b._caught_sole:
					b._recovery_halo()
		47:
			_at(3, 0, &"grab")
			a.set_move(-1 if f >= 25 and f < 54 else 0.0, true)
			_at(34, 0, &"jump")
			_at(125, 0, &"throw", Vector2(-.32, 1))
		41:
			if f < 18:
				for part in b._parts:
					part.linear_velocity = Vector3(8.6, -7.2, 0)
			elif tick == 18 * steps:
				for part in b._parts:
					part.gravity_scale = 1.0
					part.linear_velocity = Vector3(1.6, -4.5, 0)
			if staff_hits >= 1 and b.grounded and f > 95:
				for part in b._parts:
					part.gravity_scale = 1.0
			_at(6, 0, &"grab", Vector2(1, -.86))
			if (f >= 34 and f < 66) or (f >= 112 and f < 176):
				_close(0, 1, 1.25)
			else:
				a.set_move(0)
			_at(64, 0, &"swing", Vector2.UP, true)
			if tick == 168 * steps and is_instance_valid(a.held_prop):
				a.held_prop._struck.clear()
				a._weapon_clock = -1
				a._staff_turn = false
			_at(169, 0, &"swing", Vector2.UP, true)
		49, 53:
			_at(1 if number == 53 else 6, 0, &"grab", Vector2(1, -.86))
			if number == 49:
				_at(106, 0, &"grab")
				if f > 117:
					_close(0, 1)
			else:
				_at(67, 0, &"throw", Vector2(1, .08))
		42:
			a.set_move(-1 if f >= 14 and f < 32 else 0, true)
			if f > 52 and f < 130:
				_close(0, 1)
			elif f >= 130:
				a.set_move(0)
			_at(76, 0, &"punch", Vector2.LEFT)
			_at(103, 0, &"punch", Vector2.LEFT)
			_at(129, 0, &"heavy_punch", Vector2.LEFT)
		43:
			if f < 68:
				_close(1, 0, .82)
			else:
				b.set_move(0)
			_at(2, 1, &"punch", Vector2.LEFT)
			if tick == 26 * steps:
				b._combo_step = 0
				b._combo_window = 0.0
			_at(27, 1, &"kick", Vector2.LEFT)
			if tick == 64 * steps:
				b._combo_step = 0
				b._combo_window = 0.0
			_at(65, 1, &"heavy_kick", Vector2.LEFT)
			if a._hit_state == ActiveRagdollFighter.HitTier.LAUNCH and not launch_applied:
				launch_applied = true
				a._drop_time = 1.8
				a._launch_follow = Vector3.ZERO
				a._launch_speed = 14.5
				a._launch(Vector3(-2.2, 11.4, 0))
				a._tumble(2.4)
				for part in a._parts:
					part.gravity_scale = 13.8 / a._world_gravity
			if launch_applied and tick == 116 * steps and not a._caught_sole and not a.grounded:
				a._recovery_halo()
			if launch_applied and a.grounded and f > 120:
				for part in a._parts:
					part.gravity_scale = 1.0
		45:
			if f < 74:
				_close(0, 1)
			else:
				a.set_move(0)
			_at(12, 0, &"punch", Vector2.LEFT)
			_at(43, 0, &"kick", Vector2.LEFT)
			_at(73, 0, &"heavy_kick", Vector2.LEFT)
		46:
			if block_slide > 0:
				b._push(Vector3.RIGHT * (2.6 / steps))
				if tick % steps == 0:
					block_slide -= 1
			if block_pause > 0:
				if tick % steps == 0:
					block_pause -= 1
				a.set_move(0)
			else:
				_close(0, 1, .92)
			_at(3, 1, &"guard", Vector2.LEFT)
			_at(50, 0, &"kick", Vector2.RIGHT)
			_at(83, 0, &"punch", Vector2.RIGHT)
			_at(126, 1, &"release")
			_at(154, 0, &"heavy_kick", Vector2.RIGHT)
		48:
			a.set_move(.55 if f >= 14 and f < 52 else 0.0, true)
			_at(22, 0, &"jump")
			_at(39, 0, &"kick", Vector2(.48, -1))
			if f > 102:
				_close(0, 1)
			_at(123, 0, &"heavy_punch")
		50:
			_at(6, 1, &"lightning_ball", Vector2(1, .18), true)
			_at(51, 1, &"release")
			_at(157, 0, &"jump")
			if f >= 120:
				_close(1, 0)
		51, 52, 58:
			if number == 58:
				_trade(2, 3, 60)
				_at(4, 0, &"guard")
				_at(41, 0, &"release")
			_at(62 if number == 52 else (48 if number == 58 else 22), 0,
					&"heavy_kick" if number == 52 else &"heavy_punch")
			if f >= 95 and number != 52:
				_close(1, 0)
				_at(149, 1, &"punch", Vector2.LEFT)
		54:
			a.set_move(.75 if f < 34 else 0.0, true)
			_at(6, 0, &"jump")
			_at(8, 1, &"jump")
			_at(29, 0, &"kick")
			if f > 70:
				_close(0, 1)
			_at(108, 0, &"punch")
			_at(141, 0, &"kick")
		55:
			_trade(0, 1, 12)
			_trade(2, 3, 27)
		65:
			_at(7, 0, &"punch")
			_at(28, 2, &"punch")
			# Step into the upper kick after the jab pushes P4 back.
			arena.fighters[2].set_move(.4 if f >= 54 and f < 63 else 0.0)
			_at(63, 2, &"kick")
			if f >= 63 and f < 90:
				_close(0, 1, .94)
			_at(89, 0, &"heavy_kick")
			if b._hit_state == ActiveRagdollFighter.HitTier.LAUNCH:
				b._launch_follow = Vector3.ZERO
				b._hit_state = ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN
				b._hit_clock = 4
				b._down_time = .33
				b._launch(Vector3(7, -.4, 0))
				b._tumble(-4.5)
		56:
			_trade(2, 0, 15)
			_at(15, 3, &"jump", Vector2.DOWN)
			_at(68, 1, &"jump")
			_at(71, 3, &"jump")
			_at(97, 1, &"kick")
			_at(124, 3, &"kick", Vector2.LEFT)
		57:
			_trade(1, 2, 36)
			_at(4, 3, &"grab")
			_at(41, 3, &"throw", Vector2(-.58, 1))
			if f > 112:
				_close(3, 0)
		59:
			_at(6, 3, &"slam")
			if f > 100:
				_close(0, 3)
				_close(1, 3)
			_at(142, 0, &"punch")
		60:
			_at(5, 0, &"meditate", Vector2.ZERO, true)
			_at(35, 2, &"jump")
			arena.fighters[2].set_move(-.75 if f >= 32 and f < 87 else 0.0, true)
			_at(118, 0, &"release")
			_at(143, 1, &"punch", Vector2.LEFT)
		61, 67:
			_close(0, 1)
			var aim := Vector2.RIGHT if number == 61 else Vector2.LEFT
			_at(8, 0, &"punch", aim)
			_at(21, 0, &"punch", aim)
			_at(41, 0, &"kick", aim)
			_at(92, 0, &"heavy_kick", aim)
			if number == 61:
				_trade(2, 3, 17)
			else:
				_at(43, 3, &"jump")
				_at(62, 2, &"jump")
		62:
			_close(0, 1)
			_at(49, 0, &"kick")
			_at(79, 0, &"punch")
			_at(107, 0, &"kick")
			_at(138, 1, &"kick", Vector2.LEFT)
		63:
			_at(10, 0, &"grab", Vector2.LEFT)
			_at(47, 0, &"throw", Vector2(-.36, 1))
			_at(101, 0, &"jump")
		64:
			a.set_move(1 if f < 32 else 0, true)
			if f > 62:
				_close(0, 1)
			_at(5, 0, &"jump")
			_at(44, 0, &"kick")
			_at(73, 1, &"punch", Vector2.LEFT)
			_at(101, 0, &"kick")
			_at(133, 1, &"kick", Vector2.LEFT)
		66:
			_trade(0, 2, 8)
			_at(4, 1, &"kick", Vector2.LEFT)
			_at(88, 1, &"grab", Vector2(1, -.86))


func _ball_seat() -> int:
	return 1 if number in [68, 73, 75] else 0


func _dodgeball(f: int) -> void:
	var seat := _ball_seat()
	var thrower := arena.fighters[seat]
	match number:
		44:
			if tick % steps == 0 and f in [8, 16, 24]:
				var origin_pt: Vector3 = arena.mode.prop.global_position
				arena.vfx.lightning_arc(origin_pt, origin_pt + Vector3(.25 * (1 if f == 16 else -1), .85, 0))
			_at(74, seat, &"grab", Vector2.DOWN)
			thrower.set_move(1 if f >= 82 and f < 116 else 0, true)
			_at(96, seat, &"jump")
			_at(112, seat, &"throw", Vector2(-.82, 1.0))
			if arena.mode.thrower == seat:
				var ball_pos: Vector3 = arena.mode.prop.global_position
				if not ball_slowed:
					ball_slowed = true
					arena.mode.prop.linear_velocity *= .62
				if ball_prev.is_finite() and tick % steps == 0:
					arena.vfx.fire_trail(ball_prev, ball_pos)
				if tick % steps == 0:
					ball_prev = ball_pos
			else:
				ball_prev = Vector3.INF
		68, 69, 72:
			var target := 1 - seat
			var pickup := 63 if number == 72 else (78 if number == 69 else 8)
			_at(pickup, seat, &"grab", Vector2.DOWN)
			_at(pickup + 14, seat, &"throw", Vector2.LEFT)
			if number == 68:
				_at(4, 3, &"jump")
				_at(12, 0, &"jump")
			else:
				_at(pickup + 12, target, &"guard")
				_at(pickup + 72, target, &"release")
				_at(91 if number == 69 else 49, 3, &"jump")
				_at(pickup + 46, seat, &"guard", Vector2.LEFT)
		70, 71, 74:
			_at(22, seat, &"grab", Vector2.DOWN)
			_at(83 if number == 70 else 48, seat, &"throw", Vector2(1, .04))
			_at(13, 2, &"jump")
			_at(44, 3, &"jump")
		73:
			_at(6, seat, &"grab", Vector2.DOWN)
			_at(25, seat, &"jump")
			_at(46, seat, &"throw", Vector2(-1, .14))
			_trade(2, 0, 22)
		75:
			_at(6, seat, &"grab", Vector2.DOWN)
			_at(37, seat, &"throw", Vector2(1, 1.1))
			_at(25, 3, &"jump")
			_at(123, 0, &"jump")
