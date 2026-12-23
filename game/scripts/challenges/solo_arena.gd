extends "res://scripts/matches/glade_match.gd"
## Share P1 controls, sparring AI, joint poses, VFX and the Glade match rig.
## The owning lesson or challenge samples the result after the fighter tick.

signal pause_exit

const BAO := preload("res://scenes/characters/master_bao.tscn")

var player: Fighter
var frozen := false
var grab_held := false


func _ready() -> void:
	# The owner selects the stage before spawning. Don't run the 2P match loop.
	set_physics_process(false)
	set_process_unhandled_input(false)
	stage = $Glade
	hud.countdown = false
	hud.player_count = 1
	_pause.players = 1
	_pause.exit_requested.connect(pause_exit.emit)
	_pause.interrupted.connect(_stop_input)
	add_child(_pause)


func _stop_input(seat: int) -> void:
	grab_held = false
	super._stop_input(seat)


func setup(stage_id: String, guide := false) -> void:
	var path := "res://scenes/stages/%s.tscn" % stage_id
	# City Park and Ninja Hideout land separately. Glade has playable decks
	# and floor collision for testing before those scenes have been merged.
	if stage_id != "glade" and ResourceLoader.exists(path):
		stage.free()
		stage = load(path).instantiate()
		add_child(stage)
		camera = stage.get_node("Camera3D")
	if stage_id != "staring_forest":
		stage.scale = Vector3.ONE * Fighter.H
		var world: WorldEnvironment = stage.get_node("WorldEnvironment")
		world.environment = world.environment.duplicate()
		world.environment.fog_depth_begin *= Fighter.H
		world.environment.fog_depth_end *= Fighter.H
		camera.far *= Fighter.H
	_sun = null
	for light: DirectionalLight3D in stage.find_children("*", "DirectionalLight3D", false):
		if stage_id != "staring_forest":
			light.directional_shadow_max_distance *= Fighter.H
		if not _sun or (light.shadow_enabled and not _sun.shadow_enabled):
			_sun = light
	camera.current = true
	camera.set_physics_process(false)
	var spawn: Vector3 = stage.get_node("SpawnP1").global_position
	if guide:
		# Frame 16. Stage the two figures either side of the pointer card.
		spawn = Vector3(-1.29, .035, 0)
	elif stage_id == "staring_forest":
		spawn = Vector3(-0.64, 129 * Fighter.H / 45, 0)
	elif stage.name == &"NinjaHideout":
		spawn = stage.get_node("SpawnP3").global_position
	player = _spawn(outfits[0], spawn, 1)
	if guide:
		_spawn(BAO, Vector3(1.42, .16, 0), -1)
	vfx.audio.play(&"gong_start")


func _spawn(outfit: PackedScene, at: Vector3, direction: int) -> Fighter:
	var fighter: Fighter = RAGDOLL.instantiate()
	fighter.name = "P%d" % (fighters.size() + 1)
	fighter.position = to_local(at)
	fighter.facing = direction
	fighter.combat_cue.connect(vfx.trigger)
	fighter.moving_cue.connect(vfx.track)
	var rig := outfit.instantiate()
	if outfit == BAO and stage.name == &"Glade":
		# In the target and guard lessons the hands stay readable
		# against the tree, including the instructor's unlit side.
		var bounce := stage.get_node("Bounce") as DirectionalLight3D
		bounce.light_energy = .94
		bounce.light_color = Color(1, .89, .87)
	if outfit != BAO:
		rig.match_fill = fighter_fill
		if _sun:
			rig.sun_direction = _sun.global_basis.z.normalized()
	fighter.add_child(rig)
	add_child(fighter)
	fighter.bind_visual_rig(rig)
	_stances.append(ReadyStance.new(rig, fighter.facing))
	fighters.append(fighter)
	_update_player(fighters.size() - 1, 0.0)
	fighter.reset_physics_interpolation()
	return fighter


func replace_enemy() -> void:
	if fighters.size() > 1:
		fighters.pop_back().free()
		_stances.pop_back()
	var spawn: Vector3 = stage.get_node("SpawnP2").global_position
	if absf(spawn.x - player.pelvis.global_position.x) < Fighter.H:
		spawn = stage.get_node("SpawnP1").global_position
	_spawn(outfits[1], spawn, 1 if spawn.x < player.pelvis.global_position.x else -1)
	_bot_delay = 0.65
	if camera.has_method("set_fighters"):
		camera.set_fighters(fighters)
		camera.set_physics_process(true)


func set_frozen(value: bool) -> void:
	frozen = value
	if value:
		grab_held = false
		player.release_action()
		player.set_move(0)
	# Pausing the subtree also suspends Jolt, including mid-air card reviews.
	process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	hud.queue_redraw()


func tick(dt := 0.0) -> void:
	if dt <= 0.0:
		dt = get_physics_process_delta_time()
	for i in fighters.size():
		_update_player(i, dt)
	var axis := _movement()
	if not _stances.is_empty() and absf(axis.x) > 0.05:
		_stances[0].release()
	var running := absf(axis.x) > Actions.THRESHOLDS.x
	if pads.keyboard_direction(0).x == 0 and pads.keyboard_direction(1).x == 0:
		running = pads.running(0, axis.x)
	player.set_move(axis.x, running)
	player.set_aim(_aim(0))
	if grab_held and player.action == &"" and not player.grip and not player.carrying:
		player.press(&"grab", _aim(0), true)


func _movement() -> Vector2:
	# Arrow keys can aim a throw vertically without the W jump shortcut.
	return (pads.get_move(0) + pads.keyboard_direction(1)).limit_length()


func _aim(i: int) -> Vector2:
	var sweep := pads.get_sweep(i)
	return _movement() if sweep.is_zero_approx() else sweep


func command(event: InputEvent) -> StringName:
	var action := pads.solo_command(event, frozen)
	if action == &"back" and event is InputEventJoypadButton and event.is_pressed() and not frozen:
		_pause.pause()
		get_viewport().set_input_as_handled()
		return &""
	if player and player.has_melee_weapon() and action in RISING_ATTACKS:
		action = pads.combat_action(event, action)
	return action


func control(move: StringName, pressed: bool) -> void:
	if move == &"grab":
		grab_held = pressed
	if pressed:
		if move in RISING_ATTACKS and player.has_melee_weapon():
			var aim := _aim(0)
			_stances[0].release()
			player.swing_prop(aim if aim != Vector2.ZERO else Vector2.UP, true)
			return
		if move in [&"heavy_punch", &"heavy_kick", &"pad_punch", &"pad_kick"] and player.has_melee_weapon():
			move = &"throw"
		player.press(move, _aim(0), move in [&"grab", &"lightning_ball", &"meditate"])
	elif move in [&"grab", &"guard", &"lightning_ball", &"meditate"] and player.action in [move, &""]:
		player.release_action()
