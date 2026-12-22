extends Node3D
## Match-scoped objectives. All physical players and bots still use InputIntent.
const GOAL := 7.25
const HEIGHT := 1.28
const RADIUS := 1.02
const PAD := 1.85
const MINT := Color("52ffe1")
const GOLD := Color("ffc057")
var framing: Array[Node] = []
var game: MatchManager
var mode: String
var ball: PartyBall
var previous: Vector3
var last_carrier: RagdollFighter
var pass_window := 0.0
var relay_window := 0.0
var pass_ready := false
var pad_owner := -1
var credit := 0.0
var cooldown := 0.0
var light: StandardMaterial3D
var basket_rims := {}
var possession := 0.0
var scores := 0
var shaking := [false, false, false, false]


func begin(manager: MatchManager) -> void:
	game = manager
	mode = manager.current_mode
	light = StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = MINT
	light.emission_enabled = true
	light.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	light.emission = Color.WHITE
	var lacquer := StandardMaterial3D.new()
	lacquer.albedo_color = Color("123140")
	lacquer.roughness = 0.26
	if mode == "beacon":
		_box(Vector3(0, 0.013, 0), Vector3(PAD * 2, 0.02, 1.65), lacquer)
		for side in [-1, 1]:
			_box(Vector3(0, 0.033, side * 0.77), Vector3(PAD * 2, 0.04, 0.09), light)
			_box(Vector3(side * PAD, 0.036, 0), Vector3(0.08, 0.05, 1.6), light)
		_hill(lacquer)
		for x in 9:
			_box(Vector3((x - 4) * 0.38, 0.04, 0), Vector3(0.15, 0.03, 0.36), light)
		return
	framing.append(self)
	if mode == "kiteball":
		for side in [-1, 1]:
			var center := Marker3D.new()
			center.position = Vector3(side * GOAL, HEIGHT, 0)
			add_child(center)
			framing.append(center)
			_basket(side, lacquer)
	else:
		light.albedo_color = GOLD
	_serve()


# Keep the shared objective in view through re-serves. Ignore runaway balls.
func get_focus_position() -> Vector3:
	if not is_instance_valid(ball) or ball.is_queued_for_deletion():
		return Vector3(0, 2.1, 0)
	return ball.global_position.clamp(Vector3(-9, 0, 0), Vector3(9, 7, 0))


func _mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	return piece


func _box(at: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.material = mat
	mesh.size = size
	_mesh(mesh, at)


func _ring(at: Vector3, radius: float, tube: float, mat: Material) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - tube
	ring.outer_radius = radius + tube
	ring.material = mat
	return _mesh(ring, at)


func _basket(side: int, lacquer: Material) -> void:
	var rim := WeaponBase.make_glossy_material(GOLD, 0.22, 0.2, GOLD, 0.55)
	basket_rims[side] = rim
	# Recess the basket behind the action so carriers remain visible.
	const BASKET := "res://assets/models/props/fish_basket.glb"
	var scene := load(BASKET) as PackedScene if ResourceLoader.exists(BASKET) else null
	if scene:
		var basket := scene.instantiate() as Node3D
		basket.name = "FishBasket%d" % side
		basket.position = Vector3(side * GOAL, 0, -1.22)
		add_child(basket)
		# A separate luminous trim follows the outside of the woven lip.
		_ring(basket.position + Vector3.UP * HEIGHT, 1.15, 0.045, rim).name = "BasketRim%d" % side
		return
	var cane := WeaponBase.make_glossy_material(Color("df8132"))
	var weave := WeaponBase.make_glossy_material(Color("753322"))
	var center := Vector3(side * GOAL, 0, -0.94)
	_box(center + Vector3.UP * 0.1, Vector3(1.56, 0.2, 1.1), lacquer)
	for i in 20:
		var angle := i * TAU / 20
		var slat := BoxMesh.new()
		slat.size = Vector3(0.2, 1.16, 0.09)
		slat.material = cane if i % 2 else weave
		var strip := _mesh(slat, center + Vector3.UP * 0.73 + Vector3.BACK.rotated(Vector3.UP, angle) * 0.79)
		strip.rotation = Vector3(0.31, angle, 0)
	for i in 6:
		var y := 0.22 + 0.18 * i
		_ring(center + Vector3.UP * y, 0.62 + (y - 0.18) * 0.32, 0.052, weave if i % 2 else cane)
	_ring(center + Vector3.UP * HEIGHT, 0.98, 0.085, rim).name = "BasketRim%d" % side


func _hill(lacquer: Material) -> void:
	_box(Vector3(0, -0.09, 0.82), Vector3(PAD * 2, 0.2, 0.25), lacquer)
	_box(Vector3(0, -0.05, 0.96), Vector3(PAD * 2, 0.08, 0.04), light)
	for side in [-1, 1]:
		_box(Vector3(side * PAD, 1.12, -0.95), Vector3(0.05, 2.24, 0.05), light)
	_box(Vector3(0, 2.3, -1), Vector3(0.93, 0.15, 0.15), light)
	for i in [-1, 0, 1]:
		var point := CylinderMesh.new()
		point.bottom_radius = 0.19
		point.top_radius = 0.035
		point.height = 0.43 if i == 0 else 0.32
		point.material = light
		var tip := _mesh(point, Vector3(i * 0.34, 2.47, -1))
		tip.name = "Crown%d" % i
		tip.rotation.z = -i * 0.4


func _goal(side: int, point: Vector3) -> bool:
	var plane := GOAL * side
	# Sweep across the open top for dunks and across the center for fast side throws.
	if previous.y > HEIGHT and point.y <= HEIGHT:
		var x := lerpf(previous.x, point.x, (HEIGHT - previous.y) / (point.y - previous.y))
		if absf(x - plane) <= RADIUS:
			return true
	if previous.x * side < GOAL and point.x * side >= GOAL:
		var y := lerpf(previous.y, point.y, (plane - previous.x) / (point.x - previous.x))
		return absf(y - HEIGHT) <= RADIUS
	return false


func _serve() -> void:
	ball = PartyBall.new()
	ball.lethal = mode == "ricochet"
	ball.position = Vector3(0, 2.1, 0)
	ball.sfx_event.connect(game._on_sfx_event)
	add_child(ball)
	previous = ball.position
	last_carrier = null
	pass_window = 0
	relay_window = 0
	pass_ready = false
	possession = 0


func tick(dt: float) -> void:
	if mode == "beacon":
		_beacon(dt)
		return
	if not is_instance_valid(ball) or ball.is_queued_for_deletion():
		cooldown += dt
		if cooldown >= 0.7:
			cooldown = 0.0
			_serve()
		return
	relay_window = maxf(0, relay_window - dt)
	var point := ball.global_position
	if ball.holder != null:
		if last_carrier != ball.holder:
			pass_ready = pass_window > 0 and ball.holder.is_ally(last_carrier)
			relay_window = 1.0 if pass_ready else 0.0
			last_carrier = ball.holder
			possession = 0.0
		possession += dt
		pass_window = 1.0
	else:
		pass_window = maxf(0, pass_window - dt)
		if mode == "kiteball" and is_instance_valid(ball.last_thrower):
			for side in [-1, 1]:
				if _goal(side, point):
					var rim: StandardMaterial3D = basket_rims[side]
					rim.emission_energy_multiplier = 6.0
					create_tween().tween_property(rim, "emission_energy_multiplier", 0.55, 0.55)
					var assist := pass_ready and relay_window > 0 and last_carrier == ball.last_thrower
					var scorer := ball.last_thrower as RagdollFighter
					game.award(scorer, 3 if assist else 2)
					game.status_message.emit("P%d   %s" % [scorer.player_id + 1, "Relay +3" if assist else "Goal +2"])
					game._on_sfx_event("meditate_chime", point)
					scores += 1
					ball.queue_free()
					break
		if point.y < -3.0 or absf(point.x) > 12:
			ball.queue_free()
	previous = point


func _beacon(dt: float) -> void:
	var leader: RagdollFighter
	var posing := false
	var contested := false
	for f: RagdollFighter in game.fighters:
		var p := f.get_focus_position()
		if not f.is_alive or not f.is_grounded() or f.is_stunned() or f.is_grabbed() or absf(p.x) > PAD or p.y > 2:
			continue
		if leader != null and not leader.is_ally(f):
			contested = true
			break
		leader = f
		posing = posing or f.state == RagdollFighter.FighterState.FREE_POSE
	if contested or leader == null:
		light.albedo_color = GOLD if contested else MINT
		pad_owner = -1
		credit = 0.0
		return
	light.albedo_color = leader.player_color
	var side := leader.team_id if game.pairs else leader.player_id
	if side != pad_owner:
		credit = 0.0
		pad_owner = side
	credit += dt * (4.0 if posing else 2.0)
	if credit >= 1.0 - 1e-8:
		game.award(leader, 1)
		credit = maxf(0, credit - 1.0)
		scores += 1


func bot_intent(f: RagdollFighter, dt: float) -> InputIntent:
	if not f.is_alive or f.ai_level == 0 or f.is_grabbed() or f.is_stunned() or f.get_focus_position().x < -8.6 or f.chi_system.is_busy() or f.is_holding_fighter():
		return null
	var input := InputIntent.new()
	var pos := f.get_focus_position()
	if mode == "beacon":
		if absf(pos.x) < PAD - 0.25 and pos.y < 2:
			if pad_owner == (f.team_id if game.pairs else f.player_id):
				input.free_pose_held = true
				return input
			return null
		return _chase(f, Vector3(0, 1, 0))
	if not is_instance_valid(ball) or ball.is_queued_for_deletion():
		return null
	if ball.holder == f:
		var goal := Vector3(GOAL if pos.x >= 0 else -GOAL, HEIGHT, 0)
		if mode == "ricochet":
			var enemy: Node = f.bot_controller._find_nearest_enemy(f, pos)
			if enemy == null:
				return input
			goal = enemy.get_focus_position()
		var distance := absf(goal.x - pos.x)
		if (distance > 5.8 or pos.y > 2.5) and possession < 1.6:
			return _chase(f, goal)
		var delta := goal - f._get_right_hand_tip()
		input.move = Vector2(delta.x, delta.y + 0.015 * distance * distance - 0.11 * distance).normalized()
		input.punch_pressed = possession > 0.22
		return input
	if ball.holder != null:
		return null
	var offset := ball.global_position - pos
	if offset.length() < 1.4 and ball.can_be_grabbed_by(f):
		input.move = Vector2(offset.x, offset.y).normalized()
		input.grab_pressed = true
		return input
	return _chase(f, ball.global_position)


func _chase(f: RagdollFighter, point: Vector3) -> InputIntent:
	var input := InputIntent.new()
	var gap := point - f.get_focus_position()
	input.move.x = clampf(gap.x * 2, -1, 1)
	if f.is_grounded() and absf(gap.y) > 1.6:
		input.jump_pressed = true
		if gap.y < 0:
			input.move = Vector2(0, -1)
	return input


# Neutral Chi in Dodgeball charges a personal rubber ball instead of lightning.
# It stays physical after release. Limit each seat to one spare at a time.
func charge_spare(f: RagdollFighter, input: InputIntent) -> void:
	if mode != "ricochet" or not f.is_alive or f.is_stunned() or f.is_grabbed():
		return
	var shake_edge: bool = input.shake_intensity > 0.35 and not shaking[f.player_id]
	shaking[f.player_id] = input.shake_intensity > 0.28 if shaking[f.player_id] else shake_edge
	input.shake_intensity = 0.0
	if not input.chi_mod_held and not input.chi_mod_pressed and not shake_edge:
		return
	if input.punch_held or input.kick_held or input.block_held or f.chi_system.is_busy():
		return
	input.chi_mod_held = false
	if (not input.chi_mod_pressed and not shake_edge) or f.is_holding_fighter() or f.get_held_weapon() != null:
		return
	if f.state == RagdollFighter.FighterState.SWINGING or f.chi_system.is_holding_ball():
		return
	var key := "Spare%d" % f.player_id
	if has_node(key) or not f.chi_system.spend_chi(1.0):
		return
	var spare := PartyBall.new()
	spare.lethal = true
	spare.name = key
	spare.position = f._get_right_hand_tip()
	spare.sfx_event.connect(game._on_sfx_event)
	add_child(spare)
	f._held_weapon = spare
	spare.on_picked_up(f, f._lower_arm_r)
	input.grab_pressed = false
	input.grab_held = false
	game._on_sfx_event("chi_charge", spare.position)
