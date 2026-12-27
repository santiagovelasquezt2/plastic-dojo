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
const STAFF_REACH := 1.318
const WHIP_SPEED := 3.4 * TAU
const HANDLE_HALF := .295
const LINK := .16
const CHAIN_HALF := LINK * .5
const LINK_SPACING := HANDLE_HALF + CHAIN_HALF
const LOOSE_DAMP := .35
const DROP_REGRAB_LOCKOUT := 0.30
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
	&"clay_pot": -6.8, &"gold_pot": -6.8, &"staff": -.84, &"fish": -8.0,
	&"crate": -2.38, &"nunchaku": -14.49, &"shuriken": -43.0,
}
# Share of the way from the belt to the floor. In reference a pot .28 down gives a
# back-fall (rAC 4015) and one .53 down a trip (rAC 3899). The cut is midway.
const TRIP_HEIGHT := -.4
const POT_BOUNCE := .45
const POT_FRICTION := .55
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
var braced := false
var shattered_already := false
var _source: ActiveRagdollFighter
var _hand: RigidBody3D
var _angle := 0.0
var _stroke_timeout := 0.0
var _spinning := false
var _grace := 0.0
var _thrown := false
var _belly_throw := false
var _release_point := Vector3.ZERO
var _release_speed := Vector3.ZERO
var _parts: Array[RigidBody3D] = []
var _speeds: Dictionary[RigidBody3D, Vector3] = {}
var _struck: Array[Node] = []
# A staff whirled in one direction may strike the same body again only after
# this long. A reversal is a new pass at once. A nunchaku has no such reversal:
# its chain shakes on contact, and each shake otherwise counted as a fresh pass
# (five debits in 0.2 s, emptying a full health bar in 1.2 s).
const WHIRL_REHIT := 0.65
var _since_hit := INF
var _socket_side := 1.0  # the holder's facing, eased
## The short fish swing pops a fighter after two frames of hitstun.
var short_swing := false
## A hard clay delivery folds a staggered target into a short roll.
var tumble_on_hit := false
var chest_carry := false
var sweep_drop := 0.0
var stop_on_contact := false
var _skimming := false
var _swinging := false
var _sweep_angle := 0.0
var _life := 0.0
var _deflected := false
var _grip_offset := 0.0
var _bend := 0.0
var _bend_rate := 0.0
static var _clay_rim_mat: StandardMaterial3D
var _scales: ShaderMaterial
var _was_carried := false
var _rim_offset := Vector3.ZERO
var _load_at := Vector3.INF  # hull from the holder's hip on the last tick
var _load_slip := Vector3.ZERO
var _slip_from := -1.0  # sling frame of the last hand-over
var _contacts: Array[Contact] = []
var _drop_lockout := 0.0
var _dropper: ActiveRagdollFighter = null
var _ends := PackedVector3Array()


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
	if kind == &"staff":
		$Model.scale = Vector3(1, .86, .86)
	if kind == &"clay_pot":
		# Match console Glade backlit ceramic rim separation against the dark tree trunk
		# (rAC f=3794–3802) without mutating the shared GLB material resource.
		var pot_mesh := $Model.get_node_or_null("Pot") as MeshInstance3D
		if pot_mesh and pot_mesh.mesh and pot_mesh.mesh.get_surface_count() > 0:
			if _clay_rim_mat == null:
				var base_mat := pot_mesh.get_active_material(0) as StandardMaterial3D
				if base_mat:
					_clay_rim_mat = base_mat.duplicate() as StandardMaterial3D
					_clay_rim_mat.rim_enabled = true
					_clay_rim_mat.rim = 0.60
					_clay_rim_mat.rim_tint = 0.35
					_clay_rim_mat.clearcoat_enabled = true
					_clay_rim_mat.clearcoat = 0.16
					_clay_rim_mat.clearcoat_roughness = 0.34
			if _clay_rim_mat:
				pot_mesh.material_override = _clay_rim_mat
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
			material.bounce = POT_BOUNCE
			material.friction = POT_FRICTION
		part.physics_material_override = material
	if mode_managed:
		part.collision_mask = WORLD
		return
	_parts.append(part)
	part.collision_mask = WORLD | FIGHTER | PROP | PICKUP
	# A crate wedged between two fighters can touch several limbs and
	# the floor at once. Truncating that set makes the fracture impulse
	# depend on the order in which Jolt reports the contacts.
	part.max_contacts_reported = 32 if kind == &"crate" else 8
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


# Project residual Jolt pin stretch before visual sync. Keep both hinge
# angles, including the independent free handle on the return stroke.
func _close_chain() -> void:
	var chain: RigidBody3D = $Chain
	var free: RigidBody3D = $FreeHandle
	var pin := to_global(Vector3.RIGHT * HANDLE_HALF)
	var link := chain.global_basis.x * LINK
	chain.global_position = pin + link * .5
	free.global_position = pin + link - free.global_basis.x * HANDLE_HALF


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
	if is_instance_valid(_dropper) and fighter == _dropper and _drop_lockout > 0.0:
		return false
	if fighter.health <= 0 or fighter.knocked_down or is_instance_valid(fighter.held_prop) \
			or is_instance_valid(fighter.grip) or is_instance_valid(fighter.carrying) \
			or is_instance_valid(fighter.held_by):
		return false
	_exclude_source(false)
	holder = fighter
	_source = fighter
	_socket_side = fighter.facing
	holder.held_prop = self
	_hand = holder.bodies.LowerArmL if holder.facing > 0 else holder.bodies.LowerArmR
	_exclude_source(true)
	_grace = 0.0
	_thrown = false
	if kind == &"clay_pot" and physics_material_override:
		physics_material_override.bounce = POT_BOUNCE
	_skimming = false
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
	_stroke_timeout = 0
	_spinning = false
	var anchor := _hand.to_global(Vector3.DOWN * 21.0 * fighter.PX)
	global_transform = Transform3D(Basis(Vector3.BACK, _angle), anchor)
	if kind == &"staff":
		# Keep the motor pivot on the palm at 42% of the shaft.
		# The visible two-hand lever follows the chest in _staff_socket.
		var length: float = $Collision.shape.height
		anchor.z += .14
		center_of_mass = Vector3.RIGHT * fighter.facing * (STAFF_GRIP - .5) * length
		global_position = anchor - center_of_mass
	elif kind in [&"clay_pot", &"gold_pot", &"crate"]:
		# Square up behind the load for a contested throw. Without an
		# opponent keep it low on the leading palm for turns and jumps.
		braced = false
		for other: ActiveRagdollFighter in get_tree().get_nodes_in_group(fighter.GROUP):
			if other != fighter and other.get_world_3d() == fighter.get_world_3d() and other.health > 0 \
					and (fighter.team < 0 or fighter.team != other.team):
				braced = true
				break
	elif kind == &"fish":
		collision_mask &= ~FIGHTER
	elif kind == &"nunchaku":
		_align_links()
	if kind in [&"fish", &"nunchaku"]:
		# A whip crossing the near side of a platform must not hook
		# the deck and drag the fist out of the shoulder socket.
		for part in _parts:
			part.collision_mask &= ~WORLD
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


# Move the capsule and mesh together relative to the palm pin. The fish
# pivots at its tail and the staff slides to centre during the windup.
func _set_grip_offset(offset: float) -> void:
	_grip_offset = offset
	$Collision.position.x = offset
	$Model.position.x = offset


# The physical wrist is the motor pivot. Solve the two-hand centre in
# chest space, then put the collider and the mesh on that same rigid axis.
func _staff_socket(dt: float) -> void:
	var chest := holder.bodies.Torso
	# Carry the shaft across the body when the holder turns round, no jump.
	_socket_side = lerpf(_socket_side, holder.facing, 1 - exp(-dt / .05))
	var side := _socket_side
	var pitch := rotation.z
	var steep := absf(sin(pitch))
	var centre := chest.global_position
	centre.x += side * (.07 + .16 * steep)
	centre.y += .035 - .055 * steep - sweep_drop
	centre.z += .26
	if (not holder._staff_turn or holder._weapon_clock < 0) and holder.action == &"":
		# On a rising diagonal, lead with the high cap clear of the brim.
		# On the move it crosses the body instead, where the rear hand can reach it.
		var ahead := 1 - .8 * holder._staff_run * (1 - holder.staff_lift)
		centre.x += (.17 * sin(2 * rotation.z) - side * .11 * steep) * ahead - side * .16 * steep * (1 - ahead)
		centre.z += .065 * steep
	# Fades by itself when a strike or throw takes over, so the shaft never jumps.
	centre.y += holder.STAFF_RISE * holder.staff_lift - holder.staff_drop * (1 - holder.staff_lift) * (1 - holder.STAFF_STEEP * steep)
	centre.z += .16 * holder.staff_lift
	if holder.action == &"throw":
		var pull := smoothstep(0, 4, holder.frame)
		var cast := smoothstep(4, 9, holder.frame)
		if holder._direction.y < -.95:
			centre.y -= .31 * cast
		else:
			centre.x += side * (-.22 * pull + .43 * cast)
			centre.y += .08 * (pull - cast)
	elif holder._weapon_clock >= 0:
		centre.x += .085 * sin(2 * pitch)
		centre.y += side * .06 * sin(2 * pitch)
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
		_spinning = kind == &"nunchaku" and not holder._whip_turn
		if kind != &"nunchaku" or holder._whip_turn or _stroke_timeout <= 0:
			# A load held by its rim hangs off the palms. Swing the hull outward.
			_angle = aim.angle() + (PI * .5 if _rim_offset != Vector3.ZERO else 0.0)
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
	# Drive tangentially and let the pins supply the centripetal force.
	# _close_chain removes residual stretch before each step.
	for i in range(1, _parts.size()):
		var link := _parts[i]
		var radius := link.global_position - global_position
		var goal := global_basis.x * (LINK_SPACING * i)
		var tangent := Vector3.BACK.cross(goal) * speed
		var drive := linear_velocity + tangent + (goal - radius) * 24 - link.linear_velocity
		link.apply_central_impulse(drive.limit_length(900 * dt) * link.mass)
		var bend := angle_difference(link.rotation.z, rotation.z + (PI if i == 2 else 0))
		link.angular_velocity.z = move_toward(link.angular_velocity.z, speed + bend * 24, 900 * dt)
	return speed


func _carry_hand() -> void:
	if chest_carry and braced and holder.action != &"throw":
		var left := holder.bodies.LowerArmL.to_global(Vector3.DOWN * 37 * holder.PX)
		var right := holder.bodies.LowerArmR.to_global(Vector3.DOWN * 37 * holder.PX)
		var middle := (left + right) * .5
		var lift := smoothstep(0, 12, holder._carry_clock)
		var chest := holder.bodies.Torso.global_position
		middle.x = chest.x + holder.facing * maxf(.47, (middle.x - chest.x) * holder.facing)
		middle.y = minf(middle.y, chest.y + .12)
		_rim_offset = to_local(middle) * lift
		_rim_offset.z = .38
		$Model.position = _rim_offset
		$Collision.position = _rim_offset
		_load_at = $Collision.global_position - holder.pelvis.global_position
		_slip_from = -1.0
		return
	if braced:
		if holder.action != &"throw" or _rim_offset == Vector3.ZERO:
			_load_at = $Collision.global_position - holder.pelvis.global_position
			_slip_from = -1.0
		if _rim_offset != Vector3.ZERO and holder.action == &"throw" and holder._throw_take == 0:
			# Roll the palm from the upper rim to the back of the load
			# as both arms extend, keeping shell and hull together.
			var late: float = holder.Combat.SLING_CAST if holder._slung else 0.0
			var push := smoothstep(5 + late, 8 + late, holder.frame)
			var height := _rim_height()
			var reach := Vector3(holder.facing * (height + 0.35), -0.09, 0)
			# Drawn back, the load hangs under the palm and trails it a little
			# instead of tipping ahead with the forearm.
			var trail := global_basis.inverse() * Vector3(-holder.facing * .2, -height, 0)
			var hang := (Vector3.DOWN * height).lerp(trail, smoothstep(0, 3, holder.frame))
			_rim_offset = hang.lerp(global_basis.inverse() * reach, push)
			if holder._slung:
				# After a turn the other palm takes the load. Start from where
				# it was carried and let it swing across, not jump.
				if (holder._lead_palm(self) or _slip_from < 0) and _load_at.is_finite():
					_load_slip = _load_at + holder.pelvis.global_position - to_global(_rim_offset)
					_slip_from = holder.frame
				if holder.frame < 5:
					_rim_offset += global_basis.inverse() * _load_slip * (1 - smoothstep(_slip_from, 5, holder.frame))
				_rim_offset += global_basis.inverse() * _wall_room(to_global(_rim_offset), height)
			_rim_offset.z = height + .01
			$Model.position = _rim_offset
			$Collision.position = _rim_offset
			_load_at = $Collision.global_position - holder.pelvis.global_position
		return
	# Both hands wrap the load. Transfer the single load-bearing pin when
	# turning, otherwise the former lead arm pulls it back into the hips.
	var lead := holder.bodies.LowerArmL if holder.facing > 0 else holder.bodies.LowerArmR
	if lead != _hand:
		_hand = lead
		grip.node_a = NodePath()
		global_position = _hand.to_global(Vector3.DOWN * 21 * holder.PX)
		linear_velocity = _hand.linear_velocity
		grip.node_a = grip.get_path_to(_hand)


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


func _rim_height() -> float:
	# Clay pot is built at 0.78 and gold pot at 0.88 of the base profile (Review 89).
	# Preserve palm-above-brim clearance with modest margin for carry bobbing.
	return .46 if kind == &"crate" else (.308 if kind == &"clay_pot" else .348)


## How far the drawn load has to stay forward so its hull clears a wall behind
## the thrower. Pressed into one, a pot breaks in the hands.
func _wall_room(hull: Vector3, radius: float) -> Vector3:
	var hip := holder.pelvis.global_position
	var from := Vector3(hip.x, hull.y, hip.z)
	var back := Vector3.LEFT * holder.facing
	var room := INF
	for level: float in [-.8, 0.0, .8]:  # a low or hanging wall meets only part of the hull
		var start := from + Vector3.UP * radius * level
		var hit := holder._cast_ray(start, start + back * 1.2, ActiveRagdollFighter.WORLD)
		if hit:
			room = minf(room, absf(hit.position.x - hip.x) - radius - .04)
	return -back * maxf(0, (hip.x - hull.x) * holder.facing - room)


# While braced, the pin is on the upper back rim. Keep the physical hull
# and shell together in front of the chest, with the opening under the
# hand. Return to the centre pivot and combat plane for free flight.
func seat_rim() -> void:
	if _rim_offset != Vector3.ZERO:
		return
	var height := _rim_height()
	# Keep smaller clay/gold vessels clear in front of the fighter sternum.
	_rim_offset = Vector3(0, -height, maxf(height + .01, .345))
	_load_slip = Vector3.ZERO
	_slip_from = -1.0
	# Turn the mouth or the strapped lid towards camera as the two
	# palms close. The solver keeps its planar pin and spin axis.
	for child: Node3D in [$Model, $Collision]:
		child.position += _rim_offset
		child.rotation.x = PI * .5


func _detach(keep_pivot := false) -> void:
	if kind == &"nunchaku":
		for part in _parts:
			part.angular_damp = LOOSE_DAMP
	if is_instance_valid(grip):
		grip.node_a = NodePath()
		grip.queue_free()
		grip = null
	if _rim_offset != Vector3.ZERO:
		for child: Node3D in [$Model, $Collision]:
			child.position -= _rim_offset
			child.rotation.x = 0
		if is_inside_tree():
			global_position += global_basis * Vector3(_rim_offset.x, _rim_offset.y, 0)
		_rim_offset = Vector3.ZERO
	var was_holder := holder
	if is_instance_valid(holder) and holder.held_prop == self:
		holder.held_prop = null
	if is_instance_valid(was_holder):
		_dropper = was_holder
		_drop_lockout = DROP_REGRAB_LOCKOUT
	for part in _parts:
		part.collision_mask |= WORLD
	if kind == &"staff":
		# A direct release has no time to recenter the grip. Keep the
		# same body origin and let Jolt use the actual shaft centroid.
		if not keep_pivot and is_inside_tree():
			var centre: Vector3 = $Collision.global_position
			$Collision.position = Vector3.ZERO
			$Model.position = Vector3.ZERO
			global_position = centre
		if is_instance_valid(_hand) and _hand.is_inside_tree():  # fighter teardown frees hands first
			global_position.z = _hand.global_position.z
		center_of_mass_mode = CENTER_OF_MASS_MODE_AUTO
		collision_mask |= FIGHTER
	elif _grip_offset != 0.0:
		_set_grip_offset(0)
	if kind == &"fish":
		collision_mask |= FIGHTER
		center_of_mass_mode = CENTER_OF_MASS_MODE_AUTO
		_scales.set_shader_parameter("held", false)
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
	_detach(kind == &"staff" and holder.action != &"throw")
	_thrown = true
	_belly_throw = belly_throw
	_release_point = global_position
	_release_speed = velocity
	if kind == &"clay_pot":
		physics_material_override.bounce = 0.0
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
	if _drop_lockout > 0.0:
		_drop_lockout = maxf(0.0, _drop_lockout - dt)
		if _drop_lockout <= 0.0:
			_dropper = null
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
	if _skimming and not _struck.is_empty() and absf(linear_velocity.x) < .2:
		collision_mask |= FIGHTER
		_skimming = false
	if (_thrown or _deflected) and sleeping:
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
	_since_hit += dt
	if is_instance_valid(holder):
		if holder.knocked_down or holder.health == 0 or not is_instance_valid(_hand):
			drop()
		else:
			if kind == &"nunchaku":
				_close_chain()
			if kind == &"staff":
				_staff_socket(dt)
			elif kind == &"fish" and holder.action == &"throw":
				_set_grip_offset(move_toward(_grip_offset, 0, 3.0 * dt))
			elif kind in [&"crate", &"clay_pot", &"gold_pot"]:
				_carry_hand()
				if holder._sticks_live() and holder._arm_aim == Vector2.ZERO:
					_angle = 0.0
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
				var hinge := linear_velocity + Vector3.BACK.cross(global_basis.x * HANDLE_HALF) * speed
				var link := chain.angular_velocity.cross(chain.global_basis.x * LINK)
				chain.linear_velocity = hinge + link * .5
				free.linear_velocity = hinge + link - free.angular_velocity.cross(free.global_basis.x * HANDLE_HALF)
			if holder._weapon_pause > 0:
				speed = 0
				angular_velocity.z = 0
			elif _spinning:
				speed = _spin_whip(dt)
			else:
				angular_velocity.z = move_toward(angular_velocity.z, speed, (1050 if whip else 450) * dt)
			if kind == &"fish":
				# Let the wrist clear nearby arms during the backswing. Enable
				# a single contact pass as the fish descends through the chest.
				# A lateral flick can reverse into a second light strike.
				# Loading from vertical commits to a single launch.
				var start := 23 if short_swing else 13
				var active := holder._weapon_clock >= start and holder._weapon_clock < start + 11
				if holder._whip_cross:
					active = holder._weapon_clock >= 5 and holder._weapon_clock < 19
				if whip:
					active = holder._weapon_clock >= 36 and holder._weapon_clock <= 40
				if active != _swinging:
					_swinging = active
					if active:
						# Full turns use the bent cheek sweep instead of rigid contacts.
						if not whip:
							collision_mask |= FIGHTER
						_struck.clear()
						_cue(&"whoosh", global_position)
					else:
						collision_mask &= ~FIGHTER
			# A fresh pass can land after reversal or half a continuous turn.
			elif absf(speed) > 5 and (not _swinging or speed * _sweep_angle < 0 or absf(_sweep_angle) >= PI):
				# Keep the fractional step across consecutive half turns.
				var whirling := kind == &"nunchaku" or kind == &"staff" and _swinging and speed * _sweep_angle > 0
				_sweep_angle = fmod(_sweep_angle, PI) if _swinging and speed * _sweep_angle > 0 else 0.0
				_swinging = true
				# One full turn may reverse or pass through PI without a new stroke.
				if not (whirling and _since_hit < WHIRL_REHIT) and not (kind == &"staff" and holder._staff_turn):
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
	if kind == &"staff":
		_catch_ends()
	for part in _parts:
		_speeds[part] = part.linear_velocity


# Continuous detection sweeps the centre, not the spin. A staff that lands on
# one tip can whip the other through a one-sided deck within a tick. Sweep both
# tips and stop one that crossed a top face. Rising through a deck stays free.
func _catch_ends() -> void:
	if holder or freeze:
		_ends.clear()
		return
	var centre: Vector3 = $Collision.global_position
	var reach := global_basis.x * STAFF_REACH
	var ends := PackedVector3Array([centre + reach, centre - reach])
	var lift := 0.0
	# Feet can press a resting staff into the floor. That is a shove, not a spin;
	# lifting it back out against the feet would keep it bouncing forever.
	var pressed := get_colliding_bodies().any(func(body: Node) -> bool: return body.get_parent() is ActiveRagdollFighter)
	if _ends.size() == 2 and not sleeping and not pressed:
		var space := get_world_3d().direct_space_state
		for i in 2:
			if ends[i].y >= _ends[i].y:
				continue
			var query := PhysicsRayQueryParameters3D.create(_ends[i], ends[i], WORLD, [get_rid()])
			query.hit_back_faces = false
			var hit := space.intersect_ray(query)
			# A shaft hanging below the deck may drop its raised tip back through.
			if not hit or hit.normal.y < .55 or (centre - hit.position).dot(hit.normal) <= 0:
				continue
			lift = maxf(lift, hit.position.y + .042 / hit.normal.y - ends[i].y)
			var arm := ends[i] - centre
			var closing: float = (linear_velocity + angular_velocity.cross(arm)).dot(hit.normal)
			if closing < 0:
				var turn: float = arm.cross(hit.normal).z
				var push: Vector3 = hit.normal * -closing / (1.0 / mass + turn * turn * get_inverse_inertia_tensor().z.z)
				apply_impulse(push, ends[i] - global_position)
	if lift > 0:
		global_position.y += lift
		for i in 2:
			ends[i].y += lift
	_ends = ends


func _cue(id: StringName, point: Vector3) -> void:
	combat_cue.emit(id, point)
	if is_instance_valid(_source):
		_source.combat_cue.emit(id, point)


# The manifold can have several points on one rim. Sum their normal
# impulses once per step so a flat landing and an edge hit use the same units.
# Jolt rates each manifold as if it alone stopped the body. Where two static
# faces lie under one landing (a deck on rock, a roof on its house, the joint of
# two floor slabs) the same stop would count twice, so only the hardest of the
# static faces that push the same way counts.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if shattered_already or state.get_contact_count() == 0:
		return
	# The hands scrape a load off the floor. That is not a drop onto it.
	var scooped := is_instance_valid(holder) and holder._scoop > 0
	var impulse := 0.0
	var supported := false
	var strongest := 0.0
	var index := 0
	var faces := {} # static collider and shape -> [normal, impulse]
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		if stop_on_contact and _thrown and state.get_contact_collider_object(i) is StaticBody3D:
			_thrown = false
			state.linear_velocity *= .3
			state.angular_velocity.z *= .25
		if kind == &"staff" and _thrown and _struck.is_empty() and normal.y > .85 \
				and state.get_contact_collider_object(i) is StaticBody3D:
			_skimming = true
		if not supported and normal.y > .95 and not holder and absf(state.linear_velocity.y) < .25:
			# Contact friction stops sliding but a rounded rim can roll
			# indefinitely without slipping. Bleed the remaining spin gently so
			# loose pots roll a short distance before settling.
			supported = true
			var roll_bleed := 6.0 if kind in [&"clay_pot", &"gold_pot"] else 12.0
			state.angular_velocity = state.angular_velocity.move_toward(Vector3.ZERO, roll_bleed * state.step)
			if not fragments:
				return
		if not fragments or (scooped and state.get_contact_collider_object(i) is StaticBody3D
				and not state.get_contact_collider_object(i) is AnimatableBody3D):
			continue
		var normal_impulse := absf(state.get_contact_impulse(i).dot(normal))
		if state.get_contact_collider_object(i) is StaticBody3D:
			var face: Array = faces.get_or_add([state.get_contact_collider(i), state.get_contact_collider_shape(i)], [normal, 0.0])
			face[1] += normal_impulse
		else:
			impulse += normal_impulse
		if normal_impulse > strongest or (normal_impulse == strongest and strongest > 0 \
				and _prefer_contact(state, i, index)):
			strongest = normal_impulse
			index = i
	var counted: Array[Vector3] = []
	var hardest := faces.values()
	hardest.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for face: Array in hardest:
		if counted.all(func(normal: Vector3) -> bool: return normal.dot(face[0]) < 0.9):
			counted.append(face[0])
			impulse += face[1]
	# A thrown clay rim fractures on first fighter contact, including a
	# glancing brush that contributes little to the normal impulse.
	if kind == &"clay_pot" and _thrown:
		var victim := -1
		for i in state.get_contact_count():
			var limb := state.get_contact_collider_object(i) as Node3D
			if limb and limb.get_parent() is ActiveRagdollFighter and limb.get_parent() != _source:
				if victim == -1 or _prefer_contact(state, i, victim):
					victim = i
		if victim != -1:
			index = victim
			impulse = maxf(impulse, break_impulse)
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
	if body:
		_resolve_later.call_deferred(body.get_instance_id(), point, velocity, impulse)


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
		if not is_instance_valid(hit.body) or not _in_play(hit.body) \
				or not is_instance_valid(hit.part) or not hit.part.is_inside_tree():
			_contacts.remove_at(i)
	if _contacts.size() > 1:
		_contacts.sort_custom(Contact.precedes)
	for hit in _contacts:
		_resolve(hit.body, hit.point, hit.velocity, 0.0)
	_contacts.clear()


# The struck body can be freed before the deferred call runs, and a freed object
# cannot be passed to a typed argument. Look it up by id instead.
func _resolve_later(id: int, point: Vector3, velocity: Vector3, impulse: float) -> void:
	var body := instance_from_id(id) as Node3D
	if body and _in_play(body):
		_resolve(body, point, velocity, impulse)


# A fighter that returns is a new node, and the final bell takes all bodies out
# of the physics space. A blow deferred across that boundary is void.
static func _in_play(body: Node3D) -> bool:
	return body.is_inside_tree() and (not body is PhysicsBody3D
			or PhysicsServer3D.body_get_space(body.get_rid()).is_valid())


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
			_since_hit = 0.0
			if _hit_fighter(target, body, velocity, point):
				if kind in [&"staff", &"fish", &"nunchaku", &"shuriken"]:
					if holder:
						holder._weapon_pause = 2.0
					# Keep the gameplay hit for replays and feedback. The
					# second cue changes only the just-created flash.
					_cue(&"hit", point)
					_source.combat_cue.emit(&"weapon_hit", point)
				elif tumble_on_hit or chest_carry or kind in [&"clay_pot", &"gold_pot"]:
					var vfx_point := point
					if kind in [&"clay_pot", &"gold_pot"]:
						# Anchor pot shatter wash around victim torso/head (slightly toward
						# the incoming pot side) to match reference rAC pot hit f29/f31.
						var torso := target.bodies.Torso.global_position
						var chest := torso.lerp(target.bodies.Head.global_position, 0.18)
						var dx := clampf((point.x - chest.x) * 0.25, -0.14, 0.14)
						vfx_point = Vector3(chest.x + dx, maxf(point.y, chest.y), chest.z)
					_cue(&"hit", vfx_point)
					_source.combat_cue.emit(&"pot_hit", vfx_point)
				else:
					_cue(&"hit", body.global_position)
	if break_impulse > 0 and impulse >= break_impulse:
		shatter(impulse, velocity)
	elif _thrown and kind == &"shuriken":
		_cue(&"plastic_clack", point)
		queue_free()
	elif speed > 3:
		_cue(&"plastic_clack", point)


func _hit_fighter(target: ActiveRagdollFighter, body: Node3D, velocity: Vector3, point: Vector3) -> bool:
	var side := signf(velocity.x)
	var belt := target.pelvis.global_position.y
	var reach := point.y
	if kind == &"clay_pot" and _thrown and absf(_release_speed.x) > 1:
		# The first touch is seen up to a tick late and after the pot has slid along
		# a limb. Its free arc at the front of the body is the same at 60 and 120 Hz.
		var front := target.pelvis.global_position.x - side * .35
		var t := maxf(0, (front - _release_point.x) / _release_speed.x)
		reach = _release_point.y + _release_speed.y * t - .5 * GRAVITY[kind] * t * t
	var height := (reach - belt) / maxf(belt - target._ground_y, .1)
	var ceramic := kind in [&"clay_pot", &"gold_pot"]
	var launch := Vector3(side * 2.4, 2.33 if ceramic else 2.8, 0) * H
	var tier := -1
	var slide := 0.0
	var slap := kind == &"fish" and holder and holder._whip_turn
	if slap:
		launch = Vector3(holder.facing * -.45, 14.6, 0)
	elif kind == &"fish" and holder and not holder._whip_cross:
		# Launch away from the wielder even on the descending part of the arc.
		side = signf(target.pelvis.global_position.x - holder.pelvis.global_position.x)
		launch = Vector3(side * 5.6, 13.8, 0)
		if short_swing:
			return target.receive_pop(_source, 10, Vector3(side * 4.75, 15.25, 0))
	elif kind == &"clay_pot" and _thrown and _belly_throw and target.grounded:
		if chest_carry:
			var transfer := clampf(absf(velocity.x) * mass * 1.8 / target._mass, .5, 3.5)
			return target.receive_hit(_source, 10, Vector3.RIGHT * side * transfer, true, false,
					ActiveRagdollFighter.HitTier.LIGHT, Vector3.ZERO, side * 4.25)
		# Reference takes the target off its feet in all three clear throws. A pot at
		# the knees trips it into a low tumble (rAC 3904). A higher one puts it on
		# its back (rAC 3801, 4019), as a direct throw does.
		# A beaten fighter always takes the full knockback.
		if (tumble_on_hit or height < TRIP_HEIGHT) and target.health > 10:
			return target.receive_pop(_source, 10, Vector3(side * 1.5, 2.45, 0), true)
		# A broken guard staggers, as it does against every other strike.
		ceramic = not target._blocking((_source.pelvis.global_position - target.pelvis.global_position).normalized())
	elif kind == &"staff":
		if _skimming and target.grounded:
			tier = ActiveRagdollFighter.HitTier.LIGHT
			slide = side * .22
			launch = Vector3.RIGHT * slide
		elif target.grounded and body.name.begins_with("Shin") and side != 0:
			tier = ActiveRagdollFighter.HitTier.SWEEP_KNOCKDOWN
			launch = Vector3.RIGHT * side * 8.66
		elif _thrown:
			slide = clampf(mass * velocity.x * .45, -3.5, 3.5)
	var landed := target.receive_hit(_source, 10, launch, true, ceramic, tier, Vector3.ZERO, slide)
	if landed and slap and target.health > 0:
		# The cheek comes down over the far shoulder.
		target.facing = holder.facing
		target._tumble(holder.facing * 14.0)
	if landed and _skimming:
		# The tip slides through to the feet. Its momentum has already
		# been spent on the ground so it cannot trip the same fighter.
		collision_mask &= ~FIGHTER
		linear_velocity.x = side * 5.6
		angular_velocity.z = side * .8
	elif landed and kind == &"staff" and _thrown and not _deflected:
		_deflected = true
		if stop_on_contact:
			_thrown = false
		collision_mask &= ~FIGHTER
		# Use the contact snapshot, since Jolt has already arrested the tip.
		linear_velocity = Vector3(-.30 * velocity.x, -2.8, 0)
		angular_velocity.z = clampf(-velocity.x * .62, -12, 12)
	return landed


func shatter(impulse: float, incoming := Vector3.ZERO) -> bool:
	if shattered_already or not fragments or break_impulse <= 0 or impulse < break_impulse:
		return false
	shattered_already = true
	_detach()
	var debris := Debris.new()
	get_parent().add_child(debris)
	debris.scatter(fragments, global_transform, incoming, kind == &"crate", chest_carry, kind == &"gold_pot")
	if contents:
		var item := contents.instantiate() as Node3D
		item.transform = _contents_pose(item)
		get_parent().add_child(item)
	_cue(&"plastic_clack", global_position)
	shattered.emit(global_position, impulse)
	queue_free()
	return true


# The open nunchaku is longer than the crate. Lay it level across the middle and
# slide it off a nearby wall, so no handle starts inside the floor or the wall.
func _contents_pose(item: Node3D) -> Transform3D:
	if not item is WeaponProp or item.kind != &"nunchaku":
		return transform
	var half := LINK_SPACING + HANDLE_HALF
	var centre := global_position
	var space := get_world_3d().direct_space_state
	var shift := 0.0
	var walls := 0
	for side in [-1.0, 1.0]:
		var query := PhysicsRayQueryParameters3D.create(centre, centre + Vector3.RIGHT * side * half, WORLD, [get_rid()])
		query.hit_back_faces = false
		var hit := space.intersect_ray(query)
		if hit:
			shift += hit.position.x - side * half - centre.x
			walls += 1
	# Between two close walls the chain cannot fit. Split the overlap evenly.
	if walls > 0:
		centre.x += shift / walls
	var pose := Transform3D(Basis.IDENTITY, centre + Vector3.LEFT * LINK_SPACING)
	return (get_parent() as Node3D).global_transform.affine_inverse() * pose if get_parent() is Node3D else pose


func _exit_tree() -> void:
	if is_instance_valid(holder) and holder.held_prop == self:
		holder.held_prop = null
