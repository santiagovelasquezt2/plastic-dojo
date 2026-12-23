extends SceneTree
## Drive the live match before each Jolt tick. Times below are in 60 Hz frames.
## make_sbs_videos.py supplies the scenario and owns the recording duration.

const Motion := preload("res://scripts/physics/motion_keypose_v2.gd")
const Targets := preload("res://scripts/challenges/solo_targets.gd")
const SOLO := preload("res://scenes/challenges/solo_arena.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SHOWCASE := ["glade", "village", "staring_forest", "city_park", "ninja_hideout"]
const TRACKED := ["combo", "air_punch", "air_kick", "wall_jump", "double_jump", "firefly", "slam",
	"lightning_ball", "fish", "staff", "clay_pot"]
const Arena := preload("res://scripts/matches/glade_match.gd")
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
var moving_disc: Node3D
var down := false
var observed := {}
var move_shot := false
var prop: WeaponProp
var second_pot: WeaponProp
var quiet_ticks := 0
var latch_position: Vector3
var landing_x := 0.0
var head_low := INF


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
	_start_shot(args[0])
	physics_frame.connect(_drive)


func _start_shot(name: String) -> void:
	shot = name
	tick = 0
	ticks_per_frame = Engine.physics_ticks_per_second / 60
	move_shot = false
	down = false
	observed.clear()
	target_hits = 0
	solo_score = 0
	Motion.directed_take = shot
	if shot in ["glade", "staring_forest", "ninja_hideout"]:
		_setup_solo()
		return
	arena = MATCH.instantiate()
	if shot in SHOWCASE or shot in ["windmill", "lion_temple", "whale_restaurant"]:
		arena.select_stage(load("res://scenes/stages/%s.tscn" % shot))
		if shot == "city_park":
			arena.stage.get_node("SpawnP1").position = Vector3(-.8, 0, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(-.29, 0, 0)
			arena.stage.get_node("Camera3D").position = Vector3(-.55, .7, 3.9)
		elif shot == "village":
			arena.stage.get_node("SpawnP1").position = Vector3(-1.28, .06, 0)
			arena.stage.get_node("SpawnP2").position = Vector3(.94, .11, 0)
	elif shot in ["staff", "clay_pot", "recovery"]:
		arena.get_node("Glade/SpawnP1").position = Vector3(-1.1, .033, 0)
		arena.get_node("Glade/SpawnP2").position = Vector3(.6, .07, 0)
	elif shot == "match":
		arena.mode_name = "Dodgeball"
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
	root.add_child(arena)
	current_scene = arena
	p1 = arena.fighters[0]
	p2 = arena.fighters[1]
	if shot in TRACKED or shot == "city_park":
		arena.camera.hold_opening = false
	elif move_shot:
		arena.camera.set_physics_process(false)
	match shot:
		"staff":
			_equip("staff")
		"recovery":
			# The gold pot still knocks a standing opponent off their feet.
			_equip("gold_pot")
		"clay_pot":
			prop = _loose("clay_pot", p1.pelvis.global_position.x - 1.9, .5)
			prop.picked_up.connect(func(_who): _mark("pickup"))
			prop.released.connect(func(_v): _mark("throw"))
			prop.shattered.connect(func(_at, _impulse): _mark("shatter"))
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
		"lightning_ball", "firefly":
			p1.chi = 2
		"slam":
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
	if shot in ["village", "windmill", "lion_temple"]:
		# Keep the stage camera wide enough to see the moving scenery.
		arena.camera.set_physics_process(false)
	for fighter in [p1, p2]:
		fighter.combat_cue.connect(_cue)
		fighter.impact.connect(_impact.bind(fighter))


# Glade spawn coordinates are in fighter heights. Set the lens before the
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
		"air_punch":
			a = Vector2(-.44, .02)
			b = Vector2(.07, .01)
			lens = Vector3(0, .85, 4.5)
		"air_kick":
			a = Vector2(-1.5, .03)
			b = Vector2(.85, 2.33)
			lens = Vector3(0, 2.0, 7.8)
		"wall_jump":
			a = Vector2(2.5, .18)
			b = Vector2(.5, .055)
			lens = Vector3(1.5, 1.25, 6.2)
		"double_jump":
			a = Vector2(-2.75, .15)
			b = Vector2(.3, .04)
			lens = Vector3(-1.2, 1.15, 5.8)
		"lightning_ball":
			a = Vector2(-1.45, 1.52)
			b = Vector2(.85, 2.33)
			lens = Vector3(-.15, 2.5, 5.6)
		"crate_carry":
			a = Vector2(.7, .08)
			b = Vector2(-1.9, .05)
			lens = Vector3(0, 1.8, 7.6)
		"slam":
			a = Vector2(-.4, .02)
			b = Vector2(.43, .05)
			lens = Vector3(0, 1.05, 5.2)
		"firefly":
			# Put the contact near the end of the branch so the roll clears it.
			a = Vector2(-2.2, 1.95)
			b = Vector2(-.6, 1.49)
			lens = Vector3(-1.4, 2.25, 5.4)
		"pot_carry":
			b = Vector2(.85, .09)
			lens = Vector3(-.25, .95, 4.6)
		"fish":
			b = Vector2(.12, .03)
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
		_:
			return false
	arena.get_node("Glade/SpawnP1").position = Vector3(a.x, a.y, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(b.x, b.y, 0)
	var camera := arena.get_node("Glade/Camera3D") as Camera3D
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
	item.released.connect(func(_v): _mark("throw"))
	if not item.pickup(p1):
		printerr("Could not equip ", kind)
		quit(1)


func _mark(event: String) -> void:
	print("[SBS] ", shot, " ", float(tick) / ticks_per_frame, " ", event)


func _cue(kind: StringName, _point: Vector3) -> void:
	if kind in [&"punch", &"kick", &"grab", &"hit", &"block", &"parry"]:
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
			if shot == "air_kick":
				p1.set_move(1.0 if f < 34 else 0.0, true)
			if edge and f == 5:
				p1.press(&"jump")
				if shot == "air_punch":
					p2.press(&"jump")
			if edge and f == 27:
				p1.press(&"punch" if shot == "air_punch" else &"kick", Vector2.RIGHT)
			if p1._air_take >= 0 and not p1.grounded:
				_once("air_" + String(p1.action))
		"wall_jump":
			p1.set_move(1.0 if p1._jump_take < 0 else -1.0, true)
			if edge and f == 8:
				p1.press(&"jump")
			if edge and f == 32:
				p1.press(&"wall_jump")
			if p1._jump_take == 0 and p1.pelvis.linear_velocity.x < 0:
				_once("wall_jump")
		"double_jump":
			p1.set_move(1.0, true)
			if edge and f == 18:
				p1.press(&"jump")
			if edge and f == 50:
				p1.press(&"double_jump")
			if p1._extra_jump and p1.pelvis.linear_velocity.y > 0:
				_once("double_jump")
		"lightning_ball":
			if edge and f == 6:
				p1.press(&"lightning_ball", Vector2(1, .6), true)
			if edge and f == 53:
				p1.release_action()
			if not p1._projectiles.is_empty():
				_once("lightning_ball")
		"slam":
			if edge and f == 8:
				p1.press(&"slam")
		"firefly":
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
				if edge and f == 22:
					p1.swing_prop(Vector2.DOWN)
				if edge and f == 34:
					p1.swing_prop(Vector2(1, -.3))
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
	if not is_instance_valid(p1):
		return
	var f := tick / ticks_per_frame
	var edge := tick % ticks_per_frame == 0
	if not is_instance_valid(p2):
		_drive_solo(f, edge)
		tick += 1
		return
	if p2.knocked_down != down:
		down = p2.knocked_down
		_mark("down" if down else "rise")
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
				p1.press(&"heavy_kick" if f == 238 else &"kick", Vector2(signf(gap), 0))
			if edge and f in [113, 193, 260]:
				p2.press(&"punch", Vector2(-signf(gap), 0))
		"combo":
			# Close on the left, reset after two jabs, then buffer the complete
			# kick string. Leave the right side of the stage clear for launch.
			p1.set_move(toward if f >= 12 and f < 151 else 0.0, true)
			if edge and f in [30, 49, 88, 102, 121, 141]:
				p1.press(&"kick" if f in [88, 141] else &"punch", Vector2.RIGHT)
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
			p1.set_move(toward if f < 72 else 0.0, true)
			p2.set_move(1.0 if f >= 26 and f < 42 else 0.0, true)
			if edge and f == 4:
				p1.press(&"punch", Vector2.RIGHT)
			if edge and f == 46:
				p1.press(&"kick", Vector2.RIGHT)
			if edge and f == 73:
				p1.press(&"grab", Vector2.RIGHT)
			if edge and f == 42:
				p2.press(&"guard", Vector2.LEFT)
			if edge and f == 60:
				p2.release_action()
		"recovery":
			p1.set_move(1.0 if f > 80 and gap > 2.7 else 0.0)
			p2.set_move(-1.0 if f > 90 and gap > 2.9 else 0.0)
			if edge and f == 112:
				_equip("gold_pot")
			if edge and f in [44, 148]:
				p1.press(&"throw", Vector2(1, -.1))
		"staff":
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
			var carry := 1.0 if f >= 46 and f < 58 else 0.0
			p1.set_move(-1.0 if f < 14 else carry, f < 14)
			if edge and f == 23:
				p1.press(&"grab", Vector2(-1, -.85))
			if edge and f == 68:
				p1.press(&"throw", Vector2(1, .08))
		"whale_restaurant":
			p1.set_move(-1.0)
			p2.set_move(-1.0 if f < 87 else 0.0)
		_:
			p1.set_move(toward)
			p2.set_move(-toward)
			if edge and f == 19:
				p1.press(&"jump")
	tick += 1


func _setup_solo() -> void:
	var solo := SOLO.instantiate()
	arena = solo
	root.add_child(solo)
	current_scene = solo
	solo.setup(shot)
	p1 = solo.player
	p2 = null
	p1.combat_cue.connect(_cue)
	p1._sync_visuals()
	arena._stances[0].release()
	match shot:
		"glade":
			p1.position = Vector3(-1.2, .05, 0)
			p1.facing = -1
			arena.camera.global_position = Vector3(-.9, 3.4, 18)
			arena.hud.tutorial = true
		"staring_forest":
			solo_score = 1410
			p1.position.x = .36
			p1.pelvis.axis_lock_linear_x = true
		"ninja_hideout":
			solo_score = 29225
			p1.position = Vector3(-4.5, 6.71, 0)
			_highlight("UpperLeft")
	p1.reset_physics_interpolation()
	arena.camera.reset_physics_interpolation()
	if shot != "ninja_hideout":
		targets = Targets.new()
		arena.add_child(targets)
		if shot == "glade":
			targets.radius = .47
			targets.place(Vector3(-3.2, 1.12, 0))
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
	var seconds := 44 if shot == "ninja_hideout" else 171
	arena.hud.set_timer(seconds - maxf(0, f - 4) / 60.0)
	if shot == "ninja_hideout":
		var up := smoothstep(16, 65, f)
		arena.camera.global_position = Vector3(-.45 * up, 7.5 + up * 2.8, 29 - up * 2)
		arena.hud.lip = PackedVector2Array([arena.camera.unproject_position(deck_lip[0]),
				arena.camera.unproject_position(deck_lip[1])])
		p1.set_move(.12 if f < 52 else .77)
		if edge and f in [18, 26]:
			p1.press(&"jump" if f == 18 else &"double_jump")
		var support := Vector3(p1.pelvis.global_position.x, p1._ground_y, 0)
		var lip := Geometry3D.get_closest_point_to_segment(support, deck_lip[0], deck_lip[1])
		if p1._on_deck and not observed.has("ledge") and support.distance_to(lip) < .05:
			_once("ledge")
			solo_score += 1000
			arena.vfx.trigger(&"chi_pulse", p1.pelvis.global_position)
			arena.vfx.audio.play_event(&"acrobatics_pad", {position = p1.pelvis.global_position})
			_highlight("LowerLeft")
	else:
		_drive_targets(f, edge)
	arena.hud.set_score(1, solo_score)


func _drive_targets(f: int, edge: bool) -> void:
	var forest := shot == "staring_forest"
	if forest:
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
	else:
		if target_hits:
			targets.position.x -= 2.7 / Engine.physics_ticks_per_second
		p1.set_move(-.8 if f >= 20 and f < 34 else 0.0)
		if edge and f == 33:
			p1.press(&"punch", Vector2.LEFT)
	var hand := p1.hand_position()
	if p1.action == &"punch" and p1._phase_started and p1.frame <= 13 and targets.strike(last_hand, hand, .16):
		target_hits += 1
		_mark("target")
		arena.vfx.trigger(&"punch", hand, p1)
		arena.vfx.audio.play_event(&"star_hit", {position = hand})
		arena.hud.combo = target_hits
		if forest:
			solo_score += [290, 53, 267][target_hits - 1]
	last_hand = hand
