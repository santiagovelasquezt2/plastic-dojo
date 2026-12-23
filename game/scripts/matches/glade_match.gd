extends Node3D
## Local two-player match. Defaults to Glade [05] for standalone play.

signal finished

const Brain := preload("res://scripts/ai/bot_brain.gd")
const World := preload("res://scripts/ai/bot_world.gd")
const Mode := preload("res://scripts/modes/mode_base.gd")
const CAMERA := preload("res://scripts/camera/arena_camera.gd")
const MODES := {
	"Deathmatch": preload("res://scripts/modes/deathmatch_mode.gd"),
	"King of the Hill": preload("res://scripts/modes/king_of_the_hill_mode.gd"),
	"Capture the Fish": preload("res://scripts/modes/capture_the_fish_mode.gd"),
	"Dodgeball": preload("res://scripts/modes/dodgeball_mode.gd"),
}
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const ReadyStance := preload("res://scripts/matches/glade_ready_stance.gd")
const RAGDOLL := preload("res://scenes/combat/ragdoll_fighter.tscn")
const DIRECTIONS := [[KEY_A, KEY_D, KEY_S, KEY_W], [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP]]
const RUN_KEYS := [KEY_SHIFT, KEY_PERIOD]
# Match Vector2 precision so equality stays walk (X) or light (Y).
const STICK_THRESHOLDS := Vector2(0.85, 0.55)
# W and Up also jump. Keep grounded heavies separate from SoloArena's C/M commands.
const HEAVY_KEYS := [
	{KEY_C: &"heavy_punch", KEY_V: &"heavy_kick"},
	{KEY_N: &"heavy_punch", KEY_M: &"heavy_kick"}
]
const RISING_ATTACKS := {&"punch": &"heavy_punch", &"kick": &"heavy_kick"}
const KEYS := [
	{KEY_W: &"jump", KEY_F: &"punch", KEY_G: &"kick", KEY_H: &"grab", KEY_R: &"guard", KEY_T: &"firefly"},
	{KEY_UP: &"jump", KEY_J: &"punch", KEY_K: &"kick", KEY_L: &"grab", KEY_I: &"guard", KEY_O: &"firefly"}
]
const BUTTONS := {
	JOY_BUTTON_A: &"jump", JOY_BUTTON_X: &"pad_punch", JOY_BUTTON_Y: &"pad_kick",
	JOY_BUTTON_RIGHT_SHOULDER: &"grab", JOY_BUTTON_B: &"guard", JOY_BUTTON_LEFT_SHOULDER: &"firefly"
}

@export var outfits: Array[PackedScene]
@export_range(0.0, 1.0) var fighter_fill := 0.0
@export var bot_seats: Array[int] = []
@export var bot_difficulty: Array[int] = [1, 1]
@export var bot_seed := 1
@export var bot_enabled := false:
	get: return 1 in bot_seats
	set(value):
		if value and 1 not in bot_seats:
			bot_seats.append(1)
		elif not value:
			bot_seats.erase(1)
			_brains.erase(1)
@export var seconds := 180
@export var score_limit := 0

@export var mode_name := "Deathmatch"
@export var damage_scoring := false
var mode: Mode
var stage: Node3D
@onready var camera: Camera3D = stage.get_node("Camera3D")
@onready var hud := $Overlay/CombatHUD
@onready var vfx := $CombatVFX
var fighters: Array[Fighter] = []
var _stances: Array[ReadyStance] = []
var _sun: DirectionalLight3D
var _opening_center: Vector3
var _bot_delay := 0.0
var _bot_life := 0
var _brains := {}
var _bot_world: World
var _bot_snapshot := {}
var _reset_delay := 0.0
var _winner_hold := 0.0
var _pads: Array[int] = []
var _pads_tick := -1
var _input_tick := -1
var _pending_inputs: Array[Array] = [[], []]


# Match scoring and HUD run after both fighters and the camera (priority 20).
# Dispatch input before either fighter advances, including on respawn.
class InputStep extends Node:
	func _physics_process(_dt: float) -> void:
		get_parent()._begin_input_step()


## Called before entering the tree so the stage gets its own camera, lens
## and world environment without ever activating the default ones.
func select_stage(scene: PackedScene) -> void:
	$Glade.free()
	stage = scene.instantiate()
	stage.scale = Vector3.ONE * Fighter.H
	stage.get_node("Camera3D").set_script(CAMERA)
	add_child(stage)
	move_child(stage, 0)


func _enter_tree() -> void:
	if not stage:
		stage = $Glade
	if "show_basket" in stage:
		stage.show_basket = mode_name == "Capture the Fish"


func _ready() -> void:
	# Stages are authored in fighter heights. Keep distance-based lighting in
	# the same units as the scaled collision surfaces, camera and scenery.
	var world: WorldEnvironment = stage.get_node("WorldEnvironment")
	world.environment = world.environment.duplicate()
	world.environment.fog_depth_begin *= Fighter.H
	world.environment.fog_depth_end *= Fighter.H
	for child in stage.get_children():
		if child is DirectionalLight3D:
			child.directional_shadow_max_distance *= Fighter.H
			if not _sun or (child.shadow_enabled and not _sun.shadow_enabled):
				_sun = child
	camera.far *= Fighter.H
	# The [05] optical axis is 0.09 H right and 0.13 H below the tracker
	# target. The stage already includes that offset before tracking starts.
	_opening_center = camera.global_position - Vector3(camera.h_offset, camera.v_offset, 0)
	hud.external_clock = true
	hud.set_timer(seconds)
	_snapshot_pads()
	var input_step := InputStep.new()
	input_step.process_physics_priority = -1
	add_child(input_step)
	_spawn_pair()
	mode = MODES[mode_name].new()
	add_child(mode)
	mode.damage_scoring = damage_scoring
	mode.setup(stage, fighters, seconds, score_limit)
	camera.objectives = mode.focus
	for prop in get_tree().get_nodes_in_group(&"weapon_props"):
		_watch_prop(prop)
	get_tree().node_added.connect(_watch_prop)
	vfx.audio.play(&"gong_start")


func _watch_prop(node: Node) -> void:
	if node is WeaponProp and node.kind in [&"clay_pot", &"gold_pot"] and is_ancestor_of(node):
		if not node.shattered.is_connected(_pot_break):
			node.shattered.connect(_pot_break)


func _pot_break(_point: Vector3, _impulse: float) -> void:
	camera.shake_tier(&"pot")


func _spawn_pair() -> void:
	vfx.clear()
	camera.reset_tracking(_opening_center)
	# Glade [05] frames the spawn marks while both fighters hold their guard.
	camera.hold_opening = stage.name == &"Glade" and mode_name == "Deathmatch"
	for fighter in fighters:
		fighter.free()
	fighters.clear()
	for queue in _pending_inputs:
		queue.clear()
	_stances.clear()
	for i in 2:
		var fighter: Fighter = RAGDOLL.instantiate()
		fighter.combat_cue.connect(vfx.trigger)
		fighter.moving_cue.connect(vfx.track)
		fighter.name = "P%d" % (i + 1)
		var spawn: Marker3D = stage.get_node("Spawn" + fighter.name)
		fighter.position = to_local(spawn.global_position)
		fighter.facing = 1 if spawn.position.x < stage.get_node("SpawnP%d" % (2 - i)).position.x else -1
		var rig := outfits[i].instantiate()
		rig.match_fill = fighter_fill
		if _sun:
			rig.sun_direction = _sun.global_basis.z.normalized()
		fighter.add_child(rig)
		add_child(fighter)
		fighter.bind_visual_rig(rig)
		_stances.append(ReadyStance.new(rig, fighter.facing))
		fighters.append(fighter)
		_update_player(i, 0.0)
		fighter.reset_physics_interpolation()
	camera.set_fighters(fighters)
	_bot_delay = 0.0
	_brains.clear()


func _update_player(i: int, dt: float) -> void:
	var fighter := fighters[i]
	_stances[i].apply(dt, fighter)
	hud.set_health(i + 1, fighter.health / 100.0)
	hud.set_chi(i + 1, fighter.chi)
	var above := fighter.bodies.Head.global_position + Vector3.UP * 0.55
	hud.set_marker(i + 1, camera.unproject_position(above))


func _physics_process(dt: float) -> void:
	if mode.winner >= 0:
		if _winner_hold > 0:
			_winner_hold -= dt
			if _winner_hold < 0.000001:
				_winner_hold = 0
				_reveal_winner()
		_reset_delay -= dt
		if _reset_delay < 0.000001:
			_finish()
		return
	var ko := mode.tick(dt, _reset_delay > 0)
	hud.set_timer(mode.remaining)
	for i in 2:
		_update_player(i, dt)
		if _stances[i].released:
			camera.hold_opening = false
		hud.set_score(i + 1, mode.scores[i])
	if mode.winner >= 0:
		# Hold the final picture locally. The match controller keeps
		# ticking so it can release the winner without a global time change.
		_reset_delay = 3.0
		_winner_hold = CAMERA.WINNER_HOLD
		camera.hold_winner()
		for child in get_children():
			child.process_mode = Node.PROCESS_MODE_DISABLED
		return
	if _reset_delay > 0:
		_reset_delay -= dt
		if _reset_delay <= 1e-6:
			_reset_delay = 0.0
			_bot_life += 1
			_spawn_pair()
			mode.respawn()
		return
	if ko:
		hud.show_banner("KO")
		for fighter in fighters:
			fighter.set_move(0.0)
		# Observed KO to refill in B 17056–17140 and M 6282–6464.
		_reset_delay = 1.2
		if mode_name == "Dodgeball":
			_reset_delay = 84.0 / 60
		elif mode_name == "Deathmatch" and stage.name == &"Windmill":
			_reset_delay = 182.0 / 60
		return
	_bot_snapshot = {}
	for i in 2:
		if i in bot_seats:
			_spar(dt, i)
		else:
			var axis := _aim(i)
			_pose_input(i, axis)
			if absf(axis.x) > 0.05 or fighters[i].free_pose:
				_stances[i].release()
			# Keyboard directions produce full deflection even when walking.
			var movement := 0.0 if fighters[i].free_pose else axis.x
			var running := absf(movement) > 0.05 and (Input.is_physical_key_pressed(RUN_KEYS[i])
					or (absf(movement) > STICK_THRESHOLDS.x and _keyboard_x(i) == 0))
			fighters[i].set_move(movement, running)
			fighters[i].set_aim(axis)
			if is_instance_valid(fighters[i].held_prop) and not fighters[i].free_pose:
				if i < _pads.size():
					var sweep := Vector2(Input.get_joy_axis(_pads[i], JOY_AXIS_RIGHT_X),
							-Input.get_joy_axis(_pads[i], JOY_AXIS_RIGHT_Y))
					fighters[i].swing_prop(sweep, sweep.length() > 0.75)


func _reveal_winner() -> void:
	for prop in get_tree().get_nodes_in_group(&"weapon_props"):
		if is_ancestor_of(prop):
			prop.drop()
			prop.queue_free()
	if &"prop" in mode:
		mode.prop.hide()
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	$Overlay.process_mode = Node.PROCESS_MODE_INHERIT
	vfx.process_mode = Node.PROCESS_MODE_INHERIT
	vfx.clear()
	if mode.winner > 0:
		var winner := fighters[mode.winner - 1]
		winner.set_move(0)
		winner.process_mode = Node.PROCESS_MODE_INHERIT
		# Reuse the radial gold burst without playing another KO gong.
		vfx._spawn(&"ko", winner.bodies.Torso.global_position)
	hud.show_result(mode.winner)


func _pose_input(i: int, axis: Vector2) -> void:
	if mode_name != "King of the Hill":
		return
	var fighter := fighters[i]
	var pose := Input.is_physical_key_pressed(KEY_E if i == 0 else KEY_U)
	var other := Vector2.ZERO
	if i < _pads.size():
		var pad := _pads[i]
		pose = pose or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) > .5 \
				or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > .5
		other = Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	fighter.free_pose = pose and fighter.action == &"" and (axis.length() > .2 or other.length() > .2)
	if fighter.free_pose:
		fighter.pose_sticks = Vector2(90 + rad_to_deg(axis.angle()), -90 - rad_to_deg(other.angle()))


func _spar(dt: float, i := 1) -> void:
	_stances[i].release()
	# SoloArena replaces the second fighter between Survival waves.
	if not mode and _bot_delay > 0:
		_bot_delay = maxf(0, _bot_delay - dt)
		if _brains.erase(i):
			_bot_life += 1
		return
	var level := bot_difficulty[i] if i < bot_difficulty.size() else 1
	if not _brains.has(i) or _brains[i].difficulty != level:
		_brains[i] = Brain.new(bot_seed + 65537 * _bot_life, level, i)
		if mode:
			_brains[i].mode_input = mode.handle_input
	var brain: Brain = _brains[i]
	if brain.due(dt) and (not mode or _bot_snapshot.is_empty()):
		if not _bot_world:
			_bot_world = World.new(stage)
		_bot_snapshot = _bot_world.snapshot(self, [])
	brain.think(dt, fighters[i], _bot_snapshot)


func _keyboard_x(i: int) -> int:
	var keys: Array = DIRECTIONS[i]
	return int(Input.is_physical_key_pressed(keys[1])) - int(Input.is_physical_key_pressed(keys[0]))


func _aim(i: int) -> Vector2:
	var keys: Array = DIRECTIONS[i]
	var axis := Vector2(_keyboard_x(i),
		int(Input.is_physical_key_pressed(keys[3])) - int(Input.is_physical_key_pressed(keys[2])))
	if i < _pads.size():
		var pad := _pads[i]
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
	if _reset_delay > 0:
		return
	if event.is_pressed() and (key == KEY_B or button == JOY_BUTTON_BACK):
		_queue_input(1, &"toggle_bot")
		get_viewport().set_input_as_handled()
		return
	for i in 2:
		var move: StringName = KEYS[i].get(key, HEAVY_KEYS[i].get(key, &""))
		if button != JOY_BUTTON_INVALID and _pads.find(event.device) == i:
			move = BUTTONS.get(button, &"")
		if move == &"":
			continue
		if event.is_pressed():
			_queue_input(i, move)
		elif move == &"guard" or move == &"grab":
			_queue_input(i, &"release")
		get_viewport().set_input_as_handled()
		return


func _queue_input(i: int, move: StringName) -> void:
	_pending_inputs[i].append(move)
	# Input pushed from SceneTree.physics_frame is already at the fixed-step
	# boundary. Let synchronous callers observe mode ownership immediately.
	# Once the input pass has run, even physics callbacks wait for next tick.
	if Engine.is_in_physics_frame() and Engine.get_physics_frames() != _input_tick:
		_drain_input()


func _begin_input_step() -> void:
	_input_tick = Engine.get_physics_frames()
	_drain_input()


func _snapshot_pads() -> void:
	var tick := Engine.get_physics_frames()
	if _pads_tick != tick:
		_pads_tick = tick
		_pads = Input.get_connected_joypads()


func _drain_input() -> void:
	_snapshot_pads()
	for i in fighters.size():
		var fighter := fighters[i]
		var queue := _pending_inputs[i]
		if queue.is_empty():
			continue
		var aim := _aim(i)
		for move: StringName in queue:
			if move == &"toggle_bot":
				bot_enabled = not bot_enabled
				fighter.free_pose = false
				fighter.release_action()
			elif i in bot_seats:
				continue
			elif move == &"release":
				fighter.release_action()
			else:
				_press(i, move, aim)
		queue.clear()


func _press(i: int, move: StringName, aim: Vector2) -> void:
	var fighter := fighters[i]
	var heavy := false
	if move == &"pad_punch" or move == &"pad_kick":
		move = &"punch" if move == &"pad_punch" else &"kick"
		heavy = i < _pads.size() and Input.is_joy_button_pressed(_pads[i], JOY_BUTTON_RIGHT_STICK)
	# Light attacks turn the staff, heavy attacks throw it. Grab drops.
	if fighter.held_prop and fighter.held_prop.kind == &"staff":
		if move in [&"heavy_punch", &"heavy_kick"] or (heavy and move in RISING_ATTACKS):
			move = &"throw"
		elif move in RISING_ATTACKS:
			_stances[i].release()
			fighter.swing_prop(Vector2.UP, true)
			return
	# Punch must still throw a held fighter, weapon or mode objective upward.
	if (heavy or aim.y > STICK_THRESHOLDS.y) and not (fighter.carrying or fighter.held_prop or fighter.holding_prop):
		move = RISING_ATTACKS.get(move, move)
	if mode.handle_input(i, move, aim):
		_stances[i].release()
	else:
		fighter.press(move, aim, move == &"grab")


func _finish() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
	else:
		finished.emit()
