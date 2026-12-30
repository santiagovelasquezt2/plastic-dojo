@tool
extends Node3D


# The common front plane is z = 0. Fighters constrain their own Z motion.
const PATH := [
	Vector2(-4.0, 0.35), Vector2(-3.33, 0.25), Vector2(-2.5, 0.1),
	Vector2(-1.67, 0.03), Vector2(-0.75, 0.02), Vector2.ZERO,
	Vector2(0.75, 0.08), Vector2(1.5, 0.17), Vector2(2.67, 0.18), Vector2(3.67, 0.22)
]
const LOWER := [Vector2(-2.45, 1.65), Vector2(-1.465, 1.52), Vector2(-0.48, 1.48)]
const UPPER := [Vector2(0.45, 2.28), Vector2(1.46, 2.4), Vector2(2.47, 2.52)]

const MAPS := {
	&"bark": preload("res://assets/stages/glade/textures/bark.png"),
	&"dirt": preload("res://assets/stages/glade/textures/dirt.png"),
	&"leaf": preload("res://assets/stages/glade/textures/leaf.png"),
	&"moss": preload("res://assets/stages/glade/textures/moss.png"),
	&"plaque": preload("res://assets/stages/glade/textures/plaque.png"),
	&"sky": preload("res://assets/stages/glade/textures/sky.png"),
	&"stone": preload("res://assets/stages/glade/textures/stone.png"),
	&"timber": preload("res://assets/stages/glade/textures/timber.png"),
	&"water": preload("res://assets/stages/glade/textures/water.png"),
}

# Map channels are data. Convert the painted display values once for Forward+.
# Emission holds the baked bounce. Low diffuse reflectance retains moving shadows.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool mapped = true;
uniform float response = 0.16;
uniform vec3 hung_centre = vec3(0.0);
uniform vec3 hung_reach = vec3(0.0);
uniform vec3 hung_shift = vec3(0.0);
void vertex() {
	vec3 arm = abs(VERTEX - hung_centre);
	if (arm.x < hung_reach.x && arm.y < hung_reach.y && arm.z < hung_reach.z) {
		VERTEX += hung_shift;
	}
}
void fragment() {
	vec4 sample_rgba = mapped ? texture(grain, UV) : vec4(0.502,0.502,0.502,1.0);
	if (sample_rgba.a < 0.38) { discard; }
	vec3 rgb = clamp(COLOR.rgb * sample_rgba.rgb * (255.0/128.0), vec3(0.0), vec3(1.0));
	vec3 linear_rgb = mix(rgb / 12.92, pow((rgb + 0.055)/1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	vec3 base = OUTPUT_IS_SRGB ? rgb : linear_rgb;
	EMISSION = base;
	ALBEDO = base * response * (OUTPUT_IS_SRGB ? 1.0 : 2.1);
}
"""

# Basin survey: the drum of the left
# hanging dummy has its ends at v 110 and 171.5 and its middle at u 145.5.
# Through that lens (59.35 px for each fighter height on the lane; both deck
# tips and the right dummy agree within 3 px) the model draws the drum 16 px
# to the right of and 14 px below that place. The model holds the drum in the
# timber batch and its rope in the bark batch, with the light painted in, so
# the shader moves the two together. Each box holds that one part and no other.
const LEFT_DUMMY_SHIFT := Vector3(-0.29, 0.25, 0.0)
const LEFT_DUMMY := {
	&"timber": [Vector3(-2.663, 2.55, -0.58), Vector3(1.0, 0.625, 1.0)],
	&"bark": [Vector3(-2.7075, 6.0, -0.543), Vector3(0.2, 3.1, 0.2)],
}

# Safety limits in metres from the stage origin. No paired crossing/KO in the captures.
@export var kill_x := 8.0
@export var kill_y := -3.0
@export var four_player_opening := false


func is_out_of_bounds(world_position: Vector3) -> bool:
	var offset := world_position - global_position
	return absf(offset.x) > kill_x or offset.y < kill_y


func _ready() -> void:
	_paint_scenery()
	if Engine.is_editor_hint():
		return
	process_physics_priority = 1
	if four_player_opening:
		# Seat order of 4Rph 1-10 s, left to right: P2, P1, P3 on the upper deck, P4.
		$SpawnP1.position = Vector3(-1.6, 0.029239, 0)
		$SpawnP2.position = Vector3(-3.62, 0.293284, 0)
		if has_node("SpawnP3"):
			$SpawnP3.position = Vector3(2.1, 2.47604, 0)
		if has_node("SpawnP4"):
			$SpawnP4.position = Vector3(3.55, 0.2152, 0)
	Contacts.seal_walls($Walls)
	Contacts.strip($Floor, PATH, 1.0)
	Contacts.strip($LowerDeck, LOWER, 0.63)
	Contacts.strip($UpperDeck, UPPER, 0.63)


func _paint_scenery() -> void:
	var shader := Shader.new()
	shader.code = SURFACE
	for mesh: MeshInstance3D in $Scenery.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if mesh.name == &"solid":
			mat.set_shader_parameter("mapped", false)
		else:
			mat.set_shader_parameter("grain", MAPS[mesh.name])
		if mesh.name in [&"sky", &"stone", &"water"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mat.set_shader_parameter("response", 0.0)
		elif mesh.name == &"moss":
			mat.set_shader_parameter("response", 0.055)
		if LEFT_DUMMY.has(mesh.name):
			mat.set_shader_parameter("hung_centre", LEFT_DUMMY[mesh.name][0])
			mat.set_shader_parameter("hung_reach", LEFT_DUMMY[mesh.name][1])
			mat.set_shader_parameter("hung_shift", LEFT_DUMMY_SHIFT)
		mesh.material_override = mat


# Shared lane geometry and contact rules for the four arenas. Keep the surveyed
# top edge exact even where slopes change. Only pass-through decks have open backs.
class Contacts:
	const MOVING := 256
	const TARGETS := 4 | 16 | 32 | 64 # ragdoll, prop, pickup, projectile

	static func attach(body: CollisionObject3D, shape: Shape3D, at := Vector3.ZERO) -> CollisionShape3D:
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = at
		body.add_child(collider)
		return collider

	static func strip(body: StaticBody3D, trace: Array, half_depth: float) -> void:
		var faces := PackedVector3Array()
		var span := Vector3.BACK * (2.0 * half_depth)
		var slab_body: StaticBody3D
		if body.is_in_group(&"one_way_platform"):
			slab_body = ensure_solid_slab(body)
		for i in range(1, trace.size()):
			var a := Vector3(trace[i-1].x, trace[i-1].y, -half_depth)
			var b := Vector3(trace[i].x, trace[i].y, -half_depth)
			if body.is_in_group(&"one_way_platform"):
				faces.append_array([a, b, b + span, a, b + span, a + span])
				var drop := Vector3.DOWN * 0.35
				var solid := ConvexPolygonShape3D.new()
				solid.margin = 0.001
				solid.points = [a, b, b + span, a + span, a + drop, b + drop,
					b + span + drop, a + span + drop]
				attach(slab_body, solid)
				continue
			var down := Vector3.DOWN * 0.4
			var slab := ConvexPolygonShape3D.new()
			slab.margin = 0.001
			slab.points = [a, b, b + span, a + span, a + down, b + down,
				b + span + down, a + span + down]
			attach(body, slab)
		if not faces.is_empty():
			var deck := ConcavePolygonShape3D.new()
			deck.set_faces(faces)
			deck.backface_collision = false
			attach(body, deck)
			body.move_child(body.get_child(-1), 0)

	# FT-1: attach a downward-thickened convex slab on layer ONE_WAY_SOLID so
	# spinning limbs and stacked slams cannot tunnel through hollow deck quads
	# while layer-2 upward rays and get_faces() on child 0 stay untouched.
	static func ensure_solid_slab(deck: StaticBody3D) -> StaticBody3D:
		var existing := deck.get_node_or_null("SolidSlab") as StaticBody3D
		if existing != null:
			return existing
		var slab := StaticBody3D.new()
		slab.name = "SolidSlab"
		slab.collision_layer = ActiveRagdollFighter.ONE_WAY_SOLID
		slab.collision_mask = 0
		deck.add_child(slab)
		var stage := deck.get_parent()
		if stage != null:
			var list: Array = stage.get_meta(&"_one_way_decks", [])
			if not list.has(deck):
				list.append(deck)
				stage.set_meta(&"_one_way_decks", list)
		return slab

	static func add_solid_segment(deck: StaticBody3D, start: Vector3, end: Vector3, depth: float) -> void:
		var slab_body := ensure_solid_slab(deck)
		var a := start + Vector3.FORWARD * depth
		var b := end + Vector3.FORWARD * depth
		var span := Vector3.BACK * (2.0 * depth)
		var drop := Vector3.DOWN * 0.35
		var solid := ConvexPolygonShape3D.new()
		solid.margin = 0.001
		solid.points = [a, b, b + span, a + span, a + drop, b + drop,
			b + span + drop, a + span + drop]
		attach(slab_body, solid)

	static func drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
		if dropping:
			fighter.add_collision_exception_with(deck)
		else:
			fighter.remove_collision_exception_with(deck)
		var slab := deck.get_node_or_null("SolidSlab") as PhysicsBody3D
		if slab != null:
			if dropping:
				fighter.add_collision_exception_with(slab)
			else:
				fighter.remove_collision_exception_with(slab)
		# Containment reads this list. The engine's own one can name bodies that
		# are already freed, such as the limbs of a weapon's last holder.
		var open: Array[RID] = []
		open.assign(fighter.get_meta(&"_open_decks", []))
		for body: PhysicsBody3D in [deck, slab]:
			if body != null:
				open.erase(body.get_rid())
				if dropping:
					open.append(body.get_rid())
		fighter.set_meta(&"_open_decks", open)

	# FT-2: twin off-axis rays prevent Jolt triangle-edge seam misses.
	static func cast_support(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3, mask: int) -> Dictionary:
		var best := {}
		var best_y := -INF
		for offset in [Vector3.ZERO, Vector3(-0.025, 0, 0.001), Vector3(0.025, 0, -0.001)]:
			var ray := PhysicsRayQueryParameters3D.create(start + offset, finish + offset, mask)
			ray.hit_back_faces = false
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and hit.normal.y > 0.5 and hit.position.y > best_y:
				best = hit
				best_y = hit.position.y
		return best

	# Under the ring-out line, or past the kill line beyond the end of the lane.
	static func is_out(stage: Node3D, at: Vector3) -> bool:
		if stage.has_method(&"is_out_of_bounds"):
			return stage.is_out_of_bounds(at)
		var local := stage.to_local(at)
		return local.y < stage.kill_y or absf(local.x) > (stage.OPEN_LIMIT if &"OPEN_LIMIT" in stage else stage.kill_x)

	# No body, alive or knocked out, may pass through a solid or stay in one. A
	# beaten fighter is refilled after 3 s (5bfIZyc1oE0 B 7442-7622), so the body
	# has to stay sound that long.
	# True when the body was put somewhere else on this tick.
	static func guard_body(stage: Node3D, fighter: ActiveRagdollFighter, dt: float) -> bool:
		if rescue_tunnelled(stage, fighter) or free_buried(stage, fighter, dt):
			return true
		expel_limbs(fighter, dt)
		return false

	# FT-4: a pelvis that passes through the top face of a solid WORLD floor has
	# tunnelled. Put the fighter back at once, before any KO plane (the stage's
	# or the mode's) can score it. Entering the space under a floor from the
	# side is a legal fall and never sets the crossing flag.
	const RESCUE_DEPTH := 0.35
	const LYING := 0.15 # m from the floor to the hips of a body that lies on it

	static func rescue_tunnelled(stage: Node3D, fighter: ActiveRagdollFighter) -> bool:
		var p := fighter.pelvis.global_position
		var prev: Vector3 = fighter.get_meta(&"_floor_prev", p)
		fighter.set_meta(&"_floor_prev", p)
		# Moved there (240 m/s at 60 Hz) with no safe place to go back to: meant.
		if p.distance_to(prev) > 4.0 and not fighter._last_safe_pos.is_finite():
			fighter.set_meta(&"_floor_crossed", false)
			return false
		var space := fighter.get_world_3d().direct_space_state
		var crossed: bool = fighter.get_meta(&"_floor_crossed", false)
		if not crossed and p.y < prev.y:
			crossed = not cast_support(space, prev, p, ActiveRagdollFighter.WORLD).is_empty()
		if not crossed:
			return false
		# With no end walls a body can leave the stage, and under the ring-out line
		# it has: 5bfIZyc1oE0 scores that fall at B 4601-4607. Where end walls close
		# the lane there is no way down, so nothing below the floor is a fall.
		if not stage.has_node("Walls") and is_out(stage, p):
			fighter.set_meta(&"_floor_crossed", false)
			return false
		var hit := cast_support(space, p + Vector3.UP * 12.0, p, ActiveRagdollFighter.WORLD)
		fighter.set_meta(&"_floor_crossed", not hit.is_empty())
		if hit.is_empty() or p.y > hit.position.y - RESCUE_DEPTH:
			return false
		# A carried fighter follows the carrier, who is rescued instead.
		if is_instance_valid(fighter.held_by):
			return false
		if fighter.health <= 0: # lies where it fell, and does not stand up
			_shift(fighter, Vector3.UP * (hit.position.y + LYING - p.y))
			return true
		var safe := fighter._last_safe_pos if fighter._last_safe_pos.is_finite() else hit.position as Vector3
		# The deck sweep can mark a body already inside the rock as standing.
		# Whatever solid covers the safe point carries the fighter instead.
		var cover := cast_support(space, safe + Vector3.UP * 12.0, safe, ActiveRagdollFighter.WORLD)
		if not cover.is_empty():
			safe.y = cover.position.y + fighter._rest[0].y
		print("[FALL_RESCUE] fighter=%s from=%s to=%s" % [fighter.name, p, safe])
		_stand_at(fighter, space, safe)
		return true

	# Hips inside a wall, a house or a cliff. The solid carries the body above every
	# ring-out line, so no fall ends it, and contacts push towards whichever face
	# is nearest, which can lead further in. Hips that went through a face at speed
	# come back out of it. Hips that were never seen outside, or that stay in for
	# this long, go to the nearest free place.
	const BURIED_TIME := 0.5 # s. LIMB_EXIT clears 1.5 m by then.

	static func free_buried(stage: Node3D, fighter: ActiveRagdollFighter, dt: float) -> bool:
		var space := fighter.get_world_3d().direct_space_state
		var hip := fighter.pelvis.global_position
		# Put down here rather than moved here, so there is no face to go back to.
		if hip.distance_to(fighter.pelvis.get_meta(&"_limb_prev", hip)) > 2.0:
			fighter.pelvis.remove_meta(&"_outside")
		if is_instance_valid(fighter.held_by) or not _is_solid(space, hip):
			fighter.set_meta(&"_buried_time", 0.0)
			return false
		var buried: float = fighter.get_meta(&"_buried_time", 0.0) + dt
		fighter.set_meta(&"_buried_time", buried)
		if fighter.pelvis.has_meta(&"_outside"):
			var face := _world_ray(space, fighter.pelvis.get_meta(&"_outside"), hip)
			var depth: float = (face.position - hip).dot(face.normal) if face else 0.0
			if depth > RESCUE_DEPTH:
				_shift(fighter, face.normal * (depth + LYING))
				return true
			if buried < BURIED_TIME:
				return false
		elif is_out(stage, hip):
			return false # put down past the kill line, which decides
		var free := _nearest_air(stage, space, hip)
		print("[BURIED] fighter=%s from=%s to=%s" % [fighter.name, hip, free])
		if fighter.health > 0:
			_stand_at(fighter, space, free)
		else:
			_shift(fighter, free - hip)
		return true

	# Straight up, or level towards the middle of the lane, whichever is nearer.
	static func _nearest_air(stage: Node3D, space: PhysicsDirectSpaceState3D, from: Vector3) -> Vector3:
		var room := PhysicsShapeQueryParameters3D.new()
		var body := BoxShape3D.new()
		body.size = Vector3(0.7, 1.5, 0.4) # a standing fighter, hips in the middle
		room.shape = body
		room.collision_mask = ActiveRagdollFighter.WORLD
		var inward := Vector3.LEFT * signf(from.x - stage.global_position.x)
		for step in range(1, 1000):
			for way: Vector3 in [Vector3.UP, inward]:
				room.transform.origin = from + way * 0.1 * step
				if space.intersect_shape(room, 1).is_empty():
					return room.transform.origin
		return from

	static func _is_solid(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
		var probe := PhysicsPointQueryParameters3D.new()
		probe.position = at
		probe.collision_mask = ActiveRagdollFighter.WORLD
		return not space.intersect_point(probe, 1).is_empty()

	# A limb driven into a corner by the joint motors can stay inside a solid
	# after the solver has given up, or end up under a thin floor. Steer it back
	# out of the face it went through. Ordinary contacts resolve sooner.
	const LIMB_GRACE := 0.05 # s
	const LIMB_EXIT := 3.0 # m/s
	const LIMB_STEP := 1.0 # m in one tick. A longer step is a teleport.

	static func expel_limbs(fighter: ActiveRagdollFighter, dt: float) -> void:
		var free := not (is_instance_valid(fighter.held_by) or is_instance_valid(fighter.carrying) or is_instance_valid(fighter.grip))
		var space := fighter.get_world_3d().direct_space_state
		var hip := fighter.pelvis.global_position
		if free:
			_unhook(fighter, space, hip, dt)
		for part in fighter._parts:
			var p := part.global_position
			var outside: Vector3 = part.get_meta(&"_outside", p)
			var last: Vector3 = part.get_meta(&"_limb_prev", p)
			part.set_meta(&"_limb_prev", p)
			var embedded := _is_solid(space, p)
			if last.distance_to(p) > LIMB_STEP and not embedded:
				outside = p
				part.set_meta(&"_outside", p)
			var entry := {}
			if not outside.is_equal_approx(p):
				entry = _world_ray(space, outside, p)
			if embedded and entry.is_empty():
				entry = _world_ray(space, hip, p) # no clear point known: leave towards the hip
			# A limb the hip can see has only gone round an edge.
			if not embedded and (entry.is_empty() or _world_ray(space, hip, p).is_empty()):
				part.set_meta(&"_outside", p)
				part.set_meta(&"_inside_t", 0.0)
				continue
			if not free:
				continue # The grip owns the pose. Keep the last clear point.
			# An arm that trails a falling body into the side of a ledge came over the
			# top. Lifting it back up there would leave the body hanging from it.
			if embedded and not entry.is_empty() and entry.normal.y > 0.7 and hip.y < entry.position.y - RESCUE_DEPTH:
				var side := _world_ray(space, hip, p)
				if not side.is_empty() and absf(side.normal.x) > 0.7:
					entry = side
			var inside: float = part.get_meta(&"_inside_t", 0.0) + dt
			part.set_meta(&"_inside_t", inside)
			if inside >= LIMB_GRACE and not entry.is_empty():
				var normal: Vector3 = entry.normal
				if embedded and not outside.is_equal_approx(p) and not _leads_out(space, part, entry):
					normal = p.direction_to(outside) # Back the way it came.
				part.linear_velocity += normal * maxf(0.0, LIMB_EXIT - part.linear_velocity.dot(normal))
				fighter.set_meta(&"limb_exits", int(fighter.get_meta(&"limb_exits", 0)) + 1)

	# Where two solids meet, the face that a limb came through can lead into the other
	# one. Pushed that way, the limb stays in the seam.
	static func _leads_out(space: PhysicsDirectSpaceState3D, part: RigidBody3D, face: Dictionary) -> bool:
		var capsule := (part.get_child(0) as CollisionShape3D).shape as CapsuleShape3D
		var half := part.global_basis.y * (capsule.height * 0.5 - capsule.radius)
		var normal: Vector3 = face.normal
		var core := [part.global_position - half, part.global_position, part.global_position + half]
		var depth := 0.0
		for at: Vector3 in core:
			depth = maxf(depth, (face.position - at).dot(normal))
		return core.all(func(at: Vector3) -> bool: return not _is_solid(space, at + normal * (depth + 0.01)))

	# Only a grip holds a fighter up. With nothing under the hips he loses
	# HOOK_DROP in 0.32 s of free fall. One who has not hangs by a limb hooked over
	# a ledge. His weight pins that limb, so the whole body moves off the ledge
	# together until the limb slides free. Height is the measure because the push
	# makes him swing, and a swing has speed both ways.
	const HOOK_TIME := 0.4 # s
	const HOOK_DROP := 0.5 # m

	static func _unhook(fighter: ActiveRagdollFighter, space: PhysicsDirectSpaceState3D, hip: Vector3, dt: float) -> void:
		var hung: float = fighter.get_meta(&"_hook_time", 0.0) + dt
		var from: float = fighter.get_meta(&"_hook_y", hip.y)
		if fighter.grounded or hip.y > from or hip.y < from - HOOK_DROP \
				or not cast_support(space, hip, hip + Vector3.DOWN * 1.2, ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM).is_empty():
			hung = 0.0
			fighter.set_meta(&"_hook_y", hip.y)
		fighter.set_meta(&"_hook_time", hung)
		if hung < HOOK_TIME:
			return
		var off := Vector3.ZERO
		for limb in fighter._parts:
			if limb.global_position.y < hip.y + RESCUE_DEPTH:
				continue
			var side := _static_ray(space, hip, limb.global_position)
			if not side.is_empty() and absf(side.normal.x) > 0.7:
				off = Vector3(signf(side.normal.x), 0, 0)
				break
		if off == Vector3.ZERO:
			# A shoulder or arm capsule can rest on the lip of a ledge or static
			# arch (e.g. Lion Temple Arch on MOVING) while its centre stays just
			# outside the vertical face. Check a short side ray against a corner
			# that clears above at limb height so tall end walls are excluded.
			var top_y := hip.y
			for limb in fighter._parts:
				top_y = maxf(top_y, limb.global_position.y)
			if top_y >= hip.y + RESCUE_DEPTH:
				for lift: float in [0.0, 0.25]:
					var origin := hip + Vector3.UP * lift
					for dir: float in [-1.0, 1.0]:
						var side := _static_ray(space, origin, origin + Vector3(dir * 0.45, 0, 0))
						if side.is_empty() or absf(side.normal.x) <= 0.7:
							continue
						var above := Vector3(origin.x, top_y, origin.z)
						var over := Vector3(side.position.x - side.normal.x * 0.15, top_y, origin.z)
						if _static_ray(space, above, over).is_empty():
							off = Vector3(signf(side.normal.x), 0, 0)
							break
					if off != Vector3.ZERO:
						break
		if off != Vector3.ZERO:
			for part in fighter._parts:
				part.linear_velocity += off * maxf(0.0, LIMB_EXIT - part.linear_velocity.dot(off))

	static func _static_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, ActiveRagdollFighter.WORLD | MOVING))
		return hit if not hit.is_empty() and hit.collider is StaticBody3D else {}

	static func _world_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, ActiveRagdollFighter.WORLD))

	# Put the whole body back in its standing bind pose. The pose at the moment
	# of rescue can be stretched or folded, which would leave limbs in the floor.
	static func _stand_at(fighter: ActiveRagdollFighter, space: PhysicsDirectSpaceState3D, safe: Vector3) -> void:
		fighter._release_grip()
		if is_instance_valid(fighter.carrying):
			fighter._drop()
		var ground := cast_support(space, safe + Vector3.UP * 0.05,
			safe + Vector3.DOWN * ActiveRagdollFighter.FLOOR_REACH,
			ActiveRagdollFighter.WORLD | ActiveRagdollFighter.PLATFORM)
		var hip := safe
		if not ground.is_empty():
			hip.y = ground.position.y + fighter._rest[0].y + 0.02
		var prop := fighter.held_prop
		var gear: Array[Transform3D] = []
		var hand: RigidBody3D
		if is_instance_valid(prop):
			hand = prop._hand if is_instance_valid(prop._hand) else fighter.bodies.LowerArmR
			for part: RigidBody3D in prop._parts:
				gear.append(hand.global_transform.affine_inverse() * part.global_transform)
		# Arms keep their angle to the chest so held gear does not whip round.
		var chest := fighter.bodies.Torso.global_rotation.z
		var turns: Array[float] = []
		for part in fighter._parts:
			var arm := (part.name as String).contains("Arm")
			turns.append(part.global_rotation.z - chest if arm else 0.0)
		for i in fighter._parts.size():
			var at := Transform3D(Basis(Vector3.BACK, turns[i]), hip)
			if i > 0:
				var parent := fighter._parents[i]
				var joint := fighter._parts[parent].global_transform * (fighter._anchors[i] - fighter._rest[parent])
				at.origin = joint + at.basis * (fighter._rest[i] - fighter._anchors[i])
			_place(fighter._parts[i], at)
			fighter._parts[i].set_meta(&"_outside", at.origin)
			fighter._parts[i].set_meta(&"_limb_prev", at.origin)
			fighter._parts[i].set_meta(&"_inside_t", 0.0)
			fighter._parts[i].set_meta(&"_side_deck", 0)
		for i in gear.size():
			_place(prop._parts[i], hand.global_transform * gear[i])
		fighter.set_meta(&"floor_rescues", int(fighter.get_meta(&"floor_rescues", 0)) + 1)
		_forget_path(fighter)

	# The body did not travel here, so no crossing or timer carries over.
	static func _forget_path(fighter: ActiveRagdollFighter) -> void:
		var hip := fighter.pelvis.global_position
		fighter._prev_pelvis_y = hip.y
		fighter.set_meta(&"_floor_prev", hip)
		fighter.set_meta(&"_floor_crossed", false)
		fighter.set_meta(&"_deck_prev", hip)
		fighter.set_meta(&"_deck_face", -INF)
		fighter.set_meta(&"_buried_time", 0.0)
		fighter.set_meta(&"_sag_time", 0.0)

	# Move a body in the pose it has. Whatever it holds comes along, or the joint
	# between them would jerk.
	static func _shift(fighter: ActiveRagdollFighter, by: Vector3) -> void:
		if is_instance_valid(fighter.grip):
			fighter._release_grip()
		var way := by.normalized()
		var moved: Array = fighter._parts.duplicate()
		if is_instance_valid(fighter.held_prop):
			moved.append_array(fighter.held_prop._parts)
		if is_instance_valid(fighter.carrying):
			moved.append_array(fighter.carrying._parts)
		for part: RigidBody3D in moved:
			part.global_position += by
			part.linear_velocity -= way * minf(part.linear_velocity.dot(way), 0.0)
			part.reset_physics_interpolation()
			part.set_meta(&"_outside", part.global_position)
		_forget_path(fighter)

	static func _place(part: RigidBody3D, at: Transform3D) -> void:
		part.global_transform = at
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO
		part.reset_physics_interpolation()

	# The stage plays on behind the result, where the match has stopped all bodies
	# but the winner's. A stopped body is not in the physics space.
	static func is_live(stage: Node3D, actor: Node3D) -> bool:
		return actor.get_world_3d() == stage.get_world_3d() and actor.can_process()

	# Loose equipment gets the same guarantee. The centre of a prop, a chained
	# part or a dodgeball can only sink into a solid by tunnelling, so return it
	# to the face it went through. A deck it was told to drop through stays open.
	static func contain_props(stage: Node3D) -> void:
		for prop: WeaponProp in stage.get_tree().get_nodes_in_group(WeaponProp.GROUP):
			if is_live(stage, prop):
				_contain(stage, prop, prop._parts, is_instance_valid(prop.holder) or prop.freeze)
		for ball: RigidBody3D in stage.get_tree().get_nodes_in_group(&"contained"):
			if is_live(stage, ball):
				_contain(stage, ball, [ball], ball.freeze)

	# A fighter that stands on a staff presses the 4 cm shaft a few millimetres
	# past its centre into the floor. The solver holds it there against the load.
	# Lifting it out would drop the fighter on it again, over and over.
	# With nothing on it a prop has no reason to stay there, so it is freed.
	const SQUEEZE := 0.05 # m
	const SUNK_TIME := 0.1 # s

	static func _is_pressed(space: PhysicsDirectSpaceState3D, part: RigidBody3D, own: Array[RID]) -> bool:
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = WeaponProp.FIGHTER | WeaponProp.PROP | WeaponProp.PICKUP
		query.exclude = own
		query.margin = 0.02
		for child in part.get_children():
			if child is CollisionShape3D and not child.disabled:
				query.shape = child.shape
				query.transform = child.global_transform
				if not space.intersect_shape(query, 1).is_empty():
					return true
		return false

	static func _contain(stage: Node3D, root: RigidBody3D, parts: Array, guided: bool) -> void:
		var space := root.get_world_3d().direct_space_state
		for part: RigidBody3D in parts:
			var p := part.global_position
			var prev: Vector3 = part.get_meta(&"_solid_prev", p)
			# The last place in open air. It waits while the part is squeezed, so
			# one that sinks slowly is measured from the face, not from last tick.
			var clear: Vector3 = part.get_meta(&"_solid_clear", Vector3.INF)
			part.set_meta(&"_solid_prev", p)
			if guided or not clear.is_finite() or p.distance_to(prev) > 2.0:
				if not _is_solid(space, p):
					part.set_meta(&"_solid_clear", p)
				elif not guided and not clear.is_finite():
					# It appeared inside, or a hand let go of it there.
					var now := Engine.get_physics_frames()
					if now >= int(root.get_meta(&"_unwedge_next", 0)) \
							and not _unwedge(root, parts, Vector3.LEFT * signf(p.x - stage.global_position.x), []):
						root.set_meta(&"_unwedge_next", now + Engine.physics_ticks_per_second / 4)
				continue
			if p.is_equal_approx(clear):
				continue
			var ray := PhysicsRayQueryParameters3D.create(clear, p, WeaponProp.WORLD)
			ray.hit_back_faces = false # one-way decks stay open from below
			var open: Array[RID] = []
			for body: RigidBody3D in [root, part]:
				open.append_array(body.get_meta(&"_open_decks", []))
			ray.exclude = open
			var hit := space.intersect_ray(ray)
			var normal: Vector3 = hit.get("normal", Vector3.UP)
			var depth: float = (hit.position - p).dot(normal) if hit else 0.0
			var back: Vector3 = hit.get("position", p) + normal * 0.08
			if hit and not clear.is_equal_approx(prev):
				# Squeezed or held for a while and moved along since. The line from
				# there cuts across, so look for the face right above it now. With
				# none, it is past the end and has left the solid.
				ray.from = p + normal * (maxf(depth, 0.0) + 0.3)
				var near := space.intersect_ray(ray)
				if near:
					normal = near.normal
					depth = (near.position - p).dot(normal)
				elif not _is_solid(space, p):
					hit = {}
				back = p + normal * (depth + 0.08)
			if hit and depth <= SQUEEZE:
				var own: Array[RID] = []
				for link: RigidBody3D in parts:
					own.append(link.get_rid())
				var sunk := 0
				if _is_solid(space, p) and not _is_pressed(space, part, own):
					sunk = int(part.get_meta(&"_sunk", 0)) + 1
				part.set_meta(&"_sunk", sunk)
				if sunk > 0 and sunk % roundi(SUNK_TIME * Engine.physics_ticks_per_second) == 0 and _unwedge(root, parts, normal, open):
					part.set_meta(&"_sunk", 0)
					root.set_meta(&"solid_returns", int(root.get_meta(&"solid_returns", 0)) + 1)
					return
				continue
			part.set_meta(&"_sunk", 0)
			if hit.is_empty():
				part.set_meta(&"_solid_clear", p)
				continue
			# The root brings its chain along. A chained part returns alone.
			for moved: RigidBody3D in (parts if part == root else [part]):
				moved.global_position += back - p
				moved.linear_velocity -= normal * minf(moved.linear_velocity.dot(normal), 0.0)
				moved.angular_velocity *= 0.5
			part.set_meta(&"_solid_prev", back)
			part.set_meta(&"_solid_clear", back)
			root.set_meta(&"solid_returns", int(root.get_meta(&"solid_returns", 0)) + 1)
			# A long prop can come to rest with its ends still in the rock. The
			# solver then drives the centre back in, over and over. Free it whole.
			var tick := Engine.get_physics_frames()
			var since := tick - int(root.get_meta(&"_return_tick", -1000))
			if since == 0:
				continue # several links of one chain count once a tick
			var streak: int = int(root.get_meta(&"_return_streak", 0)) + 1 if since < Engine.physics_ticks_per_second / 2 else 1
			root.set_meta(&"_return_tick", tick)
			root.set_meta(&"_return_streak", streak % 3)
			if streak >= 3 and _unwedge(root, parts, normal, open):
				return

	# Move a wedged prop to the nearest pose in which all of it is clear.
	static func _unwedge(root: RigidBody3D, parts: Array, normal: Vector3, open: Array[RID]) -> bool:
		var space := root.get_world_3d().direct_space_state
		var home := root.global_transform.affine_inverse()
		var shapes: Array[CollisionShape3D] = []
		for part: RigidBody3D in parts:
			for child in part.get_children():
				if child is CollisionShape3D and not child.disabled:
					shapes.append(child)
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = WeaponProp.WORLD
		query.exclude = open
		var from := root.global_position
		for step in 80: # an end wall is up to 6.8 m deep
			for way: Vector3 in [normal, Vector3.UP]:
				var to := from + way * 0.1 * step
				var path := PhysicsRayQueryParameters3D.create(from, to, WeaponProp.WORLD)
				path.exclude = open
				if step > 0 and not space.intersect_ray(path).is_empty():
					continue
				for angle in [root.global_rotation.z, 0.0, PI / 2, PI / 4, -PI / 4]:
					var at := Transform3D(Basis(Vector3.BACK, angle - root.global_rotation.z) * root.global_basis, to)
					var clear := true
					for shape in shapes:
						query.shape = shape.shape
						query.transform = at * home * shape.global_transform
						clear = clear and space.intersect_shape(query, 1).is_empty()
					if not clear:
						continue
					var targets := parts.map(func(part: RigidBody3D) -> Transform3D: return at * home * part.global_transform)
					for i in parts.size():
						_place(parts[i], targets[i])
						parts[i].set_meta(&"_solid_prev", targets[i].origin)
						parts[i].set_meta(&"_solid_clear", targets[i].origin)
					return true
		return false

	# End walls keep their surveyed inner face. Outward depth and height are
	# collision safety only, so nothing can pass through, over or stand on them.
	const WALL_DEPTH := 4.0
	const WALL_TOP := 60.0
	const WALL_SKIRT := 4.0

	static func seal_walls(walls: StaticBody3D) -> void:
		for shape: CollisionShape3D in walls.get_children():
			if shape.name != &"Left" and shape.name != &"Right":
				continue
			var side := signf(shape.position.x)
			var old := shape.shape as BoxShape3D
			var inner := absf(shape.position.x) - old.size.x * 0.5
			var bottom := shape.position.y - old.size.y * 0.5 - WALL_SKIRT
			var box := BoxShape3D.new()
			box.size = Vector3(WALL_DEPTH, WALL_TOP - bottom, old.size.z)
			shape.shape = box
			shape.position = Vector3(side * (inner + WALL_DEPTH * 0.5), (WALL_TOP + bottom) * 0.5, shape.position.z)

	static func update_actors(stage: Node3D, moving := false) -> void:
		contain_props(stage)
		if moving:
			for prop: WeaponProp in stage.get_tree().get_nodes_in_group(WeaponProp.GROUP):
				if prop.get_world_3d() == stage.get_world_3d() and (prop.collision_mask & MOVING) == 0:
					prop.collision_mask |= MOVING
		var dt := stage.get_physics_process_delta_time()
		for fighter: ActiveRagdollFighter in stage.get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
			if not is_live(stage, fighter) or guard_body(stage, fighter, dt):
				continue
			if fighter.health > 0 and stage.is_out_of_bounds(fighter.pelvis.global_position):
				fighter.receive_hit(fighter, fighter.health, fighter.pelvis.linear_velocity, false)
				continue
			sync_one_way_support(stage, fighter, moving, false, dt)

	# A one-way deck is solid from above unless the fighter asks to drop. A hip
	# that still gets through at extreme speed is lifted back with its body.
	const DECK_DIP := 0.15 # m. Shallower is a hard landing.
	const DECK_SPEED := 6.0 # m/s. Slower falls belong to the ordinary support.

	static func catch_through_deck(fighter: ActiveRagdollFighter) -> void:
		var p := fighter.pelvis.global_position
		var prev: Vector3 = fighter.get_meta(&"_deck_prev", p)
		fighter.set_meta(&"_deck_prev", p)
		var open := fighter._drop_time > 0.0 or is_instance_valid(fighter.grip) or is_instance_valid(fighter.held_by)
		if open or prev.distance_to(p) > 2.0:
			fighter.set_meta(&"_deck_face", -INF)
			return
		var face: float = fighter.get_meta(&"_deck_face", -INF)
		var space := fighter.get_world_3d().direct_space_state
		var inner := false # crossed on this tick, clear of the deck's ends
		if prev.y - p.y > DECK_SPEED * fighter.get_physics_process_delta_time():
			var hit := cast_support(space, prev, p, ActiveRagdollFighter.PLATFORM)
			if not hit.is_empty() and not fighter.pelvis.get_collision_exceptions().has(hit.collider):
				face = maxf(face, hit.position.y)
				inner = true
				for side in [-0.35, 0.35]:
					var at: Vector3 = hit.position + Vector3(side, 0.4, 0)
					inner = inner and not cast_support(space, at, at + Vector3.DOWN * 0.8, ActiveRagdollFighter.PLATFORM).is_empty()
		if p.y >= face:
			face = -INF
		elif p.y < face - DECK_DIP:
			# One that slid along the top, or clipped the end, and is now past it
			# has slipped off: let it fall. There must be deck to both sides of the
			# hip, because one support probe alone reaches 2.5 cm past the end.
			var over := true
			for side in [-0.03, 0.03]:
				var at := Vector3(p.x + side, p.y, p.z)
				over = over and not cast_support(space, Vector3(at.x, face + 0.3, at.z), at, ActiveRagdollFighter.PLATFORM).is_empty()
			if inner or over:
				_shift(fighter, Vector3.UP * (face + DECK_DIP - p.y))
				fighter.set_meta(&"deck_catches", int(fighter.get_meta(&"deck_catches", 0)) + 1)
			face = -INF
		fighter.set_meta(&"_deck_face", face)

	# Run after the fighter's standing probe. Sweeps from the previous pelvis
	# height with twin seam-safe rays and enables the deck's solid downward
	# slab on every limb when landing, standing, recovering, or stacked.
	static func sync_one_way_support(stage: Node3D, fighter: ActiveRagdollFighter, moving: bool, allow_lift: bool, dt: float) -> void:
		catch_through_deck(fighter)
		var hip := fighter.pelvis
		var p := hip.global_position
		var decks: Array = stage.get_meta(&"_one_way_decks", [])
		var prev_y: float = p.y if is_inf(fighter._prev_pelvis_y) else fighter._prev_pelvis_y
		var recovering := fighter.knocked_down or fighter._rise_time > 0.0
		var pending_vy: float = fighter._impulse_vy if fighter._impulse_tick == Engine.get_physics_frames() else 0.0
		var eff_vy: float = hip.linear_velocity.y + pending_vy
		var rising_fast := eff_vy > 0.5
		var active_deck: StaticBody3D = null
		var catch_deck := false
		var sag: float = fighter.get_meta(&"_sag_time", 0.0)
		if fighter._drop_time <= 0 and not is_instance_valid(fighter.grip):
			var space := fighter.get_world_3d().direct_space_state
			var start := Vector3(p.x, maxf(p.y, prev_y) + 0.12, p.z)
			var hit := cast_support(space, start, Vector3(p.x, p.y - 1.65, p.z), ActiveRagdollFighter.PLATFORM)
			if not hit.is_empty() and hit.collider is StaticBody3D and hit.collider.get_parent() == stage:
				var deck := hit.collider as StaticBody3D
				var gap: float = p.y - hit.position.y
				var prev_gap: float = prev_y - hit.position.y
				var retained: bool = (fighter._solid_deck == deck) or fighter.pelvis.get_collision_mask_value(ActiveRagdollFighter.PLATFORM)
				var jumping_off := fighter._jumping and rising_fast
				var past_end: bool = not retained and not recovering and not fighter._over_deck(deck, start, p.y - 1.65)
				# Never turn on a one-way deck or its downward SolidSlab while a
				# non-retained fighter is still rising through it from below.
				if not jumping_off and not past_end and not (not retained and rising_fast):
					if retained and gap < 0.93:
						catch_deck = true
						active_deck = deck
					elif prev_gap >= 0.0 and (recovering or gap >= 0.71 or (eff_vy < -1.0 and prev_gap >= 0.0)):
						catch_deck = true
						active_deck = deck
					elif recovering and gap >= 0.0:
						catch_deck = true
						active_deck = deck
				if catch_deck:
					fighter._deck_grace_t = 0.04
					# The limbs can lie on the boards with the hips sagging through them.
					# That is neither standing nor falling, so raise the hips to the top.
					if recovering and gap < 0.0:
						sag += dt
						if sag > SAG_TIME:
							hip.linear_velocity.y = maxf(hip.linear_velocity.y, SAG_RISE)
					else:
						sag = 0.0
					if allow_lift and retained and gap < 0.71 and (not fighter.knocked_down or fighter._down_time <= 0):
						var lift := clampf(20 + (0.795 - gap) * 180 - fighter._velocity().y * 20, 0, 90)
						fighter._push(Vector3.UP * lift * dt)
			elif fighter._deck_grace_t > 0.0 and fighter._solid_deck != null and not (fighter._jumping and rising_fast):
				fighter._deck_grace_t = maxf(0.0, fighter._deck_grace_t - dt)
				catch_deck = true
				active_deck = fighter._solid_deck
		else:
			fighter._deck_grace_t = 0.0
		fighter.set_meta(&"_sag_time", sag if catch_deck else 0.0)
		var changed: bool = catch_deck and fighter._solid_deck != active_deck
		fighter.set_solid_deck(active_deck if catch_deck else null, decks)
		if catch_deck:
			for part in fighter._parts:
				part.set_meta(&"_side_deck", 0) # set_solid_deck owns the slabs again
		var tumbling: bool = recovering and fighter._drop_time <= 0 and not (is_instance_valid(fighter.grip)
				or is_instance_valid(fighter.held_by))
		var sides := side_decks(fighter, decks) if tumbling and not catch_deck else {}
		for part: RigidBody3D in fighter.bodies.values():
			var mask := part.collision_mask
			if moving:
				mask |= MOVING
			if catch_deck:
				mask |= ActiveRagdollFighter.PLATFORM
				# The slab would lock in a limb that still hangs through the deck,
				# and the next launch would tear it off. It joins once it is above.
				# What was clear of the last deck may hang under this one.
				if changed:
					mask &= ~ActiveRagdollFighter.ONE_WAY_SOLID
				if mask & ActiveRagdollFighter.ONE_WAY_SOLID == 0 and not hangs_under(part, active_deck, p.y):
					mask |= ActiveRagdollFighter.ONE_WAY_SOLID
			elif sides.has(part):
				mask |= ActiveRagdollFighter.PLATFORM | ActiveRagdollFighter.ONE_WAY_SOLID
			else:
				mask &= ~ActiveRagdollFighter.ONE_WAY_SOLID
				if part != fighter.bodies.ShinL and part != fighter.bodies.ShinR:
					mask &= ~ActiveRagdollFighter.PLATFORM
				elif fighter._drop_time > 0 or is_instance_valid(fighter.grip) or not fighter._on_deck:
					mask &= ~ActiveRagdollFighter.PLATFORM
			if part.collision_mask != mask:
				part.collision_mask = mask
		fighter._prev_pelvis_y = p.y

	# The hips of a tumbling fighter can pass beside a deck while a limb comes
	# down on its top. The boards hold that limb by itself, and their end stops the
	# rest of the body from swinging in underneath, so it slides off as a whole.
	const SIDE_REACH := 1.65 # m below the limb
	const SIDE_STRETCH := 0.06 # m. A joint pulled further apart frees the limbs.
	const SAG_TIME := 0.4 # s. Hips sagging through the boards for longer are raised.
	const SAG_RISE := 1.5 # m/s

	static func side_decks(fighter: ActiveRagdollFighter, decks: Array) -> Dictionary:
		var out := {}
		var first: StaticBody3D = null
		var stretched := joint_gap(fighter) > SIDE_STRETCH
		var space := fighter.get_world_3d().direct_space_state
		for part in fighter._parts:
			var at := part.global_position
			var held: int = part.get_meta(&"_side_deck", 0) # instance id: decks can break
			# A hard landing can press the centre of a held limb just under the face.
			var dip := 0.12 if held != 0 else 0.0
			var hit := cast_support(space, at + Vector3.UP * dip, at + Vector3.DOWN * SIDE_REACH, ActiveRagdollFighter.PLATFORM)
			var deck := hit.get("collider") as StaticBody3D
			if deck == null or not decks.has(deck):
				continue
			if (stretched or deck.get_instance_id() != held) and hangs_under(fighter.pelvis, deck, at.y):
				continue
			out[part] = deck
			if first == null:
				first = deck
		if first != null:
			for part in fighter._parts:
				if not out.has(part) and not hangs_under(part, first, fighter.pelvis.global_position.y):
					out[part] = first
		for part in fighter._parts:
			_open_only(part, out.get(part), decks)
		return out

	# Only this deck's slab is solid for the limb. The others stay open from below.
	static func _open_only(part: RigidBody3D, deck: StaticBody3D, decks: Array) -> void:
		var id := deck.get_instance_id() if deck != null else 0
		if id == int(part.get_meta(&"_side_deck", 0)):
			return
		part.set_meta(&"_side_deck", id)
		if deck == null:
			return
		for other: Variant in decks:
			var slab := (other as Node).get_node_or_null("SolidSlab") as PhysicsBody3D if is_instance_valid(other) else null
			if slab == null:
				continue
			if other == deck:
				part.remove_collision_exception_with(slab)
			else:
				part.add_collision_exception_with(slab)

	# The widest gap between the two halves of any joint.
	static func joint_gap(fighter: ActiveRagdollFighter) -> float:
		var widest := 0.0
		for i in range(1, fighter._parts.size()):
			var parent := fighter._parents[i]
			var a := fighter._parts[parent].global_transform * (fighter._anchors[i] - fighter._rest[parent])
			var b := fighter._parts[i].global_transform * (fighter._anchors[i] - fighter._rest[i])
			widest = maxf(widest, a.distance_to(b))
		return widest

	static func hangs_under(part: RigidBody3D, deck: StaticBody3D, hip_y: float) -> bool:
		# The hips can be below the boards too, and a slope can stand higher at the
		# limb. Start well above both and look past any other deck on the way.
		var at := part.global_position
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, maxf(at.y, hip_y) + 1.5, at.z), at,
				ActiveRagdollFighter.PLATFORM)
		var others: Array[RID] = []
		for offset in [Vector3.ZERO, Vector3(0.025, 0, 0.001)]: # a ray can slip through a mesh seam
			ray.from += offset
			ray.to += offset
			for i in 4:
				ray.exclude = others
				var hit := part.get_world_3d().direct_space_state.intersect_ray(ray)
				if hit.is_empty():
					break
				if hit.collider == deck:
					return true
				others.append(hit.rid)
		return false

	# Each limb enters separately. Resolve one blow per actor, allowing Jolt to
	# supply any part of the outgoing speed already transferred by the solid.
	var cooldown := {}

	func tick(dt: float) -> void:
		for id in cooldown.keys():
			cooldown[id] -= dt
			if cooldown[id] <= 0:
				cooldown.erase(id)

	func strike(body: RigidBody3D, surface_velocity: Vector3, gain: float, damage: int) -> void:
		var fighter := body.get_parent() as ActiveRagdollFighter
		var id := fighter.get_instance_id() if fighter else body.get_instance_id()
		if cooldown.has(id) or body.freeze or surface_velocity.length() < 1.0:
			return
		var velocity := fighter._velocity() if fighter else body.linear_velocity
		var direction := surface_velocity.normalized()
		var speed := surface_velocity.length() * gain - velocity.dot(direction)
		if speed <= 0.0:
			return
		cooldown[id] = 0.45
		if fighter:
			if fighter.health > 0:
				# receive_hit requires a valid source even for unblockable hits.
				fighter.receive_hit(fighter, damage, velocity + direction * speed, false)
		else:
			body.apply_central_impulse(direction * speed * body.mass)


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and not Engine.is_editor_hint():
		focus_lane(camera)


# The bank blur softens the ground in front of the lane. When the camera rises
# with a jump the lane drops to the bottom of the frame, keeping the fighter
# there sharp. Start the blur just below the lane.
func focus_lane(camera: Camera3D) -> void:
	var bank := camera.unproject_position(global_position + Vector3.UP * .18)
	var height := get_viewport().get_visible_rect().size.y
	$Lens/Diffusion.material.set_shader_parameter("bank_start", clampf(bank.y / height - .025, .718, 1.0))


func _physics_process(_dt: float) -> void:
	if not Engine.is_editor_hint():
		Contacts.update_actors(self)


func set_drop_through(fighter: PhysicsBody3D, deck: StaticBody3D, dropping: bool) -> void:
	if deck != $LowerDeck and deck != $UpperDeck:
		return
	Contacts.drop_through(fighter, deck, dropping)
