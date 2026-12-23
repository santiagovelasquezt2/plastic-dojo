extends Node3D
## T 38–48, 75–82, 144, 164, 182–196. The fighter controller calls the
## directional Chi attack Firefly. The thrown Chi attack is Lightning Ball.

signal finished
signal completed
signal lesson_changed(lesson: StringName)

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const STEPS := [&"move", &"jump", &"punch", &"kick", &"staff", &"lightning_ball", &"firefly", &"slam"]
const TITLES := ["Kung Fu Lessons", "Kung Fu Lessons", "Kung Fu Lessons", "Kung Fu Lessons",
	"Staff", "Lightning Ball", "Firefly", "Slam"]
# In lieu of SIXAXIS, show the bindings actually accepted by the local build.
const INSTRUCTIONS := [
	["Move with the left stick", "or A and D.", "", "Press SELECT or Tab to review", "the last instruction screen."],
	["Press Cross or Space to JUMP.", "", "Go through a platform by aiming", "down before you jump."],
	["You can attack in any direction.", "Aim with the stick or arrows.", "", "Press Square or F to PUNCH.", "Break a target."],
	["Press Triangle or G to KICK.", "", "KICK a target, then PUNCH or", "KICK the remaining targets."],
	["Move next to the staff.", "", "Press R1 or H to pick it up."],
	["Lightning Balls can be summoned", "and thrown at other players.", "", "Hold L1 or Q to summon a ball.", "Aim with the stick or arrows,", "then release to throw.", "", "Destroy 5 targets using", "Lightning Balls."],
	["Turn any punch into a Firefly", "attack!", "", "Aim with the stick or arrows.", "Press L3 or E to fly in the", "aimed direction.", "", "Destroy 3 targets with Firefly."],
	["The Slam attack can be used to", "clear the area around you.", "", "Stand near Master Bao.", "Press R3 or C on the ground.", "", "Hit Master Bao with the Slam", "2 times."]
]
const BASIC := [Vector2(-2.7, 0.93), Vector2(-1.7, 2.44), Vector2(-0.2, 3.5),
	Vector2(1.2, 3.13), Vector2(2.7, 1.88), Vector2(2.65, 0.8), Vector2(-0.25, 0.67)]
const LIGHTNING := [Vector2(-2.8, 2.7), Vector2(-1.45, 3.6), Vector2(0, 3.9),
	Vector2(1.45, 3.6), Vector2(2.8, 2.7)]
const FIREFLY := [Vector2(-2.55, 2.55), Vector2(-0.1, 3.35), Vector2(2.45, 1.3)]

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
var _spent_balls := {}
var _card := 0


func _ready() -> void:
	arena.setup("glade", true)
	player = arena.player
	bao = arena.fighters[1]
	for body in bao.bodies.values():
		body.collision_layer = 0
	player.moving_cue.connect(_power)
	bao.impact.connect(_impact)
	_start_x = player.pelvis.global_position.x
	arena.hud.tutorial = true
	arena.camera.h_offset = 0
	arena.camera.v_offset = 0
	arena.camera.global_position = Vector3(0, 1.18, 3.2)
	_show_card(0)


func _show_card(index: int) -> void:
	_card = index
	arena.hud.speech = index < 4
	arena.hud.title = TITLES[index]
	arena.hud.lines = INSTRUCTIONS[index]
	arena.set_frozen(true)


func _resume() -> void:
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
	if move == &"back" and event.is_pressed():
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
	elif move in [&"jump", &"punch", &"kick", &"grab", &"guard", &"firefly", &"lightning_ball", &"slam"]:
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
			completed.emit()
			return
	if lesson in [&"lightning_ball", &"firefly", &"slam"]:
		player.chi = 5
	_show_card(step)
	lesson_changed.emit(lesson)


func _place(points: Array, ink: Color) -> void:
	for point: Vector2 in points:
		targets.place(Vector3(point.x, point.y, 0) * Fighter.H, ink)


func _power(kind: StringName, point: Vector3, source: Object) -> void:
	if arena.frozen or kind != &"lightning_ball" or lesson != kind or _spent_balls.has(source):
		return
	if targets.strike(point, point, .2):
		_spent_balls[source] = true
		arena.vfx.trigger(&"lightning_explosion", point)


func _impact(_ko: bool) -> void:
	bao.health = 100
	if not arena.frozen and lesson == &"slam" and player.action == &"slam":
		slam_hits += 1


func _physics_process(_dt: float) -> void:
	if arena.frozen:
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
			if move == lesson or (lesson == &"kick" and _kicked and move == &"punch"):
				var window: Vector3i = Fighter.WINDOWS[move]
				if player.frame > window.x and player.frame <= window.x + window.y:
					if targets.strike(_last_tip, tip, .32 if move == &"firefly" else .18):
						arena.vfx.trigger(&"firefly_burst" if move == &"firefly" else &"hit", tip)
						_kicked = _kicked or move == &"kick"
						if lesson == &"punch" or targets.discs.is_empty():
							_next()
		&"staff":
			var near_staff := player.pelvis.global_position.distance_to(staff.global_position) < 1.48
			if player.action == &"grab" and player.frame >= 9 and player.grounded and near_staff:
				staff_held = true
				staff.global_position = tip
				arena.vfx.audio.play(&"grab")
				_next()
		&"lightning_ball":
			if targets.discs.is_empty():
				_spent_balls.clear()
				_next()
		&"slam":
			if slam_hits >= 2:
				_next()
	_last_tip = tip
