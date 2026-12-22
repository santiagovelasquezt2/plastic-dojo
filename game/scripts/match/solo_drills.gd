extends Node
## One minute per drill. Score only actions completed in the arena.
enum { BASICS, CIRCUIT, CATCH }
const DRILLS := [
	{"name": "Belt Basics", "hint": "Follow six prompts, then repeat for a faster lap.", "bronze": 3, "silver": 6, "gold": 12},
	{"name": "Sky Circuit", "hint": "Run and jump through the glowing hoops in order.", "bronze": 4, "silver": 10, "gold": 18},
	{"name": "Catch & Cast", "hint": "Catch a serve for 1 point. Hit P2 with it for 2 more.", "bronze": 3, "silver": 9, "gold": 18},
]
const BUTTONS := {
	"keyboard": ["A or D", "Space", "L", "J", "U"],
	"dualsense": ["Left stick", "Cross", "Circle", "Square", "R1"],
	"xbox": ["Left stick", "A", "B", "X", "RB"],
}
const ROUTE := [
	Vector3(-1, 1.2, 0), Vector3(5.5, 3.75, 0), Vector3(1.5, 6.15, 0),
	Vector3(-6, 3.75, 0), Vector3(-5, 1.2, 0), Vector3(3, 1.2, 0),
]

var game: MatchManager
var player: RagdollFighter
var partner: RagdollFighter
var drill: int
var step := 0
var hoop: Node3D
var serve: ChiBall
var caught := false
var delay := 1.4
var _framed := false


func begin(manager: MatchManager, index: int) -> void:
	game = manager
	drill = index
	player = game.fighters[0]
	partner = game.fighters[1]
	partner.is_ai = true
	partner.ai_level = 0
	match drill:
		BASICS:
			partner.respawn_at(Vector3(0.8, 1.3, 0))
			partner.damaged.connect(_hit)
			player.sfx_event.connect(_action)
		CIRCUIT:
			partner.hide()
			partner.is_alive = false
			partner.process_mode = Node.PROCESS_MODE_DISABLED
			_build_hoop()
		CATCH:
			partner.damaged.connect(_hit)


func hint() -> String:
	var device := "keyboard"
	if game._input_manager is InputManager:
		device = game._input_manager.get_slot_type(0)
	var keys: Array = BUTTONS.get(device, BUTTONS.xbox)
	match drill:
		BASICS:
			var prompts := [
				"Move with " + keys[0], "Jump with " + keys[1], "Hold %s to block" % keys[2],
				"Get close and land a punch with " + keys[3],
				"Get close and grab P2 with " + keys[4],
				"Throw P2 with " + keys[3] if player.is_holding_fighter() else "Grab again with " + keys[4],
			]
			return "%d/6   %s" % [step + 1, prompts[step]]
		CIRCUIT:
			var below := step == 4 and player.get_focus_position().y > 2.7
			var down := "S" if device == "keyboard" else "Left stick down"
			var move := "%s + %s to drop" % [down, keys[1]] if below else "%s to jump" % keys[1]
			if step == 2:
				move = "Run left and jump from the right platform"
			return "Hoop %d/6   %s" % [step + 1, move]
		CATCH:
			if player.chi_system.is_holding_ball():
				return "Aim at P2 and throw with %s" % keys[3]
			return "Tap %s just before impact   Catch +1   Hit +2" % keys[4]
	return ""


func tick(dt: float) -> void:
	if game.state != MatchManager.MatchState.PLAYING or not player.is_alive:
		return
	match drill:
		BASICS:
			if step == 0 and absf(player._last_intent.move.x) > 0.3 and absf(player.get_linear_velocity().x) > 1.0:
				_advance()
			elif step == 2 and player.state == RagdollFighter.FighterState.BLOCKING:
				_advance()
			elif step == 4 and player.is_holding_fighter():
				_advance()
		CIRCUIT:
			if not _framed and game._camera != null:
				game._camera.set_targets([player, hoop])
				_framed = true
			hoop.rotation.z += dt * 1.7
			if player.get_focus_position().distance_to(hoop.position) < 0.92:
				_advance()
				hoop.position = ROUTE[step]
		CATCH:
			_practice_catch(dt)


func _advance() -> void:
	step = (step + 1) % 6
	game.award(player, 1)
	player.sfx_event.emit("meditate_chime", player.get_focus_position())


func _action(event: String, _pos: Vector3) -> void:
	if event != "whoosh" or game.state != MatchManager.MatchState.PLAYING:
		return
	if step == 1 and player.get_linear_velocity().y >= 10 and not player.is_grounded():
		_advance()
	elif step == 5 and player._last_intent.punch_pressed and partner._last_attacker == player and partner.is_stunned() and partner._last_hit_time == 0:
		_advance()


func _hit(_victim: Node, damage: float, attacker: Node) -> void:
	if game.state != MatchManager.MatchState.PLAYING or attacker != player or damage <= 0:
		return
	if drill == BASICS:
		if step == 3 and player.state == RagdollFighter.FighterState.ATTACKING and not player._attack_is_kick:
			_advance()
	# ChiBall sets DETONATED before applying blast damage, then queues deletion.
	elif caught and is_instance_valid(serve) and serve.ball_state == ChiBall.BallState.DETONATED and not serve.is_queued_for_deletion():
		game.award(player, 2)
		caught = false


func _build_hoop() -> void:
	hoop = Node3D.new()
	add_child(hoop)
	hoop.position = ROUTE[0]
	# A dark edge keeps the mint ring visible against the sky and bright wood.
	for edge in [true, false]:
		var rim := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.69 if edge else 0.74
		torus.outer_radius = 0.95 if edge else 0.90
		torus.rings = 10
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("14263d") if edge else Color("62ffdf")
		torus.material = mat
		rim.mesh = torus
		rim.rotation.x = PI * 0.5
		rim.position.z = -0.6 if edge else -0.48
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop.add_child(rim)


func _practice_catch(dt: float) -> void:
	if is_instance_valid(serve):
		if not caught and player.chi_system.active_ball == serve:
			caught = true
			game.award(player, 1)
		return
	if not partner.is_alive or not partner.is_grounded() or partner.is_grabbed():
		return
	delay -= dt
	if delay > 0:
		return
	delay = 1.1
	caught = false
	serve = ChiBall.new()
	add_child(serve)
	var origin := partner.get_focus_position()
	var aim := (player.get_focus_position() - origin).normalized()
	serve.launch(partner, Vector2(aim.x, aim.y), origin + aim * 0.65)
	# Slower incoming practice serves allow a new player time to read the catch.
	serve.gravity_scale = 0
	serve.linear_velocity = aim * (5.0 + step % 3)
	step += 1
	partner.sfx_event.emit("lightning_throw", origin)
