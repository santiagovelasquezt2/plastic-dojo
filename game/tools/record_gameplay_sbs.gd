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
	arena = MATCH.instantiate()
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
	elif shot in SHOWCASE or shot in ["windmill", "lion_temple", "whale_restaurant"]:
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
	if shot in ["grab_hold", "wall_slam", "grip_lift", "wall_rebound", "up_toss",
			"pot_carry", "crate_carry", "pot_pair", "pot_arc", "clay_pot"]:
		arena.outfits[1] = preload("res://scenes/characters/master_bao.tscn")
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
			var offset := -.79 if shot == "pot_arc" else 1.04
			prop = _loose("staff", x + .8, .18) if staff else _loose("clay_pot", x + offset, .36)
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
		"lightning_ball", "slam", "firefly":
			p1.chi = 2
		"meditate":
			p1.health = 80
		"victory":
			_show_victory()
		"nunchaku", "fish":
			_equip(shot)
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


# Glade spawn coordinates are in fighter heights. Lock the lens before the
# match initializes so short takes don't spend their first beat panning.
func _stage_move() -> bool:
	var a := Vector2(-.5, .02)
	var b := Vector2(.5, .055)
	var lens := Vector3(0, .87, 4.25)
	match shot:
		"pot_pair":
			a = Vector2(-.75, .02)
			b = Vector2(1.55, .15)
			lens = Vector3(-.55, .98, 5.72)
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
			a = Vector2(1.6, 2.42)
			b = Vector2(2.12, 2.48)
			lens = Vector3(1.77, 3.15, 4.5)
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
		"lightning_ball":
			a = Vector2(-1.45, 1.52)
			b = Vector2(.85, 2.33)
			lens = Vector3(-.15, 2.5, 5.6)
		"crate_carry":
			a = Vector2(.16, .02)
			b = Vector2(1.1, .12)
			lens = Vector3(.79, .74, 4.56)
		"slam":
			a = Vector2(-.4, .02)
			b = Vector2(.43, .05)
			lens = Vector3(0, 1.05, 5.2)
		"firefly":
			a = Vector2(-.95, 2.55)
			b = Vector2(.95, 2.34)
			lens = Vector3(.75, 2.65, 6.2)
		"pot_carry", "pot_arc":
			a = Vector2(.95, .11)
			b = Vector2(2.53, .18)
			lens = Vector3(.12, 1.24, 6.36)
		"fish":
			b = Vector2(.65, .07)
		"nunchaku":
			a = Vector2(-1, .03)
			b = Vector2(.72, .08)
		"wall_slam":
			a = Vector2(2.38, .18)
			b = Vector2(2.9, .19)
			lens = Vector3(2.78, 1.78, 8.35)
		"victory":
			a = Vector2(-.2, .01)
			b = Vector2(2.8, .19)
			lens = Vector3(-.2, .64, 4.32)
		"meditate", "taunt":
			a = Vector2(-.2, .01)
			b = Vector2(1.5, .17)
			lens = Vector3(.1, .83, 3.8)
		_:
			return false
	arena.get_node("Glade/SpawnP1").position = Vector3(a.x, a.y, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(b.x, b.y, 0)
	var camera := arena.get_node("Glade/Camera3D") as Camera3D
	camera.position = lens
	return true


func _show_victory() -> void:
	# Cut straight to the winner hold, keeping the fighter live for the pose.
	arena.camera.hold_winner()
	arena.camera.reset_physics_interpolation()
	# Skip Glade's health-bar blur on the small result lettering.
	arena.hud.material = null
	arena.hud.show_result(1)
	# Keep the gold banner from CombatHUD._draw_banner for the whole pose.
	# Mask out the winner and fade the arena at the edges, below the result text.
	var rays := TextureRect.new()
	rays.texture = arena.hud.TYPE
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var overlay := arena.hud.get_parent()
	overlay.add_child(rays)
	overlay.move_child(rays, 0)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type canvas_item;
render_mode blend_premul_alpha;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.49)) * vec2(16.0 / 9.0, 1.0);
	float r = length(p);
	float a = TIME * 0.27;
	vec2 ray = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	// Stay inside the 288 px banner at (160, 40) on the HUD atlas.
	vec2 atlas = vec2(304.0, 184.0) + clamp(ray * 230.0, vec2(-143.0), vec2(143.0));
	float mask = texture(TEXTURE, atlas * TEXTURE_PIXEL_SIZE).a;
	float gold = smoothstep(0.12, 0.22, r) * smoothstep(0.03, 0.53, mask) * 0.72;
	float shade = smoothstep(0.14, 0.65, r) * 0.96;
	COLOR = vec4(vec3(1.0, 0.91, 0.16) * gold, mix(shade, 1.0, gold));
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


func _pot_take(f: int, edge: bool) -> void:
	if edge and f == 6:
		p1.press(&"grab", Vector2(-1, -1))
	p1.set_move(-.66 if f >= 0 and f < 38 else (1.0 if f >= 38 and f < 58 else 0.0))
	if edge and f == 49:
		p1.press(&"throw", Vector2(1, .10))
	var close := smoothstep(40, 90, f)
	arena.camera.position = Vector3(.12, 1.24, 6.36).lerp(Vector3(1.21, .84, 4.25), close)


func _drive_prop(f: int, edge: bool) -> void:
	if shot == "pot_arc":
		# T3940 starts fifteen ticks before the close carry take.
		_pot_take(f - 15, edge)
	elif edge and f == 10:
		if shot == "fish_arc":
			arena.mode.handle_input(0, &"grab", Vector2.DOWN)
		else:
			p1.press(&"grab", Vector2(1, -1))
	if edge and f == 50 and shot != "pot_arc":
		var aim := Vector2(1, .17)
		if shot == "fish_arc":
			aim = Vector2(1, .41)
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
		if second_pot.holder == p1 and p1.held_prop == second_pot:
			_once("catch")
		arena.camera.position.x = -.55 - .19 * smoothstep(80, 104, f)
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
	if shot == "grip_lift":
		_grab_take(f, edge)
	elif edge and f == 10:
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
	if shot == "wall_rebound":
		# Follow the captive off the deck after the rebound.
		p1.set_move(1 if f >= 109 and f < 157 else (-.6 if f >= 179 and f < 205 else 0), true)
		var pan := smoothstep(50, 92, f)
		var drop := smoothstep(90, 146, f)
		var settle := smoothstep(157, 207, f)
		arena.camera.position = Vector3(1.77 + .22 * pan, 3.15 + .54 * pan - 2 * drop - .69 * settle,
			4.5 + 1.9 * drop - 1.84 * settle)
	elif shot == "up_toss":
		# C/U opens mid-stride. Follow the loaded waist, then the rising
		# target. The carrier jumps to the right of the landing point.
		p1.set_move(1 if (f >= 59 and f < 107) or (f >= 224 and f < 244) else 0, true)
		if edge and f == 235:
			p1.press(&"jump")
		var wide := smoothstep(211, 247, f) * (1.0 - smoothstep(269, 310, f))
		var x := p1.pelvis.global_position.x / p1.H
		if f >= 211:
			x = lerpf(p2.pelvis.global_position.x / p1.H, x, .32)
		arena.camera.position = Vector3(x - .38 * (1 - smoothstep(66, 100, f)),
			.94 + 1.36 * wide, 4.7 + 3.35 * wide)
	elif shot == "bank_slide":
		if edge and f == 68:
			p1.press(&"kick")
		if p1.carrying and p1._swing_hit:
			_once("sweep")
		var pan := smoothstep(92, 143, f)
		arena.camera.position = Vector3(-2.74 + 1.52 * pan, .98, 4.65 + 1.14 * pan)
	if shot == "grip_lift":
		return
	var windup := 189 if shot == "up_toss" else (81 if shot == "bank_slide" else 47)
	if edge and f == windup:
		var aim := Vector2(1, .48)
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
		# T5593 catch and T5617 separation are only 24 ticks apart.
		if edge and f == 15:
			p1.press(&"grab", Vector2.RIGHT)
		if edge and f == 29:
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
			if edge and f == 5:
				p1.press(shot, Vector2.ZERO, shot == "victory")
			if p1.action == shot and p1.frame >= 12:
				_once(shot)
		"grab_hold", "wall_slam", "grab_escape":
			_grab_take(f, edge)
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
				if edge and f == 87:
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
