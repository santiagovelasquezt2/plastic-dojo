class_name HelmetPickup
extends RigidBody3D
## wpn_helmet (GAP-281): a molded toy battle helmet that armors one head.
##
## Self-contained. The owner of the hit logic calls absorb_hit() before it
## applies damage, and try_pickup() / equip_to() to hand the helmet out.
## Prototype wpn_helmet.xml: hold="1", r=60, pickingRadius=80. The hit budget,
## damage split and pop-off numbers are authored for this rebuild.
signal combat_cue(kind: StringName, point: Vector3)
signal equipped(holder_id: int)
signal popped(velocity: Vector3, broken: bool)

const GROUP := &"helmet_pickups"
const WORLD := 1 | 2
const PICKUP := 32
const PX := 1.70 / 335.0
const PICK_RADIUS := 80.0 * PX

const MAX_HITS := 3
## Share of a head hit that the shell takes. Odd damage rounds toward the shell.
const ABSORB := 0.5
## One hit of at least this damage, or this impulse (N s), knocks the helmet off.
const HEAVY_DAMAGE := 20
const HEAVY_IMPULSE := 18.0

## Seconds from pop-off to despawn. A second pickup cancels the countdown.
const LIFETIME := 6.0
const FADE_DURATION := .25
## CharacterConfig_03 releaseTimer: the last wearer cannot catch it at once.
const REGRAB_LOCKOUT := .5
const SETTLE_TIME := .25
const POP_LIFT := 5.5
const POP_SPIN := 14.0
const MAX_KNOCK := 6.0
const FLIP_HOP := 2.8
const BOUNCE := .45
const FRICTION := .55

## The mesh is authored large and shrunk to fit the rig's .13 m painted face.
const SIZE := .72
## Rim plane on a bare physics head, and on a rig head with no painted face.
const BODY_SEAT := Vector3(0, .09, 0)
const RIG_SEAT := Vector3(0, .26, .02)
## Rim plane below the top of the painted face.
const BROW_DEPTH := .075
## Headgear that the helmet replaces, as reference team hats do.
const HEADGEAR: Array[String] = ["BellHat", "ConicalHat", "BrimBinding", "Crown", "Fringe",
		"Fringe_001", "Coil", "Roll", "PinTip"]
const DOME_RADIUS := .265
const DOME_HEIGHT := .23
const BRIM_RADIUS := .335
const BRIM_DROP := .045
const SHELL := .016
const SEGMENTS := 32

## Set before the helmet enters the tree. Team red is FF4936, blue 368AFF.
@export var shell_color := Color("d8262c")
@export var trim_color := Color("f2b62c")

var holder_id := 0
var remaining_hits := MAX_HITS
## Seconds since the last pop-off.
var age := 0.0

var _state := "loose"
var _model: Node3D
var _holder: Node
var _anchor: Node3D
var _offset := Vector3.ZERO
var _on_rig := false
var _hidden: Array[Node3D] = []
var _last_holder_id := 0
var _lockout := 0.0
var _rest := 0.0
var _supported := false
var _fall_speed := 0.0


func _init() -> void:
	mass = .6
	can_sleep = true
	continuous_cd = true
	axis_lock_linear_z = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = .05
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = .25
	max_contacts_reported = 4
	# The weight sits low, near the rim.
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, .03, 0)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = BOUNCE
	physics_material_override.friction = FRICTION
	collision_layer = PICKUP
	collision_mask = WORLD


func _ready() -> void:
	# Follow the head after the fighter has posed it for this tick.
	process_physics_priority = 2
	add_to_group(GROUP)
	var collider := CollisionShape3D.new()
	collider.name = "Collision"
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for ring: Vector2 in [Vector2(0, DOME_HEIGHT), Vector2(DOME_RADIUS * .72, DOME_HEIGHT * .72),
			Vector2(DOME_RADIUS, DOME_HEIGHT * .25), Vector2(BRIM_RADIUS, -BRIM_DROP)]:
		for i in 12:
			points.append(Vector3(cos(TAU * i / 12.0) * ring.x, ring.y, sin(TAU * i / 12.0) * ring.x) * SIZE)
	hull.points = points
	collider.shape = hull
	add_child(collider)
	_build_model()


func _notification(what: int) -> void:
	# A worn model lives under the head. Do not leave it there.
	if what == NOTIFICATION_PREDELETE:
		_show_headgear()
		if is_instance_valid(_model) and _model.get_parent() != self:
			_model.queue_free()


func get_state() -> String:
	return "despawned" if is_queued_for_deletion() else _state


## The visible helmet. It is a child of the wearer's head while equipped.
func get_model() -> Node3D:
	return _model


func can_be_picked_up() -> bool:
	return remaining_hits > 0 and get_state() in ["loose", "popped", "settled"]


## Walk-over or grab pickup. Succeeds when any limb is within pickingRadius.
func try_pickup(fighter: Node3D) -> bool:
	if not can_be_picked_up() or not is_instance_valid(fighter) or not fighter.is_inside_tree():
		return false
	if fighter.get("knocked_down") == true or (fighter.get("health") != null and fighter.health <= 0):
		return false
	var parts: Array = fighter.bodies.values() if fighter.get("bodies") is Dictionary else [fighter]
	for part: Node3D in parts:
		if part.global_position.distance_to(global_position) <= PICK_RADIUS:
			return equip_to(fighter.get_instance_id(), Vector3.ZERO)
	return false


## holder_id is the instance id of a fighter or of any Node3D. head_offset moves
## the helmet from the head socket. An id with no node is a bare seat, and
## head_offset is then a world point.
func equip_to(new_holder_id: int, head_offset: Vector3) -> bool:
	if not can_be_picked_up() or new_holder_id == 0:
		return false
	if new_holder_id == _last_holder_id and _lockout > 0.0:
		return false
	for other in get_tree().get_nodes_in_group(GROUP):
		if other != self and other.get_state() == "equipped" and other.holder_id == new_holder_id:
			return false
	holder_id = new_holder_id
	_offset = head_offset
	# Object ids start above the 24 slot bits, so a small seat number is not one.
	var is_object := (new_holder_id < 0 or new_holder_id >= 1 << 24) and is_instance_id_valid(new_holder_id)
	_holder = instance_from_id(new_holder_id) as Node if is_object else null
	_find_socket()
	_state = "equipped"
	age = 0.0
	_rest = 0.0
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_model.scale = Vector3.ONE
	if _anchor:
		_offset += head_offset
		_model.reparent(_anchor, false)
	else:
		_place(Transform3D(Basis.IDENTITY, head_offset))
	_follow()
	_model.reset_physics_interpolation()
	combat_cue.emit(&"plastic_clack", _model.global_position)
	equipped.emit(holder_id)
	return true


## Call this before damage is applied. Damage is whole hit points.
func absorb_hit(damage: int, impulse: float, is_head_hit: bool) -> Dictionary:
	var result := {
		"absorbed_damage": 0, "passthrough_damage": damage,
		"popped_off": false, "remaining_hits": remaining_hits,
	}
	if get_state() != "equipped":
		return result
	var heavy := impulse >= HEAVY_IMPULSE
	if is_head_hit and (damage > 0 or heavy):
		var absorbed := ceili(maxi(damage, 0) * ABSORB)
		remaining_hits -= 1
		heavy = heavy or damage >= HEAVY_DAMAGE
		result.absorbed_damage = absorbed
		result.passthrough_damage = damage - absorbed
		result.remaining_hits = remaining_hits
		combat_cue.emit(&"plastic_clack", _model.global_position)
	# A body blow never changes damage, but a big one still shakes the hat loose.
	if heavy or remaining_hits <= 0:
		pop_off(_knock_from(impulse))
		result.popped_off = true
	return result


## Send the helmet up, spinning. knock_vel is the velocity of the blow.
func pop_off(knock_vel: Vector3) -> void:
	if get_state() != "equipped":
		return
	var pose := _model.global_transform
	var mirrored: bool = _model.global_basis.x.x < 0
	var tilt := 0.0
	if is_instance_valid(_holder) and _holder.get("bodies") is Dictionary:
		tilt = _holder.bodies.Head.global_rotation.z
	if _model.get_parent() != self:
		_model.reparent(self, false)
	_show_headgear()
	_model.transform = Transform3D(Basis(Vector3.UP, PI if mirrored else 0.0), Vector3.ZERO)
	_last_holder_id = holder_id
	_lockout = REGRAB_LOCKOUT
	holder_id = 0
	_holder = null
	_anchor = null
	_state = "popped"
	age = 0.0
	_rest = 0.0
	_supported = false
	_place(Transform3D(Basis(Vector3.BACK, tilt), pose.origin))
	collision_layer = PICKUP
	collision_mask = WORLD
	freeze = false
	sleeping = false
	var side := signf(knock_vel.x) if absf(knock_vel.x) > .01 else (1.0 if mirrored else -1.0)
	linear_velocity = Vector3(clampf(knock_vel.x * .5, -MAX_KNOCK, MAX_KNOCK),
			POP_LIFT + clampf(knock_vel.y * .25, 0.0, 2.0), 0)
	angular_velocity = Vector3(0, 0, -side * POP_SPIN)
	combat_cue.emit(&"plastic_clack", global_position)
	popped.emit(linear_velocity, remaining_hits <= 0)


# The impulse gives the strength. The wearer's facing gives the direction.
func _knock_from(impulse: float) -> Vector3:
	var back := -1.0
	if is_instance_valid(_holder) and _holder.get("facing") != null:
		back = -float(_holder.facing)
	return Vector3(back * clampf(2.0 + impulse * .2, 2.0, 2.0 * MAX_KNOCK), 0, 0)


func _place(pose: Transform3D) -> void:
	global_transform = pose
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, pose)
	reset_physics_interpolation()


# The fighter the player sees is a rig beside the physics bodies. Seat on the
# painted face when there is one, so costume and stance offsets carry the hat.
func _find_socket() -> void:
	_anchor = null
	_on_rig = false
	_offset = Vector3.ZERO
	if not _holder:
		return
	for child in _holder.get_children():
		var head := child.get_node_or_null("Pelvis/Torso/Head") as Node3D
		if not head:
			continue
		_on_rig = true
		_anchor = head
		_offset = RIG_SEAT
		var face := head.find_child("PaintedFace", true, false) as MeshInstance3D
		if face:
			_anchor = face.get_parent()
			var box := face.transform * face.get_aabb()
			_offset = Vector3(box.get_center().x, box.end.y - BROW_DEPTH, box.get_center().z)
		for id in HEADGEAR:
			var gear := head.find_child(id, true, false) as Node3D
			if gear and gear.visible:
				gear.visible = false
				_hidden.append(gear)
		return
	if _holder.get("bodies") is Dictionary:
		_anchor = _holder.bodies.get("Head")
		_offset = BODY_SEAT
	else:
		_anchor = _holder as Node3D


func _show_headgear() -> void:
	for gear in _hidden:
		if is_instance_valid(gear):
			gear.visible = true
	_hidden.clear()


func _follow() -> void:
	var yaw := 0.0
	if _on_rig:
		# The rig faces its own +Z. The visor is on the model's +X.
		yaw = -PI / 2
	elif is_instance_valid(_holder) and _holder.get("facing") != null and _holder.facing < 0:
		yaw = PI
	if is_instance_valid(_anchor):
		_model.transform = Transform3D(Basis(Vector3.UP, yaw), _offset)
		# The idle body tracks the wearer so queries and pop-off start there.
		global_position = _model.global_position
	else:
		_model.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)


func _physics_process(dt: float) -> void:
	if _state == "equipped":
		var lost := holder_id != 0 and _holder != null and not is_instance_valid(_holder)
		# The model goes with a freed head. Make a new one.
		if not is_instance_valid(_model):
			_build_model()
			lost = true
		if lost or (is_instance_valid(_holder) and _holder.get("health") != null and _holder.health <= 0):
			pop_off(Vector3.ZERO)
		else:
			_follow()
		return
	_lockout = maxf(0.0, _lockout - dt)
	var still := sleeping or (_supported and linear_velocity.length() < .08 and absf(angular_velocity.z) < .25)
	_supported = false
	_rest = _rest + dt if still else 0.0
	if _state == "popped" and _rest >= SETTLE_TIME - 1e-6:
		_state = "settled"
	# A fresh drop from a pot stays until someone takes it.
	if _state == "loose":
		return
	age += dt
	var remaining := LIFETIME - age
	if remaining <= 1e-6:
		queue_free()
	elif remaining < FADE_DURATION:
		var t := remaining / FADE_DURATION
		_model.scale = Vector3.ONE * t * t


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	for i in state.get_contact_count():
		if state.get_contact_local_normal(i).y <= .7:
			continue
		_supported = true
		if _fall_speed < -1.5:
			combat_cue.emit.call_deferred(&"plastic_clack", state.get_contact_local_position(i))
		# Keep the lively bounce, then bleed skitter and rocking.
		if absf(state.linear_velocity.y) < .35:
			var keep := exp(-6.0 * state.step)
			state.linear_velocity.x *= keep
			state.angular_velocity *= keep
		# A toy that comes to rest off its rim hops once and flips upright.
		var lean := state.transform.basis.get_euler().z
		if absf(lean) > .3 and state.linear_velocity.length() < .3 and absf(state.angular_velocity.z) < 1.0:
			state.linear_velocity.y = FLIP_HOP
			state.angular_velocity.z = -lean * state.total_gravity.length() / (2.0 * FLIP_HOP)
		break
	_fall_speed = state.linear_velocity.y


# --- procedural toy-plastic model -------------------------------------------

func _build_model() -> void:
	_model = Node3D.new()
	_model.name = "HelmetModel"
	add_child(_model)
	var shell := _vinyl(shell_color, .26)
	var trim := _vinyl(trim_color, .2)
	trim.metallic = .35
	var liner := _vinyl(shell_color.darkened(.65), .75)
	liner.clearcoat_enabled = false

	# Profiles run from the pole to the brim as (radius, height).
	var outer := PackedVector2Array()
	for i in 9:
		var a := PI * .5 * i / 8.0
		outer.append(Vector2(sin(a) * DOME_RADIUS, cos(a) * DOME_HEIGHT))
	outer.append(Vector2(DOME_RADIUS + .030, -.026))
	outer.append(Vector2(BRIM_RADIUS, -BRIM_DROP))
	var inner := PackedVector2Array()
	for i in range(outer.size() - 1, -1, -1):
		var p := outer[i]
		inner.append(Vector2(maxf(0.0, p.x - SHELL), p.y - SHELL))
	_part("Shell", _lathe(outer), shell)
	_part("Liner", _lathe(inner), liner)

	_part("RimTrim", _torus(BRIM_RADIUS, .018), trim, Vector3(0, -BRIM_DROP - SHELL * .5, 0))
	_part("Band", _torus(DOME_RADIUS + .002, .012), trim, Vector3(0, .012, 0))
	_part("CrestRidge", _crest(), trim)
	var knob := SphereMesh.new()
	knob.radius = .036
	knob.height = .072
	_part("CrestKnob", knob, trim, Vector3(0, DOME_HEIGHT + .048, 0))
	var stem := CylinderMesh.new()
	stem.top_radius = .014
	stem.bottom_radius = .034
	stem.height = .04
	_part("CrestStem", stem, trim, Vector3(0, DOME_HEIGHT + .016, 0))
	_part("Visor", _visor(), shell)
	var rivet := SphereMesh.new()
	rivet.radius = .017
	rivet.height = .034
	for i in 8:
		var a := TAU * (i + .5) / 8.0
		_part("Rivet%d" % i, rivet, trim,
				Vector3(cos(a) * (DOME_RADIUS + .004), .044, sin(a) * (DOME_RADIUS + .004)))


func _part(id: String, mesh: Mesh, material: Material, at := Vector3.ZERO) -> void:
	var piece := MeshInstance3D.new()
	piece.name = id
	piece.mesh = mesh
	piece.material_override = material
	piece.position = at * SIZE
	piece.scale = Vector3.ONE * SIZE
	_model.add_child(piece)


static func _vinyl(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic_specular = .6
	mat.clearcoat_enabled = true
	mat.clearcoat = .35
	mat.clearcoat_roughness = .18
	mat.rim_enabled = true
	mat.rim = .25
	mat.rim_tint = .5
	return mat


static func _torus(radius: float, tube: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = SEGMENTS
	mesh.ring_segments = 10
	return mesh


# Godot front faces wind clockwise seen from outside.
static func _quad(tool: SurfaceTool, p: Array, n: Array) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(n[i])
		tool.add_vertex(p[i])


static func _lathe(profile: PackedVector2Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals: Array[Vector2] = []
	for i in profile.size():
		var along := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		normals.append(Vector2(-along.y, along.x).normalized())
	for s in SEGMENTS:
		var a := TAU * s / SEGMENTS
		var b := TAU * (s + 1) / SEGMENTS
		for i in profile.size() - 1:
			var p := []
			var n := []
			for corner: Array in [[i, a], [i + 1, a], [i + 1, b], [i, b]]:
				var at: Vector2 = profile[corner[0]]
				var out: Vector2 = normals[corner[0]]
				var turn: float = corner[1]
				p.append(Vector3(cos(turn) * at.x, at.y, sin(turn) * at.x))
				n.append(Vector3(cos(turn) * out.x, out.y, sin(turn) * out.x).normalized())
			_quad(tool, p, n)
	return tool.commit()


# A raised fin over the crown, front to back, so the side view reads at once.
static func _crest() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := .016
	var steps := 20
	var base: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in steps + 1:
		var a := lerpf(-1.35, 1.35, float(i) / steps)
		var rise := .048 * pow(cos(a * 1.1), .6)
		base.append(Vector3(sin(a) * (DOME_RADIUS - .006), cos(a) * (DOME_HEIGHT - .006), 0))
		top.append(Vector3(sin(a) * (DOME_RADIUS + rise), cos(a) * (DOME_HEIGHT + rise), 0))
	var z := Vector3(0, 0, half)
	for i in steps:
		_quad(tool, [base[i] + z, top[i] + z, top[i + 1] + z, base[i + 1] + z], _flat(Vector3.BACK))
		_quad(tool, [base[i] - z, base[i + 1] - z, top[i + 1] - z, top[i] - z], _flat(Vector3.FORWARD))
		var n0 := Vector3(top[i].x, top[i].y, 0).normalized()
		var n1 := Vector3(top[i + 1].x, top[i + 1].y, 0).normalized()
		_quad(tool, [top[i] + z, top[i] - z, top[i + 1] - z, top[i + 1] + z], [n0, n0, n1, n1])
	_quad(tool, [base[0] - z, top[0] - z, top[0] + z, base[0] + z], _flat(Vector3.LEFT))
	_quad(tool, [base[steps] + z, top[steps] + z, top[steps] - z, base[steps] - z], _flat(Vector3.RIGHT))
	return tool.commit()


# A short peak over the brow. +X is the wearer's front.
static func _visor() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	var rows: Array[PackedVector3Array] = []
	for i in steps + 1:
		var a := lerpf(-.85, .85, float(i) / steps)
		var reach := .085 * cos(a * 1.55)
		var dir := Vector3(cos(a), 0, sin(a))
		var root := dir * (DOME_RADIUS - .018) + Vector3.UP * .075
		var lip := dir * (DOME_RADIUS + .030 + reach) + Vector3.UP * .040
		rows.append(PackedVector3Array([root, lip, lip + Vector3.DOWN * SHELL, root + Vector3.DOWN * SHELL]))
	for i in steps:
		var p := rows[i]
		var q := rows[i + 1]
		var up := Vector3(cos(lerpf(-.85, .85, (i + .5) / steps)) * .25, 1, 0).normalized()
		var out := ((p[1] + q[1]) * Vector3(.5, 0, .5)).normalized()
		_quad(tool, [p[0], p[1], q[1], q[0]], _flat(up))
		_quad(tool, [p[1], p[2], q[2], q[1]], _flat(out))
		_quad(tool, [p[2], p[3], q[3], q[2]], _flat(-up))
	return tool.commit()


static func _flat(normal: Vector3) -> Array:
	return [normal, normal, normal, normal]
