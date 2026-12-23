extends Node3D
## Glade [05]. P1 (green) starts on the right, P2 (blue) on the left.

signal finished

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const RAGDOLL := preload("res://scenes/combat/ragdoll_fighter.tscn")
const DIRECTIONS := [[KEY_A, KEY_D, KEY_S, KEY_W], [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP]]
const KEYS := [
	{KEY_W: &"jump", KEY_F: &"punch", KEY_G: &"kick", KEY_H: &"grab", KEY_R: &"guard"},
	{KEY_UP: &"jump", KEY_J: &"punch", KEY_K: &"kick", KEY_L: &"grab", KEY_I: &"guard"}
]
const BUTTONS := {
	JOY_BUTTON_A: &"jump", JOY_BUTTON_X: &"punch", JOY_BUTTON_Y: &"kick",
	JOY_BUTTON_RIGHT_SHOULDER: &"grab", JOY_BUTTON_B: &"guard"
}

@export var outfits: Array[PackedScene]
@export_range(0.0, 1.0) var fighter_fill := 0.0
@export var bot_enabled := false
@export var seconds := 180
@export var score_limit := 0

@onready var camera: Camera3D = $Glade/Camera3D
@onready var hud := $Overlay/CombatHUD
@onready var vfx := $CombatVFX
var fighters: Array[Fighter] = []
var _torsos: Array[Node3D] = []
var _opening_center: Vector3
var _bot_delay := 0.0
var _kick := false
var _reset_delay := 0.0


func _ready() -> void:
	# Glade is authored in fighter heights. Keep distance-based lighting in
	# the same units as the scaled collision surfaces, camera and scenery.
	var world: WorldEnvironment = $Glade/WorldEnvironment
	world.environment = world.environment.duplicate()
	world.environment.fog_depth_begin *= Fighter.H
	world.environment.fog_depth_end *= Fighter.H
	$Glade/Sun.directional_shadow_max_distance *= Fighter.H
	camera.far *= Fighter.H
	# The [05] optical axis is 0.09 H right and 0.13 H below the tracker
	# target. The stage already includes that offset before tracking starts.
	_opening_center = camera.global_position - Vector3(camera.h_offset, camera.v_offset, 0)
	hud.set_timer(seconds)
	_spawn_pair()
	vfx.audio.play(&"gong_start")


func _spawn_pair() -> void:
	vfx.clear()
	camera.reset_tracking(_opening_center)
	for fighter in fighters:
		fighter.free()
	fighters.clear()
	_torsos.clear()
	for i in 2:
		var fighter: Fighter = RAGDOLL.instantiate()
		fighter.combat_cue.connect(vfx.trigger)
		fighter.moving_cue.connect(vfx.track)
		fighter.name = "P%d" % (i + 1)
		var spawn: Marker3D = $Glade.get_node("Spawn" + fighter.name)
		fighter.position = to_local(spawn.global_position)
		fighter.facing = -1 if i == 0 else 1
		var rig := outfits[i].instantiate()
		rig.match_fill = fighter_fill
		_torsos.append(rig.get_node("Pelvis/Torso"))
		fighter.add_child(rig)
		add_child(fighter)
		fighter.bind_visual_rig(rig)
		fighters.append(fighter)
		_update_player(i)
		fighter.reset_physics_interpolation()
	camera.set_fighters(fighters)
	_bot_delay = 0.0


func _update_player(i: int) -> void:
	var fighter := fighters[i]
	# The planar driver rewrites the neutral segment transforms every tick.
	# Turn the jacket and face in depth after that pass, keeping the original
	# shoulder and neck sockets attached to the turned torso.
	var torso := _torsos[i]
	var head: Node3D = torso.get_node("Head")
	torso.rotate_object_local(Vector3.UP, fighter.facing * deg_to_rad(32))
	head.rotate_object_local(Vector3.UP, fighter.facing * deg_to_rad(30))
	hud.set_health(i + 1, fighter.health / 100.0)
	hud.set_chi(i + 1, fighter.chi)
	var above := fighter.bodies.Head.global_position + Vector3.UP * 0.55
	hud.set_marker(i + 1, camera.unproject_position(above))


func _physics_process(dt: float) -> void:
	if hud.seconds_left <= 0:
		_finish()
		return
	for i in 2:
		_update_player(i)
	if _reset_delay > 0:
		_reset_delay -= dt
		if _reset_delay <= 0:
			if score_limit > 0 and maxi(hud.scores[0], hud.scores[1]) >= score_limit:
				_finish()
			else:
				_spawn_pair()
		return
	for i in 2:
		if fighters[i].health == 0:
			hud.set_score(2 - i, hud.scores[1 - i] + 1)
			hud.show_banner("KO")
			for fighter in fighters:
				fighter.set_move(0.0)
			_reset_delay = 1.2
			return
		if i == 1 and bot_enabled:
			_spar(dt)
		else:
			fighters[i].set_move(_aim(i).x)
			if is_instance_valid(fighters[i].held_prop):
				var pads := Input.get_connected_joypads()
				if i < pads.size():
					fighters[i].swing_prop(Vector2(Input.get_joy_axis(pads[i], JOY_AXIS_RIGHT_X),
							-Input.get_joy_axis(pads[i], JOY_AXIS_RIGHT_Y)))


func _spar(dt: float) -> void:
	var bot := fighters[1]
	var gap := fighters[0].pelvis.global_position - bot.pelvis.global_position
	var direction := signf(gap.x)
	_bot_delay = maxf(0, _bot_delay - dt)
	bot.set_move(direction if absf(gap.x) > 0.56 else 0.0)
	if _bot_delay > 0 or bot.knocked_down or bot.action != &"":
		return
	if absf(gap.y) > 1.0 and bot.grounded:
		bot.press(&"jump", Vector2.DOWN if gap.y < 0 else Vector2.UP)
	elif absf(gap.x) < 0.8:
		bot.press(&"kick" if _kick else &"punch", Vector2(direction, 0))
		_kick = not _kick
	else:
		return
	_bot_delay = 0.65


func _aim(i: int) -> Vector2:
	var keys: Array = DIRECTIONS[i]
	var axis := Vector2(
		int(Input.is_physical_key_pressed(keys[1])) - int(Input.is_physical_key_pressed(keys[0])),
		int(Input.is_physical_key_pressed(keys[3])) - int(Input.is_physical_key_pressed(keys[2])))
	var pads := Input.get_connected_joypads()
	if i < pads.size():
		var pad := pads[i]
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), -Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.2:
			axis += stick
		axis.x += int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_RIGHT))
		axis.x -= int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_LEFT))
		axis.y += int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_UP))
		axis.y -= int(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_DOWN))
	return axis.limit_length()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var key := KEY_NONE
	var button := JOY_BUTTON_INVALID
	if event is InputEventKey:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	elif event is InputEventJoypadButton:
		button = event.button_index
	else:
		return
	if event.is_pressed() and (key == KEY_ESCAPE or button == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		_finish()
		return
	if event.is_pressed() and (key == KEY_B or button == JOY_BUTTON_BACK):
		bot_enabled = not bot_enabled
		fighters[1].release_action()
		get_viewport().set_input_as_handled()
		return
	var pads := Input.get_connected_joypads()
	for i in 2:
		if i == 1 and bot_enabled:
			continue
		var move: StringName = KEYS[i].get(key, &"")
		if button != JOY_BUTTON_INVALID and pads.find(event.device) == i:
			move = BUTTONS.get(button, &"")
		if move == &"":
			continue
		if event.is_pressed():
			fighters[i].press(move, _aim(i), move == &"grab")
		elif move in [&"guard", &"grab"]:
			fighters[i].release_action()
		get_viewport().set_input_as_handled()
		return


func _finish() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
	else:
		finished.emit()
