class_name PartyBall
extends WeaponBase
## Floppy fish or three-charge dodgeball. Only a throw arms it.

signal spent()

const RADIUS := 0.24
const LINK_LENGTH := 0.037
const MAX_KOS := 3

@export var lethal := false
var _kos := 0
var _slow_time := 0.0
var _incoming := Vector3.ZERO
var _lights: Array[MeshInstance3D] = []
var _links: Array[MeshInstance3D] = []
var _tips: Array[Vector3] = []
var _phase := 0.0
var _flukes: Array[MeshInstance3D] = []
var _tail: MeshInstance3D
var _fan: MeshInstance3D
var _shell: StandardMaterial3D
var _flash := 0.0


func on_picked_up(fighter: Node, hand: RigidBody3D) -> void:
	super.on_picked_up(fighter, hand)
	if lethal:
		_pulse(Color("58ffff"))


func _pulse(color: Color) -> void:
	_flash = 0.22
	_shell.emission = color
	_shell.emission_energy_multiplier = 3.0


func _ready() -> void:
	weapon_kind = "ricochet" if lethal else "kiteball"
	mass = 0.85
	gravity_scale = 0.69 if lethal else 0.83
	linear_damp = 0.09
	angular_damp = 0.45
	collision_layer = LAYER_WEAPON_PROP
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_FIGHTER_BODY | LAYER_WEAPON_PROP | LAYER_PROJECTILE
	var rubber := PhysicsMaterial.new()
	rubber.friction = 0.36
	rubber.bounce = 0.92 if lethal else 0.8
	physics_material_override = rubber
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	collider.shape = sphere
	add_child(collider)
	super._ready()


func on_thrown(thrower: Node, velocity: Vector3) -> void:
	super.on_thrown(thrower, velocity)
	if lethal:
		_pulse(Color("ff7214"))
	_slow_time = 0.0
	_incoming = linear_velocity


func on_dropped(velocity: Vector3) -> void:
	var owner_before_drop := holder
	super.on_dropped(velocity)
	last_thrower = owner_before_drop


func receive_weapon_hit(_damage: float, impulse: Vector3, attacker: Node) -> void:
	# Chi explosions and melee already apply their physical impulse. Firefly
	# only calls this hook, so supply its push here.
	if holder == null and attacker is RagdollFighter:
		if attacker.chi_system.is_in_firefly():
			apply_central_impulse(impulse)
		if not lethal:
			last_thrower = attacker


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_incoming = linear_velocity
	if not lethal:
		_tick_tail(delta)
		return
	_flash = maxf(0, _flash - delta)
	if _flash == 0:
		_shell.emission = Color("ff980d")
		_shell.emission_energy_multiplier = 1.6 if is_thrown else (1.1 if holder else 0.55)
	if is_thrown:
		# Ignore a momentarily slow apex. A settled ball is safe to retrieve.
		_slow_time = _slow_time + delta if linear_velocity.length_squared() < 1.0 else 0.0
		if _slow_time >= 0.5:
			is_thrown = false


func _on_body_entered(body: Node) -> void:
	if is_queued_for_deletion() or holder != null:
		return
	if body is StaticBody3D and _incoming.length() > 4.0:
		_emit_sfx_with_fighter("plastic_clack", global_position)
	if not lethal or not is_thrown or not is_instance_valid(last_thrower):
		return
	var target := _resolve_fighter_owner(body) as RagdollFighter
	if target == null or target == last_thrower or not target.is_alive or target._invuln_timer > 0.0:
		return
	if target.is_ally(last_thrower):
		return
	var incoming := Vector2(-_incoming.x, -_incoming.y).normalized()
	var aim := target._block_dir.normalized()
	if target.state == RagdollFighter.FighterState.BLOCKING and incoming.dot(aim) >= 0.25:
		_set_fighter_collision_exceptions(target, true)
		on_thrown(target, Vector3(aim.x, aim.y, 0) * 17.5)
		_pulse(Color("38caff"))
		_emit_sfx_with_fighter("block", global_position, target)
		target._show_contact(global_position, true)
		return
	var push := _incoming.normalized() * 12.0
	push.y = maxf(push.y, 5.0)
	target.receive_hit(target.health, push, last_thrower, true, "ricochet")
	if not target.is_alive:
		_kos += 1
		_lights[MAX_KOS - _kos].hide()
		if _kos == MAX_KOS:
			is_thrown = false
			queue_free()
			spent.emit()


func _bead(offset: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var bead := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radial_segments = 24
	orb.rings = 12
	bead.mesh = orb
	bead.scale = size
	bead.position = offset
	bead.material_override = mat
	add_child(bead)
	return bead


func _load_model() -> Node3D:
	var path := "res://assets/models/props/dodgeball.glb" if lethal else "res://assets/models/props/plastic_fish.glb"
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene else null


func _bind_model(model: Node3D) -> bool:
	if not lethal:
		var tail := model.get_node_or_null("Koi/Tail") as MeshInstance3D
		var fan := model.get_node_or_null("Koi/Tail/Fan") as MeshInstance3D
		if not tail or not fan:
			return false
		_tail = tail
		_fan = fan
		# Fit the cheek to the existing rubber collider, leaving the fins free.
		model.scale = Vector3.ONE * (RADIUS / 0.185)
		_tick_tail(0)
		return true
	var ball := model.get_node_or_null("dodgeball") as MeshInstance3D
	if not ball or not ball.mesh:
		return false
	for i in ball.mesh.get_surface_count():
		var mat := ball.get_active_material(i) as StandardMaterial3D
		if mat and mat.resource_name == "Ice candy":
			# Spares share the mesh but must pulse independently of the match ball.
			_shell = mat.duplicate()
			_shell.emission_enabled = true
			ball.set_surface_override_material(i, _shell)
			return true
	return false


func _build_visuals() -> void:
	var model := _load_model()
	if model and not _bind_model(model):
		model.free()
		model = null
	if model:
		add_child(model)
		if not lethal:
			return
	var milk := make_glossy_material(Color("fff9d1"), 0.2, 0.0, Color("fff1ab"), 1.15)
	if not model:
		_build_fallback(milk)
		if not lethal:
			return
	# Keep the charge lights clear of the star on the front badge.
	var radius := 0.17 if model else 0.085
	var depth := 0.18 if model else 0.25
	for i in MAX_KOS:
		var angle := TAU * i / MAX_KOS
		var point := Vector3(sin(angle) * radius, cos(angle) * radius, depth)
		_lights.append(_bead(point, Vector3.ONE * 0.105, milk))


func _build_fallback(milk: Material) -> void:
	var sun := make_glossy_material(Color("ffc228"), 0.28, 0.1, Color("ff980d"), 0.55)
	var ink := make_glossy_material(Color("422044"))
	if not lethal:
		var coral := make_glossy_material(Color("ff3557"))
		var aqua := make_glossy_material(Color("00d8cb"))
		_fish(aqua, coral, sun, milk, ink)
		return
	_shell = sun
	_bead(Vector3.ZERO, Vector3.ONE * RADIUS * 2, sun)
	_bead(Vector3(0, 0, 0.09), Vector3(0.43, 0.43, 0.32), ink)
	_bead(Vector3(0, 0, 0.13), Vector3(0.37, 0.37, 0.26), sun)


func _fish(aqua: Material, coral: Material, sun: Material, milk: Material, ink: Material) -> void:
	_bead(Vector3.ZERO, Vector3(0.76, 0.49, 0.42), aqua).name = "FishBody"
	_bead(Vector3(0.04, -0.116, 0), Vector3(0.57, 0.26, 0.36), milk)
	_bead(Vector3(-0.09, 0.222, 0), Vector3(0.38, 0.22, 0.1), coral).name = "Dorsal"
	_bead(Vector3(0.36, -0.04, 0), Vector3(0.1, 0.13, 0.17), coral)
	for side in [-1, 1]:
		var fin := _bead(Vector3(-0.115, -0.06, side * 0.2), Vector3(0.29, 0.14, 0.07), sun)
		fin.rotation.z = 0.52
		_bead(Vector3(0.195, 0.06, side * 0.16), Vector3.ONE * 0.2, milk)
		_bead(Vector3(0.22, 0.06, side * 0.227), Vector3.ONE * 0.124, ink)
		_bead(Vector3(0.24, 0.086, side * 0.28), Vector3.ONE * 0.043, milk)
		_flukes.append(_bead(Vector3.ZERO, Vector3(0.33, 0.155, 0.095), coral))
	for i in 9:
		var width := 0.32 - i * 0.026
		_links.append(_bead(Vector3.ZERO, Vector3(0.17, width, width * 0.86), aqua if i < 5 else sun))
		_tips.append(Vector3.ZERO)
	_tick_tail(0)


func _tick_tail(delta: float) -> void:
	# A traveling bend from the spine to the forked tail. Throw spin adds drag.
	_phase += delta * (10.0 + minf(12, linear_velocity.length()))
	var drag := clampf(angular_velocity.z * 0.03, -0.5, 0.5)
	if _tail:
		_tail.rotation.z = (sin(_phase) - drag) * 0.46
		_fan.rotation.z = (sin(_phase - 1.1) - drag) * 0.63
		return
	var anchor := Vector3.LEFT * 0.22
	var bend := 0.0
	for i in _links.size():
		bend = (sin(_phase - i * 0.24) - drag) * (i + 1) * 0.105
		anchor += Vector3.LEFT.rotated(Vector3.BACK, bend) * LINK_LENGTH
		_tips[i] = anchor
		_links[i].position = anchor
		_links[i].rotation.z = bend
	for i in 2:
		var angle := bend + (0.72 if i == 0 else -0.72)
		_flukes[i].rotation.z = angle
		_flukes[i].position = anchor + Vector3.LEFT.rotated(Vector3.BACK, angle) * 0.115
