extends "res://scripts/matches/glade_match.gd"
## Share P1 controls, sparring AI, joint poses, VFX and the Glade match rig.
## The owning lesson or challenge samples the result after the fighter tick.

signal pause_exit
## Reconnect player signals here. The old fighter has been freed.
signal player_respawned

const BAO := preload("res://scenes/characters/master_bao.tscn")

var player: Fighter
## Metres under the lowest solid floor. Low enough for a Firefly rescue.
const FALL_MARGIN := 3.0 * Fighter.H
var fall_line := -FALL_MARGIN
var _player_spawn: Vector3
## Overrides where the player starts. Set it before setup().
var start_at := Vector3.INF
var frozen := false
var grab_held := false
var _in_control := false
var _disc_time := 0.0
var _focus := &""
var _focus_tick := 0.0
var _return_tick := 0.0
var _overview: Vector3
var _start_lens: Vector3
var _end_lens: Vector3
var _start_hip: Vector3
var _lead: Vector3


func _ready() -> void:
	solo_keys = true
	# The owner selects the stage before spawning. Don't run the 2P match loop.
	set_physics_process(false)
	set_process_unhandled_input(false)
	stage = $Glade
	hud.countdown = false
	hud.player_count = 1
	_pause.players = 1
	_pause.exit_requested.connect(pause_exit.emit)
	_pause.interrupted.connect(_stop_input)
	_pause.changed.connect(_forget_presses)
	add_child(_pause)
	var input_step := InputStep.new()
	input_step.process_physics_priority = -1
	add_child(input_step)


func _stop_input(seat: int) -> void:
	grab_held = false
	super._stop_input(seat)


# Each tick() gives the player control up to the next one. A stick that has moved
# since then acts before the fighters move, as in a match.
func _begin_input_step() -> void:
	if _in_control and _sticks_read[0] != _stick_state(0):
		_read_sticks(0)
	_in_control = false


## track uses the live match camera, which frames every fighter and objective.
## Lessons and Sharpshooter keep the fixed lens authored in their stage.
func setup(stage_id: String, guide := false, track := false) -> void:
	var path := "res://scenes/stages/%s.tscn" % stage_id
	# City Park and Ninja Hideout land separately. Glade has playable decks
	# and floor collision for testing before those scenes have been merged.
	if stage_id != "glade" and ResourceLoader.exists(path):
		stage.free()
		stage = load(path).instantiate()
		# Solo challenges pan and zoom with the player. Lessons and
		# Sharpshooter keep their fixed shots.
		if track:
			stage.get_node("Camera3D").set_script(CAMERA)
		if stage_id != "staring_forest":
			# Scale first. Jolt builds the floors once, at their final size.
			stage.scale = Vector3.ONE * Fighter.H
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
	elif start_at.is_finite():
		spawn = start_at
	elif stage.name == &"NinjaHideout":
		spawn = stage.get_node("SpawnP3").global_position
	_player_spawn = spawn
	player = _spawn(outfits[0], spawn, 1)
	fall_line = _lowest_floor() - FALL_MARGIN
	if guide:
		_spawn(BAO, Vector3(1.42, .16, 0), -1)
	elif track and camera.has_method("set_fighters"):
		# The stage was scaled after the lens entered the tree; keep the
		# tracker's unit, unrotated basis exactly as in a match.
		camera.global_basis = Basis.IDENTITY
		camera.reset_tracking(camera.global_position - Vector3(camera.h_offset, camera.v_offset, 0))
		camera.set_fighters(fighters)
		camera.frame_opening(true)
		camera.set_physics_process(true)
	ArenaVoices.attach(self, guide)


func _lowest_floor() -> float:
	var lowest := 0.0
	for shape: CollisionShape3D in stage.find_children("*", "CollisionShape3D", true, false):
		var body := shape.get_parent() as StaticBody3D
		if body and shape.shape and body.collision_layer & (Fighter.WORLD | Fighter.PLATFORM):
			var box: AABB = shape.global_transform * shape.shape.get_debug_mesh().get_aabb()
			if box.size.x >= box.size.y:
				lowest = minf(lowest, box.end.y)
	return lowest


## Put an opponent in slot 1, 2 or 3, replacing whoever is there. Slots fill in
## order. All opponents share a team, so they fight the player, not each other.
func spawn_enemy(slot: int, at: Vector3, level := 1, outfit: PackedScene = null) -> Fighter:
	assert(slot >= 1 and slot <= mini(3, fighters.size()))
	if slot < fighters.size():
		if fighters[slot].held_by:
			fighters[slot].held_by._drop()
		if fighters[slot].carrying:
			fighters[slot]._drop()
		fighters[slot].free()
	var facing := 1 if at.x < player.pelvis.global_position.x else -1
	var fighter := _spawn(outfit if outfit else outfits[slot], at, facing,
			slot if slot < fighters.size() else -1)
	player.team = 0
	fighter.team = 1
	if bot_difficulty.size() <= slot:
		bot_difficulty.resize(slot + 1)
	bot_difficulty[slot] = level
	hud.enemy_seats = fighters.size() - 1
	_brains.erase(slot)
	_bot_life += 1
	if camera.has_method("set_fighters"):
		camera.set_fighters(fighters)
		camera.set_physics_process(true)
	return fighter


## One AI step for every living opponent. Call from Drill.tick().
func spar_all(dt: float) -> void:
	var sides: Array[int] = []
	for i in fighters.size():
		sides.append(mini(i, 1))
	var view := {}
	for i in range(1, fighters.size()):
		var enemy := fighters[i]
		if enemy.health <= 0:
			enemy.set_move(0)
			continue
		if not _brains.has(i):
			_brains[i] = Brain.new(bot_seed + 65537 * _bot_life + i, _difficulty(i), i, 1)
			if mode:
				_brains[i].mode_input = mode.handle_input
		if view.is_empty():
			if not _bot_world:
				_bot_world = World.new(stage)
			view = _bot_world.snapshot(self, sides, sim_tick)
		if _brains[i].think(dt, enemy, view) and _brains[i].state != &"Observe":
			_stances[i].release()
	sim_tick += roundi(dt * Engine.physics_ticks_per_second)


## Return the player to the start after a KO or a fall, keeping the run alive.
func respawn_player() -> void:
	var side := player.team
	if player.held_by:
		player.held_by._drop()
	if player.carrying:
		player._drop()
	player.free()
	player = _spawn(outfits[0], _player_spawn, 1, 0)
	player.team = side
	grab_held = false
	player.grant_spawn_shield()
	if camera.has_method("set_fighters"):
		camera.set_fighters(fighters)
	player_respawned.emit()


func _spawn(outfit: PackedScene, at: Vector3, direction: int, slot := -1) -> Fighter:
	if slot < 0:
		slot = fighters.size()
		fighters.append(null)
		_stances.append(null)
	var fighter: Fighter = RAGDOLL.instantiate()
	fighter.name = "P%d" % (slot + 1)
	fighter.position = to_local(at)
	fighter.facing = direction
	vfx.watch(fighter, stage)
	var rig := _outfit(slot) if _custom_parts.has(slot) else outfit.instantiate()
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
	_stances[slot] = ReadyStance.new(rig, fighter.facing)
	fighters[slot] = fighter
	_update_player(slot, 0.0)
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
	_in_control = false
	if value:
		_focus = &""
		get_node("/root/Voices").freeze_hums()
		grab_held = false
		_guard_down[0] = false
		player.release_action()
		player.set_move(0)
	# Pausing the subtree also suspends Jolt, including mid-air card reviews.
	process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	hud.queue_redraw()


func break_air_target(point: Vector3, count: int) -> void:
	player.air_contact(point)
	vfx.trigger(&"disc_chips", point)
	vfx.audio.play_event(&"target_bare", {position = point})
	hud.combo = count if count > 1 else 0
	_disc_time = 39


## Keep the figures of an objective card in stance. No input reaches them.
func pose(dt: float) -> void:
	for i in fighters.size():
		_update_player(i, dt)


func tick(dt := 0.0) -> void:
	if dt <= 0.0:
		dt = get_physics_process_delta_time()
	for i in fighters.size():
		_update_player(i, dt)
	if hud.tutorial:
		if _disc_time > 0:
			_disc_time = maxf(0, _disc_time - 60 * dt)
			if _disc_time == 0:
				hud.combo = 0
		_follow_chi(dt)
		if stage.name == &"Glade" and _focus == &"":
			_frame_decks()
	_read_sticks(0)
	_in_control = true
	if grab_held and player.action == &"" and not player.grip and not player.carrying and player.waiting() == &"":
		player.press(&"grab", _aim(0), true)


func _stick_state(i: int) -> Array:
	return super(i) + [_movement()]


func _read_sticks(_i: int) -> void:
	_sticks_read[0] = _stick_state(0)
	var axis := _movement()
	_pose_input(0, axis)
	if not _stances.is_empty() and (axis.length() > 0.05 or _right_stick(0, axis).length() > 0.05 or player.free_pose):
		_stances[0].release()
	var walk := 0.0 if player.free_pose else axis.x # The stick moves the arms, as in Versus.
	var running := absf(walk) > Actions.THRESHOLDS.x
	if pads.keyboard_direction(0).x == 0 and pads.keyboard_direction(1).x == 0:
		running = _runs(0, walk)
	var movement := _walk_split(0, walk)
	player.set_move(movement, running and movement != 0.0)
	player.set_sticks(axis, _right_stick(0, axis), _holds_guard(0))
	player.set_aim(_aim(0))
	_swing_input(0)


# The stage also does this every frame. Repeat it here so the lens matches the
# camera within the tick, even during the descent.
func _frame_decks() -> void:
	stage.focus_lane(camera)
	if not player.grip:
		if not hud.lip.is_empty():
			hud.lip.clear()
		return
	var glade := preload("res://scripts/stages/glade_stage.gd")
	var deck := glade.UPPER if player.grip.global_position.x < stage.global_position.x else glade.LOWER
	var line := PackedVector2Array()
	for point: Vector2 in [deck.front(), deck.back()]:
		line.append(camera.unproject_position(stage.to_global(Vector3(point.x, point.y, 0))))
	hud.lip = line


# Keep both the lesson and the comparison take on the same physics clock.
# Track from the current lens, including a second move during the return.
func _follow_chi(dt: float) -> void:
	var move := player.action
	var hip := player.pelvis.global_position
	if move == &"" and player._coast_tick >= 0:
		move = &"firefly"
	if move not in [&"meditate", &"slam", &"lightning_ball", &"firefly"]:
		if _focus != &"":
			_return_tick += dt * 60
			camera.global_position = _end_lens.lerp(_overview, smoothstep(12, 42, _return_tick))
			if _return_tick >= 42:
				_focus = &""
		return
	if _focus != move or _return_tick > 0:
		if _focus == &"":
			_overview = camera.global_position
		_start_lens = camera.global_position
		_start_hip = hip
		_lead = player._direction
		_focus = move
		_focus_tick = 0
		_return_tick = 0
	var t := _focus_tick
	var blend := smoothstep(0, 18, t)
	var target := _start_lens
	match move:
		&"lightning_ball":
			# Lead along the launch axis, allowing for the ballistic drop.
			# A stick reversal would otherwise pan six metres in one tick.
			_lead = _lead.move_toward(player._direction, dt * 6)
			target = _start_hip + Vector3(3.42 * _lead.x, .17 + 1.82 * _lead.y, 12.35)
		&"slam":
			blend = smoothstep(0, 26, t)
			target = Vector3(_start_hip.x + 1.44 * player.facing, player._ground_y + 1.26,
					7.13 + .40 * smoothstep(57, 68, t))
		&"meditate":
			var rise := maxf(0, hip.y - player._ground_y - .85)
			target = Vector3(_start_hip.x, player._ground_y + 1.05 + rise * .87,
					7.27 - .3 * smoothstep(8, 75, t))
		&"firefly":
			# Keep the contact high in frame as the fist goes through it.
			# Let the falling body reach the lower edge before catching up.
			var settle := smoothstep(31, 51, t)
			var shelf := clampf(_start_hip.y * .58, 1.37, 2.96)
			var height := hip.y + .28 + .34 * sin(PI * smoothstep(8, 36, t))
			# Leave the foreground blur below the fighter even in a steep dive.
			height = clampf(lerpf(shelf, 1.37, settle), height, hip.y + 1.28)
			var lag := lerpf(1.28, .15, smoothstep(41, 51, t))
			target.x = lerpf(_start_lens.x, hip.x - lag * _lead.x, smoothstep(10, 41, t))
			target.y = lerpf(_start_lens.y, height, smoothstep(0, 17, t))
			target.z = lerpf(_start_lens.z, 6.98, smoothstep(6, 36, t))
			if Fighter.Motion.directed_take == &"firefly":
				# Hold on the disc, then lead the dive past the branch.
				var drop := smoothstep(0, 10, player._coast_tick)
				target = _start_lens.lerp(Vector3(hip.x - .83 + .9 * smoothstep(11, 21, player._coast_tick), 1.65, 6.99), drop)
			blend = 1
	_end_lens = _start_lens.lerp(target, blend)
	camera.global_position = _end_lens
	_focus_tick += dt * 60


func _movement() -> Vector2:
	# Arrow keys can aim a throw vertically without the W jump shortcut.
	return (pads.get_move(0) + pads.keyboard_direction(1)).limit_length()


func _aim(i: int) -> Vector2:
	var movement := _movement()
	return pads.get_sweep(i) if movement.is_zero_approx() else movement


func command(event: InputEvent) -> StringName:
	var action := pads.solo_command(event, frozen)
	# E is Firefly in the other challenges but Free Pose on the hill. T still fires.
	if action == &"firefly" and event is InputEventKey and Actions.key(event) == KEY_E and mode_name == "King of the Hill":
		return &""
	if action == &"back" and event is InputEventJoypadButton and event.is_pressed() and not frozen:
		_pause.pause()
		get_viewport().set_input_as_handled()
		return &""
	# W raises the arms while the pose key is down. Space still jumps.
	if not frozen and action == &"jump" and event is InputEventKey and event.is_pressed() \
			and Actions.key(event) == KEY_W and pads.keyboard_posing(0, true):
		return &""
	if player and player.has_melee_weapon() and action in RISING_ATTACKS:
		action = pads.combat_action(event, action)
	return action


func control(move: StringName, pressed: bool) -> void:
	if move == &"grab":
		grab_held = pressed
	elif move == &"guard":
		_guard_down[0] = pressed
	if pressed:
		if move in RISING_ATTACKS and player.has_melee_weapon():
			var aim := _aim(0)
			_stances[0].release()
			player.swing_prop(aim if aim != Vector2.ZERO else Vector2.UP, true)
			return
		if move in [&"heavy_punch", &"heavy_kick", &"pad_punch", &"pad_kick"] and player.has_melee_weapon():
			move = &"throw"
		player.press(move, _aim(0), move in Actions.HELD, Actions.PRESS_MEMORY)
	elif move in Actions.HELD:
		player.release_action(move)
