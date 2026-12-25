class_name SwordPickup
extends Node3D
## wpn_sword: a chunky toy-plastic Chinese dao (GAP-276). Standalone pickup
## for the arena spawner or a pot drop: add it to the tree and set `position`.
##
## Reference note: docs/BACKLOG.md GAP-276 found no sword in reference footage. The
## size (1.37 x .31 m, grip origin) and bounce/friction come from the prototype
## measurements in docs/physics/prototype_breakage_params.md. Look, damage and
## timing are authored here and are not reference measurements.
##
## Motion is kinematic and integrated in fixed STEP ticks, so 60 Hz and 120 Hz
## run the same sequence of states. Local +X runs from the grip to the tip.
## All play is in the world XY plane.

signal picked_up(holder_id: int)
signal released(velocity: Vector3)
signal struck(target_pos: Vector3, damage: int)
signal impacted(point: Vector3, speed: float)
signal shattered(point: Vector3)

const GROUP := &"sword_pickups"
const STATE_LOOSE := "loose"
const STATE_HELD := "held"
const STATE_THROWN := "thrown"
const STATE_BROKEN := "broken"

const STEP := 1.0 / 240.0
const WORLD := 1 | 2

const POMMEL_X := -.21
const GUARD_X := .14
const TIP_X := 1.16
const GUARD_RADIUS := .155
const SWEEP_RADIUS := .12

const MAX_DURABILITY := 12
## A thrown sword that hits the world at this normal speed or more takes wear.
const HARD_IMPACT_SPEED := 8.0
const HARD_IMPACT_WEAR := 4
## Bare fists deal 6 (light) and 12 (heavy).
const SWING_DAMAGE := 14
const THROW_DAMAGE := 16
const STRIKE_COOLDOWN := .30
const REGRAB_LOCKOUT := .50

const THROW_SPEED := 15.0
const MAX_SPEED := 32.0
const THROW_SPIN := 14.0
const AIR_SPIN_DECAY := 1.2
const BOUNCE := .35
const FRICTION := .63

const HOLD_ANGLE := 1.0
const SWING_RAISED := 2.15
const SWING_END := -1.10
const WINDUP := .10
const ACTIVE := .18
const RECOVER := .17

const BREAK_LIFETIME := 1.4
const BREAK_FADE := .3

@export var kill_y := -20.0

var durability := MAX_DURABILITY
var holder_id := -1
var velocity := Vector3.ZERO
## Radians per second about +Z.
var spin := 0.0
var facing := 1

var _state := STATE_LOOSE
var _angle := 0.0
var _acc := 0.0
var _resting := false
# Timers count STEP ticks. Integer counts cannot drift between tick rates.
var _cooldown := 0
var _lockout := 0
var _dropper := -1
var _swing_tick := -1
var _break_tick := 0
var _model: Node3D
var _shards: Array[RigidBody3D] = []


func _ready() -> void:
	add_to_group(GROUP)
	_angle = rotation.z
	build_mesh()
	_pose()
	reset_physics_interpolation()


# --- Public API ---------------------------------------------------------------

func get_state() -> String:
	return _state


func is_broken() -> bool:
	return _state == STATE_BROKEN


func is_swinging() -> bool:
	return _swing_tick >= 0


func is_resting() -> bool:
	return _resting


func can_pickup(id: int) -> bool:
	return _state == STATE_LOOSE and id >= 0 and not is_queued_for_deletion() \
			and not (id == _dropper and _lockout > 0)


func pickup(id: int) -> bool:
	if not can_pickup(id):
		return false
	_state = STATE_HELD
	holder_id = id
	velocity = Vector3.ZERO
	spin = 0.0
	_resting = false
	_swing_tick = -1
	_angle = _facing_angle(HOLD_ANGLE)
	_pose()
	picked_up.emit(id)
	return true


## The holder calls this each physics tick with the palm position.
func set_holder_pose(grip_pos: Vector3, new_facing: int) -> void:
	if _state != STATE_HELD or not grip_pos.is_finite():
		return
	facing = -1 if new_facing < 0 else 1
	if is_inside_tree():
		global_position = grip_pos
	else:
		position = grip_pos
	_angle = _facing_angle(_swing_angle())
	_pose()


## Starts an arc of about 186 degrees from over the shoulder to below the hip.
func swing(new_facing := 0) -> bool:
	if _state != STATE_HELD or _swing_tick >= 0:
		return false
	if new_facing != 0:
		facing = -1 if new_facing < 0 else 1
	_swing_tick = 0
	return true


## `impulse` is the velocity given to the sword, in m/s.
func drop(impulse := Vector3.ZERO) -> bool:
	if _state != STATE_HELD:
		return false
	var push := _planar(impulse).limit_length(MAX_SPEED)
	_release(STATE_LOOSE)
	velocity = push
	spin = -push.x * 1.5
	released.emit(velocity)
	return true


func throw_weapon(dir: Vector3, speed := THROW_SPEED) -> bool:
	if _state != STATE_HELD or not is_finite(speed) or speed <= 0.0:
		return false
	var aim := _planar(dir)
	aim = aim.normalized() if aim.length_squared() > 1e-8 else Vector3(facing, 0, 0)
	_release(STATE_THROWN)
	velocity = aim * minf(speed, MAX_SPEED)
	# The tip turns forward and down along the flight.
	spin = -THROW_SPIN * (signf(aim.x) if aim.x != 0.0 else float(facing))
	released.emit(velocity)
	return true


## The caller detects the contact, for example with get_hitbox_segment().
## A thrown sword lands one strike, then deflects and becomes loose.
func register_strike(target_pos: Vector3) -> Dictionary:
	var result := {
		"damage": 0, "knockback": Vector3.ZERO,
		"remaining_durability": durability, "broke": false,
	}
	if (_state != STATE_HELD and _state != STATE_THROWN) or _cooldown > 0 or not target_pos.is_finite():
		return result
	var thrown := _state == STATE_THROWN
	var side := signf(target_pos.x - _origin().x)
	if thrown and absf(velocity.x) > .5:
		side = signf(velocity.x)
	if side == 0.0:
		side = float(facing)
	result.damage = THROW_DAMAGE if thrown else SWING_DAMAGE
	result.knockback = Vector3(side * 5.4, 4.9, 0) if thrown else Vector3(side * 4.8, 4.5, 0)
	_cooldown = _ticks(STRIKE_COOLDOWN)
	if thrown:
		_state = STATE_LOOSE
		velocity = Vector3(-velocity.x * .2, 3.0, 0)
		spin *= -.4
	_wear(1)
	result.remaining_durability = durability
	result.broke = is_broken()
	struck.emit(target_pos, result.damage)
	return result


## World-space blade. `active` is true only when a contact should count.
func get_hitbox_segment() -> Dictionary:
	var basis_now := Basis(Vector3.BACK, _angle)
	var origin := _origin()
	var active := false
	if _cooldown == 0:
		if _state == STATE_THROWN:
			active = true
		elif _state == STATE_HELD and _swing_tick >= _ticks(WINDUP) and _swing_tick < _ticks(WINDUP + ACTIVE):
			active = true
	return {
		"start": origin + basis_now.x * GUARD_X,
		"end": origin + basis_now.x * TIP_X,
		"radius": SWEEP_RADIUS,
		"active": active,
	}


# --- Simulation ---------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	_acc += minf(dt, .1)
	while _acc >= STEP - 1e-7 and not is_queued_for_deletion():
		_acc -= STEP
		_tick()
	_pose()


func _tick() -> void:
	if _cooldown > 0:
		_cooldown -= 1
	if _lockout > 0:
		_lockout -= 1
	match _state:
		STATE_HELD:
			if _swing_tick >= 0:
				_swing_tick += 1
				if _swing_tick >= _ticks(WINDUP + ACTIVE + RECOVER):
					_swing_tick = -1
			_angle = _facing_angle(_swing_angle())
		STATE_LOOSE, STATE_THROWN:
			_fly()
		STATE_BROKEN:
			_break_tick += 1
			_fade_shards()


func _fly() -> void:
	var origin := _origin()
	if _resting:
		if _ray(origin, origin + Vector3.DOWN * (GUARD_RADIUS + .05)):
			return
		_resting = false
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var accel := Vector3.DOWN * gravity
	# Exact parabola over the tick.
	var next := origin + velocity * STEP + accel * (.5 * STEP * STEP)
	velocity = (velocity + accel * STEP).limit_length(MAX_SPEED)
	spin *= exp(-AIR_SPIN_DECAY * STEP)
	_angle = wrapf(_angle + spin * STEP, -PI, PI)
	var normal := Vector3.ZERO
	var point := Vector3.ZERO
	# Sweep the grip first, so it can never cross a wall or a deck.
	var hit := _ray(origin, next + (next - origin).normalized() * .02)
	if hit:
		normal = hit.normal
		point = hit.position
		next = hit.position + normal * .02
	# Then keep the outline on the free side of the grip. Two passes settle a
	# floor and wall corner.
	var turn := Basis(Vector3.BACK, _angle)
	for pass_index in 2:
		for local in _outline():
			var tip := next + turn * local
			var out := _ray(next, tip)
			if out:
				var depth: float = (out.position - tip).dot(out.normal)
				if depth > 0.0:
					next += out.normal * (depth + .001)
					normal = out.normal
					point = out.position
	_move(next)
	if normal != Vector3.ZERO:
		_collide(normal, point)
	if _origin().y < kill_y:
		queue_free()


func _collide(normal: Vector3, point: Vector3) -> void:
	normal = _planar(normal).normalized()
	if normal == Vector3.ZERO:
		return
	var into := velocity.dot(normal)
	if into < 0.0:
		var speed := -into
		var along := velocity - normal * into
		along = along.move_toward(Vector3.ZERO, FRICTION * speed)
		velocity = along + normal * (speed * BOUNCE if speed > 1.5 else 0.0)
		if speed > 1.5:
			spin *= .5
			impacted.emit(point, speed)
		if _state == STATE_THROWN:
			_state = STATE_LOOSE
			if speed >= HARD_IMPACT_SPEED:
				_wear(HARD_IMPACT_WEAR)
				if is_broken():
					return
	if normal.y < .7 or velocity.y > 1.0:
		return
	# Grounded: slide to a stop and roll onto the flat of the profile.
	velocity.x = move_toward(velocity.x, 0.0, FRICTION * 20.0 * STEP)
	var flat := 0.0 if absf(_angle) <= PI * .5 else PI
	var error := angle_difference(_angle, flat)
	spin = clampf(error * 12.0, -8.0, 8.0)
	if absf(error) < .04 and absf(velocity.x) < .05 and absf(velocity.y) < .2:
		_angle = flat
		spin = 0.0
		velocity = Vector3.ZERO
		_resting = true


func _outline() -> Array[Vector3]:
	var up := -1.0 if cos(_angle) < 0.0 else 1.0
	return [
		Vector3(POMMEL_X, 0, 0),
		Vector3(GUARD_X, GUARD_RADIUS, 0), Vector3(GUARD_X, -GUARD_RADIUS, 0),
		Vector3(.62, .09 * up, 0), Vector3(.62, -.07 * up, 0),
		Vector3(TIP_X, .10 * up, 0),
	]


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree() or from.is_equal_approx(to):
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD)
	# One-way decks have front faces on top only. A rising sword passes through.
	query.hit_back_faces = false
	return get_world_3d().direct_space_state.intersect_ray(query)


# --- Helpers ------------------------------------------------------------------

static func _ticks(seconds: float) -> int:
	return roundi(seconds / STEP)


static func _planar(v: Vector3) -> Vector3:
	return Vector3(v.x, v.y, 0) if v.is_finite() else Vector3.ZERO


func _origin() -> Vector3:
	return global_position if is_inside_tree() else position


func _move(to: Vector3) -> void:
	if not to.is_finite():
		velocity = Vector3.ZERO
		return
	if is_inside_tree():
		global_position = to
	else:
		position = to


func _facing_angle(angle: float) -> float:
	return angle if facing > 0 else wrapf(PI - angle, -PI, PI)


func _swing_angle() -> float:
	if _swing_tick < 0:
		return HOLD_ANGLE
	var t := _swing_tick * STEP
	if t < WINDUP:
		return lerpf(HOLD_ANGLE, SWING_RAISED, smoothstep(0.0, WINDUP, t))
	if t < WINDUP + ACTIVE:
		# Fast start, soft stop.
		var u := (t - WINDUP) / ACTIVE
		return lerpf(SWING_RAISED, SWING_END, 1.0 - (1.0 - u) * (1.0 - u))
	return lerpf(SWING_END, HOLD_ANGLE, smoothstep(WINDUP + ACTIVE, WINDUP + ACTIVE + RECOVER, t))


func _pose() -> void:
	rotation = Vector3(0, 0, _angle)
	if _model:
		# Turn the model over so the curved spine stays on top when aimed left.
		_model.rotation.x = PI if cos(_angle) < 0.0 else 0.0


func _release(next_state: String) -> void:
	var by := holder_id
	_state = next_state
	holder_id = -1
	_dropper = by
	_lockout = _ticks(REGRAB_LOCKOUT)
	_swing_tick = -1
	_resting = false
	# The palm is free space. Pull the grip back if the blade starts in a wall.
	var origin := _origin()
	var turn := Basis(Vector3.BACK, _angle)
	for local in _outline():
		var tip := origin + turn * local
		var hit := _ray(origin, tip)
		if hit:
			origin += hit.normal * maxf(0.0, (hit.position - tip).dot(hit.normal) + .001)
	_move(origin)


func _wear(amount: int) -> void:
	durability = maxi(0, durability - amount)
	if durability == 0:
		_shatter()


func _shatter() -> void:
	if _state == STATE_BROKEN:
		return
	var carried := velocity
	_state = STATE_BROKEN
	holder_id = -1
	_swing_tick = -1
	_break_tick = 0
	velocity = Vector3.ZERO
	spin = 0.0
	var point := _origin()
	_pose()
	if _model and is_inside_tree():
		var index := 0
		for part: MeshInstance3D in _model.get_children():
			var shard := RigidBody3D.new()
			shard.top_level = true
			shard.mass = .08
			shard.collision_layer = 0
			shard.collision_mask = WORLD
			shard.continuous_cd = true
			shard.axis_lock_linear_z = true
			var bounds := part.get_aabb()
			var collider := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = bounds.size.max(Vector3.ONE * .03)
			collider.shape = box
			shard.add_child(collider)
			add_child(shard)
			shard.global_transform = part.global_transform.translated_local(bounds.get_center())
			shard.reset_physics_interpolation()
			part.reparent(shard)
			shard.linear_velocity = carried * .15 + Vector3((index % 5 - 2) * 1.1, 2.0 + (index % 3) * .7, 0)
			shard.angular_velocity = Vector3(0, 0, (1 if index % 2 else -1) * (6.0 + index))
			_shards.append(shard)
			index += 1
	shattered.emit(point)


func _fade_shards() -> void:
	var remaining := BREAK_LIFETIME - _break_tick * STEP
	if remaining <= 1e-6:
		queue_free()
		return
	if remaining < BREAK_FADE:
		var factor := maxf(.01, remaining / BREAK_FADE)
		for shard in _shards:
			for child in shard.get_children():
				if child is MeshInstance3D:
					child.scale = Vector3.ONE * factor


# --- Mesh ---------------------------------------------------------------------

## Builds the toy dao once and returns its root. Safe to call outside the tree.
func build_mesh() -> Node3D:
	if _model:
		return _model
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	var silver := _plastic(Color("b9c1cc"), .26, .45)
	var spine := _plastic(Color("7f8896"), .34, .40)
	var shine := _plastic(Color("e8edf4"), .14, .30)
	var gold := _plastic(Color("e0a62e"), .24, .60)
	var crimson := _plastic(Color("a3141f"), .48, 0.0)
	var cord := _plastic(Color("6e0b14"), .62, 0.0)
	_part("Blade", _blade_mesh(), silver)
	_part("Spine", _strip_mesh(1.0, -.022, .040), spine)
	# The mould seam and painted gleam sit just proud of both flats.
	_part("Seam", _strip_mesh(.46, -.004, .0385), shine)
	_part("Guard", _disc(GUARD_RADIUS, .052), gold, Vector3(GUARD_X, 0, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = GUARD_RADIUS - .028
	rim.outer_radius = GUARD_RADIUS + .006
	_part("GuardRim", rim, gold, Vector3(GUARD_X, 0, 0), true)
	_part("Collar", _disc(.062, .07), gold, Vector3(GUARD_X + .05, 0, 0))
	_part("Grip", _disc(.048, .25), crimson, Vector3(-.005, 0, 0))
	for i in 5:
		var wrap := TorusMesh.new()
		wrap.inner_radius = .040
		wrap.outer_radius = .057
		_part("Wrap%d" % i, wrap, cord, Vector3(-.095 + i * .045, 0, 0), true)
	var knob := SphereMesh.new()
	knob.radius = .066
	knob.height = .132
	_part("Pommel", knob, _plastic(Color("cf9324"), .20, .65), Vector3(POMMEL_X + .066, 0, 0))
	return _model


static func _plastic(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.clearcoat_enabled = true
	mat.clearcoat = .5
	mat.clearcoat_roughness = .18
	mat.rim_enabled = true
	mat.rim = .3
	return mat


func _part(part_name: String, mesh: Mesh, mat: Material, at := Vector3.ZERO, along_x := false) -> void:
	var node := MeshInstance3D.new()
	node.name = part_name
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	# Cylinders and tori are built about +Y.
	if along_x or mesh is CylinderMesh:
		node.rotation.z = -PI * .5
	_model.add_child(node)


static func _disc(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	return mesh


# Profile of the dao at t in 0..1: (x, spine y, edge y). The blade widens toward
# a rounded toy tip and the whole profile sweeps upward.
static func _profile(t: float) -> Vector3:
	var x := lerpf(GUARD_X, TIP_X, t)
	var bend := .085 * t * t
	var top := bend + .050 + .008 * t
	var bottom := bend - .048 - .060 * smoothstep(.15, .78, t)
	if t > .78:
		var u := (t - .78) / .22
		var close := 1.0 - sqrt(maxf(0.0, 1.0 - u * u))
		top = lerpf(top, bend + .030, close)
		bottom = lerpf(bottom, bend + .022, close)
	return Vector3(x, top, bottom)


# Flat-shaded hexagonal section, so each moulded bevel catches its own light.
static func _blade_mesh() -> ArrayMesh:
	const STATIONS := 28
	var rings: Array[PackedVector3Array] = []
	for i in STATIONS + 1:
		var t := i / float(STATIONS)
		var p := _profile(t)
		var width := p.y - p.z
		var thick := lerpf(.036, .026, t)
		rings.append(PackedVector3Array([
			Vector3(p.x, p.y, 0),
			Vector3(p.x, p.y - width * .08, thick),
			Vector3(p.x, p.z + width * .34, thick),
			Vector3(p.x, p.z, 0),
			Vector3(p.x, p.z + width * .34, -thick),
			Vector3(p.x, p.y - width * .08, -thick),
		]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in STATIONS:
		for j in 6:
			var k := (j + 1) % 6
			# Clockwise seen from outside, which is Godot's front face.
			for v: Vector3 in [rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][j], rings[i + 1][k], rings[i][k]]:
				st.add_vertex(v)
	for j in range(1, 5):
		for v: Vector3 in [rings[0][0], rings[0][j], rings[0][j + 1]]:
			st.add_vertex(v)
		for v: Vector3 in [rings[STATIONS][0], rings[STATIONS][j + 1], rings[STATIONS][j]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# A raised ribbon along the blade. `height` picks the line between edge (0) and
# spine (1), `offset` nudges it and `depth` is its half thickness.
static func _strip_mesh(height: float, offset: float, depth: float) -> ArrayMesh:
	const STATIONS := 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var half := .014 if height >= 1.0 else .006
	var last := PackedVector3Array()
	for i in STATIONS + 1:
		var t := lerpf(.02, .88, i / float(STATIONS))
		var p := _profile(t)
		var y := lerpf(p.z, p.y, height) + offset
		var d := depth * lerpf(1.0, .76, t)
		var ring := PackedVector3Array([
			Vector3(p.x, y + half, d), Vector3(p.x, y - half, d),
			Vector3(p.x, y - half, -d), Vector3(p.x, y + half, -d),
		])
		if not last.is_empty():
			for j in 4:
				var k := (j + 1) % 4
				for v: Vector3 in [last[j], ring[j], ring[k], last[j], ring[k], last[k]]:
					st.add_vertex(v)
		if i == 0:
			for v: Vector3 in [ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]]:
				st.add_vertex(v)
		if i == STATIONS:
			for v: Vector3 in [ring[0], ring[2], ring[1], ring[0], ring[3], ring[2]]:
				st.add_vertex(v)
		last = ring
	st.generate_normals()
	return st.commit()
