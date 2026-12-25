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

# research/spec/frames/glade/02-basin-survey.jpg (console): the drum of the left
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

	# FT-4: a pelvis that passes through the top face of a solid WORLD floor has
	# tunnelled. Put the fighter back at once, before any KO plane (the stage's
	# or the mode's) can score it. Entering the space under a floor from the
	# side is a legal fall and never sets the crossing flag.
	const RESCUE_DEPTH := 0.35

	static func rescue_tunnelled(fighter: ActiveRagdollFighter) -> bool:
		var p := fighter.pelvis.global_position
		var prev: Vector3 = fighter.get_meta(&"_floor_prev", p)
		fighter.set_meta(&"_floor_prev", p)
		var space := fighter.get_world_3d().direct_space_state
		var crossed: bool = fighter.get_meta(&"_floor_crossed", false)
		if not crossed and p.y < prev.y:
			crossed = not cast_support(space, prev, p, ActiveRagdollFighter.WORLD).is_empty()
		if not crossed:
			return false
		var hit := cast_support(space, p + Vector3.UP * 12.0, p, ActiveRagdollFighter.WORLD)
		fighter.set_meta(&"_floor_crossed", not hit.is_empty())
		if hit.is_empty() or p.y > hit.position.y - RESCUE_DEPTH or not fighter._last_safe_pos.is_finite():
			return false
		var shift := fighter._last_safe_pos - p
		print("[FALL_RESCUE] fighter=%s from=%s to=%s" % [fighter.name, p, fighter._last_safe_pos])
		for part: RigidBody3D in fighter.bodies.values():
			part.global_position += shift
			part.linear_velocity = Vector3.ZERO
			part.angular_velocity = Vector3.ZERO
			part.reset_physics_interpolation()
		fighter._prev_pelvis_y = fighter._last_safe_pos.y
		fighter.set_meta(&"_floor_prev", fighter._last_safe_pos)
		fighter.set_meta(&"_floor_crossed", false)
		return true

	static func update_actors(stage: Node3D, moving := false) -> void:
		if moving:
			for prop: WeaponProp in stage.get_tree().get_nodes_in_group(WeaponProp.GROUP):
				if prop.get_world_3d() == stage.get_world_3d() and (prop.collision_mask & MOVING) == 0:
					prop.collision_mask |= MOVING
		var dt := stage.get_physics_process_delta_time()
		for fighter: ActiveRagdollFighter in stage.get_tree().get_nodes_in_group(ActiveRagdollFighter.GROUP):
			if fighter.get_world_3d() != stage.get_world_3d() or fighter.health <= 0:
				continue
			if rescue_tunnelled(fighter):
				continue
			if stage.is_out_of_bounds(fighter.pelvis.global_position):
				fighter.receive_hit(fighter, fighter.health, fighter.pelvis.linear_velocity, false)
				continue
			sync_one_way_support(stage, fighter, moving, false, dt)

	# Run after the fighter's standing probe. Sweeps from the previous pelvis
	# height with twin seam-safe rays and enables the deck's solid downward
	# slab on every limb when landing, standing, recovering, or stacked.
	static func sync_one_way_support(stage: Node3D, fighter: ActiveRagdollFighter, moving: bool, allow_lift: bool, dt: float) -> void:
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
# with a jump the lane drops to the bottom of the frame, and console keeps the fighter
# there sharp (qDTqTf1FLE8 2753-2767). Start the blur just below the lane.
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
