class_name HangingTrainingDummy
extends Node3D
## Rope-hung wooden training dummy (GAP-272). The node origin is the pivot.
## The body hangs under it: a turned drum with a flared lip, a front socket,
## two tiers of pegs and a domed cap (research/spec/stage_glade.md, plates 02,
## 14 and 21). All geometry is built here; nothing is loaded from disk.
##
## Place the pivot at (-2.663, 6.07, -0.58) or (2.785, 7.27, -0.06) to put the
## drum where glade.glb bakes its static dummies.
##
## angle.x swings toward +X in the fighting plane, angle.y toward +Z (depth).
## Reference pivot, free length, maximum swing and damage are unresolved in the
## footage, so the exports below are tuned values.

signal hit(point: Vector3, strength: float)
## Same shape as the fighter and prop cues. kind is always &"wood_clack".
signal combat_cue(kind: StringName, point: Vector3)

## Longest internal step. 60 Hz and 120 Hz both divide into exactly this.
const SUBSTEP := 1.0 / 240.0
const MAX_DT := 0.25
const BODY_HALF := 0.53
const BODY_RADIUS := 0.36
const PEG_REACH := 0.88
const FLOOR_MARGIN := 0.15
## Horizontal impulse that reads as a full-strength blow, N s.
const FULL_HIT := 30.0
const CLACK_STRENGTH := 0.1
const STRIKE_MASK := 4 | 16 | 32 | 64 # fighter, prop, pickup, projectile
const SOURCE_COOLDOWN := 0.22

@export var rope_length := 3.0
@export var mass := 7.0
@export var gravity := 20.0
## Linear angular drag, 1/s. Amplitude halves about every 2.5 s.
@export var damping := 0.55
@export_range(5.0, 80.0) var max_angle_deg := 55.0
@export var idle_sway_deg := 0.7
@export var idle_phase := 0.0
## World height of the ground under the dummy. The rope shortens to clear it.
@export var floor_y := 0.0
## Closing speed below this only nudges the drum, without a clack.
@export var min_strike_speed := 2.0

var angle := Vector2.ZERO
var angular_velocity := Vector2.ZERO
var hit_count := 0
var _time := 0.0
var _rope := 3.0
var _swing: Node3D
var _sensor: Area3D
var _cooldown := {}


func _ready() -> void:
	_rope = _fit_rope(global_position.y)
	_build()
	_apply_pose()


func _physics_process(delta: float) -> void:
	for id: int in _cooldown.keys():
		_cooldown[id] -= delta
		if _cooldown[id] <= 0.0:
			_cooldown.erase(id)
	step_pendulum(delta)


## Distance from the pivot to the centre of the drum.
func body_distance() -> float:
	return _rope + BODY_HALF


func body_position() -> Vector3:
	var local := _direction(display_angle()) * body_distance()
	return global_transform * local if is_inside_tree() else transform * local


## Simulated angle plus the small ambient sway. The sway is presentation only,
## so the simulation can still come to a true rest.
func display_angle() -> Vector2:
	var sway := deg_to_rad(idle_sway_deg)
	return angle + Vector2(
		sin(_time * 2.31 + idle_phase) * sway,
		sin(_time * 1.57 + idle_phase * 2.0) * sway * 0.45)


## Kinetic plus potential energy per unit of inertia, rad^2/s^2.
func energy() -> float:
	return 0.5 * angular_velocity.length_squared() + _stiffness() * (1.0 - cos(angle.length()))


func step_pendulum(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	dt = minf(dt, MAX_DT)
	var count := maxi(1, ceili(dt / SUBSTEP - 0.001))
	var h := dt / count
	var k := _stiffness()
	var drag := exp(-maxf(damping, 0.0) * h)
	for i in count:
		var theta := angle.length()
		if theta > 0.0:
			angular_velocity -= angle / theta * (k * sin(theta) * h)
		angular_velocity *= drag
		angle += angular_velocity * h
		_limit()
	if angle.length() < 0.0004 and angular_velocity.length() < 0.001:
		angle = Vector2.ZERO
		angular_velocity = Vector2.ZERO
	_time += dt
	_apply_pose()


## impulse_vec is a world-space impulse in N s. hit_height is the world Y of the
## contact; it is clamped onto the drum. swing_angle_deg is the peak angle this
## blow will reach, before drag.
func apply_strike(impulse_vec: Vector3, hit_height: float) -> Dictionary:
	var result := {"angular_impulse": 0.0, "hit_strength": 0.0,
		"swing_angle_deg": rad_to_deg(angle.length())}
	if not impulse_vec.is_finite() or not is_finite(hit_height) or impulse_vec.is_zero_approx():
		return result
	var frame := global_transform if is_inside_tree() else transform
	var impulse := frame.basis.orthonormalized().inverse() * impulse_vec
	# Keep absurd inputs finite; the speed limit below does the real bounding.
	impulse = impulse.limit_length(1000.0)
	var lever := clampf((frame.origin.y - hit_height) / maxf(cos(angle.length()), 0.5),
		_rope, _rope + 2.0 * BODY_HALF)
	var tangential := Vector2(
		impulse.x * cos(angle.x) + impulse.y * sin(angle.x),
		impulse.z * cos(angle.y) + impulse.y * sin(angle.y))
	angular_velocity += tangential * (lever / _inertia())
	_limit()
	result.angular_impulse = tangential.length() * lever
	result.hit_strength = clampf(tangential.length() / FULL_HIT, 0.0, 1.0)
	var k := _stiffness()
	var peak_cos := cos(angle.length()) - angular_velocity.length_squared() / (2.0 * k)
	result.swing_angle_deg = minf(rad_to_deg(acos(clampf(peak_cos, -1.0, 1.0))), max_angle_deg)
	if result.hit_strength >= CLACK_STRENGTH:
		hit_count += 1
		var point := frame * (_direction(angle) * lever)
		hit.emit(point, result.hit_strength)
		combat_cue.emit(&"wood_clack", point)
		_clack(point, result.hit_strength)
	return result


## A moving rigid body reached the drum. Public so that sweeps and hazards can
## share the same response as the sensor.
func strike_from(body: RigidBody3D) -> Dictionary:
	if not is_instance_valid(body) or body.freeze or not body.linear_velocity.is_finite():
		return {}
	var fighter := body.get_parent() as ActiveRagdollFighter
	var id := fighter.get_instance_id() if fighter else body.get_instance_id()
	if _cooldown.has(id):
		return {}
	var at := body.global_position
	var centre := body_position()
	var height := clampf(at.y, centre.y - BODY_HALF, centre.y + BODY_HALF)
	# Fighters and props live on z = 0 while the drum hangs a little behind it,
	# so contact is judged in the fighting plane.
	var toward := Vector3(centre.x - at.x, centre.y - at.y, 0.0)
	var normal := toward.normalized() if toward.length() > 0.001 else Vector3.RIGHT
	var lever := Vector3(centre.x, height, centre.z) - global_position
	var surface := (global_basis.orthonormalized() * Vector3(
		angular_velocity.x, 0.0, angular_velocity.y)) * lever.length()
	var relative := body.linear_velocity - surface
	relative.z = 0.0
	var closing := relative.dot(normal)
	if closing <= 0.4:
		return {}
	# A limb is backed by the body behind it; a loose prop only has itself.
	var effective := maxf(body.mass, 2.0) if fighter else body.mass
	var result: Dictionary
	if closing < min_strike_speed:
		result = apply_strike(normal * minf(effective * closing * 0.5, FULL_HIT * 0.09), height)
	else:
		var direction := relative.normalized().lerp(normal, 0.35).normalized()
		result = apply_strike(direction * effective * closing * 1.35, height)
		_cooldown[id] = SOURCE_COOLDOWN
		body.apply_central_impulse(-normal * closing * 0.6 * body.mass)
	return result


func _stiffness() -> float:
	var d := body_distance()
	return gravity * d / (d * d + _gyration())


func _inertia() -> float:
	var d := body_distance()
	return maxf(mass, 0.1) * (d * d + _gyration())


func _gyration() -> float:
	return BODY_HALF * BODY_HALF / 3.0 + BODY_RADIUS * BODY_RADIUS * 0.25


## Hard angle stop, plus a speed ceiling equal to what a free fall from the
## stop would give. Repeated blows therefore cannot add energy without bound.
func _limit() -> void:
	if not angle.is_finite() or not angular_velocity.is_finite():
		angle = Vector2.ZERO
		angular_velocity = Vector2.ZERO
		return
	var limit := deg_to_rad(max_angle_deg)
	var theta := angle.length()
	if theta > limit:
		var outward := angle / theta
		angle = outward * limit
		angular_velocity -= outward * maxf(angular_velocity.dot(outward), 0.0)
		theta = limit
	var ceiling := sqrt(maxf(2.0 * _stiffness() * (cos(theta) - cos(limit)), 0.0))
	# At the stop, motion along or back from the stop must remain possible.
	angular_velocity = angular_velocity.limit_length(maxf(ceiling, 0.05))


## Longest rope for which no point of the drum can reach the floor at any angle.
func _fit_rope(pivot_y: float) -> float:
	var clear := pivot_y - floor_y - FLOOR_MARGIN
	var longest := sqrt(maxf(clear * clear - PEG_REACH * PEG_REACH, 0.0)) - 2.0 * BODY_HALF
	return clampf(rope_length, 0.1, maxf(longest, 0.1))


static func _direction(swing: Vector2) -> Vector3:
	return _basis_for(swing) * Vector3.DOWN


static func _basis_for(swing: Vector2) -> Basis:
	return Basis(Vector3.BACK, swing.x) * Basis(Vector3.RIGHT, -swing.y)


func _apply_pose() -> void:
	if _swing:
		_swing.basis = _basis_for(display_angle())


func _clack(point: Vector3, strength: float) -> void:
	var node := get_parent()
	while node:
		var bank := node.get_node_or_null("AudioBank") as AudioBank
		if bank:
			bank.play_event(&"wood_thump",
				{position = point, source = get_instance_id(), intensity = strength})
			return
		node = node.get_parent()


func _on_body_entered(body: Node3D) -> void:
	if body is RigidBody3D:
		strike_from(body)


# ---------------------------------------------------------------------------
# Procedural model. Drum coordinates: origin at the drum centre, +Z front.

func _build() -> void:
	_swing = Node3D.new()
	_swing.name = "Swing"
	add_child(_swing)
	var lacquer := _material(0.46, 0.18)
	var matte := _material(0.85, 0.0)
	var drum := Node3D.new()
	drum.name = "Body"
	drum.position = Vector3.DOWN * body_distance()
	_swing.add_child(drum)

	# Three turned segments with dark grooves, a flared lip and a domed cap.
	# Muted taupe-brown, after the drum pixels in plate 02.
	var wood := Color(0.29, 0.225, 0.17)
	var dark := Color(0.14, 0.105, 0.08)
	var pale := Color(0.37, 0.29, 0.215)
	_lathe(drum, "Base", matte, [[-0.531, 0.001, dark], [-0.528, 0.255, dark],
		[-0.512, 0.292, dark], [-0.47, 0.29, dark], [-0.45, 0.268, dark]])
	_lathe(drum, "TorsoLow", lacquer, [[-0.45, 0.268, dark], [-0.43, 0.276, wood],
		[-0.3, 0.266, wood], [-0.168, 0.264, wood], [-0.155, 0.256, wood.darkened(0.25)]])
	_lathe(drum, "TorsoMid", lacquer, [[-0.155, 0.256, wood.darkened(0.25)], [-0.14, 0.267, wood],
		[0.0, 0.281, wood], [0.182, 0.3, wood], [0.195, 0.292, wood.darkened(0.25)]])
	_lathe(drum, "TorsoTop", lacquer, [[0.195, 0.292, wood.darkened(0.25)], [0.21, 0.304, wood],
		[0.29, 0.316, wood], [0.39, 0.337, wood], [0.405, 0.325, dark]])
	_lathe(drum, "Lip", lacquer, [[0.405, 0.325, dark], [0.434, 0.35, wood],
		[0.456, 0.368, pale], [0.486, 0.372, wood], [0.512, 0.352, wood],
		[0.526, 0.322, pale], [0.522, 0.284, pale]])
	_lathe(drum, "Cap", lacquer, [[0.522, 0.284, dark], [0.506, 0.268, dark],
		[0.536, 0.235, wood], [0.562, 0.17, wood], [0.578, 0.09, wood],
		[0.583, 0.001, wood]])

	# Raised collar round a dark socket on the front face.
	var socket := _lathe(drum, "Socket", lacquer, [[0.26, 0.162, wood], [0.34, 0.155, wood],
		[0.366, 0.14, pale], [0.368, 0.116, pale], [0.345, 0.104, dark]])
	socket.basis = Basis(Vector3.RIGHT, PI / 2)
	socket.position.y = 0.155
	var hollow := _lathe(drum, "Hollow", matte, [[0.345, 0.104, Color(0.05, 0.032, 0.022)],
		[0.318, 0.001, Color(0.015, 0.01, 0.008)]])
	hollow.basis = socket.basis
	hollow.position = socket.position

	# Two tiers of dowels. The lower pair is turned into depth.
	var index := 0
	for spec: Array in [[-0.12, 0.108, -0.035], [PI - 0.12, 0.108, -0.035],
			[0.754, -0.211, 0.12], [PI + 0.754, -0.211, 0.12]]:
		var out := Vector3(cos(spec[0]), spec[2], sin(spec[0]))
		var tip := 0.87 if index < 2 else 0.74
		var peg := _lathe(drum, "Peg%d" % index, lacquer, [[0.2, 0.034, dark],
			[tip - 0.012, 0.029, dark], [tip, 0.022, wood], [tip, 0.001, wood]], 14)
		peg.basis = Basis(Quaternion(Vector3.UP, out.normalized()))
		peg.position.y = spec[1]
		index += 1

	var eye := MeshInstance3D.new()
	eye.name = "Eye"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.035
	torus.outer_radius = 0.065
	eye.mesh = torus
	var iron := _material(0.45, 0.2)
	iron.vertex_color_use_as_albedo = false
	iron.albedo_color = Color(0.1, 0.08, 0.065)
	iron.metallic = 0.6
	eye.material_override = iron
	eye.rotation.x = PI / 2
	eye.position.y = 0.625
	drum.add_child(eye)
	_build_rope(matte)

	_sensor = Area3D.new()
	_sensor.name = "Sensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = STRIKE_MASK
	_sensor.monitorable = false
	var box := BoxShape3D.new()
	var depth := maxf(BODY_RADIUS * 2.0, 2.0 * (absf(global_position.z) + 0.15))
	box.size = Vector3(BODY_RADIUS * 2.0, BODY_HALF * 2.0, depth)
	var shape := CollisionShape3D.new()
	shape.shape = box
	_sensor.add_child(shape)
	_sensor.position = drum.position
	_sensor.body_entered.connect(_on_body_entered)
	_swing.add_child(_sensor)


# Two laid strands from the pivot to the eye bolt.
func _build_rope(material: StandardMaterial3D) -> void:
	var length := _rope + BODY_HALF - 0.66
	var rows := maxi(8, int(length * 48.0))
	for strand in 2:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tone := Color(0.22, 0.165, 0.11) if strand == 0 else Color(0.16, 0.12, 0.08)
		for j in rows + 1:
			var y := -length * j / rows
			var turn := -y * 17.0 + strand * PI
			var centre := Vector3(cos(turn), 0.0, sin(turn)) * 0.006 + Vector3(0, y, 0)
			for i in 7:
				var a := TAU * i / 6
				var n := Vector3(cos(a), 0.0, sin(a))
				tool.set_color(tone)
				tool.set_normal(n)
				tool.add_vertex(centre + n * 0.015)
		_stitch(tool, rows, 6)
		var mesh := MeshInstance3D.new()
		mesh.name = "Rope%d" % strand
		mesh.mesh = tool.commit()
		mesh.material_override = material
		_swing.add_child(mesh)


# Surface of revolution about +Y. profile rows are [y, radius, colour].
func _lathe(parent: Node3D, label: String, material: StandardMaterial3D,
		profile: Array, sides := 40) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in profile.size():
		var y: float = profile[j][0]
		var radius: float = profile[j][1]
		var before: Array = profile[maxi(j - 1, 0)]
		var after: Array = profile[mini(j + 1, profile.size() - 1)]
		var slope := Vector2(after[0] - before[0], before[1] - after[1]).normalized()
		for i in sides + 1:
			var a := TAU * i / sides
			# Long grain: uneven stripes that run down the turned surface.
			var grain := 1.0 + 0.11 * sin(a * 13.0 + 2.0 * sin(y * 5.0)) * sin(a * 5.0 + y * 3.0) \
				+ 0.05 * sin(a * 31.0 + y * 11.0)
			var colour: Color = profile[j][2]
			tool.set_color(Color(colour.r * grain, colour.g * grain, colour.b * grain))
			tool.set_normal(Vector3(sin(a) * slope.x, slope.y, cos(a) * slope.x).normalized())
			tool.add_vertex(Vector3(sin(a) * radius, y, cos(a) * radius))
	_stitch(tool, profile.size() - 1, sides)
	var mesh := MeshInstance3D.new()
	mesh.name = label
	mesh.mesh = tool.commit()
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh


static func _stitch(tool: SurfaceTool, rows: int, sides: int) -> void:
	for j in rows:
		for i in sides:
			var a := j * (sides + 1) + i
			var b := a + sides + 1
			for k: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(k)


static func _material(roughness: float, clearcoat: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if clearcoat > 0.0:
		material.clearcoat_enabled = true
		material.clearcoat = clearcoat
		material.clearcoat_roughness = 0.25
	return material
