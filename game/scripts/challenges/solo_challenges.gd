extends Node3D
## Menu row numbers match ui_hud.md §6. Timers and cutoffs follow the later
## capture audit research/09b §2.6 (Survival Plastic still guide-only).

signal finished
signal scored(points: int, medal: int)
signal challenge_completed(mode: int, points: int, medal: int)

enum Mode { TUTORIAL, SURVIVAL, SHARPSHOOTER, FISH, ACROBATICS, HILL, FIREFLY, CLEANING, JUGGLING }
enum Medal { NONE, BRONZE, SILVER, GOLD, PLASTIC }
const DURATIONS := {Mode.SURVIVAL: 600, Mode.SHARPSHOOTER: 180, Mode.FISH: 300, Mode.ACROBATICS: 150,
	Mode.HILL: 300, Mode.FIREFLY: 120, Mode.CLEANING: 480, Mode.JUGGLING: 180}
const CUTS := {
	Mode.SURVIVAL: [1500, 5000, 12500, 20000],
	Mode.SHARPSHOOTER: [5000, 15000, 30000, 40000],
	Mode.FISH: [3000, 6000, 10500, 13500],
	Mode.ACROBATICS: [500, 3500, 15000, 35000],
	Mode.HILL: [3500, 6500, 9500, 12000],
	Mode.FIREFLY: [2000, 10000, 26000, 39000],
	Mode.CLEANING: [1300, 2100, 4000, 8000],
	Mode.JUGGLING: [600, 2000, 15000, 50000]
}
const STAGES := {Mode.SURVIVAL: "city_park", Mode.SHARPSHOOTER: "staring_forest",
	Mode.FISH: "whale_restaurant", Mode.ACROBATICS: "ninja_hideout", Mode.HILL: "lion_temple",
	Mode.FIREFLY: "village", Mode.CLEANING: "ninja_hideout", Mode.JUGGLING: "village"}
const DRILLS := {
	Mode.FISH: preload("res://scripts/challenges/drills/fish_drill.gd"),
	Mode.HILL: preload("res://scripts/challenges/drills/hill_drill.gd"),
	Mode.FIREFLY: preload("res://scripts/challenges/drills/firefly_drill.gd"),
	Mode.CLEANING: preload("res://scripts/challenges/drills/cleaning_drill.gd"),
	Mode.JUGGLING: preload("res://scripts/challenges/drills/juggling_drill.gd"),
}
const Drill := preload("res://scripts/challenges/drills/solo_drill.gd")
const Progress := preload("res://scripts/challenges/solo_progress.gd")
const Brief := preload("res://scripts/challenges/solo_brief.gd")
const ARENA := preload("res://scenes/challenges/solo_arena.tscn")
const TUTORIAL := preload("res://scenes/challenges/solo_tutorial.tscn")
const Targets := preload("res://scripts/challenges/solo_targets.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
# M 316–324 s, opening score 0 -> 100 -> 250 -> 450 -> 660 -> 890 ...
const OPENING_POINTS := [100, 150, 200, 210, 230, 250, 270, 290, 320]
const ARC := [Vector2(0, 10.2), Vector2(-2.05, 9.35), Vector2(2.05, 9.35),
	Vector2(-4.1, 7.65), Vector2(4.1, 7.65)]
const REPEAT_DELAY := 0.45
const REPEAT_INTERVAL := 0.11

@export_enum("Menu:-1", "Tutorial:0", "Survival:1", "Sharpshooter:2",
	"Capture the Fish:3", "Acrobatics:4", "King of the Hill:5", "Way of the Firefly:6",
	"Cleaning Up:7", "Kung Fu Juggling:8") var start_mode := -1
@export var save_path := Progress.SAVE_PATH
const Router := preload("res://scripts/input/pad_router.gd")
@onready var pads: Router = get_node("/root/Pads")
@onready var menu := $Overlay/Menu
var arena
var tutorial
var targets: Targets
var drill: Drill
var mode := -1
var active := false
## The objective card is up and the challenge has not started.
var briefing := false
var platforms := 0
var score := 0
var combo := 0
var medal := Medal.NONE
var seconds_left := 0.0
var defeats := 0
var longest_combo := 0
var _enemy_health := 100
var _respawn := 0.0
var _last_platform: Node
# Acrobatics target lip in world space; re-projected every frame because the
# challenge lens tracks the player. The marker keeps the target in frame.
var _lip_world := PackedVector3Array()
var _deck_marker: Marker3D
var _shot: Node3D
var _velocity := Vector3.ZERO
var _throwing := false
var _hits := [0, 0, 0]
var _lightning_hits := 0
var _firefly_hits := 0
var _first_wave := true
var _combo_time := 0.0
## The seat that drives the menu. Player 2 can host with seat 0 empty.
var owner_seat := 0
var _owner_device := -1
var _hold_dir := 0
var _hold_owner := -2
var _hold_stick := false
var _hold_timer := 0.0


static func medal_for(row: int, points: int) -> Medal:
	if CUTS.has(row):
		for i in range(3, -1, -1):
			if points >= CUTS[row][i]:
				return (i + 1) as Medal
	return Medal.NONE


func _ready() -> void:
	menu.menu = true
	var saved := Progress.read(save_path)
	menu.records = saved.records
	menu.awards = saved.awards
	menu.statistics = saved.statistics
	_sync_owner()
	pads.seat_disconnected.connect(_on_seat_disconnected)
	if start_mode >= 0:
		if _owner_device >= 0:
			menu.lend_seat(owner_seat)
		start_challenge(start_mode)


func _on_seat_disconnected(seat: int) -> void:
	if seat in [0, owner_seat] and pads.seat_device(seat) < 0:
		_owner_device = -1
		menu.owner_device = -1
		_clear_hold()


func _sync_owner() -> void:
	_owner_device = pads.seat_device(owner_seat)
	menu.owner_device = _owner_device


func _clear_hold() -> void:
	_hold_dir = 0
	_hold_owner = -2
	_hold_timer = 0.0


func _step_menu(delta: int) -> void:
	VoiceBank.cue(&"menu.cursor")
	menu.selection = posmod(menu.selection + delta, menu.ROWS.size())


## Rows also pass through here on their way in. They keep a borrowed seat.
func show_menu(leaving := true) -> void:
	active = false
	briefing = false
	mode = -1
	_clear_hold()
	if leaving:
		menu.return_seat()
	_sync_owner()
	for scene in [arena, tutorial]:
		if is_instance_valid(scene):
			remove_child(scene)
			scene.queue_free()
	arena = null
	tutorial = null
	drill = null
	menu.show()


## S 681-708 s: picking a row shows its host and objective card. Ok starts it.
func brief_challenge(row: int) -> void:
	if not Brief.CARDS.has(row):
		start_challenge(row)
		return
	show_menu(false)
	mode = row
	menu.selection = row
	menu.hide()
	briefing = true
	arena = ARENA.instantiate()
	add_child(arena)
	arena.setup(STAGES[row])
	arena.pause_exit.connect(show_menu)
	arena.hud.brief = row
	Brief.stage(arena, row)


func start_challenge(row: int) -> void:
	if row not in Mode.values():
		return
	show_menu(false)
	mode = row
	menu.selection = row
	menu.hide()
	score = 0
	combo = 0
	longest_combo = 0
	defeats = 0
	platforms = 0
	medal = Medal.NONE
	_respawn = 0
	_combo_time = 0
	_last_platform = null
	_throwing = false
	_shot = null
	_hits.fill(0)
	_lightning_hits = 0
	_firefly_hits = 0
	_first_wave = true
	_lip_world.clear()
	seconds_left = DURATIONS.get(row, 0)
	if row == Mode.TUTORIAL:
		tutorial = TUTORIAL.instantiate()
		tutorial.completed.connect(_tutorial_completed)
		tutorial.finished.connect(show_menu)
		add_child(tutorial)
		return
	arena = ARENA.instantiate()
	add_child(arena)
	if row == Mode.CLEANING:
		arena.start_at = Vector3(1.2, .12, 0) # C 0 s: on the low bridge, under the first opponent
	# Sharpshooter keeps the fixed wide shot that holds the whole target arc.
	arena.setup(STAGES[row], false, row != Mode.SHARPSHOOTER)
	arena.pause_exit.connect(show_menu)
	arena.hud.set_timer(seconds_left)
	arena.hud.thresholds = CUTS[row]
	arena.hud.launch_strip = row == Mode.FISH
	arena.hud.previous_best = menu.records.get(row, 0)
	match row:
		Mode.SURVIVAL:
			_spawn_enemy()
			arena.player.combat_cue.connect(_count_power)
		Mode.SHARPSHOOTER:
			targets = Targets.new()
			arena.add_child(targets)
			targets.radius = .85
			arena.vfx.audio.play_event(&"target_spawn")
			for point: Vector2 in ARC:
				targets.place(Vector3(point.x, point.y, 0))
		Mode.ACROBATICS:
			if arena.stage.name == &"Glade":
				arena.camera.global_position = Vector3(0, 3.4, 13.3)
			_highlight_deck()
	if DRILLS.has(row):
		drill = DRILLS[row].new()
		drill.solo = self
		drill.arena = arena
		arena.add_child(drill)
		drill.begin()
	active = true


func _tutorial_completed() -> void:
	menu.awards[Mode.TUTORIAL] = Medal.PLASTIC
	_save()


func _save() -> void:
	Progress.write(save_path, menu.records, menu.awards, menu.statistics)


func _award(points: int) -> void:
	if not active:
		return
	score += points
	var previous_medal := medal
	medal = medal_for(mode, score)
	if medal > previous_medal:
		get_node("/root/Voices").award(medal)
		arena.hud.announce(mode, medal, previous_medal == Medal.NONE and mode < Mode.JUGGLING
				and not Progress.unlocked(mode + 1, menu.awards))
	longest_combo = maxi(longest_combo, combo)
	_combo_time = .65
	arena.hud.set_score(1, score)
	arena.hud.medal = medal
	scored.emit(score, medal)


func _end() -> void:
	active = false
	var run: Dictionary = drill.statistics() if drill else {}
	match mode:
		Mode.SURVIVAL:
			run = {"Enemies Defeated": defeats,
				"Lightning Ball Hits": _lightning_hits, "Firefly Hits": _firefly_hits}
		Mode.SHARPSHOOTER:
			run = {"Large Targets": _hits[0], "Medium Targets": _hits[1],
				"Small Targets": _hits[2], "Longest Combo": longest_combo}
		Mode.ACROBATICS:
			run = {"Platforms Grabbed": platforms, "Longest Combo": longest_combo}
	arena.hud.run_statistics = run
	arena.hud.unlocked_next = medal > Medal.NONE and mode < Mode.JUGGLING \
			and not Progress.unlocked(mode + 1, menu.awards)
	if score >= menu.records.get(mode, 0):
		menu.records[mode] = score
		menu.statistics[mode] = run
	menu.awards[mode] = maxi(medal, menu.awards.get(mode, 0))
	_save()
	arena.hud.results = true
	arena.hud.combo = 0
	arena.set_frozen(true)
	get_node("/root/Voices").results(medal)
	challenge_completed.emit(mode, score, medal)


func _physics_process(dt: float) -> void:
	if menu.visible and _hold_dir != 0:
		_hold_timer -= dt
		while _hold_timer <= 0.0:
			_step_menu(_hold_dir)
			_hold_timer += REPEAT_INTERVAL
	if briefing:
		arena.pose(dt)
	if not active:
		return
	seconds_left = maxf(0, seconds_left - dt)
	if seconds_left < .000001:
		seconds_left = 0
	arena.hud.set_timer(seconds_left)
	if seconds_left == 0 or (arena.player.health <= 0 and not (drill and drill.player_defeated())):
		_end()
		return
	arena.tick()
	if not _keep_in_bounds():
		_end()
		return
	match mode:
		Mode.SURVIVAL: _survival(dt)
		Mode.SHARPSHOOTER: _sharpshooter(dt)
		Mode.ACROBATICS: _acrobatics()
		_: drill.tick(dt)
	if not active:
		return
	_combo_time = maxf(0, _combo_time - dt)
	arena.hud.combo = combo if _combo_time > 0 else 0


## No challenge may leave a fighter dropping below the world until the clock runs
## out. An opponent lost over an edge counts as beaten, as in the party modes.
func _keep_in_bounds() -> bool:
	for seat in range(arena.fighters.size() - 1, -1, -1):
		var fighter: Fighter = arena.fighters[seat]
		if fighter.pelvis.global_position.y > arena.fall_line:
			continue
		if seat == 0:
			return drill != null and drill.fell_out(0)
		if fighter.health > 0:
			fighter.audio_cue.emit(&"ring_out", fighter.pelvis.global_position)
			fighter.health = 0
			if drill:
				drill.fell_out(seat)
	return true


func _count_power(cue: StringName, _point: Vector3) -> void:
	if arena.fighters[1].health >= _enemy_health:
		return
	if cue == &"firefly_burst":
		_firefly_hits += 1
	if cue == &"lightning_explosion":
		_lightning_hits += 1


func _spawn_enemy() -> void:
	arena.replace_enemy()
	_enemy_health = arena.fighters[1].health
	arena.hud.enemy_health = 1.0


func _survival(dt: float) -> void:
	if _respawn > 0:
		_respawn = maxf(0, _respawn - dt)
		if _respawn == 0:
			_spawn_enemy()
		return
	var enemy: Fighter = arena.fighters[1]
	arena.hud.enemy_health = enemy.health * .01
	if enemy.health < _enemy_health:
		# S 457–459 s, 30 -> 184 on the first KO. Estimate scaling for
		# later waves, whose individual KO bonuses are not isolated.
		var points := _enemy_health - enemy.health
		_enemy_health = enemy.health
		if enemy.health == 0:
			points += 150 + 50 * defeats
			defeats += 1
			_respawn = 1.5
		_award(points)
	if enemy.health > 0:
		arena._spar(dt)


func _sharpshooter(dt: float) -> void:
	var player: Fighter = arena.player
	if _throwing and player.action == &"punch" and player.frame >= 7:
		_throwing = false
		_shot = Targets.prop("shuriken")
		arena.add_child(_shot)
		_shot.global_position = player._tip()
		_velocity = player._direction * 32
		arena.vfx.audio.play_event(&"star_throw", {position = _shot.global_position})
	if _shot:
		var start := _shot.global_position
		_shot.global_position += _velocity * dt
		_shot.rotate_z(22 * dt)
		var hit := targets.strike(start, _shot.global_position, .15)
		if hit or absf(_shot.position.x) > 12 or _shot.position.y < 0 or _shot.position.y > 13:
			_shot.queue_free()
			_shot = null
			if hit:
				combo += 1
				arena.vfx.audio.play_event(&"star_hit", {position = start})
				arena.vfx.audio.play_event(&"combo_ping", {position = start, step = combo})
				if combo % 4 == 0:
					VoiceBank.cue(&"crowd.target", {owner = arena, gain_db = -6})
				var size_index := roundi((.85 - targets.hit_radius) / .17)
				_hits[size_index] += 1
				_award(OPENING_POINTS[mini(combo, OPENING_POINTS.size()) - 1] + size_index * 50)
				if _first_wave and targets.discs.size() == 1:
					_first_wave = false
			else:
				VoiceBank.cue(&"score.return", {owner = arena, gain_db = -6})
				combo = 0
	if not _first_wave and targets.discs.size() < 2:
		# M 320–330 s switches to scattered targets. Later size changes
		# and size bonuses are estimates, split over three minutes.
		var size_index := clampi(floori((180 - seconds_left) / 60), 0, 2)
		targets.radius = .85 - .17 * size_index
		for attempt in 12:
			var at := Vector3(randf_range(-7, 7), randf_range(2.1, 10.4), 0)
			if at.distance_to(player.pelvis.global_position) > 2 and at.distance_to(targets.discs[0].position) > 2:
				targets.place(at)
				arena.vfx.audio.play_event(&"target_spawn", {position = at})
				break


# A 0–5.5 s. Project the next platform lip from the actual collision strip.
func _highlight_deck() -> void:
	var deck_name := "UpperRight"
	if arena.stage.name == &"Glade":
		deck_name = "LowerDeck" if _last_platform == arena.stage.get_node("UpperDeck") else "UpperDeck"
	elif _last_platform and _last_platform.name in [&"UpperRight", &"LowerRight"]:
		deck_name = "UpperLeft"
	var deck: StaticBody3D = arena.stage.get_node(deck_name)
	var shape: CollisionShape3D = deck.get_child(0)
	var vertices: PackedVector3Array = shape.shape.get_faces()
	var a := shape.to_global(vertices[0])
	var b := shape.to_global(vertices[-1])
	a.z = 0
	b.z = 0
	_lip_world = PackedVector3Array([a, b])
	if arena.camera.has_method("set_fighters"):
		# A restart leaves the old marker with the arena it was made for.
		if not is_instance_valid(_deck_marker) or _deck_marker.get_parent() != arena:
			_deck_marker = Marker3D.new()
			arena.add_child(_deck_marker)
		_deck_marker.global_position = (a + b) * .5
		arena.camera.objectives.assign([_deck_marker])
	_project_lip()


func _project_lip() -> void:
	if _lip_world.size() == 2 and is_instance_valid(arena):
		arena.hud.lip = PackedVector2Array([arena.camera.unproject_position(_lip_world[0]),
				arena.camera.unproject_position(_lip_world[1])])


func _process(_dt: float) -> void:
	if active and mode == Mode.ACROBATICS:
		_project_lip()


func _acrobatics() -> void:
	var player: Fighter = arena.player
	if player.pelvis.global_position.y < -3:
		_end()
		return
	if player.grounded:
		combo = 0
		_last_platform = null
	if not is_instance_valid(player.grip):
		return
	var platform := player.grip.get_node_or_null(player.grip.node_b)
	if platform and platform != _last_platform:
		_last_platform = platform
		_highlight_deck()
		combo += 1
		platforms += 1
		player.chi += 1
		arena.vfx.audio.play_event(&"acrobatics_pad", {position = player.pelvis.global_position})
		# A 1–4 s: 50, then 125. Late streaks advance by 1,000 (09b).
		_award(mini(1000, 25 * (1 + combo)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or tutorial:
		return
	if menu.visible:
		_menu_input(event)
		return
	if arena.hud.results or briefing:
		_card_input(event)
		return
	var move: StringName = arena.command(event)
	if move.is_empty():
		return
	get_viewport().set_input_as_handled()
	if move == &"back":
		if event.is_pressed():
			VoiceBank.cue(&"menu.back")
			show_menu()
		return
	if not active:
		return
	if mode == Mode.SHARPSHOOTER:
		if move == &"punch" and event.is_pressed() and not _shot and arena.player.action == &"":
			_throwing = true
			arena.control(move, true)
		elif move == &"jump":
			arena.control(move, event.is_pressed())
		return
	if mode == Mode.ACROBATICS and arena.player.grip and move == &"kick" and event.is_pressed():
		# T 200–215 s. Pump through the feet while the pinned hand stays put.
		var axis: float = arena._aim(0).x
		var side: float = signf(axis) if absf(axis) > .1 else arena.player.facing
		for shin in [arena.player.bodies.ShinL, arena.player.bodies.ShinR]:
			shin.apply_central_impulse(Vector3(side * 4, 1, 0) * shin.mass)
		return
	if drill and drill.control(move, event.is_pressed()):
		return
	if move not in [&"ok", &"review"]:
		arena.control(move, event.is_pressed())


## S 532-541 and 628-641 s: Results, Statistics, then Retry or Quit to Menu.
func _card_input(event: InputEvent) -> void:
	if event is not InputEventKey and pads.event_seat(event) != 0:
		return
	var action := pads.ui_action(event, pads.swap_confirm_back, true)
	if action == &"" and event is InputEventKey and event.is_pressed() and Router.Actions.key(event) == KEY_SPACE:
		action = &"ui_accept"
	if action not in [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down"]:
		return
	get_viewport().set_input_as_handled()
	var hud = arena.hud
	if briefing:
		if action == &"ui_accept":
			VoiceBank.cue(&"challenge.page")
			start_challenge(mode)
		elif action == &"ui_cancel":
			VoiceBank.cue(&"menu.back")
			show_menu()
		return
	if action in [&"ui_up", &"ui_down"]:
		if hud.page == hud.Page.AGAIN:
			VoiceBank.cue(&"menu.cursor")
			hud.quit = not hud.quit
	elif action == &"ui_cancel":
		VoiceBank.cue(&"menu.back")
		hud.page = maxi(hud.Page.RESULTS, hud.page - 1)
	elif hud.page != hud.Page.AGAIN:
		VoiceBank.cue(&"post.stats")
		hud.page += 1
	elif hud.quit:
		VoiceBank.cue(&"post.stats")
		show_menu()
	else:
		VoiceBank.cue(&"challenge.page")
		start_challenge(mode)
	if is_instance_valid(hud):
		hud.queue_redraw()


func _menu_input(event: InputEvent) -> void:
	var is_joy := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if is_joy:
		if _owner_device >= 0 and event.device != _owner_device:
			return
	if event is InputEventKey and not event.is_pressed():
		if _hold_owner == -1:
			var key := Router.Actions.key(event)
			if key in [KEY_UP, KEY_DOWN, KEY_W, KEY_S]:
				_clear_hold()
		return
	if event is InputEventJoypadButton and not event.is_pressed():
		if _hold_owner == event.device and not _hold_stick and pads.event_action(event) in [&"move_up", &"move_down"]:
			_clear_hold()
		return
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y and absf(event.axis_value) < Router.Actions.MENU_RELEASE:
		if _hold_owner == event.device and _hold_stick:
			_clear_hold()
		return
	var action := pads.ui_action(event, pads.swap_confirm_back, true)
	if action == &"":
		return
	if is_joy and _owner_device < 0:
		_owner_device = event.device
		if pads.event_seat(event) >= 0:
			owner_seat = pads.event_seat(event)
		menu.owner_device = _owner_device
	if action in [&"ui_up", &"ui_down"]:
		var delta := -1 if action == &"ui_up" else 1
		_step_menu(delta)
		_hold_dir = delta
		_hold_owner = -1 if event is InputEventKey else event.device
		_hold_stick = event is InputEventJoypadMotion
		_hold_timer = REPEAT_DELAY
	elif action == &"ui_accept":
		_clear_hold()
		if Progress.unlocked(menu.selection, menu.awards):
			VoiceBank.cue(&"challenge.page")
			if is_joy:
				menu.lend_seat(pads.event_seat(event))
			brief_challenge(menu.selection)
		else:
			VoiceBank.cue(&"menu.back")
	elif action == &"ui_cancel":
		_clear_hold()
		VoiceBank.cue(&"menu.back")
		if get_tree().current_scene == self:
			get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		else:
			finished.emit()
	else:
		return
	get_viewport().set_input_as_handled()
