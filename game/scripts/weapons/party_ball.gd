class_name PartyBall
extends WeaponBase
## Soft kite shuttle or three-charge rubber ricochet. Only a throw arms it.

signal spent()

const RADIUS := 0.24
const LINK_LENGTH := 0.105
const MAX_KOS := 3

@export var lethal := false
var _kos := 0
var _slow_time := 0.0
var _incoming := Vector3.ZERO
var _lights: Array[MeshInstance3D] = []
var _links: Array[MeshInstance3D] = []
var _tips: Array[Vector3] = []
var _previous: Array[Vector3] = []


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
		_tick_ribbon(delta)
	elif is_thrown:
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


func _build_visuals() -> void:
	var sun := make_glossy_material(Color("ffc228"), 0.28, 0.1, Color("ff980d"), 0.55)
	var ink := make_glossy_material(Color("422044"))
	var milk := make_glossy_material(Color("fff9d1"), 0.2, 0.0, Color("fff1ab"), 1.15)
	var coral := make_glossy_material(Color("ff3557"))
	var aqua := make_glossy_material(Color("00d8cb"))
	_bead(Vector3.ZERO, Vector3.ONE * RADIUS * 2, sun if lethal else aqua)
	_bead(Vector3(0, 0, 0.09), Vector3(0.43, 0.43, 0.32), ink)
	_bead(Vector3(0, 0, 0.13), Vector3(0.37, 0.37, 0.26), sun if lethal else coral)
	if lethal:
		for i in MAX_KOS:
			var angle := TAU * i / MAX_KOS
			var point := Vector3(sin(angle), cos(angle), 0) * 0.085 + Vector3.BACK * 0.25
			_lights.append(_bead(point, Vector3.ONE * 0.105, milk))
		return
	for i in 4:
		var angle := TAU * i / 4.0
		var fin := _bead(Vector3.RIGHT.rotated(Vector3.BACK, angle) * 0.235, Vector3(0.22, 0.098, 0.12), sun if i % 2 else coral)
		fin.rotation.z = angle + 0.58
	_bead(Vector3.BACK * 0.256, Vector3(0.165, 0.165, 0.045), milk)
	for i in 9:
		var link := _bead(Vector3.ZERO, Vector3.ONE, [coral, sun, milk][floori(i / 3.0)])
		link.top_level = true
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_links.append(link)
		var tip := global_position + Vector3.DOWN * LINK_LENGTH * (i + 1)
		_tips.append(tip)
		_previous.append(tip)
	_tick_ribbon(0.0)


func _tick_ribbon(delta: float) -> void:
	# Inertial tail with fixed-length links, independent of the shell's spin.
	var anchor := global_position + Vector3.FORWARD * 0.06
	for i in _links.size():
		var old := _tips[i]
		var next := old + (old - _previous[i]) * 0.96 + Vector3.DOWN * 20.0 * delta * delta
		_previous[i] = old
		var axis := (next - anchor).normalized()
		if axis == Vector3.ZERO:
			axis = Vector3.DOWN
		_tips[i] = anchor + axis * LINK_LENGTH
		var width := 0.09 - i * 0.005
		var link := _links[i]
		link.global_position = anchor.lerp(_tips[i], 0.5)
		link.rotation.z = atan2(axis.y, axis.x)
		link.scale = Vector3(LINK_LENGTH * 1.45, width, width)
		anchor = _tips[i]
