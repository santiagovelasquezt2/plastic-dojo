extends Node
## One minute per drill. Score only actions completed in the arena.
const Club := preload("res://scripts/match/club_profile.gd")
const FROG_PATH := "res://assets/models/props/juggling_frog.glb"
enum { BASICS, CIRCUIT, JUGGLE, HILL, FISH, CATCH, STARS, DASH, SURVIVAL }
const DRILLS := [
	{"name": "Master Bao's Tutorial", "hint": "Learn twelve moves. Finish with 15 seconds left for Plastic.", "bronze": 3, "silver": 6, "gold": 12, "plastic": 13},
	{"name": "Acrobatics", "hint": "Run and jump through the glowing hoops in order.", "bronze": 4, "silver": 10, "gold": 18, "plastic": 24},
	{"name": "Kung Fu Juggling", "hint": "Punch then kick to launch the frog. Only airborne hits count.", "bronze": 1, "silver": 3, "gold": 6, "plastic": 10},
	{"name": "King of the Hill", "hint": "Hold the lit strip alone. Free pose for double points.", "bronze": 8, "silver": 24, "gold": 48, "plastic": 80},
	{"name": "Capture the Fish", "hint": "Grab the catch and throw through either goal for two points.", "bronze": 2, "silver": 4, "gold": 8, "plastic": 12},
	{"name": "Cleaning Up", "hint": "Catch a serve for 1 point. Hit P2 with it for 2 more.", "bronze": 3, "silver": 9, "gold": 18, "plastic": 27},
	{"name": "Sharpshooter", "hint": "Pick up throwing stars and shoot the moving ring.", "bronze": 2, "silver": 5, "gold": 9, "plastic": 14},
	{"name": "Way of the Firefly", "hint": "Dash through glowing rings with Firefly. Chi refills.", "bronze": 2, "silver": 5, "gold": 9, "plastic": 14},
	{"name": "Survival", "hint": "KO tougher rivals each wave. One life!", "bronze": 1, "silver": 2, "gold": 3, "plastic": 4},
]
const BUTTONS := {
	"keyboard": ["A or D", "Space", "L", "J", "U", "K", "I", "Q/E", "O"],
	"dualsense": ["Left stick", "Cross", "Circle", "Square", "R1", "Triangle", "L1", "L2/R2", "R3"],
	"xbox": ["Left stick", "A", "B", "X", "RB", "Y", "LB", "LT/RT", "R3"],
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
var objective: Node3D
var supply: ShurikenWeapon
var elapsed := 0.0
var advanced := false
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
		JUGGLE:
			# Keep the partner's contacts, launches and respawns. The frog faces
			# the camera, so follow torso tumble without the tunic's facing yaw.
			var frog := _make_frog(FROG_PATH)
			frog.name = "JugglingFrog"
			frog.scale = Vector3.ONE * 3.1
			frog.position.y = -0.30
			partner._torso.add_child(frog)
			for holder: Node3D in partner._visual_nodes.values():
				holder.hide()
			player.juggle_hit.connect(_juggle)
		HILL, FISH:
			objective = preload("res://scripts/match/party_rules.gd").new()
			add_child(objective)
			# PartyRules reads the mode once during setup.
			var previous := game.current_mode
			game.current_mode = "beacon" if drill == HILL else "kiteball"
			objective.begin(game)
			game.current_mode = previous
		SURVIVAL:
			partner.ko_occurred.connect(_wave)
			player.ko_occurred.connect(_defeat)
		CIRCUIT, STARS, DASH:
			partner.hide()
			partner.respawn_at(Vector3(30, 1, 0))
			partner.is_alive = false
			partner.process_mode = Node.PROCESS_MODE_DISABLED
			_build_hoop()
			if drill == DASH:
				hoop.position = ROUTE[1]
		CATCH:
			partner.damaged.connect(_hit)


func hint() -> String:
	if drill == BASICS and player.score >= 12:
		return "Tutorial complete!"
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
			if advanced:
				prompts = [
					"Heavy fist: %s then %s" % [keys[5], keys[3]],
					"Jump and hold %s to flip" % keys[7],
					"Hold %s to meditate and heal" % keys[8],
					"Hold %s to charge, then %s to throw" % [keys[6], keys[3]],
					"Firefly: hold %s and tap %s" % [keys[3], keys[6]],
					"Slam: hold %s and %s until impact" % [keys[2], keys[6]],
				]
			return "Master Bao   %d/12   %s" % [step + (7 if advanced else 1), prompts[step]]
		STARS:
			return "Aim and fire with " + keys[3] if player.get_held_weapon() else "Pick up stars with " + keys[4]
		DASH:
			return "Aim through ring, hold %s and tap %s" % [keys[3], keys[6]]
		FISH:
			return "Grab with %s and throw through a goal with %s" % [keys[4], keys[3]]
		SURVIVAL:
			return "Wave %d   One life • KO your rival" % (player.score + 1)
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
	return DRILLS[drill].hint


func tick(dt: float) -> void:
	if game.state != MatchManager.MatchState.PLAYING:
		return
	elapsed += dt
	if objective:
		objective.tick(dt)
		if not _framed and game._camera:
			game._camera.set_targets(game.fighters + objective.framing)
			_framed = true
		if elapsed > 1.5:
			partner.ai_level = 1
			var intent: InputIntent = objective.bot_intent(partner, dt)
			if intent:
				partner.apply_intent(intent, dt)
		return
	if not player.is_alive:
		return
	match drill:
		BASICS:
			if advanced:
				player.add_chi(dt * 3)
				if step == 2:
					if player.chi_system.is_meditating():
						_advance()
					elif player.health > 95:
						player.health = 85
				return
			if step == 0 and absf(player._last_intent.move.x) > 0.3 and absf(player.get_linear_velocity().x) > 1.0:
				_advance()
			elif step == 2 and player.state == RagdollFighter.FighterState.BLOCKING:
				_advance()
			elif step == 4 and player.is_holding_fighter():
				_advance()
		SURVIVAL:
			if elapsed > 1.5:
				partner.ai_level = mini(3, 1 + player.score)
		CIRCUIT, DASH, STARS:
			if not _framed and game._camera != null:
				game._camera.set_targets([player, hoop])
				_framed = true
			hoop.rotation.z += dt * 1.7
			if drill == STARS:
				_targets()
				return
			if drill == DASH:
				player.add_chi(dt * 3)
				if not player.chi_system.is_in_firefly():
					return
			if player.get_focus_position().distance_to(hoop.position) < 0.92:
				_advance()
				hoop.position = ROUTE[[1, 3, 5, 4, 2, 0][step] if drill == DASH else step]
		CATCH:
			_practice_catch(dt)


func _targets() -> void:
	hoop.position = Vector3(4 if step % 2 == 0 else -4, 1.7 + sin(elapsed * 2), 0)
	if not is_instance_valid(supply) or supply.global_position.y < -3:
		supply = game.spawn_prop("shuriken", player.get_focus_position() + Vector3(0.7 * player.facing, -0.45, 0))
	for star in get_tree().get_nodes_in_group("weapons"):
		if star is ShurikenWeapon and star.is_projectile and star.last_thrower == player and not star.is_queued_for_deletion():
			if star.global_position.distance_to(hoop.position) < 0.95:
				star.queue_free()
				_advance()
				return


static func _make_frog(path: String) -> Node3D:
	var model := Club.optional_model(path)
	if model != null:
		return model
	var frog := Node3D.new()
	_frog_oval(frog, Color("229a31"), Vector3(0, -0.09, 0), Vector3(0.40, 0.34, 0.32))
	_frog_oval(frog, Color("ecff82"), Vector3(0, -0.10, 0.08), Vector3(0.29, 0.26, 0.21))
	_frog_oval(frog, Color("78dc18"), Vector3(0, 0.09, 0), Vector3(0.46, 0.30, 0.36))
	for side in [-1, 1]:
		var eye := Vector3(0.12 * side, 0.21, 0.08)
		_frog_oval(frog, Color.WHITE, eye, Vector3.ONE * 0.20)
		_frog_oval(frog, Color("15132e"), eye + Vector3(0, 0, 0.075), Vector3.ONE * 0.11)
		_frog_oval(frog, Color("78dc18"), Vector3(0.17 * side, -0.20, 0.04), Vector3(0.19, 0.13, 0.24))
	return frog


static func _frog_oval(parent: Node3D, color: Color, at: Vector3, size: Vector3) -> void:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	ink.roughness = 0.24
	Club._oval(parent, ink, at, size)


func _juggle(attacker: Node, victim: Node, _count: int) -> void:
	if game.state == MatchManager.MatchState.PLAYING and attacker == player and victim == partner:
		game.award(player, 1)


func _wave(_victim: Node, attacker: Node, _cause: String) -> void:
	if game.state == MatchManager.MatchState.PLAYING and attacker == player and player.is_alive:
		game.award(player, 1)


func _defeat(_victim: Node, _attacker: Node, _cause: String) -> void:
	game.time_remaining = 0


func _advance() -> void:
	step = (step + 1) % 6
	game.award(player, 1)
	if drill == BASICS and step == 0:
		if advanced:
			if game.time_remaining >= 15:
				game.award(player, 1)
			game.time_remaining = 0
		else:
			advanced = true
	player.sfx_event.emit("meditate_chime", player.get_focus_position())


func _action(event: String, _pos: Vector3) -> void:
	if game.state != MatchManager.MatchState.PLAYING:
		return
	if advanced:
		if step == 0 and event == "whoosh" and player._attack_name == "Plastic Fist" and player._last_intent.punch_pressed:
			_advance()
		elif step == 1 and event == "whoosh" and absf(player._last_intent.air_tilt) > 0.2 and not player._last_intent.jump_pressed and not player.is_grounded() and player.state != RagdollFighter.FighterState.ATTACKING:
			_advance()
		elif step >= 3 and event == ["lightning_throw", "firefly_dash", "slam_boom"][step - 3]:
			_advance()
		return
	if event != "whoosh":
		return
	if step == 1 and player.get_linear_velocity().y >= 10 and not player.is_grounded():
		_advance()
	elif step == 5 and player._last_intent.punch_pressed and partner._last_attacker == player and partner.is_stunned() and partner._last_hit_time == 0:
		_advance()


func _hit(_victim: Node, damage: float, attacker: Node) -> void:
	if game.state != MatchManager.MatchState.PLAYING or attacker != player or damage <= 0:
		return
	if drill == BASICS:
		if not advanced and step == 3 and player.state == RagdollFighter.FighterState.ATTACKING and not player._attack_is_kick:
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
