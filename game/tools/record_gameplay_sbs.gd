extends SceneTree
## Drive the live match before each Jolt tick. Times below are in 60 Hz frames.
## Shared deterministic scenario harness extended by replay regression tests
## and runnable standalone with `-- <scenario>` and `--quit-after`.
## Prefix air_punch, fish, staff, nunchaku or a FOLLOW_THROWS name with mo6_ to replay the
## original motion takes with their own inputs, staging and camera tracks.

const Challenge := preload("res://scripts/challenges/solo_challenges.gd")
const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const Targets := preload("res://scripts/challenges/solo_targets.gd")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const LESSON := preload("res://scenes/challenges/solo_arena.tscn")
const Solo := preload("res://scripts/challenges/solo_arena.gd")
const SoloHud := preload("res://scripts/challenges/solo_hud.gd")
const CHI_LESSONS := ["lightning_ball", "tutorial_meditate", "firefly", "slam"]
const AIR_LESSONS := ["air_punch", "air_kick", "trunk_slide", "plank_jumps", "ledge_swing"]
const LESSON_SHOTS := AIR_LESSONS + [
	"punch_heavy", "kick_heavy_ground", "kick_heavy_flying", "block", "combo_string", "combo_drop_in", "combo_launch"
]
const SHOWCASE := ["glade", "village", "staring_forest", "city_park", "ninja_hideout"]
const HAZARDS := ["windmill", "lion_temple", "whale_restaurant"]
const FOLLOW_THROWS := ["grip_lift", "wall_rebound", "bank_slide", "fish_arc", "pot_arc", "pot_pair", "staff_slide"]
const TRACKED := ["city_park", "combo", "duel_air_punch", "duel_air_kick",
	"duel_firefly", "duel_slam", "duel_lightning", "fish_launch", "clay_pot"]
# The pot lesson counts every hit on Master Bao: 2x, 3x and 4x.
const POT_COUNTS := {"pot_pair": 2, "recovery": 2, "clay_pot": 4, "pot_arc": 4, "pot_carry": 4}
const Arena := preload("res://scripts/matches/glade_match.gd")
const Parts := preload("res://scripts/ui/editor_parts.gd")
var previous_star: Vector3
var arena: Arena
var shot: String
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var tick := 0
var ticks_per_frame := 2
var targets: Targets
var last_hand: Vector3
var staff_model: Node3D
var solo_score := 0
var deck_lip: PackedVector3Array
var target_hits := 0
var next_dash_hit := 0
var moving_disc: Node3D
var down := false
var observed := {}
var move_shot := false
var follow_throw := false
var short_fish := false
var prop: WeaponProp
var second_pot: WeaponProp
var quiet_ticks := 0
var latch_position: Vector3
var landing_x := 0.0
var head_low := INF
var last_tip: Vector3
# feel_up_toss: the captive is hands-off. The air recovery opens by itself at
# the ring (docs/feel/throws_air_control.md).
var feel_tech := false
var feet_frame := 0.0
var contact_take := false
var impact_tick := -1
var landing_tick := -1
var lens_center: Vector3


# SoloArena's owner normally updates its visual rigs after both Jolt drivers.
class LessonStep extends Node:
	func _physics_process(dt: float) -> void:
		get_parent().tick(dt)


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 120
	var pads := root.get_node_or_null("Pads")
	if pads:
		pads.overscan = 0
	seed(42)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected one scenario after --")
		quit(1)
		return
	_start_shot(args[0])
	physics_frame.connect(_drive)


func _start_shot(name: String) -> void:
	feel_tech = name == "feel_up_toss"
	if feel_tech:
		name = "up_toss"
	follow_throw = name in FOLLOW_THROWS
	short_fish = name == "fish"
	var take := name.trim_prefix("mo6_")
	shot = take if take in FOLLOW_THROWS or take in ["air_punch", "fish", "staff", "nunchaku"] else name
	tick = 0
	contact_take = name == "nunchaku"
	impact_tick = -1
	landing_tick = -1
	targets = null
	print("[SBS] time unit = 60 Hz ticks including preroll")
	ticks_per_frame = Engine.physics_ticks_per_second / 60
	move_shot = false
	down = false
	observed.clear()
	prop = null
	second_pot = null
	quiet_ticks = 0
	head_low = INF
	target_hits = 0
	solo_score = 0
	Motion.directed_take = name if name in ["meditate", "taunt", "victory", "air_punch", "fish_arc", "firefly"] else &""
	if name in ["glade", "staring_forest", "ninja_hideout", "air_punch", "shuriken", "staff", "staff_duel"]:
		_setup_solo()
		return
	if shot in CHI_LESSONS:
		_setup_chi()
		return
	_start_take()


func _start_take() -> void:
	arena = LESSON.instantiate() if shot in LESSON_SHOTS or shot == "recovery_c3" else MATCH.instantiate()
	if shot == "grab_escape":
		arena.select_stage(preload("res://scenes/stages/ninja_hideout.tscn"))
		arena.stage.get_node("SpawnP1").position = Vector3(-.5, -.025, 0)
		arena.stage.get_node("SpawnP2").position = Vector3(.02, .01, 0)
		arena.stage.get_node("Camera3D").position = Vector3(-.72, .93, 4.65)
		move_shot = true
	elif shot == "crate_break":
		arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
		arena.stage.get_node("SpawnP1").position = Vector3(.8, 2.65, 0)
		arena.stage.get_node("SpawnP2").position = Vector3(3.75, .02, 0)
		arena.stage.get_node("Camera3D").position = Vector3(.78, 1.93, 9.2)
		move_shot = true
	elif shot in SHOWCASE or shot in HAZARDS:
		arena.select_stage(load("res://scenes/stages/%s.tscn" % shot))
		if shot in HAZARDS:
			_stage_hazard()
		elif shot == "city_park":
			arena.stage.get_node("SpawnP1").position = Vector3(-.8, 0, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(-.29, 0, 0)
			arena.stage.get_node("Camera3D").position = Vector3(-.55, .7, 3.9)
		elif shot == "village":
			arena.stage.get_node("SpawnP1").position = Vector3(-1.28, .06, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(.94, .11, 0)
	elif shot == "recovery_c3":
		arena.get_node("Glade/SpawnP1").position = Vector3(-2.10, .08, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(1.24, .16, 0)
	elif shot in ["staff_duel", "clay_pot", "recovery"]:
		arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	elif shot == "match":
		arena.mode_name = "Dodgeball"
		arena.get_node("Glade/SpawnP1").position = Vector3(-3.1, .208, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(1, .11, 0)
	elif shot == "combo":
		arena.get_node("Glade/SpawnP1").position = Vector3(-2.3, .08, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(-1.45, .03, 0)
		arena.get_node("Glade/Camera3D").position = Vector3(-1.84, .82, 3.9)
	else:
		move_shot = _stage_move()
		if not move_shot:
			printerr("Unknown shot ", shot)
			quit(1)
			return
	if shot in ["grab_hold", "wall_slam", "grip_lift", "wall_rebound", "up_toss",
			"pot_carry", "crate_carry", "pot_pair", "pot_arc", "clay_pot"]:
		arena.outfits = arena.outfits.duplicate()
		arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
	if shot == "clay_pot":
		arena.custom_slots = [3, -1]
		arena.editor_save_path = "res://tools/weapon_outfits.cfg"
	if shot in ["nunchaku", "fish", "staff"] and not short_fish:
		# Use the same slots as the match editor without consulting a user save.
		arena.editor_save_path = "res://tools/weapon_outfits.cfg"
	# The tutorial takes still need a live sparring partner for contact.
	# Use the same one-strip layout and clock policy as SoloArena.
	if shot in ["pot_carry", "clay_pot", "whale_restaurant"] or (follow_throw and shot in ["pot_arc", "pot_pair"]):
		var overlay := arena.get_node("Overlay/CombatHUD")
		overlay.set_script(SoloHud)
		overlay.show_start = false
		overlay.tutorial = true
	root.add_child(arena)
	current_scene = arena
	if arena.hud is SoloHud and not arena is Solo:
		arena.hud.player_count = 1
		arena.hud.countdown = false
		# Lessons and the Fish challenge do not use the count of the party modes.
		for fighter in arena.fighters:
			fighter.damaged_by.disconnect(arena._count_juggle)
	if arena is Solo:
		_start_lesson(arena)
	p1 = arena.fighters[0]
	p2 = arena.fighters[1] if arena.fighters.size() > 1 else null
	if shot in ["clay_pot", "whale_restaurant", "city_park", "trunk_slide", "plank_jumps"] or contact_take:
		for actor in arena.fighters:
			actor.direction_track = Motion.Direction.new()
		for stance in arena._stances:
			stance.release()
		arena.camera.set_physics_process(false)
		arena.camera.h_offset = 0
		arena.camera.v_offset = 0
	if shot in AIR_LESSONS:
		_prepare_air()
	elif shot == "air_dive":
		p1 = arena.fighters[3]
		p1.facing = 1
		arena.camera.position = Vector3(-.83, 2.81, 10.5)
		arena.camera.reset_physics_interpolation()
	if shot == "getup_prone":
		# Red pointer on the dock is P4. Follow the attacking pair in
		# these two slots without changing their seat colours or HUD.
		p1 = arena.fighters[2]
		p2 = arena.fighters[3]
		p2.facing = -1
		arena.camera.position = Vector3(.44, 1.43, 8.1)
		arena.camera.reset_physics_interpolation()
	if shot in ["fish", "staff"] and not short_fish:
		# Only the pupil has a player strip in the two single-player cuts.
		arena.hud.player_count = 1
	if shot in TRACKED:
		arena.camera.hold_opening = false
	elif move_shot or shot in HAZARDS or shot == "recovery_c3":
		arena.camera.set_physics_process(false)
	if shot in ["windmill", "lion_temple"]:
		# Open partway through the displayed second. The HUD rounds down.
		arena.mode.remaining += .75
	if shot in HAZARDS or follow_throw or short_fish:
		for stance in arena._stances:
			stance.release()
		arena.camera.h_offset = 0
		arena.camera.v_offset = 0
		arena.camera.reset_physics_interpolation()
	match shot:
		"punch_heavy", "kick_heavy_flying":
			targets = Targets.new()
			arena.add_child(targets)
			if shot == "punch_heavy":
				targets.radius = .49
				targets.place(Vector3(1.68, .90, 0) * p1.H, Color("254669"))
			else:
				targets.radius = .54
				targets.place(Vector3(.86, 2.78, 0) * p1.H, Color("254669"))
				targets.place(Vector3(2, .97, 0) * p1.H, Color("254669"))
		"match":
			arena.camera.set_physics_process(false)
			arena.camera.h_offset = 0
			arena.camera.v_offset = 0
			arena.camera.global_position = Vector3(-1.96, 1.65, 10.5)
			arena.camera.reset_physics_interpolation()
			arena.mode.origin = p2.pelvis.global_position + Vector3.LEFT * .73
			arena.mode.reset_prop()
			p1.chi = 2
		"staff_duel":
			_equip("staff")
			prop = p1.held_prop
		"recovery_c3":
			# A direct hit knocks the instructor down. The normal clay
			# belly throw only staggers a standing target.
			_tutorial_pupil()
			prop = _recovery_pot(.64)
		"city_park":
			arena.mode.remaining = 32.4
			arena.mode.scores = PackedInt32Array([23, 30])
			for part: MeshInstance3D in p1.get_node("FighterP1/Pelvis").find_children("*", "MeshInstance3D", true, false):
				var cloth := part.mesh.surface_get_material(0)
				if cloth and cloth.resource_name in ["Jacket", "Trousers"]:
					part.material_override.set_shader_parameter("pigment", Color("639447"))
			p1.overhead_grab = true
			p1.direction_track.knockdown = Vector3(8.6, 8.6, 0)
			p2.direction_track.spine = .15
			p2.impact.connect(_park_launch)
			_loose("clay_pot", -3.1, .42)
			_loose("clay_pot", -.4, .42).position.z = -.72
			var lens := arena.camera.get_node("Lens") as MeshInstance3D
			lens.material_override = lens.get_active_material(0).duplicate()
			lens_center = Vector3(-.95, 1.26, 8.5)
			arena.camera.global_position = lens_center
		"recovery":
			# The gold pot still knocks a standing opponent off their feet.
			_equip("gold_pot")
		"clay_pot":
			prop = _loose("clay_pot", p1.pelvis.global_position.x - 1.9, .5)
			prop.picked_up.connect(func(_who): _mark("pickup"))
			prop.chest_carry = true
			# A hand reaching across the rim must not break the pot before pickup.
			prop._source = p1
			prop._exclude_source(true)
			p2.impact.connect(_pot_impact)
			arena.camera.global_position = Vector3(-.88, 1.3, 8.35)
			prop.released.connect(func(_v): _mark("throw"))
			prop.shattered.connect(func(_at, _impulse): _mark("shatter"))
		"pot_arc", "pot_pair", "staff_slide":
			var staff := shot == "staff_slide"
			var x := p1.pelvis.global_position.x
			var offset := -.79 if shot == "pot_arc" and not follow_throw else 1.04
			var height := .46 if follow_throw and shot == "pot_pair" else .36
			prop = _loose("staff", x + .8, .18) if staff else _loose("clay_pot", x + offset, height)
			if staff and follow_throw:
				# Let the shaft slide to the feet after the tip hits the shin.
				prop.physics_material_override.friction = .46
			elif follow_throw:
				prop.tumble_on_hit = true
				if shot == "pot_arc":
					# The previous vessel is still coming down behind the pupil.
					second_pot = _loose("clay_pot", -3.55, 2.15)
					second_pot.angular_velocity.z = -5
					second_pot.linear_velocity = Vector3(.3, 1.6, 0)
				# Match f=8 contact with the 0.78 clay pot radius (Review 89).
				prop.throw_speed = 15.6 if shot == "pot_pair" else 9.45
				prop.struck.connect(func(body, _point, _speed):
					if prop._thrown and body.get_parent() == p2:
						_once("contact"))
			prop.shattered.connect(func(_at, _impulse): _mark("shatter"))
			prop.released.connect(func(_v):
				if prop._thrown:
					_once("throw"))
		"fish_arc":
			prop = arena.mode.prop
			if follow_throw:
				arena.mode.remaining = 88.5
				arena.mode.scores[1] = 10
				arena.mode.goal_points = 7
				arena.mode.shot_time = 12.9 / 30
				p2.audio_cue.connect(func(kind, _point):
					if kind == &"fish_goal":
						_once("score"))
				arena.mode.basket.mount_side_goal(Vector3(2.35, 7.62, 0),
						preload("res://assets/stages/lion_temple/textures/stone.png"))
				arena.mode.origin = Vector3(-2.55, 5.95, 0)
				arena.mode.reset_prop()
				prop.get_node("Model").scale *= 1.25
				prop._scales.set_shader_parameter("fill", .8)
				last_tip = p2.hand_position()
			else:
				p2.chi = 2
				arena.mode.origin = Vector3(.55, 4.02, 0) * p1.H
				arena.mode.reset_prop()
		"grip_lift", "wall_rebound", "up_toss", "bank_slide":
			p1.overhead_grab = follow_throw
			for part: RigidBody3D in p2.bodies.values():
				part.max_contacts_reported = 4
				part.contact_monitor = true
		"duel_lightning", "duel_firefly":
			p1.chi = 2
		"duel_slam":
			p1.chi = 1
		"meditate":
			p1.health = 40
			p1.chi = 3
			p2.hide()
			arena.hud.hide()
		"taunt":
			# Pin the supporting hip during the stationary gesture.
			p2.pelvis.axis_lock_linear_x = true
			arena.mode.remaining = 37.9
			arena.mode.scores[1] = 33
		"village":
			p1.chi = 2
			arena.mode.remaining = 138
		"victory":
			_show_victory()
		"park_taunt":
			arena.mode.scores = PackedInt32Array([23, 32])
		"fish" when not short_fish:
			# The left fighter keeps the tail after the right jacket lifts.
			prop = _loose("fish", 0, 0)
			prop.pickup(p2)
		"nunchaku", "fish", "fish_combo", "fish_launch", "nunchaku_contact":
			if shot.begins_with("nunchaku"):
				# Only the original Windmill motion study faces outwards.
				p1.facing = 1 if contact_take else -1
				p2.facing = -p1.facing
			_equip(shot.get_slice("_", 0))
			prop = p1.held_prop
			if shot.begins_with("nunchaku"):
				_loose("nunchaku", 0, 0).pickup(p2)
				if contact_take:
					_prepare_whip()
			elif shot == "fish":
				prop.short_swing = true
				p1._launch(Vector3(-1.9, -.5, 0))
		"staff", "staff_deck":
			_equip("staff")
			prop = p1.held_prop
			targets = Targets.new()
			arena.add_child(targets)
			targets.radius = .32
			var marks := [-1.77, -1.36, -.95] if shot == "staff" else [-2.14, -1.50, -.86]
			if shot == "staff":
				# The first two frames precede the visible cut. Let the
				# rising cap break the last ground disc during that run-in.
				targets.place(Vector3(1.44, .80, 0))
			for x in marks:
				targets.place(Vector3(x, 1.72 - .08 * (x + 1.5), 0) * p1.H)
		"staff_turn":
			_equip("staff")
		"lion_temple":
			arena.mode.scores[1] = 10
			p2.chi = 2
		"whale_restaurant":
			p1.juggle = true
			p1.juggle_launch = 73
			p2.direction_track.gravity = 42
			arena.hud.sparring_clock = true
			arena.mode.remaining = 75.5
			arena.vfx.small_sparks = true
			arena.camera.global_position = Vector3(0, 5, 30)
			p1.juggle_links = PackedInt32Array([15, 25, 35, 53, 73, 80, 87, 95])
			arena.stage.show_basket = true
			arena.mode.scores[0] = 8487
			# Cut into a guarded string, three ticks into the first jab.
			p2.press(&"guard", Vector2.RIGHT)
			p1.press(&"heavy_punch", Vector2.LEFT)
		"windmill":
			p1.health = 36
			# cOZJkHw1MEw 107.0 s: P2 opens KO'd on the left. The match's own
			# respawn returns them at the hub, above the mill deck.
			p2.health = 0
			arena.mode._previous_health[1] = 0
			arena._respawn_ticks[1] = 50 * ticks_per_frame
			arena.stage.get_node("SpawnP2").position = Vector3(-.75, 6.3, 0)
		"crate_carry":
			_equip("crate")
		"pot_carry", "crate_break":
			var crate := shot == "crate_break"
			var x := p1.pelvis.global_position.x + (1.10 if crate else -.79)
			prop = _loose("crate" if crate else "clay_pot", x, 2.632 * p1.H + .38 if crate else .42)
			prop.released.connect(func(_v): _mark("throw"))
			prop.shattered.connect(func(_at, _impulse): _mark("shatter"))
	if shot == "whale_restaurant":
		arena.stage.water_entered.connect(_water)
	if shot == "village":
		arena.camera.set_physics_process(false)
	for fighter in arena.fighters:
		fighter.combat_cue.connect(_cue)
		fighter.impact.connect(_impact.bind(fighter))


func _start_lesson(lesson: Solo) -> void:
	lesson.setup("glade")
	var marker := lesson.stage.get_node("SpawnP2") as Marker3D
	var side := -1 if marker.global_position.x < lesson.player.position.x else 1
	lesson.player.facing = side
	if shot != "plank_jumps":
		lesson._spawn(Solo.BAO, marker.global_position, -side)
	lesson.hud.tutorial = true
	lesson._stances[0].release()


func _tutorial_pupil() -> void:
	# Use the editor wardrobe for the wide-brim tutorial pupil.
	var rig := p1.get_node("FighterP1")
	var palette := {"Trousers": Color("2656e2"), "Jacket": Color("d69572")}
	for mesh: MeshInstance3D in rig.get_node("Pelvis").find_children("*", "MeshInstance3D", true, false):
		var part := mesh.mesh.surface_get_material(0).resource_name
		if part in palette:
			mesh.material_override.set_shader_parameter("pigment", palette[part])
	var head := rig.get_node("Pelvis/Torso/Head")
	for child in head.get_children():
		if child.name in Parts.HAIR_MESHES:
			child.hide()
	var hat := Parts.piece(Parts.HAIR, 13)
	head.add_child(hat)
	_glow_pink(hat)


# Modelled hats carry their material on the mesh. Light a copy of it, because
# the mesh is shared with every other wearer.
func _glow_pink(hat: Node3D) -> void:
	for mesh: MeshInstance3D in hat.get_children():
		var cloth := mesh.get_active_material(0).duplicate() as StandardMaterial3D
		cloth.emission_enabled = true
		cloth.emission = Color("f637a1")
		cloth.emission_energy_multiplier = .7
		mesh.material_override = cloth


# Use the tutorial roster, damage receiver and breakable discs.
func _setup_chi() -> void:
	var solo := LESSON.instantiate()
	arena = solo
	root.add_child(solo)
	current_scene = solo
	var spawn := solo.get_node("Glade/SpawnP1") as Marker3D
	match shot:
		"lightning_ball":
			spawn.position = Vector3(-1.45, 1.52, 0)
		"tutorial_meditate":
			spawn.position = Vector3(-.79, .03, 0)
		"firefly":
			spawn.position = Vector3(-1.23, 3.47, 0)
		"slam":
			spawn.position = Vector3(1.38, .16, 0)
	solo.setup("glade")
	solo.hud.tutorial = true
	solo.camera.h_offset = 0
	solo.camera.v_offset = 0
	var update := LessonStep.new()
	update.process_physics_priority = 20
	solo.add_child(update)
	p1 = solo.player
	if shot in ["tutorial_meditate", "lightning_ball"]:
		_tutorial_pupil()
	if shot not in ["tutorial_meditate", "firefly"]:
		p2 = solo._spawn(solo.BAO, Vector3(5.08, .33, 0), -1)
		if shot != "slam":
			for body in p2.bodies.values():
				body.collision_layer = 0
	p1.health = 55 if shot == "tutorial_meditate" else 100
	p1.chi = 5
	p1.combat_cue.connect(_cue)
	targets = Targets.new()
	solo.add_child(targets)
	match shot:
		"lightning_ball":
			targets.radius = .74
			targets.place(Vector3(2.81, 5.55, 0), Color("bc3a21"))
			p1.moving_cue.connect(targets.strike_ball.bind(p1))
			solo.camera.global_position = Vector3(.39, 4.49, 12.35)
		"slam":
			p2.impact.connect(_impact.bind(p2))
			solo.camera.global_position = Vector3(3.41, 1.53, 7.13)
		"tutorial_meditate":
			solo.camera.global_position = Vector3(-1.34, 1.08, 7.27)
		"firefly":
			p2 = null
			next_dash_hit = 0
			targets.radius = .82
			targets.place(Vector3(2.3, 4.77, 0), Color("bc3a21"), 3)
			p1._launch(Vector3.DOWN * 5.6)
			solo.camera.global_position = Vector3(-.1, 5.66, 8.61)
	solo.camera.reset_physics_interpolation()
	last_tip = p1._tip()


func _drive_chi() -> void:
	var f := float(tick) / ticks_per_frame
	match shot:
		"lightning_ball":
			if f == 8:
				p1.press(&"lightning_ball", Vector2(1, .655), true)
			if f == 52:
				p1.release_action()
			if not p1._projectiles.is_empty():
				_once("lightning_ball")
		"slam":
			if f == 0:
				p1.press(&"guard", Vector2.RIGHT, true)
			if f == 8:
				p1.press(&"slam")
			if f == 93:
				p1.press(&"guard", Vector2.RIGHT, true)
		"tutorial_meditate":
			if f == 5:
				p1.press(&"meditate", Vector2.ZERO, true)
			if p1.action == &"meditate" and p1.frame >= 12:
				_once("meditate")
		"firefly":
			if f == 12:
				p1.press(&"firefly", Vector2.RIGHT)
			var tip := p1._tip()
			if p1.action == &"firefly" and p1.frame > 4 and p1.frame <= 26:
				_once(shot)
				# Re-test the fist on every pulse. The disc only breaks on
				# the third contact, carrying the blow into the fragments.
				if tick >= next_dash_hit and targets.strike(last_tip, tip, .32, Vector3(5.6, 4.7, 0)):
					target_hits += 1
					next_dash_hit = tick + 6 * ticks_per_frame
					if target_hits == 1: # The third target of the lesson.
						arena.show_multiplier(3, p1)
					arena.vfx.trigger(&"disc_chips", tip)
					p1.firefly_contact(tip, not targets.discs.is_empty())
			last_tip = tip
	tick += 1


# Glade spawn coordinates are in fighter heights. Set the lens before the
# match initializes so short takes don't spend their first beat panning.
func _stage_move() -> bool:
	var a := Vector2(-.5, .02)
	var b := Vector2(.5, .055)
	var lens := Vector3(0, .87, 4.25)
	match shot:
		"feel_air_steer":
			a = Vector2(-2.6, .02)
			b = Vector2(3.2, .1)
			lens = Vector3(-1.0, 1.55, 6.6)
		"pot_arc" when follow_throw:
			a = Vector2(-.75, .02)
			b = Vector2(1.55, .15)
			lens = Vector3(0, .86, 5.0)
		"pot_pair" when follow_throw:
			# Play between the overhanging plank and the near bank of flowers.
			a = Vector2(.15, .02)
			b = Vector2(2.45, .18)
			lens = Vector3(1.6, 1, 6.45)
		"fish_arc" when follow_throw:
			arena.mode_name = "Capture the Fish"
			arena.select_stage(preload("res://scenes/stages/lion_temple.tscn"))
			# Stand on the left half of Lion Temple's central bridge facing the east hoop.
			a = Vector2(-.55, 3.36)
			b = Vector2(-1.55, 3.36)
			lens = Vector3(-.05, 4.18, 4.62)
		"staff_slide" when follow_throw:
			a = Vector2(-1.67, .03)
			b = Vector2(2.35, .18)
			lens = Vector3(.35, .92, 6.25)
		"wall_rebound" when follow_throw:
			a = Vector2(-1.05, 1.52)
			b = Vector2(-.53, 1.49)
			lens = Vector3(-.8, 2.32, 5.8)
		"grip_lift" when follow_throw:
			a = Vector2(-1.4, .03)
			b = Vector2(-.42, .02)
			lens = Vector3(-1, .83, 4.1)
		"getup_prone":
			arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
			arena.player_count = 4
			# The red marker is over the maroon outfit. Blue is in the
			# exchange to the left of the wheel.
			arena.outfits = arena.outfits.duplicate()
			arena.outfits[2] = preload("res://scenes/characters/fighter_p4.tscn")
			arena.outfits[3] = preload("res://scenes/characters/fighter_p3.tscn")
			arena.stage.get_node("SpawnP1").position = Vector3(4.72, 1.91, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(-2.78, 0, 0)
			arena.stage.get_node("SpawnP3").position = Vector3(-2.16, 0, 0)
			arena.stage.get_node("SpawnP4").position = Vector3(-1.27, 0, 0)
			return true
		"punch_heavy":
			a = Vector2(2.54, .99)
			b = Vector2(.42, .05)
			lens = Vector3(2, 1.25, 5)
		"kick_heavy_ground":
			a = Vector2(-.7, .02)
			b = Vector2(-.01, .01)
			lens = Vector3(-.35, .8, 4.6)
		"kick_heavy_flying":
			a = Vector2(-1.03, 1.51)
			b = Vector2(1.18, .14)
			lens = Vector3(.42, 2.22, 7.35)
		"block":
			a = Vector2(2.5, .18)
			b = Vector2(3.37, .21)
			lens = Vector3(2.70, .94, 3.78)
		"combo_string", "combo_drop_in", "combo_launch":
			a = Vector2(1.29, .15)
			b = Vector2(.39, .05)
			lens = Vector3(.65, .98, 4.55)
		"pot_pair":
			a = Vector2(-.75, .02)
			b = Vector2(1.55, .15)
			lens = Vector3(-.55, .98, 5.72)
		"fish_arc":
			arena.mode_name = "Capture the Fish"
			arena.select_stage(preload("res://scenes/stages/lion_temple.tscn"))
			a = Vector2(.26, 3.37)
			b = Vector2(2.12, 4.12)
			lens = Vector3(2.2, 4.5, 8.1)
		"staff_slide":
			a = Vector2(-2.5, .1)
			b = Vector2(2.9, .19)
			lens = Vector3(.06, 1.25, 8.1)
		"wall_rebound":
			# Keep the lateral run-up on the upper deck. The belt must
			# clear the outer lip on the return to the arena floor.
			a = Vector2(1.2, 2.37)
			b = Vector2(1.72, 2.43)
			lens = Vector3(1.37, 3.10, 4.5)
		"grip_lift", "grab_hold":
			a = Vector2(1.25, .14)
			b = Vector2(1.95, .17)
			lens = Vector3(1.4, .98, 4.8)
		"up_toss":
			a = Vector2(-1.28, .04)
			b = Vector2(-.76, .04)
			lens = Vector3(0, .94, 4.7)
		"bank_slide":
			a = Vector2(-2.5, .1)
			b = Vector2(-1.98, .06)
			lens = Vector3(-1, .88, 5.35)
		"air_punch", "air_kick", "trunk_slide", "plank_jumps", "ledge_swing":
			a = Vector2(-1.48, 1.53)
			b = Vector2(1.19, .14)
			lens = Vector3(.08, 2.46, 7.12)
			match shot:
				"trunk_slide":
					a = Vector2(1.01, 2.57)
					b = Vector2(.83, .14)
					lens = Vector3(1.83, 1.97, 7.34)
				"plank_jumps":
					a = Vector2(-2.22, 1.64)
					lens = Vector3(-.96, 3.4, 7.48)
				"ledge_swing":
					a = Vector2(-2.12, 1.59)
					b = Vector2(3.16, .2)
					lens = Vector3(.24, 1.5, 7.35)
		"air_dive":
			arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
			arena.player_count = 4
			arena.stage.get_node("SpawnP1").position = Vector3(.3, 2.64, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(2.15, 0, 0)
			arena.stage.get_node("SpawnP3").position = Vector3(-4, 0, 0)
			arena.stage.get_node("SpawnP4").position = Vector3(3.41, 0, 0)
			return true
		"duel_air_punch":
			a = Vector2(-.44, .02)
			b = Vector2(.07, .01)
			lens = Vector3(0, .85, 4.5)
		"duel_air_kick":
			a = Vector2(-1.5, .03)
			b = Vector2(.85, 2.33)
			lens = Vector3(0, 2.0, 7.8)
		"duel_lightning":
			a = Vector2(-1.45, 1.52)
			b = Vector2(.85, 2.33)
			lens = Vector3(-.15, 2.5, 5.6)
		"crate_carry":
			a = Vector2(.16, .02)
			b = Vector2(1.1, .12)
			lens = Vector3(.79, .74, 4.56)
		"pot_carry", "pot_arc":
			a = Vector2(.95, .11)
			b = Vector2(2.53, .18)
			lens = Vector3(.12, 1.24, 6.36)
		"duel_slam":
			a = Vector2(-.4, .02)
			b = Vector2(.43, .05)
			lens = Vector3(0, 1.05, 5.2)
		"duel_firefly":
			# Put the contact near the end of the branch so the roll clears it.
			a = Vector2(-2.2, 1.95)
			b = Vector2(-.6, 1.49)
			lens = Vector3(-1.4, 2.25, 5.4)
		"fish" when short_fish:
			a = Vector2(.68, .27)
			b = Vector2(-.37, .02)
			lens = Vector3(-.32, 1.18, 6.1)
		"fish":
			arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
			arena.seconds = 241
			arena.player_count = 3
			arena.custom_slots = [-1, 2, 4]
			arena.stage.get_node("SpawnP3").position = Vector3(-3.38, .02, 0)
			a = Vector2(-5.82, .86)
			b = Vector2(-6.28, .86)
			lens = Vector3(-5.06, 1.18, 8.55)
		"fish_combo":
			arena.select_stage(preload("res://scenes/stages/whale_restaurant.tscn"))
			a = Vector2(-5.74, .86)
			b = Vector2(-6.43, .86)
			lens = Vector3(-5.48, 1.16, 9.35)
		"fish_launch":
			b = Vector2(.12, .03)
		"nunchaku":
			arena.select_stage(preload("res://scenes/stages/windmill.tscn"))
			# Timed against the sail contacts before they moved onto the drawn sails
			# (cOZJkHw1MEw M1, about 107 s). 38.7 degrees keeps that contact timing.
			arena.stage.opening_degrees = 38.7
			arena.seconds = 259
			arena.custom_slots = [0, 1]
			a = Vector2(-2.08, 3.52)
			b = Vector2(-.98 if contact_take else .10, 3.48)
			lens = Vector3(-1.53, 4.07, 2.55) if contact_take else Vector3(-.99, 4.07, 3.97)
		"nunchaku_contact":
			arena.select_stage(preload("res://scenes/stages/windmill.tscn"))
			arena.stage.opening_degrees = 38.7 # as "nunchaku"
			a = Vector2(-1.95, 3.52)
			b = Vector2(-.08, 3.48)
			lens = Vector3(-1.03, 4.17, 4.08)
		"staff_turn":
			a = Vector2(1.55, .18)
			b = Vector2(2.78, .21)
			lens = Vector3(-.16, 1.5, 6.05)
		"staff", "staff_deck":
			if shot == "staff":
				arena.custom_slots = [3, -1]
			a = Vector2(1.44, .17)
			b = Vector2(3.82 if shot == "staff" else -3.77, .32)
			lens = Vector3(-.78, 1.69, 6.45) if shot == "staff" else Vector3(-.25, 1.34, 5.75)
		"wall_slam":
			a = Vector2(2.38, .18)
			b = Vector2(2.9, .19)
			lens = Vector3(2.78, 1.78, 8.35)
		"victory":
			a = Vector2(-.2, .01)
			b = Vector2(2.8, .19)
			lens = Vector3(-.2, .26, 3.42)
		"meditate":
			a = Vector2(-.2, .01)
			b = Vector2(2.9, .19)
			lens = Vector3(-.2, .5, 2.75)
		"taunt":
			a = Vector2(3.48, 3.75)
			b = Vector2(-.2, .01)
			lens = Vector3(-.2, 1.04, 15.9)
		"windmill_victory":
			arena.select_stage(preload("res://scenes/stages/windmill.tscn"))
			arena.outfits = arena.outfits.duplicate()
			arena.player_count = 4
			arena.outfits[3] = preload("res://scenes/characters/master_bao.tscn")
			arena.score_limit = 1
			var mill := arena.stage
			var deck: Vector3 = mill.get_node("SpawnP3").position
			mill.get_node("SpawnP3").position = mill.get_node("SpawnP4").position
			mill.get_node("SpawnP4").position = deck
			return true
		"park_taunt":
			arena.mode_name = "King of the Hill"
			arena.seconds = 37
			arena.select_stage(preload("res://scenes/stages/city_park.tscn"))
			arena.outfits = arena.outfits.duplicate()
			arena.outfits[1] = preload("res://scenes/characters/fighter_p1.tscn")
			var park := arena.stage
			park.get_node("SpawnP1").position = park.get_node("SpawnP4").position
			park.get_node("SpawnP2").position = Vector3(.55, 0, 0)
			park.get_node("Camera3D").position = Vector3(-1.79, 2.62, 9.75)
			return true
		_:
			return false
	var stage := arena.stage if arena.stage else arena.get_node("Glade")
	stage.get_node("SpawnP1").position = Vector3(a.x, a.y, 0)
	stage.get_node("SpawnP2").position = Vector3(b.x, b.y, 0)
	var camera := stage.get_node("Camera3D") as Camera3D
	if shot in ["meditate", "taunt", "victory"]:
		camera.h_offset = 0
		camera.v_offset = 0
	camera.position = lens
	return true


# Finish after the match has projected the planar joints onto the visual
# rig. Turn around the spine socket and keep the staff in the right palm.
class Flourish extends Node:
	const HALF_LENGTH := 1.36
	const GRIP_OFFSET := .24
	var player: ActiveRagdollFighter
	var lens: Camera3D
	var torso: Node3D
	var hand: Node3D
	var shaft: Node3D
	var sockets: Dictionary[Node3D, Vector3] = {}

	func _physics_process(_dt: float) -> void:
		if player.action != &"victory":
			return
		var t := player._motion.tick - 57
		var pose := Motion.Pose.performance_key(Motion.VICTORY_ARMS, t)
		# The shaft and both arms share a single pose sample. Reuse the
		# rig's bind sockets rather than carrying spring lag into the loop.
		torso.global_basis = Basis(Vector3.BACK, deg_to_rad(pose[0]))
		for side in ["R", "L"]:
			var upper := torso.get_node("UpperArm" + side) as Node3D
			var lower := upper.get_node("LowerArm" + side) as Node3D
			var i := 2 if side == "R" else 4
			upper.position = sockets[upper]
			lower.position = sockets[lower]
			upper.global_basis = Basis(Vector3.BACK, deg_to_rad(pose[i]))
			lower.global_basis = Basis(Vector3.BACK, deg_to_rad(pose[i + 1]))
		torso.rotate_object_local(Vector3.UP, deg_to_rad(pose[6]))
		var head := torso.get_node("Head") as Node3D
		head.global_basis = Basis(Vector3.BACK, deg_to_rad(pose[1]))
		var lagged := fposmod(t - 4, Motion.VICTORY_PERIOD)
		var angle := deg_to_rad(Motion.Pose.performance_key(Motion.VICTORY_ARMS, lagged)[7])
		# Sweep into depth over the hat and on the low return. Keep
		# both ends clear of the floor and the top of the picture.
		var direction := Vector3(cos(angle), sin(angle), 0)
		var height := hand.global_position.y - player._ground_y - .05
		var above := lens.global_position.y + lens.global_position.z * tan(deg_to_rad(lens.fov * .5)) - hand.global_position.y - .12
		var near_end := HALF_LENGTH - GRIP_OFFSET
		var far_end := HALF_LENGTH + GRIP_OFFSET
		direction.y = clampf(direction.y, -height / far_end, minf(height / near_end, above / far_end))
		direction.z = -sqrt(maxf(0, 1 - direction.length_squared()))
		shaft.global_basis = Basis(Quaternion(Vector3.RIGHT, direction))
		shaft.global_position = hand.global_position + direction * GRIP_OFFSET


func _show_victory() -> void:
	# Cut straight to the winner hold, keeping the fighter live for the pose.
	p2.hide()
	var flourish := Flourish.new()
	flourish.process_physics_priority = arena.process_physics_priority + 1
	flourish.player = p1
	flourish.lens = arena.camera
	flourish.torso = p1.get_node("FighterP1/Pelvis/Torso")
	p1._sync_visuals()
	for arm: Node3D in flourish.torso.find_children("*Arm?", "Node3D", true, false):
		flourish.sockets[arm] = arm.position
	flourish.hand = flourish.torso.get_node("UpperArmR/LowerArmR/HandR")
	staff_model = Targets.prop("staff")
	flourish.shaft = staff_model
	arena.add_child(staff_model)
	arena.add_child(flourish)
	arena.camera.reset_physics_interpolation()
	# Skip Glade's health-bar blur on the small result lettering.
	arena.hud.material = null
	arena.hud.show_result(1)
	# Thin translucent rays leave the feet and staff visible.
	var rays := ColorRect.new()
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var overlay := arena.hud.get_parent()
	overlay.add_child(rays)
	overlay.move_child(rays, 0)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.45)) * vec2(16.0 / 9.0, 1.0);
	float r = length(p);
	float stripe = smoothstep(0.67, 0.99, cos(28.0 * (atan(p.y, p.x) + TIME * 0.27)));
	COLOR = vec4(1.0, 0.87, 0.21, stripe * smoothstep(0.14, 0.42, r) * 0.31);
}
"""
	rays.material = material


func _equip(kind: String) -> void:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	arena.add_child(item)
	item.shattered.connect(func(_at, _impulse): _mark("shatter"))
	item.released.connect(func(_v):
		_mark("throw" if item._thrown else "drop"))
	if not item.pickup(p1):
		printerr("Could not equip ", kind)
		quit(1)


func _mark(event: String) -> void:
	print("[SBS] ", shot, " ", float(tick) / ticks_per_frame, " ", event)


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind == &"hit" and shot in POT_COUNTS and (arena.hud is SoloHud or shot == "recovery"):
		arena.show_multiplier(POT_COUNTS[shot] + target_hits, p2)
		target_hits += 1
	if shot == "whale_restaurant":
		if kind == &"block":
			p1.combat_cue.emit(&"hit", p1._tip())
			arena.mode.scores[0] += 5 if p1.frame >= 53 else 3
			p2._push(Vector3.LEFT * (5.2 if p1.frame >= 35 else 2.8))
		elif kind == &"hit" and p1.frame == p1.juggle_launch:
			_once("launch")
	if shot == "match" and kind == &"block":
		# The opening take shows 10/5 on the first guarded shot.
		# These are presentation scores, independent of knockout scoring.
		if observed.has("projectile") and not observed.has("volley"):
			arena.vfx.trigger(&"return_arc", p2.bodies.Torso.global_position)
			arena.mode.scores[0] = 10
			arena.mode.scores[1] = 5
		elif arena.mode.thrower == 1:
			# The second return is loose and rolls behind P1.
			arena.mode.thrower = -1
			arena.mode.prop.linear_velocity.x *= .56
			arena.mode.prop.linear_damp = 1.15
	if kind == &"recovery_ring" and shot in ["wall_slam", "wall_rebound"]:
		if p1.overhead_grab:
			_mark("ring")
		return
	if kind in [&"wall_dust", &"dive_burst", &"punch", &"kick", &"grab", &"hit", &"block", &"parry", &"recovery_ring"]:
		_mark(kind)
	elif kind in [&"chi_charge", &"slam", &"chi_pulse", &"lightning_explosion", &"firefly_burst"]:
		_mark(kind)


# Sample confirmed gameplay state on the following physics tick. A rejected
# input must never satisfy a shot's event check.
func _once(event: String) -> void:
	if not observed.has(event):
		observed[event] = true
		_mark(event)


func _loose(kind: String, x: float, y: float) -> WeaponProp:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	item.position = Vector3(x, y, 0)
	arena.add_child(item)
	return item


func _pot_take(f: int, edge: bool) -> void:
	if edge and f == 6:
		p1.press(&"grab", Vector2(-1, -1))
	p1.set_move(-.66 if f >= 0 and f < 38 else (1.0 if f >= 38 and f < 58 else 0.0))
	if edge and f == 48:
		p1.press(&"throw", Vector2(1, .10))
	var close := smoothstep(40, 90, f)
	arena.camera.position = Vector3(.12, 1.24, 6.36).lerp(Vector3(1.21, .84, 4.25), close)


func _drive_prop_runup(f: int, edge: bool) -> void:
	if shot == "fish_arc" and edge and f == 1:
		p2.press(&"firefly", Vector2(-1, .8))
	if shot == "pot_arc":
		# T3940 starts fifteen ticks before the close carry take.
		_pot_take(f - 15, edge)
	elif edge and f == 10:
		if shot == "fish_arc":
			arena.mode.handle_input(0, &"grab", Vector2.DOWN)
		else:
			p1.press(&"grab", Vector2(1, -1))
	var cast := {"fish_arc": 43, "staff_slide": 49, "pot_pair": 49}
	if edge and f == cast.get(shot):
		var aim := Vector2(1, .17)
		if shot == "fish_arc":
			aim = Vector2(1, .56)
		elif shot == "staff_slide":
			aim = Vector2(1, -.28)
		p1.press(&"throw", aim)
	# T 3794–3824 tracks the *other* vessel. Start it tumbling during
	# preroll, then let Jolt resolve both impacts independently.
	if shot == "pot_pair" and edge and f == 50:
		second_pot = _loose("clay_pot", -3.2, 2.35)
		second_pot.rotation.z = .25
		second_pot.angular_velocity.z = -4
		second_pot.linear_velocity = Vector3(.4, -3.6, 0)
	if is_instance_valid(second_pot):
		# T3822–3824. Reach for the intact pot on the way back.
		p1.set_move(-1 if f >= 76 else 0, true)
		if edge and f == 85:
			p1.press(&"grab", Vector2(-1, -1))
		arena.camera.position.x = -.55 - .19 * smoothstep(80, 104, f)
		if second_pot.linear_velocity.y < -2:
			_once("fall")
		if observed.has("fall") and second_pot.get_contact_count() > 0:
			_once("contact")
		if observed.has("contact") and second_pot.linear_velocity.y > .5:
			_once("bounce")


func _throw_at_target(thrower: ActiveRagdollFighter, f: int, edge: bool) -> void:
	var pickup := 29 if shot == "staff_slide" else 26
	if shot == "fish_arc":
		thrower.set_move(.55 if f < 14 else (.14 if f >= 40 and f < 60 else 0.0), true)
		var tip := prop.global_position if arena.mode.thrower == 1 else thrower.hand_position()
		if f < 19 or (f >= 48 and arena.mode.scores[1] == 10):
			arena.vfx.throw_trail(last_tip, tip)
		last_tip = tip
		if edge and f == 26:
			arena.mode.handle_input(1, &"grab", Vector2(0, -1))
		if edge and f == 43:
			p1._launch(Vector3(-2.2, 6.2, 0))
		if edge and f == 48 and thrower.holding_prop:
			# A short hop leaves the opening clear above the rim.
			thrower._launch(Vector3(1.1, 5.1, 0))
	elif shot == "staff_slide":
		thrower.set_move(.85 if f >= 61 and f < 130 else 0.0)
	elif shot == "pot_pair":
		thrower.set_move(.55 if f >= 42 and f < 61 else (-.65 if f >= 84 else 0.0))
		if edge and f == 55:
			second_pot = _loose("clay_pot", -.37, .36)
		if edge and f == 96:
			thrower.press(&"grab", Vector2(-1, -.85))
	else:
		thrower.set_move(.38 if f >= 37 and f < 70 else 0.0)
	if shot != "fish_arc" and edge and f == pickup:
		thrower.press(&"grab", Vector2(1, -1) if shot == "staff_slide" else Vector2.ZERO)
	var release := 72 if shot == "pot_arc" else (62 if shot == "staff_slide" else 58)
	if edge and f == release - (9 if shot in ["pot_arc", "pot_pair"] else 8):
		var aim := Vector2(1, .31 if shot == "pot_arc" else .21)
		if shot == "fish_arc":
			aim = Vector2(1, .41)
		elif shot == "staff_slide":
			aim = Vector2(1, -.28)
		thrower.press(&"throw", aim)


func _drive_prop(f: int, edge: bool) -> void:
	var thrower := p2 if shot == "fish_arc" and follow_throw else p1
	if follow_throw:
		_throw_at_target(thrower, f, edge)
	else:
		_drive_prop_runup(f, edge)
	if is_instance_valid(second_pot) and second_pot.holder == p1 and p1.held_prop == second_pot:
		_once("catch")
	if not is_instance_valid(prop):
		return
	if follow_throw and shot == "fish_arc" and thrower.holding_prop and prop.global_position.distance_to(thrower.hand_position()) > .2:
		return
	if thrower.held_prop == prop or thrower.holding_prop:
		_once("hold")
	if shot == "fish_arc":
		if arena.mode.thrower == (1 if follow_throw else 0):
			_once("throw")
		if not follow_throw:
			if arena.mode.scores[0] > 0:
				_once("goal")
			arena.camera.position.x = 2.2 + .62 * smoothstep(45, 84, f)
	if not observed.has("throw"):
		return
	var v := prop.linear_velocity
	if shot == "staff_slide":
		if not follow_throw:
			p1.set_move(1.0 if f >= 96 and f < 134 else 0.0, true)
			arena.camera.position.x = .06 + .32 * smoothstep(90, 140, f)
		if prop.get_contact_count() > 0 and v.x > 1:
			_once("slide")
		# Require a quarter second with negligible translation and rotation.
		quiet_ticks = quiet_ticks + 1 if v.length() < .1 and absf(prop.angular_velocity.z) < .1 else 0
		if quiet_ticks >= 15 * ticks_per_frame:
			_once("settle")
	elif v.x > (1 if follow_throw else 8):
		if v.y > .5:
			_once("ascent")
		elif observed.has("ascent") and v.y < -.1:
			_once("descent")


func _drive_press(f: int, edge: bool) -> void:
	var grab := 0 if shot == "bank_slide" else (12 if shot == "grip_lift" else 10)
	if shot == "grip_lift":
		p1.set_move(1.0 if f < 10 else (-.65 if f >= 60 else 0.0), true)
		if edge and f == 67:
			p1.press(&"jump")
	elif shot == "bank_slide":
		p1.set_move(.86 if f >= 122 else 0.0)
		if f >= 123:
			p2.set_move(-.8)
		if edge and f >= 127 and p2.grounded and not p2.in_hitstun() and not p2._jumping:
			p2.press(&"jump")
	elif shot == "wall_rebound":
		p1.set_move(1.0 if f >= 169 else 0.0, true)
		if edge and f == 165:
			p1.press(&"jump", Vector2(0, -1))
	if edge and f == grab:
		p1.press(&"grab", Vector2.RIGHT)


func _drive_fighter(f: int, edge: bool) -> void:
	if p1.overhead_grab:
		_drive_press(f, edge)
	elif shot == "grip_lift":
		_grab_take(f, edge)
	elif edge and f == 10:
		p1.press(&"grab", Vector2.RIGHT)
	if p1.carrying == p2 and p2.held_by == p1:
		if not observed.has("latch"):
			latch_position = p2.pelvis.global_position
			_once("latch")
		var lifted := p1._lift_time >= 14 if p1.overhead_grab else p1.action == &""
		if lifted:
			_once("hold")
			var travel := p2.pelvis.global_position - latch_position
			if travel.y > .4 and absf(travel.x) > .4:
				_once("carry")
	if shot == "wall_rebound" and not p1.overhead_grab:
		# Follow the captive off the deck after the rebound.
		p1.set_move(1 if f >= 109 and f < 157 else (-.6 if f >= 179 and f < 205 else 0), true)
		var pan := smoothstep(50, 92, f)
		var drop := smoothstep(90, 146, f)
		var settle := smoothstep(157, 207, f)
		arena.camera.position = Vector3(1.37 + .62 * pan, 3.10 + .59 * pan - 2 * drop - .69 * settle,
			4.5 + 1.9 * drop - 1.84 * settle)
	elif shot == "up_toss":
		# C/U opens mid-stride. Follow the loaded waist, then the rising
		# target. The carrier walks to the landing point and stays on the deck
		# (a jump now lands on the glade's upper-right branch, which is solid).
		p1.set_move(1 if (f >= 59 and f < 107) or (f >= 224 and f < 232) else 0, true)
		var wide := smoothstep(211, 247, f) * (1.0 - smoothstep(269, 310, f))
		var x := p1.pelvis.global_position.x / p1.H
		if f >= 211:
			x = lerpf(p2.pelvis.global_position.x / p1.H, x, .32)
		arena.camera.position = Vector3(x - .38 * (1 - smoothstep(66, 100, f)),
			.94 + 1.36 * wide, 4.7 + 3.35 * wide)
	elif shot == "bank_slide" and not p1.overhead_grab:
		if edge and f == 68:
			p1.press(&"kick")
		if p1.carrying and p1._swing_hit:
			_once("sweep")
		var pan := smoothstep(92, 143, f)
		arena.camera.position = Vector3(-2.74 + 1.52 * pan, .98, 4.65 + 1.14 * pan)
	if shot == "grip_lift":
		return
	var windup := 189 if shot == "up_toss" else (81 if shot == "bank_slide" else 47)
	if p1.overhead_grab:
		windup = 19 if shot == "bank_slide" else 31
	if edge and f == windup:
		var aim := Vector2(1, .70 if p1.overhead_grab else .38)
		if shot == "up_toss":
			aim = Vector2(0, 1)
		elif shot == "bank_slide":
			aim = Vector2(1, -1)
		p1.press(&"throw", aim)
	if p2._thrown_timer > 0:
		_once("throw")
	if not observed.has("throw"):
		return
	var v := p2._velocity()
	if p2._wall_slammed:
		_once("wall_slam")
		if v.x < -2 and (p1.overhead_grab or v.y > 1):
			_once("rebound")
	if shot == "up_toss" and v.y > 8:
		_once("ascent")
	if feel_tech:
		if p2.air_control_state() == &"recovering":
			_once("recover")
		elif observed.has("recover") and not p2.knocked_down and p2.grounded:
			if not observed.has("feet"):
				feet_frame = f
			_once("feet")
		if observed.has("recover"):
			# Follow the toss with a strike on the landed fighter
			# (combo popup + gold contact flash): close in while the victim
			# falls and throw the punch ~2 ticks before touchdown so the flash
			# peaks 3 frames after the feet land.
			var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
			p1.set_move(signf(gap) if absf(gap) > .55 * p1.H else 0, true)
			var landing := p2.pelvis.global_position.y < 1.45 or observed.has("feet")
			if edge and landing and absf(gap) < .75 * p1.H and not observed.has("strike"):
				p1.press(&"punch")
				_once("strike")
	if v.y < -5:
		_once("descent")
	if observed.has("descent") and not observed.has("floor"):
		for part: RigidBody3D in p2.bodies.values():
			if arena.stage.get_node("Floor") in part.get_colliding_bodies():
				landing_x = p2.pelvis.global_position.x
				_once("floor")
				break
	if not observed.has("floor"):
		return
	if shot == "up_toss":
		var head: RigidBody3D = p2.bodies.Head
		if head.get_contact_count() > 0:
			head_low = minf(head_low, head.global_position.y)
		if p2.knocked_down and head.global_position.y > head_low + .06:
			_once("floor_bounce")
	else:
		var sliding := p2._sliding if p1.overhead_grab else p2.grounded
		if sliding and absf(p2.pelvis.global_position.x - landing_x) > (.16 if p1.overhead_grab else .4) and absf(v.x) > 1:
			_once("slide")
		quiet_ticks = quiet_ticks + 1 if p2.grounded and v.length() < .85 else 0
		if quiet_ticks >= (6 if p1.overhead_grab else 9) * ticks_per_frame:
			_once("settle")


func _prepare_air() -> void:
	arena.camera.h_offset = 0
	arena.camera.v_offset = 0
	arena.camera.reset_physics_interpolation()
	targets = Targets.new()
	arena.add_child(targets)
	targets.radius = .46
	if shot in ["air_punch", "air_kick", "trunk_slide"]:
		targets.place(Vector3(2.35, 2.03, 0), Color("254669"))
	if shot in ["air_punch", "air_kick"]:
		targets.place(Vector3(1.68, 4.93, 0) if shot == "air_kick" else Vector3(2.02, 4.61, -.41), Color("254669"))
	if shot == "air_punch":
		targets.place(Vector3(-.41, 6.45, 0), Color("254669"))
	if shot == "trunk_slide":
		p1._drop_time = .85
		p1._launch(Vector3(4.2, 4.3, 0))
		p1.direction_track.gravity = 16.35
		arena.camera.global_position = Vector3(1.6, 3.9, 12)
	if shot == "plank_jumps":
		p1.direction_track.lift = 15.2
		arena.camera.global_position = Vector3(-1.5, 4.95, 11.4)
		# In the crossing the fighter passes in front of the two red
		# targets. Keep their faces behind the wrist and the raised knee.
		targets.radius = .91
		for x in [-1.96, -.01]:
			targets.place(Vector3(x, 7.02, -.73), Color("b83b21"))
	var pink := shot in ["air_punch", "ledge_swing"]
	var rig := p1.get_node("FighterP1")
	var head := rig.get_node("Pelvis/Torso/Head")
	for child in head.get_children():
		if child.name in Parts.HAIR_MESHES:
			child.hide()
	var hair := Parts.piece(Parts.HAIR, 13 if pink else 1)
	head.add_child(hair)
	if pink:
		_glow_pink(hair)
	var palette := {"Trousers": Color("2656e2" if pink else "22212a"), "Jacket": Color("d69572" if pink else "292529")}
	for mesh: MeshInstance3D in rig.get_node("Pelvis").find_children("*", "MeshInstance3D", true, false):
		var material := mesh.mesh.surface_get_material(0)
		if material and material.resource_name in palette:
			var part := material.resource_name
			mesh.material_override.set_shader_parameter("pigment", palette[part])


func _drive_air(f: int, edge: bool) -> void:
	var hip := p1.pelvis.global_position
	var camera := arena.camera
	match shot:
		"air_punch", "air_kick":
			var boot := shot == "air_kick"
			p1.set_move(1 if f >= (0 if boot else 7) and f < (42 if boot else 38) else 0, true)
			if edge and f == (6 if boot else 2):
				p1.press(&"jump")
			if edge and f == (21 if boot else 23):
				p1.press(&"kick" if boot else &"punch", Vector2(1, -.39) if boot else Vector2.RIGHT)
			if p1._air_strike() and not p1.grounded:
				_once("air_" + String(p1.action))
			var tip := p1._tip()
			if p1._air_strike() and p1._phase_started and p1.frame <= p1._window().x + p1._window().y:
				if targets.strike(last_tip, tip, .18):
					(arena as Solo).break_air_target(tip)
					arena.show_multiplier(4 if boot else 3, p1)
					_once("break")
			last_tip = tip
			var pan := smoothstep(9, 60, f)
			var rise := .18 if boot else .47
			var follow := sin(PI * smoothstep(5, 59, f))
			camera.position = Vector3(.08 + (.97 if boot else .62) * pan, 2.39 + .10 * pan + rise * follow, 7.12 + .12 * pan)
		"trunk_slide":
			_wall_descent(f, edge)
		"plank_jumps":
			_cross_decks(f, edge)
		"ledge_swing":
			if edge and f == -9:
				p1.press(&"jump", Vector2(0, -1))
			if edge and f == -3:
				p1.press(&"grab", Vector2(0, 1), true)
			if p1.grip:
				_once("pin")
				p1.set_move(1 if f >= 36 else 0, true)
				var radius := hip - p1.grip.global_position
				if radius.y > .5:
					_once("inversion")
				if observed.has("inversion") and radius.y < -.6:
					_once("return")
				if observed.has("return") and radius.x > .6 and radius.y > -.22 and f >= 150:
					p1.press(&"jump")
			elif p1._jump_take == 2:
				_once("release")
				p1.set_move(.68 if f < 244 else 0, true)
				if p1._on_deck and p1.grounded and hip.x > 0:
					_once("crossed")
			var pan := smoothstep(183, 237, f)
			camera.position = Vector3(.49, 1.10 + 1.31 * pan, 6.46 + 2.64 * pan)
		"air_dive":
			if edge and f in [-37, -9]:
				p1.press(&"jump")
			if edge and f == 0:
				p1.press(&"punch", Vector2(0, -1))
			if p1.action == &"dive":
				_once("dive")
	if p1.grounded and p1._on_deck and hip.y > 2.3 * p1.H:
		_once("upper_deck")


func _drive_target(f: int, edge: bool) -> void:
	var flying := shot == "kick_heavy_flying"
	if flying:
		var pan := smoothstep(23, 68, f)
		arena.camera.position = Vector3(.42, 2.22, 7.35).lerp(Vector3(1.02, 2.25, 7.85), pan)
	else:
		var pan := smoothstep(23, 70, f)
		arena.camera.position = Vector3(2, 1.22, 4.3).lerp(Vector3(1.54, .98, 3.94), pan)
		p1.set_move(-1.0 if f >= 49 else 0.0, true)
	if edge and f == (22 if flying else 23):
		p1.press(&"heavy_kick" if flying else &"heavy_punch", Vector2(0, 1) if flying else Vector2.LEFT)
	if (p1._flying and not p1.grounded) or p1._strike == &"punch_heavy":
		_once(shot)
	# Use the tutorial's swept test, including the gap between simulation samples.
	var tip := p1._tip()
	if observed.has(shot) and p1._phase_started and p1.action != &"":
		var win := p1._window()
		if p1.frame <= win.x + win.y and targets.strike(last_tip, tip, .18, 0 if flying else p1.facing):
			arena.vfx.trigger(&"hit" if flying else &"disc_break", tip)
			_once("break")
	last_tip = tip
	if flying and observed.has("break") and p1.grounded and p1._on_deck and p1.pelvis.global_position.y > 2.3 * p1.H:
		_once("upper_deck")


func _drive_string(f: int, edge: bool) -> void:
	# Both cuts play the same uninterrupted match. Cross beneath the first
	# launch and turn for the kick opener as the opponent returns to earth.
	var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
	var side := -1 if f < 103 else 1
	var cross_under := (f >= 60 and f < 65) or (f >= 72 and f < 103)
	# Step in for the short cross while the instructor is arched away.
	var reach := .83 if p1._combo_extended and p1._combo_step == 1 else 1.09
	var approach := gap * side > reach and f >= 16 and (f < 65 or (f >= 113 and f < 191) or f >= 206)
	p1.set_move(side if cross_under or approach else 0.0, true)
	if edge:
		if f in [16, 36, 55]:
			p1.press(&"punch", Vector2.LEFT)
		elif f in [123, 134, 158, 180]:
			p1.press(&"kick" if f in [123, 180] else &"punch", Vector2.RIGHT)
	if p2.knocked_down and gap > .65:
		_once("cross_under")
	var elevation := maxf(0, p2.pelvis.global_position.y / p2.H - .5)
	var center := (p1.pelvis.global_position.x + p2.pelvis.global_position.x) / (2 * p1.H)
	# Tilt the framing toward the grounded fighter. At the apex the
	# camera must still leave room below the attacker's support foot.
	var distance := 3.89 + maxf(elevation * .95, absf(gap) / p1.H - 1)
	arena.camera.position = Vector3(center - .09, .75 + elevation * .33, distance)
	if p2.knocked_down and elevation > 2.0:
		_once("canopy")


func _grab_take(f: int, edge: bool) -> void:
	var held := p1.carrying == p2 and p2.held_by == p1
	if held and p1.action == &"":
		_once("hold")
	if shot == "grab_escape":
		if edge and f == 4:
			p1.press(&"grab", Vector2.RIGHT)
		if edge and f in [68, 116]:
			p1.press(&"kick")
		if held and p1._swing_hit:
			_once("sweep")
		if edge and f in [132, 138, 146, 152]:
			p2.press(&"punch")
		if held and p2._escape_meter > 0:
			_once("struggle")
		if observed.has("struggle") and not p2.held_by and not p1.carrying and p2._velocity().y > 3:
			_once("escape")
		arena.camera.position.y = .93 + .34 * smoothstep(149, 166, f)
	elif shot == "wall_slam":
		# Complete the two-hand hold before winding up, keeping the
		# separation near T5617 and the tree flash near T5622.
		if edge and f == 8:
			p1.press(&"grab", Vector2.RIGHT)
		if edge and f == 32:
			p1.press(&"throw", Vector2.RIGHT)
		if p2._thrown_timer > 0:
			_once("throw")
		if p2._wall_slammed:
			_once("wall_slam")
		var zoom := smoothstep(3, 49, f)
		arena.camera.position = Vector3(2.78, 1.78, 8.35).lerp(Vector3(2.28, .89, 4.72), zoom)
		arena.camera.position.x -= .24 * smoothstep(63, 94, f)
	else:
		p1.set_move(1 if f < 12 or f >= 51 else 0)
		if edge and f == 12:
			p1.press(&"grab", Vector2.RIGHT)
		if edge and f == (66 if shot == "grab_hold" else 64):
			p1.press(&"jump")
		if held and p1._jumping and not p1.grounded:
			_once("carry_jump")
		var center := (p1.pelvis.global_position + p2.pelvis.global_position) * .5 / p1.H
		arena.camera.position.x = lerpf(arena.camera.position.x, center.x + .08, .075)
		arena.camera.position.y = .98 + .16 * smoothstep(20, 45, f) + .94 * smoothstep(62, 84, f)


func _follow_throw() -> void:
	var lens := arena.camera as ArenaCamera
	var a := p1.pelvis.global_position
	var b := p2.pelvis.global_position
	var throwing := observed.has("throw")
	var focus := a.lerp(b, .65 if throwing else .5)
	var depth := 8.6
	focus.y += .38
	match shot:
		"wall_rebound", "bank_slide":
			if p2._throw_flight:
				focus += p2._velocity().limit_length(7) * .15
				focus.y = maxf(focus.y, 1.2)
			depth = 8.0 if p2._throw_flight else 9.8
		"grip_lift":
			depth = 7.1
			if not p1.grounded:
				focus.y += maxf(0, p1._velocity().y * .12)
		"pot_arc", "pot_pair":
			if shot == "pot_pair":
				depth = 10.15 if throwing else 10.95
				focus.x += .5
				focus.y += .37
			else:
				# Track the carry, then push in on the actual fracture.
				depth = 6.35 if observed.has("contact") else (7.5 if throwing else 8.1)
		"staff_slide":
			depth = 9.9 if throwing else 11.2
		"fish_arc":
			depth = 7.15 if throwing else 7.85
			focus = b.lerp(arena.mode.basket.global_position, .51)
	if throwing and is_instance_valid(prop) and (prop._thrown or (shot == "fish_arc" and arena.mode.thrower == 1)):
		focus = focus.lerp(prop.global_position, .19)
	lens.follow_action(focus, depth, 1.0 / Engine.physics_ticks_per_second, 11 if shot == "pot_arc" else 6)


func _drive_move(f: int, edge: bool) -> void:
	if arena is Solo:
		(arena as Solo).tick(1.0 / 120)
	match shot:
		"feel_air_steer":
			# A running jump reversed at the crest, then a standing jump
			# steered right after takeoff. The doll leans into each pull.
			var axis := 0.0
			if f >= 6 and f < 30:
				axis = 1.0
			elif f >= 30 and f < 58:
				axis = -1.0
			elif f >= 84 and f < 122:
				axis = 1.0 if f >= 92 else 0.0
			p1.set_move(axis, f < 58)
			if edge and f in [18, 84]:
				p1.press(&"jump")
				_once("jump")
			if absf(p1.air_lean_degrees()) > 8:
				_once("lean")
			if f == 30:
				_once("reverse")
			if p1.grounded and observed.has("reverse"):
				_once("land")
			var follow := p1.pelvis.global_position.x
			arena.camera.position.x = move_toward(arena.camera.position.x, follow + .2, .05)
		"punch_heavy", "kick_heavy_flying":
			_drive_target(f, edge)
		"kick_heavy_ground":
			if edge and f == 24:
				p1.press(&"heavy_kick", Vector2(1, .21))
			if p1._strike == &"kick_heavy" and p1.grounded and not p1._flying:
				_once(shot)
			# Keep the support foot clear of the lower edge even at
			# the crest. Start widening as soon as the shin extends.
			arena.camera.position.y = .68 + .97 * smoothstep(30, 54, f)
			arena.camera.position.x = -.35 + .43 * smoothstep(31, 60, f)
			arena.camera.position.z = 3.94 + 3.28 * smoothstep(28, 52, f)
		"block":
			if edge and f == 16:
				p1.press(&"guard", Vector2.RIGHT)
			if edge and f == 36:
				p2.press(&"punch", Vector2.LEFT)
			if edge and f == 87:
				p1.release_action()
			if f >= 67:
				# T 191.94. A short dip at the brow precedes a second lift.
				var lift := smoothstep(67, 71, f) - smoothstep(79, 81, f) + smoothstep(81, 83, f)
				p1.set_aim(Vector2.from_angle(PI * .5 * lift))
			if p1._blocking(Vector3.UP) and p1._direction.y > .9:
				_once("high_guard")
			elif p1._blocking(Vector3.RIGHT) and p1._direction.x > .9:
				_once("side_return" if observed.has("high_guard") else "side_guard")
			arena.camera.position.x = 2.61 + .19 * smoothstep(20, 47, f)
		"getup_prone":
			# A rearward sweep with travel to the right. Let the physical
			# landing choose the get-up and fail the shot if it is supine.
			if edge and f == 26:
				p2.receive_hit(p1, 14, Vector3(5.95, 2.45, 0), false, false, p2.HitTier.SWEEP_KNOCKDOWN, Vector3.LEFT)
			if edge and f == 32:
				arena.fighters[1].press(&"kick", Vector2.RIGHT)
			if f >= 60:
				p2.set_move(1, true)
			arena.camera.position.x = .44 + .68 * smoothstep(57, 90, f)
			if p2._motion and p2._motion.clip == &"getup_prone":
				_once(shot)
			if observed.has(shot) and p2.grounded and not p2.in_hitstun():
				_once("standing")
		"combo_string", "combo_drop_in", "combo_launch":
			_drive_string(f, edge)
		"pot_arc", "pot_pair", "staff_slide", "fish_arc":
			_drive_prop(f, edge)
		"grip_lift", "wall_rebound", "up_toss", "bank_slide":
			_drive_fighter(f, edge)
		"air_punch", "air_kick", "trunk_slide", "plank_jumps", "ledge_swing", "air_dive":
			_drive_air(f - (50 if shot == "air_dive" else 20), edge)
		"duel_air_punch", "duel_air_kick":
			if shot == "duel_air_kick":
				p1.set_move(1.0 if f < 34 else 0.0, true)
			if edge and f == 5:
				p1.press(&"jump")
				if shot == "duel_air_punch":
					p2.press(&"jump")
			if edge and f == 27:
				p1.press(&"punch" if shot == "duel_air_punch" else &"kick", Vector2.RIGHT)
			if p1._air_take >= 0 and not p1.grounded:
				_once("air_" + String(p1.action))
		"duel_lightning":
			if edge and f == 6:
				p1.press(&"lightning_ball", Vector2(1, .6), true)
			if edge and f == 53:
				p1.release_action()
			if not p1._projectiles.is_empty():
				_once("lightning_ball")
		"duel_slam":
			if edge and f == 8:
				p1.press(&"slam")
		"duel_firefly":
			if edge and f == 5:
				p1.press(&"firefly", Vector2.RIGHT)
			if p1.action == &"firefly" and not p1.grounded and p1.frame >= 12:
				_once("firefly")
		"meditate", "taunt", "victory":
			var actor := p2 if shot == "taunt" else p1
			if edge and f == 4:
				actor.press(shot, Vector2.ZERO, shot != "taunt")
			if actor.action == shot and actor.frame >= 12:
				_once(shot)
			if shot == "meditate":
				var lift := smoothstep(46, 88, f)
				arena.camera.global_position = Vector3(-.34, .75 + lift * .50, 4.7 - .42 * lift)
			elif shot == "victory":
				if p1.frame >= Motion.VICTORY_PERIOD:
					p1.frame -= Motion.VICTORY_PERIOD
				arena.camera.global_position.z = 5.82 - .18 * smoothstep(76, 156, f)
			else:
				p1.set_move(-.72 if f < 56 else 0.0)
				# The visible score advances four times during P2's gesture.
				if actor.action == &"taunt":
					arena.mode.scores[1] = 33 + clampi(int((actor.frame - 2) / 12), 0, 4)
		"windmill_victory":
			var winner := arena.fighters[3]
			if edge and f == 2:
				p2.receive_hit(winner, 100, Vector3.RIGHT * 6, false)
			if arena.hud.result == 4 and winner.action == &"victory" and winner.frame >= 12:
				_once("victory")
		"park_taunt":
			arena.camera.position.x = -1.79 + .11 * smoothstep(8, 56, f)
			if edge and f == 1:
				p1.press(&"jump", Vector2.DOWN)
			p1.set_move(-.82 if f < 48 else 0.0, true)
			if edge and f == 8:
				arena._press(1, &"taunt", Vector2.ZERO)
			if p2.action == &"taunt" and p2.frame >= 12:
				_once("taunt")
		"grab_hold", "wall_slam", "grab_escape":
			_grab_take(f, edge)
		"staff":
			_drive_staff(f, edge)
		"staff_deck":
			p1.set_move(-1.0 if f < 66 else (.8 if f > 93 and f < 134 else 0.0))
			if edge and f == 24:
				p1.press(&"jump")
			if edge and f == 69:
				p1.swing_prop(Vector2.UP, true)
			elif edge and f < 68:
				prop.swing(Vector2.from_angle(deg_to_rad(24 * sin(f * .13))))
			if not p1.grounded and p1.pelvis.linear_velocity.y > 4:
				_once("jump")
			if p1.grounded and p1.pelvis.global_position.y > 2.7:
				_once("deck")
			var centre: Vector3 = prop.get_node("Collision").global_position
			var tip := prop.global_basis.x * 1.36
			if targets.strike(centre - tip, centre + tip, .05):
				_mark("target")
			var pan := smoothstep(21, 78, f)
			arena.camera.position = Vector3(-.25, 1.34, 5.75).lerp(Vector3(-1.25, 2.17, 4.68), pan)
		"staff_turn":
			if edge and f == 4:
				p1.swing_prop(Vector2.UP, true)
			if p1.held_prop and p1._motion and p1._motion.clip == p1.Motion.STAFF:
				if p1._motion.tick >= 10 and absf(p1.held_prop.angular_velocity.z) > 5:
					_once("turn")
				if p1._motion.tick >= 49 and p1.held_prop.angular_velocity.z < 0:
					_once("recoil")
			arena.camera.position.x = -.16 + .19 * sin(PI * f / 54.0)
		"fish" when not short_fish:
			if edge and f == 9:
				p2.swing_prop(Vector2.UP, true)
			if p2.held_prop == prop and p2._weapon_clock > 0 and absf(prop.angular_velocity.z) > 5:
				_once("fish")
			if p1.knocked_down and p1.pelvis.linear_velocity.y > 6:
				_once("launch")
			if f >= 62 and p2.grounded and prop.holder == p2 and p1.health == 90:
				_once("retained")
			arena.camera.position.y = 1.18 + .32 * smoothstep(38, 66, f)
			arena.camera.position.z = 8.55 - .4 * smoothstep(4, 54, f)
		"nunchaku" when contact_take:
			_spin_strike(f - 4, edge)
		"nunchaku":
			p2.set_move(-.08 if f == 26 else 0.)
			if edge and f in [14, 55]:
				p1.swing_prop(Vector2.UP, true)
			if edge and f == 27:
				p2.swing_prop(Vector2.LEFT, true)
			if p1.held_prop and p1._weapon_clock > 0 and absf(prop.angular_velocity.z) > 5:
				_once("nunchaku")
			if p2.bodies.Torso.rotation_degrees.z > 28:
				_once("lean")
			if f >= 72 and p1.grounded and p2.grounded and p1.health == 100 and p2.health == 100 \
					and p2.pelvis.global_position.x - p1.pelvis.global_position.x > 3.3:
				_once("planted")
		"nunchaku_contact", "fish", "fish_combo", "fish_launch":
			if shot == "fish_combo":
				if edge and f in [7, 30]:
					p1.swing_prop(Vector2(-1, .65 if f == 7 else -.45))
				if edge and f == 51:
					p1.press(&"jump")
				if observed.has("fish") and not p1.grounded and p1.pelvis.linear_velocity.y > 4:
					_once("jump")
				p1.set_move(-.68 if f >= 9 and f < 39 else 0.0)
				arena.camera.position.z = 9.35 - .6 * smoothstep(4, 54, f)
			elif shot == "fish":
				p1.set_move(-.42 if f < 12 else 0.0)
				if edge and f == 18:
					p1.swing_prop(Vector2.UP)
				if edge and f == 36:
					p1.swing_prop(Vector2(-1, -.1))
			elif shot == "fish_launch":
				if edge and f == 22:
					p1.swing_prop(Vector2.DOWN)
				if edge and f == 34:
					p1.swing_prop(Vector2(1, -.3))
			else:
				if edge and f in [1, 42]:
					p1.swing_prop(Vector2.UP, true)
				if edge and f in [11, 52]:
					p2.swing_prop(Vector2.UP, true)
				p1.set_move(.85 if f >= 28 and f < 56 else 0.0)
				p2.set_move(-.55 if f >= 34 and f < 48 else 0.0)
				arena.camera.position.x = -1.03 + .19 * smoothstep(32, 60, f)
			if p1.held_prop and p1._weapon_clock > 0 and absf(p1.held_prop.angular_velocity.z) > 5:
				_once(p1.held_prop.kind)
		"pot_carry", "crate_carry", "crate_break":
			if shot == "pot_carry":
				_pot_take(f, edge)
			elif shot == "crate_break":
				if edge and f == 8:
					p1.press(&"grab", Vector2(1, -1))
				p1.set_move(1.0 if f >= 19 and f < 51 else 0, true)
				var follow := smoothstep(19, 83, f)
				arena.camera.position = Vector3(.78, 1.93, 9.2).lerp(Vector3(2.39, 1.16, 6.45), follow)
				if p1.held_prop and not p1.grounded and p1.pelvis.global_position.y < 4:
					_once("descent")
				if edge and f == 86:
					p1.press(&"throw", Vector2(1, .22))
			else:
				p1.set_move(-1.0 if f >= 27 and f < 85 else 0.0)
				if edge and f == 32:
					p1.press(&"jump")
				# Track the ascent immediately so the box stays below
				# the upper edge through the first half of the jump.
				var airborne := 1.0 - pow(1.0 - clampf((f - 30) / 28.0, 0, 1), 2)
				arena.camera.position = Vector3(.79, .74, 4.56).lerp(Vector3(.03, 1.93, 6.64), airborne)
				if p1.held_prop and p1.grounded and p1.pelvis.global_position.y > 2.5:
					_once("deck")
			if p1.held_prop and p1._carry_clock >= 20 and (shot == "crate_break" or absf(p1.pelvis.linear_velocity.x) > .5):
				_once(p1.held_prop.kind)


# World-space stick direction at the reversals of the platform take.
# The weapon motor supplies the response, with no edits to the shaft,
# fighter transforms, hit results or fall after release.
const STAFF_AIM := [
	Vector2(0, 88), Vector2(5, 77), Vector2(16, -53), Vector2(21, -45),
	Vector2(32, 36), Vector2(44, -14), Vector2(50, -21), Vector2(65, 51),
	Vector2(72, 26), Vector2(78, -31), Vector2(86, 22), Vector2(96, -24),
	Vector2(111, 28), Vector2(124, -8), Vector2(136, 6), Vector2(144, 0),
]


func _drive_staff(f: int, edge: bool) -> void:
	if f < 69:
		p1.set_move(-1, f < 23)
	else:
		p1.set_move(.92 if f >= 93 and f < 118 else 0.)
	if edge and f == 26:
		p1.press(&"jump")
	if edge and f == 142:
		p1.press(&"throw", Vector2(0, -1))
	if edge and f < 142:
		for i in range(1, STAFF_AIM.size()):
			var b: Vector2 = STAFF_AIM[i]
			if f <= b.x:
				var a: Vector2 = STAFF_AIM[i - 1]
				var pitch := remap(f, a.x, b.x, a.y, b.y)
				p1.swing_prop(Vector2.from_angle(deg_to_rad(pitch)) * .65)
				break
	if not p1.grounded and p1.pelvis.linear_velocity.y > 4:
		_once("jump")
	if p1.grounded and p1.pelvis.global_position.y > 2.7:
		_once("deck")
	var centre: Vector3 = prop.get_node("Collision").global_position
	var tip := prop.global_basis.x * 1.36
	# These one-way deck targets take a strike from above the boards.
	var before := targets.discs.duplicate()
	var low := not observed.has("jump") and absf(prop.angular_velocity.z) > 6
	if (low or observed.has("deck")) and targets.strike(centre - tip, centre + tip, .05):
		_mark("ground_target" if low else "target")
		for disc in before:
			if disc not in targets.discs:
				arena.vfx.trigger(&"staff_break", disc.global_position)
	if prop._thrown and absf(sin(prop.rotation.z)) < .16 and prop.get_contact_count() > 0:
		_once("flat")
	var pan := smoothstep(8, 83, f)
	var travel := smoothstep(92, 129, f)
	arena.camera.position = Vector3(-.78, 1.69, 6.45).lerp(Vector3(-1.92, 2.20, 5.14), pan)
	arena.camera.position.x += travel * .78


func _impact(_ko: bool, fighter: ActiveRagdollFighter) -> void:
	_mark("%s hp %d" % [fighter.name, fighter.health])


func _stage_hazard() -> void:
	var starts: Array[Vector2]
	match shot:
		"whale_restaurant":
			starts = [Vector2(-.53, 0), Vector2(-1.05, 0)]
		"lion_temple":
			arena.seconds = 108
			starts = [Vector2(-3.55, 2.6), Vector2(-.95, 3.35)]
			# Use the open side of the shelf as the ring-out boundary.
			arena.stage.kill_x = 9.3
		"windmill":
			arena.seconds = 145
			arena.player_count = 4
			starts = [Vector2(-4.1, .04), Vector2(-5.1, .04), Vector2(4.65, .96), Vector2(-3.38, .01)]
	for i in starts.size():
		var point := starts[i]
		arena.stage.get_node("SpawnP%d" % (i + 1)).position = Vector3(point.x, point.y, 0)


# A respawn replaces the fighter. Follow the new one.
func _adopt_respawn() -> void:
	if is_same(p2, arena.fighters[1]):
		return
	p2 = arena.fighters[1]
	p2.combat_cue.connect(_cue)
	p2.impact.connect(_impact.bind(p2))
	_once("respawn")


func _drive_hazard(f: int, edge: bool) -> void:
	var lens := arena.camera as ArenaCamera
	var dt := 1.0 / Engine.physics_ticks_per_second
	_adopt_respawn()
	var a := p1.pelvis.global_position
	var b := p2.pelvis.global_position
	var center := (a + b) * .5
	match shot:
		"whale_restaurant":
			if edge and f == 1:
				p1.frame = 4
				p2.frame = 3
				p2._guard_age = 9
			if edge and f == 51:
				p2.release_action()
			arena.hud.enemy_health = p2.health * .01 if observed.has("launch") else -1
			var pursuit := -clampf((a.x - b.x - .78) * 2.4, 0, 1)
			if f >= 33 and f < 58:
				p2.set_move(-.82, true)
				pursuit = -.88
			else:
				p2.set_move(0)
			p1.set_move(.94 if f >= 104 and f < 135 else pursuit, true)
			var open := 1.0 - smoothstep(4, 36, f)
			var wide := open + smoothstep(108, 116, f)
			lens.follow_action(center.lerp(Vector3(center.x if f > 108 else 0.0, 4.35, 0), wide) + Vector3.UP * .65,
					lerpf(10.65, 30, wide), dt, 24 if f > 108 else 10)
		"lion_temple":
			if edge and f == 18:
				p2._drop_time = .45
				p2.press(&"firefly", Vector2(-1, -.56))
			if p2.action == &"firefly" and p2.frame > 5:
				_once("dash")
			p2.set_move(-1 if f > 44 and f < 96 and b.x - a.x > 1 else 0, true)
			if edge and f == 65:
				p1.press(&"guard", Vector2.RIGHT)
			if edge and f == 84:
				p1.release_action()
			if edge and f == 106:
				p2.press(&"heavy_kick", Vector2.LEFT)
			var close := smoothstep(20, 64, f)
			# Keep the open side of the bridge in view as the dash crosses
			# left, then hold the shelf while the defender exits frame.
			center.x += close * 3.5
			if p1.knocked_down or not p1.health:
				center = b + Vector3.RIGHT * 2.25
			lens.follow_action(center + Vector3.UP * .4, lerpf(18, 10, close), dt, 7, false)
			# The west jamb is in front of the camera as it approaches the shelf.
			# Keep the near plane just outside the fight lane throughout the pan.
			lens.near = lens.global_position.z - 3.4
		"windmill":
			var runner := arena.fighters[2]
			var rival := arena.fighters[3]
			var gap := rival.pelvis.global_position.x - a.x
			rival.set_move(-.87 if gap > 1.03 else 0.0, true)
			runner.set_move(-.65 if f > 83 else 0.0, true)
			if p2._on_deck:
				_once("deck")
			# cOZJkHw1MEw 108.8-109.0 s: P4 shields by f54 and P1's blow
			# flashes on the shield at f58. P2 only stands up, one Chi orb left.
			# Ours lands about f63: the light stun from the f46 jab lasts longer.
			if edge and f == 124:
				p1.press(&"punch", Vector2.RIGHT)
			if edge and f == 116:
				rival.press(&"guard", Vector2.LEFT)
			if edge and f in [54, 90]:
				rival.press(&"punch", Vector2.LEFT)
			var low := a
			var high := a
			for actor in arena.fighters:
				low = low.min(actor.pelvis.global_position)
				high = high.max(actor.pelvis.global_position)
			lens.follow_action((low + high) * .5 + Vector3.UP * .55,
					lerpf(27, 18, smoothstep(60, 90, f)), dt, 7) # wide until the hub drop, f29-f43


func _water(body: Node3D) -> void:
	if body.name == "Pelvis":
		_mark("water")


func _drive_opening(f: int, edge: bool, gap: float) -> void:
	# Open at range. The shield catches the cast before P2 picks up
	# the separate, physical dodgeball for the cross-court return.
	if edge:
		match f:
			34:
				p1.press(&"lightning_ball", Vector2(1, .14))
			38:
				arena.hud.show_banner()
				p2.press(&"guard", Vector2.LEFT)
			90:
				p2.release_action()
			103:
				arena.mode.handle_input(1, &"grab", Vector2.DOWN)
			106:
				p2.press(&"throw", Vector2(-1, .015))
			118:
				p1.press(&"guard", Vector2.RIGHT)
			141:
				p2.press(&"guard", Vector2.LEFT)
			145:
				p1.release_action()
			164:
				p2.release_action()
			# After the volley, link a kick and jab before the launcher.
			194:
				p1.press(&"kick", Vector2.RIGHT)
			208:
				p1.press(&"punch", Vector2.RIGHT)
			238:
				p1.press(&"heavy_kick", Vector2.RIGHT)
	if not p1._projectiles.is_empty():
		_once("projectile")
	if arena.mode.thrower >= 0 and not observed.has("volley"):
		arena.vfx.trigger(&"return_arc", p2.bodies.Torso.global_position)
		_once("volley")
	var close := f >= 153 and gap > 1.1 and f < 233
	p1.set_move(1 if close else 0, true)
	p2.set_move(-1 if close and f >= 164 else 0, true)

	var a := p1.pelvis.global_position
	var b := p2.pelvis.global_position
	var focus := (a + b) * .5 + Vector3.UP * .68
	var depth := lerpf(10.5, 12.5, smoothstep(40, 77, f))
	if f < 184:
		focus = focus.lerp(arena.mode.prop.global_position + Vector3.UP * .5, .09)
	depth = lerpf(depth, 7.65, smoothstep(154, 202, f))
	if p2.knocked_down or f >= 250:
		focus = a.lerp(b, .62) + Vector3.UP * .57
		depth = lerpf(7.65, 13.8, smoothstep(246, 294, f))
	arena.camera.follow_action(focus, depth, 1.0 / Engine.physics_ticks_per_second, 8)


func _recovery_pot(offset: float) -> WeaponProp:
	var item := _loose("gold_pot", p1.pelvis.global_position.x + offset, p1._ground_y + .42)
	item.picked_up.connect(func(_who): _mark("pickup"))
	item.released.connect(func(_v): _mark("throw"))
	item.shattered.connect(func(_at, _impulse): _mark("shatter"))
	return item


func _drive_recovery(f: int, edge: bool) -> void:
	(arena as Solo).tick(1.0 / Engine.physics_ticks_per_second)
	if edge and f in [1, 100, 210]:
		if f > 1:
			prop = _recovery_pot(-.65)
		p1.press(&"grab", Vector2(1 if f == 1 else -1, -.85))
	# Pressed one full wind-up ahead of the releases at 46 and 151.
	if edge and f in [37, 142]:
		p1.press(&"throw", Vector2(1, .08))
	var forward := (f >= 15 and f < 57) or (f >= 114 and f < 179)
	var retreat := f >= 71 and f < 100
	p1.set_move(1.0 if forward else (-1.0 if retreat else 0.0), retreat)
	p2.set_move(-.65 if f >= 117 and f < 160 else 0.0)
	var mid := (p1.pelvis.global_position.x + p2.pelvis.global_position.x) / (2 * p1.H)
	var first := smoothstep(26, 68, f) - smoothstep(89, 112, f)
	var second := smoothstep(127, 165, f) - smoothstep(204, 233, f)
	var zoom := first + second
	# Lead the incoming throw, then follow the retreat instead of
	# panning away from the pupil as the instructor starts to rise.
	var retreat_pan := smoothstep(65, 91, f) - smoothstep(112, 141, f)
	var offset := .77 - .65 * retreat_pan + .75 * smoothstep(155, 215, f)
	arena.camera.position = Vector3(mid - offset, 1.4 - .34 * zoom, 6.75 - .94 * zoom)


func _drive() -> void:
	if shot in CHI_LESSONS:
		_drive_chi()
		return
	if not is_instance_valid(p1):
		return
	var f := tick / ticks_per_frame
	var edge := tick % ticks_per_frame == 0
	if arena is Solo and not move_shot and shot != "recovery_c3":
		_drive_solo(f, edge)
		tick += 1
		return
	if p2 and p2.knocked_down != down:
		down = p2.knocked_down
		_mark("down" if down else "rise")
	if shot in HAZARDS:
		_drive_hazard(f, edge)
		tick += 1
		return
	if move_shot:
		_drive_move(f, edge)
		if follow_throw:
			_follow_throw()
		tick += 1
		return
	var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
	var toward := signf(gap) if absf(gap) > .65 else 0.0
	match shot:
		"match":
			_drive_opening(f, edge, gap)
		"combo":
			# Close on the left, reset after two jabs, then buffer the complete
			# kick string. Leave the right side of the stage clear for launch.
			p1.set_move(toward if f >= 12 and f < 151 else 0.0, true)
			if edge and f in [30, 49, 92, 106, 125, 145]:
				p1.press(&"kick" if f in [92, 145] else &"punch", Vector2.RIGHT)
		"village":
			# Start the first cast and the opponent's jump before the cut.
			var pan := smoothstep(48, 130, f)
			arena.camera.global_position = Vector3(-1.4 + pan * 2.0, 2.95 - pan, 16 - pan * 5)
			if edge and f == 14:
				p2.press(&"jump")
			if edge and f in [26, 71]:
				p1.press(&"lightning_ball", Vector2(1, 1.65 if f == 26 else .18))
			p1.set_move(1.0 if f >= 114 and f < 131 else 0.0, true)
			if edge and f == 120:
				p1.press(&"kick", Vector2.RIGHT)
		"city_park":
			_park_clinch(f - 4, edge, gap)
		"recovery":
			p1.set_move(1.0 if f > 80 and gap > 2.7 else 0.0)
			p2.set_move(-1.0 if f > 90 and gap > 2.9 else 0.0)
			if edge and f == 112:
				_equip("gold_pot")
			if edge and f in [43, 147]:
				p1.press(&"throw", Vector2(1, -.1))
		"recovery_c3":
			_drive_recovery(f, edge)
		"staff_duel":
			# Step into the spin, then jump back to open a lane for the throw.
			var retreat := -.86 if f >= 38 and f < 91 else 0.0
			p1.set_move(1.0 if gap > 1.45 and f < 34 else retreat)
			if edge and f == 12:
				p1.swing_prop(Vector2.UP, true)
			if edge and f == 38:
				p1.press(&"jump")
			if edge and f == 72:
				p1.swing_prop(Vector2.RIGHT)
			if edge and f == 102:
				p1.press(&"throw", Vector2.RIGHT)
		"clay_pot":
			_ceramic_throw(f - 4, edge)
		_:
			p1.set_move(toward)
			p2.set_move(-toward)
			if edge and f == 19:
				p1.press(&"jump")
	tick += 1


func _setup_solo() -> void:
	var solo := LESSON.instantiate()
	arena = solo
	root.add_child(solo)
	current_scene = solo
	if shot in ["staff", "staff_duel"]:
		solo.custom_slots.assign([3])
		solo.editor_save_path = "res://tools/weapon_outfits.cfg"
		solo._load_custom_parts()
	var stage := "glade" if shot in ["air_punch", "staff", "staff_duel"] else shot
	solo.setup("ninja_hideout" if shot == "shuriken" else stage)
	p1 = solo.player
	p2 = null
	p1.combat_cue.connect(_cue)
	p1._sync_visuals()
	arena._stances[0].release()
	match shot:
		"air_punch":
			p1.position = Vector3(-1.1, 2.53, 0)
			arena.vfx.target_sparks = true
			arena.camera.global_position = Vector3(.25, 4.1, 22)
			arena.hud.tutorial = true
		"glade":
			p1.position = Vector3(-1.36, .05, 0)
			p1.facing = -1
			p2 = solo._spawn(Solo.BAO, Vector3(2.4, .28, 0), -1)
			arena.camera.global_position = Vector3(.12, 3.8, 18)
			arena.hud.tutorial = true
			arena.vfx.target_sparks = true
		"shuriken":
			p1.position = Vector3(-6.05, 3.29, 0)
			arena.camera.global_position = Vector3(-6, 5.4, 16.15)
			arena.hud.thresholds = Challenge.CUTS[Challenge.Mode.SHARPSHOOTER]
			solo_score = 1100
			_equip("shuriken")
			prop = p1.held_prop
			previous_star = prop.global_position
			for mesh in arena.stage.get_node("Scenery").get_children():
				mesh.material_override.set_shader_parameter("interior", true)
		"staff", "staff_duel":
			p1.position = Vector3(2.44, .29, 0)
			p1.facing = -1
			p1.direction_track = Motion.Direction.new()
			arena.hud.tutorial = true
			arena.camera.global_position = Vector3(.06, 2.45, 10.4)
			_equip("staff")
			prop = p1.held_prop
			prop.stop_on_contact = true
		"staring_forest":
			solo_score = 1410
			p1.position.x = .36
			p1.pelvis.axis_lock_linear_x = true
		"ninja_hideout":
			solo_score = 29225
			p1.position = Vector3(-2.7, 6.68, 0)
			p1.facing = -1
			_highlight("UpperLeft")
	p1.reset_physics_interpolation()
	arena.camera.reset_physics_interpolation()
	if shot != "ninja_hideout":
		targets = Targets.new()
		arena.add_child(targets)
		if shot == "air_punch":
			targets.radius = .48
			targets.place(Vector3(1.53, 7.31, 0))
			targets.place(Vector3(3.7, 6.5, 0), Color("e28236"))
			targets.place(Vector3(-2.5, 5.0, 0))
		elif shot == "glade":
			targets.radius = .5
			targets.fragment_spread = 1.35
			for pos in [Vector2(-4.12, 1.12), Vector2(-2.6, 4.85), Vector2(-.25, 6.88), Vector2(2.1, 6.05), Vector2(4.31, 3.88)]:
				targets.place(Vector3(pos.x, pos.y, 0))
		elif shot == "shuriken":
			targets.radius = .85
			targets.place(p1.pelvis.global_position + Vector3(.32, 3.85, 0))
		elif shot in ["staff", "staff_duel"]:
			targets.radius = .35
			targets.place(Vector3(1.44, .7, 0))
			for x in [-3.23, -2.52, -1.8]:
				targets.place(Vector3(x, 3.45, 0), Color("985527"), 2 if x == -1.8 else 1)
		else:
			targets.radius = .4
			targets.place(Vector3(1.24, 5.97, 0))
			targets.place(Vector3(2.5, 6.3, 0), Color("e28236"))
			moving_disc = targets.discs.back()
		last_hand = p1.hand_position()


func _highlight(deck: String) -> void:
	var shape: CollisionShape3D = arena.stage.get_node(deck).get_child(0)
	var face: PackedVector3Array = shape.shape.get_faces()
	deck_lip = [shape.to_global(face[0]), shape.to_global(face[-1])]
	deck_lip[0].z = 0
	deck_lip[1].z = 0


func _drive_solo(f: int, edge: bool) -> void:
	arena._update_player(0, 1.0 / Engine.physics_ticks_per_second)
	if shot in ["staff", "staff_duel"]:
		_platform_staff(f - 4, edge)
		return
	if shot == "glade":
		arena._update_player(1, 1.0 / Engine.physics_ticks_per_second)
		_glade_chain(f - 4, edge)
		return
	var seconds := 44 if shot == "ninja_hideout" else 171
	arena.hud.set_timer(seconds - maxf(0, f - 4) / 60.0)
	if shot == "shuriken":
		if edge and f == 38:
			p1.press(&"throw", Vector2(0, 1))
		if is_instance_valid(prop):
			if prop._thrown and prop.linear_velocity.y > 25:
				_once("flight")
				if targets.strike(previous_star, prop.global_position, .15):
					_once("target")
					solo_score += 920
					arena.vfx.trigger(&"wood_dust", targets.hit_center)
					arena.vfx.audio.play_event(&"star_hit", {position = targets.hit_center})
					prop.queue_free()
			previous_star = prop.global_position
	elif shot == "ninja_hideout":
		# A_m6GoQq-tA 105.0 s + f/60, after an 80-tick lead-in: P1 hangs from
		# LowerLeft, swings left, lets go with the body level at 12 and
		# catches the underside of UpperLeft at 46.
		var g := f - 80
		arena.hud.set_timer(seconds - maxf(0, g) / 60.0)
		var up := smoothstep(12, 61, g)
		arena.camera.global_position = Vector3(-.45 * up, 7.5 + up * 2.8, 29 - up * 2)
		arena.hud.lip = PackedVector2Array([arena.camera.unproject_position(deck_lip[0]),
				arena.camera.unproject_position(deck_lip[1])])
		p1.set_move(-1.0 if g >= -14 and landing_tick < 0 else 0.0, true)
		if edge and g == -70:
			p1.press(&"jump", Vector2(0, -1))
		if edge and g == -64:
			p1.press(&"grab", Vector2(0, 1), true)
		if is_instance_valid(p1.grip) and landing_tick < 0 and g > 0:
			if p1.pelvis.global_position.y > p1.grip.global_position.y:
				landing_tick = tick
				p1.press(&"jump")
				_once("release")
		if landing_tick >= 0 and tick == landing_tick + 23 * ticks_per_frame:
			p1.press(&"grab", Vector2(0, 1), true)
		# The Acrobatics challenge scores the pad on the grip.
		if observed.has("release") and not observed.has("ledge") and is_instance_valid(p1.grip) \
				and p1.grip.get_node(p1.grip.node_b).name == &"UpperLeft":
			_once("ledge")
			solo_score += 1000
			arena.vfx.trigger(&"chi_pulse", p1.pelvis.global_position)
			arena.vfx.audio.play_event(&"acrobatics_pad", {position = p1.pelvis.global_position})
			arena.badges.toss(12, p1.bodies.Torso.global_position)
			_highlight("LowerLeft")
	else:
		_drive_targets(f, edge)
	arena.hud.set_score(1, solo_score)


func _drive_targets(f: int, edge: bool) -> void:
	var forest := shot == "staring_forest"
	if shot == "air_punch":
		p1.set_move(1.0 if f < 50 else 0.0)
		if edge and f == 1:
			p1.press(&"jump")
		if edge and f == 30:
			p1.press(&"punch", Vector2(1, .38))
		if edge and f % 2 == 0 and not p1.grounded:
			arena.vfx.trigger(&"chi_spark", p1.pelvis.global_position)
		if p1._air_take == 0 and not p1.grounded:
			_once("air_punch")
	elif forest:
		if edge and f in [5, 61]:
			p1.press(&"punch", Vector2.RIGHT)
		if edge and f == 31:
			p1.press(&"guard", Vector2(1, -.5))
		if edge and f == 49:
			p1.release_action()
		# Float the next bullseye above the beam while two faces cross
		# the active hand in succession during the second punch.
		var drift := smoothstep(18, 87, f)
		moving_disc.position = Vector3(2.5 - 3.7 * drift, 6.3 + 1.4 * sin(PI * drift), 0)
		if edge and f in [56, 72]:
			targets.place(Vector3(1.22, 5.97, 0))
	var hand := p1.hand_position()
	if p1.action == &"punch" and p1._phase_started and p1.frame <= 13 and targets.strike(last_hand, hand, .16):
		target_hits += 1
		_mark("target")
		if shot == "air_punch":
			p1.combat_cue.emit(&"punch", hand)
			# Rebound from the disc under the aerial punch's 34 m/s² gravity.
			p1._launch(Vector3(p1._velocity().x, 4.5, 0))
			arena.show_multiplier(2 + target_hits, p1)
		else:
			arena.vfx.trigger(&"punch", hand, p1)
			if target_hits < 3: # 8x and 9x, nothing after them.
				arena.show_multiplier(7 + target_hits, p1)
		arena.vfx.audio.play_event(&"star_hit", {position = hand})
		if forest:
			solo_score += [290, 53, 267][target_hits - 1]
	last_hand = hand


# Directed beats below use 60 Hz ticks from the first visible frame.
# The roots, hands, weapons and contacts still advance on the Jolt clock.
const TUCK := [-7., -17., -4., -47., 29., 53., -54., 72., 124., 96., -32.]
const CROUCH := [-14., -37., -11., -44., 15., 48., -63., 31., 98., 81., -24.]


func _wall_descent(f: int, edge: bool) -> void:
	# Off the branch, into the trunk, a slide down to the floor without pushing off.
	var hip := p1.pelvis.global_position
	var track := p1.direction_track
	var camera := arena.camera
	var dt := 1.0 / Engine.physics_ticks_per_second
	if landing_tick < 0:
		p1.set_move(.69, true)
		track.pose.assign(TUCK)
		if not p1.grounded and p1._velocity().y < 0 and p1._wall_normal():
			_once("slide")
		if observed.has("slide") and p1.grounded:
			landing_tick = f
			_once("land")
	else:
		p1.set_move(0)
		track.height = .48
		track.pose.assign([-8, 14, 3, -28, 43, 67, -59, 30, 95, 91, 84])
		if edge and (f - landing_tick) % 5 == 0 and f - landing_tick < 20:
			arena.vfx.trigger(&"dust", p1._floor_point())
	var zoom := smoothstep(47, 57, f)
	var focus := Vector3(hip.x - 1.8, maxf(1.75, hip.y - .55), 12.0 - 1.9 * zoom)
	camera.global_position = camera.global_position.lerp(focus, 1 - exp(-5.2 * dt))


func _cross_decks(f: int, edge: bool) -> void:
	var hip := p1.pelvis.global_position
	var track := p1.direction_track
	var camera := arena.camera
	p1.set_move(1 if f >= 4 and f < 55 else (.29 if f >= 79 else 0.), true)
	# qDTqTf1FLE8 3412-3500: two ground jumps with a plank landing between.
	if edge and f in [17, 80]:
		p1.press(&"jump")
	track.gravity = 37 if p1._velocity().y > 0 else 19
	if p1.grounded:
		var crouch := f in range(10, 18) or f in range(74, 81)
		if p1._on_deck and hip.x > .76:
			if landing_tick < 0:
				landing_tick = f
			crouch = crouch or f < landing_tick + 6
			var board := camera.unproject_position(hip + Vector3.DOWN * .8)
			if board.y < root.get_visible_rect().size.y * .94:
				_once("upper_deck")
				_once("deck_visible")
		track.height = .48 if crouch else -1
		if crouch:
			track.pose.assign(CROUCH)
		else:
			track.pose.clear()
	else:
		var dive := smoothstep(43, 54, f) * (1 - smoothstep(56, 64, f))
		track.pose = Motion.Pose.performance_key([[0] + TUCK, [1, -42, -62, -43, -17, 37, 5, -67, 90, 95, 26, -34]], dive)
		if p1.bodies.Torso.rotation_degrees.z < -40 and p1._velocity().y < 0:
			_once("layout")
	var focus := Vector3(hip.x + 1.0, maxf(4.8, hip.y + .25), 11.4 - 1.85 * smoothstep(0, 89, f))
	camera.global_position = camera.global_position.lerp(focus, 1 - exp(-6.0 / Engine.physics_ticks_per_second))


func _park_launch(_ko: bool) -> void:
	impact_tick = tick
	p1.direction_track.stop_ticks = 6
	p2.grounded = false
	p2._down_time = .72
	p2._tumble(-4.2)
	for part in p2._parts:
		part.gravity_scale = 5.6
	arena.vfx.trigger(&"park_hit", p2.bodies.Torso.global_position)


func _park_clinch(f: int, edge: bool, gap: float) -> void:
	if edge and f == 3:
		p1.press(&"punch", Vector2.RIGHT)
	p1.set_move(1 if f >= 20 and gap > .86 else 0, true)
	if edge and f == 51 and p2.knocked_down:
		# Fold the forearms across the face without interrupting the flop.
		p2.direction_track.pose.assign([0, 0, -12, 38, 155, 45, -33, 56, 174, 30, -67])
		p2.combat_cue.emit(&"block", p2.pelvis.global_position + Vector3.UP * .28)
	if edge and f == 64:
		p2.direction_track.pose.clear()
		p2.direction_track.spine = 1
		arena.vfx.trigger(&"park_flash", p2.pelvis.global_position + Vector3.UP * .35)
	if edge and f == 69:
		p1.press(&"grab", Vector2(1, -1.12))
	if edge and f == 81:
		arena.vfx.trigger(&"red_slash", p1.hand_position())
	var age := (tick - impact_tick) / float(ticks_per_frame)
	var follow := (p1.pelvis.global_position + p2.pelvis.global_position) * .5
	var lead := .48 * (1 - smoothstep(2, 17, age)) if impact_tick >= 0 else 0.
	follow.x += lead + .38 * smoothstep(50, 73, f)
	follow.y = 1.25 + .14 * smoothstep(72, 88, f)
	follow.z = 8.5 - 1.28 * smoothstep(48, 72, f)
	lens_center = lens_center.lerp(follow, 1 - exp(-9.0 / Engine.physics_ticks_per_second))
	var shake := f - 64. if f >= 64 else (age if impact_tick >= 0 else 99.)
	var amount := 1 - smoothstep(0, 16, shake)
	arena.camera.global_position = lens_center + Vector3(sin(shake * 2), cos(shake * 2), 0) * amount * .08
	arena.camera.rotation.z = amount * .062 * sin(shake * .64)
	var lens: ShaderMaterial = arena.camera.get_node("Lens").material_override
	lens.set_shader_parameter("vignette", .56 * smoothstep(62, 69, f) * (1 - smoothstep(70, 81, f)))


func _glade_chain(f: int, edge: bool) -> void:
	p1.set_move(-.89 if f >= 1 and f < 78 else 0.)
	if edge and f in [28, 52, 74]:
		p1.press(&"punch", Vector2.LEFT)
	var hand := p1._tip()
	if p1.action == &"punch" and p1._phase_started and p1.frame <= 13:
		if not target_hits and p1.frame >= 6 and targets.strike(last_hand, hand, .18, Vector3(-4.1, 4.75, 0)):
			impact_tick = tick
			target_hits += 1
			_mark("target")
			arena.vfx.trigger(&"paper_trail", hand)
			arena.vfx.audio.play_event(&"star_hit", {position = hand})
			arena.show_multiplier(1, p1)
		elif target_hits and edge and f in [58, 62, 64, 80]:
			arena.vfx.trigger(&"target_break", hand)
			arena.vfx.trigger(&"chi_spark", hand)
	last_hand = hand


const SWEEP_KEYS := [
	Vector2(-4, -37), Vector2(4, -14), Vector2(12, 23), Vector2(20, -4),
	Vector2(25, 2), Vector2(34, 45), Vector2(59, 26), Vector2(68, 62),
	Vector2(76, -28), Vector2(89, 18), Vector2(98, -12), Vector2(110, 4),
	Vector2(122, -6), Vector2(135, 2), Vector2(144, 0),
]


func _platform_staff(f: int, edge: bool) -> void:
	var hip := p1.pelvis.global_position
	var track := p1.direction_track
	p1.set_move(-.86 if f < 72 else (.76 if f >= 95 and f < 119 else 0.), f < 23)
	if edge and f == 29:
		p1.press(&"jump")
	# The swing-and-throw cut releases at frame 55. The longer tutorial
	# hold in the Review 61 cut continues through frame 69.
	var release := 102 if shot == "staff" else 138
	if edge and f == release:
		p1.press(&"throw", Vector2(0, -1))
	track.lift = 16.6
	track.gravity = 34 if p1._velocity().y > 0 else 18
	track.height = .51 if f >= 11 and f < 26 else -1
	prop.sweep_drop = .39 * smoothstep(6, 16, f) * (1 - smoothstep(24, 33, f))
	if edge and f < release:
		for i in range(1, SWEEP_KEYS.size()):
			var b: Vector2 = SWEEP_KEYS[i]
			if f <= b.x:
				var a: Vector2 = SWEEP_KEYS[i - 1]
				p1.swing_prop(Vector2.from_angle(deg_to_rad(remap(f, a.x, b.x, a.y, b.y))) * .65)
				break
	if not p1.grounded and p1._velocity().y > 4:
		_once("jump")
	if not p1.grounded and f > 36:
		track.pose.assign([-9, -12, 3, 37, 95, 56, -48, 70, 112, 94, -35])
	else:
		track.pose.clear()
	if p1.grounded and p1._on_deck and hip.y > 2.7:
		_once("deck")
	var centre: Vector3 = prop.get_node("Collision").global_position
	var tip := prop.global_basis.x * 1.36
	var ground := not observed.has("jump")
	var ready := ground or observed.has("deck")
	# First contact rocks the last gong. The downward cast breaks it.
	var active := target_hits < 4 or prop._thrown
	if ready and active and (impact_tick < 0 or tick - impact_tick >= 8 * ticks_per_frame):
		if targets.strike(centre - tip, centre + tip, .08):
			impact_tick = tick
			_mark("ground_target" if ground else "target")
			target_hits += 1
			arena.show_multiplier(2 + target_hits, p1)
			if not ground:
				_mark("hit")
			arena.vfx.trigger(&"staff_break", targets.hit_center)
			arena.vfx.audio.play_event(&"star_hit", {position = targets.hit_center})
	if not p1.held_prop:
		if prop.get_contact_count() > 0 and not prop._thrown:
			_once("flat")
	var focus := Vector3(hip.x * .54 - 1.18, 2.45 + maxf(0, hip.y - 1.45) * .71, 10.4 - 1.6 * smoothstep(20, 84, f))
	arena.camera.global_position = arena.camera.global_position.lerp(focus, 1 - exp(-5.4 / Engine.physics_ticks_per_second))


func _prepare_whip() -> void:
	# Only the outer cap scores on the forward pass. Keep the two pinned
	# chains free of each other during the fast orbit around the wrists.
	for weapon in [prop, p2.held_prop]:
		for part: RigidBody3D in weapon._parts:
			part.collision_mask = 0
			part.collision_layer = 0
	p1.direction_track.height = .78
	p2.direction_track.pose.assign([0, -3, 2, 12, 93, 16, -22, 56, 104, 30, -12])
	arena.vfx.small_sparks = true
	arena.camera.global_position = Vector3(-2.6, 6.95, 4.38)
	last_tip = prop.get_node("FreeHandle").to_global(Vector3.LEFT * .29)


func _spin_strike(f: int, edge: bool) -> void:
	var arm := smoothstep(30, 38, f) * (1 - smoothstep(44, 51, f))
	p1.direction_track.pose.assign([0, -5 - 12 * arm, 0, -9, 83, 14, -15, 52 + 34 * arm, 82 + 11 * arm, 29, -11])
	if edge and f < 44:
		prop.swing(Vector2.from_angle(2.92))
	elif edge and f == 44:
		prop._spinning = false
		prop._angle = .42
	if absf(prop.angular_velocity.z) > 9:
		_once("nunchaku")
	var tip: Vector3 = prop.get_node("FreeHandle").to_global(Vector3.LEFT * .29)
	var chest := p2.bodies.Torso.global_position
	var nearest := Geometry3D.get_closest_point_to_segment(chest, last_tip, tip)
	if f >= 40 and f < 46 and impact_tick < 0 and nearest.distance_to(chest) < .38:
		impact_tick = tick
		p2.receive_hit(p1, 6, Vector3.RIGHT * .45, false, false, p2.HitTier.LIGHT)
		p2.bodies.Torso.apply_torque_impulse(Vector3.FORWARD * p2.bodies.Torso.inertia.z * 45)
		p2.bodies.Head.apply_torque_impulse(Vector3.FORWARD * p2.bodies.Head.inertia.z * 44)
		p1.combat_cue.emit(&"hit", nearest)
	last_tip = tip
	if impact_tick >= 0:
		var age := (tick - impact_tick) / float(ticks_per_frame)
		p2.direction_track.spine = .3 + .7 * smoothstep(8, 12, age)
		if age < 12:
			var recoil := 1 - smoothstep(3, 9, age)
			p2.direction_track.pose.assign([0, 51 * recoil, 62 * recoil, 30, 105, 12, -12, 69, 121, 28, -9])
		else:
			if f >= 57:
				p2.direction_track.pose.clear()
			else:
				p2.direction_track.pose.assign([0, 1, 5, 30, 105, 12, -12, 69, 121, 28, -9])
		if absf(p2.bodies.Torso.rotation_degrees.z) > 20:
			_once("lean")
		if age > 14 and p1.grounded and p2.grounded:
			_once("planted")
		if edge and f == 57:
			p2.swing_prop(Vector2.UP, true)
	# Unit step response of a critically damped spring from contact.
	var elapsed := maxf(0, f - 42) * .45
	var push := smoothstep(33, 42, f) * (1 + elapsed) * exp(-elapsed)
	var shake := 0. if impact_tick < 0 else 1 - smoothstep(0, 6, (tick - impact_tick) / float(ticks_per_frame))
	arena.camera.rotation.z = deg_to_rad(15) * push + .014 * shake * sin(f * 2.)
	arena.camera.fov = 35 - 2.8 * push
	arena.camera.global_position = Vector3(-2.6 + .12 * push, 6.95 + .035 * shake * cos(f * 2.), 4.38)


func _pot_impact(_ko: bool) -> void:
	impact_tick = tick
	p1.direction_track.stop_ticks = 4


func _ceramic_throw(f: int, edge: bool) -> void:
	var carry := 1. if f >= 38 and f < 53 else 0.
	p1.set_move(-1. if f < 10 else carry, f < 10)
	var track := p1.direction_track
	if f >= 5 and f <= 24:
		track.height = .47
		track.pose.assign([-10, -38, -13, 17, 34, 52, -55, 11, 37, 92, -14])
	else:
		track.height = -1
		track.pose.clear()
	if edge and f == 23:
		p1.press(&"grab", Vector2(-1, -.85))
	if edge and f == 67:
		p1.press(&"throw", Vector2(1, .08))
	if impact_tick >= 0:
		var age := (tick - impact_tick) / float(ticks_per_frame)
		p2.direction_track.spine = .3 + .7 * smoothstep(16, 23, age)
		if age >= 34 and p2.action == &"" and not p2.in_hitstun():
			p2.press(&"guard", Vector2.LEFT)
	var center := (p1.pelvis.global_position + p2.pelvis.global_position) * .5
	center.y = 1.26
	center.z = 8.35 - 1.61 * smoothstep(80, 104, f)
	arena.camera.global_position = arena.camera.global_position.lerp(center, 1 - exp(-8. / Engine.physics_ticks_per_second))
