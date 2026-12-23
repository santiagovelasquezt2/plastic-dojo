extends Node
## Audio-only observations of existing signals and movement. Never consume
## gameplay randomness, modify contact monitoring, or write to body state.
const Bank := preload("res://scripts/audio/audio_bank.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Prop := preload("res://scripts/props/weapon_prop.gd")
const LIFT := {&"staff": &"staff_lift", &"gold_pot": &"gold_pickup", &"fish": &"fish_pickup",
		&"nunchaku": &"nunchaku_fold", &"shuriken": &"staff_lift"}
const THROW := {&"staff": &"staff_throw", &"shuriken": &"star_throw",
		&"nunchaku": &"whip_snap", &"fish": &"throw_release"}
const CONTACT := {&"staff": &"staff_body", &"shuriken": &"star_hit", &"fish": &"fish_land",
		&"nunchaku": &"whip_snap", &"crate": &"torso_contact", &"barrel": &"torso_contact"}
var bank: Bank
var stage: StringName
var actors := {}
var impacts := {}
var loose_fish := {}
var _ko_tick := -1
var _ko_point := Vector3.ZERO


func _ready() -> void:
	bank = get_node("../AudioBank")
	process_physics_priority = 4
	get_tree().node_added.connect(_listen)
	for prop in get_tree().get_nodes_in_group(&"weapon_props"):
		_listen(prop)


func watch(f: Fighter, level: Node3D) -> void:
	stage = level.name
	actors[f] = {step = -1, step_at = -1000, combo = 0, hanging = false, pumping = false, load = false,
			down = false, jumping = false, slam = 0, velocities = {}, dash = -1000}
	f.tree_exiting.connect(_forget.bind(f), CONNECT_ONE_SHOT)
	f.damaged_by.connect(_hazard.bind(f))
	f.audio_cue.connect(_direct.bind(f))


func _forget(f: Fighter) -> void:
	bank.stop(actors[f].slam)
	actors.erase(f)


func _direct(kind: StringName, point: Vector3, f: Fighter) -> void:
	var ctx := {source = f.get_instance_id(), position = point}
	bank.play_event(kind, ctx)
	if kind == &"throw_release":
		bank.play_throw_air(ctx)


func _hazard(source: Fighter, damage: int, f: Fighter) -> void:
	if source == f and f.health > 0:
		var point := f.pelvis.global_position
		var ctx := {source = f.get_instance_id(), position = point, intensity = damage / 15.0}
		bank.play_event(&"torso_contact", ctx)
		if stage == &"Windmill":
			bank.play_event(&"windmill_overlap", ctx)
		elif stage == &"LionTemple":
			bank.play_event(&"lion_pendulum", ctx)


func cue(kind: StringName, point: Vector3, f: Fighter = null) -> void:
	var ctx := {position = point, source = f.get_instance_id() if f else 0}
	match kind:
		&"punch", &"kick":
			if _finishing_hit(point):
				return
			var event := &"punch_light" if kind == &"punch" else &"kick_body"
			if f:
				var victim := f._hit.back() as Fighter if not f._hit.is_empty() else null
				if f.action.begins_with("heavy") or f._combo_step == f._links().size()-1:
					event = &"kick_launch" if kind == &"kick" else &"punch_rise"
				elif f._combo_step > 0:
					event = &"combo_follow"
				elif f._air_take >= 0:
					event = &"aerial_strike"
				if victim:
					var relative := f._limb().linear_velocity - victim.pelvis.linear_velocity
					ctx.intensity = clampf(relative.length() / 9.0, .5, 1)
					if f._combo_step > 0 and not victim.grounded and victim.pelvis.global_position.y > victim._ground_y + 1.25:
						event = &"juggle_hit"
					elif point.y < victim.pelvis.global_position.y - .2:
						event = &"low_contact"
					elif event == &"punch_light" and point.y >= victim.bodies.Head.global_position.y - .1:
						event = &"head_contact"
			_foley(kind, event, ctx)
			bank.play_event(event, ctx)
		&"hit":
			# A held slam has no separate damage signal. Generic prop flashes
			# and the second frame of a wall hit already have a contact sound.
			if f and f.carrying and f._swing_hit:
				ctx.intensity = absf(f.carrying.pelvis.linear_velocity.y) / 7
				bank.play_event(&"land_hard", ctx)
		&"whoosh":
			if not f or (not f.held_prop and f.action != &"throw"):
				_swing(f, ctx)
		&"block", &"parry":
			ctx.gain_db = 5
			bank.play_event(&"ball_deflect", ctx)
		&"grab":
			if f and f.holding_prop:
				var mode: Variant = f.get_parent().get("mode_name")
				bank.play_event(&"fish_pickup" if mode == "Capture the Fish" else &"fighter_grab", ctx)
			elif not f or not f.held_prop:
				bank.play_event(&"fighter_grab", ctx)
		&"wall_slam":
			if f:
				ctx.intensity = absf(f._velocity().x) / 12
				if f.health == 0:
					return
			bank.play_event(&"wall_slam", ctx)
		&"dust":
			var speed := maxf(0, -f.pelvis.linear_velocity.y) if f else 3.0
			ctx.intensity = speed / 9
			var land := &"land_hard" if speed > 6 else &"land_soft"
			if f and f._on_deck:
				land = &"land_plank"
			bank.play_event(land, ctx)
		&"recovery_ring":
			bank.play_event(kind, ctx)
		&"chi_pulse":
			bank.play_event(&"meditate_pulse" if f and f.action == &"meditate" else &"statue_pickup", ctx)
		&"chi_charge":
			if f and actors.has(f):
				actors[f].slam = bank.play_event(&"slam_charge", ctx)
		&"slam":
			bank.play_event(&"slam_crack", ctx)
			bank.play_event(&"slam_boom", ctx)
		&"firefly_burst":
			ctx.gain_db = -5 if _finishing_hit(point) else 0
			bank.play_event(&"firefly_contact", ctx)
		&"lightning_explosion":
			ctx.gain_db = -5 if _finishing_hit(point) else 0
			bank.play_event(&"lightning_zap", ctx)
			bank.play_event(&"lightning_bass", ctx)
		&"ko":
			_ko_tick = Engine.get_physics_frames()
			_ko_point = point
			if f and f.get_parent().get("mode_name") == "Dodgeball":
				bank.play_event(&"ball_ko", ctx)
			elif point.y < -.8 or stage == &"WhaleRestaurant" and f and f.pelvis.global_position.y < 0:
				bank.play_event(&"ring_out", ctx)
			else:
				bank.play_event(&"ko_hit", ctx)
				ctx.delay_ms = 210
				bank.play_event(&"ko_rays", ctx)


## Kung-fu film layers (AU-1/AU-2). Reference string hits keep one level, so a
## mid-string contact adds a varied wood/leather/cloth tap and eases the
## studied crack by 5 dB. Only launchers and finishers get the held wood thock.
## Delay the foley layer to lock onto the main event's measured attack edge.
func _foley(kind: StringName, event: StringName, ctx: Dictionary) -> void:
	match event:
		&"combo_follow":
			var layer := ctx.duplicate()
			var offset := float(bank.manifest.get(event, {}).get("onset_offset_ms", 0.0))
			if offset > 0.0:
				layer.delay_ms = float(layer.get("delay_ms", 0.0)) + offset
			bank.play_event(&"tap_punch" if kind == &"punch" else &"tap_kick", layer)
			ctx.gain_db = float(ctx.get("gain_db", 0)) - 5
		&"punch_rise", &"kick_launch":
			var layer := ctx.duplicate()
			var offset := maxf(0.0, float(bank.manifest.get(event, {}).get("onset_offset_ms", 0.0)))
			layer.delay_ms = float(layer.get("delay_ms", 0.0)) + (offset if event == &"punch_rise" else 20.0)
			bank.play_event(&"wood_thump", layer)


func _swing(f: Fighter, ctx: Dictionary) -> void:
	if f and f.action.ends_with("kick"):
		# Fighter startup is expressed in authored 60 Hz frames at both rates.
		bank.play_kick_swing(ctx, f._window().x * 1000.0 / 60)
	elif f and f.action == &"heavy_punch":
		bank.play_heavy_swing(ctx, f._window().x * 1000.0 / 60)
	else:
		bank.play_event(&"swing_pop", ctx)


func _finishing_hit(point: Vector3) -> bool:
	return _ko_tick == Engine.get_physics_frames() and point.distance_squared_to(_ko_point) < 4


func track(kind: StringName, point: Vector3, source: Object) -> int:
	var ctx := {position = point, source = source.get_instance_id()}
	match kind:
		&"charge":
			bank.play_event(&"lightning_summon", ctx)
			ctx.delay_ms = 210
			return bank.play_event(&"lightning_hold", ctx)
		&"chi_aura":
			return bank.play_event(&"meditate_start", ctx)
		&"lightning_ball":
			return bank.play_event(&"lightning_throw", ctx)
		&"firefly":
			if actors.has(source):
				var now := Engine.get_physics_frames()
				var chain: bool = now - actors[source].dash < Engine.physics_ticks_per_second
				actors[source].dash = now
				if chain:
					return bank.play_event(&"firefly_chain", ctx)
			return bank.play_event(&"firefly_launch", ctx)
	return 0


func _physics_process(_dt: float) -> void:
	for f: Fighter in actors:
		if f.can_process() and is_instance_valid(f.pelvis):
			_motion(f, actors[f])
	# The basket mode takes over the fish's physics and emits no prop contacts.
	for fish: Prop in loose_fish:
		var vy := 0.0 if fish.freeze else fish.linear_velocity.y
		var incoming: float = loose_fish[fish]
		if not fish.freeze and incoming < -3 and vy > -.5:
			bank.play_event(&"fish_land", {source = fish.get_instance_id(),
					position = fish.global_position, intensity = -incoming / 10})
		loose_fish[fish] = vy


func _motion(f: Fighter, state: Dictionary) -> void:
	var ctx := {source = f.get_instance_id(), position = f.pelvis.global_position}
	if state.slam and (f.action != &"slam" or f._phase_started):
		bank.stop(state.slam)
		state.slam = 0
	elif state.slam and f.frame >= 48 and f.frame < 48 + 60.0 / Engine.physics_ticks_per_second:
		bank.play_event(&"slam_down", ctx)
	if f._combo_step > state.combo and f.action in [&"punch", &"kick"]:
		_swing(f, ctx)
	state.combo = f._combo_step
	var loaded := is_instance_valid(f.carrying) or is_instance_valid(f.held_prop)
	if bank.audition_reserved and loaded and not state.load:
		if f.carrying:
			bank.play_event(&"fighter_carry", ctx)
		elif f.held_prop.kind in [&"clay_pot", &"gold_pot", &"crate", &"barrel"]:
			bank.play_event(&"pot_carry", ctx)
	state.load = loaded
	if f._jumping and not state.jumping:
		bank.play_event(&"jump", ctx)
	state.jumping = f._jumping
	if f.grip:
		var pumping := absf(f.pelvis.linear_velocity.x) > 2.7
		if not state.hanging:
			bank.play_event(&"ledge_catch", ctx)
		elif pumping and not state.pumping:
			bank.play_event(&"swing_pass", ctx)
		state.pumping = pumping
	state.hanging = is_instance_valid(f.grip)
	if f.knocked_down or f.held_by:
		_ragdoll(f, state.velocities)
		state.down = true
	elif state.down:
		state.velocities.clear()
		state.down = false
		if f.health > 0 and f.grounded:
			_detail(&"getup", &"land_soft", ctx, -6)
	# One step per support change on the two gait loops. Keep incidental steps
	# sparse and quiet (PSX Extreme / I5-4) so 4P deck movement never swamps hits.
	var step := -1
	if f.grounded and f.action == &"" and not state.down and absf(f.pelvis.linear_velocity.x) > 1:
		step = floori(f._gait_clock / 11)
		var now_ms := Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second
		if state.step >= 0 and step != state.step and now_ms - int(state.step_at) >= 480:
			state.step_at = now_ms
			var surface := &"step_stone"
			if stage == &"Glade":
				surface = &"run_glade" if f._run else &"walk_glade"
			elif stage in [&"StaringForest", &"CityPark", &"Windmill"]:
				surface = &"step_grass"
			if f._on_deck or stage in [&"WhaleRestaurant", &"Village"]:
				surface = &"step_dock"
			ctx.intensity = absf(f.pelvis.linear_velocity.x) / 8
			var proxy := &"land_soft"
			if surface == &"step_dock":
				proxy = &"land_plank"
			elif surface == &"step_stone":
				proxy = &"staff_lift"
			_detail(surface, proxy,
					ctx, -25 if surface == &"step_grass" else -22)
	state.step = step


func _detail(reserved: StringName, proxy: StringName, ctx: Dictionary, trim: float) -> void:
	ctx.gain_db = trim
	ctx.priority = 1
	bank.play_event(reserved if bank.audition_reserved else proxy, ctx)


func _ragdoll(f: Fighter, velocities: Dictionary) -> void:
	# Near a static support, take the strongest normal velocity change
	# per tick. This requires no new Jolt contact pairs or solver callbacks.
	var peak := 3.0
	var part: RigidBody3D
	for key in [&"Head", &"Torso", &"LowerArmL", &"LowerArmR", &"ShinL", &"ShinR"]:
		var limb := f.bodies[key]
		var current := limb.linear_velocity.y
		var before: float = velocities.get(key, current)
		var delta := current - before
		if before < -2.5 and delta > peak and absf(limb.global_position.y - f._ground_y) < .37:
			part = limb
			peak = delta
		velocities[key] = current
	if part:
		var ctx := {position = part.global_position, source = f.get_instance_id(), intensity = peak / 12}
		if part == f.bodies.Torso:
			_detail(&"floor_back", &"land_hard", ctx, -4)
		else:
			_detail(&"floor_head" if part == f.bodies.Head else &"limb_clack", &"staff_lift", ctx, -7)


func _listen(node: Node) -> void:
	if not node is Prop or not get_parent().get_parent().is_ancestor_of(node):
		return
	var prop := node as Prop
	if prop.combat_cue.is_connected(_prop_cue.bind(prop)):
		return
	if prop.mode_managed and prop.kind == &"fish":
		loose_fish[prop] = 0.0
	prop.combat_cue.connect(_prop_cue.bind(prop))
	prop.released.connect(_released.bind(prop))
	prop.struck.connect(_struck.bind(prop))
	prop.shattered.connect(_broken.bind(prop))
	prop.tree_exiting.connect(_remove_prop.bind(prop), CONNECT_ONE_SHOT)


func _remove_prop(prop: Prop) -> void:
	impacts.erase(prop)
	loose_fish.erase(prop)


func _released(velocity: Vector3, prop: Prop) -> void:
	if prop._thrown:
		bank.play_event(THROW.get(prop.kind, &"pot_throw"), {position = prop.global_position,
				source = prop.get_instance_id(), intensity = velocity.length() / 16})


func _struck(_body: Node3D, _point: Vector3, speed: float, prop: Prop) -> void:
	impacts[prop] = speed


func _prop_cue(kind: StringName, point: Vector3, prop: Prop) -> void:
	var ctx := {position = point, source = prop.get_instance_id()}
	match kind:
		&"grab":
			bank.play_event(LIFT.get(prop.kind, &"pot_lift"), ctx)
		&"whoosh":
			if prop.kind == &"nunchaku":
				bank.play_event(&"nunchaku_swing", ctx)
				ctx.delay_ms = 42
				bank.play_event(&"nunchaku_fold", ctx)
			elif prop.kind == &"staff":
				bank.play_event(&"staff_sweep", ctx)
		&"hit":
			ctx.intensity = float(impacts.get(prop, 8)) / 12
			if not _finishing_hit(point):
				bank.play_event(CONTACT.get(prop.kind, &"pot_body"), ctx)
		&"plastic_clack":
			if prop.shattered_already:
				return
			ctx.intensity = float(impacts.get(prop, 5)) / 14
			ctx.gain_db = -6
			if prop.kind == &"shuriken":
				bank.play_event(&"star_zip", ctx)
			elif prop.kind == &"fish":
				bank.play_event(&"fish_land", ctx)
			elif not prop.holder:
				_detail(&"pot_bounce", &"land_plank", ctx, -6)


func _broken(point: Vector3, impulse: float, prop: Prop) -> void:
	var ctx := {position = point, source = prop.get_instance_id(),
			intensity = impulse / maxf(1, prop.break_impulse * 1.5)}
	if prop.kind in [&"crate", &"barrel"]:
		bank.play_event(&"target_debris", ctx)
	elif prop.kind == &"gold_pot":
		bank.play_event(&"gold_break", ctx)
	else:
		bank.play_event(&"ceramic_break", ctx)
		ctx.delay_ms = 302
		bank.play_event(&"ceramic_scatter", ctx)
