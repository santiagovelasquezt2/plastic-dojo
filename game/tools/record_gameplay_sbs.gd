extends SceneTree
## Drive the live match before each Jolt tick. Times below are in 60 Hz frames.
## make_sbs_videos.py supplies the scenario and owns the recording duration.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOWCASE := ["glade", "village", "staring_forest", "city_park", "ninja_hideout"]
const Arena := preload("res://scripts/matches/glade_match.gd")
var arena: Arena
var shot: String
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var tick := 0
var down := false
var observed := {}
var move_shot := false
var prop: WeaponProp
var second_pot: WeaponProp
var quiet_ticks := 0
var latch_position: Vector3
var landing_x := 0.0
var head_low := INF
const Parts := preload("res://scripts/ui/editor_parts.gd")
const Targets := preload("res://scripts/challenges/solo_targets.gd")
var targets: Targets
var last_tip: Vector3


# SoloArena's owner normally updates its visual rigs after both Jolt drivers.
class LessonStep extends Node:
	func _physics_process(dt: float) -> void:
		get_parent().tick(dt)


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	Engine.physics_ticks_per_second = 120
	seed(42)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected one scenario after --")
		quit(1)
		return
	shot = args[0]
	if shot in ["lightning_ball", "meditate", "firefly", "slam"]:
		_setup_chi()
		return
	arena = MATCH.instantiate()
	if shot in SHOWCASE or shot in ["windmill", "lion_temple", "whale_restaurant"]:
		arena.select_stage(load("res://scenes/stages/%s.tscn" % shot))
	elif shot in ["staff", "clay_pot", "recovery"]:
		arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	elif shot == "match":
		arena.mode_name = "Dodgeball"
	elif shot != "combo":
		move_shot = _stage_move()
		if not move_shot:
			printerr("Unknown shot ", shot)
			quit(1)
			return
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	if move_shot:
		arena.camera.set_physics_process(false)
	if shot in ["staff", "clay_pot", "recovery"]:
		_equip("staff" if shot == "staff" else "clay_pot")
	match shot:
		"pot_arc", "pot_pair", "staff_slide":
			var staff := shot == "staff_slide"
			var x := p1.pelvis.global_position.x
			prop = _loose("staff", x + .8, .18) if staff else _loose("clay_pot", x + 1.04, .36)
			prop.shattered.connect(func(_at, _impulse): _mark("shatter"))
			prop.released.connect(func(_v):
				if prop._thrown:
					_once("throw"))
		"fish_arc":
			prop = arena.mode.prop
		"wall_rebound", "up_toss", "bank_slide":
			for part: RigidBody3D in p2.bodies.values():
				part.max_contacts_reported = 4
				part.contact_monitor = true
		"taunt":
			arena.mode.scores = PackedInt32Array([23, 32])
		"nunchaku", "fish":
			_equip(shot)
		"crate_carry":
			_equip("crate")
		"pot_carry":
			_equip("clay_pot")
	if shot == "whale_restaurant":
		arena.stage.water_entered.connect(_water)
		# Stay with the dock edge when the match camera drops the falling fighter.
		arena.camera.set_physics_process(false)
		arena.camera.global_position = Vector3(5, 2.5, 15)
		arena.camera.look_at(Vector3(-4.6, .4, 0))
		arena.camera.reset_physics_interpolation()
	if shot in SHOWCASE or shot in ["windmill", "lion_temple"]:
		# Keep the stage camera wide enough to see the moving scenery.
		arena.camera.set_physics_process(false)
		if shot == "glade":
			arena.camera.global_position = Vector3(-.5, 3.4, 16)
			arena.camera.reset_physics_interpolation()
	for fighter in [p1, p2]:
		fighter.combat_cue.connect(_cue)
		fighter.impact.connect(_impact.bind(fighter))
	physics_frame.connect(_drive)


# These four sources are solo lessons. Use the tutorial roster, damage
# receiver and breakable discs, without a second player on the same deck.
func _setup_chi() -> void:
	var solo := preload("res://scenes/challenges/solo_arena.tscn").instantiate()
	arena = solo
	root.add_child(solo)
	current_scene = solo
	var spawn := solo.get_node("Glade/SpawnP1") as Marker3D
	match shot:
		"lightning_ball":
			spawn.position = Vector3(-1.45, 1.52, 0)
		"meditate":
			spawn.position = Vector3(-.79, .03, 0)
		"firefly":
			spawn.position = Vector3(-1.23, 3.47, 0)
		"slam":
			spawn.position = Vector3(.94, .11, 0)
	solo.setup("glade")
	solo.hud.tutorial = true
	solo.camera.h_offset = 0
	solo.camera.v_offset = 0
	var update := LessonStep.new()
	update.process_physics_priority = 20
	solo.add_child(update)
	p1 = solo.player
	if shot in ["meditate", "lightning_ball"]:
		# Use the editor wardrobe for the wide-brim tutorial pupil.
		var rig := p1.get_node("FighterP1")
		Parts._paint(rig.get_node("Pelvis"), "3463cc", ["Trousers"])
		Parts._paint(rig.get_node("Pelvis"), "bb8657", ["Jacket"])
		var head := rig.get_node("Pelvis/Torso/Head")
		for child in head.get_children():
			if child.name in Parts.HAIR_MESHES:
				child.hide()
		var hat := Parts.piece(Parts.HAIR, 13)
		head.add_child(hat)
		for mesh in hat.get_children():
			var cloth: StandardMaterial3D = mesh.material_override
			cloth.emission_enabled = true
			cloth.emission = Color("f637a1")
			cloth.emission_energy_multiplier = .7
	if shot != "meditate":
		p2 = solo._spawn(solo.BAO, Vector3(4.33, .31, 0), -1)
		if shot != "slam":
			for body in p2.bodies.values():
				body.collision_layer = 0
	p1.health = 55 if shot == "meditate" else 100
	p1.chi = 5
	p1.combat_cue.connect(_cue)
	targets = Targets.new()
	solo.add_child(targets)
	match shot:
		"lightning_ball":
			targets.radius = .74
			targets.place(Vector3(2.81, 5.55, 0), Color("bc3a21"))
			p1.moving_cue.connect(targets.strike_ball.bind(p1))
			solo.camera.global_position = Vector3(.06, 4.49, 9.27)
		"slam":
			p2.impact.connect(_impact.bind(p2))
			solo.camera.global_position = Vector3(2.66, 1.45, 7.13)
		"meditate":
			solo.camera.global_position = Vector3(-1.34, 1.08, 7.27)
		"firefly":
			targets.radius = .93
			targets.place(Vector3(.52, 4.44, 0), Color("bc3a21"))
			p1._launch(Vector3.DOWN * 4.3)
			solo.camera.global_position = Vector3(-.86, 5.26, 10.15)
	solo.camera.reset_physics_interpolation()
	last_tip = p1._tip()
	physics_frame.connect(_drive_chi)


func _drive_chi() -> void:
	var f := tick * .5
	var hip := p1.pelvis.global_position
	match shot:
		"lightning_ball":
			if f == 8:
				p1.press(&"lightning_ball", Vector2(1, .655), true)
			if f == 52:
				p1.release_action()
			if not p1._projectiles.is_empty():
				_once("lightning_ball")
		"slam":
			if f == 8:
				p1.press(&"slam")
			if f == 93:
				p1.press(&"guard", Vector2.RIGHT, true)
			arena.camera.global_position.x = lerpf(2.66, 3.02, smoothstep(4, 34, f))
			arena.camera.global_position.z = lerpf(7.13, 7.53, smoothstep(65, 76, f))
		"meditate":
			if f == 5:
				p1.press(&"meditate", Vector2.ZERO, true)
			if p1.action == &"meditate" and p1.frame >= 12:
				_once(shot)
			arena.camera.global_position.y = 1.08 + maxf(0, hip.y - .88) * .87
			arena.camera.global_position.z = lerpf(7.27, 6.97, smoothstep(13, 80, f))
		"firefly":
			if f == 14:
				p1.press(&"firefly", Vector2.RIGHT)
			var tip := p1._tip()
			if p1.action == &"firefly" and p1.frame > 4 and p1.frame <= 26:
				_once(shot)
				if targets.strike(last_tip, tip, .32):
					p1.firefly_contact(tip)
			last_tip = tip
			var follow := smoothstep(21, 55, f)
			var lens := Vector3(hip.x - .56, maxf(1.43, hip.y + .75), 7.25)
			arena.camera.global_position = Vector3(-.86, 5.26, 10.15).lerp(lens, follow)
	tick += 1


# Glade spawn coordinates are in fighter heights. Lock the lens before the
# match initializes so short takes don't spend their first beat panning.
func _stage_move() -> bool:
	var a := Vector2(-.5, .02)
	var b := Vector2(.5, .055)
	var lens := Vector3(0, .87, 4.25)
	match shot:
		"pot_arc", "pot_pair":
			a = Vector2(-.75, .02)
			b = Vector2(1.55, .15)
			lens = Vector3(0, .86, 5.0)
		"fish_arc":
			arena.mode_name = "Capture the Fish"
			a = Vector2(-.46, .02)
			b = Vector2(2.9, .19)
			lens = Vector3(1.4, 1.08, 5.6)
		"staff_slide":
			a = Vector2(-1.67, .03)
			b = Vector2(2.35, .18)
			lens = Vector3(.35, .92, 6.25)
		"wall_rebound":
			a = Vector2(1.2, .14)
			b = Vector2(1.72, .17)
			lens = Vector3(1.45, 1.23, 6.45)
		"grip_lift":
			b = Vector2(.02, .005)
			lens = Vector3(-.72, .89, 3.95)
		"up_toss":
			a = Vector2(.35, .04)
			b = Vector2(.87, .09)
			lens = Vector3(0, .94, 4.7)
		"bank_slide":
			a = Vector2(-2.5, .1)
			b = Vector2(-1.98, .06)
			lens = Vector3(-1, .88, 5.35)
		"air_punch", "air_kick":
			a = Vector2(-.44, .02)
			b = Vector2(.07, .01)
			lens = Vector3(0, 1.8, 7.5)
		"wall_jump":
			a = Vector2(1.8, .18)
			b = Vector2(.5, .055)
			lens = Vector3(1.7, 1.92, 7.8)
		"double_jump":
			a = Vector2(-.3, .01)
			b = Vector2(-1.67, .03)
			lens = Vector3(0, 1.95, 8.3)
		"crate_carry":
			a = Vector2(.7, .08)
			b = Vector2(-1.9, .05)
			lens = Vector3(0, 1.8, 7.6)
		"pot_carry":
			b = Vector2(.85, .09)
			lens = Vector3(-.25, .95, 4.6)
		"fish":
			b = Vector2(.65, .07)
		"nunchaku":
			a = Vector2(-1, .03)
			b = Vector2(.72, .08)
		"grab_hold":
			b = Vector2(.02, .005)
		"wall_slam":
			a = Vector2(2.4, .18)
			b = Vector2(2.92, .19)
			lens = Vector3(2.25, 1.23, 5.25)
		"victory":
			arena.select_stage(preload("res://scenes/stages/windmill.tscn"))
			arena.outfits = arena.outfits.duplicate()
			arena.outfits[0] = preload("res://scenes/characters/master_bao.tscn")
			arena.score_limit = 1
			var mill := arena.stage
			mill.get_node("SpawnP2").position = mill.get_node("SpawnP1").position
			mill.get_node("SpawnP1").position = mill.get_node("SpawnP3").position
			return true
		"taunt":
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
	arena.get_node("Glade/SpawnP1").position = Vector3(a.x, a.y, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(b.x, b.y, 0)
	var camera := arena.get_node("Glade/Camera3D") as Camera3D
	camera.position = lens
	return true


func _equip(kind: String) -> void:
	var item: WeaponProp = load("res://scenes/props/%s.tscn" % kind).instantiate()
	arena.add_child(item)
	item.shattered.connect(func(_at, _impulse): _mark("shatter"))
	item.released.connect(func(_v): _mark("throw"))
	if not item.pickup(p1):
		printerr("Could not equip ", kind)
		quit(1)


func _mark(event: String) -> void:
	print("[SBS] ", shot, " ", tick / 2.0, " ", event)


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind in [&"punch", &"kick", &"grab", &"hit"]:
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


func _drive_prop(f: int, edge: bool) -> void:
	if edge and f == 10:
		if shot == "fish_arc":
			arena.mode.handle_input(0, &"grab", Vector2.DOWN)
		else:
			p1.press(&"grab", Vector2(1, -1) if shot == "staff_slide" else Vector2.ZERO)
	if edge and f == (66 if shot == "pot_arc" else 50):
		var aim := Vector2(1, .17)
		if shot == "fish_arc":
			aim = Vector2(1, .41)
		elif shot == "staff_slide":
			aim = Vector2(1, -.28)
		p1.press(&"throw", aim)
	# T 3794–3824 tracks the *other* vessel. Start it tumbling during
	# preroll, then let Jolt resolve both impacts independently.
	if shot == "pot_pair" and edge and f == 50:
		second_pot = _loose("clay_pot", -2.65, .8)
		second_pot.rotation.z = .25
		second_pot.angular_velocity.z = -24
		second_pot.linear_velocity.x = 3.0
	if is_instance_valid(second_pot):
		if second_pot.linear_velocity.y < -2:
			_once("fall")
		if observed.has("fall") and second_pot.get_contact_count() > 0:
			_once("contact")
		if observed.has("contact") and second_pot.linear_velocity.y > .5:
			_once("bounce")
	if not is_instance_valid(prop):
		return
	if p1.held_prop == prop or p1.holding_prop:
		_once("hold")
	if shot == "fish_arc" and arena.mode.thrower == 0:
		_once("throw")
	if not observed.has("throw"):
		return
	var v := prop.linear_velocity
	if shot == "staff_slide":
		if prop.get_contact_count() > 0 and v.x > 1:
			_once("slide")
		# Require a quarter second with negligible translation and rotation.
		quiet_ticks = quiet_ticks + 1 if v.length() < .1 and absf(prop.angular_velocity.z) < .1 else 0
		if quiet_ticks >= 30:
			_once("settle")
	elif v.x > 8:
		if v.y > .5:
			_once("ascent")
		elif observed.has("ascent") and v.y < -.1:
			_once("descent")


func _drive_fighter(f: int, edge: bool) -> void:
	if edge and f == 10:
		p1.press(&"grab", Vector2.RIGHT)
	if p1.carrying == p2 and p2.held_by == p1:
		if not observed.has("latch"):
			latch_position = p2.pelvis.global_position
			_once("latch")
		if p1.action == &"":
			_once("hold")
			var travel := p2.pelvis.global_position - latch_position
			if travel.y > .4 and absf(travel.x) > .4:
				_once("carry")
	if shot == "up_toss":
		# Widen for the apex, return to the floor for the head rebound.
		var wide := smoothstep(132, 166, f) * (1.0 - smoothstep(206, 246, f))
		arena.camera.position = Vector3(0, .94, 4.7).lerp(Vector3(0, 1.96, 8.6), wide)
	if shot == "grip_lift":
		return
	if edge and f == (125 if shot == "up_toss" else 47):
		var aim := Vector2(1, .38)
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
		if v.x < -2 and v.y > 1:
			_once("rebound")
	if shot == "up_toss" and v.y > 8:
		_once("ascent")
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
		if p2.grounded and absf(p2.pelvis.global_position.x - landing_x) > .4 and absf(v.x) > 1:
			_once("slide")
		quiet_ticks = quiet_ticks + 1 if p2.grounded and v.length() < .85 else 0
		if quiet_ticks >= 18:
			_once("settle")


func _drive_move(f: int, edge: bool) -> void:
	match shot:
		"pot_arc", "pot_pair", "staff_slide", "fish_arc":
			_drive_prop(f, edge)
		"grip_lift", "wall_rebound", "up_toss", "bank_slide":
			_drive_fighter(f, edge)
		"air_punch", "air_kick":
			if edge and f == 5:
				p1.press(&"jump")
				p2.press(&"jump")
			if edge and f == 27:
				p1.press(&"punch" if shot == "air_punch" else &"kick", Vector2.RIGHT)
			if p1._air_take >= 0 and not p1.grounded:
				_once("air_" + String(p1.action))
		"wall_jump":
			# Follow the turn up into the canopy without pulling back at the apex.
			arena.camera.position.x = 1.7 + .65 * smoothstep(8, 32, f) - 1.8 * smoothstep(32, 76, f)
			arena.camera.position.y = lerpf(1.92, 4.1, smoothstep(24, 56, f))
			p1.set_move(1.0 if p1._jump_take < 0 else -1.0, true)
			if edge and f == 8:
				p1.press(&"jump")
			if edge and f == 32:
				p1.press(&"wall_jump")
			if p1._jump_take == 0 and p1.pelvis.linear_velocity.x < 0:
				_once("wall_jump")
		"double_jump":
			if edge and f == 18:
				p1.press(&"jump")
			if edge and f == 82:
				p1.press(&"double_jump")
			if p1._extra_jump and p1.pelvis.linear_velocity.y > 0:
				_once("double_jump")
		"victory":
			if edge and f == 2:
				p2.health = 0
			if arena.hud.result == 1 and p1.action == &"victory" and p1.frame >= 12:
				_once(shot)
		"taunt":
			arena.camera.position.x = -1.79 + .11 * smoothstep(8, 56, f)
			if edge and f == 4:
				arena._press(1, &"taunt", Vector2.ZERO)
			if p2.action == &"taunt" and p2.frame >= 12:
				_once(shot)
		"grab_hold", "wall_slam":
			if edge and f == (12 if shot == "grab_hold" else 6):
				p1.press(&"grab", Vector2.RIGHT)
			if p1.carrying == p2 and p2.held_by == p1 and p1.action == &"":
				_once("hold")
			if shot == "wall_slam" and edge and f == 30:
				p1.press(&"throw", Vector2.RIGHT)
			if p2._thrown_timer > 0:
				_once("throw")
			if p2._wall_slammed:
				_once("wall_slam")
		"nunchaku", "fish":
			if shot == "fish":
				p1.set_move(1.0 if f >= 18 and f < 33 else 0.0, true)
				if edge and f == 22:
					p1.swing_prop(Vector2.DOWN)
				if edge and f == 30:
					p1.swing_prop(Vector2(1, -.6))
			else:
				p1.set_move(1.0 if f >= 40 and f < 53 else 0.0, true)
				if edge and f >= 16 and f < 56:
					p1.swing_prop(Vector2.RIGHT.rotated(PI - (f - 16) * .22))
			if p1.held_prop and p1._weapon_clock > 0 and absf(p1.held_prop.angular_velocity.z) > 5:
				_once(p1.held_prop.kind)
		"pot_carry", "crate_carry":
			if shot == "pot_carry":
				p1.set_move(-.6 if f < 36 else (1.0 if f < 56 else 0.0))
				if edge and f == 48:
					p1.press(&"throw", Vector2(1, .2))
			else:
				p1.set_move(-1.0 if f < 58 else 0.0)
				if edge and f == 6:
					p1.press(&"jump")
				if p1.held_prop and p1.grounded and p1.pelvis.global_position.y > 2.5:
					_once("deck")
			if p1.held_prop and p1._carry_clock >= 20 and absf(p1.pelvis.linear_velocity.x) > .5:
				_once(p1.held_prop.kind)


func _impact(_ko: bool, fighter: ActiveRagdollFighter) -> void:
	_mark("%s hp %d" % [fighter.name, fighter.health])


func _water(body: Node3D) -> void:
	if body.name == "Pelvis":
		_mark("water")


func _drive() -> void:
	if not is_instance_valid(p1) or not is_instance_valid(p2):
		return
	if p2.knocked_down != down:
		down = p2.knocked_down
		_mark("down" if down else "rise")
	var f := tick >> 1
	var edge := tick % 2 == 0
	if move_shot:
		_drive_move(f, edge)
		tick += 1
		return
	var gap := p2.pelvis.global_position.x - p1.pelvis.global_position.x
	var toward := signf(gap) if absf(gap) > .65 else 0.0
	match shot:
		"match":
			p1.set_move(toward if f > 26 else 0.0)
			p2.set_move(-toward if f > 22 else 0.0)
			if edge and f in [82, 160, 238]:
				p1.press(&"kick", Vector2(signf(gap), 0))
			if edge and f in [113, 193, 260]:
				p2.press(&"punch", Vector2(-signf(gap), 0))
		"combo":
			p1.set_move(toward, true)
			p2.set_move(-toward if f < 35 else 0.0)
			if edge and f in [40, 59, 79, 147, 178, 197, 222]:
				p1.press(&"kick" if f in [147, 222] else &"punch", Vector2(signf(gap), 0))
		"recovery":
			p1.set_move(1.0 if f > 80 and gap > 2.7 else 0.0)
			p2.set_move(-1.0 if f > 90 and gap > 2.9 else 0.0)
			if edge and f == 112:
				_equip("clay_pot")
			if edge and f in [44, 148]:
				p1.press(&"throw", Vector2(1, -.1))
		"staff":
			p1.set_move(1.0 if gap > 1.45 and f < 34 else 0.0)
			if edge and f == 12:
				p1.swing_prop(Vector2.UP, true)
			if edge and f == 72:
				p1.swing_prop(Vector2.RIGHT)
			if edge and f == 102:
				p1.press(&"throw", Vector2(1, -.08))
		"clay_pot":
			if edge and f == 66:
				p1.press(&"throw", Vector2(1, -.15))
		"whale_restaurant":
			p1.set_move(-1.0)
			p2.set_move(-1.0 if f < 87 else 0.0)
		_:
			p1.set_move(toward)
			p2.set_move(-toward)
			if edge and f == 19:
				p1.press(&"jump")
	tick += 1
