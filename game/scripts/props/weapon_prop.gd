class_name WeaponProp
extends RigidBody3D
## Loose objects live alongside the fighters in the arena. Aim in world XY.
## Connect combat_cue to CombatVFX.trigger for props without a thrower.
signal combat_cue(kind: StringName, point: Vector3)
signal picked_up(fighter: ActiveRagdollFighter)
signal released(velocity: Vector3)
signal struck(body: Node3D, point: Vector3, speed: float)
signal shattered(point: Vector3, impulse: float)

const GROUP := &"weapon_props"
const WORLD := 1 | 2
const FIGHTER := 4
const PROP := 16
const PICKUP := 32
const PROJECTILE := 64
const H := 1.70
const Debris = preload("res://scripts/props/prop_debris.gd")

@export var kind: StringName
@export var throw_speed := 10.0
@export var fragments: PackedScene
## Minimum normal impact impulse, N s. Zero disables fracture.
@export var break_impulse := 0.0
## Optional authored contents. Spawning policy belongs to the mode.
@export var contents: PackedScene
@export var healing := 20

## Set before entering the tree when the mode owns grabs, releases and hits.
var mode_managed := false
var holder: ActiveRagdollFighter
var grip: PinJoint3D
var shattered_already := false
var _source: ActiveRagdollFighter
var _hand: RigidBody3D
var _angle := 0.0
var _grace := 0.0
var _thrown := false
var _parts: Array[RigidBody3D] = []
var _speeds: Dictionary[RigidBody3D, Vector3] = {}
var _struck: Array[Node] = []
var _swinging := false
var _sweep_angle := 0.0
var _life := 0.0


func _ready() -> void:
	_setup_part(self)
	if mode_managed:
		set_physics_process(false)
		return
	add_to_group(GROUP)
	if kind == &"nunchaku":
		var chain: RigidBody3D = $Chain
		var tip: RigidBody3D = $FreeHandle
		for part in [chain, tip]:
			part.top_level = true
			_setup_part(part)
		_align_links()
		_pin(self, chain, to_global(Vector3.RIGHT * .295))
		_pin(chain, tip, to_global(Vector3.RIGHT * .595))
		add_collision_exception_with(tip)


func _setup_part(part: RigidBody3D) -> void:
	part.collision_layer = PICKUP if kind in [&"fish", &"noodles"] else PROP
	part.axis_lock_linear_z = true
	part.axis_lock_angular_x = true
	part.axis_lock_angular_y = true
	part.continuous_cd = true
	if mode_managed:
		part.collision_mask = WORLD
		return
	_parts.append(part)
	part.collision_mask = WORLD | FIGHTER | PROP | PICKUP
	part.max_contacts_reported = 8
	if not fragments:
		part.contact_monitor = true
		part.body_entered.connect(_contact.bind(part))
	part.angular_damp = .35
	_speeds[part] = part.linear_velocity


func _align_links() -> void:
	$Chain.global_transform = global_transform.translated_local(Vector3.RIGHT * .445)
	$FreeHandle.global_transform = global_transform.translated_local(Vector3.RIGHT * .89)
	$FreeHandle.rotate_object_local(Vector3.BACK, PI)


func _pin(a: RigidBody3D, b: RigidBody3D, point: Vector3) -> PinJoint3D:
	var pin := PinJoint3D.new()
	pin.position = to_local(point)
	pin.node_a = NodePath("../" + str(get_path_to(a)))
	pin.node_b = NodePath("../" + str(get_path_to(b)))
	add_child(pin)
	return pin


func available() -> bool:
	return not mode_managed and not is_instance_valid(holder) and not shattered_already and not is_queued_for_deletion()


func _exclude_source(exclude: bool) -> void:
	if not is_instance_valid(_source):
		return
	for limb in _source.bodies.values():
		if is_instance_valid(limb):
			for part in _parts:
				if exclude:
					part.add_collision_exception_with(limb)
				else:
					part.remove_collision_exception_with(limb)


## Direct attachment for a lesson or for the fighter's range-checked grab.
func pickup(fighter: ActiveRagdollFighter) -> bool:
	if not available() or not is_instance_valid(fighter) or not fighter.is_inside_tree():
		return false
	if fighter.health <= 0 or fighter.knocked_down or is_instance_valid(fighter.held_prop) \
			or is_instance_valid(fighter.grip) or is_instance_valid(fighter.carrying) \
			or is_instance_valid(fighter.held_by):
		return false
	_exclude_source(false)
	holder = fighter
	_source = fighter
	holder.held_prop = self
	_hand = holder.bodies.LowerArmL if holder.facing > 0 else holder.bodies.LowerArmR
	_exclude_source(true)
	_grace = 0.0
	_thrown = false
	_life = 0.0
	_struck.clear()
	_angle = 0.0 if fighter.facing > 0 or kind != &"nunchaku" else PI
	var anchor := _hand.to_global(Vector3.DOWN * 21.0 * fighter.PX)
	global_transform = Transform3D(Basis(Vector3.BACK, _angle), anchor)
	if kind == &"nunchaku":
		_align_links()
	collision_layer = PICKUP if kind in [&"fish", &"noodles"] else PROP
	for part in _parts:
		part.sleeping = false
		part.linear_velocity = _hand.linear_velocity
		part.angular_velocity = Vector3.ZERO
		_speeds[part] = part.linear_velocity
		part.reset_physics_interpolation()
	grip = _pin(_hand, self, anchor)
	_cue(&"grab", anchor)
	picked_up.emit(fighter)
	return true


## A nonzero stick changes the target angle. The free handle always simulates.
func swing(aim: Vector2) -> void:
	if is_instance_valid(holder) and aim.length_squared() > .04:
		_angle = aim.angle()


func drop() -> void:
	if not is_instance_valid(holder):
		return
	_detach()
	released.emit(linear_velocity)


func _detach() -> void:
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.queue_free()
		grip = null
	if is_instance_valid(holder) and holder.held_prop == self:
		holder.held_prop = null
	holder = null
	_hand = null
	_grace = .18
	_swinging = false


func throw_prop(aim: Vector2) -> bool:
	if not is_instance_valid(holder):
		return false
	var direction := aim.normalized() if aim != Vector2.ZERO else Vector2(holder.facing, .14).normalized()
	var sign_x := signf(direction.x) if direction.x != 0 else float(holder.facing)
	var velocity := Vector3(direction.x, direction.y, 0) * throw_speed
	_detach()
	_thrown = true
	_struck.clear()
	if kind == &"shuriken":
		collision_layer = PROJECTILE
		_life = 2.0
	for part in _parts:
		part.linear_velocity = velocity
		_speeds[part] = velocity
	angular_velocity.z = -sign_x * (43.0 if kind == &"shuriken" else 5.0)
	released.emit(velocity)
	return true


func consume() -> bool:
	if kind != &"noodles" or not is_instance_valid(holder) or holder.health >= 100:
		return false
	holder.health += healing
	_detach()
	queue_free()
	return true


func _physics_process(dt: float) -> void:
	if _thrown and sleeping:
		_thrown = false
	if _life > 0:
		_life -= dt
		if _life <= 0:
			queue_free()
	if _grace > 0:
		_grace -= dt
		if _grace <= 0:
			_exclude_source(false)
	if is_instance_valid(holder):
		if holder.knocked_down or holder.health == 0 or not is_instance_valid(_hand):
			drop()
		else:
			# T 4810–4822, about 0.2 s to bring the shaft down to horizontal.
			var turn := angle_difference(rotation.z, _angle)
			var speed := clampf(turn * 22.0, -16.0, 16.0)
			angular_velocity.z = move_toward(angular_velocity.z, speed, 450 * dt)
			# A fresh pass can land after reversal or half a continuous turn.
			if absf(speed) > 5 and (not _swinging or speed * _sweep_angle < 0 or absf(_sweep_angle) >= PI):
				_swinging = true
				_sweep_angle = 0
				_struck.clear()
				_cue(&"whoosh", global_position)
			elif absf(speed) < 1:
				_swinging = false
			if _swinging:
				_sweep_angle += angular_velocity.z * dt
	for part in _parts:
		_speeds[part] = part.linear_velocity


func _cue(id: StringName, point: Vector3) -> void:
	combat_cue.emit(id, point)
	if is_instance_valid(_source):
		_source.combat_cue.emit(id, point)


# The manifold can have several points on one rim. Sum their normal
# impulses once per step so a flat landing and an edge hit use the same units.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not fragments or shattered_already or state.get_contact_count() == 0:
		return
	var impulse := 0.0
	var strongest := 0.0
	var index := 0
	for i in state.get_contact_count():
		var normal_impulse := absf(state.get_contact_impulse(i).dot(state.get_contact_local_normal(i)))
		impulse += normal_impulse
		if normal_impulse > strongest:
			strongest = normal_impulse
			index = i
	if impulse < mass * .8:
		return
	var body := state.get_contact_collider_object(index) as Node3D
	var point := state.get_contact_local_position(index)
	var velocity := _speeds[self] - state.get_contact_collider_velocity_at_position(index)
	_resolve.call_deferred(body, point, velocity, impulse)


func _contact(body: Node3D, part: RigidBody3D) -> void:
	if shattered_already or (body is RigidBody3D and _parts.has(body)):
		return
	var velocity := _speeds[part]
	var offset := body.global_position - part.global_position
	if body is RigidBody3D:
		velocity -= body.linear_velocity
		velocity += part.angular_velocity.cross(offset.limit_length(1.36 if kind == &"staff" else .295))
	var speed := velocity.length()
	if speed < 1.5:
		return
	# Contact monitoring runs while Jolt is flushing. Defer tree and grip changes.
	_resolve.call_deferred(body, part.global_position, velocity, 0.0)


func _resolve(body: Node3D, point: Vector3, velocity: Vector3, impulse: float) -> void:
	if shattered_already or is_queued_for_deletion() or not is_instance_valid(body):
		return
	var target := body.get_parent() as ActiveRagdollFighter
	var speed := velocity.length()
	if target and (_struck.has(target) or target == holder or (target == _source and _grace > 0)):
		return
	struck.emit(body, point, speed)
	var active := _thrown or _swinging or (is_instance_valid(holder) and kind == &"nunchaku")
	if target and is_instance_valid(_source) and target != _source and active:
		if speed >= 3 and target.health > 0:
			_struck.append(target)
			var ceramic := kind in [&"clay_pot", &"gold_pot"]
			var launch := Vector3(signf(velocity.x)*2.4, 2.35 if ceramic else 2.8, 0) * H
			if target.receive_hit(_source, 10, launch, true, ceramic):
				_cue(&"hit", body.global_position)
	if break_impulse > 0 and impulse >= break_impulse:
		shatter(impulse, velocity)
	elif _thrown and kind == &"shuriken":
		_cue(&"plastic_clack", point)
		queue_free()
	elif speed > 3:
		_cue(&"plastic_clack", point)


func shatter(impulse: float, incoming := Vector3.ZERO) -> bool:
	if shattered_already or not fragments or break_impulse <= 0 or impulse < break_impulse:
		return false
	shattered_already = true
	_detach()
	var debris := Debris.new()
	get_parent().add_child(debris)
	debris.scatter(fragments, global_transform, incoming, kind == &"crate")
	if contents:
		var item := contents.instantiate() as Node3D
		item.transform = transform
		get_parent().add_child(item)
	_cue(&"plastic_clack", global_position)
	shattered.emit(global_position, impulse)
	queue_free()
	return true


func _exit_tree() -> void:
	if is_instance_valid(holder) and holder.held_prop == self:
		holder.held_prop = null
