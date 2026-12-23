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
const STAFF_GRIP := .42
const WHIP_SPEED := 3.4 * TAU
const HANDLE_HALF := .295
const CHAIN_HALF := .15
const LINK_SPACING := HANDLE_HALF + CHAIN_HALF
const LOOSE_DAMP := .35
const Debris = preload("res://scripts/props/prop_debris.gd")

# Rounded from object_grab_throw/measurements.json. Rightward spin is
# signed about +Z. Crate and chain speeds are the authored aimed throws.
# Their observations are disarms, so drop() preserves each body's motion.
# The articulated centroid is not a gravity measurement for either baton.
const RELEASE_SPEED := {
	&"clay_pot": 16.75, &"gold_pot": 16.75, &"staff": 16.29,
	&"fish": 14.60, &"shuriken": 31.40, &"crate": 12.0, &"nunchaku": 14.0,
}
const SPIN := {
	&"clay_pot": .58, &"gold_pot": .58, &"staff": -.84, &"fish": -8.0,
	&"crate": -2.38, &"nunchaku": -14.49, &"shuriken": -43.0,
}
const GRAVITY := {&"clay_pot": 21.56, &"gold_pot": 21.56, &"crate": 19.55, &"fish": 21.79}
const SLIDE_DECEL := {&"crate": 5.43, &"fish": 16.25, &"staff": 13.97}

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
var _stroke_timeout := 0.0
var _grace := 0.0
var _thrown := false
var _belly_throw := false
var _parts: Array[RigidBody3D] = []
var _speeds: Dictionary[RigidBody3D, Vector3] = {}
var _struck: Array[Node] = []
var _swinging := false
var _sweep_angle := 0.0
var _life := 0.0
var _staff_spin := 0.0
var _was_carried := false
var _contacts: Array[Contact] = []


class Contact:
	var body: Node3D
	var part: RigidBody3D
	var point: Vector3
	var velocity: Vector3

	func _init(other: Node3D, link: RigidBody3D, relative: Vector3) -> void:
		body = other
		part = link
		point = link.global_position
		velocity = relative

	static func precedes(a: Contact, b: Contact) -> bool:
		if a.body == b.body:
			return a.part.is_greater_than(b.part)
		return a.body.is_greater_than(b.body)


func _ready() -> void:
	# Run after the fighter's release tick, before Jolt advances.
	process_physics_priority = 1
	if RELEASE_SPEED.has(kind):
		throw_speed = RELEASE_SPEED[kind]
	_setup_part(self)
	if mode_managed:
		set_physics_process(kind == &"fish")
		return
	add_to_group(GROUP)
	if kind == &"nunchaku":
		var chain: RigidBody3D = $Chain
		var tip: RigidBody3D = $FreeHandle
		for part in [chain, tip]:
			part.top_level = true
			_setup_part(part)
		_align_links()
		_pin(self, chain, to_global(Vector3.RIGHT * HANDLE_HALF))
		_pin(chain, tip, to_global(Vector3.RIGHT * (LINK_SPACING + CHAIN_HALF)))
		add_collision_exception_with(tip)


func _setup_part(part: RigidBody3D) -> void:
	part.collision_layer = PICKUP if kind in [&"fish", &"noodles"] else PROP
	part.axis_lock_linear_z = true
	part.axis_lock_angular_x = true
	part.axis_lock_angular_y = true
	part.continuous_cd = true
	if GRAVITY.has(kind):
		part.gravity_scale = GRAVITY[kind] / ProjectSettings.get_setting("physics/3d/default_gravity")
	if RELEASE_SPEED.has(kind):
		part.linear_damp_mode = DAMP_MODE_REPLACE
		part.angular_damp_mode = DAMP_MODE_REPLACE
	if SLIDE_DECEL.has(kind) or kind in [&"clay_pot", &"gold_pot"]:
		# One material for floor and wall. No isolated wall fit. Never
		# mutate the shared scene resource when spawning another fish.
		var material := PhysicsMaterial.new()
		if part.physics_material_override:
			material = part.physics_material_override.duplicate()
		if SLIDE_DECEL.has(kind):
			material.friction = SLIDE_DECEL[kind] / GRAVITY.get(kind, 20.0)
		else:
			material.bounce = .45
		part.physics_material_override = material
	if mode_managed:
		part.collision_mask = WORLD
		return
	_parts.append(part)
	part.collision_mask = WORLD | FIGHTER | PROP | PICKUP
	part.max_contacts_reported = 8
	if not fragments:
		part.contact_monitor = true
		part.body_entered.connect(_contact.bind(part))
	if kind in [&"noodles", &"nunchaku"]:
		part.angular_damp = LOOSE_DAMP
	_speeds[part] = part.linear_velocity


func _align_links() -> void:
	$Chain.global_transform = global_transform.translated_local(Vector3.RIGHT * LINK_SPACING)
	$FreeHandle.global_transform = global_transform.translated_local(Vector3.RIGHT * (2 * LINK_SPACING))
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
	_staff_spin = 0.0
	_life = 0.0
	_struck.clear()
	_angle = 0.0 if fighter.facing > 0 or kind != &"nunchaku" else PI
	_stroke_timeout = 0
	var anchor := _hand.to_global(Vector3.DOWN * 21.0 * fighter.PX)
	global_transform = Transform3D(Basis(Vector3.BACK, _angle), anchor)
	if kind == &"staff":
		# Keep the shaft just in front of the fighter. The pin stays at
		# the palm, with the centre of the capsule forward of the pin.
		var length: float = $Collision.shape.height
		anchor.z += .14
		global_position = anchor + Vector3.RIGHT * fighter.facing * (.5 - STAFF_GRIP) * length
	elif kind == &"fish":
		collision_mask &= ~FIGHTER
	elif kind == &"nunchaku":
		_align_links()
	collision_layer = PICKUP if kind in [&"fish", &"noodles"] else PROP
	for part in _parts:
		part.sleeping = false
		if kind == &"nunchaku":
			part.angular_damp = .05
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
		if kind != &"nunchaku" or _stroke_timeout <= 0:
			_angle = aim.angle()
		_stroke_timeout = .05


func _spin_whip(dt: float) -> float:
	# A new stick stroke sets the phase. A sustained stick must not
	# keep resetting the arc or the handle would stall at that bearing.
	_stroke_timeout = maxf(0, _stroke_timeout - dt)
	var speed := holder.facing * WHIP_SPEED
	var error := angle_difference(rotation.z, _angle)
	speed += clampf(error * 18, -9, 9)
	_angle = wrapf(_angle + holder.facing * WHIP_SPEED * dt, -PI, PI)
	angular_velocity.z = speed
	# Drive each centre along a chord of the circle. The radial component
	# keeps the pins from stretching at large angular steps on a 60 Hz sim.
	var anchor := to_global(Vector3.RIGHT * HANDLE_HALF)
	for i in range(1, _parts.size()):
		var link := _parts[i]
		# Project residual Jolt pin stretch before driving the next link.
		var pivot := Vector3.LEFT * CHAIN_HALF if i == 1 else Vector3.RIGHT * HANDLE_HALF
		link.global_position += (anchor - link.to_global(pivot)).limit_length(.08)
		anchor = link.to_global(-pivot)
		var radius := link.global_position - global_position
		var goal := global_basis.x * (LINK_SPACING * i)
		var chord := (goal.rotated(Vector3.BACK, speed * dt) - goal) / dt
		var drive := linear_velocity + chord + (goal - radius) * 24 - link.linear_velocity
		link.apply_central_impulse(drive.limit_length(600 * dt) * link.mass)
		var bend := angle_difference(link.rotation.z, rotation.z + (PI if i == 2 else 0))
		link.angular_velocity.z = move_toward(link.angular_velocity.z, speed + bend * 16, 900 * dt)
	return speed


func _carry_hand() -> void:
	# Both hands wrap the load. Transfer the single load-bearing pin when
	# turning, otherwise the former lead arm pulls it back into the hips.
	var lead := holder.bodies.LowerArmL if holder.facing > 0 else holder.bodies.LowerArmR
	if lead != _hand:
		_hand = lead
		grip.node_a = NodePath()
		global_position = _hand.to_global(Vector3.DOWN * 21 * holder.PX)
		linear_velocity = _hand.linear_velocity
		grip.node_a = grip.get_path_to(_hand)


func drop() -> void:
	if not is_instance_valid(holder):
		return
	_detach()
	released.emit(linear_velocity)


func _detach() -> void:
	if kind == &"fish":
		collision_mask |= FIGHTER
	elif kind == &"staff" and is_instance_valid(_hand):
		global_position.z = _hand.global_position.z
	elif kind == &"nunchaku":
		for part in _parts:
			part.angular_damp = LOOSE_DAMP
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


func throw_prop(aim: Vector2, belly_throw := false) -> bool:
	if not is_instance_valid(holder):
		return false
	var direction := aim.normalized() if aim != Vector2.ZERO else Vector2(holder.facing, .14).normalized()
	var sign_x := signf(direction.x) if direction.x != 0 else float(holder.facing)
	var velocity := Vector3(direction.x, direction.y, 0) * throw_speed
	_detach()
	_thrown = true
	_belly_throw = belly_throw
	_struck.clear()
	if kind == &"shuriken":
		collision_layer = PROJECTILE
		_life = 2.0
	for part in _parts:
		part.linear_velocity = velocity
		_speeds[part] = velocity
	angular_velocity.z = sign_x * SPIN.get(kind, -5.0)
	if kind == &"staff":
		_staff_spin = angular_velocity.z
	released.emit(velocity)
	return true


func consume() -> bool:
	if kind != &"noodles" or not is_instance_valid(holder) or holder.health >= 100:
		return false
	holder.health += healing
	holder.audio_cue.emit(&"noodles", global_position)
	_detach()
	queue_free()
	return true


func _physics_process(dt: float) -> void:
	if mode_managed:
		# ThrowableMode owns the hand and writes a 15 m/s shot on
		# unfreeze. Leave inherited drop velocities and resets alone.
		if _was_carried and not freeze and is_equal_approx(linear_velocity.length(), 15.0):
			linear_velocity = linear_velocity.normalized() * throw_speed
			angular_velocity.z = signf(linear_velocity.x) * SPIN[kind]
		_was_carried = freeze
		return
	if _staff_spin != 0.0:
		# The fighter applies its generic staff spin after throw_prop().
		angular_velocity.z = _staff_spin
		_staff_spin = 0.0
	if _thrown and sleeping:
		_thrown = false
	if _life > 0:
		_life -= dt
		if _life <= 1e-6:
			_life = 0.0
			queue_free()
	if _grace > 0:
		_grace -= dt
		if _grace <= 1e-6:
			_grace = 0.0
			_exclude_source(false)
	if is_instance_valid(holder):
		if holder.knocked_down or holder.health == 0 or not is_instance_valid(_hand):
			drop()
		else:
			var speed: float
			if kind == &"nunchaku":
				speed = _spin_whip(dt)
			else:
				if kind in [&"crate", &"clay_pot", &"gold_pot"]:
					_carry_hand()
				# T 4810–4822, about 0.2 s to bring the shaft down to horizontal.
				var turn := angle_difference(rotation.z, _angle)
				speed = clampf(turn * 22.0, -16.0, 16.0)
				angular_velocity.z = move_toward(angular_velocity.z, speed, 450 * dt)
			if kind == &"fish":
				# Let the wrist clear nearby arms during the backswing. Enable
				# a single contact pass as the fish descends through the chest.
				var active := holder._weapon_clock >= 13 and holder._weapon_clock < 24
				if active != _swinging:
					_swinging = active
					if active:
						collision_mask |= FIGHTER
						_struck.clear()
						_cue(&"whoosh", global_position)
					else:
						collision_mask &= ~FIGHTER
			# A fresh pass can land after reversal or half a continuous turn.
			elif absf(speed) > 5 and (not _swinging or speed * _sweep_angle < 0 or absf(_sweep_angle) >= PI):
				# Keep the fractional step across consecutive half turns.
				_sweep_angle = fmod(_sweep_angle, PI) if _swinging and speed * _sweep_angle > 0 else 0.0
				_swinging = true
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
	if shattered_already or state.get_contact_count() == 0:
		return
	var impulse := 0.0
	var supported := false
	var strongest := 0.0
	var index := 0
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		if not supported and normal.y > .95 and not holder and absf(state.linear_velocity.y) < .25:
			# Contact friction stops sliding but a rounded rim can roll
			# indefinitely without slipping. Bleed the remaining spin.
			supported = true
			state.angular_velocity = state.angular_velocity.move_toward(Vector3.ZERO, 12.0 * state.step)
			if not fragments:
				return
		if not fragments:
			continue
		var normal_impulse := absf(state.get_contact_impulse(i).dot(normal))
		impulse += normal_impulse
		if normal_impulse > strongest or (normal_impulse == strongest and strongest > 0 \
				and _prefer_contact(state, i, index)):
			strongest = normal_impulse
			index = i
	if impulse < mass * .8:
		return
	var body := state.get_contact_collider_object(index) as Node3D
	var point := state.get_contact_local_position(index)
	var velocity := _speeds[self] - state.get_contact_collider_velocity_at_position(index)
	# The loose second clay pot survives a 12.60 m/s deck arrival.
	# For loose gold, exclude the rebound from the fracture impulse.
	# Thrown, wall, fighter and other prop impacts use the full manifold.
	if not _thrown and not holder and body is StaticBody3D and state.get_contact_local_normal(index).y > .9:
		if kind == &"clay_pot" and velocity.y >= -13.0:
			impulse = 0.0
		elif kind == &"gold_pot":
			impulse /= 1.0 + physics_material_override.bounce
	_resolve.call_deferred(body, point, velocity, impulse)


# Break equal-impulse ties independently of Jolt's manifold order.
static func _prefer_contact(state: PhysicsDirectBodyState3D, a: int, b: int) -> bool:
	var first := state.get_contact_collider_object(a) as Node3D
	var second := state.get_contact_collider_object(b) as Node3D
	if first != second:
		return first != null and (second == null or first.is_greater_than(second))
	var point := state.get_contact_local_position(a)
	var other := state.get_contact_local_position(b)
	if point != other:
		return point < other
	return state.get_contact_local_normal(a) < state.get_contact_local_normal(b)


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
	# Snapshot while Jolt is flushing. Resolve simultaneous hits in the same
	# tree order as fighter sweeps before a single-use projectile can retire.
	if _contacts.is_empty():
		_flush_contacts.call_deferred()
	_contacts.append(Contact.new(body, part, velocity))


func _flush_contacts() -> void:
	for i in range(_contacts.size() - 1, -1, -1):
		var hit := _contacts[i]
		if not is_instance_valid(hit.body) or not hit.body.is_inside_tree() \
				or not is_instance_valid(hit.part) or not hit.part.is_inside_tree():
			_contacts.remove_at(i)
	if _contacts.size() > 1:
		_contacts.sort_custom(Contact.precedes)
	for hit in _contacts:
		_resolve(hit.body, hit.point, hit.velocity, 0.0)
	_contacts.clear()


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
			if _hit_fighter(target, body, velocity):
				_cue(&"hit", body.global_position)
	if break_impulse > 0 and impulse >= break_impulse:
		shatter(impulse, velocity)
	elif _thrown and kind == &"shuriken":
		_cue(&"plastic_clack", point)
		queue_free()
	elif speed > 3:
		_cue(&"plastic_clack", point)


func _hit_fighter(target: ActiveRagdollFighter, body: Node3D, velocity: Vector3) -> bool:
	var side := signf(velocity.x)
	var ceramic := kind in [&"clay_pot", &"gold_pot"]
	var launch := Vector3(side * 2.4, 2.33 if ceramic else 2.8, 0) * H
	var tier := -1
	var slide := 0.0
	if kind == &"fish" and holder:
		# Launch away from the wielder even on the descending part of the arc.
		side = signf(target.pelvis.global_position.x - holder.pelvis.global_position.x)
		launch = Vector3(side * 5.6, 13.8, 0)
	elif kind == &"clay_pot" and _thrown and _belly_throw and target.grounded:
		# Only the belly-height push gives a short, planted recoil.
		# Direct ceramic hits retain the knockdown and supine recovery.
		ceramic = false
		tier = ActiveRagdollFighter.HitTier.LIGHT
		slide = side * 1.1
		launch = Vector3.RIGHT * slide
	elif kind == &"staff":
		if target.grounded and body.name.begins_with("Shin") and side != 0:
			tier = ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN
			launch = Vector3.RIGHT * side * 8.66
		elif _thrown:
			slide = clampf(mass * velocity.x * .45, -3.5, 3.5)
	var landed := target.receive_hit(_source, 10, launch, true, ceramic, tier, Vector3.ZERO, slide)
	if landed and kind == &"staff" and _thrown:
		# Use the contact snapshot, since Jolt has already arrested the tip.
		linear_velocity.x = -.30 * velocity.x
		angular_velocity.z = clampf(-velocity.x * .62, -12, 12)
	return landed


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
