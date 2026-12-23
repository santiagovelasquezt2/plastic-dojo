extends Node
## Signal adapter for an arena. Resolve ownership when the cue arrives so a
## respawn, a new bot or a changed device cannot inherit a stale vibration.

const Router := preload("res://scripts/input/pad_router.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const QUIET_TIME := .12
var pads: Router
var arena: Node
var _ready_at := [0, 0, 0, 0]
var _last_preset := [&"", &"", &"", &""]


func bind(host: Node, router: Router) -> void:
	arena = host
	pads = router
	for fighter in arena.fighters:
		_watch(fighter)
	arena.child_entered_tree.connect(_watch)
	if arena.mode:
		arena.mode.round_ended.connect(victory)


func _watch(node: Node) -> void:
	if node is Fighter:
		node.impact.connect(_impact.bind(node))
		node.combat_cue.connect(_cue.bind(node))
		node.prop_thrown.connect(_throw.bind(node))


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
	match kind:
		&"grab", &"throw", &"big_hit", &"knockdown":
			_pulse(arena.fighters.find(fighter), kind)
		&"ko", &"wall_slam":
			_pulse(arena.fighters.find(fighter), &"knockdown")
		&"whoosh":
			# Fighters and weapons use the throw wind-up. Mode objectives
			# signal prop_thrown at release instead.
			if fighter.action == &"throw" and not fighter.holding_prop:
				_throw(Vector3.ZERO, fighter)


func victory(player: int) -> void:
	if player > 0:
		_pulse(player - 1, &"victory")


func _pulse(seat: int, preset: StringName) -> void:
	if seat < 0 or seat >= arena.hud.player_count or seat in arena.bot_seats:
		return
	if not pads.rumble_enabled or pads.seat_device(seat) < 0:
		return
	var now := Engine.get_physics_frames()
	# A final win can interrupt another cue once, never itself.
	if now < _ready_at[seat] and (preset != &"victory" or _last_preset[seat] == preset):
		return
	_last_preset[seat] = preset
	var duration: float = Router.RUMBLE[preset].z
	_ready_at[seat] = now + ceili((duration + QUIET_TIME) * Engine.physics_ticks_per_second)
	pads.rumble_preset(seat, preset)
