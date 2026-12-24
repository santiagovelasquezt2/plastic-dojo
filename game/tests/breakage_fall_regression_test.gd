extends SceneTree
## Regression suite for:
## - Breakage debris tuning + dust/texture alpha gradient ordering
## - ST-1 Glade Basin LowerDeck shader invariance (no camera-height stretch)
## - FT-1/FT-2 solid downward slabs, Link._project world guard, seam & crush catches
## - FT-4 out-of-bounds floor-footprint rescue vs legitimate ring-out KO
const H := 1.70
const FIGHTER := preload("res://scenes/combat/ragdoll_fighter.tscn")
const DEBRIS := preload("res://scripts/props/prop_debris.gd")
const GLADE_STAGE := preload("res://scripts/stages/glade_stage.gd")
const ALL_STAGES := ["glade", "staring_forest", "windmill", "whale_restaurant",
	"lion_temple", "ninja_hideout", "village", "city_park"]

var hz := 60
var assertions := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		printerr("[BREAKAGE_FALL] FAIL %d Hz %s" % [hz, msg])


func _ticks(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	hz = roundi(1.0 / root.get_process_delta_time())
	if hz not in [60, 120]:
		hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	await physics_frame
	_check_breakage_debris()
	await _check_glade_st1()
	await _check_stage_slabs()
	await _check_floor_project_guard()
	await _check_deck_slam_seam_crush()
	await _check_deck_upward_passthrough()
	await _check_deck_drop_through()
	await _check_oob_rescue_vs_ringout()
	print("[BREAKAGE_FALL] %s %d Hz assertions=%d failures=%d" %
		["PASS" if failures == 0 else "FAIL", hz, assertions, failures])
	quit(0 if failures == 0 else 1)


func _check_breakage_debris() -> void:
	var tex: GradientTexture2D = DEBRIS._dust_texture()
	_check(tex != null and tex.gradient != null, "dust texture gradient exists")
	_check(tex.gradient.get_color(0).a >= 0.99, "dust texture center opaque")
	_check(tex.gradient.sample(1.0).a <= 0.001, "dust texture edge transparent (no white box)")
	_check(DEBRIS.LIFETIME >= 1.85 and DEBRIS.LIFETIME <= 2.2, "debris lifetime ~2.0s")
	_check(DEBRIS.CERAMIC_BOUNCE >= 0.40 and DEBRIS.CERAMIC_BOUNCE <= 0.60, "ceramic bounce in range")
	_check(DEBRIS.WOOD_BOUNCE >= 0.35 and DEBRIS.WOOD_BOUNCE <= 0.45, "wood bounce matches prototype")
	var prop: WeaponProp = preload("res://scenes/props/clay_pot.tscn").instantiate()
	var burst := DEBRIS.new()
	root.add_child(burst)
	burst.scatter(prop.fragments, Transform3D(Basis.IDENTITY, Vector3.UP), Vector3.RIGHT * 12, false)
	var shards := 0
	var dust_ok := false
	for child in burst.get_children():
		if child is RigidBody3D:
			shards += 1
			_check(is_equal_approx(child.gravity_scale, 1.0), "ceramic shard gravity_scale=1.0")
			_check(child.continuous_cd, "ceramic shard CCD on")
			_check(child.linear_damp <= 0.1 and child.angular_damp <= 0.3, "ceramic shard light damping")
		elif child is CPUParticles3D and child.color_ramp != null:
			dust_ok = child.color_ramp.sample(1.0).a <= 0.001
	_check(shards == 6, "clay pot produces 6 curved shards")
	_check(dust_ok, "dust color_ramp fades cleanly to 0 alpha")
	burst.free()
	prop.free()


func _check_glade_st1() -> void:
	_check(not GLADE_STAGE.SURFACE.contains("eye_height"), "ST-1 no eye_height vertex shift")
	_check(not GLADE_STAGE.SURFACE.contains("CAMERA_POSITION_WORLD"), "ST-1 no camera-driven shader")
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var timber := stage.get_node("Scenery/timber") as MeshInstance3D
	var arrays := timber.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lo := INF
	var hi := -INF
	for i in verts.size():
		if cols[i].a < 0.999 and verts[i].y > 1.3 and verts[i].y < 1.85:
			lo = minf(lo, verts[i].x)
			hi = maxf(hi, verts[i].x)
	_check(absf(lo - GLADE_STAGE.LOWER[0].x) < 0.08, "ST-1 LowerDeck left matches collider (%.3f)" % lo)
	_check(absf(hi - GLADE_STAGE.LOWER[2].x) < 0.12, "ST-1 LowerDeck right matches collider (%.3f)" % hi)
	stage.free()
	await physics_frame


func _check_stage_slabs() -> void:
	for label in ALL_STAGES:
		var stage: Node3D = load("res://scenes/stages/%s.tscn" % label).instantiate()
		stage.scale = Vector3.ONE * H
		root.add_child(stage)
		await _ticks(2)
		var deck_count := 0
		for child in stage.get_children():
			if child is StaticBody3D and child.is_in_group(&"one_way_platform"):
				deck_count += 1
				var top := child.get_child(0) as CollisionShape3D
				_check(top != null and top.shape is ConcavePolygonShape3D and not top.shape.backface_collision,
					"%s/%s child 0 upward concave" % [label, child.name])
				var slab := child.get_node_or_null("SolidSlab") as StaticBody3D
				_check(slab != null and slab.collision_layer == ActiveRagdollFighter.ONE_WAY_SOLID and slab.get_child_count() > 0,
					"%s/%s has SolidSlab on ONE_WAY_SOLID" % [label, child.name])
		_check(deck_count > 0 or label == "village", "%s decks audited" % label)
		stage.free()
		await physics_frame


func _check_floor_project_guard() -> void:
	var stage: Node3D = preload("res://scenes/stages/city_park.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var fighter: ActiveRagdollFighter = FIGHTER.instantiate()
	fighter.position = Vector3(4.04, 1.15, 0)
	root.add_child(fighter)
	fighter.knocked_down = true
	fighter._down_time = 1.0
	fighter.grounded = false
	for limb: RigidBody3D in fighter.bodies.values():
		limb.linear_velocity = Vector3.DOWN * 15.0
	var worst := 0.0
	for _t in roundi(0.6 * hz):
		await physics_frame
		for limb: RigidBody3D in fighter.bodies.values():
			worst = minf(worst, limb.global_position.y)
	_check(worst > -0.05, "city_park Floor slam worst limb y=%.3f" % worst)
	fighter.free()
	stage.free()
	await physics_frame


func _check_deck_slam_seam_crush() -> void:
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var deck_y := 1.52 * H
	for cfg in [[25.0, -26.0, false], [30.0, 14.0, true], [15.0, 0.0, true]]:
		var f: ActiveRagdollFighter = FIGHTER.instantiate()
		f.position = Vector3(-1.465 * H, deck_y + 1.15, 0)
		root.add_child(f)
		f.knocked_down = cfg[2]
		f._down_time = 1.0 if cfg[2] else 0.0
		f.grounded = false
		var com := f.pelvis.global_position
		for limb: RigidBody3D in f.bodies.values():
			limb.angular_velocity = Vector3.BACK * cfg[1]
			limb.linear_velocity = Vector3.DOWN * cfg[0] + (Vector3.BACK * cfg[1]).cross(limb.global_position - com)
		var streak := 0
		var max_streak := 0
		var worst := 99.0
		for _t in roundi(0.6 * hz):
			await physics_frame
			var below := false
			for limb: RigidBody3D in f.bodies.values():
				var lx := limb.global_position.x
				if lx > -2.30 * H and lx < -0.60 * H:
					var q := PhysicsRayQueryParameters3D.create(Vector3(lx, deck_y + 2.0, 0), Vector3(lx, deck_y - 2.0, 0), 2)
					q.hit_back_faces = false
					var hit := root.world_3d.direct_space_state.intersect_ray(q)
					if hit.is_empty():
						continue
					var dy: float = limb.global_position.y - hit.position.y
					worst = minf(worst, dy)
					if dy < -0.06:
						below = true
			streak = streak + 1 if below else 0
			max_streak = maxi(max_streak, streak)
		_check(max_streak <= 2, "Glade LowerDeck seam v=%d w=%d down=%s streak=%d worst=%.3f" %
			[cfg[0], cfg[1], cfg[2], max_streak, worst])
		f.free()
		await physics_frame
	# 2-fighter crush on LowerDeck
	var f1: ActiveRagdollFighter = FIGHTER.instantiate()
	f1.position = Vector3(-1.465 * H, deck_y + 0.85, 0)
	root.add_child(f1)
	f1.knocked_down = true
	f1._down_time = 1.0
	await _ticks(roundi(0.2 * hz))
	var f2: ActiveRagdollFighter = FIGHTER.instantiate()
	f2.position = Vector3(-1.465 * H, deck_y + 2.2, 0)
	root.add_child(f2)
	f2.knocked_down = true
	f2._down_time = 1.0
	for limb: RigidBody3D in f2.bodies.values():
		limb.linear_velocity = Vector3.DOWN * 20.0
	var worst1 := 99.0
	for _t in roundi(0.5 * hz):
		await physics_frame
		for limb: RigidBody3D in f1.bodies.values():
			var lx := limb.global_position.x
			var q := PhysicsRayQueryParameters3D.create(Vector3(lx, deck_y + 2.0, 0), Vector3(lx, deck_y - 2.0, 0), 2)
			q.hit_back_faces = false
			var hit := root.world_3d.direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				worst1 = minf(worst1, limb.global_position.y - hit.position.y)
	_check(worst1 > -0.06, "Glade LowerDeck 2-fighter crush worst_dy=%.3f" % worst1)
	f1.free()
	f2.free()
	stage.free()
	await physics_frame


func _check_deck_upward_passthrough() -> void:
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var deck_y := 2.40 * H
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(1.46 * H, deck_y - 1.2, 0)
	root.add_child(f)
	f.knocked_down = true
	f._down_time = 1.0
	f.grounded = false
	for limb: RigidBody3D in f.bodies.values():
		limb.linear_velocity = Vector3(1.5, 10.0, 0.0)
	var peak := -INF
	for _t in roundi(0.55 * hz):
		await physics_frame
		peak = maxf(peak, f.pelvis.global_position.y)
	_check(peak > deck_y + 0.8, "knocked-down fighter launches cleanly up through UpperDeck (peak=%.3f deck=%.3f)" % [peak, deck_y])
	f.free()
	stage.free()
	await physics_frame


func _check_deck_drop_through() -> void:
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var deck_y := 1.52 * H
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(-1.465 * H, deck_y + 0.1, 0)
	root.add_child(f)
	await _ticks(roundi(0.45 * hz))
	_check(f.grounded and f._on_deck, "standing on Glade LowerDeck")
	f.press(&"jump", Vector2(0, -1))
	await _ticks(roundi(0.4 * hz))
	_check(f.pelvis.global_position.y < deck_y, "aim-down drop-through still crosses LowerDeck")
	f.free()
	stage.free()
	await physics_frame


func _check_oob_rescue_vs_ringout() -> void:
	var stage: Node3D = preload("res://scenes/stages/glade.tscn").instantiate()
	stage.scale = Vector3.ONE * H
	root.add_child(stage)
	await _ticks(2)
	var f: ActiveRagdollFighter = FIGHTER.instantiate()
	f.position = Vector3(0.0, 0.2, 0)
	root.add_child(f)
	await _ticks(roundi(0.35 * hz))
	var safe := f._last_safe_pos
	_check(safe.is_finite() and safe.y > 0.0, "recorded last safe position")
	var drop := Vector3(0.0, -6.0, 0) - f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.global_position += drop
	await _ticks(3)
	_check(f.health == 100 and f.pelvis.global_position.y > 0.0,
		"FT-4 rescued fall-through inside floor footprint (hp=%d y=%.2f)" % [f.health, f.pelvis.global_position.y])
	var ringout := Vector3(16.0, -6.0, 0) - f.pelvis.global_position
	for limb: RigidBody3D in f.bodies.values():
		limb.global_position += ringout
	await _ticks(3)
	_check(f.health == 0, "FT-4 genuine ring-out still KOs")
	f.free()
	stage.free()
	await physics_frame
