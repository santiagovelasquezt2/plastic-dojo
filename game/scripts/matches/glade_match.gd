extends Node3D
## Local party match. Defaults to Glade [05] for standalone play.

signal finished

const ArenaVoices := preload("res://scripts/audio/arena_voices.gd")
const Pickups := preload("res://scripts/ai/bot_pickups.gd")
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
const Parts := preload("res://scripts/ui/editor_parts.gd")
const Rig := preload("res://scenes/characters/fighter_p1.gd")
const Intro := preload("res://scripts/matches/match_intro.gd")
const ReadyStance := preload("res://scripts/matches/glade_ready_stance.gd")
const RAGDOLL := preload("res://scenes/combat/ragdoll_fighter.tscn")
const Router := preload("res://scripts/input/pad_router.gd")
const Actions := preload("res://scripts/input/input_actions.gd")
const Pause := preload("res://scripts/input/pad_pause.gd")
const RISING_ATTACKS := {&"punch": &"heavy_punch", &"kick": &"heavy_kick"}
# Matches target combo + juggle gap (0.27-0.43 s string links, 0.9-1.3 s juggles).
const COMBO_RESET_TIME := 1.5

@export var outfits: Array[PackedScene]
@export_range(0.0, 1.0) var fighter_fill := 0.0
@export_range(2, 4) var player_count := 2:
	set(value): player_count = clampi(value, 2, 4)
@export var team := false
@export var keyboard_p1 := false
@export var custom_slots: Array[int] = []
@export var editor_save_path := Parts.SAVE_PATH
# Explicit menu choices persist across KOs and rematches, even if a slot
# is edited on disk after selection. Empty for direct and legacy launches.
var selection: Array[Dictionary] = []
@export var bot_seats: Array[int] = []
@export var bot_difficulty: Array[int] = [1, 1, 1, 1]
## Assign a full array before entering the tree, or use the legacy seat arrays.
## The getter always reflects a live P2 takeover.
@export var seat_config: Array[Dictionary]:
	get:
		var seats: Array[Dictionary] = []
		for i in player_count:
			seats.append({bot = i in bot_seats, difficulty = _difficulty(i),
					custom_slot = custom_slots[i] if i < custom_slots.size() else -1})
		return seats
	set(value):
		if value.size() < 2 or value.size() > 4:
			return
		player_count = value.size()
		bot_seats.clear()
		bot_difficulty.clear()
		custom_slots.clear()
		for i in player_count:
			if value[i].get("bot", false):
				bot_seats.append(i)
			bot_difficulty.append(clampi(value[i].get("difficulty", 1), 0, 4))
			custom_slots.append(value[i].get("custom_slot", -1))
@export var bot_seed := 1
@export var roster_locked := false:
	set(value):
		roster_locked = value
		_roster_locked_set = true
		if _pause:
			_pause.roster_locked = value
var _roster_locked_set := false
@export var bot_enabled := false:
	get: return 1 in bot_seats
	set(value):
		if value and 1 not in bot_seats:
			bot_seats.append(1)
			bot_seats.sort()
		elif not value:
			bot_seats.erase(1)
			_brains.erase(1)
@export var seconds := 180
@export var score_limit := 0

@export var mode_name := "Deathmatch"
@export var damage_scoring := false
## Show each fighter before "Go!". A rematch starts at once.
@export var introduce := false
var intro: Intro
var _intro_poses := {} # Seat to position, for fighters that posed before "Go!".
var mode: Mode
var stage: Node3D
@onready var pads: Router = get_node("/root/Pads")
@onready var camera: Camera3D = stage.get_node("Camera3D")
@onready var hud := $Overlay/CombatHUD
@onready var vfx := $CombatVFX
var fighters: Array[Fighter] = []
var _custom_parts := {}
var _stances: Array[ReadyStance] = []
var _sun: DirectionalLight3D
var _opening_center: Vector3
var _bot_ticks := 0
# SoloArena sets the inter-wave pause in seconds.
var _bot_delay: float:
	get: return float(_bot_ticks) / Engine.physics_ticks_per_second
	set(value): _bot_ticks = roundi(value * Engine.physics_ticks_per_second)
var _bot_life := 0
var _brains := {}
var _pickups: Pickups
var _bot_world: World
var _bot_snapshot := {}
var sim_tick := 0
# Ticks left on the results screen. A KO never holds the match.
var _reset_delay := 0
# Ticks until each KO'd seat returns. 0 while the seat is standing.
var _respawn_ticks := PackedInt32Array([0, 0, 0, 0])
# The mark each waiting seat returns to, announced to the camera beforehand.
var _respawn_marks := {}
const CLEAR_ROOM := 1.25 * Fighter.H
# The refilled fighter drops in from above the mark (B 4781-4796).
const RESPAWN_DROP := 0.6 * Fighter.H
var _winner_hold := 0
var _rays: ShaderMaterial
var _spotlight: MeshInstance3D
@onready var _pause := Pause.new()
var _input_tick := -1
var solo_keys := false
var _pending_inputs: Array[Array] = []
var _held_modifiers: Array[Dictionary] = []
var _walking: Array[bool] = [false, false, false, false]
# The guard button is down, from its own press on. Closing a menu with it is no guard.
var _guard_down: Array[bool] = [false, false, false, false]
# What _stick_state() said when each seat's fighter was last told.
const AT_REST := [Vector2.ZERO, Vector2.ZERO, false, false, false, false]
var _sticks_read: Array[Array] = [AT_REST, AT_REST, AT_REST, AT_REST]
var _combo_counts := PackedInt32Array([0, 0, 0, 0])
var _combo_timers := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


# Match scoring and HUD run after the fighters and the camera (priority 20).
# Dispatch input before any fighter advances, including on respawn.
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
	if "four_player_opening" in stage and player_count == 4:
		stage.four_player_opening = true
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
	hud.player_count = player_count
	hud.external_clock = true
	hud.set_timer(seconds)
	var input_step := InputStep.new()
	input_step.process_physics_priority = -1
	add_child(input_step)
	_load_custom_parts()
	_spawn_fighters(player_count)
	_prefer_human_seats()
	if not _roster_locked_set and _all_bot_seats():
		roster_locked = true
	_pause.bot_seats = bot_seats
	_pause.roster_locked = roster_locked
	_pause.players = fighters.size()
	_pause.exit_requested.connect(_finish)
	_pause.interrupted.connect(_stop_input)
	_pause.changed.connect(_forget_presses)
	add_child(_pause)
	mode = MODES[mode_name].new()
	add_child(mode)
	mode.damage_scoring = damage_scoring
	if team and player_count == 4:
		mode.teams.assign([0, 1, 0, 1])
		hud.teams = mode.teams
	mode.setup(stage, fighters, seconds, score_limit)
	camera.objectives = mode.camera_targets()
	for prop in get_tree().get_nodes_in_group(&"weapon_props"):
		_watch_prop(prop)
	get_tree().node_added.connect(_watch_prop)
	if introduce:
		intro = Intro.new()
		intro.arena = self
		intro.finished.connect(func() -> void: intro = null)
		add_child(intro)
	ArenaVoices.attach(self)


func _all_bot_seats() -> bool:
	for i in player_count:
		if i not in bot_seats:
			return false
	return true


func _prefer_human_seats() -> void:
	pads.preferred_seats.clear()
	for i in player_count:
		if i not in bot_seats and (i != 0 or not keyboard_p1):
			pads.preferred_seats.append(i)


func _exit_tree() -> void:
	if mode and is_instance_valid(pads):
		pads.preferred_seats.clear()


func _watch_prop(node: Node) -> void:
	if node is WeaponProp and node.kind in [&"clay_pot", &"gold_pot"] and is_ancestor_of(node):
		if not node.shattered.is_connected(_pot_break.bind(node.kind == &"gold_pot")):
			node.shattered.connect(_pot_break.bind(node.kind == &"gold_pot"))


func _pot_break(point: Vector3, _impulse: float, gold := false) -> void:
	camera.shake_tier(&"pot")
	if vfx:
		vfx.trigger(&"gold_pot_break" if gold else &"pot_break", point)


func _load_custom_parts() -> void:
	if custom_slots.is_empty():
		return
	var slots: Array[Array] = []
	if selection.is_empty():
		# Command-line replays must not inherit the local user's wardrobe.
		var isolated := DisplayServer.get_name() == "headless" and editor_save_path == Parts.SAVE_PATH
		slots = Parts.read_slots("" if isolated else editor_save_path)
	for i in mini(custom_slots.size(), player_count):
		var slot := custom_slots[i]
		if slot < 0 or slot >= Parts.PRESETS.size():
			continue
		var parts: Array = selection[i].parts if not selection.is_empty() else slots[slot]
		if Parts.valid(parts):
			_custom_parts[i] = parts.duplicate()


func _outfit(i: int) -> Node3D:
	if not _custom_parts.has(i) and selection.is_empty():
		return outfits[i].instantiate()
	var base: int = custom_slots[i] if i in _custom_parts else selection[i].preset
	var rig := Parts.visual_rig(base, _custom_parts.get(i, []))
	rig.name = "FighterP%d" % (i + 1)
	return rig


func _spawn_point(i: int) -> Vector3:
	var mark := stage.get_node_or_null("SpawnP%d" % (i + 1)) as Marker3D
	if mark:
		return mark.global_position
	# Legacy stages with just P1 and P2. Prefer the inner thirds, switching
	# to the outside on a narrow start. Sample the solid floor, not a deck.
	var a: Vector3 = stage.get_node("SpawnP1").global_position
	var b: Vector3 = stage.get_node("SpawnP2").global_position
	var inner := a.lerp(b, (i - 1) / 3.0)
	var direction := signf(b.x - a.x)
	var outside := a - Vector3.RIGHT * direction * Fighter.H if i == 2 else b + Vector3.RIGHT * direction * Fighter.H
	for candidate: Vector3 in [inner, outside, (a + b) * .5, inner + Vector3.RIGHT * Fighter.H]:
		var clear := true
		for fighter in fighters:
			if fighter and absf(candidate.x - fighter.global_position.x) < .8 * Fighter.H:
				clear = false
		if clear:
			var ray := PhysicsRayQueryParameters3D.create(candidate + Vector3.UP * Fighter.H,
					candidate + Vector3.DOWN * 10 * Fighter.H, Fighter.WORLD)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and hit.normal.y > .55:
				return hit.position
	return outside


# Kept for existing controller probes that reset the active lineup.
func _spawn_pair() -> void:
	_spawn_fighters(player_count)
	if mode:
		mode.respawn()


func _spawn_fighters(count: int) -> void:
	vfx.clear()
	if hud.has_method("clear_combo_badges"):
		hud.clear_combo_badges()
	_combo_counts.fill(0)
	_combo_timers.fill(0.0)
	camera.reset_tracking(_opening_center)
	camera.hold_opening = count == 2 and stage.name == &"Glade" and mode_name == "Deathmatch"
	for fighter in fighters:
		fighter.free()
	fighters.clear()
	_walking.fill(false)
	_guard_down.fill(false)
	_pending_inputs.clear()
	_held_modifiers.clear()
	_stances.clear()
	_intro_poses.clear()
	_respawn_ticks.fill(0)
	_respawn_marks.clear()
	for i in count:
		_pending_inputs.append([])
		_held_modifiers.append({})
		_stances.append(null)
		fighters.append(null)
		_spawn_fighter(i, count)
	camera.set_fighters(fighters)
	camera.frame_opening()
	for i in count:
		_update_player(i, 0.0)
	_bot_delay = 0.0
	_brains.clear()


func _spawn_fighter(i: int, count: int, spawn := Vector3.INF, look_x := INF) -> void:
	var center: float = stage.global_position.x
	if look_x != INF:
		center = look_x
	elif count == 2:
		center = (_spawn_point(0).x + _spawn_point(1).x) * .5
	var fighter: Fighter = RAGDOLL.instantiate()
	vfx.watch(fighter, stage)
	fighter.name = "P%d" % (i + 1)
	if not spawn.is_finite():
		spawn = _spawn_point(i)
	fighter.position = to_local(spawn)
	fighter.facing = 1 if spawn.x < center else -1
	var rig := _outfit(i)
	# The tutorial opponent uses its own finish, as in SoloArena.
	if "match_fill" in rig:
		rig.match_fill = fighter_fill
		if _sun:
			rig.sun_direction = _sun.global_basis.z.normalized()
	fighter.add_child(rig)
	add_child(fighter)
	fighter.bind_visual_rig(rig)
	_stances[i] = ReadyStance.new(rig, fighter.facing)
	fighter.damaged_by.connect(_on_fighter_damaged.bind(i))
	fighters[i] = fighter
	fighter.reset_physics_interpolation()


# Middle of the fighters still standing, so a refill faces them. INF if none are.
func _others_x(i: int) -> float:
	var sum := 0.0
	var count := 0
	for k in fighters.size():
		if k != i and fighters[k].health > 0:
			sum += fighters[k].pelvis.global_position.x
			count += 1
	return sum / count if count else INF


# Prefer returning a fighter to an open mark away from the fight. Take the
# mark with the most room to the nearest fighter still standing, never one
# already promised to another seat. Its own mark counts only when every other
# one is crowded, and then the roomiest wins. CLEAR_ROOM is a tuned clearance.
func _open_mark(i: int) -> Vector3:
	var promised := []
	for seat in _respawn_marks:
		if seat != i:
			promised.append(_respawn_marks[seat])
	var own := _spawn_point(i)
	var most := -1.0 if own in promised else _room_at(own, i)
	var other := own
	var other_room := -1.0
	for k in 4:
		if k == i or not stage.has_node("SpawnP%d" % (k + 1)):
			continue
		var mark := _spawn_point(k)
		var room := _room_at(mark, i)
		if room > other_room and not mark in promised:
			other_room = room
			other = mark
	return other if other_room >= minf(most, CLEAR_ROOM) else own


func _room_at(mark: Vector3, i: int) -> float:
	var room := INF
	for other in fighters:
		if other != fighters[i] and other.health > 0:
			room = minf(room, mark.distance_to(other.pelvis.global_position))
	return room


# Return only the KO'd fighter. The other fighters, the loose props,
# the ball or fish, the hill holder and the clock continue.
func _respawn_seat(i: int) -> void:
	var old := fighters[i]
	if is_instance_valid(old.held_by):
		old.held_by._drop()
	# Nobody can keep a reference to the fighter that is about to be freed.
	for other in fighters:
		other._hit.erase(old)
		if other._landing_target == old:
			other._landing_target = null
	for prop in get_tree().get_nodes_in_group(&"weapon_props"):
		if prop._source == old:
			prop._source = null
		if prop._dropper == old:
			prop._dropper = null
	# Always the announced mark, even if a survivor has walked onto it since:
	# the shot is already there, and the refill has its shield.
	var mark: Vector3 = _respawn_marks[i] if i in _respawn_marks else _open_mark(i)
	_respawn_marks.erase(i)
	var look_x := _others_x(i)
	var gone := old.pelvis.global_position
	old.free()
	fighters[i] = null
	if gone.y > -Fighter.H:
		vfx.trigger(&"smoke", gone)
	_spawn_fighter(i, fighters.size(), mark + Vector3.UP * RESPAWN_DROP, look_x)
	camera.set_fighters(fighters)
	camera.arrived(i)
	_pending_inputs[i].clear()
	_held_modifiers[i].clear()
	_combo_counts[i] = 0
	_combo_timers[i] = 0.0
	_brains.erase(i)
	_intro_poses.erase(i)
	_bot_life += 1
	mode.respawn_seat(i)
	_update_player(i, 0.0)
	fighters[i].grant_spawn_shield()
	vfx.audio.play_event(&"respawn")


# KO to refill. Dodgeball: 1.33 to 1.43 s (J9AukvdDzvQ). Windmill Deathmatch:
# 182 frames. All else about 3 s (Ninja Hideout falls measure 3.003 s).
# Capture the Fish has no measurement and uses the same 3 s.
func _respawn_delay() -> int:
	var seconds := 3.0
	if mode_name == "Dodgeball":
		seconds = 84.0 / 60
	elif mode_name == "Deathmatch" and stage.name == &"Windmill":
		seconds = 182.0 / 60
	return roundi(seconds * Engine.physics_ticks_per_second)


func _step_respawns(ticks: int) -> void:
	for i in fighters.size():
		var fighter := fighters[i]
		if fighter.health > 0:
			_respawn_ticks[i] = 0
			if _respawn_marks.erase(i): # Something else already refilled this seat.
				camera.arrived(i)
		elif _respawn_ticks[i] == 0:
			# A ring-out or hazard KO can leave a live grip, carry or weapon.
			fighter.release_action()
			fighter.set_move(0.0)
			fighter.free_pose = false
			fighter._drop()
			fighter.knocked_down = true
			_respawn_ticks[i] = _respawn_delay()
		else:
			_respawn_ticks[i] = maxi(0, _respawn_ticks[i] - ticks)
			if _respawn_ticks[i] == 0:
				_respawn_seat(i)
			elif not i in _respawn_marks and _respawn_ticks[i] <= roundi(camera.EXPECT_SECONDS * Engine.physics_ticks_per_second):
				_respawn_marks[i] = _open_mark(i)
				camera.expect(i, _respawn_marks[i], RESPAWN_DROP)


func _update_player(i: int, dt: float) -> void:
	var fighter := fighters[i]
	_stances[i].apply(dt, fighter)
	_stances[i].clearance.apply(_stances[i]._pelvis.get_parent(), fighter, dt)
	hud.set_health(i + 1, fighter.health / 100.0)
	hud.set_chi(i + 1, fighter.chi + fighter.taunt_charge)
	hud.track_taunt(i + 1, fighter.action, fighter.frame, dt)
	_mark(i, fighter.bodies.Head.global_position + Vector3.UP * 0.55)


# Pointers, bars and badges belong to the picture, so they go through the lens
# that draws it. The introductions bring their own.
func _lens() -> Camera3D:
	var lens := get_viewport().get_camera_3d()
	return lens if lens else camera


func _mark(i: int, above: Vector3) -> void:
	hud.set_marker(i + 1, _lens().unproject_position(above))


# Follow the drawn pose. Physics ticks and pictures do not line up, and the
# winner hold moves the lens after the last tick.
func _process(_dt: float) -> void:
	for i in fighters.size():
		var head: Node3D = fighters[i].bodies.Head
		_mark(i, head.get_global_transform_interpolated().origin + Vector3.UP * 0.55)


func _on_fighter_damaged(source: Fighter, amount: int, victim_idx: int) -> void:
	if amount <= 0 or source == null or victim_idx < 0 or victim_idx >= fighters.size():
		return
	var victim := fighters[victim_idx]
	if source == victim:
		return
	var attacker_idx := fighters.find(source)
	if attacker_idx < 0 or attacker_idx >= _combo_counts.size():
		return
	_combo_counts[attacker_idx] += 1
	_combo_timers[attacker_idx] = COMBO_RESET_TIME
	if not hud.has_method("spawn_combo_badge") or hud.get("combo_marker") != null:
		return
	var anchor := victim.bodies.Head.global_position + Vector3.UP * 0.25
	var lens := _lens()
	if lens.is_position_behind(anchor):
		return
	var side := signf(victim.pelvis.global_position.x - source.pelvis.global_position.x)
	hud.spawn_combo_badge(_combo_counts[attacker_idx], lens.unproject_position(anchor), side * 30.0)


func _physics_process(dt: float) -> void:
	var hz := Engine.physics_ticks_per_second
	var ticks := roundi(dt * hz)
	if mode.winner >= 0:
		_reset_delay -= ticks
		if _winner_hold > 0:
			_winner_hold -= ticks
			if _winner_hold <= 0:
				_winner_hold = 0
				_reveal_winner()
		elif _rays:
			_follow_winner(dt)
		if _reset_delay <= 0:
			_finish()
		return
	if intro:
		# The clock, the modes and the CPUs wait. Players can only pose.
		intro.advance(dt)
		for i in fighters.size():
			if i not in bot_seats:
				_read_sticks(i)
			if fighters[i].free_pose:
				_stances[i].release()
				_intro_poses[i] = fighters[i].pelvis.global_position.x
			_update_player(i, dt)
		return
	sim_tick += ticks
	mode.tick(dt, _reset_delay > 0)
	hud.set_timer(mode.remaining)
	for i in _combo_timers.size():
		if _combo_timers[i] > 0.0:
			_combo_timers[i] = maxf(0.0, _combo_timers[i] - dt)
			if _combo_timers[i] == 0.0:
				_combo_counts[i] = 0
	for i in fighters.size():
		_update_player(i, dt)
		if _stances[i].released and not _still_posed(i):
			camera.hold_opening = false
		hud.set_score(i + 1, mode.score_for(i))
	if mode.winner >= 0:
		# Hold the final picture locally. The match controller keeps
		# ticking so it can release the winner without a global time change.
		_reset_delay = 3 * hz
		_winner_hold = roundi(CAMERA.WINNER_HOLD * hz)
		camera.hold_winner()
		# Only winners resume after the hold. Sever grips while both bodies
		# still have a Jolt space, including a throw queued at the buzzer.
		for fighter in fighters:
			if fighter.carrying:
				fighter._drop()
			fighter.holding_prop = false
		_pause.players = 0
		# Keep the last contact audible during the local picture freeze.
		vfx.audio.process_mode = Node.PROCESS_MODE_PAUSABLE
		for child in get_children():
			child.process_mode = Node.PROCESS_MODE_DISABLED
		return
	_step_respawns(ticks)
	if not _pickups:
		_pickups = Pickups.new(bot_seed)
	_pickups.tick(self, ticks)
	_bot_snapshot = {}
	for i in fighters.size():
		if fighters[i].health <= 0:
			continue
		if i in bot_seats:
			_spar(dt, i)
		else:
			_read_sticks(i)


## Everything about a seat's sticks that its fighter is told.
func _stick_state(i: int) -> Array:
	var axis := _aim(i)
	return [axis, pads.get_sweep(i), pads.running(i, axis.x), pads.keeps_running(i, axis.x),
			pads.posing(i, solo_keys), _holds_guard(i)]


func _runs(i: int, movement: float) -> bool:
	return pads.running(i, movement) or (fighters[i].runs_toward(movement) and pads.keeps_running(i, movement))


func _holds_guard(i: int) -> bool:
	return _guard_down[i] and pads.is_pressed(i, &"guard")


func _read_sticks(i: int) -> void:
	_sticks_read[i] = _stick_state(i)
	var axis := _aim(i)
	_pose_input(i, axis)
	if intro: # Players can only pose until "Go!".
		return
	if axis.length() > 0.05 or _right_stick(i, axis).length() > 0.05 or fighters[i].free_pose:
		_stances[i].release()
	var movement := _walk_split(i, axis.x)
	fighters[i].set_move(movement, _runs(i, movement))
	fighters[i].set_sticks(axis, _right_stick(i, axis), _holds_guard(i))
	fighters[i].set_aim(pads.get_aim(i))
	_swing_input(i)


# The right stick swings whatever the seat is holding.
func _swing_input(i: int) -> void:
	var fighter := fighters[i]
	if not is_instance_valid(fighter.held_prop):
		return
	var sweep := pads.get_sweep(i)
	# The staff follows the stick all the way round. Only the flexible
	# weapons wind up into a separate heavy whip.
	fighter.swing_prop(sweep, fighter.held_prop.kind != &"staff" and sweep.length() > Actions.SWEEP_HEAVY)


## Posing in the introduction ends the ready stance but does not start the
## fight, so the opening shot holds until the fighter acts or moves.
func _still_posed(i: int) -> bool:
	return i in _intro_poses and fighters[i].action == &"" and not fighters[i].in_hitstun() \
			and fighters[i].grounded and not fighters[i].held_by \
			and absf(fighters[i].pelvis.global_position.x - _intro_poses[i]) < .35


func _stop_input(seat: int) -> void:
	if seat < _pending_inputs.size(): # SoloArena uses immediate input.
		_pending_inputs[seat].clear()
		_held_modifiers[seat].clear()
	_guard_down[seat] = false
	var fighter := fighters[seat]
	fighter.release_action()
	fighter.free_pose = false
	fighter.set_move(0)


# A press that waits for the body or for the next tick must not come out after the pause menu.
func _forget_presses(_paused: bool) -> void:
	for seat in mini(_pause.players, fighters.size()):
		if seat not in bot_seats and is_instance_valid(fighters[seat]):
			fighters[seat].forget_press()
			if seat < _pending_inputs.size(): # SoloArena uses immediate input.
				var queue := _pending_inputs[seat]
				queue.assign(queue.filter(func(move: StringName): return move.begins_with("release_")))


# The pad router drops all held keys/buttons on window focus loss without
# emitting release events. Stop each human seat's active input so guard, grip,
# Meditation, or Lightning Ball cannot stay stuck held.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pause:
		for seat in mini(_pause.players, fighters.size()):
			if seat not in bot_seats and is_instance_valid(fighters[seat]):
				_stop_input(seat)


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
	vfx.audio.process_mode = Node.PROCESS_MODE_INHERIT
	vfx.clear()
	for player in mode.winners:
		# The leader can be lying beaten when time runs out; bring them back
		# for the winner shot.
		if fighters[player - 1].health <= 0:
			_respawn_seat(player - 1)
		var winner := fighters[player - 1]
		winner.process_mode = Node.PROCESS_MODE_INHERIT
		winner.celebrate()
		vfx._spawn(&"winner", winner.bodies.Torso.global_position)
	if mode.winner > 0:
		# The normal HUD blur makes the narrow winner lettering unreadable.
		hud.material = null
		_rays = ShaderMaterial.new()
		_rays.shader = preload("res://scripts/vfx/winner_rays.gdshader")
		_spotlight = MeshInstance3D.new()
		_spotlight.mesh = QuadMesh.new()
		_spotlight.mesh.size = Vector2(2, 2)
		_spotlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spotlight.material_override = _rays
		add_child(_spotlight)
		var key := OmniLight3D.new()
		key.light_color = Color("ffdeae")
		key.light_energy = 2.35
		key.omni_range = 3.4
		_spotlight.add_child(key)
		key.position = Vector3(.55, .48, 1.8)
		_follow_winner(0)
		camera.reset_physics_interpolation()
	hud.show_result(mode.winner)


func _follow_winner(dt: float) -> void:
	var bounds := AABB()
	for player in mode.winners:
		var i := player - 1
		var winner := fighters[i]
		# A round can end mid-jump. Let each teammate land independently.
		if winner.action == &"" and winner.grounded:
			winner.press(&"victory", Vector2.ZERO, true)
		if dt > 0:
			_update_player(i, dt)
		var focus := winner.pelvis.global_position
		focus.y = winner._ground_y + 1.085 if winner.grounded else focus.y + .34
		bounds = AABB(focus, Vector3.ZERO) if player == mode.winner else bounds.expand(focus)
	var center := bounds.get_center()
	var distance := 5.94
	if mode.winners.size() > 1:
		# Leave room for both outstretched arms, even across decks.
		var aperture := 2 * tan(deg_to_rad(camera.fov * .5))
		var aspect := get_viewport().get_visible_rect().size.aspect()
		distance = maxf(distance, (bounds.size.x + 2.1) / (aperture * aspect * .76))
		distance = maxf(distance, (bounds.size.y + 2.4) / (aperture * .86))
	# Hold the horizon through the weight transfers. Track only movement
	# outside the small central dead band, including an airborne finish.
	if dt > 0:
		var previous := camera.global_position.x + camera.h_offset
		center.x = clampf(previous, center.x - .065, center.x + .065)
	camera.global_rotation = Vector3.ZERO
	_spotlight.global_position = center + Vector3.FORWARD * .58
	camera.global_position = center + Vector3(-camera.h_offset, -camera.v_offset, distance)
	_rays.set_shader_parameter("phase", (2.5 - float(_reset_delay) / Engine.physics_ticks_per_second) * deg_to_rad(78))


# A gentle tilt leans or lowers a standing body. A firm one walks. Every other
# state (airborne, striking, carrying, struggling) keeps the whole axis.
func _walk_split(i: int, x: float) -> float:
	var fighter := fighters[i]
	# Track the tilt through every state, so a lean held across a punch or a
	# jump is still a lean afterwards.
	var walk := 0.0 if fighter.free_pose else Actions.walk_axis(x, _walking[i])
	_walking[i] = walk != 0.0
	return walk if fighter.free_pose or fighter.takes_posture() else x


# Without a second stick, WASD alone moves both arms as a mirrored pair.
func _right_stick(i: int, left: Vector2) -> Vector2:
	var right := pads.get_sweep(i)
	if right.is_zero_approx() and not is_instance_valid(fighters[i].carrying) and pads.keyboard_posing(i, solo_keys):
		return Vector2(-left.x, left.y)
	return right


func _pose_input(i: int, axis: Vector2) -> void:
	var fighter := fighters[i]
	var other := _right_stick(i, axis)
	fighter.free_pose = pads.posing(i, solo_keys) and fighter.action == &"" and not fighter.carrying \
			and not fighter.held_by and (axis.length() > .2 or other.length() > .2)
	if fighter.free_pose:
		fighter.pose_sticks = Vector2(90 + rad_to_deg(axis.angle()), -90 - rad_to_deg(other.angle()))


func _difficulty(i: int) -> int:
	return clampi(bot_difficulty[i], 0, 4) if i < bot_difficulty.size() else 1


func _spar(dt: float, i := 1) -> void:
	# SoloArena replaces the second fighter between Survival waves.
	if not mode and _bot_delay > 0:
		_bot_ticks = maxi(0, _bot_ticks - roundi(dt * Engine.physics_ticks_per_second))
		if _brains.erase(i):
			_bot_life += 1
		return
	var level := _difficulty(i)
	if not _brains.has(i) or _brains[i].difficulty != level:
		_brains[i] = Brain.new(bot_seed + 65537 * _bot_life, level, i, fighters[i].team)
		if mode:
			_brains[i].mode_input = mode.handle_input
	var brain: Brain = _brains[i]
	if brain.due(dt) and (not mode or _bot_snapshot.is_empty()):
		if not _bot_world:
			_bot_world = World.new(stage)
		# Solo challenges run without a mode; keep the typed team list.
		var teams: Array[int] = []
		if mode:
			teams = mode.teams
		_bot_snapshot = _bot_world.snapshot(self, teams, sim_tick)
	if brain.think(dt, fighters[i], _bot_snapshot) and brain.state != &"Observe":
		_stances[i].release()


func _aim(i: int) -> Vector2:
	return pads.get_move(i)


func _unhandled_input(event: InputEvent) -> void:
	var move := pads.event_action(event)
	var i := pads.event_seat(event)
	if i < 0 or i >= fighters.size() or move == &"":
		return
	if roster_locked and i in bot_seats and event is not InputEventKey:
		get_viewport().set_input_as_handled()
		return
	if event.is_pressed() and move == &"pause":
		get_viewport().set_input_as_handled()
		if event is InputEventKey or mode.winner >= 0:
			_finish()
		else:
			_pause.pause()
		return
	if intro:
		# A guard button that is still down at "Go!" guards from then on.
		if move == &"guard":
			_guard_down[i] = event.is_pressed() and pads.combat_action(event, move) == move
		return
	# No new moves while a KO resolves, but letting go still ends a hold.
	if _reset_delay > 0 and (event.is_pressed() or mode.winner >= 0):
		return
	if event is InputEventKey and event.is_pressed() and move == &"bot_toggle":
		_queue_input(1, &"toggle_bot")
		get_viewport().set_input_as_handled()
		return
	if move not in Actions.COMBAT:
		return
	# Resolve R3 chords on press. Releasing the modifier first must not
	# change the hold, or let an ordinary L1 release cancel keyboard Z.
	var buttons := _held_modifiers[i]
	if event.is_pressed():
		# W and Up raise the arms while a pose key is down. Decide on the key
		# edge: a short tap is already up again when the queue drains.
		if event is InputEventKey and move == &"jump" and pads.keyboard_posing(i):
			get_viewport().set_input_as_handled()
			return
		var resolved := pads.combat_action(event, move)
		if resolved != move and resolved in Actions.HELD:
			buttons[move] = resolved
		_queue_input(i, resolved)
	else:
		var held := move
		if event is InputEventJoypadButton and buttons.has(move):
			held = buttons[move]
			buttons.erase(move)
		if held in Actions.HELD and not pads.is_pressed(i, held) and held not in buttons.values():
			_queue_input(i, StringName("release_" + held))
	get_viewport().set_input_as_handled()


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
	if mode.winner >= 0:
		return
	# The sticks were read when the last tick ended. One that has moved since then
	# acts on this tick, like a button. Otherwise it would trail its buttons by one.
	for i in fighters.size():
		if i in bot_seats or fighters[i].health <= 0:
			continue
		if _sticks_read[i] != _stick_state(i):
			_read_sticks(i)
		# A grab that waited for the body can now take the ball or the fish.
		if fighters[i].waiting() == &"grab" and mode.handle_input(i, &"grab", _aim(i)):
			_stances[i].release()
			fighters[i].forget_press()


func _drain_input() -> void:
	for i in fighters.size():
		var fighter := fighters[i]
		var queue := _pending_inputs[i]
		if queue.is_empty():
			continue
		var aim := _aim(i)
		if aim.is_zero_approx():
			aim = pads.get_sweep(i)
		for move: StringName in queue:
			if move == &"toggle_bot":
				if roster_locked:
					continue
				bot_enabled = not bot_enabled
				_walking[i] = false
				_guard_down[i] = false
				_prefer_human_seats()
				fighter.free_pose = false
				fighter.release_action()
			elif i in bot_seats:
				continue
			elif move.begins_with("release_"):
				var held := StringName(move.trim_prefix("release_"))
				if held == &"guard":
					_guard_down[i] = false
				fighter.release_action(held)
			else:
				if move == &"guard":
					_guard_down[i] = true
				if fighter.health > 0:
					_press(i, move, aim)
		queue.clear()


func _press(i: int, move: StringName, aim: Vector2) -> void:
	var fighter := fighters[i]
	var heavy := move == &"pad_punch" or move == &"pad_kick"
	if heavy:
		move = &"punch" if move == &"pad_punch" else &"kick"
	# Light attacks swing the weapon, heavy attacks throw it. Grab drops.
	if fighter.has_melee_weapon():
		if move in [&"heavy_punch", &"heavy_kick"] or heavy:
			move = &"throw"
		elif move in RISING_ATTACKS:
			_stances[i].release()
			fighter.swing_prop(aim if aim != Vector2.ZERO else Vector2.UP, true)
			return
	# Punch must still throw a held fighter, weapon or mode objective upward.
	if (heavy or aim.y > Actions.THRESHOLDS.y) and not (fighter.carrying or fighter.held_prop or fighter.holding_prop):
		move = RISING_ATTACKS.get(move, move)
	if mode.handle_input(i, move, aim):
		_stances[i].release()
	else:
		fighter.press(move, aim, move in Actions.HELD, Actions.PRESS_MEMORY)


func _finish() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
	else:
		finished.emit()
