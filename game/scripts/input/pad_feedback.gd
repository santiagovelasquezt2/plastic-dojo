extends Node
## Signal adapter for an arena. Resolve ownership when the cue arrives so a
## respawn, a new bot or a changed device cannot inherit a stale vibration.
##
## An envelope is a list of (weak, strong, seconds) segments. Weak is the small
## high-frequency motor, strong is the heavy low-frequency motor. Every segment
## has a finite duration and every envelope ends with an explicit stop.

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const QUIET_TIME := .12
## The first segment of a shared preset stays equal to Router.RUMBLE.
var envelopes := {
	# Light strike: one short buzz.
	&"hit": [Router.RUMBLE[&"hit"]],
	# Heavy strike: thump and short decay.
	&"big_hit": [Router.RUMBLE[&"big_hit"], Vector3(.2, .34, .06)],
	# Weapon hit: sharp crack, then a lower thud.
	&"weapon_hit": [Vector3(.85, .35, .05), Vector3(.3, .75, .12)],
	# Grab lock: catch, gap, latch.
	&"grab": [Router.RUMBLE[&"grab"], Vector3(0, 0, .04), Vector3(.4, .26, .05)],
	# Throw launch: release, then fade.
	&"throw": [Router.RUMBLE[&"throw"], Vector3(.26, .2, .08)],
	&"knockdown": [Router.RUMBLE[&"knockdown"], Vector3(.18, .36, .1)],
	&"wall_slam": [Vector3(.75, 1, .14), Vector3(.45, .6, .09), Vector3(.2, .28, .08)],
	# Chi power activation: rising swell.
	&"chi": [Vector3(.22, .08, .08), Vector3(.46, .24, .08), Vector3(.72, .42, .1)],
	# KO: the longest and hardest envelope.
	&"ko": [Vector3(1, 1, .28), Vector3(.45, .75, .11), Vector3(.14, .36, .09)],
	&"victory": [Router.RUMBLE[&"victory"]],
}
## A higher level interrupts. An equal or lower level waits for the quiet time.
const PRIORITY := {
	&"chi": 1, &"hit": 2, &"grab": 3, &"throw": 3, &"big_hit": 4,
	&"weapon_hit": 5, &"knockdown": 6, &"wall_slam": 7, &"ko": 8, &"victory": 9,
}
const CHI_MOVES := [&"lightning_ball", &"firefly", &"slam", &"meditate"]
var pads: Router
var arena: Node
## Per-player switch, on top of the global Router.rumble_enabled.
var seat_enabled := [true, true, true, true]
var _ready_at := [0, 0, 0, 0]
var _preset := [&"", &"", &"", &""]
# Active envelope per seat: {device, start, step}. Empty when idle.
var _playing := [{}, {}, {}, {}]
# Fighter state on the previous tick, for edges that have no signal.
var _seen := [{}, {}, {}, {}]
# Last damaged fighter per attacker: instance ID -> [victim ID, physics frame].
var _struck := {}
var _paused := false


func _init() -> void:
	# Read fighter state after the fighters and the match have stepped.
	process_physics_priority = 1


func bind(host: Node, router: Router) -> void:
	arena = host
	pads = router
	for fighter in arena.fighters:
		_watch(fighter)
	arena.child_entered_tree.connect(_watch)
	if arena.mode:
		arena.mode.round_ended.connect(victory)
	if "_pause" in arena and arena._pause:
		arena._pause.changed.connect(_check_pause.unbind(2))
	pads.seat_disconnected.connect(stop)
	pads.seat_rerouted.connect(stop)


func _exit_tree() -> void:
	stop_all()
	if is_instance_valid(pads):
		for gone in [pads.seat_disconnected, pads.seat_rerouted]:
			if gone.is_connected(stop):
				gone.disconnect(stop)


func set_seat_enabled(seat: int, enabled: bool) -> void:
	seat_enabled[seat] = enabled
	if not enabled:
		stop(seat)


func stop(seat: int) -> void:
	_playing[seat] = {}
	_preset[seat] = &""
	_ready_at[seat] = 0
	if is_instance_valid(pads):
		pads.stop_rumble(seat)


func stop_all() -> void:
	for seat in _playing.size():
		stop(seat)


func _watch(node: Node) -> void:
	if node is Fighter:
		node.impact.connect(_impact.bind(node))
		node.combat_cue.connect(_cue.bind(node))
		node.prop_thrown.connect(_throw.bind(node))
		node.damaged_by.connect(_damaged.bind(node))


func _damaged(source: Fighter, _amount: int, victim: Fighter) -> void:
	if is_instance_valid(source) and source != victim:
		_struck[source.get_instance_id()] = [victim.get_instance_id(), Engine.get_physics_frames()]


func _impact(knockout: bool, fighter: Fighter) -> void:
	var preset := &"hit"
	if knockout or fighter._hit_state == Fighter.HitTier.SWEEP_KNOCKDOWN:
		preset = &"knockdown"
	elif fighter._hit_state in [Fighter.HitTier.HEAVY_STAGGER, Fighter.HitTier.LAUNCH]:
		preset = &"big_hit"
	_pulse(arena.fighters.find(fighter), preset)


func _throw(_aim: Vector3, fighter: Fighter) -> void:
	_pulse(arena.fighters.find(fighter), &"throw")


func _cue(kind: StringName, _point: Vector3, fighter: Fighter) -> void:
	var seat: int = arena.fighters.find(fighter)
	match kind:
		&"throw", &"big_hit", &"knockdown", &"ko", &"wall_slam":
			_pulse(seat, kind)
		&"grab":
			_pulse(seat, &"grab")
			if is_instance_valid(fighter.carrying):
				_pulse(arena.fighters.find(fighter.carrying), &"grab")
		&"weapon_hit", &"pot_hit":
			# The prop reports the attacker. The victim took the damage.
			var struck: Array = _struck.get(fighter.get_instance_id(), [0, -1])
			if struck[1] == Engine.get_physics_frames():
				_pulse(arena.fighters.find(instance_from_id(struck[0])), &"weapon_hit")
		&"whoosh":
			# Weapons use the throw wind-up. A carried fighter launches at
			# release (see _physics_process). Mode objectives signal
			# prop_thrown at release.
			if fighter.action == &"throw" and not fighter.holding_prop and not fighter.carrying:
				_throw(Vector3.ZERO, fighter)


func victory(player: int) -> void:
	# Match end. Cut everything except the winner and a KO that is still
	# decaying, which ends by itself in less than half a second.
	for seat in _playing.size():
		if seat != player - 1 and _preset[seat] != &"ko":
			stop(seat)
	if player > 0:
		_pulse(player - 1, &"victory")


func _allowed(seat: int) -> bool:
	return pads.rumble_enabled and seat_enabled[seat] and pads.seat_device(seat) >= 0 \
			and seat not in arena.bot_seats


func _pulse(seat: int, preset: StringName) -> void:
	if seat < 0 or seat >= arena.hud.player_count or not _allowed(seat):
		return
	_check_pause()
	if _paused:
		return
	var now := Engine.get_physics_frames()
	if now < _ready_at[seat] and PRIORITY[preset] <= PRIORITY.get(_preset[seat], 0):
		return
	var total := 0.0
	for segment: Vector3 in envelopes[preset]:
		total += segment.z
	_preset[seat] = preset
	_ready_at[seat] = now + ceili((total + QUIET_TIME) * Engine.physics_ticks_per_second)
	_playing[seat] = {"device": pads.seat_device(seat), "start": now, "step": -1}
	_advance(seat)


# Send the segment that is due, or stop the motors after the last one.
func _advance(seat: int) -> void:
	var playing: Dictionary = _playing[seat]
	var elapsed: int = Engine.get_physics_frames() - playing.start
	var segments: Array = envelopes[_preset[seat]]
	var end := 0.0
	for i in segments.size():
		var segment: Vector3 = segments[i]
		end += segment.z
		if elapsed < roundi(end * Engine.physics_ticks_per_second):
			if i != playing.step:
				playing.step = i
				if segment.x > 0 or segment.y > 0:
					pads.rumble(seat, segment.x, segment.y, segment.z)
				else:
					pads.stop_rumble(seat)
			return
	_playing[seat] = {}
	pads.stop_rumble(seat)


func _check_pause() -> void:
	var paused := is_inside_tree() and get_tree().paused
	# Stop on the edge only. Controller settings can identify a pad later.
	if paused and not _paused:
		stop_all()
	_paused = paused


func _physics_process(_delta: float) -> void:
	if not arena:
		return
	_check_pause()
	for seat in _playing.size():
		if not _playing[seat].is_empty():
			if not _allowed(seat) or pads.seat_device(seat) != _playing[seat].device:
				stop(seat)
			else:
				_advance(seat)
		if seat < arena.fighters.size() and is_instance_valid(arena.fighters[seat]):
			_poll(seat, arena.fighters[seat])


# Chi activation and the release of a carried fighter have no signal.
func _poll(seat: int, fighter: Fighter) -> void:
	var last: Dictionary = _seen[seat]
	var state := {"id": fighter.get_instance_id(), "action": fighter.action,
			"frame": fighter.frame, "carrying": is_instance_valid(fighter.carrying)}
	_seen[seat] = state
	if last.get("id") != state.id:
		return
	if state.action in CHI_MOVES and (last.action != state.action or state.frame < last.frame):
		_pulse(seat, &"chi")
	if last.carrying and not state.carrying and state.action == &"throw":
		_pulse(seat, &"throw")
