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
const LINK := .16
const HANDLE := .59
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
var _grace := 0.0
var _thrown := false
var _parts: Array[RigidBody3D] = []
var _speeds: Dictionary[RigidBody3D, Vector3] = {}
var _struck: Array[Node] = []
var _swinging := false
var _sweep_angle := 0.0
var _life := 0.0
var _deflected := false
var _grip_offset := 0.0
var _bend := 0.0
var _bend_rate := 0.0
var _scales: ShaderMaterial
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
	if kind == &"fish":
		var mesh := $Model.get_node("Fish") as MeshInstance3D
		var paint := mesh.get_active_material(0) as StandardMaterial3D
		_scales = ShaderMaterial.new()
		_scales.shader = preload("res://scripts/props/fish_flex.gdshader")
		_scales.set_shader_parameter("scales", paint.albedo_texture)
		_scales.set_shader_parameter("finish", paint.roughness_texture)
		mesh.material_override = _scales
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
		_pin(self, chain, to_global(Vector3.RIGHT * .295))
		_pin(chain, tip, to_global(Vector3.RIGHT * (HANDLE * .5 + LINK)))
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
		part.angular_damp = .35
	_speeds[part] = part.linear_velocity


func _align_links() -> void:
	$Chain.global_transform = global_transform.translated_local(Vector3.RIGHT * (.5 * (HANDLE + LINK)))
	$FreeHandle.global_transform = global_transform.translated_local(Vector3.RIGHT * (HANDLE + LINK))
	$FreeHandle.rotate_object_local(Vector3.BACK, PI)


# Project residual Jolt pin stretch before visual sync. Keep both hinge
# angles, including the independent free handle on the return stroke.
func _close_chain() -> void:
	var chain: RigidBody3D = $Chain
	var free: RigidBody3D = $FreeHandle
	var pin := to_global(Vector3.RIGHT * (HANDLE * .5))
	var link := chain.global_basis.x * LINK
	chain.global_position = pin + link * .5
	free.global_position = pin + link - free.global_basis.x * (HANDLE * .5)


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
	_angle = PI if fighter.facing < 0 and kind in [&"nunchaku", &"fish"] else 0.0
	if kind == &"staff":
		# The two palms guide one rigid lever. Query the fighting plane
		# for contacts instead of wedging the trailing cap in the deck.
		collision_mask &= ~(WORLD | FIGHTER)
		center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Vector3.ZERO
		_deflected = false
		$Collision.position = Vector3.ZERO
		$Model.position = Vector3.ZERO
	if kind == &"fish":
		# Drive rotation about the narrow tail, leaving the palm pin neutral.
		center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Vector3.ZERO
		_set_grip_offset(.285)
		_scales.set_shader_parameter("held", true)
	var anchor := _hand.to_global(Vector3.DOWN * 21.0 * fighter.PX)
	global_transform = Transform3D(Basis(Vector3.BACK, _angle), anchor)
	if kind == &"nunchaku":
		_align_links()
	if kind in [&"fish", &"nunchaku"]:
		# A whip crossing the near side of a platform must not hook
		# the deck and drag the fist out of the shoulder socket.
		for part in _parts:
			part.collision_mask &= ~WORLD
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


# In hand the origin is the pin. Shift the whole capsule with its mesh.
# Slide the grip to centre during windup so launch starts at the hand.
func _set_grip_offset(offset: float) -> void:
	_grip_offset = offset
	$Collision.position.x = offset
	$Model.position.x = offset


# The physical wrist is the motor pivot. Solve the two-hand centre in
# chest space, then put the collider and the mesh on that same rigid axis.
func _staff_socket() -> void:
	var chest := holder.bodies.Torso
	var side := holder.facing
	var pitch := rotation.z * side
	var steep := absf(sin(pitch))
	var centre := chest.global_position
	centre.x += side * (.07 + .16 * steep)
	centre.y += .035 - .055 * steep
	centre.z += .26
	if (not holder._staff_turn or holder._weapon_clock < 0) and holder.action == &"":
		# On a rising diagonal, lead with the high cap clear of the brim.
		centre.x += .17 * sin(2 * rotation.z) - side * .11 * steep
		centre.z += .065 * steep
	if holder.action == &"throw":
		var pull := smoothstep(0, 4, holder.frame)
		var cast := smoothstep(4, 9, holder.frame)
		if holder._direction.y < -.95:
			centre.y -= .31 * cast
		else:
			centre.x += side * (-.22 * pull + .43 * cast)
			centre.y += .08 * (pull - cast)
	elif holder._weapon_clock >= 0:
		centre.x += side * .085 * sin(2 * pitch)
		centre.y += .06 * sin(2 * pitch)
	var offset := to_local(centre)
	$Collision.position = offset
	$Model.position = offset


func _flex(dt: float) -> void:
	var target := clampf(-angular_velocity.z * .058, -.77, .77)
	# Critically bounded wrist spring, with a small overshoot at reversal.
	_bend_rate += ((target - _bend) * 1100 - 38 * _bend_rate) * dt
	_bend = clampf(_bend + _bend_rate * dt, -.84, .84)
	_scales.set_shader_parameter("bend", _bend)


## A nonzero stick changes the target angle. The free handle always simulates.
func swing(aim: Vector2) -> void:
	if is_instance_valid(holder) and aim.length_squared() > .04:
		_angle = aim.angle()


# During a full swing the fish can pass over the opponent twice. Test
# the cheek only on the power stroke. Its bend follows the shader chord.
func _slap() -> void:
	if holder._weapon_clock < 36 or holder._weapon_clock > 40 or holder._weapon_pause > 0:
		return
	var axis := global_basis.x.rotated(Vector3.BACK, _bend * .37)
	var start := global_position + axis * .28
	var end := global_position + axis * .73
	for target: ActiveRagdollFighter in holder.sweep_fighters(start, end, .18):
		var chest := target.bodies.Torso
		var point := Geometry3D.get_closest_point_to_segment(chest.global_position, start, end)
		if point.distance_to(chest.global_position) > .43:
			continue
		var velocity := linear_velocity + angular_velocity.cross(point - global_position)
		_resolve(chest, point, velocity - chest.linear_velocity, 0)
		if not holder:
			return


func drop() -> void:
	if not is_instance_valid(holder):
		return
	_detach()
	released.emit(linear_velocity)


func _detach(keep_pivot := false) -> void:
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.queue_free()
		grip = null
	if is_instance_valid(holder) and holder.held_prop == self:
		holder.held_prop = null
	for part in _parts:
		part.collision_mask |= WORLD
	if kind == &"staff":
		# A direct release has no time to recenter the grip. Keep the
		# same body origin and let Jolt use the actual shaft centroid.
		if not keep_pivot:
			var centre: Vector3 = $Collision.global_position
			$Collision.position = Vector3.ZERO
			$Model.position = Vector3.ZERO
			global_position = centre
		center_of_mass_mode = CENTER_OF_MASS_MODE_AUTO
		collision_mask |= FIGHTER
	elif _grip_offset != 0.0:
		_set_grip_offset(0)
	if kind == &"fish":
		set_collision_mask_value(3, true)
		center_of_mass_mode = CENTER_OF_MASS_MODE_AUTO
		_scales.set_shader_parameter("held", false)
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
	_detach(kind == &"staff" and holder.action != &"throw")
	_thrown = true
	_struck.clear()
	if kind == &"shuriken":
		collision_layer = PROJECTILE
		_life = 2.0
	for part in _parts:
		part.linear_velocity = velocity
		_speeds[part] = velocity
	angular_velocity.z = sign_x * SPIN.get(kind, -5.0)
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
	if _scales:
		_flex(dt)
	if mode_managed:
		# ThrowableMode owns the hand and writes a 15 m/s shot on
		# unfreeze. Leave inherited drop velocities and resets alone.
		if _was_carried and not freeze and is_equal_approx(linear_velocity.length(), 15.0):
			linear_velocity = linear_velocity.normalized() * throw_speed
			angular_velocity.z = signf(linear_velocity.x) * SPIN[kind]
		_was_carried = freeze
		return
	if _thrown and sleeping:
		_thrown = false
		if _deflected:
			_deflected = false
			collision_mask |= FIGHTER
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
			if kind == &"nunchaku":
				_close_chain()
			if kind == &"fish":
				set_collision_mask_value(3, not (holder._whip_turn and holder._weapon_clock >= 0))
			if kind == &"staff":
				_staff_socket()
			elif kind == &"fish" and holder.action == &"throw":
				_set_grip_offset(move_toward(_grip_offset, 0, 3.0 * dt))
			# T 4810–4822, about 0.2 s to bring the shaft down to horizontal.
			var turn := angle_difference(rotation.z, _angle)
			var whip := kind in [&"fish", &"nunchaku"] and holder._whip_turn and holder._weapon_clock >= 0
			var speed := clampf(turn * 44, -29, 29) if whip else clampf(turn * 22, -16, 16)
			if kind == &"staff" and (not holder._staff_turn or holder._weapon_clock < 0) and holder.action == &"":
				speed = clampf(turn * 36, -23, 23)
			if whip and kind == &"nunchaku":
				# Drive the two hinges toward extension with a lagging
				# angle. The pins set the reach even during reversals.
				var chain: RigidBody3D = $Chain
				var free: RigidBody3D = $FreeHandle
				var out := rotation.z - speed * .018
				var bend := angle_difference(chain.rotation.z, out)
				var lag := angle_difference(free.rotation.z + PI, out - speed * .027)
				chain.angular_velocity.z = clampf(bend * 32, -28, 28)
				free.angular_velocity.z = clampf(lag * 28, -26, 26)
				# Match the linear speed at each pin. A spin-only motor
				# fights the constraint and leaves the cap hanging low.
				var hinge := linear_velocity + Vector3.BACK.cross(global_basis.x * (.5 * HANDLE)) * speed
				var link := chain.angular_velocity.cross(chain.global_basis.x * LINK)
				chain.linear_velocity = hinge + link * .5
				free.linear_velocity = hinge + link - free.angular_velocity.cross(free.global_basis.x * (.5 * HANDLE))
			if holder._weapon_pause > 0:
				speed = 0
				angular_velocity.z = 0
			angular_velocity.z = move_toward(angular_velocity.z, speed, (1050 if whip else 450) * dt)
			# A fresh pass can land after reversal or half a continuous turn.
			if absf(speed) > 5 and (not _swinging or speed * _sweep_angle < 0 or absf(_sweep_angle) >= PI):
				# Keep the fractional step across consecutive half turns.
				_sweep_angle = fmod(_sweep_angle, PI) if _swinging and speed * _sweep_angle > 0 else 0.0
				_swinging = true
				# The fish crosses PI and rebounds in one measured slap.
				if not (kind == &"fish" and holder._whip_turn) and not (kind == &"staff" and holder._staff_turn):
					_struck.clear()
				_cue(&"whoosh", global_position)
			elif absf(speed) < 1 and holder._weapon_pause <= 0:
				_swinging = false
			if _swinging:
				_sweep_angle += angular_velocity.z * dt
	if holder and kind == &"fish" and holder._whip_turn and holder._weapon_clock >= 0:
		_slap()
	if is_instance_valid(_source) and (holder or _thrown):
		if kind == &"staff" and (absf(angular_velocity.z) > 6 or linear_velocity.length() > 10):
			var shape: CollisionShape3D = $Collision
			var tip := global_basis.x * 1.32
			_source.moving_cue.emit(&"staff_trail", shape.global_position + tip, self)
			_source.moving_cue.emit(&"staff_trail", shape.global_position - tip, shape)
		elif kind == &"nunchaku" and $FreeHandle.linear_velocity.length() > 5:
			_source.moving_cue.emit(&"whip_trail", $FreeHandle.to_global(Vector3.LEFT * .29), self)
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
	if holder and kind == &"fish" and holder._whip_turn and holder._weapon_clock >= 0:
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
	var hit := Contact.new(body, part, velocity)
	if body is RigidBody3D and kind in [&"staff", &"nunchaku", &"fish", &"shuriken"]:
		var shape := part.get_node("Collision") as CollisionShape3D
		var closest := shape.global_position
		if shape.shape is CapsuleShape3D:
			var extent := (shape.shape as CapsuleShape3D).height * .5
			var axis := shape.global_basis.y
			closest += axis * clampf(axis.dot(body.global_position - closest), -extent, extent)
		hit.point = closest
	_contacts.append(hit)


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
			var ceramic := kind in [&"clay_pot", &"gold_pot"]
			var launch := Vector3(signf(velocity.x)*2.4, 2.33 if ceramic else 2.8, 0) * H
			var slap := kind == &"fish" and holder and holder._whip_turn and holder._weapon_clock >= 0
			if slap:
				launch = Vector3(holder.facing * -.45, 14.6, 0)
			if target.receive_hit(_source, 10, launch, true, ceramic):
				if slap and target.health > 0:
					# The cheek comes down on the far shoulder. Counter the
					# usual backward roll with a couple about the mass centre.
					target.facing = holder.facing
					target._tumble(holder.facing * 14.0)
				if kind == &"staff" and _thrown and not _deflected:
					# The first contact expends the throw. Let the staff
					# fall past the fighters until it comes to rest.
					_deflected = true
					collision_mask &= ~FIGHTER
					linear_velocity = Vector3(-signf(velocity.x) * 1.6, -2.8, 0)
					angular_velocity.z = -signf(velocity.x) * 5.2
				if kind in [&"staff", &"fish", &"nunchaku", &"shuriken"]:
					if holder:
						holder._weapon_pause = 2.0
					# Keep the gameplay hit for replays and feedback. The
					# second cue changes only the just-created flash.
					_cue(&"hit", point)
					_source.combat_cue.emit(&"weapon_hit", point)
				else:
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
