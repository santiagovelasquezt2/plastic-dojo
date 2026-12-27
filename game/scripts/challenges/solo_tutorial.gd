extends Node3D
## T 38–48, 75–82, 144, 164, 182–196. The fighter controller calls the
## directional Chi attack Firefly. The thrown Chi attack is Lightning Ball.

signal finished
signal completed
signal lesson_changed(lesson: StringName)

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const STEPS := [&"move", &"jump", &"punch", &"kick", &"staff", &"lightning_ball", &"firefly", &"slam"]
const TITLES := ["Dojo Lessons", "Dojo Lessons", "Dojo Lessons", "Dojo Lessons",
	"Staff", "Lightning Ball", "Firefly", "Slam"]
# Action rows resolve to the current device at draw time, even while frozen.
const INSTRUCTIONS := [
	[[&"move", "Move left or right."], "", [&"review", "Review the last lesson."]],
	[[&"jump", "Jump."], "", "Aim down before jumping", "to drop through a platform."],
	["You can attack in any direction.", [&"move", "Aim."], [&"punch", "Punch a target."]],
	[[&"kick", "Kick a target."], "", "Punch or kick the rest."],
	["Move next to the staff.", [&"grab", "Pick it up."]],
	["Summon a Lightning Ball.", "", [&"lightning", "Hold to charge."], [&"move", "Aim, then release to throw."],
		"", "Destroy 5 targets with", "Lightning Balls."],
	["Fly through your targets.", "", [&"move", "Aim."], [&"fly", "Launch a Firefly attack."],
		"", "Destroy 3 targets with Firefly."],
	["Stand near Master Bao.", [&"solo_slam", "Slam while on the ground."], "", "Hit Master Bao twice."]
]
const BASIC := [Vector2(-2.7, 0.93), Vector2(-1.7, 2.44), Vector2(-0.2, 3.5),
	Vector2(1.2, 3.13), Vector2(2.7, 1.88), Vector2(2.65, 0.8), Vector2(-0.25, 0.67)]
const LIGHTNING := [Vector2(-2.8, 2.7), Vector2(-1.45, 3.6), Vector2(0, 3.9),
	Vector2(1.45, 3.6), Vector2(2.8, 2.7)]
const FIREFLY := [Vector2(-2.55, 2.55), Vector2(-0.1, 3.35), Vector2(2.45, 1.3)]

# Keyposes for the tutorial stances (res://tests/fixtures/motion/menu_editor_poses.json).
# Each row gives the 60 Hz
# tick, belt XY (m), head and spine rolls, then R and L pitch/roll pairs
# for shoulder, elbow, hip and knee (degrees). Wrists track elbows and toe
# yaws stay at -74/-23. Keep the two excerpts separate at the cut.
const ENTRY := [
	[302, Vector2(0.1829, 0.578), 8.7, 4.5,
		[Vector2(-41.1, -58.1), Vector2(-53.1, -56.5), Vector2(-40.9, -96.0), Vector2(34.8, 20.2)],
		[Vector2(-43.3, 70.1), Vector2(-58.3, -50.8), Vector2(-38.8, -9.5), Vector2(29.5, 21.4)]],
	[303, Vector2(0.1171, 0.5732), 7.0, 3.7,
		[Vector2(-26.7, -44.3), Vector2(-68.0, 102.5), Vector2(-46.1, -86.2), Vector2(22.5, 22.8)],
		[Vector2(-52.0, 66.3), Vector2(-58.4, -49.1), Vector2(-40.4, -0.2), Vector2(29.5, 21.4)]],
	[304, Vector2(0.0805, 0.5756), 6.6, 5.3,
		[Vector2(-26.1, -36.5), Vector2(-49.6, 119.6), Vector2(-46.4, -71.0), Vector2(18.2, 23.5)],
		[Vector2(-46.9, 66.0), Vector2(-55.2, -51.6), Vector2(-38.4, 4.1), Vector2(30.6, 22.1)]],
	[305, Vector2(0.0488, 0.578), 6.0, 6.6,
		[Vector2(-23.7, -34.0), Vector2(-46.9, 126.0), Vector2(-45.2, -51.7), Vector2(31.8, 23.9)],
		[Vector2(-41.0, 69.6), Vector2(-55.1, -48.7), Vector2(-36.6, 8.3), Vector2(30.7, 23.1)]],
	[307, Vector2(0.0195, 0.5707), 7.3, 14.0,
		[Vector2(-22.2, -29.7), Vector2(-38.5, 132.0), Vector2(-43.1, -49.2), Vector2(32.3, 30.3)],
		[Vector2(-35.9, 77.1), Vector2(-53.7, -42.6), Vector2(-33.6, 12.2), Vector2(33.8, 25.5)]],
	[309, Vector2(0.0024, 0.5707), 9.9, 20.0,
		[Vector2(-18.5, -27.4), Vector2(-29.8, 136.4), Vector2(-41.6, -48.4), Vector2(31.7, 34.3)],
		[Vector2(-31.3, 80.4), Vector2(-53.7, -38.2), Vector2(-31.9, 12.8), Vector2(33.5, 28.0)]],
	[313, Vector2(-0.0171, 0.5951), 9.1, 22.1,
		[Vector2(-12.7, -28.5), Vector2(-38.5, 138.0), Vector2(-42.8, -43.0), Vector2(30.7, 32.8)],
		[Vector2(-30.9, 78.9), Vector2(-45.6, -43.0), Vector2(-27.4, 14.0), Vector2(28.7, 28.5)]],
	[318, Vector2(-0.0146, 0.6317), 8.7, 19.8,
		[Vector2(-18.8, -32.7), Vector2(-57.7, 136.8), Vector2(-45.0, -37.2), Vector2(28.8, 26.6)],
		[Vector2(-28.0, 76.2), Vector2(-34.1, -58.2), Vector2(-26.4, 12.6), Vector2(16.1, 26.7)]],
	[320, Vector2(-0.0122, 0.6463), 8.7, 17.3,
		[Vector2(-18.7, -36.0), Vector2(-61.2, 134.5), Vector2(-44.5, -36.1), Vector2(26.9, 25.6)],
		[Vector2(-26.3, 72.9), Vector2(-30.7, -66.9), Vector2(-25.6, 12.5), Vector2(8.8, 25.5)]],
	[321, Vector2(-0.0098, 0.6537), 8.6, 15.2,
		[Vector2(-16.6, -38.3), Vector2(-63.9, 133.4), Vector2(-44.1, -35.8), Vector2(26.5, 25.0)],
		[Vector2(-25.7, 72.0), Vector2(-27.6, -70.9), Vector2(-24.7, 12.4), Vector2(4.0, 24.8)]],
	[323, Vector2(-0.0073, 0.6561), 7.5, 10.7,
		[Vector2(-13.1, -42.2), Vector2(-67.2, 131.3), Vector2(-44.1, -35.8), Vector2(26.1, 24.4)],
		[Vector2(-32.6, 69.6), Vector2(-24.9, -77.0), Vector2(-23.8, 12.3), Vector2(5.8, 24.5)]],
	[326, Vector2(-0.0049, 0.6463), 8.5, 5.5,
		[Vector2(-6.2, -45.3), Vector2(-68.4, 128.0), Vector2(-44.5, -38.8), Vector2(24.1, 25.4)],
		[Vector2(-33.8, 64.8), Vector2(-23.6, -84.9), Vector2(-25.6, 12.5), Vector2(11.6, 24.4)]],
	[330, Vector2(-0.0024, 0.6244), 6.8, 2.0,
		[Vector2(-8.5, -45.6), Vector2(-69.2, 125.0), Vector2(-45.9, -42.1), Vector2(23.7, 26.8)],
		[Vector2(-35.2, 64.4), Vector2(-24.8, -88.2), Vector2(-26.8, 11.8), Vector2(21.0, 26.2)]],
	[334, Vector2(0.0024, 0.5976), 7.8, 0.0,
		[Vector2(-11.7, -47.5), Vector2(-72.4, 115.1), Vector2(-43.6, -46.7), Vector2(26.2, 30.8)],
		[Vector2(-34.2, 64.1), Vector2(-30.6, -88.5), Vector2(-31.5, 9.6), Vector2(24.5, 28.8)]],
	[339, Vector2(0.0049, 0.5732), 6.0, -0.8,
		[Vector2(-19.6, -47.9), Vector2(-76.1, 104.0), Vector2(-41.9, -49.5), Vector2(29.4, 33.9)],
		[Vector2(-34.5, 64.6), Vector2(-37.6, -86.2), Vector2(-34.4, 9.0), Vector2(28.6, 30.5)]],
	[344, Vector2(0.0024, 0.5561), 6.6, -0.3,
		[Vector2(-22.1, -48.3), Vector2(-76.3, 101.3), Vector2(-41.8, -50.2), Vector2(32.1, 35.6)],
		[Vector2(-34.2, 64.1), Vector2(-39.5, -84.4), Vector2(-34.5, 8.6), Vector2(32.3, 32.9)]],
	[347, Vector2(0.0, 0.5537), 6.6, -0.3,
		[Vector2(-22.1, -48.3), Vector2(-75.9, 101.0), Vector2(-42.2, -49.9), Vector2(32.6, 35.9)],
		[Vector2(-34.2, 64.1), Vector2(-39.5, -84.4), Vector2(-34.5, 8.6), Vector2(32.5, 33.6)]],
]
const GUARD := [
	[348, Vector2(-0.0046, 0.6085), 9.8, -1.4,
		[Vector2(-22.5, -55.2), Vector2(-72.6, 102.8), Vector2(-40.7, -31.9), Vector2(24.4, 46.9)],
		[Vector2(-23.0, 63.6), Vector2(-14.0, -95.6), Vector2(-49.8, 7.8), Vector2(35.4, 21.4)]],
	[354, Vector2(-0.0048, 0.6155), 9.7, -0.9,
		[Vector2(-22.5, -54.7), Vector2(-72.5, 102.8), Vector2(-40.6, -31.3), Vector2(23.6, 46.0)],
		[Vector2(-24.1, 63.9), Vector2(-15.7, -93.6), Vector2(-49.0, 7.7), Vector2(34.5, 21.2)]],
	[360, Vector2(0.0014, 0.6353), 9.8, -0.1,
		[Vector2(-23.2, -54.4), Vector2(-72.5, 103.1), Vector2(-40.3, -30.5), Vector2(22.0, 43.2)],
		[Vector2(-23.5, 64.5), Vector2(-16.4, -91.9), Vector2(-48.0, 7.0), Vector2(31.4, 19.8)]],
	[366, Vector2(0.0113, 0.663), 9.6, 0.5,
		[Vector2(-23.5, -54.1), Vector2(-72.4, 103.5), Vector2(-39.6, -28.9), Vector2(19.0, 38.8)],
		[Vector2(-23.5, 64.6), Vector2(-17.2, -91.4), Vector2(-46.4, 6.2), Vector2(25.3, 17.5)]],
	[372, Vector2(0.0174, 0.6783), 9.3, 0.0,
		[Vector2(-22.7, -54.6), Vector2(-72.3, 103.7), Vector2(-39.2, -28.2), Vector2(17.7, 36.9)],
		[Vector2(-23.7, 64.4), Vector2(-15.0, -93.1), Vector2(-45.4, 5.7), Vector2(22.5, 16.3)]],
	[375, Vector2(0.0184, 0.6795), 9.1, -0.3,
		[Vector2(-22.7, -54.8), Vector2(-72.3, 103.6), Vector2(-39.1, -28.3), Vector2(17.2, 36.7)],
		[Vector2(-24.3, 64.1), Vector2(-14.5, -94.4), Vector2(-45.3, 5.8), Vector2(22.0, 16.0)]],
	[378, Vector2(0.0174, 0.6739), 8.9, -0.7,
		[Vector2(-22.6, -55.6), Vector2(-72.3, 103.1), Vector2(-39.3, -28.4), Vector2(18.1, 36.9)],
		[Vector2(-24.1, 64.0), Vector2(-13.5, -95.3), Vector2(-45.5, 5.7), Vector2(24.2, 16.6)]],
	[384, Vector2(0.009, 0.6542), 9.0, -1.7,
		[Vector2(-21.8, -55.8), Vector2(-72.2, 102.7), Vector2(-39.4, -29.4), Vector2(21.2, 40.1)],
		[Vector2(-23.3, 63.7), Vector2(-12.4, -97.3), Vector2(-46.5, 6.4), Vector2(27.8, 18.2)]],
	[390, Vector2(0.0002, 0.6273), 9.4, -2.2,
		[Vector2(-21.9, -56.1), Vector2(-72.4, 102.6), Vector2(-40.0, -30.6), Vector2(23.0, 44.3)],
		[Vector2(-23.0, 63.3), Vector2(-10.9, -97.8), Vector2(-48.1, 7.3), Vector2(33.0, 20.4)]],
	[396, Vector2(-0.0054, 0.6116), 9.6, -1.8,
		[Vector2(-21.3, -55.4), Vector2(-72.5, 103.1), Vector2(-40.6, -31.4), Vector2(24.2, 46.5)],
		[Vector2(-23.4, 63.4), Vector2(-13.2, -96.3), Vector2(-49.2, 7.7), Vector2(35.0, 21.5)]],
]

@onready var arena := $Arena
@onready var targets := $Targets
var player: Fighter
var bao: Fighter
var step := 0
var lesson: StringName:
	get: return STEPS[step] if step < STEPS.size() else &"complete"
var staff: Node3D
var staff_held := false
var slam_hits := 0
var _start_x := 0.0
var _kicked := false
var _last_tip := Vector3.ZERO
var _card := 0
var _rig: Node3D
var _joints: Dictionary[String, Node3D] = {}
var _sockets: Dictionary[Node3D, Vector3] = {}
var _saved: Dictionary[Node3D, Transform3D] = {}
var _anchor_x := 0.0
var _teaching_tick := 0.0


func _ready() -> void:
	arena.setup("glade", true)
	arena.pause_exit.connect(_exit)
	player = arena.player
	bao = arena.fighters[1]
	_rig = bao.get_node("MasterBao")
	for joint: Node3D in _rig.find_children("*", "Node3D", true, false):
		if not joint is MeshInstance3D:
			_joints[joint.name] = joint
			_sockets[joint] = joint.position
	for body in bao.bodies.values():
		body.collision_layer = 0
	player.moving_cue.connect(_power)
	bao.impact.connect(_impact)
	_start_x = player.pelvis.global_position.x
	arena.hud.tutorial = true
	arena.camera.h_offset = 0
	arena.camera.v_offset = 0
	arena.camera.global_position = Vector3(0, 1.18, 3.2)
	arena.camera.reset_physics_interpolation()
	_show_card(0, true)


# Jolt and the arena's ready stance own the rig in play. Only borrow the
# visual pivots while the arena is frozen, including during a card review.
func _begin_teaching(opening: bool) -> void:
	if _saved.is_empty():
		for joint: Node3D in _joints.values():
			_saved[joint] = joint.transform
			joint.position = _sockets[joint]
		_anchor_x = bao.pelvis.position.x
	_teaching_tick = 302.0 if opening else 348.0
	_teach()
	_rig.reset_physics_interpolation()


func _teach() -> void:
	var entering := _teaching_tick < 348.0
	var keys := ENTRY if entering else GUARD
	var i := 1
	while i < keys.size() - 1 and keys[i][0] < _teaching_tick:
		i += 1
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var t := minf(1.0, inverse_lerp(a[0], b[0], _teaching_tick))
	var belt: Vector2 = a[1].lerp(b[1], t)
	# Register each shot to Master Bao's shorter legs. The hip tilt compensates
	# for the different reach of the two legs with both soles on the floor.
	_joints.Pelvis.position = Vector3(_anchor_x + belt.x, belt.y + (.071 if entering else .022), 0)
	_joints.Pelvis.basis = Basis(Vector3.BACK, .50 if entering else .10)
	_joints.Torso.global_basis = _rig.global_basis * Basis(Vector3.BACK, deg_to_rad(lerpf(a[3], b[3], t)))
	_joints.Head.global_basis = _rig.global_basis * Basis(Vector3.BACK, deg_to_rad(lerpf(a[2], b[2], t)))
	for side in ["R", "L"]:
		var index := 4 if side == "R" else 5
		var start: Array = a[index]
		var end: Array = b[index]
		var arm := _bearing(start[0].lerp(end[0], t))
		var forearm := _bearing(start[1].lerp(end[1], t))
		var hand: Node3D = _joints["Hand" + side]
		_aim(_joints["UpperArm" + side], _joints["LowerArm" + side], arm)
		_aim(_joints["LowerArm" + side], hand, forearm)
		hand.global_basis = _rig.global_basis * forearm
		_leg(side, _bearing(start[2].lerp(end[2], t)), _bearing(start[3].lerp(end[3], t)), entering)


func _bearing(angles: Vector2) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(angles.y)) * Basis(Vector3.RIGHT, deg_to_rad(angles.x))


func _aim(joint: Node3D, tip: Node3D, frame: Basis) -> void:
	joint.global_basis = _rig.global_basis * frame * Basis(Quaternion(tip.position.normalized(), Vector3.DOWN))


func _leg(side: String, upper: Basis, lower: Basis, entering: bool) -> void:
	var thigh: Node3D = _joints["Thigh" + side]
	var shin: Node3D = _joints["Shin" + side]
	var foot: Node3D = _joints["Foot" + side]
	var right := side == "R"
	if not right or _teaching_tick >= 304.0:
		# Fixed ankle targets fitted to the projected plants on the Glade
		# slope. Keep both socket lengths and the measured knee bend plane.
		var ankle := Vector3(.014, .175, .084) if right else Vector3(.203, .197, .073)
		if entering:
			ankle = Vector3(-.094, .184, .078) if right else Vector3(.281, .185, .047)
		ankle.x += _anchor_x
		var span := ankle - _rig.to_local(thigh.global_position)
		var axis := span.normalized()
		var a := shin.position.length()
		var b := foot.position.length()
		var along := (span.length_squared() + a * a - b * b) / (2.0 * span.length())
		var bend := (upper * Vector3.DOWN * a - lower * Vector3.DOWN * b).slide(axis).normalized()
		var knee := axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
		upper = Basis(Quaternion(upper * Vector3.DOWN, knee.normalized())) * upper
		lower = Basis(Quaternion(lower * Vector3.DOWN, (span - knee).normalized())) * lower
	_aim(thigh, shin, upper)
	_aim(shin, foot, lower)
	foot.global_basis = _rig.global_basis * Basis(Vector3.UP, deg_to_rad(-74 if right else -23))


func _show_card(index: int, opening := false) -> void:
	_card = index
	arena.hud.speech = index < 4
	arena.hud.title = TITLES[index]
	arena.hud.lines = INSTRUCTIONS[index]
	arena.set_frozen(true)
	_begin_teaching(opening)


func _resume() -> void:
	for joint in _saved:
		joint.transform = _saved[joint]
	_saved.clear()
	_rig.reset_physics_interpolation()
	arena.hud.title = ""
	arena.hud.speech = false
	arena.set_frozen(false)
	arena.camera.global_position = Vector3(-0.23, 3.45, 13.3)
	arena.camera.reset_physics_interpolation()
	_last_tip = player._tip()


func _unhandled_input(event: InputEvent) -> void:
	var move: StringName = arena.command(event)
	if move.is_empty():
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed() and (move in [&"back", &"review"] or
			(arena.frozen and move in [&"guard", &"ok", &"jump"])):
		VoiceBank.cue(&"post.stats" if lesson == &"complete" else &"lesson.page")
	if move == &"back" and event.is_pressed():
		if arena.frozen and _card > 0 and lesson != &"complete":
			_show_card(_card - 1)
		else:
			_exit()
	elif arena.frozen:
		if not event.is_pressed():
			return
		if move == &"guard" and lesson != &"complete":
			if _card > 0:
				_show_card(_card - 1)
			else:
				_exit()
		elif move in [&"ok", &"jump", &"review"]:
			if lesson == &"complete":
				_exit()
			elif _card < step:
				_show_card(_card + 1)
			else:
				_resume()
	elif move == &"review" and event.is_pressed():
		_show_card(step)
	elif move in arena.Actions.COMBAT or move in [&"pad_punch", &"pad_kick"]:
		# Reuse the match's rising attacks here. C and R3 still invoke
		# Slam, and Sharpshooter keeps its own aimed throw input.
		if player.grounded and move in arena.RISING_ATTACKS and not player.has_melee_weapon() \
				and arena._aim(0).y > arena.Actions.THRESHOLDS.y:
			move = arena.RISING_ATTACKS[move]
		arena.control(move, event.is_pressed())


func _exit() -> void:
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
	else:
		finished.emit()


func _next() -> void:
	step += 1
	match lesson:
		&"punch":
			_place(BASIC, Color("414564"))
		&"staff":
			staff = targets.prop("staff")
			add_child(staff)
			staff.position = Vector3(0, .24, .12)
		&"lightning_ball":
			_place(LIGHTNING, Color("434884"))
		&"firefly":
			_place(FIREFLY, Color("b92c45"))
		&"slam":
			for body in bao.bodies.values():
				body.collision_layer = Fighter.FIGHTER
		&"complete":
			arena.hud.medal = 4
			arena.hud.results = true
			arena.set_frozen(true)
			get_node("/root/Voices").results(4)
			completed.emit()
			return
	if lesson in [&"lightning_ball", &"firefly", &"slam"]:
		player.chi = 5
	_show_card(step)
	lesson_changed.emit(lesson)


func _place(points: Array, ink: Color) -> void:
	arena.vfx.audio.play_event(&"target_spawn")
	for point: Vector2 in points:
		targets.place(Vector3(point.x, point.y, 0) * Fighter.H, ink)


func _power(kind: StringName, point: Vector3, source: Object) -> void:
	if not arena.frozen and lesson == &"lightning_ball":
		var remaining: int = targets.discs.size()
		targets.strike_ball(kind, point, source, player)
		if targets.discs.size() < remaining:
			arena.vfx.audio.play_event(&"combo_ping", {position = point, step = LIGHTNING.size() - targets.discs.size()})


func _impact(_ko: bool) -> void:
	bao.health = 100
	if not arena.frozen and lesson == &"slam" and player.action == &"slam":
		slam_hits += 1


func _physics_process(dt: float) -> void:
	if arena.frozen:
		if not _saved.is_empty():
			_teaching_tick += dt * 60.0
			if _teaching_tick > 396.0:
				_teaching_tick -= 48.0
			_teach()
		return
	arena.tick()
	if lesson in [&"lightning_ball", &"firefly", &"slam"]:
		player.chi = 5
	var tip := player._tip()
	if staff_held:
		staff.global_position = tip + Vector3.BACK * .15
		staff.rotation.z = .85 * player.facing
		if player.action == &"lightning_ball":
			staff_held = false
			staff.position = Vector3(player.pelvis.position.x, player.pelvis.position.y - .71, .12)
			staff.rotation.z = 0
	match lesson:
		&"move":
			if absf(player.pelvis.global_position.x - _start_x) > .45 and player.action == &"" \
					and player.grounded and absf(player.pelvis.linear_velocity.x) > 1:
				_next()
		&"jump":
			if player._jumping and player.pelvis.linear_velocity.y > 8:
				_next()
		&"punch", &"kick", &"firefly":
			var move := player.action
			var strike := StringName(move.trim_prefix("heavy_"))
			if strike == lesson or (lesson == &"kick" and _kicked and strike == &"punch"):
				var window := player._window()
				if player.frame > window.x and player.frame <= window.x + window.y:
					var drive := player.facing if player._strike == &"punch_heavy" else 0
					if targets.strike(_last_tip, tip, .32 if move == &"firefly" else .18, drive):
						if move == &"firefly":
							player.firefly_contact(tip)
						elif player._air_strike():
							arena.break_air_target(tip, BASIC.size() - targets.discs.size())
						else:
							arena.vfx.trigger(&"disc_break" if drive else &"hit", tip)
							arena.vfx.audio.play_event(&"target_bare", {position = tip})
						var count := FIREFLY.size() if move == &"firefly" else BASIC.size()
						arena.vfx.audio.play_event(&"combo_ping", {position = tip, step = count - targets.discs.size()})
						_kicked = _kicked or strike == &"kick"
						if lesson == &"punch" or targets.discs.is_empty():
							_next()
		&"staff":
			var near_staff := player.pelvis.global_position.distance_to(staff.global_position) < 1.48
			if player.action == &"grab" and player.frame >= 9 and player.grounded and near_staff:
				staff_held = true
				staff.global_position = tip
				arena.vfx.audio.play_event(&"staff_lift", {position = tip})
				_next()
		&"lightning_ball":
			if targets.discs.is_empty():
				_next()
		&"slam":
			if slam_hits >= 2:
				_next()
	_last_tip = tip
