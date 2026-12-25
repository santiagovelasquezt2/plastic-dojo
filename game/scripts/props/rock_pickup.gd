class_name RockPickup
extends Node3D
## Throwable Rock (wpn_rock, GAP-284): a chunky faceted grey toy boulder.
##
## The rock owns its ballistics and does not use a RigidBody3D. Every step is
## cut into fixed sub-steps of at most 1/240 s, so the 60 Hz and 120 Hz
## trajectories are the same. Fighters and stages are found with space queries.
##
## Numbers. docs/physics/prototype_breakage_params.md gives wpn_rock.xml:
## m=40, r=30, inflictDamage=20, hold=0. The helmet in the same set does 10 and
## the reference clay pot does 10 here, so the rock does twice a pot. Speed, gravity
## and bounce are estimates for "heavy": slower and steeper than the pot.
signal picked_up(holder_id: int)
signal released(velocity: Vector3)
## Every contact that is more than a settle. `body` can be a stage or a limb.
signal struck(body: Node3D, point: Vector3, speed: float, impact: Dictionary)
signal combat_cue(kind: StringName, point: Vector3)
signal shattered(point: Vector3)
signal despawned(reason: StringName)

enum State { LOOSE, HELD, FLYING, RESTING, GONE }

const GROUP := &"rock_pickups"
const KIND := &"wpn_rock"
const WORLD := 1
const PLATFORM := 2
const FIGHTER := 4

const RADIUS := 0.16
const MASS := 2.6
## Pot 21.56, world 20. The boulder drops harder than both.
const GRAVITY := 24.0
## Suggested launch speed for the thrower. Pot 16.75, crate 12.0.
const THROW_SPEED := 12.5
const RESTITUTION := 0.32
## Part of the slide speed that one bounce removes.
const BOUNCE_FRICTION := 0.4
## Normal speed below this does not rebound.
const BOUNCE_MIN_SPEED := 1.2
const ROLL_DECEL := 10.0
const REST_SPEED := 0.15
const SUB_STEP := 1.0 / 240.0
## Gap kept at a contact. Jolt's cast_motion ignores a body that the shape
## already touches.
const SKIN := 0.002

## Below this a contact does no damage. Same gate as WeaponProp.
const MIN_HIT_SPEED := 3.0
const FULL_HIT_SPEED := 9.0
## A hit at this speed or more uses one unit of the impact budget.
## (CharacterConfig_03 impactVelocityWeapon "insane" tier is 6.0.)
const HARD_HIT_SPEED := 6.0
const SHATTER_SPEED := 22.0
const MIN_DAMAGE := 8
const MAX_DAMAGE := 20
const MIN_KNOCKBACK := 2.4
const MAX_KNOCKBACK := 6.1
const KNOCKBACK_LIFT := 0.7
const MIN_STUN := 0.35
const MAX_STUN := 1.1
## A rolling rock hurts much less than a thrown one.
const ROLL_DAMAGE_SCALE := 0.25
## CharacterConfig_03 releaseTimer.
const REGRAB_LOCKOUT := 0.5
const THROWER_GRACE := 0.18

@export var impact_budget := 4
@export var kill_y := -3.0
@export var kill_x := 1000.0
## Off when a test or a mode calls step_ballistics() itself.
@export var auto_step := true

var state := State.LOOSE
var velocity := Vector3.ZERO
var spin := 0.0
var holder_id := -1
var impacts_left := 4
var bounces := 0

var _holder: Node3D
var _source_id := 0
var _thrower_id := -1
var _lockout := 0.0
var _grace := 0.0
var _rolling := false
var _struck: Array[int] = []
var _shape := SphereShape3D.new()

static var _mesh: ArrayMesh
static var _material: StandardMaterial3D


func _ready() -> void:
	add_to_group(GROUP)
	impacts_left = impact_budget
	# Run after the fighter's release tick.
	process_physics_priority = 1
	var model := MeshInstance3D.new()
	model.name = "Model"
	model.mesh = rock_mesh()
	model.material_override = rock_material()
	add_child(model)


func _physics_process(dt: float) -> void:
	if auto_step:
		step_ballistics(dt)


## `holder` is optional. With it (or when `id` is a fighter's instance id) the
## rock rides the leading hand and its hits can call receive_hit().
func pickup(id: int, holder: Node3D = null) -> bool:
	if id < 0 or state == State.GONE or state == State.HELD:
		return false
	if id == _thrower_id and _lockout > 0.0:
		return false
	# A live rock cannot be caught out of the air.
	if state == State.FLYING and velocity.length() >= MIN_HIT_SPEED:
		return false
	if holder == null and is_instance_id_valid(id):
		holder = instance_from_id(id) as Node3D
	_holder = holder
	_source_id = holder.get_instance_id() if holder else 0
	holder_id = id
	state = State.HELD
	velocity = Vector3.ZERO
	spin = 0.0
	_struck.clear()
	_follow_hand()
	reset_physics_interpolation()
	combat_cue.emit(&"grab", _position())
	picked_up.emit(id)
	return true


## Release a held rock. The fighting plane is XY, so Z speed is discarded.
func throw_rock(launch: Vector3) -> bool:
	if state != State.HELD:
		return false
	_release(Vector3(launch.x, launch.y, 0))
	spin = -signf(velocity.x) * velocity.length() / (RADIUS * 9.0)
	combat_cue.emit(&"whoosh", _position())
	released.emit(velocity)
	return true


func drop() -> void:
	if state == State.HELD:
		_release(Vector3.ZERO)
		released.emit(velocity)


## Pure query: what a contact at `hit_speed` m/s does now. `knockback` is the
## horizontal launch speed in m/s. `bounce_count` is the number of floor
## rebounds that an impact at this normal speed gives before the rock rolls.
func compute_impact(hit_speed: float) -> Dictionary:
	var speed := absf(hit_speed)
	var rebounds := 0
	var rebound := speed
	while rebound > BOUNCE_MIN_SPEED and rebounds < 16:
		rebounds += 1
		rebound *= RESTITUTION
	var result := {
		"damage": 0, "knockback": 0.0, "stun_duration": 0.0, "bounce_count": rebounds,
		"should_shatter": speed >= SHATTER_SPEED or (speed >= HARD_HIT_SPEED and impacts_left <= 1),
	}
	if speed >= MIN_HIT_SPEED:
		var t := clampf((speed - MIN_HIT_SPEED) / (FULL_HIT_SPEED - MIN_HIT_SPEED), 0.0, 1.0)
		result.damage = roundi(lerpf(MIN_DAMAGE, MAX_DAMAGE, t))
		result.knockback = lerpf(MIN_KNOCKBACK, MAX_KNOCKBACK, t)
		result.stun_duration = lerpf(MIN_STUN, MAX_STUN, t)
	return result


## True while the rock is in motion on its own and can collide.
func is_active() -> bool:
	return state == State.LOOSE or state == State.FLYING


## True when pickup() can succeed for a new holder.
func is_available() -> bool:
	return state == State.RESTING or state == State.LOOSE \
			or (state == State.FLYING and velocity.length() < MIN_HIT_SPEED)


func step_ballistics(dt: float) -> void:
	if state == State.GONE or dt <= 0.0:
		return
	var count := maxi(1, ceili(dt / SUB_STEP - 1e-4))
	var h := dt / count
	for i in count:
		_lockout = maxf(0.0, _lockout - h)
		_grace = maxf(0.0, _grace - h)
		match state:
			State.HELD:
				_follow_hand()
			State.RESTING:
				# The deck under a resting rock can break or move away.
				if is_inside_tree() and not _supported():
					state = State.LOOSE
			_:
				_fly(h)
		if state == State.GONE:
			return
		var at := _position()
		if at.y < kill_y or absf(at.x) > kill_x:
			_despawn(&"kill_plane")
			return


func _fly(h: float) -> void:
	rotation.z = wrapf(rotation.z + spin * h, -PI, PI)
	if _rolling and is_inside_tree():
		_roll(h)
		return
	var motion := velocity * h + Vector3.DOWN * (0.5 * GRAVITY * h * h)
	velocity.y -= GRAVITY * h
	if not is_inside_tree():
		position += motion
		return
	var hit := _sweep(motion)
	if hit.is_empty():
		global_position += motion
		return
	global_position = hit.position
	_respond(hit.body, hit.point, hit.normal)


# Follow the ground. Walls and fighters still stop the sweep.
func _roll(h: float) -> void:
	var from := global_position
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (RADIUS + 0.06), WORLD | PLATFORM)
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty() or ground.normal.y <= 0.7:
		_rolling = false
		return
	global_position.y = ground.position.y + RADIUS + SKIN
	velocity = velocity.slide(ground.normal).move_toward(Vector3.ZERO, ROLL_DECEL * h)
	spin = -velocity.x / RADIUS
	if velocity.length() < REST_SPEED:
		velocity = Vector3.ZERO
		spin = 0.0
		_rolling = false
		state = State.RESTING
		_struck.clear()
		return
	var motion := velocity * h
	var hit := _sweep(motion)
	if hit.is_empty():
		global_position += motion
		return
	global_position = hit.position
	_respond(hit.body, hit.point, hit.normal)


# First contact along `motion`: {position, point, normal, body}, or empty.
func _sweep(motion: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	_shape.radius = RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.margin = 0.0
	query.collision_mask = WORLD | FIGHTER
	query.exclude = _ignored()
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	# The cast below cannot see a body that the rock already overlaps.
	var inside := space.get_rest_info(query)
	if not inside.is_empty():
		var out: Vector3 = inside.normal
		var depth: float = RADIUS - (global_position - inside.point).dot(out)
		if depth > 0.0:
			global_position += out * (depth + SKIN)
			if motion.dot(out) < 0.0:
				return {"position": global_position, "point": inside.point, "normal": out,
						"body": instance_from_id(inside.collider_id)}
	var from := global_position
	query.transform.origin = from
	query.motion = motion
	var fraction := space.cast_motion(query)
	var best := {}
	var travel := 1.0
	# Jolt reports [0, 0] for a shape that starts inside a body.
	if fraction.size() == 2 and fraction[1] < 1.0:
		query.motion = Vector3.ZERO
		query.transform.origin = from + motion * fraction[1]
		query.margin = 0.002
		var info := space.get_rest_info(query)
		if not info.is_empty():
			var normal: Vector3 = info.normal
			var at := from + motion * fraction[0]
			var depth: float = RADIUS + SKIN - (at - info.point).dot(normal)
			if depth > 0.0:
				at += normal * depth
			if motion.dot(normal) < 0.0:
				travel = fraction[0]
				best = {"position": at, "point": info.point, "normal": normal,
						"body": instance_from_id(info.collider_id)}
	# One-way decks stop only a falling rock that arrives from above.
	if motion.y < 0.0:
		var ray := PhysicsRayQueryParameters3D.create(from, from + motion + Vector3.DOWN * RADIUS, PLATFORM)
		ray.hit_back_faces = false
		var deck := space.intersect_ray(ray)
		if not deck.is_empty() and deck.normal.y > 0.55:
			var height: float = deck.position.y + RADIUS + SKIN
			var part := clampf((from.y - height) / -motion.y, 0.0, 1.0)
			if part <= travel and from.y >= deck.position.y:
				var at := from + motion * part
				at.y = height
				best = {"position": at, "point": deck.position, "normal": deck.normal, "body": deck.collider}
	return best


func _respond(body: Node3D, point: Vector3, normal: Vector3) -> void:
	# Keep the rebound in the fighting plane.
	normal.z = 0.0
	normal = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var target: Node3D = null
	if body is CollisionObject3D and (body as CollisionObject3D).collision_layer & FIGHTER:
		target = body.get_parent() as Node3D
	var relative := velocity
	if body is RigidBody3D:
		relative -= (body as RigidBody3D).linear_velocity
	var closing := -relative.dot(normal)
	if target:
		_hit_fighter(target, body, point, relative)
	if state == State.GONE:
		return
	var into := velocity.dot(normal)
	var slide := velocity - normal * into
	if -into > BOUNCE_MIN_SPEED:
		bounces += 1
		_rolling = false
		velocity = slide * (1.0 - BOUNCE_FRICTION) + normal * (-into * RESTITUTION)
		spin *= 0.5
		combat_cue.emit(&"plastic_clack", point)
		if not target:
			var impact := compute_impact(closing)
			struck.emit(body, point, closing, impact)
			_spend(closing, impact, point)
		return
	# Too slow to rebound. On level ground it now rolls.
	velocity = slide
	if normal.y > 0.7:
		_rolling = true


func _hit_fighter(target: Node3D, limb: Node3D, point: Vector3, relative: Vector3) -> void:
	var id := target.get_instance_id()
	var speed := relative.length()
	if _struck.has(id) or speed < MIN_HIT_SPEED:
		return
	_struck.append(id)
	var impact := compute_impact(speed)
	if _rolling or state == State.LOOSE:
		impact.damage = roundi(impact.damage * ROLL_DAMAGE_SCALE)
		impact.knockback *= ROLL_DAMAGE_SCALE
		impact.stun_duration = 0.0
		impact.should_shatter = false
	struck.emit(limb, point, speed, impact)
	var source := instance_from_id(_source_id) as ActiveRagdollFighter if _source_id else null
	var victim := target as ActiveRagdollFighter
	if victim and source and victim != source and victim.health > 0 and impact.damage > 0:
		var side := signf(relative.x)
		if side == 0.0:
			side = float(source.facing)
		var launch := Vector3(side * impact.knockback, impact.knockback * KNOCKBACK_LIFT, 0)
		if victim.receive_hit(source, impact.damage, launch):
			combat_cue.emit(&"hit", point)
			source.combat_cue.emit(&"weapon_hit", point)
	if not _rolling and state == State.FLYING:
		_spend(speed, impact, point)


func _spend(speed: float, impact: Dictionary, point: Vector3) -> void:
	if state != State.FLYING or speed < HARD_HIT_SPEED:
		return
	impacts_left -= 1
	if impact.should_shatter or impacts_left <= 0:
		shattered.emit(point)
		_despawn(&"shatter")


func _release(launch: Vector3) -> void:
	_thrower_id = holder_id
	holder_id = -1
	_holder = null
	_lockout = REGRAB_LOCKOUT
	_grace = THROWER_GRACE
	_rolling = false
	_struck.clear()
	bounces = 0
	velocity = launch
	state = State.FLYING if launch != Vector3.ZERO else State.LOOSE
	reset_physics_interpolation()


func _despawn(reason: StringName) -> void:
	state = State.GONE
	velocity = Vector3.ZERO
	holder_id = -1
	_holder = null
	remove_from_group(GROUP)
	hide()
	despawned.emit(reason)
	queue_free()


func _follow_hand() -> void:
	if _source_id == 0:
		return
	# A freed holder reads as null, so test the id.
	if not is_instance_id_valid(_source_id):
		drop()
		return
	var fighter := _holder as ActiveRagdollFighter
	if not fighter:
		global_position = _holder.global_position
		return
	if fighter.knocked_down or fighter.health <= 0:
		drop()
		return
	var hand := fighter.bodies.LowerArmL if fighter.facing > 0 else fighter.bodies.LowerArmR
	global_position = hand.to_global(Vector3.DOWN * 21.0 * fighter.PX)


# The thrower's limbs do not block the rock for a short time after release.
func _ignored() -> Array[RID]:
	var out: Array[RID] = []
	if _grace <= 0.0 or not _source_id:
		return out
	var source := instance_from_id(_source_id) as Node
	if source:
		for child in source.get_children():
			if child is CollisionObject3D:
				out.append((child as CollisionObject3D).get_rid())
	return out


func _supported() -> bool:
	var from := global_position
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (RADIUS + 0.06), WORLD | PLATFORM)
	ray.hit_from_inside = true
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _position() -> Vector3:
	return global_position if is_inside_tree() else position


## Faceted boulder: a once-split icosahedron with fixed per-corner dents and
## flat faces. Vertex colour gives each moulded facet a small tone step and
## makes the upward planes a little lighter.
static func rock_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var t := (1.0 + sqrt(5.0)) * 0.5
	var corners: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		corners.append(v.normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
			[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8],
			[3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 284
	var points: Array[Vector3] = []
	var split := {}
	var tris: Array[PackedInt32Array] = []
	for v in corners:
		points.append(v)
	for face: Array in faces:
		var mid := PackedInt32Array()
		for i in 3:
			var a: int = face[i]
			var b: int = face[(i + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not split.has(key):
				split[key] = points.size()
				points.append((corners[a] + corners[b]).normalized())
			mid.append(split[key])
		tris.append(PackedInt32Array([face[0], mid[0], mid[2]]))
		tris.append(PackedInt32Array([face[1], mid[1], mid[0]]))
		tris.append(PackedInt32Array([face[2], mid[2], mid[1]]))
		tris.append(PackedInt32Array([mid[0], mid[1], mid[2]]))
	for i in points.size():
		# Lumpy and slightly squat, never a ball.
		points[i] *= RADIUS * rng.randf_range(0.82, 1.18) * Vector3(1.08, 0.9, 1.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in tris:
		var a := points[tri[0]]
		var b := points[tri[1]]
		var c := points[tri[2]]
		var normal := (b - a).cross(c - a).normalized()
		if normal.dot(a + b + c) < 0.0:
			normal = -normal
		else:
			# Godot front faces wind clockwise seen from outside.
			var swap := b
			b = c
			c = swap
		var tone := rng.randf_range(0.9, 1.06) + 0.07 * maxf(normal.y, 0.0)
		tool.set_color(Color(tone, tone, tone))
		tool.set_normal(normal)
		for v: Vector3 in [a, b, c]:
			tool.add_vertex(v)
	_mesh = tool.commit()
	return _mesh


## Warm-grey matte vinyl. The rim term is the soft light edge on the outline.
static func rock_material() -> StandardMaterial3D:
	if _material:
		return _material
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.50, 0.47, 0.43)
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.72
	_material.metallic = 0.0
	_material.metallic_specular = 0.35
	_material.rim_enabled = true
	_material.rim = 0.35
	_material.rim_tint = 0.4
	_material.clearcoat_enabled = true
	_material.clearcoat = 0.08
	_material.clearcoat_roughness = 0.5
	return _material
